#include "probe.hpp"

namespace earth {
// The bars route is the only source of the renderer-to-Flutter bars event.
// A controller-requested metric change must never echo one back.
std::optional<std::pair<Metric, const char*>> Probe::stepBars(Camera& camera, double now) {
    if (now < start) return {};
    struct Cue {
        double time;
        Pose pose;
        float duration;
        Metric metric;
        const char* period;
    };
    static const Cue cues[] = {
        {0, Pose(6, -100, 1), 2, rain, "week"},
        {2.5, Cities::skyline, 2.75f, rain, "week"},
        {5.5, Pose(37, -82, 6), 1.8f, snow, "week"},
        {7.6, Pose(35, -92, 5.4f), 1.95f, snow, "season"},
        {9.8, Pose(32, -99, 4.9f), 2.2f, temperature, "season"},
        {12.4, Pose(20, -104, 1.9f), 1.95f, rain, "season"},
        {14.5, Cities::orbit, 1.35f, rain, "week"},
    };
    int i = int(std::size(cues)) - 1;
    while (i && now - start < cues[i].time)
        --i;
    if (i == phase) return {};
    phase = i;
    const auto& cue = cues[i];
    camera.fly(cue.pose, now, cue.duration);
    return std::pair{cue.metric, cue.period};
}

// FrameProbe.swift route. A scripted pan does not count as touch latency.
void Probe::step(Camera& camera, double now) {
    float t = float(now - start);
    if (manual || t < 0) return;
    auto center = camera.size * .5f;
    float w = std::min(camera.size.x, camera.size.y);
    auto delta = [&](float amount) { return amount - std::exchange(previousAmount, amount); };
    if (t < 3) {
        if (phase != 0) {
            phase = 0;
            camera.begin(now);
        }
        float dx = delta(.25f * sinf(t * (2 * pi / 3))) * w;
        camera.pan(center, center + V2{dx, 0}, now);
    } else if (t < 6) {
        if (phase != 1) {
            phase = 1;
            previousAmount = 0;
            camera.end(now);
            camera.begin(now);
        }
        float change = delta(logf(6) * ramp(3, 5.85f, t));
        camera.pinch(expf(change), center + V2{0, -.11f * w}, now);
    } else if (t < 9) {
        if (phase != 2) {
            phase = 2;
            previousAmount = 0;
            camera.end(now);
            camera.begin(now);
        }
        if (t < 8.36f) {
            float dx = delta(.45f * sinf((t - 6) * 2.4f)) * w;
            camera.pan(center, center + V2{dx, 0}, now);
        } else if (camera.held)
            camera.end(now);
    } else if (t < 13) {
        if (phase != 3) {
            phase = 3;
            camera.fly(Pose(42, 15, 1.36), now, 3.25);
        }
    } else if (phase != 4) {
        phase = 4;
        camera.fly(initial, now, 2.6);
    }
}

void Probe::move(double time) {
    if (manual && time >= start) input = time;
}

void Probe::submit(double frame, double commit, double gpuMS, int requested) {
    if (frame < start || frame >= start + duration || !commit) return;
    if (previous != 0) {
        double gap = (frame - previous) * 1000;
        if (gap > 1.5 * 1000 / requested) ++late;
        intervals.push_back(gap);
    }
    previous = frame;
    // The slot fence retires two submissions later.
    if (count >= 2 && gpuMS > 0 && std::isfinite(gpuMS)) gpu.push_back(gpuMS);
    if (input && input <= commit) {
        latency.push_back((commit - input) * 1000);
        input = 0;
    }
    ++count;
}

static Json distribution(std::vector<double> data) {
    if (data.empty()) return {{"count", 0}};
    std::sort(data.begin(), data.end());
    auto at = [&](double p) { return std::round(data[std::lround(p * (data.size() - 1))] * 1000) / 1000; };
    return {{"count", data.size()}, {"p50", at(.5)}, {"p95", at(.95)}, {"p99", at(.99)}, {"worst", at(1)}};
}
Json Probe::result() const {
    Json totals = {{"submitted", count},
                   {"presentFPS", 0},
                   {"submitFPS", count / duration},
                   {"drawIntervalMS", distribution(intervals)},
                   {"gpuMS", distribution(gpu)},
                   {"presentationIntervalMS", distribution({})},
                   {"inputToDisplayMS", distribution({})},
                   {"inputToCommitMS", distribution(latency)},
                   {"intervalsOver1_5Frames", late}};
    return {{"durationSeconds", duration}, {"warmupSeconds", warmup}, {"manual", manual}, {"totals", totals}};
}
} // namespace earth
