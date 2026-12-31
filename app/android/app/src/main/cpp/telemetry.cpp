#include "scene.hpp"

namespace earth {
namespace {
int milliseconds(double seconds) {
    return std::isfinite(seconds) ? int(std::lround(std::clamp(seconds, 0., 86400.) * 1000.)) : 0;
}

// Both columns come from CastModel. Channel data is never trusted as a label.
struct CatalogEntry {
    std::string_view id, model;
};
constexpr CatalogEntry catalog[]{
#include "city-ids.inc"
};
} // namespace

void Scene::track(const char* event, Json properties) {
    if (!attached) return;
    emit("telemetry",
         {{"event", std::string("client.globe.") + event}, {"properties", std::move(properties)}});
}

std::string Scene::publicCity(int index) const {
    if (index < 0 || index >= int(cities.catalog.size())) return {};
    const auto& id = cities.catalog[index].id;
    for (auto entry : catalog)
        if (entry.id == id) return id;
    return {};
}

void Scene::hit(V2 point, bool choose) {
    auto view = duel && previousView ? previousView->pose.projection(camera.size) : camera.projection();
    int id = pick(point, visible, view);
    const char* target = "empty";
    if (id >= 0 && (duel || cities.active(id)))
        target = "bar";
    else {
        id = -1;
        if (!duel) {
            float best = 23;
            for (const auto& mark : dots) {
                float distance = length(point - mark.center);
                if (cities.active(mark.id) && distance < best) {
                    target = "marker";
                    best = distance;
                    id = mark.id;
                }
            }
        }
    }
    if (gesture) {
        auto& g = *gesture;
        g.target = target;
        g.city = publicCity(id);
        if (engine && previousView && previousView->labels) {
            int label = engine->labelAt(point, *previousView->labels);
            if (label >= 0) {
                g.target = "label";
                g.city = publicCity(label);
            }
        }
        // Cast plates pass touches through to the map. Telemetry names the
        // visible target without changing selection or playing new haptics.
        if (engine) {
            auto toy = engine->stage.toyAt(point, view);
            if (!toy.empty())
                for (auto entry : catalog)
                    if (entry.model == toy) {
                        g.target = "toy";
                        g.city = entry.id;
                        break;
                    }
        }
    }
    if (choose) select(id);
}

Scene::Reading Scene::reading() const {
    if (!duel || !previousView) return {camera.pose(), camera.tiltDegrees(), 0};
    const auto& view = previousView->pose;
    auto pose = view.ground();
    V3 east{cosf(pose.longitude), 0, -sinf(pose.longitude)};
    float heading = atan2f(dot(view.right, cross(view.normal, east)), dot(view.right, east));
    return {pose, 90. - view.elevation / rad, wrapped(heading + view.roll) / rad};
}

void Scene::Reading::append(Json& fields, const std::string& prefix) const {
    auto write = [&](const char* key, double value) {
        if (std::isfinite(value)) fields[prefix + key] = std::round(value * 10000) / 10000;
    };
    write("lat", pose.latitude / rad);
    write("lon", pose.longitude / rad);
    write("zoom", pose.zoom);
    write("tilt", tilt);
    write("bearing", bearing);
}

void Scene::Gesture::add(const Touch& sample, const std::optional<Touch>& previous) {
    fingers = std::max(fingers, sample.count);
    if (inset || !previous || previous->count != sample.count || sample.count <= 0) return;
    translation += sample.point - previous->point;
    if (duel)
        tilted |= sample.count == 1 && fabsf(translation.y) > 2;
    else
        panned |= length2(translation) > 49;
    if (sample.count != 2 || std::min(sample.span, previous->span) <= 0) return;
    // MotionEvent pointer ordering is not a stable direction. Measure an
    // unordered axis like UIKit, modulo pi, across the whole stroke.
    float angle = 2 * (sample.angle - previous->angle);
    turn += .5f * atan2f(sinf(angle), cosf(angle));
    scale += logf(sample.span / previous->span);
    pinched |= fabsf(scale) > .012f;
    rotated |= fabsf(turn) > .035f;
    rubber |= duel && (pinched || rotated);
}

void Scene::touch(const Touch& sample) {
    if (!gesture && sample.count > 0 && !sample.cancel) {
        bool inset = cities.week && sample.point.y >= camera.size.y - cities.week->bottomInset;
        gesture = Gesture{sample, reading(), bool(duel), inset};
        if (inset) gesture->target = "inset";
        if (!inset) flightPhase("cancel", sample.time);
    }
    if (gesture) gesture->add(sample, previous);
    handleTouch(sample);
    if (sample.cancel || sample.count == 0) finishGesture(sample.time, sample.cancel);
}

void Scene::flushTap(double now, bool force) {
    if (!pendingTap || (!force && now < pendingTap->until)) return;
    track("gesture", std::move(pendingTap->fields));
    pendingTap.reset();
}

void Scene::interruptGesture(double now) {
    flushTap(now, true);
    finishGesture(now, true);
}

void Scene::finishGesture(double time, bool cancelled) {
    if (!gesture) return;
    auto g = std::move(*gesture);
    gesture.reset();
    bool rotate = g.rotated && !g.exit && (!g.pinched || fabsf(g.turn) > fabsf(g.scale));
    bool pinch = g.pinched || g.exit || (g.fingers == 2 && !g.panned && !g.tilted);
    const char* kind = g.twice    ? "double_tap"
                       : g.single ? "tap"
                       : rotate   ? "rotate"
                       : pinch    ? "pinch"
                       : g.tilted ? "tilt"
                                  : "pan";
    bool released = !cancelled && !g.inset && !g.single && !g.twice && !g.exit;
    bool coast = released && (duel ? duel->coasting() : camera.coasting());
    // Coalesce only the tracker rows. Native selection remains synchronous.
    if (g.twice && pendingTap) {
        g.start = pendingTap->start;
        g.first.time = pendingTap->began;
        pendingTap.reset();
    } else
        flushTap(time, true);
    Json payload{{"kind", kind},
                 {"target", g.target},
                 {"duration_ms", milliseconds(time - g.first.time)},
                 {"fingers", g.fingers},
                 {"rubber_band", g.rubber},
                 {"cancelled", cancelled},
                 {"duel", g.duel},
                 {"pinch_exit", g.exit},
                 {"coast", coast},
                 {"panned", g.panned},
                 {"pinched", g.pinched || g.exit},
                 {"tilted", g.tilted},
                 {"rotated", g.rotated},
                 {"explored", g.explored},
                 {"limit_feedback", g.feedback},
                 {"radar_changed", g.radar}};
    if (!g.city.empty()) payload["city_id"] = g.city;
    g.start.append(payload, "start_");
    reading().append(payload, "end_");
    if (g.single && !g.duel && !cancelled && lastTap && lastTap->time + .34 > time) {
        pendingTap = PendingTap{lastTap->time + .34, g.first.time, g.start, std::move(payload)};
    } else
        track("gesture", std::move(payload));
}

void Scene::flight(const std::string& source, double now, int city) {
    flightPhase("cancel", now);
    trip = Trip{source, now, city};
    flightPhase("start", now);
    if (!camera.flying()) flightPhase("finish", now);
}
void Scene::flightPhase(const char* phase, double now) {
    if (!trip) return;
    Json payload{
        {"phase", phase}, {"source", trip->source}, {"duration_ms", milliseconds(now - trip->start)}};
    if (auto id = publicCity(trip->city); !id.empty()) payload["city_id"] = id;
    track("flight", std::move(payload));
    if (std::string_view(phase) != "start") trip.reset();
}

void Scene::duelPhase(const char* phase) {
    auto left = publicCity(duel->pair.left.id);
    auto right = publicCity(duel->pair.right.id);
    if (!left.empty() && !right.empty())
        track("duel", {{"phase", phase}, {"source", duelSource}, {"left_id", left}, {"right_id", right}});
}

int Scene::heat() const {
    if (!thermalAvailable) return -1;
    if (pacing.thermal <= 0) return 0;
    if (pacing.thermal <= 2) return 1;
    return pacing.thermal == 3 ? 2 : 3;
}

void Scene::reportRate(std::optional<Pacing::Change> change) {
    if (!change) return;
    track("rate_changed", {{"from_hz", change->from},
                           {"to_hz", change->to},
                           {"reason", change->reason},
                           {"thermal", heat()},
                           {"low_power", pacing.lowPower},
                           {"active", pacing.active()}});
}

void Scene::power(int status, bool saving, int maxHz, double now, bool resume) {
    thermalAvailable = status >= 0;
    pacing.power(status, saving, maxHz, now);
    weather.hot = status > 0;
    weather.critical = status >= 3;
    int thermal = heat();
    if (lastThermal && thermal != *lastThermal && *lastThermal >= 0 && thermal >= 0)
        track("thermal_changed", {{"from", *lastThermal}, {"to", thermal}});
    lastThermal = thermal;
    if (resume) pacing.wake(now);
    if (resume || pacing.active()) reportRate(pacing.request(true));
}

void Scene::committed(const SceneFrame& frame, float density) {
    if (engine) engine->stage.committed(events);
    updateQuality(density);
    visibleWeather(frame.air);
}

void Scene::updateQuality(float density) {
    const char* tier = density < 1.5f         ? "1x"
                       : density < 2.5f       ? "2x"
                       : scenery.level() == 2 ? "3x_scene2x"
                       : scenery.level() == 1 ? "3x_sky2x"
                                              : "3x";
    if (!lastMode.empty() && (lastQuality != tier || lastMode != quality)) {
        track("quality_changed", {{"mode", quality},
                                  {"from", lastQuality},
                                  {"to", tier},
                                  {"requested_hz", pacing.rate},
                                  {"thermal", heat()}});
    }
    lastQuality = tier;
    lastMode = quality;
}

void Scene::visibleWeather(const Air& air) {
    if (air.visible == shownWeather) return;
    static constexpr const char* effects[]{"rain", "snow", "lightning"};
    for (int i = 0; i < 3; ++i) {
        for (int index = 0; index < Cities::capacity; ++index) {
            if (!(air.visible[index] & ~shownWeather[index] & (1 << i))) continue;
            if (auto id = publicCity(index); !id.empty())
                track("weather_shown", {{"city_id", id}, {"effect", effects[i]}});
        }
    }
    shownWeather = air.visible;
}

void Scene::loadFailed(std::string_view source, std::string_view reason, double now, int count) {
    // The closed vocabulary also bounds the coalescer. URLs, transport
    // errors and tile addresses must never become properties or keys.
    using namespace std::literals;
    static constexpr std::array sources = {"tile_gibs"sv, "tile_eox"sv, "tile_local"sv, "clouds"sv,
                                           "goes"sv,      "radar"sv,    "wind"sv,       "lightning"sv};
    static constexpr std::array reasons = {"network"sv, "timeout"sv, "http"sv,   "rate_limit"sv,
                                           "invalid"sv, "decode"sv,  "upload"sv, "cache"sv};
    if (!attached || count <= 0 || std::find(sources.begin(), sources.end(), source) == sources.end() ||
        std::find(reasons.begin(), reasons.end(), reason) == reasons.end())
        return;
    flushLoads(now);
    if (failures.empty()) deadline = now + 10;
    auto [entry, fresh] = failures.try_emplace(std::make_pair(std::string(source), std::string(reason)), 0);
    if (fresh) {
        track("load_failed", {{"source", source}, {"reason", reason}, {"count", 1}});
        --count;
    }
    entry->second += count;
}

void Scene::flushLoads(double now) {
    if (failures.empty() || now < deadline) return;
    for (const auto& [key, count] : failures)
        if (count > 0)
            track("load_failed", {{"source", key.first}, {"reason", key.second}, {"count", count}});
    failures.clear();
    deadline = INFINITY;
}

void Scene::interrupted() {
    // Keep accumulated active time but never count the background gap.
    pacing.suspend();
    budget.last.reset();
    flushLoads(INFINITY);
}

// Vulkan timestamps belong to the submitted frame stored in the recycled
// command slot. Its rate can differ from this display callback's request.
void Scene::frameBudget(double now, bool submitted, double gpuMs, int sampledHz) {
    if (!submitted) pacing.missedSubmission();
    auto& b = budget;
    if (sampledHz > 0 && gpuMs > 0 && std::isfinite(gpuMs)) {
        ++b.samples;
        b.sum += gpuMs;
        b.over += gpuMs > 1000. / sampledHz;
    }
    if (!measuring() || pacing.rate <= 0 || !std::isfinite(now)) {
        b.last.reset();
        return;
    }
    if (b.last && now > *b.last) {
        double dt = std::min(10., now - *b.last);
        b.duration += dt;
        if (pacing.rate == b.rate) {
            b.peak = std::max(b.peak, dt * 1000.);
            b.missed += std::max(0, int(std::lround(dt * pacing.rate)) - 1);
        }
    }
    b.last = now;
    b.rate = pacing.rate;
    if (submitted)
        ++b.count;
    else
        ++b.missed;
    if (b.duration < 10 || now - b.prior < 10) return;
    auto rounded = [](double v) { return std::round(v * 1000.) / 1000.; };
    track("frame_budget", {{"duration_ms", milliseconds(b.duration)},
                           {"frames", b.count},
                           {"over_budget", b.over},
                           {"missed", b.missed},
                           {"requested_hz", b.rate},
                           {"gpu_ms", b.samples ? rounded(b.sum / b.samples) : 0.},
                           {"max_ms", rounded(b.peak)},
                           {"thermal", heat()}});
    b = {};
    b.prior = now;
    b.last = now;
    b.rate = pacing.rate;
}
} // namespace earth
