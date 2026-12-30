#include "camera.hpp"
#include <utility>

namespace earth {
void Axis::grab(double omega) {
    goal = sampled = position + velocity / omega;
    timeLeft = 0;
    fresh = false;
}
void Axis::translate(double delta) {
    position += delta;
    sampled += delta;
    goal += delta;
}
void Axis::aim(double destination, double interval) {
    goal = destination;
    timeLeft = interval <= .16 ? std::max(0., interval) : 0;
    fresh = true;
}

// Analytic critically damped response to a linearly moving target.
void Axis::track(double next, double dt, double omega) {
    if (dt <= 0) return;
    double speed = (next - sampled) / dt;
    double offset = position - sampled + speed / omega;
    double b = velocity - speed + omega * offset;
    double decay = exp(-omega * dt);
    position = next - speed / omega + (offset + b * dt) * decay;
    velocity = speed + (velocity - speed - omega * b * dt) * decay;
    sampled = next;
}
void Axis::follow(double dt, double omega) {
    fresh = false;
    if (timeLeft > dt * 1.12) {
        track(sampled + (goal - sampled) * dt / timeLeft, dt, omega);
        timeLeft -= dt;
    } else {
        track(goal, dt, omega);
        timeLeft = 0;
    }
}
void Axis::settle(double target, double dt, double omega) {
    double error = position - target, b = velocity + omega * error, decay = exp(-omega * dt);
    position = target + (error + b * dt) * decay;
    velocity = (velocity - omega * b * dt) * decay;
}
void Axis::release(double friction, double frequency) {
    drag = friction;
    spring = frequency;
    restOffset = 0;
    if (!fresh) {
        goal = sampled;
        timeLeft = 0;
    }
}
void Axis::releaseLens() {
    double speed = fabs(velocity);
    release(4.8 + 1.35 * speed, 10.5 + 1.5 * std::max(0., speed - 2));
    double d = position - Camera::zoomRange.clamp(position);
    if (d * velocity >= 0) restOffset = d;
}
void Axis::returnLens(double edge, double dt) {
    double q = exp(-spring * dt), a = position - edge - restOffset;
    double b = velocity + spring * (a + 2 * restOffset);
    restOffset *= q * q;
    position = edge + (a + b * dt) * q + restOffset;
    velocity = (b - spring * (a + b * dt)) * q - 2 * spring * restOffset;
}
void Axis::free(double dt) {
    position -= velocity * expm1(-drag * dt) / drag;
    velocity *= exp(-drag * dt);
}
bool Axis::coast(double dt, std::optional<Limits> bounds) {
    if (!bounds) {
        free(dt);
        return false;
    }
    if (!bounds->contains(position)) {
        double edge = bounds->clamp(position);
        if (restOffset != 0) {
            returnLens(edge, dt);
            return true;
        }
        double error = position - edge, b = velocity + spring * error;
        double back = b * error < 0 ? -error / b : INFINITY;
        settle(edge, std::min(dt, back), spring);
        if (back < dt) free(dt - back);
        return true;
    }
    if (velocity != 0) {
        double edge = velocity > 0 ? bounds->hi : bounds->lo;
        double fraction = (edge - position) * drag / velocity;
        if (fraction >= 0 && fraction < 1) {
            double crossing = -log1p(-fraction) / drag;
            if (crossing <= dt) {
                free(crossing);
                settle(edge, dt - crossing, spring);
                return true;
            }
        }
    }
    free(dt);
    return false;
}
Axis Axis::flight(double end, double elapsed, double duration) const {
    if (elapsed >= duration) return Axis(end);
    double t = std::max(0., elapsed), x = t / duration;
    double blend = x * x * x * (10 + x * (-15 + 6 * x));
    double slope = 30 * x * x * (1 - x) * (1 - x) / duration;
    double k = 9 + fabs(velocity);
    double carried = position - velocity * expm1(-k * t) / k;
    Axis next(carried + (end - carried) * blend);
    next.velocity = velocity * exp(-k * t) * (1 - blend) + (end - carried) * slope;
    return next;
}

Pose Camera::pose() const {
    Pose p(0, 0, float(exp(lens.position)));
    p.longitude = float(atan2(sin(yaw.position), cos(yaw.position)));
    p.latitude = float(latitudes.resist(north.position, 19));
    return p;
}
V2 Camera::velocity() const {
    double beyond = std::max(0., fabs(north.position) - poleLimit) * 19;
    return V2{float(yaw.velocity + anchorRate.x + idleRate),
              float((north.velocity + anchorRate.y) / (1 + beyond * beyond))};
}
bool Camera::moving() const {
    return held || path.has_value() || length2(offset() - targetOffset) > .000001f ||
           fabs(yaw.velocity) + fabs(north.velocity) + fabs(lens.velocity) + fabs(pitch.velocity) > .0002 ||
           fabs(framing.velocity) > .0002 ||
           (!zoomRange.contains(lens.position) && fabs(lens.velocity) > .000001);
}
void Camera::delayRotation(double time) {
    if (idleRate != 0 && !moving()) fly(pose(), time, .30f);
    lastTouch = time;
}
void Camera::carryRotation() {
    yaw.velocity += anchorRate.x + idleRate;
    north.velocity += anchorRate.y;
    anchorRate = {};
    idleRate = 0;
    focus.reset();
}
void Camera::park(double time) {
    path.reset();
    for (auto* axis : {&yaw, &north, &lens, &pitch, &framing, &shiftX, &shiftY})
        *axis = Axis(axis->position);
    rawLog = lens.position;
    targetOffset = offset();
    lastTouch = time;
    idleRate = 0;
    anchorRate = {};
    focus.reset();
    held = pinching = trackingLens = armed = pendingFeedback = false;
}
void Camera::begin(double time) {
    carryRotation();
    held = true;
    path.reset();
    lastTouch = lastPan = time;
    yaw.grab();
    north.grab();
    lens.grab(78);
    trackingLens = true;
    pinching = armed = false;
}
void Camera::beginPinch(double time) {
    if (!held) begin(time);
    if (pinching) return;
    carryRotation();
    pinching = trackingLens = armed = true;
    lastPinch = lastTouch = time;
    lens.grab(78);
    double edge = zoomRange.clamp(lens.goal);
    rawLog = edge + tan(std::clamp((lens.goal - edge) * 3.7, -1.55, 1.55)) / 3.7;
}

// Keep the geographic point under an off-centre pinch. Ease toward a
// screen-space pan near the horizon where sphere intersections become ill-conditioned.
V2 Camera::correction(V3 anchor, V2 point, V2 fallback, float bound) const {
    auto p = projection();
    auto hit = p.hit(point);
    if (!hit) return fallback;
    auto at = *hit;
    float w = ramp(.02f, .27f, dot(at, normalize(p.eye - at)));
    float east = dot(at, p.right), horizontal = at.z * p.right.x - at.x * p.right.z;
    float radius = std::max(1e-6f, hypotf(horizontal, at.y));
    float from = atan2f(at.y, horizontal), target = asinf(clamp(anchor.y / radius, -1, 1));
    float a = wrapped(target - from), b = wrapped(pi - target - from);
    float change = clamp(fabsf(a) <= fabsf(b) ? a : b, -bound, bound);
    float aligned = horizontal * cosf(change) - at.y * sinf(change);
    float turn = wrapped(atan2f(anchor.x, anchor.z) - pose().longitude - atan2f(east, aligned));
    return mix(fallback, V2{clamp(turn, -bound, bound), change}, w);
}
void Camera::pan(V2 start, V2 end, double time) {
    auto p = projection();
    auto delta = (end - start) * (p.distance / p.focal);
    V2 fallback{-delta.x / std::max(.34f, cosf(pose().latitude)), delta.y};
    float bound = clamp(length(delta) * 3, .005f, .38f);
    auto anchor = p.hit(start);
    auto change = anchor ? correction(*anchor, end, fallback, bound) : fallback;
    yaw.aim(yaw.goal + change.x, time - lastPan);
    north.aim(north.goal + change.y, time - lastPan);
    lastPan = lastTouch = time;
}
void Camera::pinch(float ratio, V2 point, double time) {
    if (!std::isfinite(ratio) || ratio <= 0) return;
    if (!pinching) beginPinch(time);
    rawLog += log(double(ratio));
    focus = point;
    Limits inner{zoomRange.lo + .06, zoomRange.hi - .06};
    lens.aim(elasticity ? zoomRange.resist(rawLog, 3.7) : inner.resist(rawLog, std::numbers::pi / (2 * .06)),
             time - lastPinch);
    lastPinch = lastTouch = time;
}
void Camera::endPinch(double time) {
    if (!trackingLens) return;
    pinching = trackingLens = false;
    lastTouch = time;
    lens.releaseLens();
    if (reduced || !inertia) lens.velocity = 0;
}
void Camera::end(double time, bool cancelled) {
    held = false;
    endPinch(time);
    lastTouch = time;
    double friction = 3.65 + .48 * hypot(yaw.velocity, north.velocity);
    yaw.release(friction);
    north.release(friction);
    if (cancelled || reduced || !inertia) {
        yaw.velocity = north.velocity = 0;
        if (cancelled) {
            armed = false;
            lens.velocity = 0;
            yaw.grab();
            north.grab();
            lens.grab(78);
        }
    }
}
bool Camera::takeFeedback() {
    return std::exchange(pendingFeedback, false);
}

void Camera::fly(Pose target, double time, float duration) {
    carryRotation();
    held = pinching = trackingLens = armed = false;
    lastTouch = time;
    double longitude = yaw.position + wrapped(target.longitude - pose().longitude);
    double latitude = target.latitude, magnification = log(double(target.zoom));
    if (reduced || !flights) {
        path.reset();
        yaw = Axis(longitude);
        north = Axis(latitude);
        lens = Axis(magnification);
    } else {
        double start = previous && time - *previous < .075 ? *previous : time;
        path = Flight{yaw,      north,         lens,  longitude,
                      latitude, magnification, start, std::max(.001, double(duration))};
    }
}

void Camera::doubleTap(V2 point, double time) {
    auto n = projection().hit(point);
    if (!n) return;
    Pose target = pose();
    float zoom = target.zoom > maxZoom * .95f ? 1 : clamp(target.zoom * 2.35f, 2.35f, maxZoom);
    float octaves = fabsf(log2f(zoom / target.zoom));
    target.latitude = clamp(asinf(n->y), -poleLimit, poleLimit);
    target.longitude = atan2f(n->x, n->z);
    target.zoom = zoom;
    fly(target, time, .86f + .14f * std::max(0.f, octaves - 1.5f));
}
void Camera::step(double time) {
    double dt = std::clamp(time - previous.value_or(time), 0., .075);
    bool initial = !previous;
    previous = time;
    if (initial || reduced) {
        shiftX = Axis(targetOffset.x);
        shiftY = Axis(targetOffset.y);
        pitch = Axis(tilt);
        framing = Axis(matchup);
    } else {
        shiftX.settle(targetOffset.x, dt, 28);
        shiftY.settle(targetOffset.y, dt, 28);
        pitch.settle(tilt, dt, 16);
        framing.settle(matchup, dt, 21);
    }
    if (path) {
        double t = std::max(0., time - path->start);
        yaw = path->yaw.flight(path->longitude, t, path->duration);
        north = path->north.flight(path->latitude, t, path->duration);
        lens = path->lens.flight(path->magnification, t, path->duration);
        if (t >= path->duration) {
            path.reset();
            lastTouch = time;
        }
        return;
    }
    if (dt <= 0) return;
    if (held || yaw.hasInput() || north.hasInput()) {
        yaw.follow(dt, 94);
        north.follow(dt, 94);
        if (!held) {
            double friction = 3.65 + .48 * hypot(yaw.velocity, north.velocity);
            yaw.release(friction);
            north.release(friction);
        }
    } else {
        if (!inertia || reduced) {
            yaw.velocity = 0;
            if (latitudes.contains(north.position)) north.velocity = 0;
        }
        yaw.coast(dt);
        north.coast(dt, latitudes);
    }
    double old = lens.position;
    if (trackingLens || lens.hasInput()) {
        lens.follow(dt, 78);
        if (!trackingLens) lens.releaseLens();
    } else {
        if ((!inertia || reduced) && zoomRange.contains(lens.position)) lens.velocity = 0;
        if (lens.coast(dt, zoomRange) && armed) {
            pendingFeedback = true;
            armed = false;
        }
    }
    anchorRate = {};
    if (focus && fabs(lens.position - old) > .0000002) {
        auto before = pose();
        before.zoom = float(exp(old));
        if (auto anchor = projection(before).hit(*focus)) {
            auto change = correction(*anchor, *focus, {}, .13f);
            yaw.translate(change.x);
            north.translate(change.y);
            anchorRate = D2{double(change.x), double(change.y)} / dt;
        }
    } else if (!trackingLens && fabs(lens.velocity) < .00001)
        focus.reset();
    if (!held && !reduced && rotation) {
        idleRate = ramp(4, 6, float(time - lastTouch)) * .0105 / exp(2 * lens.position);
        yaw.translate(idleRate * dt);
    } else
        idleRate = 0;
}

V2 Navigation::homeOffset(V2 size) {
    Projection view(matchup, size, {}, 1, 1);
    float halfAngle = asinf(1 / length(view.eye));
    float nadir = atan2f(dot(view.eye, view.up), -dot(view.eye, view.forward));
    float rise = view.focal * tanf(halfAngle - nadir);
    return V2{0, .418f + rise / std::max(1.f, size.y) - .5f};
}
void Navigation::home(Camera& c, double time, std::optional<Pose> preset, float duration) {
    saved.reset();
    low = !preset;
    c.matchup = low;
    sheet = {};
    layout(c);
    c.fly(preset.value_or(matchup), time, duration);
}
void Navigation::focus(Camera& c, Pose target, double time) {
    saved = std::pair{c.pose(), low};
    low = false;
    layout(c);
    c.fly(target, time);
}
void Navigation::back(Camera& c, double time) {
    if (!saved) return;
    low = saved->second;
    layout(c);
    c.fly(saved->first, time);
    saved.reset();
}
} // namespace earth
