#pragma once
#include <algorithm>
#include <cmath>
#include <numbers>
#include <optional>

namespace earth {
// Both the NDK and the host tests use Clang. Columns are aligned exactly
// like Swift SIMD4 and the Metal Frame ABI.
using V2 = float __attribute__((ext_vector_type(2)));
using V3 = float __attribute__((ext_vector_type(3)));
using V4 = float __attribute__((ext_vector_type(4)));
using I4 = int __attribute__((ext_vector_type(4)));
using D2 = double __attribute__((ext_vector_type(2)));
constexpr float pi = 0x1.921fb4p+1f; // Swift Float.pi rounds toward zero.
constexpr float rad = pi / 180.f;
inline float clamp(float x, float lo = 0, float hi = 1) {
    return std::min(hi, std::max(lo, x));
}
inline float ramp(float a, float b, float x) {
    float t = clamp((x - a) / (b - a));
    return t * t * (3 - 2 * t);
}
inline float wrapped(float x) {
    return atan2f(sinf(x), cosf(x));
}
inline V4 vec4(V3 p, float w) {
    return V4{p.x, p.y, p.z, w};
}
inline float dot(V2 a, V2 b) {
    return a.x * b.x + a.y * b.y;
}
inline float dot(V3 a, V3 b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}
inline float dot(V4 a, V4 b) {
    return a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w;
}
inline V3 cross(V3 a, V3 b) {
    return a.yzx * b.zxy - a.zxy * b.yzx;
}
template <class T> inline float length2(T a) {
    return dot(a, a);
}
template <class T> inline float length(T a) {
    return std::sqrt(length2(a));
}
template <class T> inline T normalize(T a) {
    return a / std::max(length(a), 1e-20f);
}
template <class T> inline T mix(T a, T b, float t) {
    return a + (b - a) * t;
}
inline V3 radial(float lat, float lon) {
    return V3{sinf(lon) * cosf(lat), sinf(lat), cosf(lon) * cosf(lat)};
}
inline V3 sunDirection(double unixSeconds) {
    constexpr double r = std::numbers::pi / 180;
    double days = unixSeconds / 86400 - 10957.5;
    double g = (357.529 + .98560028 * days) * r;
    double lambda = (280.459 + .98564736 * days + 1.915 * sin(g) + .020 * sin(2 * g)) * r;
    double epsilon = (23.439 - .00000036 * days) * r;
    double ra = atan2(cos(epsilon) * sin(lambda), cos(lambda));
    double dec = asin(sin(epsilon) * sin(lambda));
    double gmst = (280.46061837 + 360.98564736629 * days) * r;
    return radial(float(dec), float(fmod(ra - gmst, 2 * std::numbers::pi)));
}

struct Pose {
    float latitude, longitude, zoom;
    Pose(float north = 25, float east = -73, float zoom = 1)
        : latitude(north * rad), longitude(east * rad), zoom(zoom) {}
    V3 normal() const { return radial(latitude, longitude); }
    bool nearRadar(bool retaining) const {
        float margin = (retaining ? 15 : 12) * rad / zoom;
        return fabsf(latitude - 37.5f * rad) <= 17.5f * rad + margin &&
               fabsf(wrapped(longitude + 95 * rad)) <= 35 * rad + margin;
    }
};

struct Projection {
    V3 eye{}, right{}, up{}, forward{};
    V2 size{}, center{};
    float focal{}, distance{};
    static double degrees(double zoom, bool matchup = false) {
        double x = std::max(0., matchup ? (zoom - 1) / .75 : (zoom - 1.6) / 2.6);
        double cube = x * x * x;
        return 62 * cube / (1 + cube);
    }
    Projection() = default;
    Projection(Pose pose, V2 size, V2 offset = {}, float tilt = 1, double matchup = 0)
        : size(size), center(size * (.5f + offset)) {
        focal = 1.48f * std::min(size.x, size.y);
        float scale = 1.48f / .467f;
        distance = (sqrtf(1 + scale * scale) - 1) / pose.zoom;
        auto n = pose.normal();
        right = V3{cosf(pose.longitude), 0, -sinf(pose.longitude)};
        auto north = cross(n, right);
        auto standard = degrees(pose.zoom);
        float angle = float(standard + matchup * (degrees(pose.zoom, true) - standard)) * rad * tilt;
        forward = sinf(angle) * north - cosf(angle) * n;
        up = cosf(angle) * north + sinf(angle) * n;
        eye = n - distance * forward;
    }
    Projection scaled(V2 pixels) const {
        auto v = *this;
        auto ratio = pixels / size;
        v.size = pixels;
        v.center *= ratio;
        v.focal *= std::min(ratio.x, ratio.y);
        return v;
    }
    V2 screen(V3 ray) const {
        return center + V2{dot(ray, right), -dot(ray, up)} * (focal / dot(ray, forward));
    }
    std::optional<V2> project(V3 n) const {
        if (dot(n - eye, forward) <= 0 || dot(n, eye) <= 1) return {};
        return screen(n - eye);
    }
    V3 ray(V2 pt) const {
        V2 p = (pt - center) / focal;
        return normalize(forward + right * p.x - up * p.y);
    }
    std::optional<V3> hit(V2 pt) const {
        auto d = ray(pt);
        float b = -dot(d, eye), h = 1 + b * b - dot(eye, eye);
        if (h < 0 || b <= 0) return {};
        return normalize(eye + d * (b - sqrtf(h)));
    }
};
} // namespace earth
