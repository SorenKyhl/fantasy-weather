#include "scene.hpp"
#include <android/asset_manager_jni.h>
#include <android/log.h>
#include <android/native_window_jni.h>
#include <chrono>
#include <jni.h>

namespace earth {
using Window = std::unique_ptr<ANativeWindow, decltype(&ANativeWindow_release)>;
double timeNow() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
double utcNow() {
    return std::chrono::duration<double>(std::chrono::system_clock::now().time_since_epoch()).count();
}

// A SurfaceView can lose its native window on pause or while Flutter
// reparents it. Only presentation objects follow that lifetime. The scene,
// device and asset cache belong to the platform view.
class Display {
  public:
    explicit Display(Gpu& gpu) : g(gpu) {}
    double submitted = 0;
#ifndef NDEBUG
    // Private study only. Replace one actual VkResult at a time, without
    // asking the driver to hang or affecting any other app on the GPU.
    VkResult injected = VK_SUCCESS;
#endif
    ~Display() { reset(); }
    void set(ANativeWindow* next) {
        Window incoming(next, ANativeWindow_release);
        reset();
        window = std::move(incoming);
        if (!window) return;
        VkAndroidSurfaceCreateInfoKHR info{VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR};
        info.window = window.get();
        VK_CHECK(createHandle(surface, vkCreateAndroidSurfaceKHR, g.instance, &info, nullptr));
        VkBool32 supported = 0;
        VK_CHECK(vkGetPhysicalDeviceSurfaceSupportKHR(g.physical, g.family, surface, &supported));
        require(supported, "Vulkan queue cannot present to this SurfaceView");
        create();
    }
    bool draw(Scene& scene, const SceneFrame& frame, bool timing) {
        submitted = 0;
        if (!surface) return false;
        if (!chain && !create()) return false;
        g.begin();
        uint32_t id = 0;
        auto wait = acquire[g.frameIndex()];
        VkResult result;
        bool simulated = false;
#ifndef NDEBUG
        if (injected == VK_ERROR_SURFACE_LOST_KHR || injected == VK_ERROR_OUT_OF_DATE_KHR) {
            simulated = true;
            result = std::exchange(injected, VK_SUCCESS);
        } else
#endif
            result = vkAcquireNextImageKHR(g.device, chain, 16000000, wait, VK_NULL_HANDLE, &id);
        if (result != VK_SUCCESS && result != VK_SUBOPTIMAL_KHR) {
            if (result == VK_ERROR_DEVICE_LOST) VK_CHECK(result);
            g.submit();
            if (result == VK_TIMEOUT || result == VK_NOT_READY) return false;
            if (result == VK_ERROR_OUT_OF_DATE_KHR) {
                discard();
                return false;
            }
            checkVk(result, "vkAcquireNextImageKHR", simulated);
        }
        if (timing || scene.measuring()) g.startTimer(scene.measuring() ? scene.pacing.rate : 0);
        auto image = scene.engine->draw(frame, size.width, size.height, output);
        // The finish pass encodes to sRGB exactly once. A bitwise copy also
        // handles Android drivers which only advertise UNORM swap images.
        g.layout(image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
        VkImageMemoryBarrier b{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER};
        b.image = images[id];
        b.dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        b.srcQueueFamilyIndex = b.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
        b.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
        b.oldLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        b.newLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        vkCmdPipelineBarrier(g.cmd, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0,
                             nullptr, 0, nullptr, 1, &b);
        VkImageCopy copy{};
        copy.srcSubresource = copy.dstSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
        copy.extent = {size.width, size.height, 1};
        vkCmdCopyImage(g.cmd, image->handle, image->layout, images[id], b.newLayout, 1, &copy);
        b.oldLayout = b.newLayout;
        b.newLayout = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
        b.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        b.dstAccessMask = 0;
        vkCmdPipelineBarrier(g.cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, 0,
                             0, nullptr, 0, nullptr, 1, &b);
        g.submit(false, wait, ready[id]);
        submitted = timeNow();
        // Consume contacts only after vkQueueSubmit succeeds. A later loss
        // during present retains the queued event and the consumed cursor.
        scene.committed(frame, size.width / frame.view.size.x);
        VkPresentInfoKHR p{VK_STRUCTURE_TYPE_PRESENT_INFO_KHR};
        p.waitSemaphoreCount = 1;
        p.pWaitSemaphores = &ready[id];
        p.swapchainCount = 1;
        p.pSwapchains = &chain;
        p.pImageIndices = &id;
        auto presented = vkQueuePresentKHR(g.queue, &p);
#ifndef NDEBUG
        if (presented == VK_SUCCESS && injected == VK_ERROR_DEVICE_LOST) {
            simulated = true;
            presented = std::exchange(injected, VK_SUCCESS);
        }
#endif
        if (presented == VK_SUBOPTIMAL_KHR || presented == VK_ERROR_OUT_OF_DATE_KHR)
            discard();
        else
            checkVk(presented, "vkQueuePresentKHR", simulated);
        return presented != VK_ERROR_OUT_OF_DATE_KHR;
    }

  private:
    Gpu& g;
    Window window{nullptr, ANativeWindow_release};
    VkSurfaceKHR surface{};
    VkSwapchainKHR chain{};
    VkExtent2D size{};
    VkFormat output{};
    std::vector<VkImage> images;
    // CPU-slot fences guard acquisition. Presentation owns a separate
    // semaphore for each swap image until that particular image returns.
    std::array<VkSemaphore, 2> acquire{};
    std::vector<VkSemaphore> ready;
    void discard() {
        if (!chain) return;
        vkDeviceWaitIdle(g.device);
        for (auto& s : acquire) {
            vkDestroySemaphore(g.device, s, nullptr);
            s = VK_NULL_HANDLE;
        }
        for (auto s : ready)
            vkDestroySemaphore(g.device, s, nullptr);
        ready.clear();
        vkDestroySwapchainKHR(g.device, chain, nullptr);
        chain = VK_NULL_HANDLE;
    }
    void reset() {
        discard();
        if (surface) vkDestroySurfaceKHR(g.instance, surface, nullptr);
        surface = VK_NULL_HANDLE;
        window.reset();
    }
    bool create() {
        VkSurfaceCapabilitiesKHR caps{};
        VK_CHECK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(g.physical, surface, &caps));
        size = caps.currentExtent;
        if (size.width == UINT32_MAX) {
            size = {uint32_t(ANativeWindow_getWidth(window.get())),
                    uint32_t(ANativeWindow_getHeight(window.get()))};
        }
        if (!size.width || !size.height) return false;
        uint32_t count = 0;
        VK_CHECK(vkGetPhysicalDeviceSurfaceFormatsKHR(g.physical, surface, &count, nullptr));
        std::vector<VkSurfaceFormatKHR> formats(count);
        VK_CHECK(vkGetPhysicalDeviceSurfaceFormatsKHR(g.physical, surface, &count, formats.data()));
        VkFormat chosen = VK_FORMAT_UNDEFINED;
        for (auto& f : formats) {
            if (f.colorSpace != VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) continue;
            if (f.format == VK_FORMAT_R8G8B8A8_UNORM || f.format == VK_FORMAT_R8G8B8A8_SRGB) {
                output = VK_FORMAT_R8G8B8A8_SRGB;
                chosen = f.format;
                break;
            }
            if (f.format == VK_FORMAT_B8G8R8A8_UNORM || f.format == VK_FORMAT_B8G8R8A8_SRGB) {
                output = VK_FORMAT_B8G8R8A8_SRGB;
                chosen = f.format;
            }
        }
        require(chosen != VK_FORMAT_UNDEFINED && (caps.supportedUsageFlags & VK_IMAGE_USAGE_TRANSFER_DST_BIT),
                "Vulkan surface needs a standard 8-bit color destination");
        VkSwapchainCreateInfoKHR ci{VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR};
        ci.surface = surface;
        ci.minImageCount = std::max(3u, caps.minImageCount);
        if (caps.maxImageCount) ci.minImageCount = std::min(ci.minImageCount, caps.maxImageCount);
        ci.imageFormat = chosen;
        ci.imageColorSpace = VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
        ci.imageExtent = size;
        ci.imageArrayLayers = 1;
        ci.imageUsage = VK_IMAGE_USAGE_TRANSFER_DST_BIT;
        ci.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE;
        ci.preTransform = caps.currentTransform;
        ci.compositeAlpha = (caps.supportedCompositeAlpha & VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR)
                                ? VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR
                                : VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR;
        ci.presentMode = VK_PRESENT_MODE_FIFO_KHR;
        ci.clipped = VK_TRUE;
        VK_CHECK(createHandle(chain, vkCreateSwapchainKHR, g.device, &ci, nullptr));
        VK_CHECK(vkGetSwapchainImagesKHR(g.device, chain, &count, nullptr));
        images.resize(count);
        VK_CHECK(vkGetSwapchainImagesKHR(g.device, chain, &count, images.data()));
        ready.resize(count);
        VkSemaphoreCreateInfo s{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
        for (auto& v : ready)
            VK_CHECK(createHandle(v, vkCreateSemaphore, g.device, &s, nullptr));
        for (auto& v : acquire)
            VK_CHECK(createHandle(v, vkCreateSemaphore, g.device, &s, nullptr));
        __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Vulkan %s, %ux%u, ASTC %d, SNORM wind %d",
                            g.name.c_str(), size.width, size.height, g.astc, g.signedWind);
        return true;
    }
};

Reader assets(AAssetManager* manager) {
    return [manager](const std::string& name) {
        auto path = "flutter_assets/assets/" + name;
        std::unique_ptr<AAsset, decltype(&AAsset_close)> file(
            AAssetManager_open(manager, path.c_str(), AASSET_MODE_STREAMING), AAsset_close);
        if (!file) throw std::runtime_error("Missing asset " + name);
        Bytes bytes(AAsset_getLength64(file.get()));
        for (size_t i = 0; i < bytes.size();) {
            int n = AAsset_read(file.get(), bytes.data() + i, bytes.size() - i);
            require(n > 0, "Incomplete Flutter asset");
            i += n;
        }
        return bytes;
    };
}

struct Graphics {
    Gpu gpu;
    Renderer renderer;
    Display display;
    Graphics(bool portable, const Reader& read) : gpu(portable), renderer(gpu, read), display(gpu) {}
};

struct View {
    Reader read;
    bool portable;
    std::unique_ptr<Graphics> graphics;
    Scene scene;
    // Keep the encoded inputs only, one per layer. The CPU scene retains
    // the current observations and animation clocks across a GPU reset.
    std::map<std::string, Bytes> maps;
    struct Label {
        int key;
        V4 widths;
        Bytes pixels;
    };
    std::deque<Label> text;
    std::optional<cast::Stage::Snapshot> savedCast;
#ifndef NDEBUG
    VkResult fault = VK_SUCCESS;
    int remaining = 0, commands = 0, trigger = 0;
    bool armed = false, loseClock = false;
#endif
    bool study = false;
    int settled = 0, drops = -1, clouds = -1;
    bool sheet = false, compact = false;
    int rate = 0;
    double pressureUntil = 0, nextFrame = 0;
    View(AAssetManager* a, const Json& draft, const Json& spec)
        : read(assets(a)), portable(spec.value("portableTextures", false)),
          graphics(std::make_unique<Graphics>(portable, read)), scene(draft, spec, timeNow()) {
        scene.engine = &graphics->renderer;
        study = !spec.empty();
#ifndef NDEBUG
        if (study && spec.contains("injectLoss")) {
            auto& injection = spec.at("injectLoss");
            const auto& kind = injection.at("kind");
            if (kind == "device")
                fault = VK_ERROR_DEVICE_LOST;
            else if (kind == "surface")
                fault = VK_ERROR_SURFACE_LOST_KHR;
            else if (kind == "outdated")
                fault = VK_ERROR_OUT_OF_DATE_KHR;
            else if (kind == "clock")
                loseClock = true;
            trigger = injection.at("commands");
            remaining = injection.value("count", 1);
        }
#endif
        // Match the optional CastReel clock in the simulator. Game builds
        // cannot supply a spec and always use presentation timestamps.
        if (study && spec.contains("env")) {
            const auto& env = spec.at("env");
            if (env.contains("CAST_TIME")) {
                cast::Stage::Study cue{env.at("CAST_TIME").get<double>(),
                                       env.value("CAST_REDUCED", 0) == 1,
                                       env.value("CAST_DEMO", "on") == "flat",
                                       {}};
                if (env.contains("CAST_ACTION"))
                    cue.move = cast::Move(choice(env.at("CAST_ACTION"), cast::moves));
                graphics->renderer.stage.study = cue;
            }
        }
    }
    void requestRate(Json& events) {
        if (rate == scene.pacing.rate) return;
        rate = scene.pacing.rate;
        nextFrame = 0;
        events.push_back(Json::array({"_rate", rate}));
    }
    void replaceDevice() {
        if (!savedCast) savedCast = graphics->renderer.stage.snapshot();
        scene.engine = nullptr;
        // Destroy the old swapchain, all device children and the device in
        // that order. Never keep two sets of full-size textures resident.
        graphics.reset();
        graphics = std::make_unique<Graphics>(portable, read);
        auto& renderer = graphics->renderer;
        renderer.stage.restore(*savedCast);
        for (auto& [layer, bytes] : maps)
            renderer.map(layer, Weather::decode(layer, bytes));
        for (auto& label : text)
            renderer.ink(label.key, label.widths, label.pixels);
        scene.engine = &renderer;
        savedCast.reset();
        scene.requestAnchors();
        rate = settled = 0;
        nextFrame = 0;
        if (study)
            __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Device restored, %zu maps, %zu stamps",
                                maps.size(), text.size());
    }
};
Bytes readBytes(JNIEnv* env, jbyteArray data) {
    if (!data) return {};
    Bytes bytes(env->GetArrayLength(data));
    env->GetByteArrayRegion(data, 0, bytes.size(), reinterpret_cast<jbyte*>(bytes.data()));
    return bytes;
}
jbyteArray reply(JNIEnv* env, const Json& json) {
    auto result = json.dump();
    auto buffer = env->NewByteArray(result.size());
    if (buffer)
        env->SetByteArrayRegion(buffer, 0, result.size(), reinterpret_cast<const jbyte*>(result.data()));
    return buffer;
}
template <class F> auto protect(JNIEnv* env, F f) -> decltype(f()) {
    try {
        return f();
    } catch (const GraphicsLoss& loss) {
        auto type = env->FindClass("com/mcmackmedia/fantasysnowfall/GraphicsLoss");
        const bool device = loss.result == VK_ERROR_DEVICE_LOST;
        if (type) {
            const char* reason = loss.result == VK_TIMEOUT ? "timeout"
                                 : loss.simulated          ? (device ? "device_test" : "surface_test")
                                                           : (device ? "device" : "surface");
            env->ThrowNew(type, reason);
        }
        return decltype(f())();
    } catch (const std::exception& e) {
        __android_log_print(ANDROID_LOG_ERROR, "Snowfall", "%s", e.what());
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
        return decltype(f())();
    }
}
} // namespace earth
using namespace earth;
#define JNI(name) Java_com_mcmackmedia_fantasysnowfall_Vulkan_##name
extern "C" JNIEXPORT jlong JNICALL JNI(create)(JNIEnv* env, jobject, jobject manager, jbyteArray draft,
                                               jbyteArray spec) {
    return protect(env, [&] {
        return reinterpret_cast<jlong>(new View(AAssetManager_fromJava(env, manager),
                                                Json::parse(readBytes(env, draft)),
                                                Json::parse(readBytes(env, spec))));
    });
}
extern "C" JNIEXPORT void JNICALL JNI(destroy)(JNIEnv*, jobject, jlong ptr) {
    delete reinterpret_cast<View*>(ptr);
}
extern "C" JNIEXPORT void JNICALL JNI(replaceDevice)(JNIEnv* env, jobject, jlong ptr) {
    protect(env, [&] { reinterpret_cast<View*>(ptr)->replaceDevice(); });
}
extern "C" JNIEXPORT jlong JNICALL JNI(completedMs)(JNIEnv*, jobject, jlong ptr) {
    return reinterpret_cast<View*>(ptr)->graphics->gpu.completedMs;
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(sceneContext)(JNIEnv* env, jobject, jlong ptr) {
    return protect(env, [&] { return reply(env, reinterpret_cast<View*>(ptr)->scene.faultContext()); });
}
extern "C" JNIEXPORT void JNICALL JNI(surface)(JNIEnv* env, jobject, jlong ptr, jobject surface, jfloat w,
                                               jfloat h) {
    protect(env, [&] {
        auto& v = *reinterpret_cast<View*>(ptr);
        if (!surface && !v.graphics) return;
        auto window = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
        if (surface && !window) throw GraphicsLoss(VK_ERROR_SURFACE_LOST_KHR, "No window");
        v.graphics->display.set(window);
        v.nextFrame = 0;
        v.rate = 0;
        if (surface) v.scene.resize(V2{w, h}, timeNow());
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(command)(JNIEnv* env, jobject, jlong ptr, jbyteArray packet,
                                                     jbyteArray data, jbyteArray original, jboolean reduced) {
    return protect(env, [&] {
        auto& v = *reinterpret_cast<View*>(ptr);
        v.scene.reduced = reduced;
        auto call = Json::parse(readBytes(env, packet));
        auto take = [&] {
            auto events = v.scene.takeEvents();
            if (v.scene.pacing.active()) v.requestRate(events);
            return events;
        };
        try {
            v.settled = 0;
            v.nextFrame = 0;
            auto result = v.scene.command(call.at(0), call.at(1), timeNow(), utcNow(), readBytes(env, data));
            if (original && call.at(0) == "map")
                v.maps[call.at(1).at("layer").get<std::string>()] = readBytes(env, original);
#ifndef NDEBUG
            if (v.study && call.at(0) != "attach") ++v.commands;
#endif
            return reply(env, {{"value", result}, {"events", take()}});
        } catch (const Error& e) {
            return reply(env, {{"code", e.code}, {"message", e.what()}, {"events", take()}});
        }
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(input)(JNIEnv* env, jobject, jlong ptr, jfloat x, jfloat y,
                                                   jfloat span, jfloat angle, jint count, jdouble time,
                                                   jboolean moved, jboolean cancelled) {
    return protect(env, [&]() -> jbyteArray {
        auto& v = *reinterpret_cast<View*>(ptr);
        v.nextFrame = 0;
        v.scene.touch({V2{x, y}, span, time, count, angle, bool(cancelled), bool(moved)});
        // A lift can coincide with the last vsync before backgrounding.
        // Send its events without waiting for another drawable.
        if (count && !cancelled && v.rate == v.scene.pacing.rate) return nullptr;
        auto events = v.scene.takeEvents();
        v.requestRate(events);
        return events.empty() ? nullptr : reply(env, events);
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(loadFailure)(JNIEnv* env, jobject, jlong ptr, jstring source,
                                                         jstring reason) {
    return protect(env, [&]() -> jbyteArray {
        auto& scene = reinterpret_cast<View*>(ptr)->scene;
        auto text = [&](jstring key) {
            const char* value = env->GetStringUTFChars(key, nullptr);
            if (!value) return std::string{};
            std::string result(value);
            env->ReleaseStringUTFChars(key, value);
            return result;
        };
        scene.loadFailed(text(source), text(reason), timeNow());
        auto events = scene.takeEvents();
        return events.empty() ? nullptr : reply(env, events);
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(interrupted)(JNIEnv* env, jobject, jlong ptr) {
    return protect(env, [&]() -> jbyteArray {
        auto& scene = reinterpret_cast<View*>(ptr)->scene;
        scene.interrupted();
        auto events = scene.takeEvents();
        return events.empty() ? nullptr : reply(env, events);
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(pause)(JNIEnv* env, jobject, jlong ptr) {
    return protect(env, [&]() -> jbyteArray {
        auto& scene = reinterpret_cast<View*>(ptr)->scene;
        scene.pause(timeNow());
        auto events = scene.takeEvents();
        return events.empty() ? nullptr : reply(env, events);
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(power)(JNIEnv* env, jobject, jlong ptr, jint thermal,
                                                   jboolean saving, jint maximum, jboolean resume) {
    return protect(env, [&]() -> jbyteArray {
        auto& v = *reinterpret_cast<View*>(ptr);
        double now = timeNow();
        v.scene.power(thermal, saving, maximum, now, resume);
        auto events = v.scene.takeEvents();
        if (v.scene.pacing.active()) v.requestRate(events);
        return events.empty() ? nullptr : reply(env, events);
    });
}
extern "C" JNIEXPORT jbyteArray JNICALL JNI(frame)(JNIEnv* env, jobject, jlong ptr, jdouble time,
                                                   jboolean reduced, jint maxHz, jboolean awaitingFrame) {
    return protect(env, [&]() -> jbyteArray {
        auto& v = *reinterpret_cast<View*>(ptr);
        if (time + .0015 < v.nextFrame) return nullptr;
        auto& clock = v.scene.pacing;
        clock.maximum = maxHz;
        v.scene.reduced = reduced;
        auto frame = v.scene.step(time, utcNow(), time < v.pressureUntil);
        auto& graphics = *v.graphics;
#ifndef NDEBUG
        if (v.remaining > 0 && (v.armed || (v.commands >= v.trigger && v.settled >= 2))) {
            v.armed = true;
            --v.remaining;
            if (v.loseClock) {
                __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Study inject lost clock");
                return reply(env, Json::array({Json::array({"_stall", nullptr})}));
            }
            graphics.display.injected = v.fault;
            __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Study inject VkResult %d", int(v.fault));
        }
#endif
        bool shown = graphics.display.draw(v.scene, frame, v.scene.probe.has_value() || clock.maximum >= 120);
        if (graphics.display.submitted) {
            clock.observe(graphics.gpu.elapsedMS, time, graphics.gpu.elapsedHz);
            if (v.scene.probe)
                v.scene.probe->submit(time, graphics.display.submitted, graphics.gpu.elapsedMS, clock.rate);
        }
        if (shown && awaitingFrame) graphics.gpu.waitForFrame();
        auto& tiles = graphics.renderer.tiles;
        if (std::exchange(tiles.invalidIndex, false)) v.scene.loadFailed("tile_local", "invalid", time);
        if (tiles.failedLocal)
            v.scene.loadFailed("tile_local", "decode", time, std::exchange(tiles.failedLocal, 0));
        v.scene.frameBudget(time, graphics.display.submitted != 0, graphics.gpu.elapsedMS,
                            std::exchange(graphics.gpu.elapsedHz, 0));
        auto events = v.scene.takeEvents();
        if (shown && awaitingFrame) events.push_back(Json::array({"_presented", nullptr}));
        v.requestRate(events);
        if (v.compact != frame.lighting.compact) {
            v.compact = frame.lighting.compact;
            events.push_back(Json::array({"_compact", v.compact}));
        }
        // Carry the fractional phase across ticks (e.g. 60 requested on
        // a 90 Hz screen). Never attempt to catch up a backlog after pause.
        double period = 1. / clock.rate;
        v.nextFrame = std::max(time - period, v.nextFrame) + period;
        if (v.nextFrame <= time) v.nextFrame = time + period;
        for (auto& t : tiles.requests)
            events.push_back(Json::array({"_mapTile", Json::array({t.layer, t.z, t.x, t.y})}));
        tiles.requests.clear();
        auto& stage = graphics.renderer.stage;
        for (auto& name : stage.requests)
            events.push_back(Json::array({"_poster", name}));
        stage.requests.clear();
        if (v.study) {
            if (v.sheet != v.scene.sheetActive || v.drops != frame.air.drops ||
                v.clouds != frame.air.clouds) {
                v.sheet = v.scene.sheetActive;
                v.drops = frame.air.drops;
                v.clouds = frame.air.clouds;
                __android_log_print(ANDROID_LOG_INFO, "Snowfall",
                                    "Air at %.6f, sheet %d, %d clouds, %d particles", time, int(v.sheet),
                                    v.clouds, v.drops);
            }
            if (!shown || !tiles.settled() || !stage.loaded() || v.scene.moving())
                v.settled = 0;
            else if (v.settled < 2 && ++v.settled == 2) {
                __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Cast %zu skinned, %zu still, %u triangles",
                                    stage.figures(), stage.flat(), stage.triangles);
                __android_log_print(ANDROID_LOG_INFO, "Snowfall", "Earth frame settled, %d detail, %d remote",
                                    tiles.detailCount(), tiles.pageCount());
                __android_log_print(ANDROID_LOG_INFO, "Snowfall",
                                    "Local air %d cells, %d clouds, %d drops, flash %.5f", frame.air.rendered,
                                    frame.air.clouds, frame.air.drops, frame.air.flash.w);
            }
        }
        return events.empty() ? nullptr : reply(env, events);
    });
}

extern "C" JNIEXPORT jbyteArray JNICALL JNI(decodeTile)(JNIEnv* env, jobject, jint layer, jint z, jint x,
                                                        jint y, jbyteArray bytes) {
    if (z < 6 || z > 11 || layer < 0 || layer > 2) return nullptr;
    try {
        auto decoded = MapTile(layer, z, x, y).decode(readBytes(env, bytes));
        auto result = env->NewByteArray(decoded.size());
        if (result)
            env->SetByteArrayRegion(result, 0, decoded.size(), reinterpret_cast<jbyte*>(decoded.data()));
        return result;
    } catch (const std::exception&) {
        return nullptr;
    }
}
extern "C" JNIEXPORT void JNICALL JNI(tile)(JNIEnv* env, jobject, jlong ptr, jint layer, jint z, jint x,
                                            jint y, jbyteArray pixels) {
    protect(env, [&] {
        reinterpret_cast<View*>(ptr)->graphics->renderer.tiles.receive(MapTile(layer, z, x, y),
                                                                       readBytes(env, pixels), timeNow());
    });
}
extern "C" JNIEXPORT void JNICALL JNI(pressure)(JNIEnv* env, jobject, jlong ptr) {
    protect(env, [&] {
        auto& v = *reinterpret_cast<View*>(ptr);
        v.pressureUntil = timeNow() + 2;
        v.graphics->renderer.tiles.pressure(timeNow());
        v.graphics->renderer.stage.pressure();
    });
}

extern "C" JNIEXPORT jbyteArray JNICALL JNI(decodeMap)(JNIEnv* env, jobject, jstring key, jbyteArray bytes) {
    auto raw = env->GetStringUTFChars(key, nullptr);
    if (!raw) return nullptr;
    std::string layer = raw;
    env->ReleaseStringUTFChars(key, raw);
    try {
        auto decoded = Weather::decode(layer, readBytes(env, bytes));
        auto result = env->NewByteArray(decoded.size());
        if (result && !decoded.empty())
            env->SetByteArrayRegion(result, 0, decoded.size(), reinterpret_cast<jbyte*>(decoded.data()));
        return result;
    } catch (const std::exception&) {
        return nullptr;
    }
}
extern "C" JNIEXPORT void JNICALL JNI(ink)(JNIEnv* env, jobject, jlong ptr, jint key, jfloatArray widths,
                                           jbyteArray pixels) {
    protect(env, [&] {
        require(env->GetArrayLength(widths) == 4, "Incomplete labels");
        V4 spans{};
        env->GetFloatArrayRegion(widths, 0, 4, reinterpret_cast<float*>(&spans));
        auto& v = *reinterpret_cast<View*>(ptr);
        auto bytes = readBytes(env, pixels);
        v.graphics->renderer.ink(key, spans, bytes);
        v.text.push_back({key, spans, std::move(bytes)});
        if (v.text.size() > 2) v.text.pop_front();
    });
}

extern "C" JNIEXPORT void JNICALL JNI(poster)(JNIEnv* env, jobject, jlong ptr, jstring key, jint width,
                                              jint height, jbyteArray data) {
    protect(env, [&] {
        const char* raw = env->GetStringUTFChars(key, nullptr);
        if (!raw) return;
        std::string name(raw);
        env->ReleaseStringUTFChars(key, raw);
        auto& v = *reinterpret_cast<View*>(ptr);
        v.graphics->renderer.stage.poster(v.graphics->gpu, name, width, height, readBytes(env, data));
    });
}
