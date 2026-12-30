// Reuse the production selector for the fixed, public SF cache fixture.
#include "tiles.hpp"
#include <iostream>
using namespace earth;
int main() {
  Pose pose(37.77f, -122.42f, 100);
  auto view = Projection(pose, V2{1206, 2622});
  std::set<MapTile> all;
  for (double utc : {1798398900., 1798352100.}) {
    auto keys = Pyramid{view, sunDirection(utc), true, pose.zoom}.plan();
    all.insert(keys.begin(), keys.end());
  }
  for (auto k : all)
    std::cout << k.layer << ' ' << k.z << ' ' << k.x << ' ' << k.y << '\n';
}
