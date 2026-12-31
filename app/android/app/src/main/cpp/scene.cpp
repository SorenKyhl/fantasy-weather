#include "scene.hpp"

namespace earth {
static bool allowed(const std::string& name) {
    return defaults.contains(name) || name == "cityBars" || name == "wind";
}
Scene::Scene(const Json& draft, const Json& spec, double now) : start(now) {
    cities.catalog = append({}, draft);
    if (!spec.empty()) {
        mode = spec.value("mode", "capture");
        quality = spec.value("quality", "full");
        if (spec.contains("pose")) {
            auto& p = spec.at("pose");
            initial = Pose(p.at(0), p.at(1), p.at(2));
        }
        if (spec.contains("utc")) fixedUTC = spec.at("utc").get<double>();
        if (spec.contains("seconds") && !spec.value("realTime", false)) frame = number(spec.at("seconds"));
        flags.erase("network");
        for (auto& key : spec.value("enable", Flags{}))
            if (allowed(key)) flags.insert(key);
        for (auto& key : spec.value("disable", Flags{}))
            flags.erase(key);
        if (mode == "bars") flags.insert("cityBars");
    }
    camera = Camera(initial, now);
    scenery = Scenery(quality == "efficient", initial.zoom);
    pacing.wake(now);
    nearRadar = initial.nearRadar(false);
    configure();
}

void Scene::resize(V2 size, double time) {
    if (length2(camera.size - size) == 0) return;
    camera.size = size;
    navigation.layout(camera);
    camera.delayRotation(time);
    dirty = true;
}

void Scene::configure() {
    camera.tilt = on("tilt");
    camera.reduced = reduced;
    camera.inertia = on("inertia");
    camera.flights = on("flight");
    camera.elasticity = on("elastic");
    camera.rotation = !duel && on("rotation") && cities.selected < 0 && mode != "capture" && !frame &&
                      length2(camera.targetOffset) == 0;
}

void Scene::select(int id) {
    if (cities.selected == id) return;
    cities.selected = id;
    focused = false;
    if (id >= 0) feedback(.65f);
    emit("city", cities.selection());
}
void Scene::setBars(Metric metric, const std::string& period, double now, bool animate) {
    dirty = true;
    if (!cities.week) camera.delayRotation(now);
    cities.update(on("cityBars"), metric, period, now, !animate || reduced || frame || mode == "capture");
}
Json Scene::attach(const Json& args, double now) {
    if (!attached && args.contains("extraCities"))
        cities.catalog = append(cities.catalog, args.at("extraCities"));
    cities.sample = args.contains("sample") ? args.at("sample") : args;
    attached = true;
    setBars(rain, "week", now);
    if (mode == "bars") {
        camera.fly(initial, now, .72f);
        probe.emplace(false, initial, now, true);
    }
    return {{"mode", mode},
            {"nearRadar", nearRadar},
            {"weatherFixture", false},
            {"quality", quality},
            {"rosters", cities.rosters()},
            {"metric", metrics[cities.metric]},
            {"period", cities.period},
            {"effects", flags}};
}

Json Scene::command(const std::string& name, const Json& args, double now, double utc, Data data) {
    configure();
    try {
        // Background map and station arrivals, readbacks and repeated sheet
        // messages do not extend the input clock.
        if (name == "quality" || name == "effects" || name == "bars" || name == "focusPair" ||
            name == "clearFocus" || name == "skyline" || name == "offset" || name == "light" ||
            name == "pose" || name == "back" || name == "home" || name == "focus") {
            pacing.wake(now);
            reportRate(pacing.request(true));
        }
        if (name == "attach") return attach(args, now);
        if (name == "measure" || name == "cancelMeasure") {
            if (probe && !probe->manual && camera.held) camera.end(now, true);
            probe.reset();
            if (name == "measure") {
                select(-1);
                bool manual = args == "touch";
                if (!manual) camera.fly(initial, now, .72f);
                probe.emplace(manual, initial, now);
            }
        } else if (name == "cast") {
            if (!engine || !attached) {
                track("cast", {{"action", "unknown"}, {"model", "unknown"}, {"phase", "reject"}});
                throw Error("cast", "Invalid cast command or inactive slot");
            }
            engine->stage.apply(args, now, reduced, &events);
            pacing.wake(now);
            reportRate(pacing.request(true));
            const auto& action = args.at("action");
            if (action == "place" || action == "clear" || action == "preview" || action == "previewGauge")
                dirty = true;
        } else if (name == "quality") {
            if (args == "automatic" || args == "full" || args == "efficient")
                quality = args.get_ref<const std::string&>();
        } else if (name == "effects" && args.is_array()) {
            Flags next;
            for (auto& key : args)
                if (key.is_string() && allowed(key)) next.insert(key);
            if (on("cities") != next.contains("cities") || on("tilt") != next.contains("tilt")) {
                camera.delayRotation(now);
                dirty = true;
            }
            flags = std::move(next);
            if (!on("cities") && !on("cityBars")) select(-1);
            configure();
            if (cities.enabled != on("cityBars")) {
                setBars(cities.metric, cities.period, now);
                if (cities.enabled && cities.selected < 0 && camera.pose().zoom < 1.4f) {
                    camera.fly(Cities::orbit, now, 1);
                    flight("bars", now);
                }
            }
        } else if (name == "focusPair") {
            validate(attached);
            focusPair(Pair(args, cities.catalog), now);
        } else if (name == "clearFocus") {
            clearFocus(now);
        } else if (name == "stations") {
            weather.stations(args);
        } else if (name == "weatherReplay") {
            weather.replay = args == true;
            pacing.wake(now);
        } else if (name == "map") {
            if (!engine || !args.contains("layer")) throw Error("map", "Missing map");
            auto layer = args.at("layer").get<std::string>();
            double observed = args.value("observed", -INFINITY * 1.);
            engine->map(layer, data);
            if (layer == "wind") weather.winds(cities.catalog, data, observed);
            if (layer == "lightning") weather.detections(cities.catalog, engine->recent, observed);
        } else if (name == "setBarValues") {
            validate(attached);
            Week week(cities.catalog, args);
            if (!cities.week && quality == "automatic") scenery = Scenery(true, camera.pose().zoom);
            cities.week = std::move(week);
            if (cities.week->rows.empty())
                flags.erase("cityBars");
            else
                flags.insert("cityBars");
            if (cities.selected >= 0 && !cities.week->rows.contains(cities.selected)) select(-1);
            setBars(cities.metric, "week", now, cities.week->animate);
            reportRate(pacing.request(true));
        } else if (name == "bars") {
            if (args.contains("metric") && args.contains("period") &&
                (args.at("period") == "week" || args.at("period") == "season")) {
                for (int i = 0; i < 3; ++i)
                    if (args.at("metric") == metrics[i]) setBars(Metric(i), args.at("period"), now);
            }
        } else if (name == "rosters")
            return cities.rosters();
        else if (name == "sheetActive") {
            bool active = args == true;
            if (sheetActive != active) {
                sheetActive = active;
                track("sheet_active", {{"active", active}});
            }
        } else if (name == "offset") {
            if (args.is_array() && args.size() == 2) {
                navigation.sheet = V2{number(args[0]), number(args[1])};
                navigation.layout(camera);
                dirty = true;
            }
        } else if (name == "clean" || name == "clear") {
            if (name == "clean") {
                clean = true;
                dirty = true;
            }
            select(-1);
        } else if (name == "focus") {
            if (args.is_number_integer() && args >= 0 && args < int(cities.catalog.size()) &&
                cities.active(args.get<int>())) {
                int id = args;
                select(id);
                focused = true;
                Pose target = cities.catalog[id].target;
                if (cities.enabled) target.zoom = 5.8f;
                navigation.focus(camera, target, now);
                flight("focus", now, id);
                dirty = true;
            }
        } else if (name == "pose" || name == "back" || name == "home" || name == "skyline" ||
                   name == "light") {
            if (name == "pose" && args != "home") throw Error("pose", "Unknown pose");
            select(-1);
            if (name == "back" && !navigation.saved) return nullptr;
            if (name == "back")
                navigation.back(camera, now);
            else if (name == "pose")
                navigation.home(camera, now);
            else if (name == "home")
                navigation.home(camera, now, cities.enabled ? Cities::orbit : initial);
            else if (name == "skyline")
                navigation.home(camera, now, Cities::skyline, 1.7f);
            else {
                auto sun = sunDirection(fixedUTC.value_or(utc));
                float angle = args == "night" ? pi : args == "dusk" ? 1.30f : 0;
                navigation.home(camera, now, Pose(23, wrapped(atan2f(sun.x, sun.z) + angle) / rad));
            }
            flight(name, now);
            dirty = true;
        } else
            throw Error("unimplemented", "Unknown earth method");
    } catch (const GraphicsLoss&) {
        throw;
    } catch (const Error&) {
        throw;
    } catch (const std::exception&) {
        if (name == "focusPair") throw Error("pair", "Invalid pair or viewport");
        if (name == "setBarValues") throw Error("bar_values", "Invalid city or weekly reading");
        if (name == "attach") throw Error("catalog", "Invalid city catalog");
        throw Error(name, "Malformed earth argument");
    }
    return nullptr;
}

void Scene::focusPair(const Pair& pair, double time) {
    auto from = previousView.value_or(DuelFrame{Viewpoint(camera.projection()), visible});
    interruptGesture(time);
    flightPhase("cancel", time);
    duelSource = duel ? "replace" : "button";
    if (duel && !duel->returning) duelPhase("exit");
    if (!duel) camera.park(time);
    cancelTouch();
    duel.emplace(pair, ++nextKey, cities.catalog, camera.size, from, velocity, reduced || !on("flight"));
    duelPhase("enter");
    if (pair.labels) emit("_ink", Json::array({nextKey, pair.words(cities.catalog)}));
    dirty = true;
    if (pair.animate) feedback(.52f);
}
void Scene::clearFocus(double time, const char* source) {
    if (!duel || duel->returning) return;
    if (std::string_view(source) != "pinch") interruptGesture(time);
    duelSource = source;
    duelPhase("exit");
    auto pair = duel->pair;
    auto base = camera.projection();
    DuelFrame saved{Viewpoint(base), cities.draw(base, camera.pose().zoom, time, true)};
    cancelTouch();
    duel.emplace(pair, ++nextKey, cities.catalog, camera.size, previousView.value_or(saved), velocity,
                 reduced || !on("flight"), saved);
    dirty = true;
}

void Scene::cancelTouch() {
    previous.reset();
    tap.reset();
    lastTap.reset();
    ignoring = false;
}
void Scene::pause(double now) {
    interruptGesture(now);
    interrupted();
    if (sheetActive) track("sheet_active", {{"active", false}});
    sheetActive = false;
    probe.reset();
    if (duel) duel->touch(Touch{.time = now, .cancel = true}, previous);
    velocity = {};
    camera.end(now, true);
    cancelTouch();
}
void Scene::handleTouch(const Touch& sample) {
    configure();
    pacing.wake(sample.time);
    if (sample.count > 0 && !sample.cancel && (!previous || sample.count > previous->count))
        reportRate(pacing.request(true));
    if (!previous && sample.count > 0 && cities.week &&
        sample.point.y >= camera.size.y - cities.week->bottomInset)
        ignoring = true;
    if (ignoring) {
        if (sample.cancel || sample.count == 0) ignoring = false;
        return;
    }
    if (probe) {
        if (!probe->manual) {
            probe.reset();
            emit("_report");
        } else if (sample.moved)
            probe->move(sample.time);
    }
    if (duel) {
        bool dismiss = duel->touch(sample, previous);
        if (gesture) {
            gesture->rubber |= duel->resisted();
            if (sample.count == 0 && !sample.cancel && previous && gesture->fingers == 1 &&
                !gesture->tilted && length2(gesture->translation) <= 49 &&
                sample.time - gesture->first.time < .36) {
                gesture->single = true;
                hit(previous->point, false);
            }
        }
        if (sample.count > 0 && !sample.cancel)
            previous = sample;
        else
            previous.reset();
        if (dismiss) {
            feedback(.48f);
            if (gesture) gesture->exit = gesture->rubber = true;
            clearFocus(sample.time, "pinch");
            // The duel owns this entire gesture. With an instant return
            // (or a long hold) trailing MOVE events can arrive on the
            // restored globe before either pointer has lifted.
            ignoring = true;
        }
        return;
    }
    if (sample.cancel) {
        camera.end(sample.time, true);
        cancelTouch();
        return;
    }
    if (!previous) {
        if (sample.count > 0) {
            camera.begin(sample.time);
            if (sample.count == 2) camera.beginPinch(sample.time);
            previous = sample;
            if (sample.count == 1) tap = sample;
        }
        return;
    }
    auto old = *previous;
    if (old.count == 2 && sample.count != 2)
        camera.endPinch(sample.time);
    else if (old.count != 2 && sample.count == 2)
        camera.beginPinch(sample.time);
    if (sample.count == 0) {
        camera.end(sample.time);
        if (tap && sample.time - tap->time < .36) {
            if (lastTap && sample.time - lastTap->time < .34 && length(old.point - lastTap->point) < 28) {
                if (gesture) gesture->twice = true;
                hit(old.point, false);
                if (camera.projection().hit(old.point)) {
                    camera.doubleTap(old.point, sample.time);
                    flight("double_tap", sample.time);
                }
                dirty = true;
                lastTap.reset();
            } else {
                if (gesture) gesture->single = true;
                if (clean) {
                    if (gesture) gesture->target = "controls";
                    clean = false;
                    dirty = true;
                    emit("showControls");
                } else
                    hit(old.point, true);
                lastTap = old;
            }
        }
        previous.reset();
        tap.reset();
        return;
    }
    if (sample.count != 1 || (tap && length(sample.point - tap->point) > 7)) {
        tap.reset();
        lastTap.reset();
    }
    if (old.count == sample.count && sample.moved) {
        if (focused) {
            focused = false;
            if (gesture) gesture->explored = true;
            emit("explore");
        }
        camera.pan(old.point, sample.point, sample.time);
        if (sample.count == 2 && old.span > 3 && sample.span > 3)
            camera.pinch(sample.span / old.span, sample.point, sample.time);
        if (gesture) gesture->rubber |= camera.resisted();
    }
    previous = sample;
}

SceneFrame Scene::step(double now, double utc, bool memoryPressure) {
    configure();
    flushLoads(now);
    if (probe && now >= probe->start + Probe::duration) {
        emit("_report", probe->result());
        probe.reset();
    }
    if (probe && probe->barRoute) {
        if (auto cue = probe->stepBars(camera, now)) {
            const auto [metric, period] = *cue;
            if (cities.metric != metric || cities.period != period) {
                setBars(metric, period, now);
                emit("bars", {{"metric", metrics[metric]}, {"period", period}});
            }
        }
    } else if (probe)
        probe->step(camera, now);
    camera.step(now);
    if (trip && !camera.flying()) flightPhase("finish", now);
    flushTap(now);
    if (camera.takeFeedback() && on("haptics")) {
        if (gesture) gesture->feedback = true;
        feedback(.5f);
    }
    auto p = camera.pose();
    if (p.nearRadar(nearRadar) != nearRadar) {
        nearRadar = !nearRadar;
        if (gesture) gesture->radar = true;
        emit("nearRadar", nearRadar);
    }
    SceneFrame out;
    out.pose = p;
    out.view = camera.projection();
    out.time = now;
    out.utc = fixedUTC.value_or(utc);
    out.seconds = frame.value_or(float(now - start));
    out.flags = flags;
    out.reduced = reduced;
    out.hot = weather.critical;
    if (reduced)
        for (auto key : {"drift", "lightning", "wind"})
            out.flags.erase(key);
    out.clean = clean || mode == "capture";
    auto list = (!duel || duel->returning) ? cities.draw(out.view, p.zoom, now, reduced) : Bars{};
    DuelFrame current;
    if (duel) {
        duel->reduced = reduced || !on("flight");
        current = duel->step(now, cities.catalog, out.view, list);
        out.pose = current.pose.ground();
        out.view = current.pose.projection(camera.size);
        out.comparison = 1 - current.dots;
        out.arc = current.arc;
        out.labels = current.labels;
        out.segment = current.segment;
        out.dissolve = current.dissolve;
        if (auto message = duel->event(cities.catalog)) {
            emit("pair", *message);
            duelPhase(duel->returning ? "cleared" : "settled");
            if (duel->returning) {
                duel.reset();
                previous.reset();
                camera.delayRotation(now);
            }
        }
    } else {
        current.pose = Viewpoint(out.view);
        current.bars = std::move(list);
    }
    if (previousView && cities.lastFrame && (duel || camera.labelsMoving()))
        velocity = Velocity(previousView->pose, current.pose, now - *cities.lastFrame);
    else
        velocity = {};
    cities.lastFrame = now;
    out.lighting = pacing.lighting(scenery, now, quality, cities.week.has_value(), p.zoom, out.pose.zoom,
                                   camera.moving(), duel.has_value(), duel && duel->animating);
    visible = current.bars;
    bool markers = on("cities") && !out.clean;
    dots = markers ? cities.markers(out.view, visible, now, reduced, current.dots) : std::vector<Marker>{};
    out.markers = dots;
    for (auto& bar : visible)
        out.towers.push_back(bar.model);
    bool ready = (duel ? duel->settled : cities.settled(now, reduced)) && !camera.moving() && !sheetActive;
    weather.pressure = memoryPressure || pacing.pressure();
    out.air = weather.update(cities, visible, out.view, out.pose.zoom, ready, now, out.seconds, utc,
                             frame.has_value(), on("cityWeather") && (!duel || current.weather), reduced,
                             on("wind"), current.weather);
    bool motion = camera.moving() || (duel ? duel->animating : !cities.settled(now, reduced)) ||
                  out.lighting.fading || out.air.active || (engine && engine->stage.moving);
    reportRate(pacing.update(now, motion || (probe && !probe->manual), sheetActive && !motion));
    previousView = std::move(current);
    if (out.air.feedback) feedback(.62f);
    if (attached && mode != "capture") {
        bool settled = cities.settled(now, reduced);
        if (duel || camera.labelsMoving() || (cities.week && !settled)) {
            if (!anchorMotion) emit("moving");
            dirty = anchorMotion = true;
        } else if (dirty && settled) {
            auto rows = engine ? engine->stage.reservedLabelRows(out.view) : std::vector<V2>{};
            emit("anchors", cities.anchors(out.view, visible, markers, rows));
            dirty = anchorMotion = false;
        }
    }
    return out;
}
} // namespace earth
