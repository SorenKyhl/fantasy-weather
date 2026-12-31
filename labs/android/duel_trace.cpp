// Feed the Android duel session the same display ticks as DuelSession.swift.
#include "duel.hpp"
#include <fstream>
#include <iomanip>
#include <iostream>

using namespace earth;

int main(int argc, char** argv) {
    if (argc != 2) return 2;
    auto input = Json::parse(std::ifstream(argv[1]));
    Catalog cities = append({}, input.at("cities"));
    Camera camera;
    camera.rotation = false;
    camera.size = V2{402, 874};
    DuelFrame frame{Viewpoint(camera.projection()), {}};
    std::optional<Duel> active;
    std::optional<Pair> request;
    std::optional<Touch> previous;
    Velocity velocity;
    double last = 0;
    int key = 0;
    std::cout << std::setprecision(12);
    for (const auto& tick : input.at("ticks")) {
        double now = tick.at("t");
        if (tick.contains("size")) camera.size = V2{number(tick["size"][0]), number(tick["size"][1])};
        auto base = camera.projection();
        bool exit = false;
        if (tick.contains("touch")) {
            const auto& p = tick.at("touch");
            Touch sample{{number(p[0]), number(p[1])},
                         number(p[2]),
                         now,
                         p[3].get<int>(),
                         number(p[4]),
                         p[5].get<bool>()};
            exit = active.value().touch(sample, previous);
            previous = sample;
        }
        bool back = exit || tick.value("back", false);
        if (back || tick.contains("pair")) {
            if (!back) request.emplace(input.at("pairs").at(tick["pair"].get<std::string>()), cities);
            std::optional<DuelFrame> saved;
            if (back) saved = DuelFrame{Viewpoint(base), {}};
            active.emplace(request.value(), ++key, cities, camera.size, frame, velocity,
                           tick.value("reduced", false), saved);
            previous.reset();
        }
        auto prior = frame.pose;
        int event = 0;
        bool settled = false, resistant = false, coasting = false, returning = false;
        if (active) {
            frame = active->step(now, cities, base, {});
            returning = active->returning;
            settled = active->settled;
            resistant = active->resisted();
            coasting = active->coasting();
            if (active->event(cities)) {
                event = returning ? -1 : 1;
                if (returning) active.reset();
            }
        } else
            frame = DuelFrame{Viewpoint(base), {}};
        velocity = active && last > 0 ? Velocity(prior, frame.pose, now - last) : Velocity{};
        last = now;
        const auto& p = frame.pose;
        auto eye = p.projection(camera.size).eye;
        auto part = frame.segment;
        float height0 = 0, height1 = 0;
        for (const auto& bar : frame.bars) {
            if (bar.id == request->left.id) height0 = bar.model.height();
            if (bar.id == request->right.id) height1 = bar.model.height();
        }
        float guide = frame.arc ? frame.arc->style.x * frame.arc->style.z : 0;
        std::cout << now;
        for (float x : {p.normal.x,  p.normal.y,
                        p.normal.z,  p.right.x,
                        p.right.y,   p.right.z,
                        p.elevation, p.distance,
                        p.roll,      p.center.x,
                        p.center.y,  eye.x,
                        eye.y,       eye.z,
                        height0,     height1,
                        part.x,      part.y,
                        part.z,      part.w,
                        guide,       frame.labels ? frame.labels->alpha : 0.f,
                        frame.dots,  frame.dissolve})
            std::cout << ',' << x;
        std::cout << ',' << frame.bars.size() << ',' << event << ',' << exit << ',' << settled << ','
                  << resistant << ',' << coasting << ',' << returning << '\n';
    }
}
