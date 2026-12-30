#include "rig.hpp"
namespace earth::cast {
Pose Pose::object(const Rig& bones, float fill, float time, bool still, string_view model, Pulse response) {
    Pose pose;
    float h = clamp(fill);
    pose.detail.x = h;
    pose.accent.w = 1;
    auto find = [&](string_view key) -> const Joint* {
        for (auto& j : bones)
            if (j.name == key) return &j;
        return nullptr;
    };
    if (find("cap"))
        for (auto& node : bones)
            if (node.name.starts_with("powder")) pose.show(node.name, 0);
    const Joint *bottom = find("fill"), *cap = find("level");
    if (bottom && cap) {
        float length = cap->pivot.y - bottom->pivot.y;
        pose["fill"].size = h > 0 ? v3(1, h, 1) : V3{};
        pose["level"].shift.y = length * (h - 1);
        if (h <= 0) pose["level"].size = {};
        float room = min(1, min((1 - h) * 2.31f, h * 9)), fold = room * room * (3 - 2 * room);
        float ripple = still ? 1 : min(1, .876f + .091f * cos(tau * time / 1.25f) + .223f * response.flex());
        pose["splash"].size = {fold, ripple * fold, fold};
    }
    if (still) return pose;
    if (find("portrait")) {
        pose.glance(model, time);
        return pose;
    }
    if (model.ends_with("Gauge") || model == "lightning") {
        pose.instrument(bones, model, time, response);
        return pose;
    }
    if (model.starts_with("city")) pose.city(bones, time);
    return pose;
}

// Same six-second beat as CastPose.swift. A part name identifies the
// authored joint and its pivot, so a city shares the mascot skinning pass.
void Pose::city(const Rig& bones, float time) {
    float a = tau * fmodf(time, 6) / 6, lift = .5f - .5f * cos(2 * a);
    (*this)["base"].turn = {.024f * sin(2 * a), .126f * sin(a), .017f * sin(2 * a)};
    (*this)["base"].shift.y = .043f * lift;
    shadow = .89f - .12f * lift;
    shadowWidth = .96f - .05f * lift;
    studio = .82f * sin(a);
    auto pulse = [](float x, float n) { return powf(max(0, sin(x)), n); };
    for (size_t i = 1; i < bones.size(); ++i) {
        const auto& part = bones[i];
        const auto& key = part.name;
        auto& local = (*this)[key];
        if (key == "nod")
            local.turn.z = .088f * pulse(a, 4);
        else if (key == "tail")
            local.turn.x = .36f * sin(3 * a);
        else if (key == "lookout")
            local.turn.y = .19f * sin(a);
        else if (key == "crown" || key == "sprig" || key == "bloom")
            local.turn.z = .091f * sin(2 * a - .42f) + .034f * sin(a);
        else if (key == "tip0" || key == "tip1")
            local.turn.z = .069f * sin(3 * a) * (key == "tip0" ? 1 : -1);
        else if (key == "badge")
            local.turn.z = .093f * sin(2 * a);
        else if (key == "key0" || key == "key1" || key == "key2") {
            float push = max(0, sin(3 * a - (key.back() - '0') * 1.74f));
            local.shift.y = -.084f * push * push * push * push;
        } else if (key == "jet" || key == "foam") {
            local.size.y = 1 + .112f * sin(3 * a);
            local.turn.z = .032f * sin(2 * a);
        } else if (key == "strum")
            local.turn.z = .148f * sin(4 * a);
        else if (key == "reel0" || key == "reel1" || key == "disc")
            local.turn.z = -a;
        else if (key == "funnel")
            local.turn.y = -a;
        else if (key == "claw0" || key == "claw1") {
            bool right = key == "claw1";
            float up = max(0, sin(2 * a + (right ? pi : 0)));
            local.turn.z = (right ? .152f : -.152f) * up * up;
        } else if (key == "flap0" || key == "flap1")
            local.turn.z = (key == "flap1" ? .079f : -.079f) * sin(2 * a);
        else if (key == "pom" || key == "bell") {
            local.turn.z = .17f * sin(3 * a);
            local.shift.y = .016f * sin(4 * a);
        } else if (key == "lever")
            local.turn.x = .41f * pulse(a, 4);
        else if (key == "hub0" || key == "hub1" || key == "hub2" || key == "hub3")
            local.shift.y = .023f * sin(3 * a + (part.pivot.x < 0 ? 0 : .72f));
        else if (key == "mic")
            local.turn.x = .111f * sin(2 * a);
        else if (key == "basket")
            local.turn.z = .093f * sin(a - .7f);
        else if (key == "flame") {
            local.size.y = 1 + .058f * sin(4 * a);
            local.turn.z = .087f * sin(3 * a);
        } else if (key == "pennant")
            local.turn.y = .19f * sin(4 * a);
        else if (key == "swing")
            local.turn.z = .109f * sin(2 * a);
        else if (key == "plow")
            local.turn.z = -.133f * lift;
        else if (key == "lens")
            local.shift.z = .038f * sin(2 * a);
        else if (key == "shutter")
            local.shift.y = -.071f * pulse(2 * a, 8);
        else if (key == "lantern")
            local.turn.y = a;
        else if (key == "flag") {
            local.turn.y = .13f * sin(3 * a);
            local.turn.z = .037f * sin(2 * a);
        } else if (key == "ear0" || key == "ear1") {
            float twitch = pulse(a + (key == "ear1" ? .38f : 0), 8);
            local.turn.z = (key == "ear1" ? .19f : -.19f) * twitch;
        } else if (key == "nose")
            local.shift.y = .017f * pulse(4 * a, 4);
        else if (key == "pad")
            local.size = splat(1 + .043f * sin(2 * a));
        else if (key == "plume" || key == "pollen")
            local.turn.z = .118f * sin(2 * a);
        else if (key == "wing0" || key == "wing1")
            local.turn.y = (key == "wing0" ? .361f : -.361f) * sin(4 * a);
        else if (key == "rays" || key == "crystal")
            local.turn.z = .162f * sin(a);
        else if (key == "lift")
            local.shift.y = .243f * pulse(a, 2);
        else if (key == "propeller")
            local.turn.y = 4 * a;
        else if (key == "fluke")
            local.turn.z = -.249f * sin(2 * a);
        else if (key == "flipper0" || key == "flipper1")
            local.turn.z = .218f * sin(2 * a - .8f);
        else if (key == "spray")
            local.size.y = .841f + .249f * sin(2 * a - 1.1f);
        else if (key == "beam" || key == "rod")
            local.turn.z = (key == "beam" ? .16f : -.16f) * sin(2 * a);
        else if (key == "husk0" || key == "husk1")
            local.turn.z = (key == "husk1" ? .067f : -.067f) * sin(2 * a - .24f);
    }
}
void Pose::instrument(const Rig& rig, string_view model, float t, Pulse hit) {
    float loop = model == "rainGauge"   ? 2.5f
                 : model == "heatGauge" ? 3.75f
                 : model == "coldGauge" ? 5.f
                 : model == "lightning" ? 3.f
                                        : 4.f;
    auto phase = tau * fmodf(t, loop) / loop;
    auto kick = hit.flex();
    studio = 0.82f * sin(phase) + 0.54f * kick;
    light = hit.glint();
    accent.z = hit.reflection();
    if (model == "lightning") {
        // One broad pulse. Delay the response of the heavy drops.
        auto pulse = cast::hold(-0.129f, 0.028f, 0.064f, 0.42f, hit.elapsed) * hit.amount;
        (*this)["base"].size = cast::volume(1 - 0.027f * kick);
        light = pulse;
    }
    if (model == "snowGauge") {
        (*this)["cap"].shift.y = 0.038f * kick;
        (*this)["cap"].turn.z = -0.077f * kick;
        (*this)["cap"].size = cast::volume(1 + 0.108f * kick);
    }
    if (model == "heatGauge" || model == "coldGauge") {
        // Radial flex leaves the liquid's top exactly on its graduation.
        auto breadth = 1 + 0.069f * kick;
        (*this)["level"].size *= v3(breadth, 1, breadth);
    }
    for (auto& joint : rig) {
        const auto& key = joint.name;
        auto age = hit.elapsed - 0.049f * joint.pivot.x;
        auto lag = hit.amount * cast::ring(age, 0.841f);
        if (key.starts_with("flake")) {
            auto a = phase + 5 * joint.pivot.y;
            (*this)[key].turn.z = 0.151f * sin(a) + 0.31f * lag;
            (*this)[key].shift = v3(0.021f * sin(2 * a), 0.034f * cos(a) + 0.094f * lag, 0);
        } else if (key.starts_with("drip")) {
            auto a = phase + 7.7f * joint.pivot.x;
            (*this)[key].shift.y = 0.024f * sin(a) + 0.009f * cos(2 * a) - 0.101f * lag;
            (*this)[key].size = cast::volume(1 + 0.056f * cos(a) + 0.218f * lag);
            (*this)[key].turn.z = 0.069f * sin(a - 0.412f);
        } else if (key == "sun") {
            (*this)[key].turn.z = 0.13f * sin(phase) + 0.18f * lag;
            (*this)[key].size = splat(1 + 0.024f * sin(2 * phase) + 0.075f * lag);
        }
    }
}
void Pose::glance(string_view model, float seconds) {
    float t = fmodf(seconds, 4), a = tau * t / 4;
    struct Glance {
        float start, turn, tilt, dip, duration, blink, weight;
    };
    static const std::map<string_view, Glance> looks{
        {"bearAvatar", {0.19f, -0.24f, 0.118f, 0.076f, 0.85f, 1.36f, 0.69f}},
        {"boltAvatar", {0.33f, 0.29f, -0.127f, 0.121f, 0.55f, 0.32f, 0.49f}},
        {"cactusAvatar", {0.53f, -0.18f, 0.137f, 0.061f, 0.71f, 1.75f, 0.89f}},
        {"dropAvatar", {0.44f, 0.142f, 0.096f, -0.113f, 0.63f, 1.59f, 0.63f}},
        {"penguinAvatar", {0.21f, 0.24f, 0.083f, 0.143f, 0.52f, 1.21f, 0.53f}},
        {"snowmanAvatar", {0.66f, -0.24f, 0.091f, 0.083f, 0.92f, 1.88f, 0.74f}},
        {"sunAvatar", {0.49f, 0.21f, -0.154f, -0.086f, 0.78f, 2.29f, 0.62f}},
        {"yetiAvatar", {0.28f, -0.227f, -0.083f, 0.14f, 0.97f, 2.54f, 1.02f}},
    };
    auto [start, turn, tilt, dip, duration, blink, weight] =
        looks.contains(model) ? looks.at(model) : Glance{.44f, .196f, .091f, .072f, .85f, 1.40f, .81f};
    auto eye = cast::hold(start - 0.165f, start + 0.021f, 1.88f + start, 2.127f + start, t);
    auto rise = cast::spring(t - start, duration, 1.259f, 6.54f);
    auto look = rise * (1 - cast::ease(start + 1.947f, start + 2.91f, t));
    auto change = cast::hold(2.43f, 2.86f, 2.97f, 3.93f, t);
    auto beat = start + 0.813f;
    auto nod = cast::hold(beat - 0.383f * weight, beat, beat + 0.082f, beat + 0.65f * weight, t);
    if (model == "penguinAvatar" || model == "boltAvatar") {
        nod += 0.71f * cast::hold(beat + 0.347f, beat + 0.615f, beat + 0.668f, beat + 1.112f, t);
    }
    auto breath = sin(a - 0.38f) + 0.251f * sin(2 * a);
    auto settle = cast::ring(t - beat - 0.022f, 1.19f * weight);
    auto follow = cast::ring(t - start - duration * 0.23f, weight * 1.19f);
    auto late = cast::ring(t - start - 2.523f, 0.739f);
    (*this)["portrait"].turn = v3(0.025f * sin(2 * a) + dip * nod - 0.036f * settle,
                                  turn * (look - 0.323f * change) + 0.027f * sin(a),
                                  tilt * look + 0.028f * sin(2 * a) - 0.049f * change);
    (*this)["portrait"].shift.y = 0.017f * (breath + 0.54f) - 0.031f * nod + 0.019f * settle;
    (*this)["portrait"].size = cast::volume(1 + 0.011f * breath - 0.016f * nod + 0.009f * settle);
    (*this)["crest"].turn.z = 0.044f * sin(2 * a - 0.47f) - 0.181f * follow + 0.104f * late;
    (*this)["crest"].turn.x = 0.036f * sin(a - 0.51f) + 0.139f * settle;
    (*this)["crest"].shift.y = -0.018f * settle;
    (*this)["umbrella"].turn.z = 0.027f * sin(a - 0.37f) - 0.052f * follow + 0.047f * settle;
    (*this)["umbrella"].turn.x = 0.031f * sin(2 * a - 0.52f) + 0.049f * late;
    auto lid = cast::blink(t, blink, 0.124f + 0.079f * weight);
    expression.x = lid;
    for (auto name : {"blink0", "blink1"}) {
        (*this)[name].size = v3(1, 1 - 0.917f * lid, 1 - 0.45f * lid);
        (*this)[name].shift = v3(0.076f * turn * (eye - 0.29f * change), -0.034f * dip * eye, 0);
    }
    studio = 0.68f * sin(a) + 0.391f * look;
    light = (model == "sunAvatar" ? 0.354f : 0.064f) *
            cast::hold(start, start + 0.241f, start + 0.312f, start + 0.65f, t);
}
} // namespace earth::cast
