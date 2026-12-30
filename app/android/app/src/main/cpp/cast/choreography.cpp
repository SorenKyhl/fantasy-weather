#include "rig.hpp"
namespace earth::cast {
void Pose::look(const Sockets& rig, float t, float fill, bool still) {

    auto look = still ? float(0) : cast::hold(0.21f, 0.874f, 1.869f, 2.706f, t);
    auto nod = still ? float(0) : cast::hold(1.043f, 1.327f, 1.385f, 1.807f, t);
    auto swing = still ? float(0) : cast::ring(t - 1.323f, 0.84f);
    auto gaze = still ? float(0) : cast::hold(0.054f, 0.315f, 1.71f, 2.16f, t);
    (*this)["base"].shift.x -= 0.369f;
    (*this)["portrait"].turn *= 1 - 0.735f * look;
    (*this)["portrait"].turn += v3(0.148f * look + 0.162f * nod, 0.514f * look, -0.091f * look);
    (*this)["crest"].turn.z += swing * 0.131f;
    (*this)["umbrella"].turn.z += swing * 0.084f;
    for (auto eye : {"blink0", "blink1"}) {
        (*this)[eye].shift += v3(0.018f, -0.009f, 0) * gaze;
    }
    prop = Prop::portrait(rig, t, fill, still);
}
Pose Pose::sample(Clip clip, float seconds, bool still) {
    if (still) {
        if (clip == Clip::welcome) clip = Clip::wave;
        if (clip == Clip::landing || clip == Clip::dance || clip == Clip::shuffle) clip = Clip::cheer;
    }
    auto elapsed = still ? clipKey[int(clip)] : max(0, seconds);
    // Keep the waiting beat alive while the entrance delay elapses.
    auto lead = min(1, elapsed / 0.63f);
    auto clock = clip == Clip::welcome
                     ? elapsed - 0.406f * (1.39f * lead + 0.22f * lead * lead - 0.61f * lead * lead * lead)
                     : elapsed;
    auto t = fmodf(clock, periods[int(clip)]);
    auto a = tau * t / periods[int(clip)];
    auto breath = sin(a);
    Pose p;
    for (auto key : attachments)
        p.show(key, 0);
    p.studio = 0.97f * sin(a);
    p["body"].turn = v3(-0.052f, 0.209f + 0.026f * breath, 0.128f + 0.018f * sin(2 * a));
    p["body"].shift = v3(0.019f * breath, 0.026f + 0.021f * breath, 0);
    p["body"].size = cast::volume(1 + 0.014f * breath);
    p["footL"].turn.y = -0.21f;
    p["footR"].turn = v3(0.04f, 0.17f, 0.071f);
    p["thighL"].shift.x = -0.014f;
    p["thighR"].shift.x = 0.027f;
    p["handL"].size = splat(1.13f);
    p["handR"].size = splat(1.15f);
    p["band"].turn.z = 0.014f * sin(2 * a - 0.62f);
    p["band"].shift.y = 0.011f * sin(2 * a - 0.43f);
    p.expression = v4(0, 0, 1, 0.88f + 0.057f * breath);

    switch (clip) {
    case Clip::wave:
    case Clip::welcome:
        p.waveHello(t, a);
        if (clip == Clip::welcome) p.arrive(elapsed);
        break;
    case Clip::point:
        p.point(t, a);
        break;
    case Clip::wait:
    case Clip::gauge:
        p.waiting(t, a);
        break;
    case Clip::oops:
        p.surprise(t, a);
        break;
    case Clip::rain:
    case Clip::snow:
    case Clip::heat:
        p.weather(clip, t, a);
        break;
    case Clip::cheer:
    case Clip::landing:
        p.celebrate(elapsed, a, clip == Clip::landing, still);
        break;
    case Clip::dance:
    case Clip::shuffle:
        p.dance(t, a, clip == Clip::shuffle);
        break;
    }
    if (still) p.light = 0;
    return p;
}
void Pose::worry(float angle, float weight) {

    for (float d : {-1.f, 1.f}) {
        const string name = d < 0 ? "browL" : "browR";
        (*this)[name].turn.z = -d * angle;
        (*this)[name].shift = v3(-d * 0.034f, 0.009f, 0.047f) * weight;
        (*this)[name].size = splat(1) - v3(0.14f, 0.23f, 0.11f) * weight;
    }
}
void Pose::follow(float a, float ripple, float roll) {

    (*this)["band"].shift.y += 0.046f * ripple;
    (*this)["band"].turn.z += 0.071f * roll;
    for (float d : {-1.f, 1.f}) {
        const string id = d < 0 ? "cheekL" : "cheekR";
        (*this)[id].shift.y = 0.004f * sin(a - 0.36f * d) + 0.014f * ripple + 0.004f * d * roll;
        (*this)[id].size = cast::volume(1 + 0.067f * ripple + 0.029f * d * roll);
    }
}
void Pose::hip(float a, float counter) {

    auto y = 0.022f * sin(a - 0.51f);
    arm(-1, v3(-0.831f - 0.045f * counter, 0.666f + y, 0.193f),
        v3(-0.639f - 0.042f * counter, 0.59f + y + 0.021f * counter, 0.442f + 0.043f * counter),
        v3(0.07f, -1.96f, -0.71f + 0.133f * counter), 0.97f);
}
void Pose::waveHello(float t, float a) {

    // Draw the elbow down, open on an arc and lead the two sweeps
    // with the wrist. The second wave is shorter and a little smaller.
    auto gather = cast::hold(0, 0.19f, 0.203f, 0.43f, t);
    auto rise = cast::spring(t - 0.202f, 1.19f, 1.21f, 6.54f);
    auto lift = rise * (1 - cast::ease(1.55f, 2.38f, t));
    auto open = cast::hold(0.14f, 0.44f, 1.81f, 2.34f, t);
    auto arc = 4 * open * (1 - open);
    auto phase = (t - 0.418f) * 11.8f + 0.62f * cast::ease(0.85f, 1.35f, t);
    auto sweep = cast::hold(0.29f, 0.48f, 1.22f, 1.62f, t) * (1 - 0.27f * cast::ease(0.75f, 1.25f, t));
    auto hand = sin(phase) * sweep, wrist = sin(phase - 0.49f) * sweep;
    auto lag = cast::ring(t - 0.28f, 0.94f) + 0.36f * cast::ring(t - 2.02f, 0.59f);
    (*this)["body"].turn +=
        v3(0.092f * gather, 0.062f * lift - 0.052f * gather, 0.063f * lift - 0.051f * gather + 0.021f * hand);
    (*this)["body"].shift += v3(0.033f * lift, -0.077f * gather + 0.035f * lift, 0);
    (*this)["body"].size *= cast::volume(1 - 0.054f * gather + 0.014f * lift);
    (*this)["footR"].turn.z += 0.089f * lift;
    (*this)["footR"].shift.y += 0.019f * lift;
    hip(a, hand + 0.36f * lift);
    auto elbow = v3(0.81f + 0.047f * lift + 0.087f * arc, 0.72f + 0.146f * lift - 0.09f * gather, 0.158f);
    auto palm = v3(0.819f + 0.054f * lift - 0.073f * hand + 0.119f * arc,
                   0.753f + 0.264f * lift - 0.083f * gather + 0.033f * wrist, 0.399f + 0.076f * arc);
    arm(1, elbow, palm,
        v3(-0.055f + 0.125f * wrist, -0.25f - 0.138f * hand, -0.77f + 0.351f * lift + 0.459f * wrist),
        0.49f * (1 - open));
    (*this)["handR"].size = splat(1.16f + 0.068f * open + 0.031f * lag);
    show("hello", sweep * (0.95f + 0.151f * hand));
    (*this)["hello"].turn.z = 0.185f * wrist;
    (*this)["hello"].shift = v3(-0.089f * hand, 0.029f * wrist, 0);
    expression.x = max(cast::blink(t, 0.183f, 0.154f), cast::blink(t, 1.853f));
    expression.w = 0.66f + 0.31f * open + 0.027f * sin(a);
    accent.x = 0.5f * cast::hold(0.016f, 0.139f, 0.23f, 0.448f, t);
    light = 0.14f * cast::hold(0.42f, 0.57f, 0.58f, 0.79f, t);
    follow(a, lag, 0.31f * wrist + 0.34f * lag);
}
void Pose::arrive(float t) {

    // Paper entrance. Fast last third, a short compression on contact
    // and one five-point return. First contact is still at 620 ms.
    auto u = clamp((t - 0.30f) / 0.32f);
    auto fall = u * u * u * (4 - 3 * u);
    auto bounce = cast::hold(0.62f, 0.71f, 0.71f, 0.80f, t);
    auto press = cast::hold(0.54f, 0.632f, 0.641f, 0.725f, t);
    auto settle = cast::ring(t - 0.78f, 0.684f);
    auto stretch = cast::hold(0.301f, 0.508f, 0.537f, 0.612f, t);
    (*this)["base"].size = cast::volume(1 - 0.115f * press + 0.045f * stretch - 0.039f * settle);
    (*this)["band"].shift.y += 0.029f * stretch - 0.047f * press + 0.04f * settle;
    (*this)["band"].turn.z += 0.068f * settle;
    rise = 40 * (1 - fall) + 5 * bounce;
    shadow = 1 - 0.66f * rise / 40;
    shadowWidth = 1 + 0.119f * press - 0.21f * rise / 40 + 0.057f * settle;
}
void Pose::point(float t, float a) {

    auto gather = cast::hold(0.04f, 0.231f, 0.258f, 0.482f, t);
    auto reach = cast::spring(t - 0.22f, 1.07f) * (1 - cast::ease(1.93f, 2.642f, t));
    auto open = cast::hold(0.203f, 0.485f, 2, 2.627f, t);
    auto check = cast::hold(0.969f, 1.175f, 1.25f, 1.51f, t);
    auto arc = 4 * open * (1 - open);
    auto lag = cast::ring(t - 0.459f, 0.88f);
    (*this)["body"].shift += v3(-0.043f * reach + 0.063f * gather, 0.021f * reach - 0.04f * check, 0);
    (*this)["body"].turn =
        v3(0.033f + 0.094f * check, 0.016f - 0.273f * reach, 0.121f + 0.145f * reach - 0.083f * gather);
    (*this)["thighR"].turn.z = 0.063f * reach;
    (*this)["footR"].turn.z -= 0.049f * reach;
    arm(-1, v3(-0.802f - 0.05f * arc, 0.64f + 0.154f * reach, 0.16f),
        v3(-0.713f - 0.205f * reach + 0.07f * gather, 0.58f + 0.07f * reach - 0.045f * check + 0.118f * arc,
           0.422f + 0.131f * arc),
        v3(0.131f, -0.11f, 1.04f + 1.06f * reach + 0.141f * lag), 1, 1 - open);
    (*this)["indexL"].size.y += 0.45f * open;
    arm(1, v3(0.807f + 0.031f * reach, 0.58f, 0.093f),
        v3(0.754f + 0.082f * reach, 0.528f + 0.054f * gather + 0.019f * sin(a), 0.333f),
        v3(0.69f, 0.16f, -0.54f - 0.088f * lag), 0.924f);
    accent.x = -cast::hold(0.026f, 0.142f, 1.314f, 1.521f, t);
    accent.y = -0.65f * open * (1 - check);
    expression.x = cast::blink(t, 1.58f);
    expression.w = 0.69f + 0.27f * open - 0.109f * check;
    follow(a, lag - 0.43f * check, lag);
}
void Pose::waiting(float t, float a) {

    auto glance = cast::hold(0.22f, 0.837f, 1.95f, 2.59f, t);
    auto sit = cast::hold(1.732f, 2.18f, 2.368f, 3.181f, t);
    auto tap = sin(3 * a - 0.23f) * (1 - 0.8f * sit);
    auto sigh = cast::ring(t - 2.195f, 0.894f);
    (*this)["body"].shift = v3(-0.022f - 0.031f * sit, -0.301f + 0.02f * sin(a) - 0.042f * sit, 0);
    (*this)["body"].turn = v3(-0.092f - 0.071f * glance + 0.17f * sit, 0.154f + 0.138f * glance,
                              0.165f + 0.044f * glance + 0.051f * sit);
    (*this)["body"].size *= cast::volume(1 - 0.043f * sit);
    (*this)["thighL"].turn.x = -0.84f;
    (*this)["thighR"].turn.x = -0.918f + 0.157f * tap;
    (*this)["thighL"].shift = v3(0.074f, -0.163f, 0.151f);
    (*this)["thighR"].shift = v3(0.063f, -0.182f + 0.015f * tap, 0.181f);
    (*this)["footL"].turn = v3(0.24f, -0.21f, 0.14f);
    (*this)["footR"].turn = v3(-0.282f + 0.063f * tap, 0.52f, 0.124f * sin(3 * a - 0.779f));
    arm(-1, v3(-0.403f, 0.534f, 0.486f), v3(-0.438f, 0.754f + 0.016f * sigh, 0.559f),
        v3(-0.1f, -1.18f, -0.66f), 0.96f);
    arm(1, v3(0.44f, 0.507f, 0.465f), v3(-0.024f, 0.45f + 0.019f * tap, 0.533f),
        v3(-0.48f + 0.068f * tap, 0.085f, 2.36f), 0.91f);
    expression.x = max(cast::blink(t, 0.196f), cast::blink(t, 2.092f, 0.311f));
    expression.z = 0.86f - 0.082f * sit;
    expression.w = 0.51f - 0.21f * sit + 0.042f * sin(a);
    accent.x = 0.82f * cast::hold(0.07f, 0.263f, 1.496f, 1.72f, t);
    accent.y = cast::hold(0.109f, 0.313f, 1.826f, 2.01f, t);
    shadowWidth = 1.046f + 0.051f * sit;
    follow(a, -sigh, 0.36f * sigh);
}
void Pose::surprise(float t, float a) {

    auto duck = cast::hold(0.025f, 0.174f, 0.193f, 0.423f, t);
    auto startled = cast::spring(t - 0.17f, 0.85f, 1.42f, 6) * (1 - cast::ease(1.513f, 2.574f, t));
    auto cover = cast::hold(0.185f, 0.589f, 1.802f, 2.589f, t);
    auto drop = cast::hold(0.248f, 0.442f, 1.091f, 1.53f, t);
    auto lag = cast::ring(t - 0.332f, 0.872f);
    auto exhale = cast::hold(1.187f, 1.46f, 1.53f, 2.15f, t);
    (*this)["body"].turn =
        v3(-0.041f + 0.197f * exhale, 0.118f + 0.124f * startled, 0.143f - 0.072f * startled + 0.031f * lag);
    (*this)["body"].shift += v3(-0.047f * startled, 0.046f * startled - 0.086f * duck - 0.069f * exhale, 0);
    (*this)["body"].size *= cast::volume(1 + 0.044f * startled - 0.089f * duck - 0.064f * exhale);
    hip(a, -0.62f * startled);
    auto arc = 4 * cover * (1 - cover);
    arm(1, v3(0.796f, 0.577f + 0.036f * cover, 0.211f),
        v3(0.76f - 0.21f * cover + 0.119f * arc, 0.519f + 0.32f * cover + 0.032f * lag,
           0.4f + 0.165f * cover + 0.098f * arc),
        v3(0.28f, 0.343f + 0.534f * cover, -0.217f + 0.781f * cover + 0.154f * lag), 0.92f);
    expression.x = max(cast::blink(t, 0.141f), cast::blink(t, 1.414f, 0.257f));
    expression.z = 0.78f * (1 - cover) + 0.17f * exhale;
    expression.w = 0.57f + 0.19f * cover - 0.11f * exhale;
    accent.x = 0.71f * cast::hold(0.025f, 0.156f, 0.636f, 0.787f, t);
    accent.y = 0.69f * cast::hold(0.214f, 0.352f, 0.883f, 1.16f, t);
    worry(0.69f * cover, cover);
    show("oops", drop * (1 + 0.15f * lag));
    (*this)["oops"].shift = v3(0, 0.037f + 0.06f * lag - 0.232f * cast::ease(0.729f, 1.559f, t), 0.058f);
    (*this)["oops"].turn.z = 0.17f * lag;
    follow(a, lag, 0.69f * lag);
}
void Pose::weather(Clip id, float t, float a) {

    (*this)["body"].turn.y -= 0.048f;
    (*this)["footR"].turn.z = 0.05f;
    switch (id) {
    case Clip::rain: {
        // Five little showers with two quite different reactions.
        auto brace = cast::hold(0.069f, 0.284f, 0.328f, 0.589f, t);
        auto splash = cast::ring(t - 0.48f, 0.793f);
        auto flick = cast::hold(0.356f, 0.698f, 1.217f, 2.055f, t);
        auto recoil = cast::ring(t - 0.69f, 0.787f);
        auto second = cast::hold(1.526f, 1.795f, 1.861f, 2.457f, t);
        auto pulse = 0.5f + 0.5f * cos(5 * a - 2.19f);
        detail.w = 1;
        show("wet");
        (*this)["wet"].shift.y = 0.013f * sin(2 * a - 0.52f);
        (*this)["pool"].size = v3(1 + 0.026f * pulse, 1.023f + 0.107f * splash, 1 - 0.027f * pulse);
        expression.x = max(cast::blink(t, 0.28f), cast::blink(t, 1.78f));
        expression.y = (1 - expression.x) * cast::hold(0.306f, 0.451f, 1.127f, 1.431f, t);
        accent.y = 0.84f * cast::hold(0.051f, 0.227f, 0.381f, 0.751f, t);
        (*this)["body"].turn +=
            v3(0.092f * brace - 0.079f * second, 0.089f * second, -0.104f * brace + 0.033f * recoil);
        (*this)["body"].shift.y += -0.065f * brace + 0.029f * flick - 0.039f * second;
        (*this)["body"].size *= cast::volume(1 - 0.064f * brace + 0.029f * splash - 0.036f * second);
        (*this)["band"].shift.y -= 0.039f;
        hip(a, -flick);
        auto palm = v3(0.818f + 0.142f * flick, 0.692f + 0.229f * flick + 0.053f * recoil - 0.071f * brace,
                       0.238f + 0.108f * second + 0.229f * flick * (1 - flick));
        arm(1, v3(0.802f, 0.672f + 0.044f * flick, 0.045f), palm,
            v3(0.441f + 0.167f * recoil, 0.95f, -0.79f + 0.25f * flick + 0.237f * recoil), 0.96f);
        for (int i = 0; i < 3; ++i) {
            const string name = "rain" + std::to_string(i);
            auto k = float(i);
            auto u = fmodf((5 * t / periods[int(Clip::rain)] + k / 3 + 0.196f), 1);
            auto size = cast::hold(0, 0.15f, 0.762f, 1, u);
            show(name, size);
            (*this)[name].shift = v3(0.113f - 0.34f * u, -1.27f * u - 0.46f * u * u, 0.27f + 0.071f * k);
            (*this)[name].size.y *= 0.89f + 0.21f * u;
        }
        light = 0.12f * cast::hold(0.567f, 0.714f, 0.735f, 0.925f, t);
        follow(a, splash - 0.38f * second, recoil);
        break;
    }
    case Clip::snow: {
        detail.z = 1;
        for (auto key : {"powder", "drift", "mound", "catchL", "catchR"}) {
            show(key);
        }
        auto left = cast::hold(0.059f, 0.47f, 0.899f, 1.489f, t);
        auto right = cast::hold(1.479f, 1.871f, 2.361f, 3.094f, t);
        auto land = cast::ring(t - 0.652f, 0.969f) + cast::ring(t - 2.086f, 1.026f);
        (*this)["body"].turn.y += 0.173f * (right - left);
        (*this)["body"].turn.z += 0.094f * (left - right);
        (*this)["body"].shift += v3(0.055f * (right - left), -0.037f * land, 0);
        (*this)["body"].size *= cast::volume(1 - 0.042f * land);
        expression.x = max(cast::blink(t, 1.271f), cast::blink(t, 2.704f));
        accent.x = 0.91f *
                   (cast::hold(1.285f, 1.441f, 2.307f, 2.667f, t) - cast::hold(0, 0.128f, 0.761f, 1.042f, t));
        accent.y = 0.68f - 0.81f * (left + right);
        (*this)["powder"].shift.y = 0.016f * sin(2 * a - 0.7f) + 0.066f * land;
        (*this)["powder"].turn.z = 0.05f * sin(2 * a - 0.45f);
        (*this)["drift"].shift.y = 0.016f * land;
        for (float d : {-1.f, 1.f}) {
            const string name = d < 0 ? "L" : "R";
            auto first = d < 0;
            auto flake = first ? "flake0" : "flake1";
            auto catchIt = first ? left : right;
            auto hit = cast::ring(t - (first ? 0.635f : 2.062f), 0.86f);
            auto u = fmodf((t / periods[int(Clip::snow)] * (first ? 2 : 3) + (first ? 0.243f : 0.536f)), 1);
            show(flake, cast::hold(0, 0.139f, 0.792f, 1, u));
            (*this)[flake].shift = v3(0.122f * sin(2 * a + d * 0.83f) * d, 0.34f - 0.965f * u, 0.129f);
            (*this)[flake].turn.z = d * 0.098f * sin(3 * a + d * 0.4f);
            auto x = 0.811f + 0.056f * catchIt + 0.023f * sin(2 * a + d);
            auto y = 0.89f + 0.141f * catchIt - 0.11f * hit;
            arm(d, v3(0.779f * d, 0.649f + 0.057f * catchIt, 0.172f), v3(d * x, y, 0.361f + 0.076f * catchIt),
                v3(-1.276f + 0.17f * hit, -0.028f * d, (0.14f + 0.14f * hit) * d), 0.159f + 0.091f * catchIt);
            (*this)["catch" + name].shift = v3(-0.046f * d, 0.007f, 0.033f * hit);
            (*this)["catch" + name].size = cast::volume(1 - 0.107f * hit);
        }
        light = 0.19f * max(0, land);
        follow(a, -land, left - right);
        break;
    }
    case Clip::heat: {
        detail.y = 1;
        for (auto key : {"sun", "sweat", "fan", "tongue"}) {
            show(key);
        }
        auto breath = sin(2 * a) + 0.24f * sin(a);
        // Speed up for a short burst, then let the fan drift. Both
        // the angle and its derivative match at the end of the phrase.
        auto stroke = 6 * a - 0.78f * sin(2 * a) + 0.48f * sin(a);
        auto burst = 0.804f - 0.18f * cos(2 * a);
        auto fan = sin(stroke) * burst, delayed = sin(stroke - 0.78f) * burst;
        auto sigh = cast::hold(1.372f, 1.94f, 1.99f, 2.513f, t);
        (*this)["sun"].turn.z = 0.152f * sin(a);
        (*this)["sun"].shift.y = 0.036f * cos(a);
        (*this)["sweat"].shift.y = 0.023f * cos(2 * a - 0.35f) - 0.056f * sigh;
        (*this)["tongue"].turn.z = -0.138f * sin(2 * a - 0.38f) + 0.082f * delayed;
        (*this)["tongue"].shift.y = -0.019f * sigh + 0.005f * delayed;
        (*this)["body"].size = cast::volume(0.933f + 0.022f * breath - 0.052f * sigh);
        (*this)["body"].turn += v3(0.107f * sigh, -0.072f * sigh, 0.029f * breath + 0.018f * fan);
        (*this)["body"].shift.y = -0.06f + 0.022f * breath - 0.049f * sigh;
        worry(0.613f + 0.066f * sigh);
        expression = v4(cast::blink(t, 1.793f, 0.305f), 0, 0.524f, 0.65f + 0.073f * breath);
        accent.x = cast::hold(0.088f, 0.286f, 0.681f, 0.889f, t);
        accent.y = 0.69f * cast::hold(0.149f, 0.323f, 1.091f, 1.265f, t);
        hip(a, sigh);
        arm(1, v3(0.812f, 0.572f + 0.038f * fan, 0.168f),
            v3(0.858f + 0.063f * fan, 0.812f + 0.047f * cos(stroke) - 0.087f * sigh, 0.488f + 0.058f * fan),
            v3(0.197f + 0.418f * fan, -0.18f, -0.459f + 0.249f * fan), 0.97f);
        (*this)["fan"].turn.x = 0.19f * delayed;
        (*this)["fan"].shift.y = 0.024f;
        follow(a, 0.29f * delayed, 0.268f * fan);
        break;
    }
    default:
        break;
    }
}
void Pose::celebrate(float t, float a, bool landing, bool still) {

    auto clock = t - (landing ? 0.15f : 0);
    auto squat = still ? 0 : cast::hold(0, 0.087f, 0.095f, 0.193f, clock);
    float launch = landing ? 0.103f : 0.122f;
    float impact = landing ? 0.427f : 0.497f;
    auto u = clamp((clock - launch) / (impact - launch));
    // Preserve the middle of a ballistic arc but soften toe-off and
    // touchdown. Its value and first derivative are zero at both ends.
    auto arc = 4 * u * (1 - u);
    float height = still ? 0 : arc * arc * (2 - arc);
    auto contact =
        still ? 0 : cast::hold(impact - 0.04f, impact + 0.025f, impact + 0.037f, impact + 0.17f, clock);
    auto returnWave = still ? 0 : cast::ring(clock - impact - 0.031f, 0.634f);
    auto spring = cast::ease(0.036f, 0.267f, clock) + 0.078f * cast::ring(clock - 0.226f, 0.551f);
    float up = still ? 1 : spring - 0.23f * contact;
    float size = landing ? 0.9f + 0.1f * cast::spring(clock, 0.518f) : 1;
    auto compression = 0.147f * squat + 0.145f * contact - 0.069f * height - 0.047f * returnWave;
    (*this)["base"].size = size * cast::volume(1 - compression);
    (*this)["base"].shift.y = height * (landing ? 0.32f : 0.36f);
    (*this)["body"].turn = v3(-0.047f + 0.113f * squat + 0.115f * contact, 0.174f + 0.058f * sin(a),
                              0.135f + height * 0.055f + 0.019f * sin(2 * a));
    (*this)["body"].shift.x = -0.037f * squat + 0.039f * height + 0.017f * sin(a);
    (*this)["thighL"].turn.z = -0.158f - 0.224f * height;
    (*this)["thighR"].turn.z = 0.105f + 0.085f * height;
    (*this)["footL"].turn.z = -0.099f * height;
    (*this)["footR"].turn.z = -0.32f * height;
    shadow = 1 - 0.614f * height;
    shadowWidth = 1 - 0.24f * height + 0.114f * squat + 0.167f * contact - 0.052f * returnWave;
    float grin = still ? 1 : cast::hold(0.098f, 0.182f, 0.774f, 1.109f, clock);
    expression = v4(max(grin, cast::blink(fmodf(t, 3.4f), 2.67f)), 0, 1,
                    0.713f + 0.286f * grin + 0.051f * sin(a) * (1 - grin));
    accent.y = 0.68f * squat;
    for (float d : {-1.f, 1.f}) {
        auto reach = up + 0.026f * sin(2 * a + d * 0.78f);
        auto y = 0.64f + 0.559f * reach + height * (0.1f + 0.041f * d) - 0.103f * squat;
        auto x = 0.786f + 0.186f * reach + 0.113f * 4 * reach * (1 - reach);
        arm(d, v3(0.796f * d, 0.619f + 0.351f * reach, 0.192f), v3(x * d, y, 0.249f + 0.079f * squat),
            v3(0.77f, 0.224f * d, -d * (0.891f - 0.398f * reach + 0.117f * returnWave)), 1);
    }
    if (!still) {
        confetti((clock - 0.02f) / 0.7f);
        light = 0.238f * cast::hold(0.135f, 0.272f, 0.294f, 0.532f, clock);
    }
    follow(a, returnWave - 0.72f * contact + 0.47f * height, 0.54f * returnWave - 0.4f * height);
}
void Pose::confetti(float t) {

    if (t < 0 || t >= 1) return;
    for (int i = 0; i <= 5; ++i) {
        auto k = float(i);
        auto name = "paper" + std::to_string(i);
        auto angle = k * pi / 3 + 0.264f;
        auto delay = 0.076f * (1 + cos(k * 4.535f));
        auto u = clamp((t - delay) / (1 - delay));
        show(name, cast::hold(0, 0.21f, 0.734f, 1, u));
        (*this)[name].turn = v3(0.779f * sin(4 * u + angle), 0.64f * sin(5 * u + angle), 3.21f * u + angle);
        (*this)[name].shift = v3(cos(angle) * 0.231f * (2 * u - 1), 0.979f * u - 1.457f * u * u, 0.086f);
    }
}
void Pose::dance(float t, float a, bool shuffle) {

    // Four weight changes per phrase. The shuffle has a held backbeat
    // and an extra toe accent. The high step travels up in a wide arc.
    auto pulse = shuffle ? 0.233f * sin(2 * a + 0.36f) : -0.157f * sin(a + 0.28f);
    auto phase = 2 * a + pulse;
    auto sway = sin(phase);
    auto pickUp = sin(phase - 0.138f);
    auto up = pickUp * pickUp;
    auto load = cos(2 * phase + 0.392f);
    auto pop = cos(4 * phase - 0.36f);
    float side = shuffle ? 0.173f : 0.126f;
    float hop = shuffle ? 0.042f : 0.114f;
    float dip = shuffle ? 0.087f * load - 0.022f * pop : 0.089f * load;
    auto turn = sin(phase - 0.471f);
    (*this)["body"].size = cast::volume(1 - dip);
    (*this)["body"].shift = v3(side * sway, hop * up + 0.017f - 0.032f * load, 0.039f * turn);
    (*this)["body"].turn = v3(-0.06f + 0.075f * load, 0.121f + 0.384f * turn,
                              (shuffle ? -0.237f : 0.216f) * sin(phase - 0.246f));
    shadow = 1 - 0.149f * up;
    shadowWidth = 1 + 0.093f * load;
    auto gaze = sin(phase + 0.414f);
    accent.x = 0.59f * gaze;
    accent.y = 0.148f * cos(phase);
    auto blink = cast::blink(t, shuffle ? 1.183f : 0.857f);
    auto wink = cast::hold(0.298f, 0.421f, 0.509f, 0.667f, t);
    expression = v4(blink, wink * (1 - blink), 1, 0.871f + 0.114f * up);
    for (float d : {-1.f, 1.f}) {
        const string name = d < 0 ? "L" : "R";
        auto step = max(0, d * pickUp);
        auto lift = step * step;
        auto reach = d * sin(phase - 0.248f);
        auto wrist = d * sin(phase - 0.691f);
        auto knee = "thigh" + name, toe = "foot" + name;
        (*this)[knee].shift =
            v3(side * sway * 0.79f * lift, lift * (shuffle ? 0.096f : 0.14f), 0.181f * lift);
        (*this)[knee].turn = v3(-0.47f * lift, 0, d * (shuffle ? 0.51f : 0.38f) * lift);
        (*this)[toe].turn = v3(-0.269f * lift + 0.022f * load, 0.23f * d, 0.177f * d * lift);
        if (shuffle) {
            auto center = 0.858f + 0.047f * reach + 0.03f * cos(2 * phase);
            auto palm = v3(center * d, 0.743f - 0.23f * reach, 0.428f + 0.122f * cos(phase) * d);
            arm(d, v3(0.813f * d, 0.762f - 0.14f * reach, 0.19f), palm,
                v3(0.528f + 0.12f * wrist, -d * 0.27f, 0.672f * wrist), 0.969f);
        } else {
            auto wave = 0.5f + 0.5f * reach;
            auto open = 0.5f + 0.5f * wrist;
            auto arc = cos(phase - 0.25f);
            arm(d, v3(0.827f * d, 0.631f + 0.377f * wave, 0.128f),
                v3(d * (0.934f + 0.093f * arc * arc), 0.563f + 0.766f * wave, 0.28f + 0.124f * d * arc),
                v3(-0.213f, -d * 0.299f, d * (-0.483f + 0.331f * wrist)), 0.85f - 0.799f * open);
        }
    }
    float accent = shuffle ? 0.273f : 0.156f;
    light = 0.139f * cast::hold(accent, accent + 0.124f, accent + 0.165f, accent + 0.326f, t);
    confetti((t - accent) / 0.923f);
    follow(a, -0.698f * cos(2 * phase - 0.523f), sin(phase - 0.861f));
}
} // namespace earth::cast
