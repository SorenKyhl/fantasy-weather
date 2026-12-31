#include "scene.hpp"
#include <algorithm>
#include <cstring>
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
void decodeBounds() {
    // Stored LZFSE block with binary data, followed by the stream terminator.
    const Bytes encoded{'b', 'v', 'x', '-', 4, 0, 0, 0, 0, 255, 1, 8, 'b', 'v', 'x', '$'};
    const Bytes expected{0, 255, 1, 8};
    auto exact = unpack(encoded, expected.size());
    EXPECT(exact == expected);
    auto toy = unpack(encoded, 32 * 1024 * 1024);
    EXPECT(toy == expected);
    EXPECT(toy.capacity() == exact.capacity());
    auto rejects = [](Data bytes, size_t limit) {
        try {
            unpack(bytes, limit);
        } catch (const std::runtime_error&) {
            return true;
        }
        return false;
    };
    EXPECT(rejects(encoded, 0));
    EXPECT(rejects(encoded, SIZE_MAX));
    EXPECT(rejects(encoded, expected.size() - 1));
    EXPECT(rejects(encoded, 1));
    EXPECT(rejects({}, 4));
    EXPECT(rejects(Data(encoded).first(11), 4));
    EXPECT(rejects(Data(encoded).first(12), 4));
}
void placementActions(Json mascot, const Json& rivals) {
    using namespace cast;
    // Changing either part of the request is a new action, even before
    // the catalog reader has resolved the requested partner.
    auto restart = [](const Json& place, const char* key, const char* value) {
        Stage stage({});
        Json events = Json::array();
        stage.apply(place, 1, false, &events);
        auto next = place;
        next[key] = value;
        stage.apply(next, 1.25, false, &events);
        EXPECT(events.size() == 3 && events[0][1]["properties"]["phase"] == "start");
        EXPECT(events[1][1]["properties"]["phase"] == "cancel");
        EXPECT(events[1][1]["properties"]["duration_ms"] == 250);
        EXPECT(events[2][1]["properties"]["phase"] == "start");
        EXPECT(events[2][1]["properties"]["action"] == next["action"]);
        EXPECT(stage.snapshot().actors.front().activity->began == 1.25);
    };
    mascot["model"] = "mascot";
    restart(mascot, "clip", "wave");
    restart(mascot, "cue", "stamp");
    restart(rivals, "model", "boltAvatar");
    restart(rivals, "prop", "boltAvatar");
    restart(rivals, "propCue", "rivalFlexBolt");
    restart(rivals, "action", "play");
    Stage stage({});
    Json events = Json::array();
    stage.apply(rivals, 2, true, &events);
    auto repeat = rivals;
    repeat["clip"] = "cheer"; // Only the mascot uses this field.
    stage.apply(repeat, 2.1, true, &events);
    EXPECT(events.size() == 1 && stage.snapshot().actors.front().activity->began == 2);
    repeat["slot"] = "other";
    stage.apply(repeat, 2.2, true, &events);
    EXPECT(events.size() == 2 && stage.snapshot().actors.size() == 2);
}
void motionReader() {
    using namespace cast;
    const auto& pieces = input.at("pieces");
    EXPECT(models.size() == input.at("cities").size() + 14 + pieces.size());
    for (const auto& [name, piece] : pieces.items()) {
        const auto& fit = models.at(name);
        EXPECT(fit.center == piece.at("center").get<float>());
        EXPECT(fit.foot == piece.at("foot").get<float>());
        EXPECT(fit.unit == piece.at("scale").get<float>());
        EXPECT(fit.degrees == piece.at("pitch").get<float>());
        EXPECT(fit.shadow == (name == "inviteTicket" ? .388f : .405f));
    }
    Json sheet = {{"version", 1},
                  {"rig", "mascot"},
                  {"name", "check"},
                  {"duration", 600},
                  {"still", 240},
                  {"impacts", {0, 120, 300, 480}},
                  {"seconds", 1.},
                  {"hit", 0.},
                  {"loop", true},
                  {"curves",
                   {{"base.t", {0, 0, 0, 0, 600, 10000, 0, 0}},
                    {"base.q", {0, 0, 0, 0, 10000, 600, 0, 10000, 0, 0}},
                    {"base.s", {0, 10000, 10000, 10000}},
                    {"$.a", {0, 5000, 7000, 8000, 9000}},
                    {"$.g", {0, 9500, 10000, 2000, 9800}}}}};
    auto main = std::make_shared<Take>(sheet);
    Rig joints{{"base", -1, {}, {}}};
    main->check("mascot", joints);
    auto rejects = [](auto action) {
        bool bad = false;
        try {
            action();
        } catch (const std::exception&) {
            bad = true;
        }
        EXPECT(bad);
    };
    rejects([&] { main->check("cityBuffalo", joints); });
    rejects([&] { main->check("mascot", {}); });
    rejects([] { Take::decode(Bytes{1, 2, 3, 4}); });
    rejects([] { Take::decode(Bytes(1000001)); });
    for (auto invalid : vector<Json>{{{"duration", 0}},
                                     {{"duration", 12001}},
                                     {{"duration", 1ull << 40}},
                                     {{"version", 2}},
                                     {{"hit", .3}},
                                     {{"still", -1}},
                                     {{"still", 601}},
                                     {{"seconds", 1.1}},
                                     {{"loop", 1}},
                                     {{"impacts", {0, 0}}},
                                     {{"impacts", {0, 600, 480}}},
                                     {{"impacts", {0, 601}}},
                                     {{"impacts", {0, 1.5}}},
                                     {{"impacts", {0, std::numeric_limits<uint64_t>::max()}}},
                                     {{"curves", Json::object()}}}) {
        Json copy = sheet;
        copy.update(invalid);
        rejects([&] { Take test(copy); });
    }
    for (auto invalid : vector<Json>{{{"$.q", {0, 0, 0, 0, 10000}}},
                                     {{"base.d", {0, 0, 0, 0, 0}}},
                                     {{".t", {0, 0, 0, 0}}},
                                     {{"base.q", {0, 0, 0, 0, 9000}}},
                                     {{"base.q", {0, 0, 0, 0, 10000, 1, 0, 0, 0, -10000}}},
                                     {{"base.s", {0, 1, 1, -1}}},
                                     {{"base.t", {0, 0, 0, -160001}}},
                                     {{"base.t", {1, 0, 0, 0}}},
                                     {{"base.s", {0, 1}}},
                                     {{"base.t", {0, 0, 0, 0, 0, 1, 1, 1}}},
                                     {{"base.t", {0, 0, 0, 0, 601, 1, 1, 1}}}}) {
        Json copy = sheet;
        copy["curves"] = invalid;
        rejects([&] { Take test(copy); });
    }
    auto middle = main->sample(1.5f);
    EXPECT(std::abs(middle["base"].shift.x - .5f) < 1e-6);
    EXPECT(std::abs(middle["base"].axis->q.y - .70710678f) < 1e-6);
    EXPECT(middle.studio == .2f && middle.light == .98f && middle.accent.y == .7f);
    cast::Pose base;
    base["wheel"].shift.y = 17;
    auto quiet = main->sample(8, true, base);
    EXPECT(quiet.light == 0 && quiet["wheel"].shift.y == 17 && quiet["base"].shift.x == .4f);
    EXPECT(main->sample(-1)["base"].shift.x == 0);
    sheet["loop"] = false;
    EXPECT(Take(sheet).sample(2)["base"].shift.x == 1);
    EXPECT(CueRequest::valid("A_Z0") && CueRequest::valid(string(64, '_')));
    for (auto bad : vector<string>{"", string(65, 'a'), "a/b", "x.cue", "bad-id", "雪", ".."}) {
        rejects([&] { CueRequest::parse({{"cue", bad}}); });
    }
    for (auto bad : vector<Json>{{{"cue", 1}},
                                 {{"prop", "stamp"}},
                                 {{"cue", "stamp"}, {"prop", "stamp"}},
                                 {{"cue", "win"}, {"propCue", "crownLift"}}})
        rejects([&] { CueRequest::parse(bad); });
    EXPECT(!CueRequest::parse(Json::object()));
    std::cout << "Motion v1 curves, bounded input, quaternion paths, channels and rig checks passed\n";

    Playback playback{Tracks{main, {}}, {}};
    Json events = Json::array();
    playback.committed("lead", 300, false, events);
    EXPECT(events.empty());
    playback.begin(1000000.);
    playback.begin(1000000.3);
    playback.committed("lead", 1000000.199999, false, events);
    EXPECT(events.size() == 1 && events[0][1].at("index") == 0);
    playback.committed("lead", 1000000.2, false, events);
    EXPECT(events.size() == 2 && events[1][0] == "castHit");
    Json expected = {{"slot", "lead"}, {"cue", "check"}, {"index", 1},      {"tick", 120},
                     {"hit", .2},      {"seconds", 1.},  {"reduced", false}};
    EXPECT(events[1][1] == expected);
    auto restored = playback;
    restored.committed("lead", 1000000.2, false, events);
    EXPECT(events.size() == 2);
    restored.committed("lead", 1000003.0, false, events);
    EXPECT(events.size() == 4 && events[2][1]["tick"] == 300 && events[3][1]["tick"] == 480);
    restored.committed("lead", 1000012., false, events);
    EXPECT(events.size() == 4 && !restored.pending());
    playback.committed("lead", 1000000.2, true, events);
    EXPECT(events.size() == 4 && !playback.pending());
    Playback reduced{Tracks{main, {}}, 0};
    auto preview = reduced;
    preview.committed("", 0, true, events);
    EXPECT(events.size() == 4);
    reduced.committed("hero", 0, true, events);
    reduced.committed("hero", 4, false, events);
    EXPECT(events.size() == 5 && events[4][1]["reduced"] && events[4][1]["index"] == 0);

    Stage stage({});
    Json hero = {{"action", "place"}, {"slot", "hero"},  {"model", "mascot"}, {"cue", "check"},
                 {"clip", "cheer"},   {"plane", "card"}, {"x", .5},           {"y", .5},
                 {"height", 170},     {"fill", .73}};
    stage.apply(hero, 0, false);
    auto saved = stage.snapshot();
    auto& actor = saved.actors.front();
    EXPECT(actor.awaiting());
    actor.playback = Playback{Tracks{main, {}}, 0};
    actor.job = 7;
    actor.contact = Actor::ContactFrame{.25, false};
    Stage replacement({});
    replacement.restore(saved);
    EXPECT(replacement.snapshot().actors[0].job == 0);
    replacement.committed(events);
    EXPECT(events.size() == 5);
    hero["x"] = .75;
    replacement.apply(hero, .5, false);
    auto moved = replacement.snapshot();
    EXPECT(moved.actors.front().playback->start == 0 && moved.actors.front().anchor.coordinate.x == .75f);
    auto malformed = hero;
    malformed["cue"] = "path/name";
    rejects([&] { replacement.apply(malformed, .6, false); });
    EXPECT(replacement.snapshot().actors.front().playback->start == 0);
    replacement.apply({{"action", "play"}, {"slot", "hero"}, {"clip", "cheer"}, {"cue", "check"}}, .7, false);
    EXPECT(replacement.snapshot().actors.front().awaiting());
    replacement.apply({{"action", "interact"}, {"slot", "hero"}, {"move", "lean"}, {"prop", "snowGauge"}}, .8,
                      false);
    EXPECT(!replacement.snapshot().actors.front().cue);
    hero["model"] = "cityBuffalo";
    replacement.apply(hero, 1, false);
    replacement.apply({{"action", "play"}, {"slot", "hero"}, {"cue", "drop"}}, 1.1, false);
    EXPECT(replacement.snapshot().actors.front().cue->name == "drop");
    replacement.apply({{"action", "clear"}}, 1.2, false);
    replacement.committed(events);
    EXPECT(events.size() == 5 && replacement.snapshot().actors.empty());
    // Interrupt an actual slot while two poses are visible. Inject a delay
    // between scheduling the new cue and accepting the worker's result.
    Stage rivals({});
    Json flex = {{"action", "place"},
                 {"slot", "rivals"},
                 {"model", "bearAvatar"},
                 {"clip", "wave"},
                 {"cue", "duelFlexBear"},
                 {"prop", "yetiAvatar"},
                 {"propCue", "rivalFlexYeti"},
                 {"plane", "card"},
                 {"x", .5},
                 {"y", .5},
                 {"height", 108},
                 {"fill", .73}};
    placementActions(hero, flex);
    rivals.apply(flex, 12, false);
    auto frame = rivals.snapshot();
    auto& left = frame.actors.front();
    auto right = std::make_shared<Take>(*main);
    right->name = "rivalFlexYeti";
    right->rig = "yetiAvatar";
    right->impacts.clear();
    left.playback = Playback{Tracks{main, right}, 12};
    left.blend(main->sample(.25f), 12.25, false);
    EXPECT(*left.partnerModel() == "yetiAvatar");
    EXPECT(left.partnerPose(12.25, false)["base"].shift.x == .25f);
    rivals.restore(std::move(frame));
    flex["x"] = .4;
    rivals.apply(flex, 12.3, false);
    auto placed = rivals.snapshot();
    EXPECT(placed.actors.front().playback->start == 12);
    EXPECT(placed.actors.front().anchor.coordinate.x == .4f);
    auto& queued = placed.actors.front();
    queued.contact = Actor::ContactFrame{12.4, false};
    queued.select(CueRequest{"duelShakeBear", "bearAvatar", "rivalShakeBear"}, true);
    EXPECT(queued.awaiting() && !queued.contact && !queued.playback);
    queued.job = 3;
    EXPECT((*queued.lastPose)["base"].shift.x == .25f);
    EXPECT(queued.partnerPose(12.9, false)["base"].shift.x == .25f);
    Stage rebuilding({});
    rebuilding.restore(placed);
    rebuilding.committed(events);
    EXPECT(events.size() == 5);
    auto loading = rebuilding.snapshot();
    auto& held = loading.actors.front();
    EXPECT(held.awaiting() && held.job == 0 && *held.partnerModel() == "yetiAvatar");
    EXPECT(held.partnerPose(14, false)["base"].shift.x == .25f);
    auto mirror = std::make_shared<Take>(*right);
    mirror->name = "rivalShakeBear";
    mirror->rig = "bearAvatar";
    held.transition();
    held.playback = Playback{Tracks{main, mirror}, 14};
    EXPECT(*held.partnerModel() == "bearAvatar");
    EXPECT(held.partnerPose(14.5, false)["base"].shift.x == .5f);
    held.select({});
    EXPECT(!held.partnerModel() && !held.partner);
    // A queued read, a dropped draw and a device restore cannot finish
    // the activity. Never put an unverified cue or user slot in telemetry.
    Json journal = Json::array();
    hero["model"] = "mascot";
    hero["slot"] = "hidden-slot";
    Stage traced({});
    traced.apply(hero, 10, false, &journal);
    EXPECT(journal.size() == 1 && journal[0][1]["properties"]["phase"] == "start");
    EXPECT(!journal[0][1]["properties"].contains("cue"));
    auto pending = traced.snapshot();
    auto& lead = pending.actors.front();
    lead.sampled(11, true);
    EXPECT(!lead.finish);
    lead.playback = Playback{Tracks{main, {}}, 10};
    lead.sampled(10.999, false);
    EXPECT(!lead.finish);
    lead.sampled(11, false);
    EXPECT(lead.finish && *lead.finish == 11);
    Stage resumed({});
    resumed.restore(pending);
    resumed.committed(journal);
    EXPECT(journal.size() == 1 && resumed.snapshot().actors.front().activity.has_value());
    // Updating geometry on every frame must move the actor without
    // acknowledging a new action or disturbing a restored take.
    hero["x"] = .34;
    resumed.apply(hero, 11.1, false, &journal);
    resumed.apply(hero, 11.1, false, &journal);
    EXPECT(journal.size() == 1 && resumed.snapshot().actors.front().anchor.coordinate.x == .34f);
    // A new fill target still gets a zero-duration acknowledgement.
    hero["fill"] = .21;
    resumed.apply(hero, 11.1, false, &journal);
    EXPECT(journal.size() == 3 && journal[1][1]["properties"]["phase"] == "start");
    EXPECT(journal[2][1]["properties"]["cue"] == "check" && journal[2][1]["properties"]["duration_ms"] == 0);
    for (int i = 1; i <= 68; ++i) {
        hero["y"] = .4 + .001 * i;
        hero["height"] = 170 + i;
        resumed.apply(hero, 11.1 + .001 * i, false, &journal);
    }
    auto updated = resumed.snapshot().actors.front();
    EXPECT(journal.size() == 3 && updated.anchor.coordinate.y == .468f && updated.anchor.height == 238);
    EXPECT(updated.level.target == .21f && updated.level.sample(11.17) != updated.level.target);
    EXPECT(updated.activity->began == 10 && updated.playback->start == 10);
    Json changes = Json::array();
    hero["plane"] = "globe";
    resumed.apply(hero, 11.17, false, &changes);
    resumed.apply(hero, 11.18, false, &changes);
    hero["allowCityOverlap"] = true;
    resumed.apply(hero, 11.19, false, &changes);
    resumed.apply(hero, 11.19, false, &changes);
    EXPECT(changes.size() == 4 && resumed.snapshot().actors.front().activity->began == 10);
    for (int i : {0, 2}) {
        EXPECT(changes[i][1]["properties"]["phase"] == "start");
        EXPECT(changes[i + 1][1]["properties"]["phase"] == "finish");
        EXPECT(changes[i + 1][1]["properties"]["duration_ms"] == 0);
    }
    auto invalid = hero;
    invalid["cue"] = "private/name";
    rejects([&] { resumed.apply(invalid, 11.2, false, &journal); });
    EXPECT(journal.size() == 4 && journal[3][1]["properties"]["action"] == "unknown");
    EXPECT(journal[3][1]["properties"]["phase"] == "reject" &&
           journal[3][1]["properties"]["model"] == "unknown");
    Json play = {{"action", "play"}, {"slot", "absent"}, {"clip", "wave"}};
    rejects([&] { resumed.apply(play, 11.3, false, &journal); });
    EXPECT(journal.size() == 5 && journal[4][1]["properties"]["action"] == "play");
    EXPECT(journal[4][1]["properties"]["phase"] == "reject" &&
           journal[4][1]["properties"]["model"] == "unknown");
    play["slot"] = "hidden-slot";
    resumed.apply(play, 11.4, false, &journal);
    EXPECT(journal.size() == 7 && journal[5][1]["properties"]["phase"] == "cancel");
    EXPECT(journal[5][1]["properties"]["cue"] == "check" &&
           journal[5][1]["properties"]["duration_ms"] == 1400);
    EXPECT(journal[6][1]["properties"]["phase"] == "start" && journal[6][1]["properties"]["clip"] == "wave");
    resumed.apply({{"action", "clear"}}, 11.45, false, &journal);
    EXPECT(journal.size() == 9 && journal[7][1]["properties"]["phase"] == "cancel");
    EXPECT(journal[8][1]["properties"]["model"] == "unknown" &&
           journal[8][1]["properties"]["phase"] == "finish");
    EXPECT(journal.dump().find("hidden-slot") == std::string::npos &&
           journal.dump().find("private") == std::string::npos);
    EXPECT(!resumed.hasForeground());
    std::cout << "Frame contacts, dropped samples, looping, quiet play, restart and restoration passed\n";
}
void failedAllocation() {
    auto allocate = [](VkResult status, unsigned* value) {
        *value = status == VK_SUCCESS ? 7 : 0xffffffff;
        return status;
    };
    unsigned handle = 0;
    EXPECT(createHandle(handle, allocate, VK_ERROR_OUT_OF_DEVICE_MEMORY) == VK_ERROR_OUT_OF_DEVICE_MEMORY);
    EXPECT(handle == 0);
    EXPECT(createHandle(handle, allocate, VK_SUCCESS) == VK_SUCCESS);
    EXPECT(handle == 7);
    EXPECT(createHandle(handle, allocate, VK_ERROR_DEVICE_LOST) == VK_ERROR_DEVICE_LOST);
    EXPECT(handle == 7);
    checkVk(VK_SUCCESS, "no error");
    for (auto result : {VK_ERROR_DEVICE_LOST, VK_ERROR_SURFACE_LOST_KHR}) {
        for (bool test : {false, true}) {
            try {
                checkVk(result, "study", test);
                EXPECT(false);
            } catch (const GraphicsLoss& loss) {
                EXPECT(loss.result == result && loss.simulated == test);
            }
        }
    }
    for (auto result :
         {VK_ERROR_OUT_OF_DATE_KHR, VK_ERROR_OUT_OF_DEVICE_MEMORY, VK_ERROR_FORMAT_NOT_SUPPORTED}) {
        try {
            checkVk(result, "other");
            EXPECT(false);
        } catch (const GraphicsLoss&) {
            EXPECT(false);
        } catch (const std::runtime_error&) {
            EXPECT(true);
        }
    }
}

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
void recovery() {
    auto scene = makeScene();
    auto state = scene.faultContext();
    EXPECT(state.size() == 4 && state.at("roster_size") == -1);
    EXPECT(state.at("bars") == 0 && state.at("foreground_cast") == false);
    scene.command("setBarValues", {{"cities", Json::array()}, {"animate", false}}, 0, 0);
    EXPECT(scene.faultContext().at("roster_size") == 0);

    cast::Stage first({});
    Json hero = {{"action", "place"}, {"slot", "lead"},   {"model", "mascot"},
                 {"clip", "landing"}, {"plane", "globe"}, {"x", .5},
                 {"y", .625},         {"height", 220},    {"fill", .73}};
    first.apply(hero, 5.25, false);
    first.apply({{"action", "score"}, {"slot", "lead"}}, 5.4, false);
    first.apply({{"action", "interact"}, {"move", "lean"}, {"prop", "snowGauge"}, {"slot", "lead"}}, 5.5,
                false);
    first.apply({{"action", "prepare"}, {"model", "cityBuffalo"}}, 5.5, false);
    auto saved = first.snapshot();
    EXPECT(saved.actors.size() == 1 && saved.actors[0].pending == cast::Move::lean);
    saved.resident.insert("mascot");
    saved.fallback.insert("cityChicago");
    first.apply({{"action", "clear"}}, 5.7, false);
    EXPECT(first.snapshot().actors.empty());
    for (int retry = 0; retry < 2; retry++) {
        cast::Stage replacement({});
        replacement.restore(saved);
        auto copy = replacement.snapshot();
        EXPECT(copy.resident == saved.resident && copy.fallback == saved.fallback);
        EXPECT(copy.queued.size() == 3 && copy.queued[0] == "mascot" && copy.queued[1] == "snowGauge");
        EXPECT(copy.queued.back() == "cityBuffalo" && !replacement.loaded());
        // Placements survive but no mesh from the lost device can be drawn.
        EXPECT(copy.actors.size() == 1 && !replacement.hasForeground());
        EXPECT(replacement.reservedLabelRows(Projection(Pose(0, 0, 1), phone)).size() == 1);
        const auto& actor = copy.actors[0];
        EXPECT(actor.slot == "lead" && actor.pending == cast::Move::lean);
        EXPECT(actor.motion.started == 5.25 && actor.motion.clip == cast::Clip::landing);
        EXPECT(actor.motion.shine(5.5) == saved.actors[0].motion.shine(5.5));
        EXPECT(actor.anchor.height == 220 && actor.level.target == .73f);
        saved = std::move(copy);
    }
    std::cout << "Typed device and surface loss, scene context and two cast restorations passed\n";
}
void cityPreview() {
    const auto& pieces = input.at("pieces");
    for (auto size : {V2{320, 568}, V2{375, 667}, V2{393, 852}, phone, V2{440, 956}, V2{874, 402}}) {
        V2 previous{};
        for (int i = 0; i <= 120; ++i) {
            float zoom = 1.92f + i / 120.f * (3.7f - 1.92f);
            Projection view(Pose(28, -81, zoom), size);
            auto toy = cast::Preview::anchor(view, "cityCincinnati");
            auto mascot = cast::Preview::anchor(view, "mascot");
            for (const auto& [name, fit] : cast::models) {
                auto stand = cast::Preview::anchor(view, name);
                const auto& expected = name.starts_with("city") || pieces.contains(name) ? toy : mascot;
                EXPECT(stand.plane == expected.plane && stand.height == expected.height &&
                       length(stand.coordinate - expected.coordinate) == 0);
            }
            auto point = toy.coordinate * size;
            auto r = cast::models.at("cityCincinnati").rect(point, toy.height);
            EXPECT(toy.plane == "card");
            EXPECT(r.x > 0 && r.y > 0);
            if (size.x < size.y) {
                EXPECT(r.y > std::min(166.f, size.y * .235f));
                EXPECT(r.y + r.w < size.y * .418f);
            }
            if (i) {
                EXPECT(point.x <= previous.x + .001f && length(point - previous) < 4);
            } else {
                EXPECT(mascot.plane == "globe");
                EXPECT(toy.coordinate.x == mascot.coordinate.x && toy.height <= mascot.height);
            }
            if (i == 120) {
                EXPECT(r.x + r.z < size.x * .42f);
                if (size.y >= 840) EXPECT(r.y + r.w < size.y * .30f);
            }
            previous = point;
        }
    }
    std::cout << "Every cast preview follows its anchor through focus on six layouts\n";
}

