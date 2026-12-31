#include "renderer.hpp"
#include <cstring>
namespace earth {
constexpr auto hdrFormat = VK_FORMAT_R16G16B16A16_SFLOAT;

Frame SceneFrame::uniforms(uint32_t width, uint32_t height) const {
    Projection p = view.scaled(V2{float(width), float(height)});
    auto enabled = [&](const char* flag) -> float { return on(flag) ? 1 : 0; };
    Frame f{};
    f.screen = V4{p.size.x, p.size.y, p.focal, seconds};
    f.eye = vec4(p.eye, enabled("cityBars") * std::min(.17f, .22f * std::min(p.size.x, p.size.y) / p.size.y));
    f.forward = vec4(p.forward, std::min(1.f, p.size.x / (3 * view.size.x)));
    f.right = vec4(p.right, 6 + pose.longitude * (6 / pi));
    f.up = vec4(p.up, 3 - pose.latitude * (6 / pi));
    f.sun = vec4(sunDirection(utc), enabled("goes"));
    f.surface = V4{enabled("terrain"), enabled("water"), enabled("night"), enabled("atmosphere")};
    f.clouds = V4{enabled("clouds"), enabled("shadows"), enabled("drift"), pose.zoom};
    f.weather = V4{enabled("radar"), enabled("lightning"), enabled("fresnel"), enabled("limb")};
    f.geometry = V4{p.center.x, p.center.y, enabled("parallax"), enabled("crests")};
    f.layers = V4{enabled("fineClouds"), enabled("twilight"), enabled("sunset"), 0};
    float controls =
        clean ? 0 : ramp(1.18f, 1.65f, pose.zoom) * (1 - ramp(0, .17f, length(p.center / p.size - .5f)));
    f.optics = V4{enabled("rayleigh"), enabled("mie"), enabled("aerial"), controls * (1 - comparison)};
    f.comparison.x = comparison;
    f.post = V4{enabled("bloom"), enabled("stars"), enabled("vignette"), enabled("tone")};
    return f;
}

Renderer::Renderer(Gpu& gpu, Reader assets)
    : tiles(assets), stage(assets), gpu(gpu), read(std::move(assets)) {
    auto& t = planet.textures;
    auto jpg = [&](const char* file) { return grayTexture(gpu, Pixels::decode(read(file), 1)); };
    gpu.begin();
    t[0] = astcTexture(gpu, unpack(read("earth/day.ktx.lzfse"), 12 * 1024 * 1024), true, 4096, 2048);
    t[1] = astcTexture(gpu, unpack(read("earth/relief.ktx.lzfse"), 12 * 1024 * 1024), false, 4096, 2048);
    t[2] = jpg("earth/depth.jpg");
    t[3] = jpg("earth/night.jpg");
    t[4] = gpu.target(384, 96, hdrFormat);
    gpu.pass({t[4]});
    gpu.draw({"sunlight"}, {});
    gpu.endPass();
    gpu.submit(true);
    gpu.begin();
    t[5] = clouds(gpu, Pixels::decode(read("weather/infrared.jpg"), 1, 4096, 2048), false);
    t[6] = jpg("earth/variation.jpg");
    t[7] = grayTexture(gpu, radar(Pixels::decode(read("weather/radar.png"), 4, 2048, 1024)));
    t[14] = clouds(gpu, Pixels::decode(read("weather/goes.jpg"), 1, 4096, 2048), true);
    t[20] = jpg("earth/cloud-relief.jpg");
    recent = lightning(Pixels::decode(read("weather/lightning.png"), 4, 2048, 1024));
    storm = gpu.image(128, 96, VK_FORMAT_R8_UNORM, 1, 1, 48);
    gpu.bakeCloud(storm);
    radiance = gpu.target(512, 384, hdrFormat);
    gpu.layout(radiance, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    t[8] = t[15] = gpu.image(1, 1, VK_FORMAT_R8G8B8A8_UNORM, 1, 6);
    gpu.layout(t[8], VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    for (int i = 16; i <= 19; ++i)
        t[i] = t[0];
    gpu.submit(true);
    gpu.warm({"planet", "fullscreen", Blend::opaque, Depth::planet}, hdrFormat);
    for (auto name : {"extractBloom", "bloomX", "bloomY"})
        gpu.warm({name}, hdrFormat);
}

// Replacement bytes have already been decoded on the asset worker. Bind
// only complete images. The previous descriptor remains valid in flight.
void Renderer::map(std::string_view layer, Data pixels) {
    if (layer == "lightning") {
        validate(pixels.size() % sizeof(V3) == 0 && pixels.size() <= 32769 * sizeof(V3));
        recent.resize(pixels.size() / sizeof(V3));
        if (!recent.empty()) std::memcpy(recent.data(), pixels.data(), pixels.size());
        return;
    }
    lastSky.reset();
    bool grid = layer == "wind", ir = layer == "clouds" || layer == "goes";
    validate(grid || ir || layer == "radar");
    validate(pixels.size() == (grid ? 360 * 181 * 4 : ir ? 4096 * 2048 : 2048 * 1024));
    gpu.begin();
    try {
        if (grid) {
            auto next =
                gpu.image(360, 181, gpu.signedWind ? VK_FORMAT_R16G16_SNORM : VK_FORMAT_R16G16_SFLOAT);
            if (gpu.signedWind) {
                gpu.write(next, pixels);
            } else {
                // Preserve the normalized components and bilinear sampler on
                // GPUs that cannot filter signed-normalized 16-bit images.
                std::vector<_Float16> half(pixels.size() / sizeof(int16_t));
                for (size_t i = 0; i < half.size(); ++i) {
                    int16_t component;
                    std::memcpy(&component, pixels.data() + 2 * i, 2);
                    half[i] = _Float16(std::max(-1.f, component / 32767.f));
                }
                gpu.write(next, Data(reinterpret_cast<const uint8_t*>(half.data()), pixels.size()));
            }
            wind = next;
        } else if (ir) {
            auto next = clouds(gpu, Pixels{4096, 2048, Bytes(pixels.begin(), pixels.end())}, layer == "goes");
            planet.textures[layer == "goes" ? 14 : 5] = next;
        } else
            planet.textures[7] = grayTexture(gpu, Pixels{2048, 1024, Bytes(pixels.begin(), pixels.end())});
    } catch (const GraphicsLoss&) {
        throw;
    } catch (...) {
        gpu.submit();
        throw;
    }
    gpu.submit();
}

void Renderer::drawWeather(const SceneFrame& scene, Bindings b) {
    b.textures[0] = radiance;
    gpu.draw({"patchFragment", "patchVertex", Blend::preserveEmission, Depth::test, true}, b, 4,
             scene.towers.size());
    for (unsigned i = 0; i < scene.air.cells.size(); ++i) {
        auto& cell = scene.air.cells[i];
        auto base = i << 11;
        int count = cell.drops();
        if (count > 0) {
            gpu.draw({"dropFragment", "dropVertex", Blend::preserveEmission, Depth::test, true}, b, 4, count,
                     0, base);
            if (cell.style.y == 1 && cell.levels.x > 0)
                gpu.draw({"splashFragment", "splashVertex", Blend::preserveEmission, Depth::test, true}, b, 4,
                         4 * std::min(64, count), 0, base);
        }
        if (cell.style.y == 1 && cell.clock.y > 0)
            gpu.draw({"boltFragment", "boltVertex", Blend::premultiplied, Depth::test, true}, b, 4,
                     28 + 6 * 11, 0, base);
    }
}

void Renderer::ink(int key, V4 widths, Data pixels) {
    require(pixels.size() == 576 * 312 * 4, "Invalid text atlas");
    auto image = gpu.image(576, 312, VK_FORMAT_R8G8B8A8_SRGB);
    gpu.begin();
    gpu.write(image, pixels);
    gpu.submit();
    stamps.push_front({key, widths, image});
    if (stamps.size() > 2) stamps.pop_back();
}

int Renderer::labelAt(V2 point, const Labels& labels) const {
    if (labels.alpha <= 0 || labels.bars.size() < 2) return -1;
    auto stamp = std::find_if(stamps.begin(), stamps.end(), [&](auto& s) { return s.key == labels.key; });
    if (stamp == stamps.end()) return -1;
    auto boxes = labels.boxes(stamp->widths);
    for (size_t i = 0; i < boxes.size(); ++i) {
        auto b = boxes[i];
        if (point.x >= b.x && point.x < b.x + b.z && point.y >= b.y && point.y < b.y + b.w)
            return labels.bars[i % 2].id;
    }
    return -1;
}

void Renderer::drawLabels(const Labels& labels, V2 pixels, Bindings ink, bool masked) {
    auto stamp = std::find_if(stamps.begin(), stamps.end(), [&](auto& s) { return s.key == labels.key; });
    if (stamp == stamps.end() || labels.alpha <= 0) return;
    auto boxes = labels.boxes(stamp->widths);
    if (boxes.size() != 4) return;
    auto scale = pixels / labels.view.size;
    std::array<V4, 8> quads{};
    for (int i = 0; i < 4; ++i) {
        V4 box = boxes[i];
        quads[2 * i] = V4{roundf(box.x * scale.x) / pixels.x, roundf(box.y * scale.y) / pixels.y,
                          box.z * scale.x / pixels.x, box.w * scale.y / pixels.y};
        quads[2 * i + 1] = V4{0, i * .25f, stamp->widths[i] / 192, .25f};
    }
    ink.buffers[42] = gpu.uniform(quads);
    ink.buffers[43] = gpu.uniform(labels.alpha);
    ink.textures[0] = stamp->image;
    gpu.draw({masked ? "maskedText" : "duelTextFragment", "duelTextVertex", Blend::preserveEmission,
              Depth::none, true},
             ink, 4, 4);
}

void Renderer::resize(uint32_t w, uint32_t h, VkFormat fmt) {
    if (output && output->width == w && output->height == h && output->format == fmt) return;
    require(w > 0 && h > 0 && w <= 8192 && h <= 8192, "Unexpected viewport");
    lastSky.reset();
    prior.reset();
    hdr = gpu.target(w, h, hdrFormat);
    depth = gpu.target(w, h, VK_FORMAT_D32_SFLOAT);
    glow = gpu.target((w + 3) / 4, (h + 3) / 4, hdrFormat);
    scratch = gpu.target(glow->width, glow->height, hdrFormat);
    output = gpu.target(w, h, fmt);
}

// Share distant illumination with the Flutter game, including the
// stationary five-band relight. Radar and local weather remain live.
static bool sameGrid(const Frame& old, const Frame& f) {
    auto same = [](V4 a, V4 b) { return std::memcmp(&a, &b, sizeof(V4)) == 0; };
    return f.clouds.w <= 6 && f.quality.w == 1 && same(f.quality, old.quality) && same(f.eye, old.eye) &&
           same(f.forward, old.forward) && same(f.right, old.right) && same(f.up, old.up) &&
           same(f.geometry, old.geometry) && same(f.surface, old.surface) && same(f.clouds, old.clouds) &&
           same(f.layers, old.layers) && same(f.optics, old.optics) && f.sun.w == old.sun.w;
}

bool Renderer::prepareLight(const SceneFrame& scene, Frame& f, Bindings& world) {
    auto q = scene.lighting;
    bool moving = q.shared && q.viewport < 1 && q.sky == 1;
    bool landscape = moving || q.ground > 0;
    bool fading = !moving && landscape && q.ground < 1;
    bool matched = q.shared && (moving || q.ground == 1);
    uint32_t w = std::min(hdr->width, uint32_t(std::max(1.f, roundf(scene.view.size.x * 2))));
    uint32_t h = std::min(hdr->height, uint32_t(std::max(1.f, roundf(scene.view.size.y * 2))));
    if (!q.sky || (!landscape && !f.surface.w && !f.clouds.x) || (!matched && w >= hdr->width)) {
        sky.clear();
        lastSky.reset();
        return false;
    }
    if (sky.empty() || sky.front()->width != w || sky.front()->height != h) {
        sky.clear();
        lastSky.reset();
    }
    size_t count = fading ? 4 : 3;
    if (sky.size() > count) sky.resize(count);
    try {
        while (sky.size() < count)
            sky.push_back(gpu.target(w, h, sky.size() == 2 ? VK_FORMAT_R8G8B8A8_UNORM : hdrFormat));
    } catch (const GraphicsLoss&) {
        throw;
    } catch (const std::exception&) {
        // A memory-constrained device can still use inline lighting.
        sky.clear();
        lastSky.reset();
        return false;
    }
    float scale = moving ? q.viewport : 1;
    uint32_t cols = std::max(1u, uint32_t(roundf(w * scale)));
    uint32_t rows = std::max(1u, uint32_t(roundf(h * scale)));
    f.quality = V4{float(cols), float(rows), q.sky, moving ? 1.f : q.ground};
    auto light = world;
    for (size_t i = 0; i < count; ++i)
        world.textures[16 + i] = sky[i];
    uint32_t first = 0, end = rows;
    double elapsed = f.screen.w - lastLight;
    if (q.shared && !moving && lastSky && sameGrid(*lastSky, f) && elapsed >= 0 && elapsed <= .12 &&
        rows >= 5) {
        if (elapsed < .030) return false;
        first = band * rows / 5;
        end = (band + 1) * rows / 5;
        band = (band + 1) % 5;
    } else
        band = 0;
    lastLight = f.screen.w;
    light.buffers[32] = gpu.uniform(f);
    Targets targets{sky[0], {}, moving ? sky[2] : sky[1]};
    if (!moving) targets.third = sky[2];
    if (fading) targets.fourth = sky[3];
    gpu.pass(targets, {cols, rows}, first, end - first);
    gpu.draw({moving ? "prepare" : fading ? "skyTransition" : landscape ? "skyPass" : "skyOnly"}, light);
    gpu.endPass();
    if (q.shared && !moving)
        lastSky = f;
    else
        lastSky.reset();
    return moving;
}

Texture Renderer::draw(const SceneFrame& scene, uint32_t width, uint32_t height, VkFormat fmt) {
    resize(width, height, fmt);
    stage.sample(gpu, scene.time, scene.view, scene.reduced, scene.hot);
    Frame f = scene.uniforms(width, height);
    f.flash = flash(recent, scene.seconds);
    if (scene.air.flash.w > 0) {
        f.flash = scene.air.flash;
        f.weather.y = 1;
        f.layers.w = Cities::unit(scene.pose.zoom);
    }
    Bindings b = planet;
    Pyramid footprint{scene.view.scaled(V2{float(width), float(height)}), f.sun.xyz, scene.on("night"),
                      scene.pose.zoom};
    tiles.encode(gpu, b, scene.pose, footprint, scene.on("detail"), scene.on("network"), scene.time,
                 scene.lighting.ground);
    bool prepared = prepareLight(scene, f, b);
    Frame native = f;
    VkExtent2D raster{width, height};
    float density = width / scene.view.size.x;
    if (prepared && density > 1.65f) {
        float weight = clamp((1 - scene.lighting.viewport) / .375f);
        float ratio = 1 - (1 - 1.65f / density) * weight;
        raster.width = std::max(1u, uint32_t(roundf(width * ratio)));
        raster.height = std::max(1u, uint32_t(roundf(height * ratio)));
        auto scaled = scene.view.scaled(V2{float(width), float(height)})
                          .scaled(V2{float(raster.width), float(raster.height)});
        f.screen.xyz = V3{scaled.size.x, scaled.size.y, scaled.focal};
        f.geometry.xy = scaled.center;
        f.forward.w *= scaled.focal / native.screen.z;
    }
    b.buffers[32] = gpu.uniform(f);
    auto count = uint32_t(scene.towers.size());
    if (count) {
        b.buffers[36] = gpu.array(scene.towers);
        b.buffers[37] =
            scene.air.cells.empty() ? gpu.array(std::vector<Cell>(count)) : gpu.array(scene.air.cells);
        b.buffers[38] = gpu.uniform(scene.air.indices);
        b.buffers[39] = gpu.uniform(scene.segment);
        if (scene.air.clouds) {
            auto ray = b;
            ray.textures[0] = storm;
            gpu.pass({radiance});
            gpu.draw({"cloudRayFragment", "cloudRayVertex", Blend::opaque, Depth::none, true}, ray, 4,
                     scene.air.clouds);
            gpu.endPass();
        }
    }
    const bool foreground = stage.hasForeground();
    const bool masked = foreground && (!scene.markers.empty() || scene.labels || prior);
    gpu.pass({.color = hdr, .depth = depth, .keepDepth = masked}, raster);
    if (prepared) {
        auto lit = b;
        lit.textures[0] = sky[0];
        lit.textures[1] = sky[2];
        gpu.draw({"scenery", "fullscreen", Blend::opaque, Depth::planet}, lit);
    } else
        gpu.draw({"planet", "fullscreen", Blend::opaque, Depth::planet}, b);
    if (scene.on("wind") && wind) {
        auto flow = b;
        flow.textures[0] = wind;
        auto seeds = uint32_t(std::min(42000.f, 6400 * scene.pose.zoom + 512));
        gpu.draw({"windFragment", "windVertex", Blend::preserveEmission, Depth::test, true}, flow, 4, seeds);
    }
    if (stage.figures()) stage.draw(gpu, b, false);
    if (count) {
        gpu.draw({"barSolid", "barVertex", Blend::opaque, Depth::solid}, b, 72, count);
        if (std::any_of(scene.air.cells.begin(), scene.air.cells.end(),
                        [](auto& c) { return c.flow.z * c.levels.y > 0 && c.style.y == 1; }))
            gpu.draw({"frostFragment", "frostVertex", Blend::preserveEmission, Depth::solid}, b, 32 * 4 * 6,
                     count);
        gpu.draw({"barReference", "barVertex", Blend::preserveEmission, Depth::test}, b, 36, count, 72);
        if (scene.arc && scene.arc->style.x > 0) {
            b.buffers[40] = gpu.uniform(*scene.arc);
            bool ghost = scene.arc->summit.w > scene.arc->extensionBase.w;
            gpu.draw({"levelFragment", "levelVertex", Blend::preserveEmission, Depth::test, true}, b, 194,
                     ghost ? 2 : 1);
        }
        if (scene.air.rendered) drawWeather(scene, b);
    }
    if (foreground) {
        // Preserve the HDR scene and let hands, gauge and actor occlude one another independently.
        gpu.clearDepth(raster);
        stage.draw(gpu, b, true);
    }
    gpu.endPass();
    if (prepared) {
        f = native;
        f.comparison.y = raster.width;
        f.comparison.z = raster.height;
        b.buffers[32] = gpu.uniform(f);
    }
    auto post = [&](const char* name, const Texture& target, const Texture& input) {
        b.textures[0] = input;
        gpu.pass({target});
        gpu.draw({name}, b);
        gpu.endPass();
    };
    if (f.post.x > 0) {
        post("extractBloom", glow, hdr);
        post("bloomX", scratch, glow);
        post("bloomY", glow, scratch);
    }
    b.textures[0] = hdr;
    b.textures[1] = f.post.x > 0 ? glow : hdr;
    gpu.pass({output});
    gpu.draw({"finish"}, b);
    if (masked) b.textures[2] = depth;
    if (!scene.markers.empty()) {
        auto scale = V2{float(width), float(height)} / scene.view.size;
        std::vector<V4> points;
        for (auto& m : scene.markers) {
            points.push_back(V4{m.center.x * scale.x, m.center.y * scale.y, m.scale * scale.x,
                                float(2 * m.team + m.selected)});
        }
        b.buffers[41] = gpu.array(points);
        gpu.draw(
            {masked ? "maskedCity" : "cityFragment", "cityVertex", Blend::premultiplied, Depth::none, true},
            b, 4, points.size());
    }
    if (scene.labels) drawLabels(*scene.labels, V2{float(width), float(height)}, b, masked);
    if (prior && scene.dissolve > 0) {
        Bindings fade = b;
        fade.buffers[44] = gpu.uniform(scene.dissolve);
        fade.textures[0] = prior;
        gpu.draw({masked ? "maskedPrevious" : "previousView", "fullscreen", Blend::preserveEmission}, fade);
    }
    stage.drawStills(gpu);
    gpu.endPass();
    if (scene.dissolve < 0) {
        prior = gpu.image(width, height, fmt);
        gpu.copy(output, prior);
    } else if (scene.dissolve == 0)
        prior.reset();
    return output;
}
} // namespace earth
