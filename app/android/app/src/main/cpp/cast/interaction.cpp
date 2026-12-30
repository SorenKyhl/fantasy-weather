#include "rig.hpp"
namespace earth::cast {
namespace {
// Distance and derivative of the outgoing hand path. Slow the quick reaches
// so that a retarget can keep the palm on the physical staff until release.
std::pair<float, float> travel(Move move, float t) {
    float length = t, speed = 1;
    auto slow = [&](float a, float b, float weight) {
        float u = clamp((t - a) / (b - a));
        length += weight * u * u * (3 - 2 * u);
        speed += weight * 6 * u * (1 - u) / (b - a);
    };
    switch (move) {
    case Move::lean:
        slow(0, .82f, 1.44f);
        slow(1.92f, 2.79f, 1.51f);
        break;
    case Move::hug:
        slow(.07f, 1.21f, 1.11f);
        slow(1.88f, 3, 1.22f);
        break;
    case Move::peek:
        slow(.09f, .52f, .32f);
        slow(.51f, 1.11f, 1.37f);
        slow(2.16f, 2.8f, 1.06f);
        slow(2.88f, 3.3f, .38f);
        break;
    case Move::snow:
        slow(.58f, 1.161f, .77f);
        slow(1.25f, 1.8f, .82f);
        break;
    case Move::spin:
        slow(0, .42f, .36f);
        slow(.79f, 2.21f, 1.88f);
        slow(2.54f, 3.24f, .29f);
        break;
    default:
        break;
    }
    return {length, speed};
}
struct Ruler {
    const Sockets& rig;
    float amount;
    V3 base{.916f, 0, .37f}, floor{.916f, 0, .37f}, angle{};
    float size = .743f, cap = 0, glint = 0, reflection = 0, press = 0, bank = 1;
    optional<float> pour;
    Transform anchor() const { return {base, angle, splat(size)}; }
    Quat rotation() const { return anchor().rotation(); }
    V3 at(V3 local) const { return base + rotation().act(local * size); }
    void hold(V3 pivot, V3 p) { base = p - rotation().act(pivot * size); }
    Transform crown() const {
        return {V3{0, .043f * cap - .027f * press, 0}, V3{0, 0, .12f * cap},
                volume(1 + .09f * cap - .085f * press)};
    }
    void hit(float elapsed, float force = 1) {
        angle.z += force * .103f * ring(elapsed, .79f);
        cap += force * ring(elapsed - .039f, .96f, 2.25f);
        float flash = cast::hold(.008f, .092f, .104f, .44f, elapsed);
        if (flash > glint) {
            glint = flash;
            reflection = ease(.01f, .4f, elapsed);
        }
    }
    Prop companion(float t) const {
        auto pose = Pose::object(rig.bones, amount, t, true);
        pose["cap"] = crown();
        for (int i = 0; i < 3; ++i)
            pose.show("flake" + std::to_string(i), 0);
        Mat local = anchor().matrix().inverse();
        float floorScale = .694f * bank;
        pose["bank"] = {local.point(floor),
                        {},
                        V3{floorScale * .8f, floorScale * .76f, floorScale * .89f} / size,
                        rotation().inverse()};
        if (pour) {
            float time = *pour;
            float u = ease(0, .31f, time) * (1 - ease(.78f, 1.38f, time));
            auto& deform = pose["cap"];
            deform.size *= V3{1 - .13f * u, 1 - .65f * u, 1 - .16f * u};
            deform.shift.y -= .025f * u;
            Mat inverse = deform.matrix(rig.cap).inverse() * local;
            // Released grains follow gravity in stage space while the cap turns away.
            for (size_t i = 0; i < rig.grains.size(); ++i) {
                V3 pivot = rig.grains[i];
                float k = i, phase = (time - .011f * k) / (.425f + .041f * cos(k * 3.8f));
                auto key = "powder" + std::to_string(i);
                if (phase <= 0 || phase >= 1) {
                    pose.show(key, 0);
                    continue;
                }
                V3 grip = V3{.916f, 0, .37f} + rig.left * size + V3{-.06f, .77f, .39f};
                V3 origin = grip + Quat(1.124f, V3{0, 0, 1}).act((pivot - rig.left) * size);
                V3 land = {-.43f + .47f * sin(k * 4.41f), 1.718f + .074f * cos(k), .49f + .087f * sin(3 * k)};
                V3 position = origin + (land - origin) * V3{phase, phase * phase, phase} +
                              V3{-.06f, .57f + .26f * sin(k), .13f} * phase * (1 - phase);
                float radius = 1.87f * cast::hold(0, .18f, .78f, 1, phase);
                pose[key] = {inverse.point(position) - pivot,
                             {},
                             splat(radius) / deform.size,
                             deform.rotation().inverse()};
            }
        }
        return {anchor(), std::move(pose.joints), amount, glint, reflection, min(1, bank), floor, floorScale};
    }
};
struct Mitt {
    V3 point, normal, up{0, 1, 0};
    Grip grip = Grip::clasp;
    float weight, gap = 0, bow = 0, scale = 1;
    void apply(float side, const Hands& hands, const Ruler& ruler, Pose& pose) const {
        pose.reach(side, hands, grip, ruler.at(point), ruler.rotation().act(normal), ruler.rotation().act(up),
                   weight, gap, bow, scale);
    }
};
} // namespace

optional<Release> Release::begin(Move old, double now, double began, bool held, float fill) {
    float age = now - began, duration = durations[int(old)];
    float origin = held ? min(age, moveKey[int(old)]) : age;
    if (origin >= duration - .12f) return {};
    float commit = old == Move::snow      ? 1.06f
                   : old == Move::spin    ? 1.16f
                   : old == Move::welcome ? 1.29f
                                          : .5f * duration;
    auto [from, speed] = travel(old, origin);
    float to = origin < commit ? 0 : travel(old, duration).first;
    float pace = held ? 5.72f : old == Move::lean ? 3.09f : old == Move::spin ? 3.42f : 3.75f;
    return Release{old, now, from, to, age, fill, speed, held, now + double(.092f + abs(to - from) / pace)};
}
Pose Release::pose(double time, const Sockets& rig, const Hands& hands) const {
    float u = clamp((time - start) / (end - start)), dt = time - start;
    float slope = held && clock >= moveKey[int(action)] ? 0 : speed;
    float value = from + (to - from) * u * u * (3 - 2 * u) + slope * dt * (1 - u) * (1 - u);
    float lo = 0, hi = durations[int(action)];
    for (int j = 0; j < 24; ++j) {
        float mid = .5f * (lo + hi);
        if (travel(action, mid).first < value)
            lo = mid;
        else
            hi = mid;
    }
    return Pose::interaction(action, .5f * (lo + hi), amount, rig, hands, false, held, clock + dt,
                             ease(0, .22f, dt));
}
Prop Prop::portrait(const Sockets& sockets, float t, float fill, bool still) {
    Ruler g{sockets, fill};
    g.base = g.floor = V3{.968f, 0, .722f};
    g.size = .562f;
    g.bank = .66f;
    if (!still) g.hit(t - 1.29f);
    return g.companion(t);
}

Pose Pose::interaction(Move action, float seconds, float fill, const Sockets& sockets, const Hands& hands,
                       bool still, bool leaned, optional<float> breathing, float releasing) {
    float key = moveKey[int(action)], duration = durations[int(action)];
    float t = still ? key : leaned ? min(key, seconds) : max(0, seconds);
    float clock = still ? 0 : breathing.value_or(seconds);
    auto a = tau * clock / duration;
    auto breath = sin(a);
    auto idle = fmodf(clock, 3.7f);
    auto awake = cast::blink(idle, 2.82f);
    auto blink = max(awake, cast::blink(t, 0.27f), cast::blink(t, duration - 0.39f, 0.16f));
    Pose p;
    for (auto key : attachments)
        p.show(key, 0);
    p.expression = v4(still ? 0 : blink, 0, 0.90f, 0.54f + 0.042f * breath);
    p.studio = 0.91f * breath;
    p["base"].shift.x = -0.414f;
    p["body"].shift = v3(0.014f * sin(a * 2), 0.014f * breath, 0);
    p["body"].turn = v3(-0.041f + 0.013f * breath, 0.131f + 0.036f * breath, 0.035f * cos(a));
    p["body"].size = cast::volume(1 + 0.012f * breath);
    p["footL"].turn.y = -0.18f;
    p["footR"].turn.y = 0.19f;

    Ruler g{sockets, fill};
    optional<Mitt> right, left;
    auto ease = [&](float x, float y) { return cast::ease(x, y, t); };
    auto hold = [&](float x, float y, float z, float w) { return cast::hold(x, y, z, w, t); };
    auto ring = [&](float x, float d) { return cast::ring(t - x, d); };
    auto gaze = hold(0.053f, 0.19f, duration - 0.63f, duration - 0.19f);
    p.accent.x = gaze * 0.82f;
    float nod = 0;
    float squash = 0;
    float turn = 0.24f * gaze;
    float tilt = 0;
    auto slide = V3{};
    float cheer = 0;
    float thumbs = 0;
    float arc = 0;
    float step = 0;
    float react = 0;

    switch (action) {
    case Move::welcome: {
        // Collect, carry for two steps, then plant butt first.
        auto grip = hold(0.18f, 0.52f, 2.32f, 2.72f);
        auto collect = hold(0.33f, 0.59f, 0.60f, 0.94f);
        auto walk = hold(0.54f, 0.99f, 1.48f, 1.94f);
        auto lift = hold(0.55f, 0.94f, 1.66f, 1.986f);
        auto down = hold(1.88f, 2.03f, 2.046f, 2.43f);
        auto rock = sin((t - 0.56f) * 8.75f) * lift;
        auto travel = -0.213f * walk;
        p["base"].shift.x += travel;
        g.base += v3(travel - 0.077f * lift, 0.28f * lift + 0.039f * rock, 0.105f * lift);
        g.angle.z = 0.13f * rock - 0.097f * lift;
        g.hit(t - 1.986f, 1.42f);
        right = Mitt{.point = sockets.left, .normal = v3(-1, 0, 0), .weight = grip};
        slide.y = 0.059f * lift;
        squash = 0.106f * collect + 0.148f * down - 0.051f * lift;
        tilt = -0.147f * collect + 0.082f * rock - 0.176f * down;
        step = 0.31f * rock;
        arc = 0.8f * walk;
        cheer = hold(2.08f, 2.39f, 2.68f, 3.14f);
        react = ring(1.97f, 0.79f);
        break;
    }
    case Move::lean: {
        auto settle = cast::spring(t - 0.19f, 0.94f) * (1 - ease(2.01f, 2.65f));
        auto grip = hold(0.08f, 0.71f, 2.01f, 2.61f);
        g.press = hold(0.659f, 0.767f, 2.01f, 2.207f);
        g.hit(t - 0.71f, 0.59f);
        tilt = -0.181f * settle;
        turn -= 0.208f * settle;
        slide.x = 0.139f * settle;
        thumbs = hold(0.58f, 0.99f, 1.92f, 2.43f);
        float blinkHold = leaned && !still ? cast::hold(0.83f, 1.015f, 1.64f, 1.87f, idle) : 1;
        p.expression.y = (1 - p.expression.x) * hold(0.85f, 1.025f, 1.56f, 1.77f) * blinkHold;
        p.accent.x *= 1 - thumbs;
        right =
            Mitt{.point = g.crown().matrix(sockets.cap).point(sockets.lean),
                 .normal = g.crown().rotation().act(v3(0, 1, 0)),
                 .up = v3(1, 0, 0),
                 .grip = Grip::flat,
                 .weight = grip,
                 .gap = 0.205f * hold(0.12f, 0.53f, 0.56f, 0.71f) + 0.16f * hold(2.01f, 2.16f, 2.22f, 2.56f),
                 .bow = 0.041f};
        break;
    }
    case Move::measure: {
        // The eyes track the waterline before the head. Tap that
        // actual level, including very low and full-scale readings.
        auto read = hold(0.2f, 0.7f, 2.46f, 3.21f);
        auto tip = hold(0.49f, 1.18f, 2.16f, 2.84f);
        auto tap = hold(1.61f, 1.798f, 1.914f, 2.17f);
        auto dip = hold(2.02f, 2.255f, 2.294f, 2.66f);
        if (!still) {
            g.amount *= ease(0.27f, 1.584f);
        }
        g.hit(t - 1.797f, 0.725f);
        auto level = sockets.reading(g.amount);
        right = Mitt{.point = v3(sockets.left.x, level.y, 0),
                     .normal = v3(-1, 0, 0),
                     .grip = Grip::tap,
                     .weight = tip,
                     .gap = 0.107f * (1 - tap),
                     .bow = -0.041f};
        p.accent.y = (g.amount * 1.56f - 0.973f) * gaze;
        slide.x = -(0.082f + 0.087f * g.amount) * read;
        slide.y = -0.125f * read * (1 - g.amount);
        turn += 0.083f * read;
        tilt = -0.102f * read;
        nod = (0.24f - 0.265f * g.amount) * read + 0.21f * dip - 0.079f * ring(2.3f, 0.64f);
        thumbs = hold(2.17f, 2.53f, 2.84f, 3.18f);
        p.accent.x *= 1 - thumbs;
        p.expression.w += 0.29f * dip;
        break;
    }
    case Move::hug: {
        auto bring = hold(0.39f, 1.21f, 2.01f, 2.74f);
        auto squeeze = hold(1.05f, 1.36f, 1.77f, 2.09f);
        auto approach = hold(0.08f, 0.74f, 2.33f, 2.94f);
        auto center = hold(0.22f, 1.12f, 2.02f, 2.78f);
        auto lift = hold(0.12f, 0.575f, 2.52f, 2.956f);
        auto liftArc = 4 * bring * (1 - bring);
        p["base"].shift.x += 0.296f * center;
        g.base += v3(-0.497f * bring - 0.057f * squeeze, 0.125f * liftArc - 0.014f * bring + 0.042f * squeeze,
                     0.601f * lift + 0.074f * liftArc);
        g.angle.z = -0.066f * bring + 0.052f * ring(1.17f, 0.84f);
        g.press = squeeze;
        g.hit(t - 1.234f, 0.42f);
        g.hit(t - 2.735f, 0.63f);
        right = Mitt{.point = sockets.right, .normal = v3(1, 0, 0), .weight = approach, .bow = 0.109f};
        left = Mitt{.point = sockets.left,
                    .normal = v3(-1, 0, 0),
                    .weight = hold(0.59f, 1.06f, 2.01f, 2.56f),
                    .bow = 0.097f};
        p.expression.x = max(p.expression.x, hold(1.02f, 1.194f, 1.933f, 2.131f));
        p.expression.w *= 1 - 0.82f * squeeze;
        p.accent.x *= 1 - bring;
        nod = 0.107f * squeeze + 0.047f * ring(1.33f, 0.638f);
        squash = 0.073f * squeeze - 0.018f * liftArc;
        tilt = -0.179f * squeeze;
        turn *= 1 - bring;
        slide.y = 0.048f * liftArc;
        break;
    }
    case Move::snow: {
        auto reach = hold(0.11f, 0.418f, 1.598f, 2.08f);
        auto lift = hold(0.424f, 1.038f, 1.265f, 1.794f);
        auto crane = hold(0.725f, 1.051f, 1.357f, 1.696f);
        auto pause = hold(1.24f, 1.51f, 1.96f, 2.33f);
        auto duck = hold(0.66f, 1.04f, 1.51f, 1.86f);
        auto shake = hold(1.91f, 2.14f, 2.53f, 2.92f) * (1 - releasing);
        auto tossed = shake * sin(27 * (t - 1.996f));
        auto catchSnow = hold(1.275f, 1.612f, 2.046f, 2.446f);
        auto pivot = g.at(sockets.left) + v3(-0.06f * crane, 0.77f * lift, 0.39f * crane);
        g.angle.z = 1.124f * crane;
        g.hold(sockets.left, pivot);
        if (!still) {
            g.pour = t - 1.061f;
        }
        g.hit(t - 1.035f, 0.84f);
        g.hit(t - 1.797f, 0.71f);
        right = Mitt{.point = sockets.left, .normal = v3(-1, 0, 0), .weight = reach, .bow = 0.093f};
        p.show("powder", catchSnow);
        p["powder"].shift = v3(0.059f * tossed, 0.051f * ring(1.531f, 0.66f) + 0.024f * shake, 0);
        p["powder"].turn.z = -0.089f * tossed;
        for (int i = 0; i <= 1; ++i) {
            float d = i == 0 ? -1 : 1;
            auto flake = "flake" + std::to_string(i);
            auto u = clamp((t - 2.08f - float(i) * 0.137f) / 0.79f);
            p.show(flake, 0.96f * (1 - releasing) * cast::hold(0, 0.24f, 0.65f, 1, u));
            p[flake].shift = v3(d * (0.87f * u - 0.439f), 0.13f + 0.45f * u - 1.29f * u * u, 0.37f);
            p[flake].turn.z = d * 3 * u;
        }
        p.expression.x = max(p.expression.x, pause, shake);
        p.accent.y = 0.82f * crane;
        p.expression.w *= 1 - 0.68f * pause;
        squash = 0.107f * duck + 0.083f * pause;
        nod = -0.12f * crane;
        tilt = -0.12f * lift + 0.112f * tossed;
        turn += 0.285f * tossed;
        react = 0.41f * tossed + ring(1.44f, 0.66f);
        arc = shake;
        break;
    }
    case Move::bump: {
        auto load = hold(0.13f, 0.414f, 0.45f, 0.7f);
        auto fist = hold(0.385f, 0.731f, 0.825f, 1.304f);
        auto follow = hold(0.49f, 0.805f, 0.903f, 1.383f);
        g.hit(t - 0.727f, -1.68f);
        right = Mitt{.point = sockets.left, .normal = v3(-1, 0, 0), .weight = fist, .bow = 0.10f};
        tilt = 0.168f * load - 0.17f * follow + 0.054f * ring(0.754f, 0.847f);
        slide.x = -0.062f * load + 0.147f * follow;
        squash = 0.103f * load - 0.063f * follow;
        react = ring(0.73f, 0.79f);
        p.expression.y = (1 - p.expression.x) * hold(0.651f, 0.75f, 0.97f, 1.12f);
        cheer = hold(0.679f, 0.968f, 1.41f, 1.867f);
        break;
    }
    case Move::spin: {
        // Palm behind the pivot. The long axis clears the shoulder,
        // and the pivot follows an arc before the turn accelerates.
        auto grasp = hold(0.036f, 0.434f, 2.64f, 3.14f);
        auto wind = hold(0.41f, 0.69f, 0.71f, 1.056f);
        auto fly = hold(0.486f, 0.956f, 2.022f, 2.613f);
        auto turnAmount = ease(0.84f, 2.122f);
        auto bend = hold(0.27f, 0.58f, 0.66f, 0.97f) + hold(2.38f, 2.62f, 2.659f, 3);
        auto orbit = sin(tau * turnAmount);
        auto hub = g.at(sockets.hub) +
                   v3(0.102f * orbit, 0.343f * fly + 0.228f * sin(pi * turnAmount), 0.941f * fly);
        g.angle.z = 0.314f * wind - tau * turnAmount * 2 - 0.114f * ring(2.119f, 0.43f);
        g.hold(sockets.hub, hub);
        g.hit(t - 2.623f, 1.07f);
        if (t >= 1.281f && t < 1.65f) {
            g.glint = hold(1.281f, 1.382f, 1.426f, 1.65f);
            g.reflection = ease(1.281f, 1.65f);
        }
        right = Mitt{.point = sockets.hub,
                     .normal = v3(0, 0, -1),
                     .up = g.rotation().inverse().act(v3(0, 1, 0)),
                     .weight = grasp,
                     .bow = 0.122f,
                     .scale = 1.03f};
        step = sin(2 * tau * turnAmount) * fly;
        tilt = -0.169f * step + 0.107f * wind;
        arc = fly;
        squash = 0.094f * bend - 0.059f * abs(step);
        turn += 0.167f * step;
        slide += v3(-0.078f * fly, 0.082f * step * step, 0);
        p.expression.w += 0.389f * fly;
        react = ring(2.59f, 0.58f);
        break;
    }
    case Move::peek: {
        auto slideIn = hold(0.19f, 0.962f, 2.38f, 3.056f);
        auto glance = hold(1.035f, 1.488f, 1.895f, 2.26f);
        auto tuck = hold(0.37f, 0.926f, 2.234f, 2.92f);
        auto stay = hold(0.06f, 0.477f, 2.93f, 3.282f);
        g.base += v3(-0.649f * slideIn, 0, 0.729f * stay);
        g.floor = g.base;
        g.angle.z = -0.046f * glance;
        right = Mitt{
            .point = sockets.right, .normal = v3(1, 0, 0), .weight = hold(0.478f, 1.021f, 2.245f, 2.824f)};
        p["base"].shift.x += 0.624f * slideIn;
        slide.x = -0.527f * glance;
        slide.y = 0.123f * glance - 0.116f * tuck;
        turn = 0.041f * slideIn - 0.195f * glance;
        tilt = 0.215f * glance - 0.046f * ring(1.45f, 0.84f);
        p.accent.x = -0.941f * hold(0.831f, 1.219f, 1.55f, 1.856f);
        p.expression.y = (1 - p.expression.x) * hold(1.416f, 1.567f, 1.718f, 1.882f);
        slide.y += 0.043f * sin(pi * slideIn);
        break;
    }
    case Move::slip: {
        auto skid = hold(0.294f, 0.692f, 0.931f, 1.59f);
        auto catchIt = hold(0.493f, 0.809f, 1.579f, 2.099f);
        auto impact = hold(0.723f, 0.898f, 0.923f, 1.317f);
        auto exhale = hold(1.528f, 1.848f, 1.931f, 2.409f);
        g.angle.z = 0.153f * skid;
        g.hit(t - 0.802f, 1.25f);
        right = Mitt{.point = sockets.left, .normal = v3(-1, 0, 0), .weight = catchIt, .bow = 0.051f};
        step = -1.49f * skid;
        arc = skid;
        auto wobble = ring(1.203f, 0.88f);
        tilt = 0.142f * wobble + 0.207f * skid - 0.196f * impact + 0.044f * ring(0.84f, 0.637f);
        slide = v3(-0.062f * skid, -0.108f * skid, 0);
        react = 0.866f * ring(0.816f, 0.828f);
        squash = 0.116f * impact;
        p.expression.z -= 0.827f * skid;
        p.expression.w += 0.272f * skid;
        p.expression.x = max(p.expression.x, exhale);
        p.worry(0.577f * skid, skid);
        p.show("oops", hold(0.49f, 0.72f, 1.317f, 1.743f));
        p["oops"].shift.y = 0.126f * ring(0.61f, 0.68f);
        break;
    }
    case Move::nudge:
        break;
    }
    p["body"].turn += v3(nod, turn, tilt);
    p["body"].shift += slide + v3(0, -0.089f * squash, 0);
    p["body"].size *= cast::volume(1 - squash);
    p["band"].turn.z = 0.019f * sin(a * 2 - 0.58f) + 0.084f * react;
    p["band"].shift.y = 0.011f * sin(a - 0.68f) + 0.056f * react;
    p.shadowWidth = 1 + squash;
    for (float d : {-1.f, 1.f}) {
        const string name = d < 0 ? "L" : "R";
        auto lift = max(0, step * d);
        p["thigh" + name].shift += v3(d * lift * 0.073f, lift * 0.137f, lift * 0.129f);
        p["foot" + name].turn += v3(-0.37f * lift, 0, 0.23f * d * lift);
        p["cheek" + name].shift.y = 0.012f * react + 0.004f * sin(a - 0.34f * d);
        auto swing = 0.024f * sin(a + 0.5f * d);
        auto liftArm = d == 1 ? float(0) : arc + cheer;
        auto hand = v3(d * ((d > 0 ? 0.524f : 0.737f) + swing + 0.229f * liftArm),
                       0.536f + swing + 0.723f * liftArm + 0.321f * thumbs,
                       (d > 0 ? 0.428f : 0.324f) + 0.142f * liftArm + 0.141f * thumbs);
        auto elbow =
            v3(d * ((d > 0 ? 0.619f : 0.789f) + 0.068f * liftArm), 0.643f + 0.242f * liftArm, 0.133f);
        p.arm(d, elbow, hand, v3(0.37f, -0.42f * d, -d * (1.05f - 0.59f * liftArm)), 0.718f + 0.172f * thumbs,
              {}, d < 0 ? optional<float>{0.718f * (1 - thumbs)} : std::nullopt);
    }
    switch (action) {
    case Move::welcome:
        p.plant(-0.213f);
        break;
    case Move::hug:
        p.plant(0.296f);
        break;
    case Move::peek:
        p.plant(0.624f);
        break;
    default:
        break;
    }
    p["thumbL"].turn.z -= 0.93f * thumbs;
    p["thumbL"].size.y += 0.34f * thumbs;
    if (right) {
        right->apply(1, hands, g, p);
    }
    if (left) {
        left->apply(-1, hands, g, p);
    }
    if (still) {
        g.glint = 0;
    }
    p.prop = g.companion(clock);
    return p;
}
void Pose::plant(float stride) {

    auto u = clamp(((*this)["base"].shift.x + 0.414f) / stride);
    for (float d : {-1.f, 1.f}) {
        const string name = d < 0 ? "L" : "R";
        auto ahead = d * stride > 0;
        auto portion = ahead ? cast::ease(0, 0.5f, u) : cast::ease(0.5f, 1, u);
        auto lift = 4 * portion * (1 - portion);
        auto offset = stride * (portion - u);
        auto thigh = "thigh" + name, shoe = "foot" + name;
        auto pivot = v3(0.23f * d, 0.491f, 0.023f);
        auto ankle = v3(0.334f * d, 0.146f, 0.04f);
        (*this)[thigh].shift = v3(0.47f * offset, 0.072f * lift, 0.079f * lift);
        (*this)[thigh].turn.z = 1.39f * offset;
        (*this)[shoe].shift =
            (*this)[thigh].matrix(pivot).inverse().point(ankle + v3(offset, 0.119f * lift, 0.092f * lift)) -
            ankle;
        (*this)[shoe].turn = v3(-0.266f * lift, 0.189f * d, 0.127f * lift * d - 1.39f * offset);
    }
}
} // namespace earth::cast
