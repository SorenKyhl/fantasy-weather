#pragma once
#include "rig.hpp"
#include <deque>
#include <future>

namespace earth::cast {
struct Figure {
    std::shared_ptr<const Rig> rig;
    std::shared_ptr<const Hands> hands;
    std::shared_ptr<const Sockets> sockets;
    unsigned vertices, shapes, opaque, indices;
    Storage mesh, index, deltas;
    Texture albedo, surface;
    Figure(Gpu& gpu, Package package);
};
struct Parameters {
    Mat model;
    V4 expression{}, mesh{}, bake{}, detail{}, accent{};
};
static_assert(sizeof(Parameters) == 144);
struct Instance {
    V4 bounds, options;
    const Figure* figure;
    Parameters parameters;
    vector<Mat> bones;
    bool foreground;
};
struct Preview {
    vector<Move> sequence;
    float reading = .73f;
    optional<double> start;
    int last = 0, next = 1;
    void advance(Animator& motion, double now, bool reduced);
    static Anchor anchor(const Projection& view, std::string_view model);
};
struct Actor {
    string slot, model;
    Anchor anchor;
    Animator motion;
    Level level;
    optional<Preview> preview;
    optional<Move> pending;
    bool waited = false;
    Actor(string key, string name, Anchor point, Clip clip, float fill, double now)
        : slot(std::move(key)), model(std::move(name)), anchor(point), motion(clip, now, model),
          level(fill, model) {}
    bool paired() const {
        return pending || motion.action || (model == "mascot" && motion.clip == Clip::gauge);
    }
    void bind(const Figure& figure, const Figure* gauge, double now, bool reduced);
    void begin(double now);
};

// Owned by the Earth render looper. Only CST1 parsing and contact extraction
// use the worker. Command buffers retain every resource after clear().
class Stage {
  public:
    explicit Stage(Reader assets) : read(std::move(assets)) {}
    void apply(const Json& args, double now, bool reduced);
    void sample(Gpu& gpu, double now, const Projection& view, bool reduced, bool hot);
    vector<V2> reservedLabelRows(const Projection& view) const;
    bool hasForeground() const;
    void draw(Gpu& gpu, Bindings bindings, bool foreground) const;
    void drawStills(Gpu& gpu) const;
    void pressure();
    void poster(Gpu& gpu, const string& name, int width, int height, Data bytes);
    bool moving = false;
    bool loaded() const { return !work.valid() && queue.empty() && pendingPosters.empty(); }
    size_t figures() const { return draws.size(); }
    size_t flat() const { return stills.size(); }
    unsigned triangles = 0;
    vector<string> requests;
    // These controls are only set by the isolated debug entry point.
    struct Study {
        double time;
        bool reduced, flat;
        optional<Move> move;
    };
    optional<Study> study;
    // The logical cast survives a Vulkan device replacement. No GPU handle
    // or pointer to a resident mesh may cross the device boundary.
    struct Snapshot {
        vector<Actor> actors;
        std::set<string> resident, fallback;
        std::deque<string> queued;
        optional<Study> study;
    };
    Snapshot snapshot() const;
    void restore(Snapshot state);

  private:
    Reader read;
    vector<Actor> actors;
    std::map<string, Figure> residents;
    std::map<string, Texture> posters;
    std::set<string> fallback, pendingPosters, resuming;
    vector<Instance> draws;
    vector<std::pair<Texture, V4>> stills;
    std::deque<string> queue;
    std::future<Package> work;
    string ticket;
    const Figure* figure(const string& key) const;
    void load(const string& key, bool retry = false);
    void poll(Gpu& gpu, double now);
    void clearModels();
    void still(const string& name, V2 foot, float height, V2 size);
};
} // namespace earth::cast
