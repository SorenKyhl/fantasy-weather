#include "pacing.hpp"
#include <fstream>
#include <iomanip>
#include <iostream>
#include <string>

using namespace earth;

int main(int argc, char** argv) {
    if (argc != 2) return 2;
    std::ifstream input(argv[1]);
    Pacing clock;
    Scenery scenery;
    double time, cost;
    float lens, zoom;
    bool moving, sheet, week, duel;
    int hz, thermal, maximum;
    bool saving;
    std::string mode;
    std::cout << std::setprecision(9);
    while (input >> time >> moving >> sheet >> thermal >> saving >> maximum >> mode >> week >> lens >> zoom >>
           duel >> cost >> hz) {
        clock.power(thermal, saving, maximum, time);
        if (clock.active()) clock.request(true);
        auto light = clock.lighting(scenery, time, mode, week, lens, zoom, moving, duel, false);
        bool motion = moving || light.fading;
        clock.update(time, motion, sheet && !motion);
        if (cost < 0)
            clock.missedSubmission();
        else
            clock.observe(cost, time, hz ? hz : clock.rate);
        std::cout << clock.rate << ',' << clock.active() << ',' << clock.pressure() << ',' << scenery.level()
                  << ',' << light.compact << ',' << light.fading << ',' << light.sky << ',' << light.ground
                  << ',' << light.viewport << '\n';
    }
    return input.eof() ? 0 : 1;
}
