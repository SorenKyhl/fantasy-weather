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
    void power(int status, bool saving, int maxHz, double now, bool resume = false);
    bool measuring() const { return attached && (pacing.active() || sheetActive); }
    void frameBudget(double now, bool submitted, double gpuMs, int sampledHz);
    void committed(const SceneFrame& frame, float density);
    void loadFailed(std::string_view source, std::string_view reason, double now, int count = 1);
    void interrupted();
    bool thermalAvailable = true;
    SceneFrame step(double now, double utc, bool memoryPressure = false);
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
    void clearFocus(double time, const char* source = "button");
    Bars visible;
    std::vector<Marker> dots;
    Json events = Json::array();
    // Only closed event names and public catalog identifiers cross the channel.
    void track(const char* event, Json properties);
    std::string publicCity(int index) const;
    struct Reading {
        Pose pose;
        double tilt, bearing;
        void append(Json& fields, const std::string& prefix) const;
    };
    struct Gesture {
        Touch first;
        Reading start;
        bool duel, inset;
        int fingers = 1;
        V2 translation{};
        float scale = 0, turn = 0;
        bool panned = false, pinched = false, rotated = false, tilted = false, rubber = false, exit = false,
             single = false, twice = false, explored = false, feedback = false, radar = false;
        const char* target = "empty";
        std::string city{};
        void add(const Touch& current, const std::optional<Touch>& previous);
    };
    struct PendingTap {
        double until, began;
        Reading start;
        Json fields;
    };
    std::optional<Gesture> gesture;
    std::optional<PendingTap> pendingTap;
    void handleTouch(const Touch& sample);
    Reading reading() const;
    void flushTap(double now, bool force = false);
    void interruptGesture(double now);
    void finishGesture(double time, bool cancelled);
    struct Trip {
        std::string source;
        double start;
        int city;
    };
    std::optional<Trip> trip;
    void flight(const std::string& source, double now, int city = -1);
    void flightPhase(const char* phase, double now);
    const char* duelSource = "button";
    void duelPhase(const char* phase);
    void visibleWeather(const Air& air);
    void updateQuality(float density);
    std::array<unsigned char, Cities::capacity> shownWeather{};
    std::optional<int> lastThermal;
    void reportRate(std::optional<Pacing::Change> change);
    std::string lastQuality, lastMode;
    std::map<std::pair<std::string, std::string>, int> failures;
    double deadline = INFINITY;
    void flushLoads(double now);
    int heat() const;
    struct Window {
        std::optional<double> last;
        double duration = 0, prior = -INFINITY, sum = 0, peak = 0;
        int rate = 0;
        int count = 0, samples = 0, over = 0, missed = 0;
    } budget;
    void emit(const char* name, const Json& value = nullptr) { events.push_back(Json::array({name, value})); }
    void feedback(float strength) {
        if (on("haptics")) emit("_haptic", strength);
    }
    void configure();
    void select(int id);
    void setBars(Metric metric, const std::string& period, double now, bool animate = true);
    void hit(V2 point, bool choose);
    void cancelTouch();
    Json attach(const Json& args, double now);
};
} // namespace earth
