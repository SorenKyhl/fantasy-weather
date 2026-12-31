#pragma once
#include "assets.hpp"
#include <bitset>
#include <deque>
#include <future>
#include <map>
#include <optional>
#include <set>

namespace earth {
struct MapTile {
    enum Layer { color, terrain, lights };
    int layer, z, x, y;
    MapTile(int layer, int z, int x, int y) : layer(layer), z(z), x(x & ((1 << z) - 1)), y(y) {}
    MapTile parent() const { return {layer, z - 1, x / 2, y / 2}; }
    MapTile neighbor(int dx, int dy) const { return {layer, z, x + dx, y + dy}; }
    int address() const { return (layer * 6 + z - 6) * 256 + (y & 15) * 16 + (x & 15); }
    unsigned tag() const { return (x << 11) | y; }
    bool operator<(const MapTile& b) const {
        return std::tie(layer, z, x, y) < std::tie(b.layer, b.z, b.x, b.y);
    }
    bool operator==(const MapTile&) const = default;
    float metres() const;
    Bytes decode(Data bytes) const;
};

struct Pyramid {
    Projection view;
    V3 sun;
    bool night;
    float zoom;
    static constexpr int capacity = 176, workingSet = 148;
    bool changed(const Pyramid& old) const;
    std::vector<MapTile> plan() const;
};

class Tiles {
  public:
    using Coverage = std::optional<std::bitset<72>>;
    explicit Tiles(Reader reader);
    static Coverage coverage(Data data);
    static std::vector<int> keys(V2 center, const Coverage& covered = {});
    void encode(Gpu& gpu, Bindings& bindings, const Pose& pose, const Pyramid& view, bool detail,
                bool network, double now, float distant = 0);
    // Map pixels are decoded on a loader thread, never in the render loop.
    std::vector<MapTile> requests;
    int failedLocal = 0;
    bool invalidIndex = false;
    void receive(MapTile tile, Bytes rgba, double now);
    void pressure(double now);
    bool settled() const { return detailReady && atlasReady; }
    int detailCount() const;
    int pageCount() const { return int(resident.size()); }

  private:
    Reader read;
    Coverage covered;
    Texture sharp, atlas;
    struct Local {
        int key = -1;
        double time = 0;
    };
    std::array<Local, 6> slots{};
    std::future<Pixels> disk;
    int decoding = -1;
    bool detailReady = false, atlasReady = false;
    V2 focus{-1, -1};
    std::vector<int> local;
    std::set<int> absent;
    double lastZoom = -INFINITY, coolDown = -INFINITY;
    void updateLocal(Gpu& gpu, Bindings& b, Pose pose, bool enabled, double now);

    struct Page {
        int slot;
        double start;
        float from = 0;
        bool retiring = false;
        float weight(double now) const {
            return mix(from, retiring ? 0.f : 1.f, ramp(0, retiring ? .25f : .48f, now - start));
        }
    };
    std::array<uint32_t, 3 * 6 * 256> lookup{};
    std::map<MapTile, Page> resident;
    std::set<MapTile> wanted, inflight;
    std::map<MapTile, double> failed;
    std::vector<MapTile> order;
    std::deque<std::pair<MapTile, Bytes>> ready;
    std::vector<int> free;
    std::future<std::vector<MapTile>> planner;
    std::optional<Pyramid> previous;
    double lastPlan = -INFINITY, lastUsed = -INFINITY;
    void reset();
    void setPlan(std::vector<MapTile> list, double now);
    void updateRemote(Gpu& gpu, Bindings& b, const Pyramid& p, bool enabled, double now, float distant);
};
} // namespace earth
