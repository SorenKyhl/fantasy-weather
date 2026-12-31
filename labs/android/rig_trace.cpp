#include "cast/cue.hpp"
#include <cstdio>
#include <cstring>
#include <fstream>

using namespace earth::cast;
using earth::Bytes;
using earth::V4;

// Match Studio's support vertex on the two-weight CST1 skin. The drop
// avatar has one free hand. The other hand always holds its canopy.
struct Finger {
    V4 p{0, 0, 0, 1};
    int first, second;
    float weight;
    V4 point(const vector<Mat>& transforms) const {
        auto v = transforms[first] * p;
        return weight == 1 ? v : v * weight + (transforms[second] * p) * (1 - weight);
    }
};

static vector<Finger> glove(const Mesh& mesh, string_view joint) {
    vector<Finger> result;
    const auto& data = mesh.vertices;
    for (size_t i = 0; i < data.size(); i += 48) {
        if (mesh.joints.at(data[i + 32]).name != joint) continue;
        earth::validate(!data[i + 38] && !data[i + 39]);
        Finger f;
        std::memcpy(&f.p, data.data() + i, 12);
        f.first = data[i + 32];
        f.second = data[i + 33];
        f.weight = data[i + 36] / 255.f;
        result.push_back(f);
    }
    earth::validate(!result.empty());
    return result;
}

// Exercise the actual asset-worker lookup, including all rejected requests.
// Keep model loading outside the rejection path so a missing CST1 fails the run.
static void rivals(const earth::Reader& read, const char* path) {
    std::map<string, Rig> rigs;
    CueLibrary library(read);
    earth::Json results = earth::Json::array();
    for (const auto& command : earth::Json::parse(std::ifstream(path))) {
        const string model = command.at("model");
        if (!rigs.contains(model)) rigs[model] = Package::load(read, model).mesh.joints;
        Tracks pair;
        try {
            auto request = CueRequest::parse(command).value();
            pair = library.load(request, model, rigs.at(model));
        } catch (const std::exception&) {
            results.push_back(nullptr);
            continue;
        }
        earth::validate(pair.primary && pair.companion);
        const auto& left = *pair.primary;
        const auto& right = *pair.companion;
        if (!rigs.contains(right.rig)) rigs[right.rig] = Package::load(read, right.rig).mesh.joints;
        right.check(right.rig, rigs.at(right.rig));
        earth::validate(right.impacts.empty() && left.impacts.size() == 1);
        earth::Json hits = earth::Json::array();
        int tick = left.impacts.front();
        for (bool reduced : {false, true}) {
            Playback clock{pair};
            clock.begin(17);
            if (!reduced) {
                clock.committed("rivals", 17 + (tick - 1) / 600., false, hits);
                earth::validate(hits.empty());
            }
            clock.committed("rivals", 17 + (reduced ? 0 : tick) / 600., reduced, hits);
            earth::validate(hits.size() == (reduced ? 2u : 1u));
            clock.committed("rivals", 23, false, hits);
        }
        results.push_back(earth::Json::array({left.name, left.rig, right.name, right.rig, hits}));
    }
    std::puts(results.dump().c_str());
}

