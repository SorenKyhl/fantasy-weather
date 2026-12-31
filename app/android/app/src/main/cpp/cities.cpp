#include "cities.hpp"

namespace earth {
V3 pigment(Metric type) {
    static constexpr int colors[]{0x5B9DFF, 0x7FE3F5, 0xFF8E6B};
    auto channel = [&](int shift) {
        float x = ((colors[type] >> shift) & 255) / 255.f;
        return x <= .04045f ? x / 12.92f : powf((x + .055f) / 1.055f, 2.4f);
    };
    return V3{channel(16), channel(8), channel(0)};
}

Catalog append(const Catalog& existing, const Json& rows) {
    validate(rows.is_array() && rows.size() + existing.size() <= Cities::capacity, "Catalog size");
    Catalog result = existing;
    std::set<std::string> ids;
    for (auto& c : existing)
        ids.insert(c.id);
    for (auto& row : rows) {
        auto name = row.at("name").get<std::string>();
        auto key = row.value("id", name);
        auto lat = number(row.at("latitude")), lon = number(row.at("longitude"));
        validate(fabsf(lat) <= 90 && fabsf(lon) <= 180 && ids.insert(key).second,
                 "Invalid or repeated station");
        auto team = row.contains("roster") ? Team(choice(row.at("roster"), teams)) : mine;
        result.push_back({key, name, Pose(lat, lon, 3.7f), team});
    }
    return result;
}
int lookup(const Catalog& cities, const Json& key) {
    for (int i = 0; i < int(cities.size()); ++i)
        if (key == cities[i].id) return i;
    throw std::invalid_argument("Unknown city");
}

Comparison::Comparison(Metric type, float observed, float baseline) {
    if (type == temperature) {
        float delta = observed - baseline;
        normal = 1;
        actual = 1 + .88f * tanhf(delta / 6.5f);
        glow = ramp(4, 9, delta);
        return;
    }
    validate(observed >= 0 && baseline >= 0, "Negative precipitation");
    constexpr float foot = .16f;
    normal = baseline == 0 ? foot : 1;
    if (baseline == 0) {
        actual = observed > 0 ? 2.06f : foot;
        glow = observed > 0 ? 1 : 0;
    } else {
        float ratio = observed / baseline;
        float power = powf(std::min(ratio, 1e8f), 1.7f);
        actual = foot + 1.90f * power / (1.90f / (1 - foot) - 1 + power);
        glow = ramp(1.3f, 1.95f, ratio);
    }
}

Week::Week(const Catalog& cities, const Json& data) {
    auto& list = data.at("cities");
    validate(list.is_array() && list.size() <= cities.size());
    animate = data.value("animate", true);
    bool live = data.value("liveWeather", false);
    bottomInset = optionalNumber(data, "bottomInset");
    validate(bottomInset >= 0);
    for (auto& entry : list) {
        int id = lookup(cities, entry.at("id"));
        validate(!rows.contains(id), "Repeated city");
        Row item{cities[id].team};
        if (entry.contains("ring")) item.ring = Team(choice(entry.at("ring"), teams));
        if (entry.contains("metric")) item.metric = Metric(choice(entry.at("metric"), metrics));
        auto& readings = entry.at("readings");
        validate(readings.is_object());
        for (auto& [key, report] : readings.items()) {
            Metric type = Metric(choice(key, metrics));
            if (report.is_null()) continue;
            float days = number(report.at("days"));
            validate(days >= 0 && days <= 7 && roundf(days) == days);
            if (report.at("actual").is_null() || report.at("normal").is_null()) continue;
            Comparison value(type, number(report.at("actual")), number(report.at("normal")));
            if (days > 0) item.readings[type] = value;
        }
        if (entry.contains("weather")) {
            auto& levels = entry.at("weather");
            validate(levels.is_object());
            V3 v{optionalNumber(levels, "rain"), optionalNumber(levels, "snow"),
                 optionalNumber(levels, "thunder")};
            for (int j = 0; j < 3; j++)
                validate(v[j] >= 0 && v[j] <= 1);
            item.weather = v;
        } else if (live)
            item.weather.reset();
        rows.emplace(id, std::move(item));
    }
}

// Ray vs each solid's local box. The projected centerline adds a 44 pt
// target for hollow outlines, measured zeros and distant stations.
int pick(V2 at, const Bars& visible, const Projection& p) {
    auto ray = p.ray(at);
    int hit = -1, nearest = -1;
    float best = INFINITY, shortest = INFINITY;
    for (auto& [id, m] : visible) {
        auto a = p.project(m.axis()), b = p.project(m.axis() * (1 + std::max(m.height(), m.tick())));
        if (!a || !b) continue;
        auto d = *b - *a;
        float t = clamp(dot(at - *a, d) / std::max(.0001f, dot(d, d)));
        float distance = length(at - (*a + d * t));
        float width = m.width() * p.focal / std::max(.01f, dot(m.tip() - p.eye, p.forward));
        if (distance > std::max(22.f, width * 1.7f + 6)) continue;
        if (distance < shortest) {
            nearest = id;
            shortest = distance;
        }
        V3 axes[]{m.east(), cross(m.axis(), m.east()), m.axis()};
        V3 span{m.width(), m.width(), m.height() * .5f};
        float entry = 0, exit = INFINITY;
        for (int j = 0; j < 3; ++j) {
            float delta = (j == 2 ? span.z : 0) - dot(axes[j], p.eye - m.axis());
            float direction = dot(axes[j], ray);
            if (fabsf(direction) < 1e-7f) {
                if (fabsf(delta) > span[j]) exit = -1;
            } else {
                float u = (delta - span[j]) / direction, v = (delta + span[j]) / direction;
                entry = std::max(entry, std::min(u, v));
                exit = std::min(exit, std::max(u, v));
            }
        }
        if (entry <= exit && entry < best) {
            hit = id;
            best = entry;
        }
    }
    return hit >= 0 ? hit : nearest;
}

static constexpr double stagger = .026, retract = .135, duration = .300;
void Cities::update(bool visible, Metric next, const std::string& span, double time, bool cut) {
    lineup.clear();
    Items target;
    std::set<int> missing;
    for (int i = 0; i < int(catalog.size()); ++i) {
        auto& city = catalog[i];
        if (week ? !week->rows.contains(i) : city.team == none) continue;
        lineup.push_back(i);
        Metric type = next;
        std::optional<Comparison> value;
        if (visible && week && span == "week") {
            auto& row = week->rows.at(i);
            type = row.metric.value_or(next);
            value = row.readings[type];
        } else if (visible && sample.contains(city.name)) {
            auto& data = sample.at(city.name);
            if (data.contains(metrics[type]) && data.at(metrics[type]).contains(span)) {
                auto& row = data.at(metrics[type]).at(span);
                if (row.contains("actual") && row.contains("normal") && row.at("actual").is_number() &&
                    row.at("normal").is_number())
                    value.emplace(type, number(row.at("actual")), number(row.at("normal")));
            }
        }
        if (!value) {
            missing.insert(i);
            continue;
        }
        Team ring = team(i);
        target.emplace(i, Item{vec4(pigment(type), value->glow), V3{value->actual, value->normal, 1},
                               V2{float(ring == mine), float(ring == opponent)}});
    }
    if (!week && visible == enabled && next == metric && span == period) return;
    enabled = visible;
    metric = next;
    period = span;
    if (game && week && !cut && goal == target && dots == missing) return;
    double sampled = week ? lastFrame.value_or(time) : time;
    std::map<int, float> old;
    if (week && !cut) {
        for (int i = 0; i < int(catalog.size()); ++i) {
            float scale =
                game ? dotScale(i, sampled, false) : float(catalog[i].team != none && !goal.contains(i));
            if (scale > 0) old[i] = scale;
        }
    }
    auto current = cut ? Items{} : values(sampled, false);
    oldDots = std::move(old);
    dots = std::move(missing);
    previous = std::move(current);
    goal = std::move(target);
    game = week.has_value();
    transition = time;
    start = departure = -INFINITY;
    if (!cut) {
        if (game)
            departure = time + duration;
        else {
            start = time + (previous.empty() ? 0 : retract);
            departure = start + stagger * (previous.empty() ? 0 : previous.rbegin()->first);
        }
    }
}
bool Cities::settled(double time, bool reduced) const {
    return reduced ||
           (time >= departure && (goal.empty() || time >= start + stagger * goal.rbegin()->first + .9));
}
float Cities::dotScale(int i, double time, bool reduced) const {
    float to = dots.contains(i) ? 1 : 0;
    if (reduced || time >= departure) return to;
    return mix(oldDots.contains(i) ? oldDots.at(i) : 0.f, to, ramp(0, duration, time - transition));
}
Cities::Items Cities::values(double time, bool reduced) const {
    if (settled(time, reduced)) return goal;
    Items out;
    if (game) {
        float t = ramp(0, duration, time - transition);
        for (auto& [i, item] : previous)
            out[i] = item.toward(goal.contains(i) ? goal.at(i) : item.scaled(0), t);
        for (auto& [i, item] : goal)
            if (!previous.contains(i)) out[i] = item.scaled(t);
        return out;
    }
    for (auto& [i, item] : previous) {
        double age = time - transition - stagger * i;
        if (age < retract) out[i] = item.scaled(1 - ramp(0, retract, age));
    }
    for (auto& [i, item] : goal) {
        double age = time - start - stagger * i;
        if (age <= 0) continue;
        double u = age * 12;
        out[i] = age >= .9 ? item : item.scaled(1 - exp(-1.1 * u) * (cos(u) + 1.1 * sin(u)));
    }
    return out;
}
float Cities::unit(float zoom) {
    return .144f / (powf(zoom, .61f) * powf(std::max(1.f, zoom / 6), .39f * ramp(6, 11, zoom)));
}
Bars Cities::draw(const Projection& p, float zoom, double time, bool reduced) const {
    if (!enabled && time >= departure) return {};
    float scale = unit(zoom);
    float paired = catalog.size() > 8 ? .73f + .27f * ramp(1.25f, 3.6f, zoom) : 1;
    float width =
        .0176f * paired / (powf(zoom, .66f) * powf(std::max(1.f, zoom / 6), .34f * ramp(6, 11, zoom)));
    Bars result;
    for (auto& [i, item] : values(time, reduced)) {
        V3 n = catalog[i].target.normal();
        float limb = ramp(0, .068f, dot(n, normalize(p.eye - n)));
        float visibility = limb * item.shape.z;
        if (visibility <= .002f) continue;
        bool highlight = i == selected;
        float w = width * (highlight ? 1.14f : 1) * ramp(0, .18f, visibility);
        float h = scale * limb, weight = item.rings.x + item.rings.y, fade = 1 - clamp(weight);
        auto color = item.pigment;
        color.w *= std::min(visibility, 1.f);
        result.push_back({i,
                          {vec4(n, h * item.shape.x), vec4(catalog[i].east(), w), color,
                           V4{h * item.shape.y, highlight ? 1 + fade : -fade, std::min(visibility, 1.f),
                              item.rings.y / std::max(.00001f, weight)}}});
    }
    return result;
}
std::vector<Marker> Cities::markers(const Projection& p, const Bars& visible, double time, bool reduced,
                                    float weight) const {
    std::vector<Marker> out;
    if (weight <= .01f) return out;
    for (int i = 0; i < int(catalog.size()); ++i) {
        float scale = 1;
        if (game)
            scale = dotScale(i, time, reduced);
        else if (!active(i) || goal.contains(i) ||
                 std::any_of(visible.begin(), visible.end(), [&](auto& bar) { return bar.id == i; }))
            continue;
        if (scale <= .02f) continue;
        if (auto point = p.project(catalog[i].target.normal()))
            out.push_back({*point, i, team(i), i == selected, scale * weight});
    }
    return out;
}
Json Cities::rosters() const {
    Json result = {{"mine", Json::array()}, {"opponent", Json::array()}};
    if (week) result["none"] = Json::array();
    for (int i : lineup)
        result[teams[team(i)]].push_back(i);
    return result;
}
Json Cities::selection() const {
    if (selected < 0) return Json{{"index", -1}, {"roster", nullptr}};
    return Json{{"id", catalog[selected].id}, {"index", selected}, {"roster", teams[team(selected)]}};
}
Json Cities::anchors(const Projection& p, const Bars& visible, bool markers,
                     const std::vector<V2>& reservedRows) const {
    Json points = Json::array();
    for (int i : lineup) {
        auto axis = catalog[i].target.normal();
        auto it = std::find_if(visible.begin(), visible.end(), [&](auto& b) { return b.id == i; });
        bool solid = it != visible.end();
        std::optional<V2> point;
        if ((solid || markers) && p.project(axis)) point = p.project(solid ? it->model.tip() : axis);
        V2 pos = point.value_or(V2{});
        bool on = point && pos.x >= 0 && pos.y >= 0 && pos.x < p.size.x && pos.y < p.size.y;
        // Flutter can place the pill on either side. Keep the real roof and suppress only visibility.
        for (V2 row : reservedRows)
            if (row.x <= pos.y + 44 && row.y >= pos.y - 44) on = false;
        points.push_back(
            {{"id", catalog[i].id}, {"index", i}, {"x", float(pos.x)}, {"y", float(pos.y)}, {"visible", on}});
    }
    return points;
}
} // namespace earth
