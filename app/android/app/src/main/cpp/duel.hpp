#pragma once
#include "camera.hpp"
#include "weather.hpp"

namespace earth {
struct Side {
    int id;
    float points, city, part;
    Metric metric;
    Team ring;
};
struct Pair {
    Side left, right;
    std::string aid, measure;
    V4 insets{};
    float elevation;
    bool animate, labels;
    Pair(const Json& data, const Catalog& cities);
    const Side& leader() const { return left.points >= right.points ? left : right; }
    const Side& other() const { return left.points >= right.points ? right : left; }
    Json words(const Catalog& cities) const;
};

struct Viewpoint {
    V3 normal{}, right{};
    float elevation = 0, distance = 0, roll = 0;
    V2 center{};
    Viewpoint() = default;
    Viewpoint(V3 n, V3 r, float e, float d, V2 c)
        : normal(n), right(r), elevation(e), distance(d), center(c) {}
    explicit Viewpoint(const Projection& p, float roll = 0);
    Projection projection(V2 size) const;
    Pose ground() const;
};
struct Level {
    V4 summit, tangent, extensionBase, style;
};
struct Layout {
    Viewpoint camera;
    Bars bars;
    std::optional<Level> arc;
    float weatherUnit, height;
    V2 cuts;
    Limits pitchRange;
    V4 window;
    Layout(const Pair& pair, const Catalog& cities, V2 size, std::optional<float> angle = {});
};

struct Labels {
    int key;
    float difference;
    Projection view;
    V4 window;
    Bars bars;
    std::optional<Level> arc;
    float alpha;
    std::vector<V4> boxes(V4 widths) const;
};
struct DuelFrame {
    Viewpoint pose;
    Bars bars;
    std::optional<Level> arc;
    std::optional<Labels> labels;
    V4 segment{};
    float dots = 1;
    std::optional<PairWeather> weather;
    // Negative saves the outgoing image, positive blends it over the new view.
    float dissolve = 0;
};

struct Velocity {
    V3 angular{};
    float logDistance = 0, elevation = 0, roll = 0;
    V2 center{};
    Velocity() = default;
    Velocity(const Viewpoint& a, const Viewpoint& b, double dt);
};

struct Flight {
    Viewpoint from, to;
    Velocity velocity;
    double duration;
    V3 travelAxis;
    float travelAngle, heading, pullback;
    Flight(Viewpoint a, Viewpoint b, Velocity v, bool returning);
    Viewpoint sample(double age) const;
};
class Morph {
    struct Column {
        int id;
        Tower from, to;
        float start, finish, turn;
    };
    std::vector<Column> columns;

  public:
    Morph(const Bars& from, const Bars& to, const Flight& path, const Pair& pair, bool returning);
    Bars sample(float fraction, const Projection& view) const;
};
struct Lens {
    std::optional<Touch> contact;
    Axis pinch, twist;
    float startingSpan = 0;
    double travel = 0, turn = 0;
    bool dismissed = false;
    bool moving() const;
    bool input(Touch sample);
    void step(double dt);
    Viewpoint apply(Viewpoint rest, V4 window, V2 size) const;
};

class Duel {
  public:
    Pair pair;
    int key;
    bool returning, reduced, settled = false, animating = true;
    Duel(Pair request, int key, const Catalog& cities, V2 size, DuelFrame from, Velocity velocity,
         bool reduced, std::optional<DuelFrame> saved = {});
    bool touch(Touch sample, std::optional<Touch> previous);
    bool resisted() const { return !layout.pitchRange.contains(pitch.goal); }
    bool coasting() const { return settled && !returning && (lens.moving() || fabs(pitch.velocity) > .0001); }
    DuelFrame step(double now, const Catalog& cities, const Projection& base, const Bars& list);
    std::optional<Json> event(const Catalog& cities);
    static V4 segment(V2 cuts, double age, bool reduced, bool animated);

  private:
    DuelFrame before;
    Layout layout;
    Flight path;
    Morph morph;
    V2 size;
    Axis pitch;
    float angle;
    double lead, duration;
    bool dissolve, notified = false, holding = false;
    std::optional<double> start, last;
    Lens lens;
};
} // namespace earth
