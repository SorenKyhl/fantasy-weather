#include "duel.hpp"

namespace earth {
static float ease(float t) {
    t = clamp(t);
    return t * t * t * (10 + t * (-15 + 6 * t));
}
static V3 rotate(V3 v, V3 axis, float angle) {
    return v * cosf(angle) + cross(axis, v) * sinf(angle) + axis * dot(axis, v) * (1 - cosf(angle));
}
Velocity::Velocity(const Viewpoint& a, const Viewpoint& b, double dt) {
    if (dt <= .0001 || dt >= .09) return;
    float rate = 1 / dt;
    V3 north = cross(cross(a.normal, a.right), cross(b.normal, b.right));
    angular = (cross(a.normal, b.normal) + cross(a.right, b.right) + north) * (.5f * rate);
    logDistance = logf(b.distance / a.distance) * rate;
    elevation = (b.elevation - a.elevation) * rate;
    roll = (b.roll - a.roll) * rate;
    center = (b.center - a.center) * rate;
}
Flight::Flight(Viewpoint a, Viewpoint b, Velocity v, bool returning) : from(a), to(b), velocity(v) {
    auto axis = cross(a.normal, b.normal);
    travelAngle = atan2f(length(axis), dot(a.normal, b.normal));
    travelAxis = length(axis) > 1e-7f ? normalize(axis) : a.right;
    auto carried = rotate(a.right, travelAxis, travelAngle);
    heading = atan2f(dot(cross(carried, b.right), b.normal), dot(carried, b.right));
    float span = length(a.normal - b.normal);
    pullback = std::max(0.f, .94f * span - .48f * sqrtf(a.distance * b.distance));
    float cost = .6f * span + .23f * fabsf(heading) + .085f * fabsf(logf(b.distance / a.distance));
    duration = double(.62f + .48f * clamp(cost)) * (returning ? .70 : 1);
}
Viewpoint Flight::sample(double elapsed) const {
    if (elapsed <= 0) return from;
    if (elapsed >= duration) return to;
    float t = elapsed / duration, w = ease(t), dt = elapsed;
    auto carry = [&](float speed) {
        float k = 9 + fabsf(speed);
        return (1 - w) * (-expm1f(-dt * k)) / k;
    };
    // Parallel transport along the short arc, then yaw around the new
    // normal. A reverse row keeps the horizon upright mid-flight.
    float speed = length(velocity.angular);
    auto transport = [&](V3 v) {
        auto swung = rotate(v, travelAxis, travelAngle * w);
        return rotate(swung, speed > 1e-6f ? velocity.angular / speed : from.normal, speed * carry(speed));
    };
    V3 n = normalize(transport(from.normal));
    V3 right = normalize(rotate(transport(from.right), n, heading * w));
    float logD = logf(from.distance) + w * logf(to.distance / from.distance) +
                 velocity.logDistance * carry(velocity.logDistance);
    float up = mix(from.elevation, to.elevation, w) + velocity.elevation * carry(velocity.elevation);
    V2 center = mix(from.center, to.center, w) + velocity.center * carry(length(velocity.center));
    float d = expf(logD) + pullback * (16 * t * t * (1 - t) * (1 - t));
    Viewpoint p(n, right, up, d, center);
    p.roll = mix(from.roll, to.roll, w) + velocity.roll * carry(velocity.roll);
    return p;
}

Morph::Morph(const Bars& from, const Bars& to, const Flight& path, const Pair& pair, bool returning) {
    std::set<int> keys;
    auto index = [&](const Bars& bars, float d) {
        std::map<int, Tower> result;
        for (auto [i, m] : bars) {
            keys.insert(i);
            m.axisHeight.w /= d;
            m.eastWidth.w /= d;
            m.reference.x /= d;
            result[i] = m;
        }
        return result;
    };
    auto a = index(from, path.from.distance), b = index(to, path.to.distance);
    auto center = returning ? path.from.normal : path.to.normal;
    float seconds = path.duration;
    for (auto i : keys) {
        auto item = a.contains(i) ? a[i] : b[i];
        auto absent = item;
        absent.axisHeight.w = absent.eastWidth.w = absent.pigmentGlow.w = absent.reference.x =
            absent.reference.z = 0;
        float far = ramp(0, .95f, length(item.axis() - center)), start, finish;
        if (!b.contains(i)) {
            start = (1 - far) * .048f / seconds;
            finish = start + .132f / seconds;
        } else if (returning) {
            start = a.contains(i) ? 0 : .25f + .24f * far;
            finish = a.contains(i) ? .86f : .81f + .19f * far;
        } else {
            start = .39f;
            finish = i == pair.leader().id ? 1 : .91f;
        }
        auto left = a.contains(i) ? a[i] : absent, right = b.contains(i) ? b[i] : absent;
        float angle =
            atan2f(dot(cross(left.east(), right.east()), left.axis()), dot(left.east(), right.east()));
        float turn = angle - roundf(angle / (pi / 2)) * (pi / 2);
        columns.push_back({i, left, right, start, finish, turn});
    }
}
Bars Morph::sample(float fraction, const Projection& view) const {
    Bars result;
    for (auto& [id, a, b, start, finish, turn] : columns) {
        float t = ease((fraction - start) / (finish - start));
        V3 east = cosf(t * turn) * a.east() + sinf(t * turn) * cross(a.axis(), a.east());
        auto ref = mix(a.reference, b.reference, t);
        ref.z *= ramp(0, .038f, dot(a.axis(), normalize(view.eye - a.axis())));
        if (ref.z <= .002f) continue;
        float height = mix(a.height(), b.height(), t) * view.distance;
        float width = mix(a.width(), b.width(), t) * view.distance;
        if (height <= 1e-7f || width <= 1e-7f) continue;
        ref.x *= view.distance;
        result.push_back(
            {id, {vec4(a.axis(), height), vec4(east, width), mix(a.pigmentGlow, b.pigmentGlow, t), ref}});
    }
    return result;
}

bool Lens::moving() const {
    return contact || fabs(pinch.position) + fabs(twist.position) > .00001 ||
           fabs(pinch.velocity) + fabs(twist.velocity) > .0001;
}
bool Lens::input(Touch sample) {
    if (sample.count != 2 || sample.span <= 0 || sample.cancel) {
        if (contact) {
            pinch.release(0);
            twist.release(0);
            contact.reset();
        }
        return false;
    }
    if (dismissed) return false;
    auto old = contact;
    contact = sample;
    auto limit = [](double value) { return value > 0 ? .055 : .115; };
    auto recover = [](double amount, double radius) {
        return radius * tan(std::clamp(amount / radius, -1.57, 1.57));
    };
    if (!old) {
        startingSpan = sample.span;
        pinch.grab(98);
        twist.grab(98);
        travel = recover(pinch.goal, limit(pinch.goal));
        turn = recover(twist.goal, .034);
        return false;
    }
    double dt = sample.time - old->time;
    travel += .67 * log(double(sample.span) / old->span);
    double k = limit(travel);
    pinch.aim(k * atan(travel / k), dt);
    double delta = 2 * double(sample.angle - old->angle);
    turn += .23 * atan2(sin(delta), cos(delta));
    twist.aim(.034 * atan(turn / .034), dt);
    dismissed = sample.span <= startingSpan * .60f;
    return dismissed;
}
void Lens::step(double dt) {
    for (auto axis : {&pinch, &twist})
        if (contact || axis->hasInput())
            axis->follow(dt, 98);
        else
            axis->settle(0, dt, 19);
}
Viewpoint Lens::apply(Viewpoint rest, V4 window, V2 size) const {
    if (pinch.position == 0 && twist.position == 0) return rest;
    float scale = exp(pinch.position), angle = twist.position;
    rest.distance /= scale;
    rest.roll += angle;
    V2 mid = .5f * V2{window.x + window.z, window.y + window.w};
    V2 d = (rest.center * size - mid) * scale;
    rest.center = (mid + cosf(angle) * d + sinf(angle) * V2{-d.y, d.x}) / size;
    return rest;
}

Duel::Duel(Pair request, int key, const Catalog& cities, V2 size, DuelFrame from, Velocity velocity,
           bool reduced, std::optional<DuelFrame> saved)
    : pair(std::move(request)), key(key), returning(saved.has_value()), reduced(reduced),
      before(std::move(from)), layout(pair, cities, size),
      path(before.pose, saved ? saved->pose : layout.camera, velocity, returning),
      morph(before.bars, saved ? saved->bars : layout.bars, path, pair, returning), size(size),
      pitch(layout.camera.elevation), angle(layout.camera.elevation) {
    bool stationary = fabsf(velocity.logDistance) + fabsf(velocity.roll) + fabsf(velocity.elevation) < .001f;
    lead = before.labels && stationary && !reduced && pair.animate ? .12 : 0;
    dissolve = reduced && pair.animate;
    duration = pair.animate ? (dissolve ? .22 : path.duration) : 0;
}
V4 Duel::segment(V2 cuts, double age, bool reduced, bool animated) {
    if (cuts.x < 0 && cuts.y < 0) return {};
    float alpha = animated && !reduced ? ramp(0, .26f, age) : 1;
    double phase = fmod(age, 2.4) * (2 * std::numbers::pi / 2.4);
    return V4{cuts.x, cuts.y, alpha, reduced ? 0.f : -float(cos(phase))};
}
std::optional<Json> Duel::event(const Catalog& cities) {
    if (!settled || notified) return {};
    notified = true;
    return Json{{"state", returning ? "cleared" : "settled"},
                {"left", cities[pair.left.id].id},
                {"right", cities[pair.right.id].id}};
}
bool Duel::touch(Touch sample, std::optional<Touch> previous) {
    if (returning) return false;
    if (holding && (sample.cancel || sample.count != 1)) {
        pitch.release(8);
        holding = false;
    }
    if (lens.input(sample)) return true;
    if (!settled || sample.cancel || sample.count != 1 || !previous || previous->count != 1) return false;
    if (!holding) {
        pitch.grab();
        holding = true;
    }
    double delta = double((sample.point.y - previous->point.y) / std::max(float(size.y), 1.f)) * 1.15;
    pitch.aim(pitch.goal + delta, sample.time - previous->time);
    return false;
}
DuelFrame Duel::step(double now, const Catalog& cities, const Projection& base, const Bars& list) {
    double dt = std::clamp(now - last.value_or(now), 0., .08);
    last = now;
    if (!start) {
        start = now;
        if (dissolve) {
            auto saved = before;
            saved.dissolve = -1;
            return saved;
        }
    }
    lens.step(dt);
    double age = now - *start, elapsed = std::max(0., age - lead);
    float t = duration > 0 ? clamp(elapsed / duration) : 1;
    settled = t >= 1;
    float fade = dissolve && !settled ? 1 - ramp(0, 1, t) : 0;
    animating = !settled;
    if (!settled && !dissolve) {
        auto retiring = before;
        retiring.weather.reset();
        retiring.dissolve = 0;
        if (age >= .12) retiring.labels.reset();
        float remaining = 1 - ramp(0, .12f, age);
        if (retiring.labels) retiring.labels->alpha *= remaining;
        retiring.segment.z *= remaining;
        retiring.pose = lens.apply(path.sample(elapsed), layout.window, base.size);
        if (age < lead) return retiring;
        if (retiring.arc) {
            retiring.arc->style.z *= 1 - ramp(0, .084f, t);
            if (retiring.arc->style.z == 0) retiring.arc.reset();
        }
        retiring.dots =
            returning ? mix(before.dots, 1.f, ramp(.58f, 1, t)) : before.dots * (1 - ramp(0, .19f, t));
        auto items = morph.sample(t, retiring.pose.projection(base.size));
        auto& prior = retiring.segment;
        if (prior.z > 0 && items.size() == 2 && before.bars.size() == 2) {
            if (items[0].id == before.bars[1].id) prior = prior.yxzw;
            for (auto& bar : items)
                if (bar.id != before.bars[0].id && bar.id != before.bars[1].id) prior = {};
        } else
            prior = {};
        retiring.bars = std::move(items);
        return retiring;
    }
    DuelFrame out;
    out.dissolve = fade;
    if (returning) {
        out.pose = Viewpoint(base);
        out.bars = list;
        return out;
    }
    if (holding || pitch.hasInput())
        pitch.follow(dt, 72);
    else
        pitch.coast(dt, layout.pitchRange);
    if (fabsf(float(pitch.position) - angle) > .000001f || length2(size - base.size) > 0) {
        size = base.size;
        angle = pitch.position;
        layout = Layout(pair, cities, size, angle);
    }
    animating = animating || holding || lens.moving() || fabs(pitch.velocity) > .0001;
    out.arc = layout.arc;
    if (out.arc && pair.animate && !dissolve) {
        out.arc->style.x = ramp(.08f, .43f, elapsed - duration);
        animating = animating || elapsed < duration + .43;
    }
    if (pair.aid == "weather")
        out.weather = PairWeather{pair.leader().id, pair.other().id, layout.weatherUnit};
    out.pose = lens.apply(layout.camera, layout.window, size);
    out.dots = 0;
    out.bars = layout.bars;
    if (pair.labels && (settled || dissolve)) {
        float alpha = pair.animate && !dissolve ? ramp(0, .22f, elapsed - duration) : 1;
        float total = pair.leader().points;
        float difference = total > 0 ? (pair.left.points - pair.right.points) / total : 0;
        out.labels =
            Labels{key, difference, out.pose.projection(size), layout.window, layout.bars, layout.arc, alpha};
        animating = animating || alpha < 1;
    }
    out.segment = segment(layout.cuts, elapsed - duration, reduced, pair.animate);
    if (out.segment.z > 0 && out.segment.z < 1) animating = true;
    return out;
}
} // namespace earth
