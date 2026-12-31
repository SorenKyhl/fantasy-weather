#pragma once
#include "assets.hpp"
#include "cast/stage.hpp"
#include "cities.hpp"
#include "duel.hpp"
#include "pacing.hpp"
#include "tiles.hpp"
#include "weather.hpp"
#include <set>
#include <string>

namespace earth {
using Flags = std::set<std::string, std::less<>>;
inline const Flags defaults{"terrain",  "water",    "night",     "atmosphere", "clouds",     "shadows",
                            "drift",    "radar",    "lightning", "bloom",      "stars",      "vignette",
                            "tilt",     "rotation", "cities",    "detail",     "network",    "tone",
                            "haptics",  "fresnel",  "parallax",  "crests",     "fineClouds", "goes",
                            "rayleigh", "mie",      "limb",      "aerial",     "twilight",   "sunset",
                            "inertia",  "flight",   "elastic",   "cityWeather"};

struct Frame {
    V4 screen, eye, forward, right, up, sun, surface, clouds, weather, post;
    V4 flash{}, geometry, quality{}, comparison{}, optics, layers;
};
static_assert(sizeof(Frame) == 256);

struct SceneFrame {
    Pose pose;
    Projection view;
    double utc{}, time{};
    float seconds{};
    Flags flags = defaults;
    Lighting lighting;
    bool clean = false, reduced = false, hot = false;
    float comparison = 0;
    std::vector<Tower> towers;
    std::vector<Marker> markers;
    V4 segment{};
    Air air;
    std::optional<Level> arc;
    std::optional<Labels> labels;
    float dissolve = 0;
    bool on(std::string_view key) const { return flags.contains(key); }
    Frame uniforms(uint32_t width, uint32_t height) const;
};

class Renderer {
  public:
    Renderer(Gpu& gpu, Reader assets);
    Texture draw(const SceneFrame& scene, uint32_t width, uint32_t height,
                 VkFormat format = VK_FORMAT_R8G8B8A8_SRGB);
    std::vector<V3> recent;
    Tiles tiles;
    cast::Stage stage;
    void map(std::string_view layer, Data pixels);
    void ink(int key, V4 widths, Data pixels);
    int labelAt(V2 point, const Labels& labels) const;

  private:
    Gpu& gpu;
    Reader read;
    Bindings planet;
    Texture hdr, depth, glow, scratch, output;
    std::vector<Texture> sky;
    std::optional<Frame> lastSky;
    double lastLight = -INFINITY;
    int band = 0;
    bool prepareLight(const SceneFrame& scene, Frame& frame, Bindings& world);
    Texture storm, radiance, wind, prior;
    struct Stamp {
        int key;
        V4 widths;
        Texture image;
    };
    std::deque<Stamp> stamps;
    void drawLabels(const Labels& labels, V2 pixels, Bindings ink, bool masked);
    void drawWeather(const SceneFrame& scene, Bindings b);
    void resize(uint32_t w, uint32_t h, VkFormat format);
};
} // namespace earth
