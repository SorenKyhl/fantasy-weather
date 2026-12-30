#include "scene.hpp"
#include <fstream>
#include <iostream>

using namespace earth;
namespace {
size_t checks = 0;
void check(bool ok, const char* label, int line) {
    ++checks;
    if (!ok) throw std::runtime_error(std::string(label) + " at line " + std::to_string(line));
}
#define EXPECT(x) check(bool(x), #x, __LINE__)
constexpr V2 phone{402, 874};
const std::array<V2, 5> sizes{V2{320, 568}, V2{375, 667}, V2{393, 852}, phone, V2{440, 956}};

Json input;
Catalog catalog;
Scene makeScene(Json pose = Json::array({25, -73, 1})) {
    auto& list = input.at("cities");
    Json spec = {{"mode", "offline"}, {"pose", pose}, {"disable", Json::array({"rotation", "network"})}};
    Scene scene(Json(list.begin(), list.begin() + 16), spec, 0);
    scene.resize(phone, 0);
    auto args = Json{{"extraCities", Json(list.begin() + 16, list.end())}, {"sample", input.at("sample")}};
    auto config = scene.command("attach", args, 0, 0);
    EXPECT(scene.cities.catalog.size() == 72);
    EXPECT(config["rosters"]["opponent"].at(6) == 14);
    EXPECT(scene.command("attach", args, 0, 0) == config);
    return scene;
}
void bars() {
    for (auto size : sizes) {
        Camera camera(Cities::orbit, 0);
        camera.size = size;
        camera.reduced = true;
        Navigation nav;
        nav.home(camera, 0);
        camera.step(0);
        auto view = camera.projection();
        for (auto metric : {rain, snow, temperature})
            for (auto period : {"week", "season"}) {
                Cities cities;
                cities.catalog = catalog;
                cities.sample = input.at("sample");
                cities.update(true, metric, period, 0, true);
                auto list = cities.draw(view, camera.pose().zoom, 0, true);
                auto points = cities.anchors(view, list, true);
                EXPECT(points.size() == 16);
                for (auto& entry : points)
                    EXPECT(entry["visible"] == true);
                for (auto [id, bar] : list) {
                    auto a = view.project(bar.axis()), b = view.project(bar.tip()),
                         c = view.project(bar.axis() * (1 + bar.tick()));
                    EXPECT(a && b && c);
                    for (auto point : {*a, *b, *c}) {
                        EXPECT(point.x > size.x * .018f && point.x < size.x * .982f);
                        EXPECT(point.y > size.y * .30f && point.y < size.y * .81f);
                    }
                    bool hit = false;
                    for (int j = 0; j <= 8; ++j)
                        hit |= pick(mix(*a, *b, j / 8.f), list, view) == id;
                    EXPECT(hit);
                }
            }
    }
    std::cout << "Five phone sizes, three metrics, two periods, 16 anchors and "
                 "ray picking passed\n";
}

Json request(int a, int b, float left = 7.5, float right = 15) {
    auto side = [](int i, float points) {
        return Json{{"id", catalog[i].id}, {"points", points}, {"metric", "snow"}};
    };
    return {{"left", side(a, left)}, {"right", side(b, right)}, {"insets", {0, 210, 0, 190}}};
}
void geometry() {
    int pairs = 0;
    for (int i = 0; i < 72; ++i)
        for (int j = i + 1; j < 72; ++j) {
            Pair pair(request(i, j), catalog);
            for (auto size : sizes) {
                auto layout = Layout(pair, catalog, size);
                auto view = layout.camera.projection(size);
                auto l = layout.bars[0].model, r = layout.bars[1].model;
                auto a = view.project(l.axis()), b = view.project(r.axis());
                auto u = view.project(l.tip()), v = view.project(r.tip());
                EXPECT(a && b && u && v);
                EXPECT(fabsf(length(l.axis() - view.eye) - length(r.axis() - view.eye)) < .00002f);
                EXPECT(fabsf(a->y - b->y) < .03f);
                EXPECT(fabsf(a->x + b->x - size.x) < .03f);
                EXPECT(a->x < b->x && v->y > layout.window.y && b->y < layout.window.w);
                EXPECT(fabsf(b->y - v->y - layout.height) < .03f);
                EXPECT(fabsf(a->y - u->y - .5f * (b->y - v->y)) < .03f);
                EXPECT(layout.arc && layout.arc->summit.w == r.height());
                Labels labels{1, -.5f, view, layout.window, layout.bars, layout.arc, 1};
                auto boxes = labels.boxes(V4{124, 110, 50, 52});
                EXPECT(boxes.size() == 4);
                for (auto box : boxes)
                    EXPECT(box.x > 0 && box.y > 0 && box.x + box.z < size.x && box.y + box.w < size.y);
            }
            ++pairs;
        }
    std::cout << pairs
              << " catalog pairs on five sizes passed perspective, bounds, arc "
                 "and label checks\n";
}
Json drain(Scene& scene, const char* event) {
    Json results = Json::array();
    for (auto& item : scene.takeEvents())
        if (item[0] == event) results.push_back(item[1]);
    return results;
}
void duelMotion() {
    auto scene = makeScene();
    scene.command("offset", Json::array({.04, -.02}), 0, 0);
    for (int i = 0; i <= 120; ++i)
        scene.step(i / 120., 0);
    auto before = scene.camera.projection();
    scene.takeEvents();
    scene.command("focusPair", request(0, 10), 1., 0);
    EXPECT(drain(scene, "_haptic").size() == 1);
    for (int i = 120; i <= 155; ++i)
        scene.step(i / 120., 0);
    EXPECT(drain(scene, "pair").empty());
    scene.command("focusPair", request(6, 12), 1.3, 0);
    EXPECT(drain(scene, "_haptic").size() == 1);
    SceneFrame last;
    for (int i = 156; i <= 360; ++i)
        last = scene.step(i / 120., 0);
    auto event = drain(scene, "pair");
    EXPECT(event.size() == 1 && event[0]["left"] == "chicago" && event[0]["state"] == "settled");
    EXPECT(last.arc && last.labels);
    auto rest = last.view;
    scene.touch({{}, 200, 3., 2});
    scene.touch({{}, 121, 3.03, 2, .24f, false, true});
    EXPECT(scene.duel && !scene.duel->returning);
    auto bent = scene.step(3.05, 0);
    EXPECT(length(bent.view.right - rest.right) > .0001f);
    scene.touch({{}, 0, 3.06, 0});
    for (int i = 368; i <= 600; ++i)
        last = scene.step(i / 120., 0);
    EXPECT(length(last.view.right - rest.right) < .0001f &&
           fabsf(last.view.distance - rest.distance) < .0001f);
    EXPECT(drain(scene, "_haptic").empty());
    scene.touch({{190, 240}, 0, 5.01, 1});
    scene.touch({{190, 340}, 0, 5.03, 1, 0, false, true});
    last = scene.step(5.04, 0);
    EXPECT(length(last.view.forward - rest.forward) > .001f);
    scene.touch({{}, 0, 5.06, 0});
    scene.touch({{}, 200, 5.1, 2});
    scene.touch({{}, 120, 5.12, 2, 0, false, true});
    EXPECT(scene.duel && scene.duel->returning);
    EXPECT(drain(scene, "_haptic").size() == 1);
    scene.command("clearFocus", nullptr, 5.14, 0);
    for (int i = 617; i <= 850; ++i)
        last = scene.step(i / 120., 0);
    event = drain(scene, "pair");
    EXPECT(!scene.duel && event.size() == 1 && event[0]["state"] == "cleared");
    EXPECT(length(last.view.eye - before.eye) < .0001f && length(last.view.center - before.center) < .001f);
    scene.reduced = true;
    scene.command("focusPair", request(7, 2), 8, 0);
    EXPECT(scene.step(8, 0).dissolve < 0);
    float opacity = scene.step(8.11, 0).dissolve;
    EXPECT(fabsf(opacity - .5f) < .001f);
    EXPECT(scene.step(8.23, 0).dissolve == 0);
    EXPECT(drain(scene, "pair").size() == 1);
    auto cut = request(7, 2);
    cut["animate"] = false;
    scene.command("focusPair", cut, 9, 0);
    EXPECT(drain(scene, "_haptic").empty());
    std::cout << "Retarget, pinch threshold, twist, pitch, haptics, saved pose and 220 ms dissolve passed\n";
}

Json report(bool storm = false) {
    Json row = {{"id", "buffalo"},
                {"metric", "snow"},
                {"readings", {{"snow", input["sample"]["Buffalo"]["snow"]["week"]}}},
                {"weather", {{"snow", 1}, {"thunder", int(storm)}}}};
    return {{"cities", Json::array({row})}, {"animate", false}, {"bottomInset", 190}};
}
void sheet() {
    auto scene = makeScene(Json::array({43.56, -78.7367, 16}));
    scene.command("setBarValues", report(true), 0, 0);
    SceneFrame last;
    for (int i = 0; i <= 156; ++i)
        last = scene.step(i / 120., 0);
    EXPECT(last.air.clouds == 1 && last.air.drops == 520);
    auto center = last.view.center;
    scene.command("sheetActive", true, 1.3, 0);
    last = scene.step(1.3, 0);
    EXPECT(last.air.clouds == 1 && last.air.drops > 0);
    auto half = scene.step(1.37, 0);
    EXPECT(half.air.cells.size() == 1 && fabsf(half.air.cells.front().levels.w - .5f) < .01f);
    last = scene.step(1.44, 0);
    EXPECT(last.air.clouds == 0 && last.air.drops == 0 && last.air.rendered == 1);
    EXPECT(length(last.view.center - center) == 0);
    EXPECT(!scene.step(1.455, 0).air.feedback);
    EXPECT(drain(scene, "_haptic").empty());
    scene.command("sheetActive", false, 1.5, 0);
    int responses = 0;
    for (int i = 180; i <= 390; ++i) {
        last = scene.step(i / 120., 0);
        responses += int(last.air.feedback);
    }
    EXPECT(last.air.clouds == 1 && last.air.drops == 520 && responses == 1);
    EXPECT(drain(scene, "_haptic").size() == 1);
    scene.command("sheetActive", true, 3.3, 0);
    scene.pause(3.31);
    EXPECT(!scene.sheetActive);
    auto prior = scene.camera.pose().normal();
    scene.touch({{170, 760}, 0, 3.4, 1});
    scene.touch({{110, 540}, 0, 3.45, 1, 0, false, true});
    scene.touch({{}, 0, 3.46, 0});
    last = scene.step(3.5, 0);
    EXPECT(length(prior - last.pose.normal()) < .00001f);
    scene.touch({{170, 580}, 0, 3.51, 1});
    scene.touch({{110, 760}, 0, 3.55, 1, 0, false, true});
    last = scene.step(3.56, 0);
    EXPECT(length(prior - last.pose.normal()) > .001f);
    scene.touch({{}, 0, 3.57, 0});
    std::cout << "140 ms weather fade, re-entry, cancelled thunder, pause and bottom inset passed\n";
}
} // namespace
int main(int argc, char** argv) {
    try {
        EXPECT(argc == 2);
        input = Json::parse(std::ifstream(argv[1]));
        catalog = append({}, input.at("cities"));
        bars();
        geometry();
        duelMotion();
        sheet();
        std::cout << "Passed " << checks << " native assertions\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "FAIL " << e.what() << "\n";
        return 1;
    }
}
