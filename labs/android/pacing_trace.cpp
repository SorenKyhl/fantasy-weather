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
    int hz;
    std::string mode;
    std::cout << std::setprecision(9);
    while (input >> time >> moving >> sheet >> clock.thermal >> clock.lowPower >> clock.maximum >> mode >>
           week >> lens >> zoom >> duel >> cost >> hz) {
        auto light = clock.lighting(scenery, time, mode, week, lens, zoom, moving, duel, false);
        bool motion = moving || light.fading;
        clock.update(time, motion, sheet && !motion);
        clock.observe(cost, time, hz ? hz : clock.rate);
        std::cout << clock.rate << ',' << clock.active() << ',' << clock.pressure() << ',' << scenery.level()
                  << ',' << light.compact << ',' << light.fading << ',' << light.sky << ',' << light.ground
                  << ',' << light.viewport << '\n';
    }
    return input.eof() ? 0 : 1;
}
