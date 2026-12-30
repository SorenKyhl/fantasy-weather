#include "duel.hpp"
#include <cstdio>

namespace earth {
Pair::Pair(const Json& data, const Catalog& cities) {
    if (data.contains("segment")) {
        measure = data.at("segment").at("mode").get<std::string>();
        validate(measure == "team" || measure == "day");
    }
    auto side = [&](const char* key, Team fallback) {
        auto& row = data.at(key);
        float score = number(row.at("points"));
        validate(score >= 0);
        auto type = Metric(choice(row.at("metric"), metrics));
        auto ring = row.contains("ring") ? Team(choice(row.at("ring"), teams)) : fallback;
        Side result{lookup(cities, row.at("id")), score, score, 0, type, ring};
        if (!measure.empty()) {
            float value = number(data.at("segment").at(key));
            if (measure == "team") {
                validate(value >= score);
                result.points = value;
                result.part = score;
            } else {
                validate(value <= score);
                result.part = value;
            }
        }
        return result;
    };
    left = side("left", mine);
    right = side("right", opponent);
    auto& edges = data.at("insets");
    validate(edges.is_array() && edges.size() == 4 && left.id != right.id);
    validate(length2(cross(cities[left.id].target.normal(), cities[right.id].target.normal())) > 1e-10f);
    for (int i = 0; i < 4; ++i) {
        insets[i] = number(edges[i]);
        validate(insets[i] >= 0 && insets[i] <= 10000);
    }
    aid = data.value("aid", "arc");
    validate(aid == "arc" || aid == "weather" || aid == "plain");
    float degrees = optionalNumber(data, "elevation", 13);
    validate(degrees >= 0 && degrees <= 45);
    elevation = degrees * rad;
    animate = data.value("animate", true);
    labels = data.value("labels", true);
}
Json Pair::words(const Catalog& cities) const {
    auto run = [](const std::string& text, bool numeric = false, bool accent = false) {
        return Json::array({text, numeric, accent});
    };
    auto score = [](float n) {
        char text[64];
        snprintf(text, sizeof(text), "%.1f", double(n));
        return std::string(text);
    };
    Json lines = Json::array();
    for (auto s : {left, right})
        lines.push_back(Json::array({run(cities[s.id].name)}));
    for (auto s : {left, right}) {
        auto city = run(score(s.city), true, s.ring == mine);
        if (measure == "team")
            lines.push_back(Json::array({run("Team "), run(score(s.points), true), run("  ·  City "), city}));
        else if (measure == "day") {
            auto delta = run((s.part > 0 ? "+" : "") + score(s.part), true, s.ring == mine);
            lines.push_back(Json::array({run("City "), run(score(s.city), true), run("  ·  Day "), delta}));
        } else
            lines.push_back(Json::array({city}));
    }
    return lines;
}
Viewpoint::Viewpoint(const Projection& p, float roll) : roll(roll) {
    normal = normalize(p.eye + p.distance * p.forward);
    right = cosf(roll) * p.right - sinf(roll) * p.up;
    auto up = sinf(roll) * p.right + cosf(roll) * p.up;
    elevation = atan2f(-dot(normal, p.forward), dot(normal, up));
    distance = p.distance;
    center = p.center / p.size;
}
Projection Viewpoint::projection(V2 size) const {
    auto across = cross(normal, right);
    auto up = cosf(elevation) * normal + sinf(elevation) * across;
    Projection p;
    p.forward = cosf(elevation) * across - sinf(elevation) * normal;
    p.right = cosf(roll) * right + sinf(roll) * up;
    p.up = cosf(roll) * up - sinf(roll) * right;
    p.eye = normal - distance * p.forward;
    p.size = size;
    p.center = center * size;
    p.focal = 1.48f * std::min(size.x, size.y);
    p.distance = distance;
    return p;
}
Pose Viewpoint::ground() const {
    float scale = 1.48f / .467f;
    Pose p(0, 0, (sqrtf(1 + scale * scale) - 1) / distance);
    p.latitude = asinf(clamp(normal.y, -1, 1));
    p.longitude = atan2f(normal.x, normal.z);
    return p;
}

Layout::Layout(const Pair& pair, const Catalog& cities, V2 size, std::optional<float> elevation) {
    V3 a = cities[pair.left.id].target.normal(), b = cities[pair.right.id].target.normal();
    V3 m = normalize(a + b), x = normalize(cross(cross(m, b - a), m));
    float q = .5f * length(b - a), c = .5f * length(a + b);
    float f = 1.48f * std::min(size.x, size.y);
    auto e = pair.insets;
    float kx = std::min(1.f, size.x * .70f / std::max(1.f, e.x + e.z));
    float ky = std::min(1.f, size.y * .76f / std::max(1.f, e.y + e.w));
    float width = size.x - (e.x + e.z) * kx, free = size.y - (e.y + e.w) * ky;
    window = V4{e.x * kx, e.y * ky, size.x - e.z * kx, size.y - e.w * ky};
    float halfWidth = std::min(14.f, .031f * std::min(width, free));
    float margin = std::max(4.05f * halfWidth, .105f * width);
    float clearance = pair.labels ? std::min(55.f, free * .36f) : 0;
    float desired = std::min(free * .634f, free - 2 * clearance);
    float gap = std::min(.29f * width, .62f * free);
    float minimum = std::min(gap, std::max(.202f * width, 3.95f * halfWidth));
    float horizon = (1 / c - 1) / (f * q / gap);
    float low = std::max(6 * rad, asinf(std::min(.9f, horizon + .066f)));
    float high = std::max(low, std::max(30 * rad, pair.elevation));
    pitchRange = {low, high};
    float raw = elevation.value_or(std::max(low, pair.elevation));
    float edge = clamp(raw, low, high), angle = edge + .03f * atanf((raw - edge) / .03f);
    float s = sinf(angle), k = cosf(angle);
    auto slope = [&](float span) {
        float d = f * q / span - (1 - c) * s;
        return q * (d + s) / (c * d * k);
    };
    // Solve for either possible leader. A lead change leaves the lens still.
    float outer = width * .5f - margin;
    if (gap + desired * slope(gap) > outer) {
        float lo = minimum, hi = gap;
        for (int i = 0; i < 14; ++i) {
            float candidate = (lo + hi) * .5f;
            if (candidate + desired * slope(candidate) <= outer)
                lo = candidate;
            else
                hi = candidate;
        }
        gap = lo;
    }
    height = std::min(desired, (outer - gap) / slope(gap));
    float base = f * q / gap, d = base - (1 - c) * s;
    float arch = f * k * (1 - c) / base;
    float motion = .054f * gap + .052f * free;
    float headroom = pair.labels ? std::min(.332f * free, 36 + motion + .5f * halfWidth) : 0;
    float footroom = pair.labels ? std::min(.33f * free, 38 + motion + 2.1f * halfWidth * s) : 0;
    float freeRise = std::max(0.f, free - headroom - footroom - arch);
    float maxH = d * freeRise / (f * k + freeRise * s);
    float maxPixels = c * maxH * f * d * k / (base * (base - c * maxH * s));
    height = std::min(height, std::max(.12f * free, maxPixels));
    float maximum = pair.leader().points;
    auto radial = [&](float y) { return y * base * base / (c * (f * d * k + y * base * s)); };
    float top = radial(height), rise = arch + top * f * k / (d - top * s);
    float centered = clamp(free * .512f + .5f * height, headroom + rise, free - footroom);
    float baseline = e.y * ky + (maximum > 0 ? centered : .592f * free);
    V2 center{e.x * kx + width * .5f, baseline - f * k * (1 - c) / base};
    camera = Viewpoint(m, x, angle, d, center / size);
    float unit = halfWidth * base / f;
    weatherUnit = unit * 2.14f;
    for (auto item : {pair.left, pair.right}) {
        float ratio = maximum > 0 ? item.points / maximum : 0;
        float pixels = std::max(item.points == 0 ? 3.f : 6.f, height * ratio);
        float h = radial(pixels);
        V3 n = cities[item.id].target.normal();
        V3 east = normalize(cross(cross(m, x), n));
        float glow = item.points > 0 ? .16f + .42f * ratio : 0;
        // Project the residual first. Splitting the world length directly
        // would enlarge the cap nearer to the eye.
        cuts[bars.size()] =
            item.points > 0 && item.part > 0 ? clamp(radial(pixels * (1 - item.part / item.points)) / h) : -1;
        bars.push_back({item.id,
                        {vec4(n, h), vec4(east, unit), vec4(pigment(item.metric), glow),
                         V4{0, item.ring == none ? -1.f : 0.f, 1, float(item.ring == opponent)}}});
    }
    float opacity = ramp(2, 16, maximum > 0 ? height * (1 - pair.other().points / maximum) : 0);
    if (pair.aid == "arc" && opacity > 0) {
        bool left = pair.left.points >= pair.right.points;
        auto& shorter = bars[left ? 1 : 0].model;
        float halfAngle = atan2f(q, c);
        arc = Level{vec4(m, top), vec4(left ? x : -x, halfAngle), shorter.axisHeight,
                    V4{1, unit, opacity, ramp(18 * rad, 35 * rad, halfAngle)}};
    }
}

std::vector<V4> Labels::boxes(V4 widths) const {
    if (bars.size() != 2) return {};
    float left = window.x + 7, right = window.z - 7, mid = (left + right) * .5f;
    float top = window.y + 5, bottom = window.w - 5, space = bottom - top;
    float h = std::min(26.f, space * .225f);
    float widest = std::max({1.f, float(widths.x), float(widths.y), float(widths.z), float(widths.w)});
    float scale = std::min(h / 26, (mid - left - 4) / widest);
    if (scale < .58f) return {};
    float height = 26 * scale, pad = 6;
    V4 text = widths * scale;
    std::vector<V2> curve;
    if (arc && arc->style.z > 0)
        for (int i = 0; i <= 20; ++i) {
            float a = arc->tangent.w * (i * .1f - 1);
            V3 n = arc->summit.xyz * cosf(a) + arc->tangent.xyz * sinf(a);
            if (auto pt = view.project(n * (1 + arc->summit.w))) curve.push_back(*pt);
        }
    auto roof = [&](float x, float w) {
        float y = bottom;
        for (size_t j = 1; j < curve.size(); ++j) {
            V2 a = curve[j - 1], b = curve[j];
            if (std::max(a.x, b.x) < x - 4 || std::min(a.x, b.x) > x + w + 4) continue;
            float span = b.x - a.x;
            if (fabsf(span) < .00001f)
                y = std::min(y, std::min(a.y, b.y));
            else {
                float lo = clamp((x - 4 - a.x) / span), hi = clamp((x + w + 4 - a.x) / span);
                y = std::min(y, std::min(mix(float(a.y), float(b.y), lo), mix(float(a.y), float(b.y), hi)));
            }
        }
        return y;
    };
    std::vector<V4> boxes(4);
    for (int i = 0; i < 2; ++i) {
        auto& m = bars[i].model;
        auto foot = view.project(m.axis()), tip = view.project(m.tip());
        if (!foot || !tip) return {};
        float a = i ? mid + 3 : left, b = i ? right : mid - 3;
        auto centered = [&](V2 p, float width) {
            return V4{clamp(p.x - width * .5f, a, b - width), p.y, width, height};
        };
        float radius = m.width() * view.focal / dot(m.axis() - view.eye, view.forward);
        float ring = 2.14f * radius * fabsf(dot(m.axis(), view.forward));
        auto name = centered(V2{foot->x, std::min(bottom - height, foot->y + ring + pad + 2)}, text[i]);
        boxes[i] = name;
        float w = text[2 + i];
        float high = std::min(name.y - height - pad, tip->y - height - radius * .72f - 8);
        auto score = centered(V2{tip->x, std::max(top, high)}, w);
        if (arc && arc->style.z > 0) {
            auto altitude = view.project(m.axis() * (1 + arc->summit.w));
            float span = std::min(.47f * space, .70f * (right - left));
            float room = radius * 1.48f + pad;
            if (altitude && (i ? difference : -difference) * span > height + 2 * pad + 6) {
                float x = i ? tip->x - room - w : tip->x + room;
                auto& opposite = bars[1 - i].model;
                auto far = view.project(opposite.axis()).value_or(V2{mid, name.y});
                auto highPoint = view.project(opposite.tip()).value_or(far);
                float ceiling = std::min(float(name.y), far.y + pad);
                float y = std::min(ceiling - height - pad,
                                   std::max(altitude->y + pad + 3, tip->y - height * .5f - 6));
                float t = clamp((far.y - y - height) / std::max(1.f, far.y - highPoint.y));
                float farX = far.x + t * (highPoint.x - far.x);
                float width = std::min(w, std::max(0.f, fabsf(farX - tip->x) - room * 2));
                score = V4{i ? x + w - width : x, y, width, height};
            } else if (altitude)
                score.y = std::max(top, std::min({high, altitude->y - height - pad - radius * .66f,
                                                  roof(score.x, score.z) - height - pad}));
        }
        boxes[2 + i] = score;
    }
    return boxes;
}
} // namespace earth
