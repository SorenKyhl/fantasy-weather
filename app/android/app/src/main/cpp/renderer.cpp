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
    storm = gpu.image(128, 96, VK_FORMAT_R32_SFLOAT, 1, 1, 48, VK_IMAGE_USAGE_STORAGE_BIT);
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
    bool grid = layer == "wind", ir = layer == "clouds" || layer == "goes";
    validate(grid || ir || layer == "radar");
    validate(pixels.size() == (grid ? 360 * 181 * 4 : ir ? 4096 * 2048 : 2048 * 1024));
    gpu.begin();
    try {
        if (grid) {
            auto next = gpu.image(360, 181, VK_FORMAT_R16G16_SNORM);
            gpu.write(next, pixels);
            wind = next;
        } else if (ir) {
            auto next = clouds(gpu, Pixels{4096, 2048, Bytes(pixels.begin(), pixels.end())}, layer == "goes");
            planet.textures[layer == "goes" ? 14 : 5] = next;
        } else
            planet.textures[7] = grayTexture(gpu, Pixels{2048, 1024, Bytes(pixels.begin(), pixels.end())});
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

void Renderer::drawLabels(const Labels& labels, V2 pixels) {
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
    Bindings ink;
    ink.buffers[42] = gpu.uniform(quads);
    ink.buffers[43] = gpu.uniform(labels.alpha);
    ink.textures[0] = stamp->image;
    gpu.draw({"duelTextFragment", "duelTextVertex", Blend::preserveEmission, Depth::none, true}, ink, 4, 4);
}

void Renderer::resize(uint32_t w, uint32_t h, VkFormat fmt) {
    if (output && output->width == w && output->height == h && output->format == fmt) return;
    require(w > 0 && h > 0 && w <= 8192 && h <= 8192, "Unexpected viewport");
    prior.reset();
    hdr = gpu.target(w, h, hdrFormat);
    depth = gpu.target(w, h, VK_FORMAT_D32_SFLOAT);
    glow = gpu.target((w + 3) / 4, (h + 3) / 4, hdrFormat);
    scratch = gpu.target(glow->width, glow->height, hdrFormat);
    output = gpu.target(w, h, fmt);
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
    b.buffers[32] = gpu.uniform(f);
    Pyramid footprint{scene.view.scaled(V2{float(width), float(height)}), f.sun.xyz, scene.on("night"),
                      scene.pose.zoom};
    tiles.encode(gpu, b, scene.pose, footprint, scene.on("detail"), scene.on("network"), scene.time);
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
    gpu.pass({hdr, depth});
    gpu.draw({"planet", "fullscreen", Blend::opaque, Depth::planet}, b);
    if (scene.on("wind") && wind) {
        auto flow = b;
        flow.textures[0] = wind;
        auto seeds = uint32_t(std::min(42000.f, 6400 * scene.pose.zoom + 512));
        gpu.draw({"windFragment", "windVertex", Blend::preserveEmission, Depth::test, true}, flow, 4, seeds);
    }
    if (stage.figures()) stage.draw(gpu, b);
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
    gpu.endPass();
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
    if (!scene.markers.empty()) {
        auto scale = V2{float(width), float(height)} / scene.view.size;
        std::vector<V4> points;
        for (auto& m : scene.markers) {
            points.push_back(V4{m.center.x * scale.x, m.center.y * scale.y, m.scale * scale.x,
                                float(2 * m.team + m.selected)});
        }
        b.buffers[41] = gpu.array(points);
        gpu.draw({"cityFragment", "cityVertex", Blend::premultiplied, Depth::none, true}, b, 4,
                 points.size());
    }
    if (scene.labels) drawLabels(*scene.labels, V2{float(width), float(height)});
    if (prior && scene.dissolve > 0) {
        Bindings fade;
        fade.buffers[44] = gpu.uniform(scene.dissolve);
        fade.textures[0] = prior;
        gpu.draw({"previousView", "fullscreen", Blend::preserveEmission}, fade);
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
