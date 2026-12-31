#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <span>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>
#include <vulkan/vulkan.h>

namespace earth {
using Bytes = std::vector<uint8_t>;
using Data = std::span<const uint8_t>;

// Distinguish a dead device or surface from a recoverable allocation or
// decode error. Never continue recording commands on a lost device.
struct GraphicsLoss final : std::runtime_error {
    VkResult result;
    bool simulated;
    GraphicsLoss(VkResult code, const char* operation, bool test = false)
        : std::runtime_error(operation), result(code), simulated(test) {}
};

void checkVk(VkResult code, const char* what, bool simulated = false);
#define VK_CHECK(expr) ::earth::checkVk((expr), #expr)
void require(bool ok, const char* what);

// Vulkan output parameters may contain undefined data on an error. A
// partially constructed owner must never pass those values to vkDestroy*.
// Use only for calls returning a single handle.
template <class Handle, class Create, class... Args>
VkResult createHandle(Handle& owner, Create create, Args... args) {
    Handle next{};
    auto result = create(args..., &next);
    if (result == VK_SUCCESS) owner = next;
    return result;
}

struct Image {
    VkDevice device{};
    VkImage handle{};
    VkDeviceMemory memory{};
    VkImageView view{};
    VkImageView attachment{};
    VkImageLayout layout = VK_IMAGE_LAYOUT_UNDEFINED;
    VkFormat format{};
    VkImageAspectFlags aspect{};
    uint32_t width{}, height{}, mips{}, layers{}, depth{};
    ~Image();
};
struct Buffer {
    VkDevice device{};
    VkBuffer handle{};
    VkDeviceMemory memory{};
    uint8_t* mapped{};
    VkDeviceSize size{};
    ~Buffer();
};
using Texture = std::shared_ptr<Image>;
using Storage = std::shared_ptr<Buffer>;
struct Slice {
    Storage buffer;
    VkDeviceSize offset{};
    VkDeviceSize length{};
};
struct Bindings {
    std::array<Texture, 28> textures;
    std::array<Slice, 52> buffers;
};
enum class Blend { opaque, premultiplied, preserveEmission, glass };
enum class Depth { none, planet, solid, test };
struct Draw {
    const char* fragment;
    const char* vertex = "fullscreen";
    Blend blend = Blend::opaque;
    Depth depth = Depth::none;
    bool strip = false;
};
struct Targets {
    Texture color;
    Texture depth;
    Texture second, third, fourth;
    bool keepDepth = false;
};

/// All commands on one queue. A frame slot retains every resource referenced
/// by its command buffer until its own fence has signaled, including old maps.
class Gpu {
  public:
    explicit Gpu(bool portableTextures = false);
    ~Gpu();
    Gpu(const Gpu&) = delete;
    Gpu& operator=(const Gpu&) = delete;
    VkInstance instance{};
    VkDevice device{};
    VkPhysicalDevice physical{};
    VkQueue queue{};
    uint32_t family{};
    VkCommandBuffer cmd{};
    bool astc{}, signedWind{};
    std::string name;
    Texture image(uint32_t width, uint32_t height, VkFormat format, uint32_t levels = 1, uint32_t layers = 1,
                  uint32_t depth = 1, VkImageUsageFlags extra = 0);
    Texture target(uint32_t w, uint32_t h, VkFormat format, uint32_t levels = 1);
    Storage buffer(size_t size, VkBufferUsageFlags usage, const void* data = nullptr);
    Slice upload(const void* data, size_t size);
    template <class T> Slice uniform(const T& value) {
        static_assert(std::is_trivially_copyable_v<T>);
        return upload(&value, sizeof(value));
    }
    template <class T> Slice array(const std::vector<T>& value) {
        static_assert(std::is_trivially_copyable_v<T>);
        return upload(value.data(), value.size() * sizeof(T));
    }
    void begin();
    // Query only an already retired slot. Never stall a draw for profiling.
    void startTimer(int measuringHz = 0);
    double elapsedMS = 0;
    int elapsedHz = 0;
    void submit(bool wait = false, VkSemaphore acquire = VK_NULL_HANDLE, VkSemaphore ready = VK_NULL_HANDLE);
    void waitForFrame();
    int64_t completedMs = 0;
    void idle();
    void layout(const Texture& image, VkImageLayout next);
    void write(const Texture& image, Data bytes, uint32_t layer = 0, std::span<const size_t> offsets = {});
    void mipmaps(const Texture& image, uint32_t layer = 0);
    Storage read(const Texture& source);
    void copy(const Texture& source, const Texture& destination);
    void pass(const Targets& targets, VkExtent2D viewport = {}, uint32_t firstRow = 0, uint32_t rows = 0);
    void clearDepth(VkExtent2D extent);
    void endPass();
    void draw(Draw draw, const Bindings& bindings, uint32_t count = 3, uint32_t instances = 1,
              uint32_t first = 0, uint32_t base = 0, const Storage& indices = {});
    void bakeCloud(const Texture& image);
    void warm(Draw draw, VkFormat format, unsigned colors = 1);
    uint32_t frameIndex() const { return current; }

  private:
    VkPhysicalDeviceProperties properties{};
    VkPhysicalDeviceMemoryProperties memory{};
    VkPhysicalDeviceFeatures features{};
    VkPipelineCache cache{};
    uint32_t timestampBits{};
    bool timerFailed = false;
    VkDeviceSize align{};
    struct Slot {
        VkCommandPool pool{};
        VkCommandBuffer commands{};
        VkFence fence{};
        VkDescriptorPool descriptors{};
        VkQueryPool timer{};
        bool display = false;
        bool timed = false;
        int measuringHz = 0;
        Storage dynamic;
        size_t used{};
        std::vector<Texture> images;
        std::vector<Storage> buffers;
        std::vector<VkFramebuffer> framebuffers;
        void release(VkDevice device);
    };
    std::array<Slot, 2> frames;
    std::array<VkSampler, 6> samplers{};
    uint32_t current{};
    struct Pipeline {
        VkPipeline handle{};
        VkPipelineLayout layout{};
        VkDescriptorSetLayout descriptors{};
        uint64_t mask{};
    };
    std::unordered_map<std::string, Pipeline> pipelines;
    std::unordered_map<uint64_t, VkRenderPass> passes;
    VkRenderPass active{};
    Targets attachments;
    uint32_t colorCount{};
    VkFormat format{};
    uint32_t memoryType(uint32_t bits, VkMemoryPropertyFlags flags) const;
    void init();
    void shutdown();
    VkRenderPass renderPass(VkFormat format, bool depth, uint32_t colors, bool keepDepth = false);
    Pipeline& pipeline(Draw draw, VkFormat format, uint32_t colors);
    void bind(const Pipeline& pipeline, const Bindings& bindings, VkPipelineBindPoint point);
};
} // namespace earth