// Independent full-screen reference for the 256-row workload. Use the
// order statistic directly rather than the renderer's histogram loop.
Texture singleCloudPass(Gpu& gpu, Pixels source, bool regional) {
    if (!regional) {
        for (uint32_t y = 0; y < source.height; ++y) {
            auto row = source.data.data() + y * source.width;
            int a = row[4094], b = row[1];
            if (row[4095] >= 245) row[4095] = (2 * a + b) / 3;
            if (row[0] >= 245) row[0] = (a + 2 * b) / 3;
        }
    }
    std::array<float, 128> clear{};
    for (int i = 0; i < 128; ++i) {
        Bytes values;
        for (int y = i * 16; y < (i + 1) * 16; y += 4) {
            for (int x = 0; x < 4096; x += 16) {
                auto v = source.data[y * 4096 + x];
                if (v < 251) values.push_back(v);
            }
        }
        if (!values.empty()) {
            std::sort(values.begin(), values.end());
            clear[i] = values[values.size() / 10];
        }
    }
    std::array<float, 129> bands{};
    for (int i = 0; i < 128; ++i)
        bands[i] = (clear[std::max(0, i - 1)] + 2 * clear[i] + clear[std::min(127, i + 1)]) / 1020.f;
    bands.back() = regional;
    Bindings bindings;
    bindings.textures[0] = grayTexture(gpu, source);
    bindings.buffers[51] = gpu.uniform(bands);
    auto result = gpu.target(source.width, source.height, VK_FORMAT_R8_UNORM, 13);
    Targets target{};
    target.color = result;
    gpu.pass(target);
    gpu.draw({"cloudOptics"}, bindings);
    gpu.endPass();
    gpu.mipmaps(result);
    return result;
}

