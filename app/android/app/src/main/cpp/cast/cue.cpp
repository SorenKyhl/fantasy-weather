#include "cue.hpp"
#include <algorithm>
#include <cmath>
#include <map>

namespace earth::cast {
bool CueRequest::valid(string_view key) {
    return !key.empty() && key.size() <= 64 && std::all_of(key.begin(), key.end(), [](char c) {
        return ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z') || ('0' <= c && c <= '9') || c == '_';
    });
}
optional<CueRequest> CueRequest::parse(const Json& args) {
    bool pair = args.contains("prop") || args.contains("propCue");
    if (!pair && !args.contains("cue")) return {};
    auto key = [&](const char* field) {
        auto value = args.at(field).get<string>();
        validate(valid(value));
        return value;
    };
    CueRequest result{key("cue")};
    if (pair) {
        result.prop = key("prop");
        result.propCue = key("propCue");
    }
    return result;
}

namespace {
// Check integer width before narrowing. A wrapped key would break ordering
// and could otherwise move a contact into the wrong display frame.
int integer(const Json& field, int low, int high) {
    validate(field.is_number_integer());
    if (field.is_number_unsigned()) validate(field.get<uint64_t>() <= uint64_t(high));
    auto value = field.get<int64_t>();
    validate(low <= value && value <= high);
    return int(value);
}
bool fits(string_view rig, string_view model) {
    return rig == model || (rig == "city" && model.starts_with("city"));
}

// Flex and Slump share their timing. Validate the original and replacement
// roles against the same beat before selecting a different rig.
bool rivalPair(const CueRequest& request, const Take& main, const Json& entry, string_view prop,
               const string& key) {
    static const std::map<string_view, string> roles{
        {"bearAvatar", "Bear"}, {"boltAvatar", "Bolt"},       {"cactusAvatar", "Cactus"},
        {"dropAvatar", "Drop"}, {"penguinAvatar", "Penguin"}, {"snowmanAvatar", "Snowman"},
        {"sunAvatar", "Sun"},   {"yetiAvatar", "Yeti"}};
    if (entry.value("optionalProp", false) || main.loop || main.impacts.size() != 1) return false;
    auto left = roles.find(main.rig), original = roles.find(prop), right = roles.find(request.prop);
    if (left == roles.end() || original == roles.end() || right == roles.end()) return false;
    for (const string beat : {"Stare", "Flex", "Slump", "Shake"})
        if (request.name == "duel" + beat + left->second && key == "rival" + beat + original->second &&
            request.propCue == "rival" + beat + right->second)
            return true;
    return false;
}
} // namespace

Take Take::decode(Data compressed) {
    validate(compressed.size() <= 1'000'000);
    return Take(Json::parse(unpack(compressed, 4'000'000)));
}

Take::Take(const Json& sheet) {
    integer(sheet.at("version"), 1, 1);
    name = sheet.at("name").get<string>();
    rig = sheet.at("rig").get<string>();
    duration = integer(sheet.at("duration"), 1, 12000);
    still = integer(sheet.at("still"), 0, duration);
    loop = sheet.at("loop").get<bool>();
    const auto& hits = sheet.at("impacts");
    validate(hits.is_array() && hits.size() <= size_t(duration + 1));
    for (auto& hit : hits)
        impacts.push_back(integer(hit, impacts.empty() ? 0 : impacts.back() + 1, duration));
    validate(sheet.at("hit") == (impacts.empty() ? 0 : impacts.front()) / 600. &&
             sheet.at("seconds") == duration / 600.);
    const auto& paths = sheet.at("curves");
    validate(paths.is_object() && !paths.empty() && paths.size() <= 256);
    for (const auto& [path, keys] : paths.items()) {
        validate(path.size() >= 3 && path.size() <= 42 && path[path.size() - 2] == '.');
        Curve c{path.substr(0, path.size() - 2), path.back()};
        string_view allowed = c.name == "$" ? "fdag" : "tqs";
        validate(allowed.find(c.kind) != string_view::npos);
        size_t width = c.kind == 't' || c.kind == 's' ? 4 : 5;
        validate(keys.is_array() && !keys.empty() && keys.size() % width == 0 &&
                 keys.size() <= width * (duration + 1) && keys.at(0) == 0);
        for (size_t i = 0; i < keys.size(); i += width) {
            c.ticks.push_back(integer(keys.at(i), c.ticks.empty() ? 0 : c.ticks.back() + 1, duration));
            V4 v{};
            for (size_t j = 1; j < width; ++j)
                v[j - 1] = float(integer(keys.at(i + j), c.kind == 's' ? 0 : -160000, 160000)) / 10000;
            if (c.kind == 'q')
                validate(abs(dot(v, v) - 1) < .001f && (c.values.empty() || dot(c.values.back(), v) >= 0));
            c.values.push_back(v);
        }
        curves.push_back(std::move(c));
    }
}

void Take::check(const string& model, const Rig& bones) const {
    validate(fits(rig, model));
    for (auto& c : curves)
        validate(c.name == "$" ||
                 std::any_of(bones.begin(), bones.end(), [&](auto& joint) { return joint.name == c.name; }));
}

V4 Take::Curve::read(float tick) const {
    if (tick >= ticks.back()) return values.back();
    size_t hi = std::upper_bound(ticks.begin(), ticks.end(), tick) - ticks.begin(), lo = hi - 1;
    float u = (tick - ticks[lo]) / float(ticks[hi] - ticks[lo]);
    return values[lo] + u * (values[hi] - values[lo]);
}

Pose Take::sample(float seconds, bool reduced, Pose pose) const {
    float elapsed = max(0, seconds) * 600;
    float tick = reduced ? float(still) : loop ? fmodf(elapsed, duration) : min(elapsed, duration);
    for (auto& c : curves) {
        V4 v = c.read(tick);
        switch (c.kind) {
        case 't':
            pose[c.name].shift = v.xyz;
            break;
        case 's':
            pose[c.name].size = v.xyz;
            break;
        case 'q':
            pose[c.name].axis = Quat(v / sqrtf(dot(v, v)));
            break;
        case 'f':
            pose.expression = v;
            break;
        case 'd':
            pose.detail = v;
            break;
        case 'a':
            pose.accent = v;
            break;
        case 'g':
            pose.shadow = v.x;
            pose.shadowWidth = v.y;
            pose.studio = float(v.z);
            pose.light = v.w;
            break;
        }
    }
    if (reduced) pose.light = 0;
    return pose;
}

Motion CueLibrary::take(const string& key) {
    auto found = std::find_if(recent.begin(), recent.end(), [&](auto& t) { return t->name == key; });
    if (found != recent.end()) {
        Motion value = *found;
        recent.erase(found);
        recent.push_back(value);
        return value;
    }
    validate(CueRequest::valid(key));
    const auto& entry = catalog.at("cues").at(key);
    auto t = std::make_shared<Take>(Take::decode(read("cast/motion-" + key + ".cue")));
    validate(t->name == key && entry.at("rig") == t->rig && entry.at("duration") == t->duration &&
             entry.at("loop") == t->loop && entry.at("still") == t->still &&
             entry.at("impacts") == t->impacts);
    if (recent.size() >= 24) recent.pop_front();
    recent.push_back(t);
    return t;
}

Tracks CueLibrary::load(const CueRequest& request, const string& model, const Rig& bones) {
    if (catalog.is_null()) {
        auto bytes = read("cast/motion-catalog.json");
        validate(bytes.size() <= 1'000'000);
        auto book = Json::parse(bytes);
        validate(book.at("version") == 1 && book.at("ticksPerSecond") == 600 && book.at("cues").is_object());
        catalog = std::move(book);
    }
    const auto& entry = catalog.at("cues").at(request.name);
    validate(fits(entry.at("rig").get<string>(), model));
    auto main = take(request.name);
    main->check(model, bones);
    if (request.prop.empty() &&
        (entry.value("optionalProp", false) || (!entry.contains("prop") && !entry.contains("propCue"))))
        return {main, {}};

    auto prop = entry.at("prop").get<string>(), other = entry.at("propCue").get<string>();
    if (!request.prop.empty() && (request.prop != prop || request.propCue != other)) {
        validate(rivalPair(request, *main, entry, prop, other));
        prop = request.prop;
        other = request.propCue;
    }
    validate(CueRequest::valid(prop) &&
             (models.contains(prop) || (catalog.contains("pieces") && catalog.at("pieces").contains(prop))));
    const auto& role = catalog.at("cues").at(other);
    validate(role.at("rig") == prop && !role.contains("prop") && !role.contains("propCue"));
    auto piece = take(other);
    validate(piece->rig == prop && piece->duration == main->duration && piece->loop == main->loop &&
             piece->still == main->still && piece->impacts.empty());
    return {main, piece};
}

void Playback::committed(const string& slot, double time, bool reduced, Json& events) {
    if (!start) return;
    auto& t = *tracks.primary;
    double tick = elapsed(time) * 600 + 1e-6;
    // A long frame can cross multiple contacts. A loop reports them only
    // on its first cycle. Quiet playback consumes all but emits at most one.
    while (pending()) {
        int impact = t.impacts[cursor];
        if (!reduced && impact > tick) break;
        size_t index = cursor;
        cursor = reduced ? t.impacts.size() : cursor + 1;
        if (reduced && index != 0) break;
        if (!slot.empty())
            events.push_back(Json::array({"castHit",
                                          {{"slot", slot},
                                           {"cue", t.name},
                                           {"index", index},
                                           {"tick", impact},
                                           {"hit", impact / 600.},
                                           {"seconds", t.duration / 600.},
                                           {"reduced", reduced}}}));
    }
}
} // namespace earth::cast
