#pragma once
#include "camera.hpp"
#include "cities.hpp"
#include "probe.hpp"
#include "renderer.hpp"

namespace earth {
/// One instance per platform view. Input, display ticks and method calls
/// share an ordered queue. Positions stay in logical points until draw().
class Scene {
  public:
    Scene(const Json& draft, const Json& spec, double now);
    void resize(V2 size, double time);
    Json command(const std::string& name, const Json& args, double now, double utc, Data data = {});
    void touch(const Touch& point);
    void pause(double now);
    void committed() { engine->stage.committed(events); }
    SceneFrame step(double now, double utc);
    Json takeEvents() { return std::exchange(events, Json::array()); }
    Json faultContext() const {
        return {{"roster_size", cities.week ? int(cities.week->rows.size()) : -1},
                {"bars", visible.size()},
                {"foreground_cast", engine && engine->stage.hasForeground()},
                {"motion", camera.moving()}};
    }
    void requestAnchors() { dirty = true; }
    bool attached = false, sheetActive = false, reduced = false;
    Camera camera;
    Navigation navigation;
    Cities cities;
    Weather weather;
    Pacing pacing;
    Scenery scenery;
    std::optional<Duel> duel;
    std::optional<Probe> probe;
    Flags flags = defaults;
    std::string quality = "automatic", mode;
    bool on(std::string_view flag) const { return flags.contains(flag); }
    Renderer* engine = nullptr;
    bool moving() const {
        return (duel && duel->animating) || camera.labelsMoving() ||
               !cities.settled(cities.lastFrame.value_or(start), reduced);
    }

  private:
    double start;
    std::optional<double> fixedUTC;
    std::optional<float> frame;
    Pose initial;
    bool nearRadar = false, focused = false, clean = false, dirty = true, anchorMotion = false,
         ignoring = false;
    std::optional<Touch> previous, tap, lastTap;
    int nextKey = 0;
    Velocity velocity;
    std::optional<DuelFrame> previousView;
    void focusPair(const Pair& pair, double time);
    void clearFocus(double time);
    Bars visible;
    std::vector<Marker> dots;
    Json events = Json::array();
    void emit(const char* name, const Json& value = nullptr) { events.push_back(Json::array({name, value})); }
    void feedback(float strength) {
        if (on("haptics")) emit("_haptic", strength);
    }
    void configure();
    void select(int id);
    void setBars(Metric metric, const std::string& period, double now, bool animate = true);
    void choose(V2 point);
    void cancelTouch();
    Json attach(const Json& args, double now);
};
} // namespace earth