int main(int argc, char** argv) {
    try {
        const bool cues = argc == 4 && string_view(argv[2]) == "--cues";
        const bool pairs = argc == 4 && string_view(argv[2]) == "--rivals";
        if (!cues && !pairs && size_t(argc) != models.size() + 2)
            throw std::invalid_argument("Wrong cast package count");
        auto load = [&](const string& path) {
            std::ifstream in(string(argv[1]) + "/" + path, std::ios::binary | std::ios::ate);
            if (!in) throw std::invalid_argument(path);
            Bytes data(in.tellg());
            in.seekg(0);
            in.read(reinterpret_cast<char*>(data.data()), data.size());
            return data;
        };
        if (pairs) {
            rivals(load, argv[3]);
            return 0;
        }
        auto hero = Package::load(load, "mascot");
        auto snow = Package::load(load, "snowGauge");
        auto yeti = Package::load(load, "yetiAvatar");
        auto emit = [&](const Pose& p, const Rig& rig) {
            auto write = [](const auto& data) { std::fwrite(&data, sizeof(data), 1, stdout); };
            write(V4{float(rig.size()), p.rise, p.shadow, p.shadowWidth});
            write(V4{p.light, p.studio.value_or(0), float(bool(p.prop)), 0});
            write(p.expression);
            write(p.detail);
            write(p.accent);
            for (auto& m : p.matrices(rig))
                write(m);
            if (auto& prop = p.prop) {
                write(prop->model.matrix());
                write(earth::vec4(prop->floor, prop->size));
                write(V4{prop->value, prop->glint, prop->reflection, prop->shadow});
                for (auto& m : prop->pose().matrices(snow.mesh.joints))
                    write(m);
            }
        };
        if (cues) {
            std::map<string, Rig> rigs;
            CueLibrary library(load);
            std::ifstream plan(argv[3]);
            for (auto& row : earth::Json::parse(plan)) {
                string name = row.at("model"), key = row.at("cue");
                if (!models.contains(name) || !CueRequest::valid(key))
                    throw std::invalid_argument("Unknown model or bad key");
                if (!rigs.contains(name)) rigs[name] = Package::load(load, name).mesh.joints;
                auto& bones = rigs.at(name);
                auto tracks = library.load({key, {}, {}}, name, bones);
                auto& take = *tracks.primary;
                earth::validate(take.name == key && row.at("duration") == take.duration &&
                                row.at("still") == take.still && row.at("loop") == take.loop &&
                                row.at("impacts") == take.impacts);
                bool left = key.starts_with("duelShake");
                bool shake = left || key.starts_with("rivalShake");
                vector<Finger> fingers;
                if (shake) {
                    auto mitt = left && name != "dropAvatar" ? "mitt1" : "mitt0";
                    fingers = glove(Package::load(load, name).mesh, mitt);
                }
                auto sample = [&](int halfTicks, bool reduced) {
                    float seconds = halfTicks / 1200.f;
                    // Only the generic city rig inherits procedural motion.
                    auto under = !reduced && take.rig == "city"
                                     ? Pose::object(bones, .73f, seconds, false, name,
                                                    Level(0, name).response(2, false))
                                     : Pose{};
                    auto pose = take.sample(seconds, reduced, std::move(under));
                    emit(pose, bones);
                    if (!shake) return;
                    V4 point{};
                    if (!reduced && halfTicks >= 576 && halfTicks <= 1238) {
                        auto parts = pose.matrices(bones);
                        point = fingers.front().point(parts);
                        for (const auto& f : fingers) {
                            auto p = f.point(parts);
                            if (left ? p.x > point.x : p.x < point.x) point = p;
                        }
                    }
                    std::fwrite(&point, sizeof(point), 1, stdout);
                };
                for (auto& tick : row.at("times"))
                    sample(tick.get<int>(), false);
                sample(0, true);
                sample(120000, true);
            }
            return 0;
        }
        for (int k = 2; k < argc; ++k) {
            string name = argv[k];
            if (!models.contains(name)) throw std::invalid_argument("Unknown cast model " + name);
            auto asset = Package::load(load, name);
            Level level(0, name);
            level.set(.73f, 0, false);
            for (int i = 0; i <= (name.starts_with("city") ? 181 : 120); ++i) {
                double t = i / 30.;
                if (i == 18) level.set(.46f, t, false);
                auto value = level.read(t, false);
                emit(Pose::object(asset.mesh.joints, value, t, false, name, level.response(t, false)),
                     asset.mesh.joints);
            }
        }
        for (size_t k = 0; k < clips.size(); ++k) {
            Animator a(Clip(k), 0);
            a.hands = hero.hands;
            a.sockets = snow.sockets;
            for (int i = 0; i <= 240; ++i)
                emit(a.pose(i / 60., false), hero.mesh.joints);
            emit(a.pose(1, true), hero.mesh.joints);
        }
        for (size_t k = 0; k < moves.size(); ++k) {
            Move move = Move(k);
            bool avatar = move == Move::nudge;
            auto& rig = avatar ? yeti.mesh.joints : hero.mesh.joints;
            Animator a(Clip::wave, 0);
            a.value = .73f;
            if (avatar) {
                a.model = "yetiAvatar";
                a.portrait = std::make_shared<Rig>(rig);
            } else
                a.hands = hero.hands;
            a.sockets = snow.sockets;
            a.interact(move, 0, false);
            for (int i = 0; i <= 240; ++i)
                emit(a.pose(i / 60., false), rig);
            emit(a.pose(1, true), rig);
            if (!avatar) {
                a.play(Clip::dance, 1.27, false);
                for (int i = 0; i <= 120; ++i)
                    emit(a.pose(1.27 + i / 60., false), rig);
            }
        }
    } catch (const std::exception& e) {
        std::fprintf(stderr, "Rig trace failed: %s\n", e.what());
        return 1;
    }
}