void cloudMips(const std::string& folder) {
    Gpu gpu;
    for (bool regional : {false, true}) {
        std::string name = regional ? "goes.jpg" : "infrared.jpg";
        std::ifstream file(folder + "/" + name, std::ios::binary);
        EXPECT(file.good());
        Bytes jpeg(std::istreambuf_iterator<char>(file), {});
        auto p = Pixels::decode(jpeg, 1, 4096, 2048);
        gpu.begin();
        auto tiled = clouds(gpu, p, regional);
        gpu.submit(true);
        gpu.begin();
        auto control = singleCloudPass(gpu, p, regional);
        EXPECT(control->mips == 13 && tiled->mips == 13);
        std::array<VkBufferImageCopy, 13> copies{};
        size_t bytes = 0;
        for (uint32_t level = 0; level < copies.size(); ++level) {
            auto& copy = copies[level];
            copy.bufferOffset = (bytes + 3) & ~size_t(3);
            copy.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, level, 0, 1};
            copy.imageExtent = {std::max(1u, p.width >> level), std::max(1u, p.height >> level), 1};
            bytes = copy.bufferOffset + copy.imageExtent.width * copy.imageExtent.height;
        }
        auto read = [&](const Texture& texture) {
            auto data = gpu.buffer(bytes, VK_BUFFER_USAGE_TRANSFER_DST_BIT);
            gpu.layout(texture, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
            vkCmdCopyImageToBuffer(gpu.cmd, texture->handle, texture->layout, data->handle, copies.size(),
                                   copies.data());
            return data;
        };
        auto a = read(tiled), b = read(control);
        gpu.submit(true);
        for (const auto& c : copies) {
            size_t size = c.imageExtent.width * c.imageExtent.height;
            EXPECT(std::memcmp(a->mapped + c.bufferOffset, b->mapped + c.bufferOffset, size) == 0);
        }
        EXPECT(*std::max_element(a->mapped, a->mapped + p.width * p.height) > 128);
        std::cout << name << " matched one full Vulkan pass at all 13 mips\n";
    }
}
void placedActors() {
    // Queue placements without reading assets. The reserve must already hold while a model is loading.
    cast::Stage cast({});
    Projection view(Pose(0, 0, 1), phone);
    Json hero = {{"action", "place"}, {"slot", "hero"},  {"model", "mascot"},
                 {"clip", "landing"}, {"plane", "card"}, {"x", .5},
                 {"y", .5},           {"height", 100},   {"fill", 0}};
    cast.apply(hero, 0, false);
    auto rows = cast.reservedLabelRows(view);
    EXPECT(rows.size() == 1);
    EXPECT(rows.front().x == phone.y / 2 - 165 && rows.front().y == phone.y / 2 + 25);
    for (auto invalid : Json::array({"true", 0, 1, 1.0, nullptr, Json::array()})) {
        auto bad = hero;
        bad["allowCityOverlap"] = invalid;
        bool rejected = false;
        try {
            cast.apply(bad, 0, false);
        } catch (const std::invalid_argument&) {
            rejected = true;
        }
        EXPECT(rejected && cast.reservedLabelRows(view).size() == 1);
    }
    auto behind = hero;
    behind["allowCityOverlap"] = true;
    cast.apply(behind, 0, false);
    cast.apply({{"action", "play"}, {"slot", "hero"}, {"clip", "dance"}}, 0, false);
    EXPECT(cast.reservedLabelRows(view).empty());
    cast.apply(hero, 0, false);
    auto prop = hero;
    prop.update({{"slot", "meter"}, {"model", "snowGauge"}, {"allowCityOverlap", false}});
    cast.apply(prop, 0, false);
    rows = cast.reservedLabelRows(view);
    EXPECT(rows.size() == 2 && rows.back().x == phone.y / 2 - 125);
    cast.pressure();
    EXPECT(cast.reservedLabelRows(view).size() == 2);
    cast.apply({{"action", "clear"}, {"slot", "meter"}}, 0, false);
    hero.update({{"plane", "location"}, {"x", 0}, {"y", 180}});
    cast.apply(hero, 0, false);
    EXPECT(cast.reservedLabelRows(view).empty());
    hero["y"] = 0;
    cast.apply(hero, 0, false);
    EXPECT(cast.reservedLabelRows(view).size() == 1);
    cast.apply({{"action", "clear"}}, 0, false);
    EXPECT(cast.reservedLabelRows(view).empty());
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
                const auto roof = points.at(0).at("y").get<float>();
                auto hidden = cities.anchors(view, list, true, {{roof + 44, roof + 45}});
                auto expected = points.at(0);
                expected["visible"] = false;
                EXPECT(hidden.at(0) == expected);
                auto clear = cities.anchors(view, list, true, {{roof - 45, roof - 44.25f}});
                EXPECT(clear.at(0) == points.at(0));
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
Json values(const Json& events, const char* event) {
    Json results = Json::array();
    for (const auto& item : events)
        if (item[0] == event) results.push_back(item[1]);
    return results;
}
Json drain(Scene& scene, const char* event) {
    return values(scene.takeEvents(), event);
}

Json tracked(const Json& events, std::string name) {
    Json found = Json::array();
    for (const auto& event : values(events, "telemetry")) {
        EXPECT(event.size() == 2 && event.contains("event") && event.contains("properties"));
        const auto& fields = event.at("properties");
        EXPECT(fields.is_object() && !fields.contains("slot"));
        for (const auto& field : fields)
            EXPECT(!field.is_null() && field.is_primitive());
        if (event.at("event") == "client.globe." + name) found.push_back(fields);
    }
    return found;
}

void nativeTelemetry() {
    auto scene = makeScene();
    scene.step(0, 0);
    scene.takeEvents();
    scene.command("sheetActive", true, 0, 0);
    scene.command("sheetActive", true, .1, 0);
    scene.command("sheetActive", false, .2, 0);
    auto sheets = tracked(scene.takeEvents(), "sheet_active");
    EXPECT(sheets.size() == 2 && sheets[0]["active"] == true && sheets[1]["active"] == false);
    scene.command("focus", 0, .3, 0);
    scene.step(.4, 0);
    scene.command("home", nullptr, .5, 0);
    scene.step(1.6, 0);
    auto flights = tracked(scene.takeEvents(), "flight");
    EXPECT(flights.size() == 4 && flights[0]["phase"] == "start" && flights[0]["city_id"] == "buffalo");
    EXPECT(flights[1]["phase"] == "cancel" && flights[1]["duration_ms"] == 200);
    EXPECT(flights[2]["phase"] == "start" && flights[3]["phase"] == "finish");
    scene.touch({{201, 330}, 0, 2, 1});
    scene.touch({{201, 330}, 120, 2.01, 2});
    scene.touch({{201, 330}, 50, 2.04, 2, 0, false, true});
    scene.step(2.05, 0);
    scene.touch({{226, 330}, 0, 2.07, 1});
    EXPECT(tracked(scene.takeEvents(), "gesture").empty());
    scene.touch({{}, 0, 2.12, 0});
    auto pinch = tracked(scene.takeEvents(), "gesture");
    EXPECT(pinch.size() == 1 && pinch[0]["kind"] == "pinch" && pinch[0]["fingers"] == 2);
    EXPECT(pinch[0]["rubber_band"] == true && pinch[0]["pinched"] == true);
    EXPECT(pinch[0]["duration_ms"] == 120 && pinch[0]["cancelled"] == false);
    EXPECT(pinch[0]["start_zoom"] > pinch[0]["end_zoom"]);
    scene.touch({{100, 200}, 0, 3, 1});
    scene.touch({{123, 215}, 0, 3.05, 1, 0, false, true});
    scene.pause(3.11);
    scene.touch({{}, 0, 3.13, 0, 0, true});
    auto pan = tracked(scene.takeEvents(), "gesture");
    EXPECT(pan.size() == 1 && pan[0]["kind"] == "pan" && pan[0]["cancelled"] == true);
    EXPECT(pan[0]["duration_ms"] == 110 && pan[0]["coast"] == false);
    scene.command("setBarValues", {{"cities", Json::array()}, {"bottomInset", 317}}, 4, 0);
    scene.touch({{160, 660}, 0, 4.1, 1});
    scene.touch({{}, 0, 4.2, 0});
    auto inset = tracked(scene.takeEvents(), "gesture");
    EXPECT(inset.size() == 1 && inset[0]["target"] == "inset" && !scene.camera.held);
    auto spin = makeScene();
    spin.step(0, 0);
    spin.takeEvents();
    spin.touch({{201, 330}, 100, 1, 2});
    spin.touch({{201, 330}, 100, 1.02, 2, pi, false, true});
    spin.touch({{}, 0, 1.03, 0});
    auto reversed = tracked(spin.takeEvents(), "gesture");
    EXPECT(reversed.size() == 1 && reversed[0]["rotated"] == false && reversed[0]["pinched"] == false);
    spin.touch({{201, 330}, 100, 2, 2});
    spin.touch({{226, 330}, 104, 2.04, 2, pi + .12f, false, true});
    spin.touch({{226, 330}, 0, 2.06, 1});
    EXPECT(tracked(spin.takeEvents(), "gesture").empty());
    spin.touch({{}, 0, 2.09, 0});
    auto twist = tracked(spin.takeEvents(), "gesture");
    EXPECT(twist.size() == 1 && twist[0]["kind"] == "rotate" && twist[0]["fingers"] == 2);
    EXPECT(twist[0]["rotated"] == true && twist[0]["panned"] == true && twist[0]["pinched"] == true);
    EXPECT(twist[0]["end_bearing"] == 0 && !twist[0].contains("city_id"));
    auto boundary = makeScene(Json::array({37, -138, 1}));
    boundary.step(0, 0);
    boundary.takeEvents();
    boundary.touch({{108, 320}, 0, 1, 1});
    for (int i = 1; i <= 36; ++i) {
        double t = 1 + i / 60.;
        boundary.touch({{108.f + i * 4.5f, 320}, 0, t, 1, 0, false, true});
        boundary.step(t, 0);
    }
    boundary.touch({{}, 0, 1.61, 0});
    auto radar = tracked(boundary.takeEvents(), "gesture");
    EXPECT(radar.size() == 1 && radar[0]["radar_changed"] == true);
    std::cout
        << "Committed gestures, cancelled pause, inset, flight interruption and sheet transitions passed\n";
}

void renderTelemetry() {
    auto scene = makeScene();
    auto first = scene.step(0, 0);
    scene.committed(first, 3);
    scene.takeEvents();
    scene.power(0, false, 60, 0);
    scene.power(-1, false, 60, .1);
    scene.power(0, false, 60, .15);
    EXPECT(tracked(scene.takeEvents(), "thermal_changed").empty());
    scene.power(1, false, 60, .16);
    scene.step(.16, 0);
    scene.power(2, false, 60, .17);
    scene.step(.17, 0);
    scene.power(3, false, 60, .18);
    scene.command("quality", "efficient", .2, 0);
    auto changed = scene.step(.2, 0);
    auto status = scene.takeEvents();
    EXPECT(tracked(status, "quality_changed").empty()); // No submitted image yet.
    auto thermal = tracked(status, "thermal_changed");
    EXPECT(thermal.size() == 2 && thermal[0]["from"] == 0 && thermal[0]["to"] == 1);
    EXPECT(thermal[1]["from"] == 1 && thermal[1]["to"] == 2);
    scene.committed(changed, 3);
    for (int i = 3; i <= 12; ++i)
        scene.committed(scene.step(i * .1, 0), 3);
    auto quality = tracked(scene.takeEvents(), "quality_changed");
    EXPECT(quality.size() == 2 && quality[0]["mode"] == "efficient");
    EXPECT(quality[0]["from"] == "3x" && quality[0]["to"] == "3x_sky2x");
    EXPECT(quality[1]["from"] == "3x_sky2x" && quality[1]["to"] == "3x_scene2x");
    scene.committed(scene.step(1.3, 0), 2);
    scene.committed(scene.step(1.4, 0), 2.1);
    scene.command("quality", "full", 1.5, 0);
    scene.committed(scene.step(1.5, 0), 2);
    auto density = tracked(scene.takeEvents(), "quality_changed");
    EXPECT(density.size() == 2 && density[0]["to"] == "2x");
    EXPECT(density[1]["from"] == "2x" && density[1]["to"] == "2x" && density[1]["mode"] == "full");

    scene.power(0, false, 60, 1.6);
    for (int i = 0; i <= 600; ++i) {
        double time = 2. + i / 60.;
        scene.pacing.update(time, true, false);
        scene.frameBudget(time, i != 40, i == 80 ? 24 : 2, i == 40 ? 0 : 60);
        if (i == 599) EXPECT(tracked(scene.takeEvents(), "frame_budget").empty());
    }
    auto report = tracked(scene.takeEvents(), "frame_budget");
    EXPECT(report.size() == 1 && report[0]["duration_ms"] == 10000 && report[0]["frames"] == 600);
    EXPECT(report[0]["over_budget"] == 1 && report[0]["missed"] == 1 && report[0]["max_ms"] == 16.667);
    EXPECT(report[0]["requested_hz"] == 60 && report[0]["thermal"] == 0 && report[0]["gpu_ms"] == 2.037);
    scene.pause(13);
    for (int i = 0; i < 660; ++i) {
        double time = 14. + i / 60.;
        scene.pacing.update(time, false, false);
        scene.frameBudget(time, true, 0, 0);
    }
    EXPECT(tracked(scene.takeEvents(), "frame_budget").empty());
    // Five active seconds on either side of a background gap. A rate
    // switch must not add missed frames, a skipped submit must.
    scene.command("sheetActive", true, 25, 0);
    scene.pacing.rate = 30;
    for (int i = 0; i <= 150; i++)
        scene.frameBudget(25. + i / 30., true, 0, 0);
    scene.pause(31);
    auto sheet = tracked(scene.takeEvents(), "sheet_active");
    EXPECT(sheet.size() == 2 && sheet[0]["active"] == true && sheet[1]["active"] == false);
    scene.command("sheetActive", true, 125, 0);
    for (int i = 0; i <= 300; i++) {
        if (i == 1) scene.pacing.rate = 60;
        if (i == 100) continue;
        scene.frameBudget(125. + i / 60., i != 60, i == 55 ? 10 : 0, 120);
    }
    auto split = tracked(scene.takeEvents(), "frame_budget");
    EXPECT(split.size() == 1 && split[0]["duration_ms"] == 10000 && split[0]["missed"] == 2);
    EXPECT(split[0]["over_budget"] == 1 && split[0]["gpu_ms"] == 10 && split[0]["max_ms"] == 33.333);
    std::cout << "Submitted density, thermal classes, active callbacks, GPU completion rates and paused "
                 "windows passed\n";
}

void tileTelemetry() {
    auto bytes = [](const std::string& s) { return Bytes(s.begin(), s.end()); };
    auto coverage = Tiles::coverage(bytes(input.at("coverage").get<std::string>()));
    EXPECT(coverage && coverage->count() == 63);
    EXPECT(Tiles::coverage(bytes("[1.0,1e1,71]")) == Tiles::coverage(bytes("[1,10,71]")));
    for (auto invalid : {"", "[]", "true", "null", "[1,1]", "[-1]", "[72]", "[0.5]", "[18446744073709551615]",
                         "[true]", "[1,]", "[\"a\"]"})
        EXPECT(!Tiles::coverage(bytes(invalid)));
    EXPECT(!Tiles::coverage(bytes("[0]" + std::string(1022, ' '))));
    Tiles missing([](const auto&) -> Bytes { throw std::runtime_error("missing"); });
    EXPECT(missing.invalidIndex);
    for (int i = 0; i < 72; ++i) {
        V2 center{float(i % 12) + .5f, float(i / 12) + .5f};
        auto keys = Tiles::keys(center, coverage);
        EXPECT(Tiles::keys(center).front() == i);
        auto found = std::find(keys.begin(), keys.end(), i) != keys.end();
        EXPECT(input.at("tiles").at(i) == found);
        for (int key : keys)
            EXPECT(input["tiles"][key] == true);
    }
    auto scene = makeScene();
    scene.loadFailed("slot", "decode", 0);
    scene.loadFailed("wind", "https", 0);
    scene.loadFailed("tile_gibs", "rate_limit", 0, 6);
    scene.loadFailed("tile_eox", "timeout", .1);
    scene.loadFailed("tile_gibs", "rate_limit", .2);
    scene.loadFailed("tile_local", "decode", .3, 2);
    auto first = tracked(scene.takeEvents(), "load_failed");
    EXPECT(first.size() == 3 && first[0]["source"] == "tile_gibs" && first[0]["count"] == 1);
    EXPECT(first[1]["source"] == "tile_eox" && first[2]["source"] == "tile_local");
    scene.step(9.999, 0);
    EXPECT(tracked(scene.takeEvents(), "load_failed").empty());
    scene.step(10, 0);
    auto trailing = tracked(scene.takeEvents(), "load_failed");
    EXPECT(trailing.size() == 2 && trailing[0]["source"] == "tile_gibs" && trailing[0]["count"] == 6);
    EXPECT(trailing[1]["source"] == "tile_local" && trailing[1]["count"] == 1);
    for (int fault : {0, 1}) {
        scene.loadFailed("clouds", "decode", 11, 3);
        if (fault)
            scene.interrupted();
        else
            scene.pause(12);
        auto all = tracked(scene.takeEvents(), "load_failed");
        EXPECT(all.size() == 2 && all[0]["count"] == 1 && all[1]["count"] == 2);
    }
    std::cout
        << "All 72 coverage decisions, first and trailing failures, pause and device-loss flush passed\n";
}

void globeTouches() {
    auto scene = makeScene();
    Json lineup = Json::array();
    for (int i = 0; i < 16; ++i)
        lineup.push_back({{"id", catalog[i].id},
                          {"readings", {{"rain", input["sample"][catalog[i].name]["rain"]["week"]}}}});
    scene.command("setBarValues", {{"cities", lineup}, {"animate", false}}, 0, 0);
    scene.command("pose", "home", 0, 0);
    for (int i = 0; i <= 240; ++i)
        scene.step(i / 120., 0);
    auto poses = drain(scene, "anchors");
    EXPECT(!poses.empty() && poses.back().size() == 16);
    auto roof = poses.back().at(14);
    EXPECT(roof["visible"] == true && roof["id"] == "bangor");
    V2 point{roof.at("x").get<float>(), roof.at("y").get<float>() + 5};
    V2 water{201, 626};
    auto tap = [&](V2 where, double t, double duration = .05, bool cancel = false) {
        scene.touch({where, 0, t, 1});
        scene.touch({{}, 0, t + duration, 0, 0, cancel});
        EXPECT(!scene.camera.held);
        return scene.takeEvents();
    };
    auto first = tap(point, 2.1);
    EXPECT(tracked(first, "gesture").empty());
    scene.step(2.439, 0);
    EXPECT(tracked(scene.takeEvents(), "gesture").empty());
    scene.step(2.441, 0);
    auto firstTap = tracked(scene.takeEvents(), "gesture");
    EXPECT(firstTap.size() == 1 && firstTap[0]["target"] == "bar" && firstTap[0]["city_id"] == "bangor");
    EXPECT(firstTap[0]["fingers"] == 1 && firstTap[0]["duration_ms"] == 50);
    EXPECT(values(first, "city").size() == 1 && scene.cities.selected == 14);
    EXPECT(values(first, "_haptic").size() == 1);
    auto repeat = tap(point, 2.7);
    EXPECT(tracked(repeat, "gesture").empty());
    scene.step(3.05, 0);
    auto repeated = tracked(scene.takeEvents(), "gesture");
    EXPECT(repeated == firstTap);
    EXPECT(values(repeat, "city").empty() && values(repeat, "_haptic").empty());
    EXPECT(scene.cities.selected == 14);
    auto clear = tap(water, 3.2);
    EXPECT(tracked(clear, "gesture").empty());
    scene.step(3.55, 0);
    EXPECT(tracked(scene.takeEvents(), "gesture").at(0)["target"] == "empty");
    EXPECT(values(clear, "city").size() == 1 && values(clear, "city").front()["index"] == -1);
    EXPECT(scene.cities.selected == -1);
    EXPECT(values(tap(water, 3.7), "city").empty());
    EXPECT(values(tap(point, 4.2, .37), "city").empty());
    EXPECT(values(tap(point, 4.7, .05, true), "city").empty());
    scene.touch({point, 0, 5, 1});
    scene.pause(5.01);
    scene.touch({{}, 0, 5.02, 0});
    EXPECT(!scene.camera.held && scene.cities.selected == -1 && drain(scene, "city").empty());
    scene.command("clean", nullptr, 5.1, 0);
    EXPECT(values(tap(point, 5.2), "showControls").size() == 1 && scene.cities.selected == -1);
    const float zoom = scene.camera.pose().zoom;
    tap(water, 6);
    tap(water, 6.4); // outside the double tap interval
    for (int i = 0; i < 120; ++i)
        scene.step(6.46 + i / 120., 0);
    EXPECT(fabsf(scene.camera.pose().zoom - zoom) < .0001f);
    scene.takeEvents();
    EXPECT(tracked(tap(water, 7.6), "gesture").empty());
    auto doubleTap = tap(water, 7.78);
    auto combined = tracked(doubleTap, "gesture");
    EXPECT(combined.size() == 1 && combined[0]["kind"] == "double_tap");
    EXPECT(combined[0]["duration_ms"] == 230 && combined[0]["coast"] == false);
    EXPECT(tracked(doubleTap, "flight").at(0)["source"] == "double_tap");
    for (int i = 0; i < 180; ++i)
        scene.step(7.84 + i / 120., 0);
    EXPECT(fabsf(scene.camera.pose().zoom - 2.35f * zoom) < .0001f);
    EXPECT(tracked(scene.takeEvents(), "gesture").empty());
    std::cout
        << "Selection, repeat, clear, miss, hold, cancellation, pause, controls and double tap passed\n";
}

void duelMotion() {
    auto scene = makeScene();
    scene.command("offset", Json::array({.04, -.02}), 0, 0);
    for (int i = 0; i <= 120; ++i)
        scene.step(i / 120., 0);
    auto before = scene.camera.projection();
    scene.takeEvents();
    scene.command("focusPair", request(0, 10), 1., 0);
    auto entering = scene.takeEvents();
    EXPECT(values(entering, "_haptic").size() == 1);
    auto start = tracked(entering, "duel");
    EXPECT(start.size() == 1 && start[0]["source"] == "button" && start[0]["phase"] == "enter");
    for (int i = 120; i <= 155; ++i)
        scene.step(i / 120., 0);
    EXPECT(drain(scene, "pair").empty());
    scene.command("focusPair", request(6, 12), 1.3, 0);
    auto replaced = scene.takeEvents();
    EXPECT(values(replaced, "_haptic").size() == 1);
    auto change = tracked(replaced, "duel");
    EXPECT(change.size() == 2 && change[0]["source"] == "replace" && change[1]["source"] == "replace");
    EXPECT(change[0]["phase"] == "exit" && change[0]["left_id"] == "buffalo");
    EXPECT(change[1]["phase"] == "enter" && change[1]["left_id"] == "chicago");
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
    scene.touch({{}, 0, 7.11, 0});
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
    scene.step(9, 0);
    scene.touch({{201, 430}, 140, 9.01, 2});
    scene.touch({{201, 430}, 84, 9.02, 2, 0, false, true});
    scene.step(9.03, 0);
    EXPECT(!scene.duel);
    scene.touch({{201, 430}, 80, 9.04, 2, 0, false, true});
    scene.touch({{201, 430}, 65, 9.05, 2, 0, false, true});
    scene.touch({{169, 430}, 0, 9.06, 1});
    EXPECT(!scene.camera.held);
    scene.touch({{}, 0, 9.07, 0});
    auto finished = scene.takeEvents();
    auto exit = tracked(finished, "duel");
    auto pinch = tracked(finished, "gesture");
    EXPECT(exit.size() == 3 && exit[0]["phase"] == "settled" && exit[1]["phase"] == "exit");
    EXPECT(exit[1]["source"] == "pinch" && exit[2]["phase"] == "cleared");
    EXPECT(pinch.size() == 1 && pinch[0]["duel"] == true && pinch[0]["pinch_exit"] == true);
    auto restored = scene.step(9.08, 0).view;
    EXPECT(length(restored.eye - before.eye) < .0001f);
    scene.touch({{169, 430}, 0, 9.09, 1});
    EXPECT(scene.camera.held);
    scene.touch({{}, 0, 9.10, 0, 0, true});
    std::cout << "Retarget, pinch threshold, twist, pitch, haptics, saved pose "
                 "and 220 ms dissolve passed\n";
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
    EXPECT(tracked(scene.takeEvents(), "weather_shown").empty());
    scene.committed(last, 3);
    scene.committed(last, 3);
    auto shown = tracked(scene.takeEvents(), "weather_shown");
    EXPECT(shown.size() == 2 && shown[0]["city_id"] == "buffalo");
    EXPECT(shown[0]["effect"] == "snow" && shown[1]["effect"] == "lightning");
    auto center = last.view.center;
    scene.command("sheetActive", true, 1.3, 0);
    last = scene.step(1.3, 0);
    EXPECT(last.air.clouds == 1 && last.air.drops > 0);
    auto half = scene.step(1.37, 0);
    EXPECT(half.air.cells.size() == 1 && fabsf(half.air.cells.front().levels.w - .5f) < .01f);
    last = scene.step(1.44, 0);
    EXPECT(last.air.clouds == 0 && last.air.drops == 0 && last.air.rendered == 1);
    scene.committed(last, 3);
    EXPECT(tracked(scene.takeEvents(), "weather_shown").empty());
    SceneFrame hidden;
    scene.committed(hidden, 3);
    scene.committed(last, 3);
    EXPECT(tracked(scene.takeEvents(), "weather_shown") == shown);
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
    std::cout << "140 ms weather fade, re-entry, cancelled thunder, pause and "
                 "bottom inset passed\n";
}
void lightingAndClock() {
    auto app = makeScene();
    app.pacing.maximum = 120;
    app.step(0, 0);
    app.command("rosters", nullptr, 1, 0);
    app.command("stations", Json::array(), 1, 0);
    app.command("sheetActive", false, 1, 0);
    app.step(1, 0);
    EXPECT(!app.pacing.active() && app.pacing.rate == 30);
    app.command("weatherReplay", true, 2, 0);
    app.step(2, 0);
    EXPECT(app.pacing.active() && app.pacing.rate == 120);
    for (int i = 0; i < 11 * 8; ++i)
        app.pacing.observe(8, 2.1, 120);
    EXPECT(app.pacing.pressure());
    app.step(2.1, 0);
    EXPECT(app.scenery.level() == 0 && app.weather.pressure); // Fixture explicitly requests Full.
    app.command("quality", "automatic", 2.11, 0);
    app.step(2.11, 0);
    EXPECT(app.scenery.level() == 1 && !app.pacing.pressure() && !app.weather.pressure);
    app.step(2.2, 0, true);
    EXPECT(app.weather.pressure);
    Scenery scenery;
    auto light = [&](double time, int thermal, float zoom = 1) {
        return scenery.update(time, thermal, "automatic", false, false, zoom, zoom, false, false, false);
    };
    EXPECT(light(0, 1).sky == 0);
    EXPECT(fabsf(light(.18, 1).sky - .5f) < .0001f);
    EXPECT(light(.36, 1).sky == 1);
    EXPECT(light(1.35, 1).ground == 0);
    EXPECT(light(1.37, 1).ground == 0);
    EXPECT(fabsf(light(1.52, 1).ground - .5f) < .0001f);
    EXPECT(light(1.68, 1).ground == 1);
    EXPECT(light(1.70, 1, 14).ground == 0);
    EXPECT(light(2.1, 1, 6.8f).ground == 0);
    EXPECT(light(2.2, 1, 6.4f).ground == 0);
    EXPECT(light(2.6, 0).ground == 1);
    EXPECT(light(47.59, 0).ground == 1);
    EXPECT(light(47.61, 0).sky == 1);
    EXPECT(light(47.93, 0).ground == 0);
    EXPECT(light(47.95, 0).sky == 1);
    EXPECT(light(48.32, 0).sky == 0);
    Scenery game(true);
    auto tick = [&](double time, float zoom, bool pan) {
        return game.update(time, 0, "automatic", false, true, zoom, zoom, pan, false, false);
    };
    EXPECT(tick(0, 1, false).compact);
    EXPECT(tick(.033, 2, true).viewport < 1);
    EXPECT(tick(.066, 2, true).viewport == .625f);
    EXPECT(tick(.1, 7, true).compact);
    EXPECT(!tick(.2, 7, false).compact);
    EXPECT(!tick(.3, 6.5f, false).compact);
    EXPECT(tick(.4, 6.4f, false).compact);
    Pacing c;
    c.maximum = 120;
    c.update(0, true, false);
    EXPECT(c.rate == 120);
    for (int i = 0; i < 11 * 8; ++i)
        c.observe(8, .1, 120);
    EXPECT(c.pressure());
    c.update(.2, false, true);
    EXPECT(c.rate == 30);
    c.update(.3, true, false);
    EXPECT(c.rate == 120);
    c.power(0, true, 120, 1);
    c.update(1, true, false);
    EXPECT(c.rate == 60);
    c.update(1.9, false, false);
    EXPECT(c.rate == 20);
    c.power(3, true, 120, 2);
    c.update(2, false, false);
    EXPECT(c.rate == 15);
    c.power(4, true, 120, 2.1);
    c.update(2.1, true, false);
    EXPECT(c.rate == 30);
    // A fair start, a tap, resuming, or a cheaper tier cannot bypass the
    // cap. Even a one-notification warm interval resets the cool deadline.
    auto limits = makeScene();
    auto edge = [&](int from, int to, const char* reason, int heat, bool saver, bool active) {
        auto rows = tracked(limits.takeEvents(), "rate_changed");
        Json wanted = {{"from_hz", from}, {"to_hz", to},        {"reason", reason},
                       {"thermal", heat}, {"low_power", saver}, {"active", active}};
        EXPECT(rows == Json::array({wanted}));
    };
    limits.power(0, false, 120, 0);
    limits.step(0, 0);
    edge(60, 120, "active", 0, false, true);
    limits.power(1, false, 120, .01);
    edge(120, 60, "thermal", 1, false, true);
    limits.power(2, false, 120, .02);
    limits.power(3, false, 120, .03);
    EXPECT(tracked(limits.takeEvents(), "rate_changed").empty());
    limits.power(4, false, 120, .04);
    edge(60, 30, "thermal", 3, false, true);
    limits.step(1, 0);
    edge(30, 15, "idle", 3, false, false);
    limits.power(0, false, 120, 1.01);
    limits.pacing.wake(1.02);
    limits.step(1.02, 0);
    edge(15, 60, "recovery", 0, false, true);
    limits.power(0, true, 120, 1.1);
    limits.step(2, 0);
    edge(60, 20, "idle", 0, true, false);
    limits.pacing.wake(2.1);
    limits.step(2.1, 0);
    edge(20, 60, "low_power", 0, true, true);
    limits.power(0, false, 90, 2.2);
    limits.step(3, 0);
    edge(60, 30, "idle", 0, false, false);
    limits.pacing.wake(3.1);
    limits.step(3.1, 0);
    edge(30, 60, "display", 0, false, true);

    auto windows = [](Pacing& clock, int count, double end, double cost, int hz = 60) {
        for (int i = count - 1; i >= 0; --i)
            for (int frame = 0; frame < 8; ++frame)
                clock.observe(cost, end - i * .13, hz);
        return clock.request(true);
    };
    Pacing warm;
    warm.power(1, false, 120, 0);
    EXPECT(!warm.request(true) && warm.rate == 60);
    windows(warm, 20, 4, 1);
    EXPECT(warm.rate == 60 && !warm.pressure());
    warm.power(0, false, 120, 5);
    EXPECT(!windows(warm, 12, 34.99, 7.5));
    warm.power(2, false, 120, 35);
    warm.power(0, false, 120, 35.01);
    EXPECT(!windows(warm, 12, 65, 7.5));
    // Each disruption invalidates the recent run of eligible completions.
    warm.missedSubmission();
    EXPECT(!windows(warm, 11, 66.5, 7.5));
    EXPECT(!windows(warm, 11, 68.2, 7.5)); // 400 ms gap
    EXPECT(!windows(warm, 1, 68.3, 7.501));
    EXPECT(!windows(warm, 11, 69.8, 7.5));
    EXPECT(!windows(warm, 1, 69.8, 7.5)); // Duplicate callback timestamp
    EXPECT(!windows(warm, 10, 71.1, 7.5));
    warm.suspend();
    EXPECT(!warm.request(true) && warm.rate == 60);
    EXPECT(!windows(warm, 11, 72.6, 7.5));
    Scenery target;
    warm.lighting(target, 72.65, "efficient", false, 1, 1, true, false, false);
    EXPECT(!windows(warm, 11, 74.1, 7.5));
    EXPECT(!windows(warm, 1, 74.2, 5, 120)); // Stale in-flight work
    auto restored = windows(warm, 1, 74.3, 7.5);
    EXPECT(restored && restored->to == 120 && std::string_view(restored->reason) == "headroom");

    // Eight cold windows and sixteen late windows trigger a nominal drop.
    // Verify exponential retry and a full thirty healthy windows to reset it.
    double t = 80;
    for (double delay : {4., 12., 36., 60., 4.}) {
        EXPECT(!windows(warm, 23, t, 10, 120));
        auto fall = windows(warm, 1, t + .1, 10, 120);
        EXPECT(fall && fall->to == 60 && std::string_view(fall->reason) == "gpu_pressure");
        if (delay == 60.) {
            warm.power(1, false, 120, t + 1);
            warm.power(0, false, 120, t + 2);
        }
        EXPECT(!windows(warm, 12, t + delay, 7.5));
        EXPECT(windows(warm, 1, t + delay + .2, 7.5) && warm.rate == 120);
        t += delay + 4;
        if (delay == 60.) {
            EXPECT(!windows(warm, 38, t + 2, 6, 120));
            warm.suspend();
            EXPECT(!warm.request(true));
            t += 6;
        }
    }
    std::cout << "Lighting transitions, close-zoom hysteresis, compact surface "
                 "and power states passed\n";
}
void probes() {
    auto scene = makeScene();
    Probe study(false, Cities::orbit, 0, true);
    Camera test(Cities::orbit, 0);
    std::string sequence;
    for (int i = 0; i < 1050; ++i) {
        if (auto cue = study.stepBars(test, i / 60.)) {
            sequence += std::string(metrics[cue->first]) + "/" + cue->second + " ";
        }
    }
    EXPECT(sequence == "rain/week rain/week snow/week snow/season temperature/season rain/season rain/week ");
    scene.command("measure", "route", 0, 0);
    EXPECT(scene.probe && !scene.probe->manual);
    for (int i = 0; i < 1050; ++i) {
        double now = i / 60.;
        auto f = scene.step(now, 0);
        EXPECT(std::isfinite(f.pose.zoom));
        scene.probe->submit(now, now + .003, 4., 60);
    }
    scene.step(17.5, 0);
    auto report = drain(scene, "_report");
    EXPECT(report.size() == 1);
    auto summary = report.front().at("totals");
    EXPECT(summary.at("submitted") == 960);
    EXPECT(summary.at("presentFPS") == 0);
    EXPECT(summary.at("gpuMS").at("p95") == 4);
    EXPECT(summary.at("inputToCommitMS").at("count") == 0);
    EXPECT(!scene.probe && !scene.camera.held);
    scene.command("measure", "touch", 20, 0);
    EXPECT(scene.probe && scene.probe->manual);
    scene.probe->move(21.6);
    scene.probe->submit(21.61, 21.614, 0, 60);
    EXPECT(scene.probe->result()["totals"]["inputToCommitMS"]["p50"] == 14);
    scene.command("cancelMeasure", nullptr, 22, 0);
    EXPECT(!scene.probe);
    scene.command("measure", "route", 23, 0);
    scene.touch({{160, 360}, 0, 23.1, 1});
    EXPECT(!scene.probe);
    EXPECT(drain(scene, "_report").front().is_null());
    std::cout << "Probe route, manual input, cancellation and separate "
                 "submission statistics passed\n";
}
} // namespace
int main(int argc, char** argv) {
    try {
        EXPECT(argc == 2 || argc == 3);
        input = Json::parse(std::ifstream(argv[1]));
        catalog = append({}, input.at("cities"));
        decodeBounds();
        motionReader();
        failedAllocation();
        recovery();
        if (argc == 3) cloudMips(argv[2]);
        cityPreview();
        placedActors();
        bars();
        geometry();
        nativeTelemetry();
        renderTelemetry();
        tileTelemetry();
        globeTouches();
        duelMotion();
        sheet();
        lightingAndClock();
        probes();
        std::cout << "Passed " << checks << " native assertions\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "FAIL " << e.what() << "\n";
        return 1;
    }
}
