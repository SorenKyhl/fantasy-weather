#pragma once
#include "cue.hpp"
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
// Only validated enums, loaded tracks and monotonic time are eligible for
// telemetry. Slot names and unverified requests never enter an activity.
struct Activity {
    string action, model;
    double began;
    optional<Clip> clip;
    optional<Move> move;
    void report(Json& events, const char* phase, double time, const Playback* verified = nullptr) const;
};
struct Actor {
    string slot, model;
    Anchor anchor;
    Animator motion;
    Level level;
    optional<Preview> preview;
    optional<Move> pending;
    bool showingStill = false;
    optional<CueRequest> cue;
    optional<Playback> playback;
    // Retain CPU pose data only. A replacement request immediately cancels
    // the old clock and contacts, but both skins stay visible during I/O.
    struct Partner {
        string model;
        Pose pose;
    };
    optional<Partner> partner;
    optional<Pose> lastPose, outgoing;
    optional<double> switchedAt;
    uint64_t job = 0;
    struct ContactFrame {
        double time;
        bool reduced;
    };
    optional<ContactFrame> contact;
    optional<Activity> activity;
    optional<double> finish;
    void sampled(double time, bool reduced);
    bool awaiting() const { return cue && !playback; }
    void select(optional<CueRequest> request, bool restart = false);
    const string* partnerModel() const;
    const Pose& partnerPose(double time, bool reduced);
    void transition();
    Pose blend(Pose target, double time, bool reduced);
    bool waited = false;
    Actor(string key, string name, Anchor point, Clip clip, float fill, double now)
        : slot(std::move(key)), model(std::move(name)), anchor(point), motion(clip, now, model),
          level(fill, model) {}
    bool paired() const {
        return !cue && (pending || motion.action || (model == "mascot" && motion.clip == Clip::gauge));
    }
    void bind(const Figure& figure, const Figure* gauge, double now, bool reduced);
    void begin(double now);
};

// The render looper owns actors and Vulkan resources. Asset workers decode
// meshes and motion against immutable rig data and cannot mutate actors.
class Stage {
  public:
    explicit Stage(Reader assets) : read(std::move(assets)) {}
    void apply(const Json& args, double now, bool reduced, Json* events = nullptr);
    void sample(Gpu& gpu, double now, const Projection& view, bool reduced, bool hot);
    void committed(Json& events);
    vector<V2> reservedLabelRows(const Projection& view) const;
    string toyAt(V2 point, const Projection& view) const;
    bool hasForeground() const;
    void draw(Gpu& gpu, Bindings bindings, bool foreground) const;
    void drawStills(Gpu& gpu) const;
    void pressure();
    void poster(Gpu& gpu, const string& name, int width, int height, Data bytes);
    bool moving = false;
    bool loaded() const;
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
    struct Prepared {
        Tracks tracks;
        optional<Package> companion;
    };
    std::shared_ptr<CueLibrary> library;
    std::future<Prepared> cueWork;
    uint64_t serial = 0;
    bool needsCue(const Actor& actor) const;
    void pollCue(Gpu& gpu, double now);
    const Figure* figure(const string& key) const;
    void load(const string& key, bool retry = false);
    void poll(Gpu& gpu, double now);
    void clearModels();
    void still(const string& name, V2 foot, float height, V2 size);
};
} // namespace earth::cast
