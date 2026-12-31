#pragma once
#include "geometry.hpp"

namespace earth {
struct Limits {
    double lo, hi;
    bool contains(double x) const { return x >= lo && x <= hi; }
    double clamp(double x) const { return std::clamp(x, lo, hi); }
    double resist(double x, double k) const {
        double edge = clamp(x);
        return edge + atan((x - edge) * k) / k;
    }
};

/// Position and derivative use the same coordinate system, including
/// logarithmic magnification. All time values are monotonic seconds.
struct Axis {
    double position, velocity = 0, goal;
    explicit Axis(double value = 0) : position(value), goal(value), sampled(value) {}
    bool hasInput() const { return sampled != goal; }
    void grab(double omega = 94);
    void translate(double delta);
    void aim(double destination, double interval);
    void follow(double dt, double omega);
    void settle(double target, double dt, double omega);
    void release(double drag, double spring = 10.5);
    void releaseLens();
    bool coast(double dt, std::optional<Limits> range = {});
    Axis flight(double end, double elapsed, double duration) const;

  private:
    double sampled, timeLeft = 0, drag = 5, spring = 10.5, restOffset = 0;
    bool fresh = false;
    void track(double next, double dt, double omega);
    void returnLens(double edge, double dt);
    void free(double dt);
};

struct Touch {
    V2 point{};
    float span = 0;
    double time = 0;
    int count = 0;
    float angle = 0;
    bool cancel = false, moved = false;
};

class Camera {
  public:
    static constexpr float minZoom = .87f, maxZoom = 100, poleLimit = 85 * rad;
    inline static const Limits zoomRange{log(double(minZoom)), log(double(maxZoom))};
    static constexpr Limits latitudes{-double(poleLimit), double(poleLimit)};
    Axis yaw, north, lens, pitch{1}, framing, shiftX, shiftY;
    bool held = false, pinching = false, matchup = false;
    bool tilt = true, rotation = true, inertia = true, flights = true, elasticity = true, reduced = false;
    V2 targetOffset{}, size{402, 874};
    Camera(Pose p = {}, double time = 0)
        : yaw(p.longitude), north(p.latitude), lens(log(double(p.zoom))), lastTouch(time),
          rawLog(lens.position) {}
    Pose pose() const;
    V2 velocity() const;
    V2 offset() const { return V2{float(shiftX.position), float(shiftY.position)}; }
    Projection projection(Pose p) const {
        return Projection(p, size, offset(), float(pitch.position), framing.position);
    }
    Projection projection() const { return projection(pose()); }
    bool moving() const;
    bool flying() const { return path.has_value(); }
    bool resisted() const {
        return !latitudes.contains(north.goal) ||
               (elasticity && (!zoomRange.contains(lens.goal) || !zoomRange.contains(lens.position)));
    }
    bool coasting() const {
        return !held && !flying() && inertia && !reduced &&
               (fabs(lens.velocity) + fabs(yaw.velocity) + fabs(north.velocity) > .0002 || yaw.hasInput() ||
                north.hasInput() || lens.hasInput());
    }
    double tiltDegrees() const {
        double z = exp(lens.position), a = Projection::degrees(z);
        return (a + framing.position * (Projection::degrees(z, true) - a)) * pitch.position;
    }
    bool labelsMoving() const { return moving() || idleRate != 0; }
    void delayRotation(double time);
    void park(double time);
    void begin(double time);
    void beginPinch(double time);
    void pan(V2 start, V2 end, double time);
    void pinch(float ratio, V2 point, double time);
    void endPinch(double time);
    void end(double time, bool cancelled = false);
    bool takeFeedback();
    void fly(Pose target, double time, float duration = .86f);
    void doubleTap(V2 point, double time);
    void step(double time);

  private:
    struct Flight {
        Axis yaw, north, lens;
        double longitude, latitude, magnification, start, duration;
    };
    std::optional<Flight> path;
    std::optional<double> previous;
    double lastTouch, rawLog, lastPan = 0, lastPinch = 0;
    std::optional<V2> focus;
    D2 anchorRate{};
    double idleRate = 0;
    bool trackingLens = false, armed = false, pendingFeedback = false;
    void carryRotation();
    V2 correction(V3 anchor, V2 point, V2 fallback, float bound) const;
};

struct Navigation {
    static inline const Pose matchup{36, -97.45f, 1.92f};
    V2 sheet{};
    bool low = false;
    std::optional<std::pair<Pose, bool>> saved;
    static V2 homeOffset(V2 size);
    void layout(Camera& c) const { c.targetOffset = sheet + (low ? homeOffset(c.size) : V2{}); }
    void home(Camera& c, double time, std::optional<Pose> preset = {}, float duration = .86f);
    void focus(Camera& c, Pose target, double time);
    void back(Camera& c, double time);
};
} // namespace earth
