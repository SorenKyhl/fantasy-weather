#pragma once
#include "assets.hpp"
#include "cities.hpp"

namespace earth {
struct Cell {
    V4 levels{}, flow{}, clock{}, style{};
    int drops() const {
        if (clock.w <= 0 || std::max(levels.x, levels.y) <= 0) return 0;
        return int(ceilf(style.w * (levels.y > levels.x ? 520 : 900)));
    }
};
static_assert(sizeof(Cell) == 64);
struct Air {
    std::vector<Cell> cells;
    std::array<unsigned char, Cities::capacity> visible{};
    I4 indices{-1, -1, -1, -1};
    V4 flash{};
    int clouds = 0, drops = 0, rendered = 0;
    bool feedback = false, active = false;
    void include(int i);
};
struct PairWeather {
    int leader, other;
    float unit;
};

struct Observation {
    V3 levels{};
    V2 wind{};
    static V2 velocity(float degrees, float knots) {
        return -.514444f * knots * V2{sinf(degrees * rad), cosf(degrees * rad)};
    }
    static Observation replay(std::string_view name);
};
/// Untimed weekly totals never imply precipitation. The local source can
/// be a recent station report, a fixed study or an explicit weekly override.
class Weather {
  public:
    bool replay = false, hot = false, critical = false, pressure = false;
    void stations(const Json& rows);
    void winds(const Catalog& cities, Data bytes, double time);
    void detections(const Catalog& cities, const std::vector<V3>& cells, double time);
    Observation at(const Cities& cities, int i, double utc, bool useWind) const;
    Air update(const Cities& cities, const Bars& bars, const Projection& view, float zoom, bool settled,
               double now, float seconds, double utc, bool fixed, bool enabled, bool reduced, bool useWind,
               std::optional<PairWeather> pair = {});
    static Bytes decode(std::string_view layer, Data bytes);

  private:
    struct Station {
        Observation report;
        double observed = -INFINITY;
        bool lightning = false;
        V2 forecast{};
        V3 levels{};
        V2 wind{};
        float focal = 0, growth = 0, pulse = 0;
        int bolt = 0, ordinal = -1;
        std::optional<double> entered, firstFlash, thunder;
        std::optional<std::pair<double, float>> departure;
    };
    std::array<Station, Cities::capacity> data;
    double windTime = -INFINITY, lightningTime = -INFINITY, lastWarm = -INFINITY;
    std::optional<double> previous, warm;
    float density = 1, detail = 1;
    int focus = -1;
};
} // namespace earth
