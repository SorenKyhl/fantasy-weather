#pragma once
#include "assets.hpp"
#include "cities.hpp"
#include <memory>
#include <string_view>

// Column-major, right-handed. A bone is already relative to its bind pivot.
// The shader consumes these columns directly as a StructuredBuffer<float4x4>.
namespace earth::cast {
using std::optional;
using std::string;
using std::string_view;
using std::vector;
inline V3 v3(float x, float y, float z) {
    return V3{x, y, z};
}
inline V3 splat(float x) {
    return V3{x, x, x};
}
inline V4 v4(float x, float y, float z, float w) {
    return V4{x, y, z, w};
}
inline float min(float x, float y) {
    return std::min(x, y);
}
inline float max(float x, float y) {
    return std::max(x, y);
}
inline float sin(float x) {
    return sinf(x);
}
inline float cos(float x) {
    return cosf(x);
}
inline float abs(float x) {
    return fabsf(x);
}
inline float exp(float x) {
    return expf(x);
}

struct Quat {
    V4 q{0, 0, 0, 1};
    Quat() = default;
    explicit Quat(V4 value) : q(value) {}
    Quat(float angle, V3 axis) : q(vec4(axis * sinf(.5f * angle), cosf(.5f * angle))) {}
    static Quat between(V3 a, V3 b);
    static Quat basis(V3 a, V3 b, V3 c);
    Quat operator*(Quat b) const {
        return Quat(vec4(q.w * b.q.xyz + b.q.w * q.xyz + cross(q.xyz, b.q.xyz),
                         q.w * b.q.w - dot(V3(q.xyz), V3(b.q.xyz))));
    }
    V3 act(V3 v) const {
        auto t = 2 * cross(q.xyz, v);
        return v + q.w * t + cross(q.xyz, t);
    }
    Quat inverse() const { return Quat(vec4(-q.xyz, q.w)); }
};
Quat slerp(Quat a, Quat b, float t, bool longest = false);

struct Mat {
    V4 x{1, 0, 0, 0}, y{0, 1, 0, 0}, z{0, 0, 1, 0}, p{0, 0, 0, 1};
    static Mat rotation(Quat q);
    static Mat zero() { return Mat{{}, {}, {}, {}}; }
    V4 operator*(V4 v) const { return x * v.x + y * v.y + z * v.z + p * v.w; }
    Mat operator*(const Mat& b) const { return {*this * b.x, *this * b.y, *this * b.z, *this * b.p}; }
    Mat inverse() const;
    V3 point(V3 v) const { return (*this * vec4(v, 1)).xyz; }
    V3 vector(V3 v) const { return (*this * vec4(v, 0)).xyz; }
    V3 transposeVector(V3 v) const { return {dot(x.xyz, v), dot(y.xyz, v), dot(z.xyz, v)}; }
};
static_assert(sizeof(Mat) == 64);
struct Anchor {
    string plane = "globe";
    V2 coordinate{.493f, .295f};
    float height = 164;
    bool allowCityOverlap = false;
    optional<V2> resolve(const Projection& view) const;
    Mat model(const Projection& view, V2 foot, float rise, float angle, float pitch) const;
};
struct Fit {
    float center, foot, unit, degrees, shadow, sample = 1;
    // Only the native preview uses this placement. Game anchors are explicit.
    bool previewOnCard = false;
    V4 rect(V2 pos, float height) const {
        float scale = height / (2 * unit);
        return {pos.x - center * scale, pos.y - foot * scale, scale, scale};
    }
};
extern const std::map<string, Fit> models;
struct Joint {
    string name;
    int parent;
    V3 pivot;
    optional<Mat> motionBasis;
};
using Rig = vector<Joint>;
struct Mesh {
    Rig joints;
    Bytes vertices, indices, deltas;
    unsigned glass = 0, shapes = 0;
    explicit Mesh(Data glb);
};
struct Sockets {
    V3 base, left, right, top, lean, butt, hub, start, end, cap;
    vector<V3> grains;
    Rig bones;
    V3 reading(float f) const { return mix(start, end, f); }
    explicit Sockets(const Rig& rig);
};
enum class Grip { clasp, tap, flat };
struct Hands {
    V3 body;
    V3 hits[3][2]{};
    explicit Hands(const Mesh& mesh);
    V3 contact(Grip grip, float direction) const { return hits[int(grip)][direction < 0 ? 0 : 1]; }
};
struct Package {
    Mesh mesh;
    std::shared_ptr<const Hands> hands;
    std::shared_ptr<const Sockets> sockets;
    unsigned size;
    Bytes albedo, surface;
    static Package load(const Reader& read, const string& name);
};

inline constexpr std::array attachments{"wet",    "pool",   "rain0",  "rain1",  "rain2",  "powder",
                                        "drift",  "mound",  "catchL", "catchR", "flake0", "flake1",
                                        "sun",    "sweat",  "tongue", "fan",    "oops",   "paper0",
                                        "paper1", "paper2", "paper3", "paper4", "paper5", "hello"};
inline float max(float a, float b, float c) {
    return max(a, max(b, c));
}
inline float min(float a, float b, float c) {
    return min(a, min(b, c));
}
constexpr float tau = 2 * pi;
inline float ease(float from, float to, float t) {
    auto u = clamp((t - from) / (to - from));
    return clamp(u * u * u * (10 + u * (6 * u - 15)));
}
inline float hold(float a, float b, float c, float d, float t) {
    return ease(a, b, t) * (1 - ease(c, d, t));
}
float spring(float t, float duration, float waves = 1.42f, float drag = 7.2f);
float ring(float t, float duration, float waves = 1.68f);
inline float blink(float t, float center, float width = .19f) {
    return hold(center - .41f * width, center - .04f * width, center + .04f * width, center + .59f * width,
                t);
}
inline V3 volume(float y) {
    float x = 1 / sqrtf(y);
    return {x, y, x};
}
struct Pulse {
    float elapsed = 2, amount = 0;
    float glint() const { return amount * hold(-.21f, .005f, .071f, .41f, elapsed); }
    float reflection() const { return ease(-.216f, .392f, elapsed); }
    float flex() const { return amount * ring(elapsed + .068f, .69f); }
};
struct Level {
    static constexpr double duration = 1.2;
    float from, target, velocity = 0;
    double began = 0;
    V3 timing;
    Level(float initial, string_view style);
    void rise(double at) {
        from = velocity = 0;
        began = at;
    }
    Pulse response(double now, bool reduced) const;
    float sample(double now) const;
    float read(double now, bool reduced);
    void set(float value, double now, bool reduced);
};
struct Arc {
    V4 from, to;
};
struct Transform {
    V3 shift{}, turn{}, size{1, 1, 1};
    optional<Quat> axis;
    Quat rotation() const;
    Mat matrix(V3 p = {}, const Mat* basis = nullptr) const;
    Transform blended(const Transform& end, float t, const Arc* arc = nullptr) const;
};
using Parts = std::map<string, Transform>;
using Arcs = std::map<string, Arc>;
struct Pose;
struct Prop {
    Transform model;
    Parts joints;
    float value, glint, reflection, shadow;
    V3 floor;
    float size;
    Pose pose() const;
    static optional<Prop> blend(const optional<Prop>& a, const optional<Prop>& b, float t);
    static Prop portrait(const Sockets& sockets, float t, float fill, bool still);
};
enum class Clip { wave, point, rain, snow, heat, cheer, gauge, wait, oops, dance, shuffle, welcome, landing };
enum class Move { welcome, lean, measure, hug, snow, bump, spin, peek, slip, nudge };
constexpr std::array clips{"wave", "point", "rain",  "snow",    "heat",    "cheer",  "gauge",
                           "wait", "oops",  "dance", "shuffle", "welcome", "landing"};
constexpr std::array moves{"welcome", "lean", "measure", "hug",  "snow",
                           "bump",    "spin", "peek",    "slip", "nudge"};
constexpr float periods[]{2.65f, 2.8f, 2.7f, 3.3f, 2.75f, 3.4f, 2.9f, 3.6f, 2.9f, 2, 1.8f, 2.65f, 3.4f};
constexpr float clipKey[]{.66f, .82f, .83f, .71f, .95f, .34f, 1.32f, 1.07f, .63f, .34f, .34f, .66f, .34f};
constexpr float durations[]{3.2f, 2.9f, 3.6f, 3.1f, 3.5f, 2.1f, 3.25f, 3.3f, 2.7f, 3};
constexpr float moveKey[]{1.31f, 1.32f, 1.85f, 1.63f, 1.74f, .78f, 1.257f, 1.54f, 1.06f, 1.15f};
struct Pose {
    Parts joints;
    V4 expression{}, detail{}, accent{};
    float rise = 0, shadow = 1, shadowWidth = 1, light = 0;
    optional<float> studio;
    optional<Prop> prop;
    Transform& operator[](const string& key) { return joints[key]; }
    const Transform& operator[](const string& key) const;
    void show(const string& key, float value = 1) { joints[key].size = splat(max(0, value)); }
    vector<Mat> matrices(const Rig& rig) const;
    Pose toward(const Pose& target, float t, const Arcs& arcs = {}) const;
    void arm(float side, V3 middle, V3 hand, V3 turn, float grip, optional<float> index = {},
             optional<float> thumb = {});
    void reach(float side, const Hands& hands, Grip grip, V3 point, V3 normal, V3 tangent, float weight,
               float clearance = 0, float elbow = 0, float scale = 1);
    void look(const Sockets& rig, float t, float fill, bool still);
    static Pose interaction(Move action, float seconds, float fill, const Sockets& sockets,
                            const Hands& hands, bool still = false, bool leaned = false,
                            optional<float> breathing = {}, float releasing = 0);
    static Pose object(const Rig& bones, float fill, float time, bool still, string_view model = "",
                       Pulse response = {});
    static Pose sample(Clip clip, float seconds, bool still = false);
    void instrument(const Rig& rig, string_view model, float t, Pulse hit);
    void city(const Rig& bones, float time);
    void glance(string_view model, float seconds);
    void worry(float angle, float weight = 1);
    void follow(float a, float ripple, float roll = 0);
    void hip(float a, float counter = 0);
    void waveHello(float t, float a);
    void arrive(float t);
    void point(float t, float a);
    void waiting(float t, float a);
    void surprise(float t, float a);
    void weather(Clip id, float t, float a);
    void celebrate(float t, float a, bool landing, bool still);
    void confetti(float t);
    void dance(float t, float a, bool shuffle);
    void plant(float stride);
};
struct Release {
    Move action;
    double start;
    float from, to, clock, amount, speed;
    bool held;
    double end;
    static optional<Release> begin(Move action, double now, double began, bool held, float fill);
    Pose pose(double now, const Sockets& rig, const Hands& hands) const;
};
class Animator {
  public:
    Clip clip;
    double started;
    optional<Move> action;
    bool celebrated;
    std::shared_ptr<const Sockets> sockets;
    std::shared_ptr<const Hands> hands;
    std::shared_ptr<const Rig> portrait;
    float value = .74f;
    string model;
    Animator(Clip clip, double time, string model = "mascot")
        : clip(clip), started(time), celebrated(clip == Clip::landing), model(std::move(model)) {}
    void beginPlayback(double time);
    void play(Clip target, double time, bool reduced);
    void interact(Move target, double time, bool reduced);
    void score(double time) { scoring = time; }
    float shine(double time) const { return scoring ? hold(0, .09f, .1f, .54f, time - *scoring) : 0; }
    float reflection(double time) const { return scoring ? ease(0, .52f, time - *scoring) : 0; }
    Pose pose(double now, bool reduced) const;

  private:
    optional<Pose> source, previous;
    optional<Release> release;
    optional<double> scoring;
    Arcs arcs;
    void interrupt(double time, bool reduced);
    void planTurn();
    Pose sample(float elapsed, bool still) const;
};
} // namespace earth::cast
