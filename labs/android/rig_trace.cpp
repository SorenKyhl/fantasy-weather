#include "cast/cue.hpp"
#include <cstdio>
#include <fstream>

using namespace earth::cast;
using earth::Bytes;
using earth::V4;
int main(int argc, char** argv) {
    try {
        const bool cues = argc == 4 && string_view(argv[2]) == "--cues";
        if (!cues && size_t(argc) != models.size() + 2)
            throw std::invalid_argument("Wrong cast package count");
        auto load = [&](const string& path) {
            std::ifstream in(string(argv[1]) + "/" + path, std::ios::binary | std::ios::ate);
            if (!in) throw std::invalid_argument(path);
            Bytes data(in.tellg());
            in.seekg(0);
            in.read(reinterpret_cast<char*>(data.data()), data.size());
            return data;
        };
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
                auto sample = [&](float seconds, bool reduced) {
                    auto under = !reduced && name.starts_with("city")
                                     ? Pose::object(bones, .73f, seconds, false, name,
                                                    Level(0, name).response(2, false))
                                     : Pose{};
                    emit(take.sample(seconds, reduced, std::move(under)), bones);
                };
                for (auto& tick : row.at("times"))
                    sample(tick.get<float>() / 1200, false);
                sample(0, true);
                sample(100, true);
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
