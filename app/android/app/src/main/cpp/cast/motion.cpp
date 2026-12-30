#include "rig.hpp"
namespace earth::cast {

Quat Quat::between(V3 a, V3 b) {
    auto h = a + b;
    if (length2(h) < 1e-12f) {
        V3 other = abs(a.x) < .7f ? V3{1, 0, 0} : V3{0, 1, 0};
        return Quat(vec4(normalize(cross(a, other)), 0));
    }
    h = normalize(h);
    return Quat(vec4(cross(a, h), dot(a, h)));
}

Quat Quat::basis(V3 a, V3 b, V3 c) {
    float trace = a.x + b.y + c.z;
    V4 q;
    if (trace >= 0)
        q = V4{b.z - c.y, c.x - a.z, a.y - b.x, 1 + trace};
    else if (a.x > b.y && a.x > c.z)
        q = V4{1 + a.x - b.y - c.z, a.y + b.x, a.z + c.x, b.z - c.y};
    else if (b.y > c.z)
        q = V4{a.y + b.x, 1 + b.y - a.x - c.z, b.z + c.y, c.x - a.z};
    else
        q = V4{a.z + c.x, b.z + c.y, 1 + c.z - a.x - b.y, a.y - b.x};
    return Quat(normalize(q));
}

Quat slerp(Quat a, Quat b, float t, bool longest) {
    if ((dot(a.q, b.q) < 0) != longest) b.q = -b.q;
    float theta = 2 * atan2f(length(a.q - b.q), length(a.q + b.q));
    if (theta < .0001f) return Quat(normalize(mix(a.q, b.q, t)));
    return Quat(normalize(a.q * sin((1 - t) * theta) + b.q * sin(t * theta)));
}

Mat Mat::rotation(Quat q) {
    return {vec4(q.act({1, 0, 0}), 0), vec4(q.act({0, 1, 0}), 0), vec4(q.act({0, 0, 1}), 0)};
}
Mat Mat::inverse() const {
    V3 a = cross(y.xyz, z.xyz), b = cross(z.xyz, x.xyz), c = cross(x.xyz, y.xyz);
    float scale = 1 / dot(x.xyz, a);
    Mat inv{scale * V4{a.x, b.x, c.x, 0}, scale * V4{a.y, b.y, c.y, 0}, scale * V4{a.z, b.z, c.z, 0}};
    inv.p = vec4(inv.vector(-p.xyz), 1);
    return inv;
}
Quat Transform::rotation() const {
    if (axis) return *axis;
    return Quat(turn.z, V3{0, 0, 1}) * Quat(turn.y, V3{0, 1, 0}) * Quat(turn.x, V3{1, 0, 0});
}
Mat Transform::matrix(V3 p, const Mat* basis) const {
    if (basis && !axis && !length2(turn) && !length2(size - splat(1)) && !length2(shift)) return {};
    Mat m = Mat::rotation(rotation());
    m.x *= size.x;
    m.y *= size.y;
    m.z *= size.z;
    if (basis) {
        // Tilted mechanical parts rotate and translate about their own
        // authored axes. The inverse bind and pivot remain in mesh space.
        Mat transpose{vec4(basis->transposeVector({1, 0, 0}), 0), vec4(basis->transposeVector({0, 1, 0}), 0),
                      vec4(basis->transposeVector({0, 0, 1}), 0)};
        m = *basis * m * transpose;
        m.p = vec4(p + basis->vector(shift) - m.vector(p), 1);
    } else
        m.p = vec4(shift + p + m.vector(-p), 1);
    return m;
}

float spring(float t, float duration, float waves, float drag) {
    if (t <= 0) return 0;
    float u = t / duration;
    if (u >= 1) return 1;
    float w = tau * waves;
    return 1 - exp(-drag * u) * (cos(w * u) + drag / w * sin(w * u)) * (1 - ease(.72f, 1, u));
}
float ring(float t, float duration, float waves) {
    float u = t / duration;
    if (u <= 0 || u >= 1) return 0;
    return sin(tau * waves * u) * exp(-4.8f * u) * ease(0, .026f, t) * (1 - ease(.76f, 1, u));
}

Level::Level(float initial, string_view style) : from(initial), target(initial) {
    if (style == "snowGauge")
        timing = {.032f, .81f, .058f};
    else if (style == "rainGauge")
        timing = {0, .66f, .094f};
    else if (style == "heatGauge")
        timing = {.085f, .764f, .066f};
    else if (style == "coldGauge")
        timing = {.012f, .915f, .04f};
    else if (style == "lightning")
        timing = {.222f, .524f, .052f};
    else
        timing = {0, .78f, .075f};
}
Pulse Level::response(double now, bool reduced) const {
    if (reduced || from == target) return {};
    return {float(now - (began + timing.y * duration)), min(1, .412f + abs(target - from))};
}
float Level::sample(double now) const {
    float u = (now - began) / duration;
    if (u <= 0) return from;
    if (u >= 1) return target;
    float f = ease(timing.x, timing.y, u), start = timing.y - .102f;
    float settle = ring(u - start, 1 - start, 1.27f);
    float coast = u * exp(-11 * u) * (1 - ease(.46f, .76f, u));
    float rebound = min(abs(target - from) * timing.z, min(1 - target, target) * .72f);
    return clamp(from + (target - from) * f + (target >= from ? rebound : -rebound) * settle +
                 velocity * coast);
}
float Level::read(double now, bool reduced) {
    if (reduced) set(target, now, true);
    return sample(now);
}
void Level::set(float value, double now, bool reduced) {
    if (reduced) {
        from = target = value;
        velocity = 0;
        began = now;
        return;
    }
    if (value == target) return;
    auto at = sample(now);
    velocity = (at - sample(now - duration / 960)) * 960;
    from = at;
    target = value;
    began = now;
}

Transform Transform::blended(const Transform& end, float t, const Arc* arc) const {
    Quat a = rotation(), b = end.rotation();
    bool longest = arc && dot(a.q, arc->from) * dot(b.q, arc->to) * dot(a.q, b.q) < 0;
    auto s = mix(size, end.size, t);
    return {mix(shift, end.shift, t), {}, V3{max(0, s.x), max(0, s.y), max(0, s.z)}, slerp(a, b, t, longest)};
}
static Parts blendParts(const Parts& a, const Parts& b, float t, const Arcs& arcs = {}) {
    Parts values;
    for (auto& [key, x] : a) {
        auto found = b.find(key);
        values[key] = x.blended(found != b.end() ? found->second : Transform{}, t,
                                arcs.contains(key) ? &arcs.at(key) : nullptr);
    }
    for (auto& [key, y] : b)
        if (!a.contains(key)) values[key] = Transform{}.blended(y, t);
    return values;
}
const Transform& Pose::operator[](const string& key) const {
    static const Transform identity{};
    auto it = joints.find(key);
    return it == joints.end() ? identity : it->second;
}
vector<Mat> Pose::matrices(const Rig& rig) const {
    vector<Mat> result;
    result.reserve(rig.size());
    for (auto& joint : rig) {
        auto& part = (*this)[joint.name];
        auto m = length2(part.size) == 0
                     ? Mat::zero()
                     : part.matrix(joint.pivot, joint.motionBasis ? &*joint.motionBasis : nullptr);
        result.push_back(joint.parent >= 0 ? result[joint.parent] * m : m);
    }
    return result;
}
Pose Prop::pose() const {
    Pose p;
    p.joints = joints;
    p.detail.x = value;
    p.accent.w = 1;
    p.light = glint;
    p.accent.z = reflection;
    return p;
}
optional<Prop> Prop::blend(const optional<Prop>& a, const optional<Prop>& b, float t) {
    if (!a && !b) return {};
    auto parked = [](Prop p) {
        p.model.shift.x += .51f;
        p.floor.x += .51f;
        p.model.size = {};
        p.shadow = 0;
        return p;
    };
    Prop x = a ? *a : parked(*b), y = b ? *b : parked(*a);
    x.model = x.model.blended(y.model, t);
    if (x.model.size.x <= .00001f) return {};
    x.joints = blendParts(x.joints, y.joints, t);
    x.value = clamp(mix(x.value, y.value, t));
    x.glint = clamp(mix(x.glint, y.glint, t));
    x.reflection = clamp(mix(x.reflection, y.reflection, t));
    x.shadow = clamp(mix(x.shadow, y.shadow, t));
    x.size = mix(x.size, y.size, t);
    x.floor = mix(x.floor, y.floor, t);
    return x;
}
Pose Pose::toward(const Pose& other, float t, const Arcs& arcs) const {
    if (t == 0) return *this;
    if (t == 1) return other;
    Pose p;
    p.expression = mix(expression, other.expression, t);
    for (int i = 0; i < 4; ++i)
        p.expression[i] = clamp(p.expression[i]);
    p.expression.y = min(p.expression.y, 1 - p.expression.x);
    p.detail = mix(detail, other.detail, t);
    p.accent = mix(accent, other.accent, t);
    p.rise = mix(rise, other.rise, t);
    p.shadow = max(0, mix(shadow, other.shadow, t));
    p.shadowWidth = mix(shadowWidth, other.shadowWidth, t);
    p.studio = mix(studio.value_or(0), other.studio.value_or(0), t);
    p.light = clamp(mix(light, other.light, t));
    p.joints = blendParts(joints, other.joints, t, arcs);
    p.prop = Prop::blend(prop, other.prop, t);
    return p;
}

void Animator::beginPlayback(double time) {
    started = time;
    release.reset();
    arcs.clear();
    source.reset();
    previous.reset();
    if (scoring) scoring = time;
}
void Animator::interrupt(double time, bool reduced) {
    if (!reduced && release && time < release->end) return;
    auto old = action;
    if (!old && clip == Clip::gauge) old = Move::lean;
    if (!reduced && sockets && hands && old && *old != Move::nudge && time - started >= .25) {
        auto departure = Release::begin(*old, time, started, !action, value);
        if (departure) {
            release = departure;
            started = departure->end;
            previous = departure->pose(started - 1. / 480, *sockets, *hands);
            source = departure->pose(started, *sockets, *hands);
            return;
        }
    }
    if (reduced) {
        source.reset();
        previous.reset();
    } else {
        auto was = pose(time - 1. / 480, false);
        auto visible = pose(time, false);
        previous = std::move(was);
        source = std::move(visible);
    }
    release.reset();
    started = time;
}
void Animator::planTurn() {
    arcs.clear();
    if (!source) return;
    auto middle = sample(.125f, false);
    for (auto& [key, t] : source->joints) {
        V4 a = t.rotation().q, b = middle[key].rotation().q;
        arcs[key] = {a, dot(a, b) < 0 ? -b : b};
    }
}
void Animator::play(Clip target, double time, bool reduced) {
    if (target == Clip::landing && celebrated) return;
    if (target == Clip::landing) celebrated = true;
    interrupt(time, reduced);
    action.reset();
    clip = target;
    planTurn();
}
void Animator::interact(Move target, double time, bool reduced) {
    interrupt(time, reduced);
    action = target;
    planTurn();
}
Pose Animator::sample(float elapsed, bool still) const {
    if (portrait) {
        auto p = Pose::object(*portrait, value, elapsed, still, model);
        if (action == Move::nudge && sockets) p.look(*sockets, elapsed, value, still);
        return p;
    }
    if (sockets && hands && (action || clip == Clip::gauge))
        return Pose::interaction(action.value_or(Move::lean), elapsed, value, *sockets, *hands, still,
                                 !action);
    return Pose::sample(clip, elapsed, still);
}
Pose Animator::pose(double time, bool reduced) const {
    if (!reduced && release && time < release->end && sockets && hands)
        return release->pose(time, *sockets, *hands);
    float elapsed = reduced ? 0 : max(0, time - started);
    auto target = sample(elapsed, reduced);
    if (reduced || !source || !previous || elapsed >= .25f) return target;
    if (elapsed == 0) return *source;
    // Preserve the incoming tangent even inside another blend.
    float advance = elapsed * exp(-28 * elapsed) * 480;
    auto moving = previous->toward(*source, 1 + advance);
    return moving.toward(target, ease(0, .25f, elapsed), arcs);
}
} // namespace earth::cast
