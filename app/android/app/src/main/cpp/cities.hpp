#pragma once
#include "geometry.hpp"
#include <array>
#include <map>
#include <nlohmann/json.hpp>
#include <set>
#include <string>
#include <vector>

namespace earth {
using Json = nlohmann::json;
struct Error : std::runtime_error {
    std::string code;
    Error(std::string code, std::string message)
        : std::runtime_error(std::move(message)), code(std::move(code)) {}
};
inline void validate(bool valid, const char* reason = "Malformed channel argument") {
    if (!valid) throw std::invalid_argument(reason);
}
inline float number(const Json& field) {
    validate(field.is_number());
    auto v = field.get<float>();
    validate(std::isfinite(v));
    return v;
}
inline float optionalNumber(const Json& field, const char* key, float fallback = 0) {
    return field.contains(key) ? number(field.at(key)) : fallback;
}

enum Team { mine, opponent, none };
enum Metric { rain, snow, temperature };
constexpr std::array teams{"mine", "opponent", "none"};
constexpr std::array metrics{"rain", "snow", "temperature"};
inline int choice(const Json& field, const auto& options) {
    auto it = std::find(options.begin(), options.end(), field);
    validate(it != options.end(), "Unrecognized value");
    return int(it - options.begin());
}
V3 pigment(Metric metric);
struct City {
    std::string id, name;
    Pose target;
    Team team;
    V3 east() const { return V3{cosf(target.longitude), 0, -sinf(target.longitude)}; }
};
using Catalog = std::vector<City>;
Catalog append(const Catalog& existing, const Json& rows);
int lookup(const Catalog& cities, const Json& name);

struct Comparison {
    float actual, normal, glow;
    Comparison(Metric type, float observed, float baseline);
};
struct Week {
    struct Row {
        Team ring;
        std::optional<Metric> metric;
        std::array<std::optional<Comparison>, 3> readings;
        // Null reads live sources, including recent lightning. Zero is dry.
        std::optional<V3> weather = V3{};
    };
    std::map<int, Row> rows;
    bool animate;
    float bottomInset;
    Week(const Catalog& cities, const Json& data);
};
struct Tower {
    V4 axisHeight, eastWidth, pigmentGlow, reference;
    V3 axis() const { return axisHeight.xyz; }
    V3 east() const { return eastWidth.xyz; }
    float height() const { return axisHeight.w; }
    float width() const { return eastWidth.w; }
    float tick() const { return reference.x; }
    V3 tip() const { return axis() * (1 + height()); }
};
static_assert(sizeof(Tower) == 64);
struct Bar {
    int id;
    Tower model;
};
using Bars = std::vector<Bar>;
int pick(V2 at, const Bars& visible, const Projection& view);
struct Marker {
    V2 center;
    int id;
    Team team;
    bool selected;
    float scale;
};

class Cities {
  public:
    static inline const Pose orbit{6, -86.5f, 1}, skyline{29, -92.6f, 4.97f};
    static constexpr int capacity = 72;
    Catalog catalog;
    Json sample;
    std::optional<Week> week;
    int selected = -1;
    bool enabled = false;
    Metric metric = rain;
    std::string period = "week";
    std::vector<int> lineup;
    bool active(int i) const { return std::binary_search(lineup.begin(), lineup.end(), i); }
    Team team(int i) const {
        return week && week->rows.contains(i) ? week->rows.at(i).ring : catalog[i].team;
    }
    void update(bool visible, Metric next, const std::string& span, double time, bool cut);
    bool settled(double time, bool reduced) const;
    static float unit(float zoom);
    Bars draw(const Projection& view, float zoom, double time, bool reduced) const;
    std::vector<Marker> markers(const Projection& view, const Bars& visible, double time, bool reduced,
                                float weight = 1) const;
    Json rosters() const;
    Json selection() const;
    Json anchors(const Projection& view, const Bars& visible, bool dots,
                 const std::vector<V2>& reservedRows = {}) const;
    std::optional<double> lastFrame;

  private:
    struct Item {
        V4 pigment;
        V3 shape;
        V2 rings;
        bool operator==(const Item& b) const {
            return length2(shape - b.shape) == 0 && length2(pigment - b.pigment) == 0 &&
                   length2(rings - b.rings) == 0;
        }
        Item scaled(float scale) const { return {pigment, shape * scale, rings}; }
        Item toward(const Item& b, float t) const {
            return {mix(pigment, b.pigment, t), mix(shape, b.shape, t), mix(rings, b.rings, t)};
        }
    };
    using Items = std::map<int, Item>;
    Items goal, previous;
    std::map<int, float> oldDots;
    std::set<int> dots;
    bool game = false;
    double start = -INFINITY, transition = 0, departure = -INFINITY;
    float dotScale(int i, double time, bool reduced) const;
    Items values(double time, bool reduced) const;
};
} // namespace earth
