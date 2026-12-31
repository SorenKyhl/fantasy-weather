#include "gpu.hpp"
#include <algorithm>
#include <bit>
#include <chrono>
#include <cstring>
#include <sstream>
#if defined(__ANDROID__) && !defined(NDEBUG)
#include <android/log.h>
#endif

namespace earth {
void checkVk(VkResult code, const char* what, bool simulated) {
    if (code == VK_ERROR_DEVICE_LOST || code == VK_ERROR_SURFACE_LOST_KHR)
        throw GraphicsLoss(code, what, simulated);
    if (code != VK_SUCCESS)
        throw std::runtime_error(std::string(what) + " returned Vulkan " + std::to_string(code));
}
void require(bool ok, const char* what) {
    if (!ok) throw std::runtime_error(what);
}

Image::~Image() {
    if (attachment && attachment != view) vkDestroyImageView(device, attachment, nullptr);
    if (view) vkDestroyImageView(device, view, nullptr);
    if (handle) vkDestroyImage(device, handle, nullptr);
    if (memory) vkFreeMemory(device, memory, nullptr);
}
Buffer::~Buffer() {
    if (mapped) vkUnmapMemory(device, memory);
    if (handle) vkDestroyBuffer(device, handle, nullptr);
    if (memory) vkFreeMemory(device, memory, nullptr);
}

void Gpu::Slot::release(VkDevice device) {
    for (auto f : framebuffers)
        vkDestroyFramebuffer(device, f, nullptr);
    framebuffers.clear();
    images.clear();
    buffers.clear();
    used = 0;
}

Gpu::Gpu(bool portableTextures) {
    try {
        init();
        astc &= !portableTextures;
        VkFormatProperties wind{};
        vkGetPhysicalDeviceFormatProperties(physical, VK_FORMAT_R16G16_SNORM, &wind);
        constexpr auto required = VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT |
                                  VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT | VK_FORMAT_FEATURE_TRANSFER_DST_BIT;
        signedWind = !portableTextures && (wind.optimalTilingFeatures & required) == required;
    } catch (...) {
        shutdown();
        throw;
    }
}
Gpu::~Gpu() {
    shutdown();
}

void Gpu::init() {
    VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
    app.pApplicationName = "Fantasy Snowfall";
    app.apiVersion = VK_API_VERSION_1_1;
    VkInstanceCreateInfo ci{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
    ci.pApplicationInfo = &app;
    std::vector<const char*> instanceExt, deviceExt;
#ifdef __ANDROID__
    instanceExt = {VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_ANDROID_SURFACE_EXTENSION_NAME};
    deviceExt.push_back(VK_KHR_SWAPCHAIN_EXTENSION_NAME);
#ifndef NDEBUG
    // Flutter bundles this layer with debug APKs. Restrict it to our
    // own instance so testing never changes a device-wide setting.
    const char* validation = "VK_LAYER_KHRONOS_validation";
    uint32_t layerCount = 0;
    VK_CHECK(vkEnumerateInstanceLayerProperties(&layerCount, nullptr));
    std::vector<VkLayerProperties> layers(layerCount);
    VK_CHECK(vkEnumerateInstanceLayerProperties(&layerCount, layers.data()));
    for (const auto& layer : layers) {
        if (!strcmp(layer.layerName, validation)) {
            ci.enabledLayerCount = 1;
            ci.ppEnabledLayerNames = &validation;
            break;
        }
    }
    __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Vulkan validation %s",
                        ci.enabledLayerCount ? "on" : "unavailable");
#endif
#elif defined(__APPLE__)
    instanceExt.push_back(VK_KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME);
    ci.flags |= VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
    deviceExt.push_back("VK_KHR_portability_subset");
#endif
    ci.ppEnabledExtensionNames = instanceExt.data();
    ci.enabledExtensionCount = instanceExt.size();
    VK_CHECK(createHandle(instance, vkCreateInstance, &ci, nullptr));
    uint32_t count = 0;
    VK_CHECK(vkEnumeratePhysicalDevices(instance, &count, nullptr));
    std::vector<VkPhysicalDevice> devices(count);
    VK_CHECK(vkEnumeratePhysicalDevices(instance, &count, devices.data()));
    for (auto candidate : devices) {
        vkGetPhysicalDeviceProperties(candidate, &properties);
        if (properties.apiVersion < VK_API_VERSION_1_1) continue;
        vkGetPhysicalDeviceQueueFamilyProperties(candidate, &count, nullptr);
        std::vector<VkQueueFamilyProperties> list(count);
        vkGetPhysicalDeviceQueueFamilyProperties(candidate, &count, list.data());
        for (family = 0; family < count; ++family) {
            constexpr auto needed = VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT;
            if ((list[family].queueFlags & needed) == needed) {
                timestampBits = list[family].timestampValidBits;
                physical = candidate;
                break;
            }
        }
        if (physical) break;
    }
    require(physical, "A Vulkan 1.1 graphics and compute queue is required");
    name = properties.deviceName;
    vkGetPhysicalDeviceMemoryProperties(physical, &memory);
    vkGetPhysicalDeviceFeatures(physical, &features);
    const auto& limits = properties.limits;
    require(limits.maxImageDimension2D >= 4096 && limits.maxPerStageDescriptorSampledImages >= 16,
            "Insufficient GPU texture capacity");
    align = std::max(
        {VkDeviceSize(16), limits.minUniformBufferOffsetAlignment, limits.minStorageBufferOffsetAlignment});
    float priority = 1;
    VkDeviceQueueCreateInfo qc{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
    qc.queueFamilyIndex = family;
    qc.queueCount = 1;
    qc.pQueuePriorities = &priority;
    VkPhysicalDeviceFeatures enable{};
    enable.samplerAnisotropy = features.samplerAnisotropy;
    enable.textureCompressionASTC_LDR = features.textureCompressionASTC_LDR;
    astc = enable.textureCompressionASTC_LDR;
    VkDeviceCreateInfo dc{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
    dc.queueCreateInfoCount = 1;
    dc.pQueueCreateInfos = &qc;
    dc.pEnabledFeatures = &enable;
    dc.enabledExtensionCount = deviceExt.size();
    dc.ppEnabledExtensionNames = deviceExt.data();
    VK_CHECK(createHandle(device, vkCreateDevice, physical, &dc, nullptr));
    vkGetDeviceQueue(device, family, 0, &queue);
    VkPipelineCacheCreateInfo cacheInfo{VK_STRUCTURE_TYPE_PIPELINE_CACHE_CREATE_INFO};
    VK_CHECK(createHandle(cache, vkCreatePipelineCache, device, &cacheInfo, nullptr));
    for (auto& slot : frames) {
        VkCommandPoolCreateInfo pool{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
        pool.queueFamilyIndex = family;
        VK_CHECK(createHandle(slot.pool, vkCreateCommandPool, device, &pool, nullptr));
        VkCommandBufferAllocateInfo alloc{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
        alloc.commandPool = slot.pool;
        alloc.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
        alloc.commandBufferCount = 1;
        VK_CHECK(createHandle(slot.commands, vkAllocateCommandBuffers, device, &alloc));
        VkFenceCreateInfo fence{VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
        fence.flags = VK_FENCE_CREATE_SIGNALED_BIT;
        VK_CHECK(createHandle(slot.fence, vkCreateFence, device, &fence, nullptr));
        const VkDescriptorPoolSize sizes[] = {{VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1024},
                                              {VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1024},
                                              {VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1024},
                                              {VK_DESCRIPTOR_TYPE_SAMPLER, 1024}};
        VkDescriptorPoolCreateInfo dp{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
        dp.maxSets = 512;
        dp.poolSizeCount = std::size(sizes);
        dp.pPoolSizes = sizes;
        VK_CHECK(createHandle(slot.descriptors, vkCreateDescriptorPool, device, &dp, nullptr));
        slot.dynamic =
            buffer(1024 * 1024, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT | VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
    }
    // Same order as SAMPLERS in shaders/compile.py.
    for (int i = 0; i < 6; ++i) {
        VkSamplerCreateInfo s{VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO};
        s.magFilter = s.minFilter = VK_FILTER_LINEAR;
        s.mipmapMode = VK_SAMPLER_MIPMAP_MODE_LINEAR;
        s.maxLod = VK_LOD_CLAMP_NONE;
        s.addressModeU = s.addressModeV = s.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        if (i == 0 || i == 5) s.addressModeU = VK_SAMPLER_ADDRESS_MODE_REPEAT;
        if (i == 3) s.addressModeU = s.addressModeV = VK_SAMPLER_ADDRESS_MODE_REPEAT;
        if (i == 4)
            s.addressModeU = s.addressModeV = s.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_BORDER;
        if ((i == 0 || i == 2) && enable.samplerAnisotropy) {
            s.anisotropyEnable = VK_TRUE;
            s.maxAnisotropy = std::min(limits.maxSamplerAnisotropy, 4.f);
        }
        VK_CHECK(createHandle(samplers[i], vkCreateSampler, device, &s, nullptr));
    }
}

void Gpu::shutdown() {
    if (device) {
        vkDeviceWaitIdle(device);
        attachments = {};
        for (auto& f : frames) {
            f.release(device);
            f.dynamic.reset();
            vkDestroyQueryPool(device, f.timer, nullptr);
            vkDestroyCommandPool(device, f.pool, nullptr);
            vkDestroyFence(device, f.fence, nullptr);
            vkDestroyDescriptorPool(device, f.descriptors, nullptr);
        }
        for (auto s : samplers)
            vkDestroySampler(device, s, nullptr);
        for (auto& [key, p] : pipelines) {
            vkDestroyPipeline(device, p.handle, nullptr);
            vkDestroyPipelineLayout(device, p.layout, nullptr);
            vkDestroyDescriptorSetLayout(device, p.descriptors, nullptr);
        }
        for (auto& [key, p] : passes)
            vkDestroyRenderPass(device, p, nullptr);
        vkDestroyPipelineCache(device, cache, nullptr);
        vkDestroyDevice(device, nullptr);
    }
    if (instance) vkDestroyInstance(instance, nullptr);
}

uint32_t Gpu::memoryType(uint32_t bits, VkMemoryPropertyFlags flags) const {
    for (uint32_t i = 0; i < memory.memoryTypeCount; ++i)
        if ((bits & (1u << i)) && (memory.memoryTypes[i].propertyFlags & flags) == flags) return i;
    throw std::runtime_error("No compatible GPU memory type");
}

Storage Gpu::buffer(size_t size, VkBufferUsageFlags usage, const void* data) {
    auto b = std::make_shared<Buffer>();
    b->device = device;
    b->size = size;
    VkBufferCreateInfo bi{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
    bi.size = size;
    bi.usage = usage;
    VK_CHECK(createHandle(b->handle, vkCreateBuffer, device, &bi, nullptr));
    VkMemoryRequirements req;
    vkGetBufferMemoryRequirements(device, b->handle, &req);
    VkMemoryAllocateInfo mem{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
    mem.allocationSize = req.size;
    mem.memoryTypeIndex = memoryType(req.memoryTypeBits, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT |
                                                             VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
    VK_CHECK(createHandle(b->memory, vkAllocateMemory, device, &mem, nullptr));
    VK_CHECK(vkBindBufferMemory(device, b->handle, b->memory, 0));
    void* address{};
    VK_CHECK(vkMapMemory(device, b->memory, 0, size, 0, &address));
    b->mapped = static_cast<uint8_t*>(address);
    if (data) std::memcpy(b->mapped, data, size);
    return b;
}

Texture Gpu::image(uint32_t width, uint32_t height, VkFormat fmt, uint32_t levels, uint32_t layers,
                   uint32_t depth, VkImageUsageFlags extra) {
    auto image = std::make_shared<Image>();
    image->device = device;
    image->width = width;
    image->height = height;
    image->depth = depth;
    image->mips = levels;
    image->layers = layers;
    image->format = fmt;
    const bool z = fmt == VK_FORMAT_D32_SFLOAT;
    image->aspect = z ? VK_IMAGE_ASPECT_DEPTH_BIT : VK_IMAGE_ASPECT_COLOR_BIT;
    VkImageCreateInfo ii{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
    ii.imageType = depth > 1 ? VK_IMAGE_TYPE_3D : VK_IMAGE_TYPE_2D;
    ii.format = fmt;
    ii.extent = {width, height, depth};
    ii.mipLevels = levels;
    ii.arrayLayers = layers;
    ii.samples = VK_SAMPLE_COUNT_1_BIT;
    ii.tiling = VK_IMAGE_TILING_OPTIMAL;
    ii.usage = z ? VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | VK_IMAGE_USAGE_SAMPLED_BIT
                 : (VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT |
                    VK_IMAGE_USAGE_SAMPLED_BIT | extra);
    VK_CHECK(createHandle(image->handle, vkCreateImage, device, &ii, nullptr));
    VkMemoryRequirements req;
    vkGetImageMemoryRequirements(device, image->handle, &req);
    VkMemoryAllocateInfo ma{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
    ma.allocationSize = req.size;
    ma.memoryTypeIndex = memoryType(req.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    VK_CHECK(createHandle(image->memory, vkAllocateMemory, device, &ma, nullptr));
    VK_CHECK(vkBindImageMemory(device, image->handle, image->memory, 0));
    VkImageViewCreateInfo vi{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
    vi.image = image->handle;
    vi.viewType = depth > 1    ? VK_IMAGE_VIEW_TYPE_3D
                  : layers > 1 ? VK_IMAGE_VIEW_TYPE_2D_ARRAY
                               : VK_IMAGE_VIEW_TYPE_2D;
    vi.format = fmt;
    vi.subresourceRange = {image->aspect, 0, levels, 0, layers};
    VK_CHECK(createHandle(image->view, vkCreateImageView, device, &vi, nullptr));
    image->attachment = image->view;
    if (levels > 1 && (extra & VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT)) {
        vi.subresourceRange.levelCount = 1;
        VK_CHECK(createHandle(image->attachment, vkCreateImageView, device, &vi, nullptr));
    }
    return image;
}

Texture Gpu::target(uint32_t w, uint32_t h, VkFormat fmt, uint32_t levels) {
    return image(w, h, fmt, levels, 1, 1, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT);
}

// In the ordinary draw path only wait on the retiring slot. A replacement
// renderer additionally waits on its first presentation before reporting
// recovery. Neither a queued frame nor an asset upload counts as success.
void Gpu::waitForFrame() {
    auto& slot = frames[current];
    auto result =
        vkWaitForFences(device, 1, &slot.fence, VK_TRUE, slot.display ? 2'000'000'000ULL : 5'000'000'000ULL);
    if (result == VK_TIMEOUT) throw GraphicsLoss(result, "vkWaitForFences");
    VK_CHECK(result);
    if (slot.display) {
        using namespace std::chrono;
        completedMs = duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
        slot.display = false;
    }
}

void Gpu::begin() {
    require(!cmd, "Frame already recording");
    current = (current + 1) % frames.size();
    auto& slot = frames[current];
    waitForFrame();
    elapsedMS = 0;
    elapsedHz = 0;
    if (slot.timed) {
        uint64_t ticks[2];
        auto timing = vkGetQueryPoolResults(device, slot.timer, 0, 2, sizeof(ticks), ticks, sizeof(uint64_t),
                                            VK_QUERY_RESULT_64_BIT);
        if (timing == VK_ERROR_DEVICE_LOST) VK_CHECK(timing);
        if (timing == VK_SUCCESS) {
            elapsedHz = slot.measuringHz;
            auto mask = UINT64_MAX >> (64 - timestampBits);
            elapsedMS = double((ticks[1] - ticks[0]) & mask) * properties.limits.timestampPeriod / 1e6;
        }
        slot.timed = false;
    }
    VK_CHECK(vkResetCommandPool(device, slot.pool, 0));
    VK_CHECK(vkResetDescriptorPool(device, slot.descriptors, 0));
    slot.release(device);
    cmd = slot.commands;
    VkCommandBufferBeginInfo begin{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
    begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
    VK_CHECK(vkBeginCommandBuffer(cmd, &begin));
}

void Gpu::startTimer(int measuringHz) {
    auto& slot = frames[current];
    // Query slots are a separate, finite resource on some drivers. Frame
    // delivery and deterministic scene playback don't require timestamps.
    if (!slot.timer && timestampBits && !timerFailed) {
        VkQueryPoolCreateInfo q{VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO};
        q.queryType = VK_QUERY_TYPE_TIMESTAMP;
        q.queryCount = 2;
        auto status = createHandle(slot.timer, vkCreateQueryPool, device, &q, nullptr);
        if (status == VK_ERROR_DEVICE_LOST) VK_CHECK(status);
        timerFailed = status != VK_SUCCESS;
    }
    if (!slot.timer) return;
    vkCmdResetQueryPool(cmd, slot.timer, 0, 2);
    vkCmdWriteTimestamp(cmd, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, slot.timer, 0);
    slot.timed = true;
    slot.measuringHz = measuringHz;
}

void Gpu::submit(bool wait, VkSemaphore acquire, VkSemaphore ready) {
    require(cmd && !active, "Invalid submission");
    if (frames[current].timed)
        vkCmdWriteTimestamp(cmd, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, frames[current].timer, 1);
    VK_CHECK(vkEndCommandBuffer(cmd));
    auto& slot = frames[current];
    VkSubmitInfo sub{VK_STRUCTURE_TYPE_SUBMIT_INFO};
    sub.commandBufferCount = 1;
    sub.pCommandBuffers = &cmd;
    const VkPipelineStageFlags firstUse = VK_PIPELINE_STAGE_TRANSFER_BIT;
    if (acquire) {
        sub.waitSemaphoreCount = 1;
        sub.pWaitSemaphores = &acquire;
        sub.pWaitDstStageMask = &firstUse;
    }
    if (ready) {
        sub.signalSemaphoreCount = 1;
        sub.pSignalSemaphores = &ready;
    }
    VK_CHECK(vkResetFences(device, 1, &slot.fence));
    VK_CHECK(vkQueueSubmit(queue, 1, &sub, slot.fence));
    slot.display = ready != VK_NULL_HANDLE;
    cmd = VK_NULL_HANDLE;
    if (wait) {
        waitForFrame();
        slot.release(device);
    }
}

void Gpu::idle() {
    VK_CHECK(vkDeviceWaitIdle(device));
}

Slice Gpu::upload(const void* data, size_t size) {
    auto& slot = frames[current];
    auto offset = (slot.used + align - 1) & ~(align - 1);
    require(size && offset + size <= slot.dynamic->size, "Frame uniform overflow");
    std::memcpy(slot.dynamic->mapped + offset, data, size);
    slot.used = offset + size;
    return {slot.dynamic, offset, size};
}

namespace {
struct Access {
    VkPipelineStageFlags stage;
    VkAccessFlags access;
};
Access accessFor(VkImageLayout layout) {
    switch (layout) {
    case VK_IMAGE_LAYOUT_UNDEFINED:
        return {VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, 0};
    case VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL:
        return {VK_PIPELINE_STAGE_TRANSFER_BIT, VK_ACCESS_TRANSFER_WRITE_BIT};
    case VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL:
        return {VK_PIPELINE_STAGE_TRANSFER_BIT, VK_ACCESS_TRANSFER_READ_BIT};
    case VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL:
        return {VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_VERTEX_SHADER_BIT,
                VK_ACCESS_SHADER_READ_BIT};
    case VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL:
        return {VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
                VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_COLOR_ATTACHMENT_READ_BIT};
    case VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL:
        return {VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT,
                VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT};
    default:
        throw std::runtime_error("Unsupported image transition");
    }
}
void barrier(VkCommandBuffer cmd, const Image& image, VkImageLayout from, VkImageLayout to, uint32_t mipStart,
             uint32_t mipCount, uint32_t layerStart, uint32_t layers) {
    auto src = accessFor(from), dst = accessFor(to);
    VkImageMemoryBarrier op{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER};
    op.oldLayout = from;
    op.newLayout = to;
    op.srcAccessMask = src.access;
    op.dstAccessMask = dst.access;
    op.srcQueueFamilyIndex = op.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    op.image = image.handle;
    op.subresourceRange = {image.aspect, mipStart, mipCount, layerStart, layers};
    vkCmdPipelineBarrier(cmd, src.stage, dst.stage, 0, 0, nullptr, 0, nullptr, 1, &op);
}
} // namespace

void Gpu::layout(const Texture& image, VkImageLayout next) {
    require(cmd && !active && image, "Missing image or command buffer");
    frames[current].images.push_back(image);
    if (image->layout == next && next == VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL) return;
    barrier(cmd, *image, image->layout, next, 0, image->mips, 0, image->layers);
    image->layout = next;
}

void Gpu::write(const Texture& image, Data bytes, uint32_t layer, std::span<const size_t> offsets) {
    require(!bytes.empty() && layer < image->layers, "Empty or invalid texture upload");
    auto staging = buffer(bytes.size(), VK_BUFFER_USAGE_TRANSFER_SRC_BIT, bytes.data());
    frames[current].buffers.push_back(staging);
    layout(image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    std::vector<VkBufferImageCopy> copies(std::max(size_t(1), offsets.size()));
    for (uint32_t i = 0; i < copies.size(); ++i) {
        auto& copy = copies[i];
        copy.bufferOffset = offsets.empty() ? 0 : offsets[i];
        copy.imageSubresource = {image->aspect, i, layer, 1};
        copy.imageExtent = {std::max(1u, image->width >> i), std::max(1u, image->height >> i), image->depth};
    }
    vkCmdCopyBufferToImage(cmd, staging->handle, image->handle, image->layout, copies.size(), copies.data());
    if (image->mips > 1 && offsets.empty())
        mipmaps(image, layer);
    else
        layout(image, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

void Gpu::mipmaps(const Texture& image, uint32_t layer) {
    const auto dst = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, src = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    if (image->layout != dst) layout(image, dst);
    int32_t w = image->width, h = image->height;
    for (uint32_t i = 1; i < image->mips; ++i) {
        barrier(cmd, *image, dst, src, i - 1, 1, layer, 1);
        VkImageBlit blit{};
        blit.srcSubresource = {image->aspect, i - 1, layer, 1};
        blit.srcOffsets[1] = {w, h, 1};
        w = std::max(1, w / 2);
        h = std::max(1, h / 2);
        blit.dstSubresource = {image->aspect, i, layer, 1};
        blit.dstOffsets[1] = {w, h, 1};
        vkCmdBlitImage(cmd, image->handle, src, image->handle, dst, 1, &blit, VK_FILTER_LINEAR);
    }
    if (image->mips > 1) barrier(cmd, *image, src, dst, 0, image->mips - 1, layer, 1);
    layout(image, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

Storage Gpu::read(const Texture& source) {
    layout(source, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    auto bytes = buffer(source->width * source->height * 4, VK_BUFFER_USAGE_TRANSFER_DST_BIT);
    frames[current].buffers.push_back(bytes);
    VkBufferImageCopy copy{};
    copy.imageSubresource = {source->aspect, 0, 0, 1};
    copy.imageExtent = {source->width, source->height, 1};
    vkCmdCopyImageToBuffer(cmd, source->handle, source->layout, bytes->handle, 1, &copy);
    return bytes;
}
void Gpu::copy(const Texture& source, const Texture& destination) {
    layout(source, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    layout(destination, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkImageCopy region{};
    region.srcSubresource = region.dstSubresource = {source->aspect, 0, 0, 1};
    region.extent = {source->width, source->height, 1};
    vkCmdCopyImage(cmd, source->handle, source->layout, destination->handle, destination->layout, 1, &region);
    layout(destination, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

VkRenderPass Gpu::renderPass(VkFormat fmt, bool z, uint32_t colors, bool keepDepth) {
    uint64_t key = (uint64_t(fmt) << 8) | (uint64_t(keepDepth) << 7) | (colors << 1) | z;
    auto& rp = passes[key];
    if (rp) return rp;
    VkAttachmentDescription desc[5]{};
    VkAttachmentReference refs[5]{};
    for (uint32_t i = 0; i < colors + z; ++i) {
        auto& d = desc[i];
        const bool depth = i == colors;
        // SkyTargets.path and the motion pass's cloud height use UNORM.
        d.format = depth ? VK_FORMAT_D32_SFLOAT
                         : (i == 2 || (i == 1 && colors == 2) ? VK_FORMAT_R8G8B8A8_UNORM : fmt);
        d.samples = VK_SAMPLE_COUNT_1_BIT;
        d.loadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        d.storeOp = depth && !keepDepth ? VK_ATTACHMENT_STORE_OP_DONT_CARE : VK_ATTACHMENT_STORE_OP_STORE;
        d.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        d.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        d.initialLayout = d.finalLayout = depth ? VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL
                                                : VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
        refs[i] = {i, d.initialLayout};
    }
    VkSubpassDescription sub{};
    sub.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
    sub.colorAttachmentCount = colors;
    sub.pColorAttachments = refs;
    if (z) sub.pDepthStencilAttachment = refs + colors;
    VkRenderPassCreateInfo info{VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO};
    info.attachmentCount = colors + z;
    info.pAttachments = desc;
    info.subpassCount = 1;
    info.pSubpasses = &sub;
    VK_CHECK(createHandle(rp, vkCreateRenderPass, device, &info, nullptr));
    return rp;
}

void Gpu::pass(const Targets& targets, VkExtent2D size, uint32_t firstRow, uint32_t rows) {
    require(cmd && !active && targets.color, "Invalid render pass");
    colorCount = 0;
    VkImageView views[5]{};
    for (auto& t : {targets.color, targets.second, targets.third, targets.fourth}) {
        if (!t) break;
        layout(t, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        views[colorCount++] = t->attachment;
    }
    if (targets.depth) {
        layout(targets.depth, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL);
        views[colorCount] = targets.depth->attachment;
    }
    format = targets.color->format;
    active = renderPass(format, !!targets.depth, colorCount, targets.keepDepth);
    attachments = targets;
    VkFramebufferCreateInfo fb{VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO};
    fb.renderPass = active;
    fb.attachmentCount = colorCount + !!targets.depth;
    fb.pAttachments = views;
    fb.width = targets.color->width;
    fb.height = targets.color->height;
    fb.layers = 1;
    VkRenderPassBeginInfo begin{VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO};
    begin.renderPass = active;
    if (!size.width) size = {fb.width, fb.height};
    if (!rows) rows = size.height;
    require(size.width <= fb.width && size.height <= fb.height && firstRow + rows <= size.height,
            "Invalid frame viewport");
    // Restrict the render area as well as the scissor. Pixels outside
    // this interval retain their previous contents across a band refresh.
    begin.renderArea = {{0, int32_t(firstRow)}, {size.width, rows}};
    VK_CHECK(createHandle(begin.framebuffer, vkCreateFramebuffer, device, &fb, nullptr));
    frames[current].framebuffers.push_back(begin.framebuffer);
    vkCmdBeginRenderPass(cmd, &begin, VK_SUBPASS_CONTENTS_INLINE);
    // Metal clip Y points up. Both fragment coordinates start at top-left.
    VkViewport viewport{0, float(size.height), float(size.width), -float(size.height), 0, 1};
    vkCmdSetViewport(cmd, 0, 1, &viewport);
    vkCmdSetScissor(cmd, 0, 1, &begin.renderArea);
}

void Gpu::clearDepth(VkExtent2D extent) {
    require(active && attachments.depth, "Depth reset outside a geometry pass");
    // Vulkan's depth-only equivalent of the clearCastDepth fullscreen triangle.
    VkClearAttachment attachment{};
    attachment.aspectMask = VK_IMAGE_ASPECT_DEPTH_BIT;
    attachment.clearValue.depthStencil.depth = 1.f;
    VkClearRect rect{{{0, 0}, extent}, 0, 1};
    vkCmdClearAttachments(cmd, 1, &attachment, 1, &rect);
}

void Gpu::endPass() {
    vkCmdEndRenderPass(cmd);
    active = VK_NULL_HANDLE;
    if (attachments.keepDepth) layout(attachments.depth, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    for (auto& t : {attachments.color, attachments.second, attachments.third, attachments.fourth}) {
        if (t) layout(t, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    }
    attachments = {};
}

namespace {
struct Module {
    const char* name;
    const uint32_t* code;
    size_t size;
    uint64_t mask;
};
#include "shaders.inc"
const Module& shader(const char* name) {
    for (auto& m : modules)
        if (std::strcmp(m.name, name) == 0) return m;
    throw std::runtime_error(std::string("Unknown shader ") + name);
}

VkDescriptorType descriptor(uint32_t slot) {
    if (slot < 21) return VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE;
    if (slot < 27) return VK_DESCRIPTOR_TYPE_SAMPLER;
    switch (slot) {
    case 27:
    case 33:
    case 34:
    case 35:
    case 36:
    case 37:
    case 41:
    case 42:
    case 48:
    case 49:
    case 50:
    case 51:
        return VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
    default:
        return VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER;
    }
}
struct Code {
    VkDevice device;
    VkShaderModule module{};
    Code(VkDevice d, const Module& m) : device(d) {
        VkShaderModuleCreateInfo ci{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
        ci.codeSize = m.size;
        ci.pCode = m.code;
        VK_CHECK(createHandle(module, vkCreateShaderModule, device, &ci, nullptr));
    }
    ~Code() { vkDestroyShaderModule(device, module, nullptr); }
    VkPipelineShaderStageCreateInfo stage(VkShaderStageFlagBits flag) {
        VkPipelineShaderStageCreateInfo info{VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO};
        info.stage = flag;
        info.module = module;
        info.pName = "main";
        return info;
    }
};
} // namespace

Gpu::Pipeline& Gpu::pipeline(Draw draw, VkFormat fmt, uint32_t colors) {
    std::string key =
        std::string(draw.fragment) + '/' + draw.vertex + '/' + std::to_string(fmt) + '/' +
        std::to_string((int(draw.blend) << 8) | (int(draw.depth) << 5) | (int(draw.strip) << 4) | colors);
    auto& p = pipelines[key];
    if (p.handle) return p;
    bool compute = colors == 0;
    const auto& vertex = shader(draw.vertex);
    const auto& fragment = shader(draw.fragment);
    p.mask = fragment.mask | vertex.mask;
    std::vector<VkDescriptorSetLayoutBinding> layout;
    for (uint64_t mask = p.mask; mask; mask &= mask - 1) {
        const unsigned slot = std::countr_zero(mask);
        const uint64_t bit = 1ULL << slot;
        VkShaderStageFlags stages = 0;
        if (fragment.mask & bit)
            stages |= compute ? VK_SHADER_STAGE_COMPUTE_BIT : VK_SHADER_STAGE_FRAGMENT_BIT;
        if (vertex.mask & bit) stages |= VK_SHADER_STAGE_VERTEX_BIT;
        layout.push_back({slot, descriptor(slot), 1, stages, nullptr});
    }
    VkDescriptorSetLayoutCreateInfo set{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
    set.bindingCount = layout.size();
    set.pBindings = layout.data();
    VK_CHECK(createHandle(p.descriptors, vkCreateDescriptorSetLayout, device, &set, nullptr));
    VkPipelineLayoutCreateInfo ci{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
    ci.setLayoutCount = 1;
    ci.pSetLayouts = &p.descriptors;
    VK_CHECK(createHandle(p.layout, vkCreatePipelineLayout, device, &ci, nullptr));
    Code frag(device, fragment);
    if (compute) {
        VkComputePipelineCreateInfo cp{VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO};
        cp.layout = p.layout;
        cp.stage = frag.stage(VK_SHADER_STAGE_COMPUTE_BIT);
        VK_CHECK(createHandle(p.handle, vkCreateComputePipelines, device, cache, 1, &cp, nullptr));
        return p;
    }
    Code vert(device, vertex);
    const auto stages =
        std::array{vert.stage(VK_SHADER_STAGE_VERTEX_BIT), frag.stage(VK_SHADER_STAGE_FRAGMENT_BIT)};
    VkPipelineVertexInputStateCreateInfo inputs{VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
    VkPipelineInputAssemblyStateCreateInfo assembly{
        VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO};
    assembly.topology =
        draw.strip ? VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP : VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
    VkPipelineViewportStateCreateInfo vp{VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO};
    vp.viewportCount = vp.scissorCount = 1;
    VkPipelineRasterizationStateCreateInfo raster{VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO};
    raster.lineWidth = 1;
    raster.polygonMode = VK_POLYGON_MODE_FILL;
    raster.cullMode = VK_CULL_MODE_NONE;
    VkPipelineMultisampleStateCreateInfo ms{VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO};
    ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
    VkPipelineDepthStencilStateCreateInfo ds{VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO};
    ds.depthTestEnable = draw.depth != Depth::none;
    ds.depthWriteEnable = draw.depth == Depth::planet || draw.depth == Depth::solid;
    ds.depthCompareOp = draw.depth == Depth::planet ? VK_COMPARE_OP_ALWAYS : VK_COMPARE_OP_LESS_OR_EQUAL;
    std::array<VkPipelineColorBlendAttachmentState, 4> blends{};
    for (auto& b : blends) {
        b.colorWriteMask = 7;
        if (draw.blend == Blend::opaque || draw.blend == Blend::premultiplied)
            b.colorWriteMask |= VK_COLOR_COMPONENT_A_BIT;
        b.blendEnable = draw.blend != Blend::opaque;
        b.srcColorBlendFactor = draw.blend == Blend::glass ? VK_BLEND_FACTOR_SRC_ALPHA : VK_BLEND_FACTOR_ONE;
        b.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
        b.dstAlphaBlendFactor = b.dstColorBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
    }
    VkPipelineColorBlendStateCreateInfo blend{VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO};
    blend.attachmentCount = colors;
    blend.pAttachments = blends.data();
    const VkDynamicState dynamic[] = {VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR};
    VkPipelineDynamicStateCreateInfo dyn{VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO};
    dyn.dynamicStateCount = std::size(dynamic);
    dyn.pDynamicStates = dynamic;
    VkGraphicsPipelineCreateInfo pipe{VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO};
    pipe.stageCount = stages.size();
    pipe.pStages = stages.data();
    pipe.pVertexInputState = &inputs;
    pipe.pInputAssemblyState = &assembly;
    pipe.pViewportState = &vp;
    pipe.pRasterizationState = &raster;
    pipe.pMultisampleState = &ms;
    pipe.pDepthStencilState = &ds;
    pipe.pColorBlendState = &blend;
    pipe.pDynamicState = &dyn;
    pipe.layout = p.layout;
    pipe.renderPass = renderPass(fmt, draw.depth != Depth::none, colors);
    checkVk(createHandle(p.handle, vkCreateGraphicsPipelines, device, cache, 1, &pipe, nullptr), key.c_str());
    return p;
}
void Gpu::warm(Draw draw, VkFormat fmt, unsigned colors) {
    pipeline(draw, fmt, colors);
}

void Gpu::bind(const Pipeline& pipeline, const Bindings& b, VkPipelineBindPoint point) {
    auto& frame = frames[current];
    vkCmdBindPipeline(cmd, point, pipeline.handle);
    if (!pipeline.mask) return;
    VkDescriptorSetAllocateInfo alloc{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
    alloc.descriptorPool = frame.descriptors;
    alloc.descriptorSetCount = 1;
    alloc.pSetLayouts = &pipeline.descriptors;
    VkDescriptorSet set;
    VK_CHECK(createHandle(set, vkAllocateDescriptorSets, device, &alloc));
    VkWriteDescriptorSet writes[52]{};
    VkDescriptorBufferInfo buffers[52]{};
    VkDescriptorImageInfo images[28]{};
    unsigned count = 0;
    for (uint64_t mask = pipeline.mask; mask; mask &= mask - 1) {
        unsigned slot = std::countr_zero(mask);
        auto& w = writes[count++];
        w.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
        w.dstSet = set;
        w.dstBinding = slot;
        w.descriptorType = descriptor(slot);
        w.descriptorCount = 1;
        if (slot < 27) {
            auto& img = images[slot];
            if (slot >= 21 && slot < 27)
                img.sampler = samplers[slot - 21];
            else {
                const auto& tex = b.textures[slot];
                if (!tex) throw std::runtime_error("Unbound texture " + std::to_string(slot));
                img.imageView = tex->view;
                img.imageLayout = tex->layout;
                require(tex->layout == VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, "Unexpected texture layout");
                frame.images.push_back(tex);
            }
            w.pImageInfo = &img;
        } else {
            const auto& s = b.buffers[slot];
            if (!s.buffer) throw std::runtime_error("Unbound buffer " + std::to_string(slot));
            buffers[slot] = {s.buffer->handle, s.offset, s.length ? s.length : s.buffer->size};
            w.pBufferInfo = &buffers[slot];
            if (s.buffer != frame.dynamic) frame.buffers.push_back(s.buffer);
        }
    }
    vkUpdateDescriptorSets(device, count, writes, 0, nullptr);
    vkCmdBindDescriptorSets(cmd, point, pipeline.layout, 0, 1, &set, 0, nullptr);
}

void Gpu::draw(Draw d, const Bindings& bindings, uint32_t count, uint32_t instances, uint32_t first,
               uint32_t base, const Storage& indices) {
    require(active && (d.depth != Depth::none) == !!attachments.depth, "Render pass depth mismatch");
    bind(pipeline(d, format, colorCount), bindings, VK_PIPELINE_BIND_POINT_GRAPHICS);
    if (indices) {
        frames[current].buffers.push_back(indices);
        vkCmdBindIndexBuffer(cmd, indices->handle, 0, VK_INDEX_TYPE_UINT16);
        vkCmdDrawIndexed(cmd, count, instances, first, 0, base);
    } else
        vkCmdDraw(cmd, count, instances, first, base);
}

void Gpu::bakeCloud(const Texture& texture) {
    require(texture->format == VK_FORMAT_R8_UNORM && texture->width == 128 && texture->height == 96 &&
                texture->depth == 48,
            "Unexpected cloud field dimensions");
    Bindings b;
    auto voxels =
        buffer(128 * 96 * 48, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
    b.buffers[27] = {voxels};
    bind(pipeline({"buildCloud"}, VK_FORMAT_UNDEFINED, 0), b, VK_PIPELINE_BIND_POINT_COMPUTE);
    vkCmdDispatch(cmd, 16, 12, 24); // 8 x 8 x 2 threads cover the 128 x 96 x 48 voxel field.
    VkMemoryBarrier barrier{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
    barrier.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT;
    barrier.dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT;
    vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 1,
                         &barrier, 0, nullptr, 0, nullptr);
    layout(texture, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkBufferImageCopy copy{};
    copy.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    copy.imageExtent = {texture->width, texture->height, texture->depth};
    vkCmdCopyBufferToImage(cmd, voxels->handle, texture->handle, texture->layout, 1, &copy);
    layout(texture, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}
} // namespace earth
