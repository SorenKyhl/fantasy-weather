#pragma once
#include "geometry.hpp"
#include <string_view>

namespace earth {
struct Lighting {
    float sky = 0, ground = 0, viewport = 1;
    bool shared = false, compact = false, fading = false;
};

// See FramePacing.swift. Reserve the 2x terrain grid for the Flutter week,
// keep the limb native and change the light budget before reducing refresh.
class Scenery {
    struct Fade {
        float from, target, value;
        double start = -INFINITY;
        explicit Fade(bool reduced) : from(reduced), target(from), value(from) {}
        void update(bool reduced, double time, double duration) {
            double elapsed = (time - start) / duration;
            value = elapsed >= 1 ? target : mix(from, target, ramp(0, 1, float(elapsed)));
            if (target == reduced) return;
            start = time;
            from = value;
            target = reduced;
        }
    };
    Fade sky, ground;
    bool distant, warm = false, lower = false, compact = false;
    double nominal = INFINITY, ready = INFINITY, restore = -INFINITY, last = INFINITY;
    float motion = 0;

  public:
    Scenery(bool efficient = false, float zoom = 1)
        : sky(efficient), ground(efficient && zoom <= 7), distant(zoom <= 7) {}
    int level() const { return ground.target ? 2 : sky.target ? 1 : 0; }
    Lighting update(double time, int thermal, std::string_view quality, bool pressure, bool week, float lens,
                    float zoom, bool moving, bool duel, bool animating) {
        bool shared = week && quality == "automatic";
        bool efficient = shared || quality == "efficient";
        if (!shared || !moving) compact = shared && (compact ? lens < 7 : lens <= 6.4f);
        if (thermal > 0 || pressure) {
            warm = true;
            nominal = INFINITY;
        } else if (warm) {
            nominal = std::min(nominal, time);
            if (time - nominal >= 45) warm = false;
        }
        bool reduce = efficient || (quality == "automatic" && warm);
        sky.update(reduce || ground.value > 0, time, .36);
        if (reduce && sky.value == 1 && sky.target == 1) {
            ready = thermal == 0 ? INFINITY : std::min(ready, time);
            if (efficient || thermal >= 3 || time - ready >= 1 || pressure) lower = true;
        } else {
            ready = INFINITY;
            lower = false;
        }
        if (zoom >= 7) distant = false;
        if (zoom <= 6.4f) distant = true;
        ground.update(lower && distant, time, .30);
        float dt = clamp(float(time - last), 0, 1.f / 30);
        last = time;
        if (shared) {
            if (moving || animating) restore = time + .065;
            motion = clamp(motion + (time < restore ? 1 / .048f : -1 / .32f) * dt);
        } else {
            restore = -INFINITY;
            motion = 0;
        }
        return {sky.value,
                std::min(ground.value, 1 - ramp(7, 11, zoom)),
                1 - .375f * ramp(0, 1, motion) * (1 - ramp(5.9f, 6.4f, duel ? 1 : zoom)),
                shared,
                compact,
                sky.value != sky.target || ground.value != ground.target};
    }
};

class Pacing {
    // The cost collector lives on the render thread. Keep exactly eight
    // homogeneous GPU completions, separate from the display policy.
    int samples = 0, lastRate = 0, warming = 8, slow = 0, over = 0, healthy = 0;
    double total = 0, lastMotion = -INFINITY, recent = 0, retry = -INFINITY, delay = 4;
    std::optional<double> lastHealthy;
    bool boost = true, awake = false;
    bool eligible() const { return thermal == 0 && !lowPower; }
    void clearHeadroom() {
        healthy = 0;
        lastHealthy.reset();
    }
    void resetWorkload() {
        recent = 0;
        warming = 8;
        slow = over = 0;
        clearHeadroom();
    }
    int target() const {
        if (thermal >= 4) return awake ? 30 : 15;
        if (thermal >= 3) return awake ? 60 : 15;
        if (!awake) return lowPower ? 20 : 30;
        return maximum >= 120 && boost && eligible() ? 120 : 60;
    }

  public:
    struct Change {
        int from, to;
        const char* reason;
    };
    int rate = 60, thermal = 0, maximum = 60;
    bool lowPower = false;
    bool pressure() const { return over >= 3; }
    bool active() const { return awake; }
    void wake(double now) { lastMotion = now; }
    void suspend() {
        awake = false;
        clearHeadroom();
    }
    void power(int status, bool saving, int maxHz, double now) {
        bool wasEligible = eligible();
        thermal = std::max(0, status);
        lowPower = saving;
        maximum = maxHz;
        if (eligible() == wasEligible) return;
        boost = false;
        resetWorkload();
        // Neither an input edge nor cheaper lighting waives the cooldown.
        if (eligible()) retry = std::max(retry, now + 30.);
    }
    Lighting lighting(Scenery& scenery, double now, std::string_view mode, bool week, float lens, float zoom,
                      bool moving, bool duel, bool animating) {
        int before = scenery.level();
        auto light =
            scenery.update(now, thermal, mode, pressure(), week, lens, zoom, moving, duel, animating);
        if (scenery.level() != before) resetWorkload();
        return light;
    }
    void missedSubmission() {
        if (!boost) clearHeadroom();
    }
    void observe(double ms, double time, int submittedHz) {
        if (!(ms > 0 && std::isfinite(ms))) return;
        if (lastRate != submittedHz) {
            total = samples = 0;
            lastRate = submittedHz;
        }
        if (submittedHz < 60) return;
        total += ms;
        if (++samples < 8) return;
        ms = total / samples;
        total = samples = 0;
        if (rate != submittedHz || !eligible()) return;
        if (!std::isfinite(time) || !std::isfinite(ms)) {
            clearHeadroom();
            return;
        }
        if (!boost) {
            if (submittedHz != 60) return;
            if (ms > 7.5) {
                clearHeadroom();
                return;
            }
            if (lastHealthy && (time <= *lastHealthy || time - *lastHealthy > .30)) clearHeadroom();
            lastHealthy = time;
            healthy = std::min(12, healthy + 1);
            if (time >= retry && healthy == 12) {
                boost = true;
                retry = -INFINITY;
                resetWorkload();
            }
            return;
        }
        if (submittedHz != 120) return;
        if (warming > 0) {
            --warming;
            return;
        }
        recent = recent ? recent * .7 + ms * .3 : ms;
        over = recent > 7.6 && ms > 7.6 ? std::min(3, over + 1) : 0;
        healthy = ms <= 8.33 ? std::min(30, healthy + 1) : 0;
        if (healthy == 30) delay = 4;
        slow = ms > 9.6 ? slow + 1 : std::max(0, slow - 2);
        if (slow >= 16) {
            boost = false;
            clearHeadroom();
            retry = time + delay;
            delay = std::min(60., delay * 3);
        }
    }
    std::optional<Change> request(bool interacting) {
        bool previous = awake;
        if (interacting && !previous) resetWorkload();
        awake = interacting;
        int old = rate;
        rate = target();
        if (old == rate) return {};
        const char* reason = !awake                  ? "idle"
                             : thermal > 0           ? "thermal"
                             : lowPower              ? "low_power"
                             : maximum < 120         ? "display"
                             : rate == 60            ? (previous ? "gpu_pressure" : "recovery")
                             : previous && old == 60 ? "headroom"
                                                     : "active";
        return Change{old, rate, reason};
    }
    std::optional<Change> update(double now, bool motion, bool sheetOnly) {
        if (motion) wake(now);
        return request(now - lastMotion < .8 && !sheetOnly);
    }
};
} // namespace earth
