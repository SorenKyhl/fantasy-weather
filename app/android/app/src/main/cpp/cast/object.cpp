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
    for (auto& joint : bones) {

        const auto& key = joint.name;
        if (key == "wheel") {
            pose[key].turn.z = -pi * time / 12;
        } else if (key == "storm") {
            pose[key].shift = v3(0.019f * sin(1.3f * time), 0.009f * sin(1.57f * time), 0);
        } else if (key == "ferry") {
            pose[key].shift = v3(0.056f * sin(1.3f * time), 0.004f * sin(3.14f * time), 0);
            pose[key].turn.z = 0.021f * sin(2.7f * time);
        } else if (key == "tram") {
            pose[key].shift = v3(0.072f * sin(1.34f * time), 0, 0);
        } else if (key == "streetcar") {
            auto travel = 0.087f * sin(1.34f * time);
            pose[key].shift = v3(cos(34 * rad) * travel, 0, -sin(34 * rad) * travel);
        } else if (key == "palm") {
            pose[key].turn.z = 0.035f * sin(1.65f * time);
        } else if (key == "bison") {
            pose[key].turn.z = 0.079f * sin(1.64f * time);
        } else if (key == "sunset") {
            pose[key].shift.y = 0.016f * sin(1.2f * time);
        } else if (key.starts_with("flake")) {
            auto a = 1.68f * time + 5 * joint.pivot.y;
            pose[key].turn.z = 0.115f * sin(a);
            pose[key].shift.y = 0.021f * cos(a);
        } else if (key.starts_with("drip")) {
            auto a = 2.57f * time + 8 * joint.pivot.x;
            pose[key].shift.y = 0.019f * sin(a);
            pose[key].size.y = 1 + 0.047f * cos(a);
        } else if (key == "sun") {
            pose[key].turn.z = 0.115f * sin(1.4f * time);
        }
    }
    return pose;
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
