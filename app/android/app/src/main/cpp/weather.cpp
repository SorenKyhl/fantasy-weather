#include "weather.hpp"
#include <cstring>

namespace earth {
Bytes Weather::decode(std::string_view layer, Data raw) {
    if (layer == "wind") {
        validate(raw.size() == 360 * 181 * 4);
        return {raw.begin(), raw.end()};
    }
    if (layer == "clouds" || layer == "goes") return Pixels::decode(raw, 1, 4096, 2048).data;
    if (layer == "radar") return radar(Pixels::decode(raw, 4, 2048, 1024)).data;
    if (layer == "lightning") {
        auto cells = lightning(Pixels::decode(raw, 4, 2048, 1024));
        Bytes out(cells.size() * sizeof(V3));
        if (!cells.empty()) std::memcpy(out.data(), cells.data(), out.size());
        return out;
    }
    throw Error("map", "Invalid layer");
}
Observation Observation::replay(std::string_view name) {
    if (name == "Bangor") return {V3{1, 0, 0}, velocity(30, 13)};
    if (name == "Buffalo") return {V3{0, 1, 0}, velocity(270, 12)};
    if (name == "New Orleans") return {V3{1, 0, 1}, velocity(120, 5)};
    return {};
}
void Weather::stations(const Json& rows) {
    if (!rows.is_array()) return;
    for (size_t i = 0; i < data.size(); ++i) {
        auto& s = data[i];
        s.observed = -INFINITY;
        if (i >= rows.size() || !rows[i].is_object()) continue;
        try {
            auto& row = rows[i];
            auto level = [&](const char* key) {
                float n = number(row.at(key));
                validate(n >= 0 && n <= 3 && floorf(n) == n);
                constexpr float lookup[]{0, .34f, .67f, 1};
                return lookup[int(n)];
            };
            double stamp = row.at("observed").get<double>();
            auto degrees = number(row.at("from")), knots = number(row.at("knots"));
            validate(std::isfinite(stamp) && stamp > 0 && degrees >= 0 && degrees <= 360 && knots >= 0 &&
                     knots <= 250);
            s.report = {V3{level("rain"), level("snow"), float(row.at("thunder").get<bool>())},
                        Observation::velocity(degrees, knots)};
            s.observed = stamp;
        } catch (const std::exception&) { /* Missing station slots remain dry. */
        }
    }
}
void Weather::winds(const Catalog& cities, Data bytes, double time) {
    validate(bytes.size() == 360 * 181 * 4);
    windTime = time;
    auto get = [&](int x, int y) {
        auto i = 4 * (std::min(180, y) * 360 + x % 360);
        auto pair = word(bytes, i);
        return V2{float(int16_t(pair & 0xffff)), float(int16_t(pair >> 16))} / 256;
    };
    for (size_t i = 0; i < cities.size(); ++i) {
        auto pose = cities[i].target;
        float x = fmodf(pose.longitude / rad + 360, 360), y = clamp(90 - pose.latitude / rad, 0, 180);
        int col = int(x), row = int(y);
        auto north = mix(get(col, row), get(col + 1, row), x - col);
        auto south = mix(get(col, row + 1), get(col + 1, row + 1), x - col);
        data[i].forecast = mix(north, south, y - row);
    }
}
void Weather::detections(const Catalog& cities, const std::vector<V3>& cells, double time) {
    lightningTime = time;
    float threshold = cosf(25.f / 6371);
    for (size_t i = 0; i < cities.size(); ++i) {
        V3 axis = cities[i].target.normal();
        data[i].lightning =
            std::any_of(cells.begin(), cells.end(), [&](V3 n) { return dot(n, axis) >= threshold; });
    }
}
Observation Weather::at(const Cities& cities, int id, double utc, bool useWind) const {
    if (replay) return Observation::replay(cities.catalog[id].name);
    if (cities.week) {
        auto it = cities.week->rows.find(id);
        if (it == cities.week->rows.end()) return {};
        if (it->second.weather) return {*it->second.weather, {}};
    }
    auto fresh = [&](double t, int minutes) { return t <= utc + 300 && utc < t + 60 * minutes; };
    auto& s = data[id];
    Observation out = fresh(s.observed, 90) ? s.report : Observation{};
    if (s.lightning && fresh(lightningTime, 30)) out.levels.z = 1;
    if (useWind && fresh(windTime, 360)) out.wind = s.forecast;
    return out;
}
void Air::include(int i) {
    if (cells[i].style.z <= .025f) return;
    int slot = clouds;
    while (slot > 0 && cells[indices[slot - 1]].style.z < cells[i].style.z) {
        if (slot < 4) indices[slot] = indices[slot - 1];
        --slot;
    }
    if (slot < 4) {
        indices[slot] = i;
        clouds = std::min(4, clouds + 1);
    }
}

Air Weather::update(const Cities& cities, const Bars& bars, const Projection& view, float zoom, bool settled,
                    double now, float seconds, double utc, bool fixed, bool enabled, bool reduced,
                    bool useWind, std::optional<PairWeather> pair) {
    Air out;
    out.cells.resize(bars.size());
    float dt = std::clamp(now - previous.value_or(now), 0., .10);
    previous = now;
    if (hot || pressure) {
        if (!warm) warm = now;
        lastWarm = now;
    } else if (now - lastWarm > 8)
        warm.reset();
    double age = now - warm.value_or(now);
    bool far = warm && (age > 6 || (age > .35 && critical));
    density = clamp(density + (warm ? -3.4f : 1.1f) * dt, .35f, 1);
    detail = clamp(detail + (far ? -2.5f : 1.3f) * dt);
    std::array<Observation, Cities::capacity> reports{};
    for (size_t i = 0; i < cities.catalog.size(); ++i)
        reports[i] = at(cities, i, utc, useWind);
    int picked = -1;
    if (enabled && pair)
        picked = pair->leader;
    else if (enabled) {
        float best = .32f;
        for (auto& bar : bars) {
            int id = bar.id;
            auto point = view.project(bar.model.axis());
            if (length2(reports[id].levels) == 0 || !point || point->x < 0 || point->x > view.size.x ||
                point->y < 0 || point->y > view.size.y)
                continue;
            if (cities.selected >= 0) {
                if (cities.selected == id) {
                    picked = id;
                    break;
                }
            } else if (zoom >= (focus == id ? 2.55f : 2.85f)) {
                float score = length(*point - view.center) / std::min(view.size.x, view.size.y) -
                              (focus == id ? .08f : 0);
                if (score < best) {
                    best = score;
                    picked = id;
                }
            }
        }
    }
    focus = picked;
    bool instant = fixed || reduced;
    float unit = pair ? pair->unit : Cities::unit(zoom), near = pair ? 1 : ramp(1.55f, 4.72f, zoom);
    float amount = instant ? 1 : 1 - expf(-dt * 6.8f);
    for (size_t i = 0; i < cities.catalog.size(); ++i) {
        auto& s = data[i];
        auto report = enabled ? reports[i].levels : V3{};
        s.levels = mix(s.levels, report, amount);
        if (length2(s.levels - report) < .000001f) s.levels = report;
        s.wind = mix(s.wind, reports[i].wind, amount);
        bool close = picked == int(i) || (pair && pair->other == int(i) && !warm);
        if (close && length2(report) > 0 && (settled || fixed)) {
            if (!s.entered) s.entered = now;
            s.departure.reset();
        } else {
            if (!settled && s.focal > 0 && !s.departure) s.departure = {{now, s.focal}};
            s.entered.reset();
            s.firstFlash.reset();
            s.thunder.reset();
            s.ordinal = -1;
        }
        float elapsed = now - s.entered.value_or(now);
        float target = s.entered ? (instant ? 1 : ramp(.065f, .48f, elapsed)) : 0;
        if (s.departure && !instant)
            s.focal = s.departure->second * (1 - ramp(0, .14f, now - s.departure->first));
        else
            s.focal = mix(s.focal, target, instant ? 1 : 1 - expf(-dt * (target > s.focal ? 13 : 8)));
        if (fabsf(target - s.focal) < .001f) s.focal = target;
        float progress = fixed ? seconds : elapsed;
        if (instant)
            s.growth = s.entered ? (reduced ? 1 : ramp(.06f, 1.75f, progress)) : 0;
        else if (!s.entered)
            s.growth = std::max(0.f, s.growth - 1.8f * dt);
        else
            s.growth = std::max(s.growth, ramp(.06f, 1.75f, progress));
        s.pulse = instant ? 0 : s.pulse * expf(-dt * 10);
        if (s.pulse < .004f) s.pulse = 0;
        if (!reduced && ((s.focal > 0 && detail > 0) || length2(s.levels - report) > 0 ||
                         (s.entered && !instant && elapsed < .7f)))
            out.active = true;
    }
    for (size_t i = 0; i < bars.size(); ++i) {
        auto& [id, bar] = bars[i];
        auto& s = data[id];
        if (length2(s.levels) == 0) continue;
        float emphasis = s.focal;
        V3 body = s.levels * bar.reference.z;
        // A curtain qualifies independently of its near-particle LOD.
        if (auto p = view.project(bar.axis());
            p && p->x >= 0 && p->x <= view.size.x && p->y >= 0 && p->y <= view.size.y) {
            for (int effect = 0; effect < 3; ++effect)
                if (body[effect] > .001f) out.visible[id] |= 1 << effect;
        }
        float intensity = std::max({float(body.x), float(body.y), float(body.z)});
        float speed = length(s.wind);
        V2 drift = s.wind * (clamp(.072f * speed, 0, .64f) / std::max(.0001f, speed));
        float close = near * emphasis * detail;
        float budget = (.37f + .63f * intensity) * (.45f + .55f * ramp(3, 8, zoom)) * density;
        float since = fixed ? seconds : float(now - s.entered.value_or(now));
        float growth = emphasis * s.growth * detail * (pair ? .12f : 1);
        if (!reduced && body.z > 0 && s.entered && emphasis > .45f && detail > 0) {
            double interval = 6.8 - 2.6 * double(s.levels.z), t = since - 1.20;
            if (t >= 0) {
                int count = int(t / interval);
                if (count != s.ordinal) {
                    s.ordinal = s.bolt = count;
                    s.firstFlash = fixed ? now - fmod(t, interval) : now;
                    if (!fixed) s.thunder = now + .245;
                }
                if (s.firstFlash) {
                    float age = fixed ? fmod(t, interval) : now - *s.firstFlash;
                    s.pulse = age < .0001f ? 1 : .72f * expf(-age * 10);
                }
                if (s.thunder && now >= *s.thunder) {
                    out.feedback = now - *s.thunder < .10;
                    s.thunder.reset();
                }
            }
        } else
            s.thunder.reset();
        float pulse = s.pulse < .004f ? 0 : s.pulse * emphasis * body.z * detail;
        if (pulse > out.flash.w) out.flash = vec4(normalize(bar.axis() + bar.east() * (.62f * unit)), pulse);
        out.cells[i] = {vec4(body, emphasis * detail), V4{drift.x, drift.y, growth, float(id)},
                        V4{reduced ? 0 : seconds, pulse, float(s.bolt), reduced ? 0 : close},
                        V4{unit, float(emphasis > 0 && detail > 0), close, budget}};
        out.include(i);
        ++out.rendered;
        out.drops += out.cells[i].drops();
    }
    return out;
}
} // namespace earth
