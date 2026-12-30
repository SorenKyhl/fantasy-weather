#include "renderer.hpp"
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

Renderer::Renderer(Gpu& gpu, Reader assets) : tiles(assets), gpu(gpu), read(std::move(assets)) {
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
    t[8] = t[15] = gpu.image(1, 1, VK_FORMAT_R8G8B8A8_UNORM, 1, 6);
    gpu.layout(t[8], VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    for (int i = 16; i <= 19; ++i)
        t[i] = t[0];
    gpu.submit(true);
    gpu.warm({"planet", "fullscreen", Blend::opaque, Depth::planet}, hdrFormat);
    for (auto name : {"extractBloom", "bloomX", "bloomY"})
        gpu.warm({name}, hdrFormat);
}

void Renderer::resize(uint32_t w, uint32_t h, VkFormat fmt) {
    if (output && output->width == w && output->height == h && output->format == fmt) return;
    require(w > 0 && h > 0 && w <= 8192 && h <= 8192, "Unexpected viewport");
    hdr = gpu.target(w, h, hdrFormat);
    depth = gpu.target(w, h, VK_FORMAT_D32_SFLOAT);
    glow = gpu.target((w + 3) / 4, (h + 3) / 4, hdrFormat);
    scratch = gpu.target(glow->width, glow->height, hdrFormat);
    output = gpu.target(w, h, fmt);
}

Texture Renderer::draw(const SceneFrame& scene, uint32_t width, uint32_t height, VkFormat fmt) {
    resize(width, height, fmt);
    Frame f = scene.uniforms(width, height);
    f.flash = flash(recent, scene.seconds);
    Bindings b = planet;
    b.buffers[32] = gpu.uniform(f);
    Pyramid footprint{scene.view.scaled(V2{float(width), float(height)}), f.sun.xyz, scene.on("night"),
                      scene.pose.zoom};
    tiles.encode(gpu, b, scene.pose, footprint, scene.on("detail"), scene.on("network"), scene.time);
    gpu.pass({hdr, depth});
    gpu.draw({"planet", "fullscreen", Blend::opaque, Depth::planet}, b);
    if (!scene.towers.empty()) {
        uint32_t count = scene.towers.size();
        b.buffers[36] = gpu.array(scene.towers);
        b.buffers[37] = gpu.array(std::vector<std::array<V4, 4>>(count));
        b.buffers[39] = gpu.uniform(scene.segment);
        gpu.draw({"barSolid", "barVertex", Blend::opaque, Depth::solid}, b, 72, count);
        gpu.draw({"barReference", "barVertex", Blend::preserveEmission, Depth::test}, b, 36, count, 72);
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
    gpu.endPass();
    return output;
}
} // namespace earth
