#include "tiles.hpp"
#include <bit>
#include <cstring>
#include <nlohmann/json.hpp>
#include <unordered_map>

namespace earth {
float MapTile::metres() const {
    return (2 * pi * 6371000 / float(256 << z)) / coshf(pi * (1 - 2 * (y + .5f) / float(1 << z)));
}

static float height(int i) {
    if (i == 0) return 0;
    if (i <= 50) return 5 * i - 2;
    if (i <= 100) return 250 + 10 * (i - 50) - 4.5f;
    if (i <= 180) return 750 + 25 * (i - 100) - 12;
    if (i <= 225) return 2750 + 50 * (i - 180) - 24.5f;
    if (i <= 249) return 5000 + 100 * (i - 225) - 49.5f;
    return 7400 + 200 * (i - 249) - 99.5f;
}

// Recover the exact ASTER index from PLTE after expanding PNG transparency.
// Water has no elevation and is not turned into a cliff by a zero alpha.
Bytes MapTile::decode(Data bytes) const {
    require(bytes.size() <= 256 * 1024 && z >= 6 && z <= 11 && y >= 0 && y < (1 << z) && layer >= 0 &&
                layer < 3,
            "Invalid map tile");
    auto rgba = Pixels::decode(bytes, 4, 256, 256).data;
    if (layer != terrain) return rgba;
    if (std::none_of(rgba.begin() + 3, rgba.end(), [](uint8_t v) { return v != 0; })) return rgba;
    require(bytes.size() >= 33 && bytes[25] == 3, "Expected indexed relief");
    auto rgb = [](const uint8_t* p) { return p[0] * 65536 + p[1] * 256 + p[2]; };
    std::unordered_map<int, uint8_t> palette;
    size_t end = std::min(bytes.size(), size_t(4096));
    for (size_t i = 8; i + 12 <= end;) {
        auto p = bytes.data() + i;
        size_t n = (size_t(p[0]) << 24) + rgb(p + 1);
        if (n > end - i - 12) break;
        if (!memcmp(p + 4, "PLTE", 4)) {
            require(n == 768 && rgb(p + 8) == 0x0044ca && rgb(p + 11) == 0x007527 &&
                        rgb(p + 8 + 765) == 0xffffff,
                    "Unexpected ASTER palette");
            for (int j = 0; j < 256; ++j)
                palette[rgb(p + 8 + j * 3)] = j;
            break;
        }
        i += n + 12;
    }
    require(!palette.empty(), "Missing ASTER palette");
    std::vector<float> h(256 * 256);
    for (int i = 0; i < 256 * 256; ++i)
        if (rgba[4 * i + 3] == 255) h[i] = height(palette.at(rgb(rgba.data() + i * 4)));
    float gain = 1 / (8 * metres());
    auto encode = [&](float x) { return uint8_t(clamp(roundf(128 + 127 * (gain * x)), 0, 255)); };
    for (int y = 0; y < 256; ++y)
        for (int x = 0; x < 256; ++x) {
            int u = std::max(0, y - 1) * 256, d = std::min(255, y + 1) * 256, row = y * 256;
            int l = std::max(0, x - 1), r = std::min(255, x + 1), i = row + x;
            float nw = h[u + l], ne = h[u + r], sw = h[d + l], se = h[d + r];
            rgba[4 * i] = encode(nw + sw - ne - se + 2 * (h[row + l] - h[row + r]));
            rgba[4 * i + 1] = encode(sw + se - nw - ne + 2 * (h[d + x] - h[u + x]));
            rgba[4 * i + 2] = h[i] == 0 ? 255 : 0;
            rgba[4 * i + 3] = 255;
        }
    return rgba;
}
bool Pyramid::changed(const Pyramid& old) const {
    float d = view.distance;
    return length2(view.size - old.view.size) > 0 || night != old.night ||
           fabsf(d - old.view.distance) > d * .035f || length2(view.eye - old.view.eye) > d * d * .00032f ||
           length2(view.forward - old.view.forward) > .0005f ||
           length2(view.center - old.view.center) > 625 || length2(sun - old.sun) > .0003f;
}
std::vector<MapTile> Pyramid::plan() const {
    auto focus = view.hit(view.center);
    if (zoom < 3.5f || !focus) return {};
    auto level = [&](V3 n, float d) {
        return log2f((2 * pi / 256) * sqrtf(std::max(.0001f, 1 - n.y * n.y)) / (d / view.focal));
    };
    int top = std::clamp(int(ceilf(level(*focus, view.distance) + .4f)), 6, 11);
    std::map<MapTile, float> ranks;
    for (int j = 0; j <= 32; ++j)
        for (int i = 0; i <= 16; ++i) {
            V2 point = view.size * V2{i / 16.f, j / 32.f};
            auto hit = view.hit(point);
            if (!hit || fabsf(hit->y) >= .99626f) continue;
            V3 n = *hit;
            V2 uv{.5f + atan2f(n.x, n.z) / (2 * pi), .5f - atanhf(clamp(n.y, -.9999f, .9999f)) / (2 * pi)};
            float radius = length((point - view.center) / view.size * V2{.82f, 1.15f});
            float scale = level(n, std::max(.0001f, dot(n - view.eye, view.forward)));
            auto request = [&](int layer, int ceiling, float bias, float priority) {
                int base = std::max(6, ceiling - 2);
                int z = std::clamp(int(ceilf(scale - bias - .13f)), base, ceiling);
                auto p = uv * float(1 << z);
                MapTile key(layer, z, int(floorf(p.x)), int(floorf(p.y)));
                while (key.z >= base) {
                    float rank = radius + priority + (key.z - base) * .072f;
                    auto [it, inserted] = ranks.emplace(key, rank);
                    if (!inserted) it->second = std::min(it->second, rank);
                    key = key.parent();
                }
            };
            request(MapTile::color, top, 0, 0);
            request(MapTile::terrain, std::max(6, top - 1), .78f, .038f);
            if (night && dot(n, sun) < .045f) request(MapTile::lights, std::min(8, top), 0, -.06f);
        }
    std::vector<std::pair<MapTile, float>> sorted(ranks.begin(), ranks.end());
    std::sort(sorted.begin(), sorted.end(), [](auto& a, auto& b) {
        return std::tuple(a.second, a.first.address(), a.first.tag()) <
               std::tuple(b.second, b.first.address(), b.first.tag());
    });
    std::set<int> seen;
    std::vector<MapTile> out;
    for (auto& [key, rank] : sorted)
        if (seen.insert(key.address()).second) {
            out.push_back(key);
            if (out.size() == workingSet) break;
        }
    return out;
}

Tiles::Tiles(Reader reader) : read(std::move(reader)) {
    // Keep valid image pairs usable without an index. Missing and corrupt
    // manifests report once, independently of any failed image decodes.
    try {
        covered = coverage(read("tiles/coverage.json"));
    } catch (const std::exception&) {
        covered.reset();
    }
    invalidIndex = !covered;
}

Tiles::Coverage Tiles::coverage(Data data) {
    if (data.empty() || data.size() > 1024) return {};
    auto ids = nlohmann::json::parse(data.begin(), data.end(), nullptr, false);
    if (!ids.is_array() || ids.empty()) return {};
    std::bitset<72> keys;
    for (const auto& item : ids) {
        if (!item.is_number()) return {};
        double value = item.get<double>();
        if (!(value >= 0 && value < keys.size()) || value != std::floor(value)) return {};
        auto index = size_t(value);
        if (keys.test(index)) return {};
        keys.set(index);
    }
    return keys;
}

std::vector<int> Tiles::keys(V2 p, const Coverage& covered) {
    int x = floorf(p.x), y = floorf(p.y);
    std::vector<std::pair<int, float>> distances;
    for (int row = std::max(0, y - 1); row <= std::min(5, y + 1); ++row)
        for (int col = x - 1; col <= x + 1; ++col)
            distances.emplace_back(row * 12 + ((col % 12 + 12) % 12), length2(V2{col + .5f, row + .5f} - p));
    std::stable_sort(distances.begin(), distances.end(), [](auto a, auto b) { return a.second < b.second; });
    std::vector<int> out;
    for (auto [key, d] : distances)
        if (!covered || covered->test(key)) out.push_back(key);
    return out;
}
int Tiles::detailCount() const {
    return std::count_if(slots.begin(), slots.end(), [](auto& s) { return s.key >= 0; });
}
static bool finished(auto& job) {
    return job.valid() && job.wait_for(std::chrono::seconds(0)) == std::future_status::ready;
}
void Tiles::updateLocal(Gpu& gpu, Bindings& b, Pose pose, bool enabled, double now) {
    if (!enabled || pose.zoom <= 1.08f) {
        local.clear();
        focus = V2{-1, -1};
        if (now - lastZoom > 8) {
            sharp.reset();
            slots = {};
        }
    } else {
        lastZoom = now;
        V2 p{6 + pose.longitude * (6 / pi), 3 - pose.latitude * (6 / pi)};
        if (length2(p - focus) > .0036f) {
            focus = p;
            local = keys(p, covered);
        }
    }
    std::erase_if(local, [&](int key) { return absent.contains(key); });
    auto needed = [&](int key) {
        auto end = local.begin() + std::min(local.size(), slots.size());
        return std::find(local.begin(), end, key) != end;
    };
    if (finished(disk)) {
        auto pixels = disk.get();
        if (pixels.data.empty()) {
            ++failedLocal;
            absent.insert(decoding);
            std::erase(local, decoding);
        } else if (needed(decoding)) {
            if (!sharp) sharp = gpu.image(1040, 1040, VK_FORMAT_R8G8B8A8_SRGB, 11, 6);
            auto it = std::find_if(slots.begin(), slots.end(), [&](auto& item) { return !needed(item.key); });
            if (it != slots.end()) {
                gpu.write(sharp, pixels.data, it - slots.begin());
                *it = {decoding, now};
            }
        }
    }
    if (!disk.valid())
        for (size_t i = 0; i < std::min(local.size(), slots.size()); ++i) {
            int key = local[i];
            if (std::any_of(slots.begin(), slots.end(), [&](auto& s) { return s.key == key; })) continue;
            decoding = key;
            disk = std::async(std::launch::async, [read = read, key]() {
                try {
                    return detailTile(read, key);
                } catch (const std::exception&) {
                    return Pixels{};
                }
            });
            break;
        }
    detailReady = !disk.valid();
    auto weight = [&](int key) {
        if (!needed(key)) return 0.f;
        for (auto& s : slots)
            if (s.key == key) return ramp(0, .34f, now - s.time);
        return 0.f;
    };
    std::array<V4, 12> pages{};
    for (size_t i = 0; i < slots.size(); ++i) {
        int k = slots[i].key;
        float w = weight(k);
        if (k < 0 || w == 0) {
            pages[i] = V4{-1, -1, 0, 0};
            continue;
        }
        if (w < 1) detailReady = false;
        pages[i] = V4{float(k % 12), float(k / 12), w, 0};
        pages[6 + i] = V4{weight(k % 12 == 0 ? k + 11 : k - 1), weight(k % 12 == 11 ? k - 11 : k + 1),
                          weight(k - 12), weight(k + 12)};
    }
    if (sharp) b.textures[8] = sharp;
    b.buffers[33] = gpu.uniform(pages);
}

void Tiles::receive(MapTile tile, Bytes pixels, double now) {
    if (!inflight.erase(tile)) return;
    if (pixels.size() != 256 * 256 * 4) {
        failed[tile] = now + 90;
    } else if (wanted.contains(tile))
        ready.emplace_back(tile, std::move(pixels));
}
void Tiles::setPlan(std::vector<MapTile> list, double now) {
    order = std::move(list);
    wanted = {order.begin(), order.end()};
    std::erase_if(ready, [&](auto& item) { return !wanted.contains(item.first); });
    for (auto& [key, page] : resident) {
        if (page.retiring == wanted.contains(key)) page = {page.slot, now, page.weight(now), !page.retiring};
    }
}
void Tiles::reset() {
    lookup = {};
    resident.clear();
    order.clear();
    ready.clear();
    free.clear();
    wanted.clear();
    inflight.clear();
    requests.clear();
    previous.reset();
    atlas.reset();
    failed.clear();
}
void Tiles::pressure(double now) {
    reset();
    coolDown = now + 15;
    sharp.reset();
    slots = {};
    local.clear();
    focus = V2{-1, -1};
}
void Tiles::updateRemote(Gpu& gpu, Bindings& b, const Pyramid& p, bool enabled, double now, float distant) {
    float blend = mix(ramp(3.5f, 6, p.zoom), ramp(6, 8.5f, p.zoom), distant);
    if (!enabled && previous) reset();
    if (enabled && blend > 0) {
        lastUsed = now;
        if (!planner.valid() && now - lastPlan > .1 && (!previous || p.changed(*previous))) {
            lastPlan = now;
            previous = p;
            planner = std::async(std::launch::async, [p] { return p.plan(); });
        }
    } else {
        if (!wanted.empty()) setPlan({}, now);
        if (now - lastUsed > 7 && previous) reset();
    }
    if (finished(planner)) {
        auto plan = planner.get();
        if (previous && enabled && blend > 0)
            setPlan(std::move(plan), now);
        else
            previous.reset();
    }
    if (!wanted.empty() && !atlas) {
        atlas = gpu.image(256, 256, VK_FORMAT_R8G8B8A8_UNORM, 9, Pyramid::capacity);
        gpu.layout(atlas, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        for (int i = Pyramid::capacity - 1; i >= 0; --i)
            free.push_back(i);
    }
    std::erase_if(failed, [&](auto& entry) { return entry.second <= now; });
    std::erase_if(resident, [&](auto& item) {
        auto& [tile, page] = item;
        if (!page.retiring || now - page.start < .25) return false;
        lookup[tile.address()] = 0;
        free.push_back(page.slot);
        return true;
    });
    for (int i = 0; i < 2 && !free.empty(); ++i) {
        auto next = std::find_if(ready.begin(), ready.end(),
                                 [&](auto& item) { return !lookup[item.first.address()]; });
        if (next == ready.end()) break;
        auto& [tile, pixels] = *next;
        auto slot = free.back();
        free.pop_back();
        gpu.write(atlas, pixels, slot);
        lookup[tile.address()] = (uint32_t(slot + 1) << 22) | tile.tag();
        resident[tile] = {slot, now};
        ready.erase(next);
    }
    for (auto key : order) {
        if (inflight.size() + ready.size() >= 6) break;
        if (resident.contains(key) || inflight.contains(key) || failed.contains(key) ||
            std::any_of(ready.begin(), ready.end(), [&](auto& item) { return item.first == key; }))
            continue;
        inflight.insert(key);
        requests.push_back(key);
    }
    atlasReady = !planner.valid() && inflight.empty() && ready.empty();
    std::array<V4, Pyramid::capacity + 2> meta{};
    meta[0] = V4{12, 12, 12, resident.empty() ? 0.f : blend};
    for (auto& [tile, page] : resident) {
        float w = page.weight(now);
        if (w < 1 || page.retiring) atlasReady = false;
        int i = tile.layer;
        meta[0][i] = std::min(float(meta[0][i]), float(tile.z));
        meta[1][i] = std::max(float(meta[1][i]), float(tile.z));
        auto edge = [&](int x, int y) -> uint32_t {
            auto it = resident.find(tile.neighbor(x, y));
            return it == resident.end() ? 0 : uint32_t(clamp(it->second.weight(now)) * 255);
        };
        uint32_t edges = edge(-1, 0) | (edge(1, 0) << 8) | (edge(0, -1) << 16) | (edge(0, 1) << 24);
        meta[2 + page.slot] = V4{w, std::bit_cast<float>(edges), 0, 0};
    }
    if (atlas) b.textures[15] = atlas;
    b.buffers[34] = gpu.uniform(lookup);
    b.buffers[35] = gpu.uniform(meta);
}
void Tiles::encode(Gpu& gpu, Bindings& b, const Pose& pose, const Pyramid& p, bool detail, bool network,
                   double now, float distant) {
    bool enabled = detail && now >= coolDown;
    updateLocal(gpu, b, pose, enabled, now);
    updateRemote(gpu, b, p, enabled && network, now, distant);
}
} // namespace earth
