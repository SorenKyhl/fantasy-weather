#pragma once
#include "camera.hpp"
#include "cities.hpp"

namespace earth {
// Keep CPU submission, GPU execution and display feedback separate.
// vkQueuePresentKHR accepts a request, not proof that a frame was displayed.
class Probe {
  public:
    static constexpr double warmup = 1.5, duration = 16;
    bool manual, barRoute;
    double start;
    Probe(bool touch, Pose home, double time, bool bars = false)
        : manual(touch), barRoute(bars), start(time + warmup), initial(home) {}
    void step(Camera& camera, double now);
    std::optional<std::pair<Metric, const char*>> stepBars(Camera& camera, double now);
    void move(double time);
    void submit(double frame, double commit, double gpuMS, int requested);
    Json result() const;

  private:
    Pose initial;
    int phase = -1, count = 0, late = 0;
    float previousAmount = 0;
    double previous = 0, input = 0;
    std::vector<double> intervals, gpu, latency;
};
} // namespace earth
