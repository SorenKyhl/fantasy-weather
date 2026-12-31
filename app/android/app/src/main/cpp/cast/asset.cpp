#include "rig.hpp"
#include <bit>
#include <cstring>

namespace earth::cast {
// Calibration from the same square plates used by CastAnchor.swift. The
// shadow radius, authored pitch and fallback crop belong to the model.
constexpr Fit cityFit{.5f, .934f, .433f, 5, .431f};
constexpr Fit pieceFit{.5f, .934f, .423f, 5, .405f};
const std::map<string, Fit> models{
    {"mascot", {0.47f, 0.89f, 0.5f / 1.22f, 0, 0.49f, 0.74f}},
    {"snowGauge", {0.50195f, 0.97266f, 0.47461f, 2.45f, 0.488f, 0.73f}},
    {"rainGauge", {0.49951f, 0.96484f, 0.47656f, 7.6f, 0.339f, 0.6067f}},
    {"heatGauge", {0.49805f, 0.95020f, 0.45801f, 0, 0.225f}},
    {"coldGauge", {0.49609f, 0.94727f, 0.45947f, 3, 0.378f, 0.3018f}},
    {"lightning", {0.5f, 0.90039f, 0.41895f, 0, 0.412f}},
    {"bearAvatar", {0.5f, 1, 0.46094f, 0, 0.486f}},
    {"boltAvatar", {0.5f, 1, 0.49121f, 0, 0.461f}},
    {"cactusAvatar", {0.5f, 1, 0.48291f, 0, 0.435f}},
    {"dropAvatar", {0.5f, 1, 0.46143f, 0, 0.307f}},
    {"penguinAvatar", {0.5f, 1, 0.48926f, 0, 0.483f}},
    {"snowmanAvatar", {0.5f, 1, 0.46924f, 0, 0.483f}},
    {"sunAvatar", {0.5f, 1, 0.48730f, 0, 0.423f}},
    {"yetiAvatar", {0.5f, 1, 0.48828f, 0, 0.491f}},
    {"stamp", pieceFit},
    {"crown", pieceFit},
    {"snowPuff", pieceFit},
    {"weekTrophy", pieceFit},
    {"seasonTrophy", pieceFit},
    {"snowBadge", pieceFit},
    {"upsetBadge", pieceFit},
    {"lineupBadge", pieceFit},
    {"inviteTicket", {.5f, .756f, .437f, 0, .388f}},
#include "city-models.inc"
};

optional<V2> Anchor::resolve(const Projection& view) const {
    if (plane == "location") return view.project(radial(coordinate.x * rad, coordinate.y * rad));
    return coordinate * view.size;
}
Mat Anchor::model(const Projection& view, V2 foot, float rise, float angle, float pitch) const {
    V2 xy = (foot - view.center) / view.focal;
    V3 ray = view.forward + xy.x * view.right - xy.y * view.up;
    V3 unit = normalize(ray);
    float nearSide = max(.002f, length(view.eye) - 1);
    V3 sky = view.eye + unit * max(nearSide, dot(unit, -view.eye));
    V3 world = plane == "card" ? view.eye + ray * (nearSide * .72f) : view.hit(foot).value_or(sky);
    V3 center = normalize(-ray - height * .5f / view.focal * view.up);
    V3 right = normalize(cross(view.up, center)), lift = normalize(cross(center, right));
    float d = max(.001f, dot(world - view.eye, view.forward)), fraction = height / view.focal;
    float correction = dot(lift, view.up) + (xy.y - fraction) * dot(lift, view.forward);
    float scale = d * fraction / (2 * max(.125f, correction));
    V3 offset = view.up * (rise * d / view.focal);
    Mat m{vec4(right * scale, 0), vec4(lift * scale, 0), vec4(center * scale, 0), vec4(world + offset, 1)};
    if (angle == 0 && pitch == 0) return m;
    return m * Mat::rotation(Quat(pitch, V3{1, 0, 0})) * Mat::rotation(Quat(angle, V3{0, 1, 0}));
}

static Bytes copy(Data bytes) {
    return {bytes.begin(), bytes.end()};
}
Package Package::load(const Reader& read, const string& name) {
    auto bytes = unpack(read("cast/" + name + ".cast"), 32 * 1024 * 1024);
    auto size = word(bytes, 4);
    size_t glb = word(bytes, 8), color = word(bytes, 12), material = word(bytes, 16);
    require(word(bytes, 0) == 0x31545343 && size >= 128 && size <= 2048 && std::has_single_bit(size) &&
                glb > 64 && color > 64 && material > 64 &&
                uint64_t(glb) + color + material + 20 == bytes.size(),
            "Invalid CST1");
    auto data = Data(bytes).subspan(20);
    Package result{Mesh(data.first(glb))};
    result.size = size;
    result.albedo = copy(data.subspan(glb, color));
    result.surface = copy(data.last(material));
    if (name == "mascot") result.hands = std::make_shared<Hands>(result.mesh);
    if (name == "snowGauge") result.sockets = std::make_shared<Sockets>(result.mesh.joints);
    return result;
}

// Restricted glTF reader. Only accept the exporter's interleaved 48 byte
// layout, translation-only bind hierarchy and ordered opaque/glass groups.
Mesh::Mesh(Data glb) {
    require(glb.size() >= 28 && glb.size() <= 24 * 1024 * 1024 && word(glb, 0) == 0x46546c67 &&
                word(glb, 4) == 2 && word(glb, 8) == glb.size() && word(glb, 16) == 0x4e4f534a &&
                word(glb, 12) <= glb.size() - 28,
            "Invalid GLB");
    auto end = 20 + word(glb, 12);
    require(end % 4 == 0 && word(glb, end + 4) == 0x004e4942 && word(glb, end) == glb.size() - end - 8,
            "Invalid BIN");
    auto doc = Json::parse(glb.begin() + 20, glb.begin() + end);
    auto bin = glb.subspan(end + 8);
    validate(doc.at("asset").at("version") == "2.0" && doc.at("meshes").size() == 1 &&
             doc.at("skins").size() == 1);
    auto& mesh = doc.at("meshes").at(0);
    auto& part = mesh.at("primitives").at(0);
    auto& skin = doc.at("skins").at(0);
    auto& ids = skin.at("joints");
    const int count = int(ids.size());
    validate(mesh.at("primitives").size() == 1 && part.at("material") == 0 && count >= 1 && count <= 60 &&
             doc.at("nodes").size() == ids.size() + 1);
    auto take = [&](const Json& index, int component, const char* type, int stride, int lo, int hi,
                    int offset = 0, bool norm = false) {
        auto& a = doc.at("accessors").at(index.get<size_t>());
        auto& v = doc.at("bufferViews").at(a.at("bufferView").get<size_t>());
        size_t base = v.value("byteOffset", size_t(0));
        validate(a.at("count") >= lo && a.at("count") <= hi && a.at("componentType") == component &&
                 a.at("type") == type && a.value("byteOffset", 0) == offset &&
                 a.value("normalized", false) == norm);
        size_t length = stride * a.at("count").get<size_t>();
        validate(v.at("buffer") == 0 && base % 4 == 0 && base <= bin.size() &&
                 v.value("byteStride", stride) == stride && v.at("byteLength") == length &&
                 length <= bin.size() - base);
        return bin.subspan(base, length);
    };
    auto& attributes = part.at("attributes");
    auto positions = take(attributes.at("POSITION"), 5126, "VEC3", 48, 3, 65535);
    int n = positions.size() / 48;
    struct Field {
        const char* key;
        int offset;
    };
    for (auto [key, offset] : {Field{"NORMAL", 12}, Field{"TEXCOORD_0", 24}, Field{"JOINTS_0", 32},
                               Field{"WEIGHTS_0", 36}, Field{"COLOR_0", 40}, Field{"_SURFACE", 44}}) {
        auto span = take(attributes.at(key), offset < 32 ? 5126 : 5121,
                         offset == 12   ? "VEC3"
                         : offset == 24 ? "VEC2"
                                        : "VEC4",
                         48, n, n, offset, offset == 36 || offset == 40);
        validate(span.data() == positions.data());
    }
    auto elements = take(part.at("indices"), 5123, "SCALAR", 2, 3, 90000);
    auto extras = mesh.value("extras", Json::object());
    glass = extras.value("glassTriangles", 0u);
    validate(elements.size() % 6 == 0 && glass < elements.size() / 6);
    for (size_t k = 0; k < elements.size(); k += 2) {
        unsigned i = elements[k] + 256 * elements[k + 1];
        validate(i < unsigned(n) && (positions[48 * i + 46] == 27) == (k >= elements.size() - 6 * glass));
    }
    for (size_t k = 0; k < positions.size(); k += 48) {
        int total = 0;
        for (int j = 0; j < 4; ++j) {
            validate(positions[k + 32 + j] < count);
            total += positions[k + 36 + j];
        }
        validate(total == 255);
    }
    vertices = copy(positions);
    indices = copy(elements);
    auto matrices = take(skin.at("inverseBindMatrices"), 5126, "MAT4", 64, count, count);
    vector<int> parent(count, -1);
    std::set<string> keys;
    for (int i = 0; i < count; ++i) {
        const auto& node = doc.at("nodes").at(i);
        auto key = node.at("name").get<string>();
        auto& t = node.at("translation");
        validate(ids.at(i) == i && keys.insert(key).second && t.size() == 3 && (i == 0 || parent[i] != -1));
        for (int j : node.value("children", vector<int>{})) {
            validate(j > i && j < count && parent[j] == -1);
            parent[j] = i;
        }
        V3 pivot = {number(t.at(0)), number(t.at(1)), number(t.at(2))};
        if (parent[i] != -1) pivot += joints[parent[i]].pivot;
        V4 bind;
        std::memcpy(&bind, matrices.data() + 64 * i + 48, 16);
        validate(length(bind - vec4(-pivot, 1)) < .00001f);
        joints.push_back({key, parent[i], pivot});
        if (node.contains("extras") && node.at("extras").contains("motionBasis")) {
            auto& b = node.at("extras").at("motionBasis");
            validate(b.is_array() && b.size() == 9);
            auto column = [&](int i) {
                return V3{number(b.at(i)), number(b.at(i + 1)), number(b.at(i + 2))};
            };
            auto x = column(0), y = column(3), z = column(6);
            validate(abs(length2(x) - 1) < .00001f && abs(length2(y) - 1) < .00001f &&
                     abs(dot(x, y)) < .00001f && length(cross(x, y) - z) < .00001f);
            joints.back().motionBasis = Mat{vec4(x, 0), vec4(y, 0), vec4(z, 0)};
        }
    }
    auto targets = part.value("targets", Json::array());
    auto names = extras.value("targetNames", vector<string>{});
    validate(names.size() <= 4 && names.size() == targets.size() &&
             std::set<string>(names.begin(), names.end()).size() == names.size());
    shapes = names.size();
    for (auto& target : targets) {
        auto delta = take(target.at("POSITION"), 5126, "VEC3", 12, n, n);
        deltas.insert(deltas.end(), delta.begin(), delta.end());
    }
}
} // namespace earth::cast
