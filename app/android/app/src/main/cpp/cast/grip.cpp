#include "rig.hpp"
#include <cstring>
namespace earth::cast {
Sockets::Sockets(const Rig& rig) : bones(rig) {
    std::map<string, V3> p;
    for (auto& joint : rig)
        p.emplace(joint.name, joint.pivot);
    base = p.at("base");
    left = p.at("hand_L");
    right = p.at("hand_R");
    top = p.at("top");
    lean = p.at("lean");
    hub = p.at("hub");
    butt = p.at("butt");
    start = p.at("fill");
    end = p.at("level");
    cap = p.at("cap");
    validate(p.contains("bank") && end.y > start.y);
    for (int j = 0; j < 11; ++j) {
        string key = "powder" + std::to_string(j);
        if (p.contains(key)) grains.push_back(p[key]);
    }
}

// Parallel-transport seven cross sections along the quadratic sleeve.
// The palm can rotate independently, even through an interrupted reach.
void Pose::arm(float side, V3 middle, V3 hand, V3 turn, float grip, optional<float> index,
               optional<float> thumb) {
    string name = side < 0 ? "L" : "R";
    V3 root{.54f * side, .866f, .094f};
    V3 control = middle * 2 - (root + hand) * .5f, last{side, 0, 0};
    Quat frame(side * pi / 2, V3{0, 0, 1});
    for (int i = 0; i <= 6; ++i) {
        float t = i / 6.f;
        V3 a = mix(root, control, t), b = mix(control, hand, t), p = mix(a, b, t);
        Transform part;
        part.shift = p - (root - V3{0, t * .452f, 0});
        if (length2(b - a) > .000001f) {
            V3 tangent = normalize(b - a);
            frame = Quat::between(last, tangent) * frame;
            last = tangent;
            part.axis = frame;
        }
        joints["arm" + name + std::to_string(i)] = part;
    }
    auto& palm = joints["hand" + name];
    palm.shift = hand - V3{.54f * side, .414f, .094f};
    palm.turn = turn;
    auto fold = [](float x) {
        return Transform{V3{0, -.068f * x, .004f * x}, V3{1.42f * x, 0, 0},
                         V3{1 - .08f * x, 1 - .50f * x, 1 + .21f * x}};
    };
    joints["fingers" + name] = fold(grip);
    joints["index" + name] = fold(index.value_or(grip));
    float bend = thumb.value_or(grip);
    auto& digit = joints["thumb" + name];
    digit.turn = {1.41f * bend, 0, -side * 1.84f * bend};
    digit.shift = {side * .063f * bend, -.046f * bend, -.002f * bend};
    digit.size = {1 + .21f * bend, 1 - .28f * bend, 1 + .11f * bend};
}
static float bend(Grip grip) {
    return grip == Grip::clasp ? .82f : grip == Grip::tap ? .97f : .16f;
}
static optional<float> pointing(Grip grip) {
    if (grip == Grip::tap) return 0;
    return {};
}
Hands::Hands(const Mesh& mesh) {
    auto pivot = [&](const string& name) {
        for (auto& j : mesh.joints)
            if (j.name == name) return j.pivot;
        throw std::invalid_argument("Missing hand joint");
    };
    body = pivot("body");
    for (auto grip : {Grip::clasp, Grip::tap, Grip::flat}) {
        V3 axis = grip == Grip::tap ? V3{0, 1, 0} : V3{0, 0, 1};
        for (int i = 0; i < 2; ++i) {
            string side = i ? "R" : "L";
            V3 palm = pivot("hand" + side);
            Pose bind;
            bind.arm(i ? 1 : -1, palm + V3{0, .22f, .05f}, palm, {}, bend(grip), pointing(grip));
            auto bones = bind.matrices(mesh.joints);
            std::array<bool, 60> skin{};
            for (size_t j = 0; j < bones.size(); ++j) {
                for (auto prefix : {"hand", "index", "fingers", "thumb"})
                    if (mesh.joints[j].name == prefix + side) skin[j] = true;
            }
            // Derive the supporting point from the actual skinned vertices,
            // excluding accessories that happen to inherit wrist motion.
            V3 hit{};
            for (size_t k = 0; k < mesh.vertices.size(); k += 48) {
                int j = mesh.vertices[k + 32];
                if (!skin[j]) continue;
                V4 p;
                std::memcpy(&p, mesh.vertices.data() + k, 16);
                p.w = 1;
                V3 point = (bones[j] * p).xyz - palm;
                if (dot(point, axis) > dot(hit, axis)) hit = point;
            }
            validate(dot(hit, axis) > .05f);
            hits[int(grip)][i] = hit;
        }
    }
}
void Pose::reach(float side, const Hands& hands, Grip grip, V3 point, V3 normal, V3 tangent, float weight,
                 float clearance, float elbow, float scale) {
    if (weight <= 0) return;
    string name = side < 0 ? "L" : "R";
    Mat parent = joints["base"].matrix() * joints["body"].matrix(hands.body);
    auto local = parent.inverse();
    V3 inward = normalize(parent.transposeVector(-normal));
    V3 across = normalize(cross(local.vector(tangent), inward));
    V3 up = cross(inward, across);
    Quat orientation = grip == Grip::tap ? Quat::basis(across, inward, -up) : Quat::basis(across, up, inward);
    V3 offset = orientation.act(hands.contact(grip, side) * scale);
    V3 socket = local.point(point + normal * clearance), end = socket - offset;
    auto joint = "hand" + name;
    auto original = joints[joint];
    V3 shoulder{.54f * side, .866f, .094f}, bind{.54f * side, .414f, .094f};
    float lift = 4 * weight * (1 - weight);
    V3 path, pole;
    if (grip == Grip::flat) {
        path = {-.028f, .493f, .386f};
        pole = {-.174f, .227f + elbow, .109f};
    } else if (grip == Grip::tap) {
        path = {-.052f, -.04f, .139f};
        pole = {-.033f, elbow - .053f, .086f};
    } else if (abs(normal.z) > .8f) {
        path = {.03f, .082f, -.316f};
        pole = {-.031f, -.062f + elbow, -.095f};
    } else if (normal.x * side > .8f) {
        path = {.245f * side, .038f, -.489f};
        pole = {.24f * side, elbow - .16f, -.306f};
    } else {
        path = {-.102f, .065f, .078f};
        pole = normal * .042f + V3{0, elbow - .107f, .051f};
    }
    V3 palm = bind + original.shift + weight * (end - bind - original.shift) + local.vector(path * lift);
    V3 oldMid = joints["arm" + name + "3"].shift + (shoulder + bind) * .5f;
    V3 oldPole = oldMid - (shoulder + bind + original.shift) * .5f;
    V3 middle = (shoulder + palm) * .5f + oldPole * (1 - weight) + local.vector(pole) * weight;
    Parts saved;
    for (auto key : {"fingers" + name, "index" + name, "thumb" + name})
        saved[key] = joints[key];
    arm(side, middle, palm, {}, bend(grip), pointing(grip));
    joints[joint].axis = slerp(original.rotation(), orientation, weight);
    joints[joint].size = mix(original.size, splat(scale), weight);
    if (weight < 1)
        for (auto& [key, before] : saved)
            joints[key] = before.blended(joints[key], weight);
}
} // namespace earth::cast
