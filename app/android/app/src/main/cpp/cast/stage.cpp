#include "stage.hpp"
#include <chrono>
#include <cstdio>
namespace earth::cast {
Figure::Figure(Gpu& gpu, Package p) {
    rig = std::make_shared<Rig>(std::move(p.mesh.joints));
    hands = p.hands;
    sockets = p.sockets;
    vertices = p.mesh.vertices.size() / 48;
    shapes = p.mesh.shapes;
    indices = p.mesh.indices.size() / 2;
    opaque = indices - p.mesh.glass * 3;
    auto store = [&](const Bytes& bytes) {
        return gpu.buffer(bytes.size(), VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, bytes.data());
    };
    mesh = store(p.mesh.vertices);
    index = gpu.buffer(p.mesh.indices.size(), VK_BUFFER_USAGE_INDEX_BUFFER_BIT, p.mesh.indices.data());
    deltas = p.mesh.deltas.empty() ? mesh : store(p.mesh.deltas);
    albedo = astcTexture(gpu, p.albedo, true, p.size, p.size);
    surface = astcTexture(gpu, p.surface, false, p.size, p.size);
}

const Figure* Stage::figure(const string& key) const {
    auto it = residents.find(key);
    return it == residents.end() ? nullptr : &it->second;
}

void Stage::load(const string& key, bool retry) {
    if (residents.contains(key) || key == ticket || (!retry && fallback.contains(key))) return;
    if (std::find(queue.begin(), queue.end(), key) == queue.end()) queue.push_back(key);
}
bool Stage::needsCue(const Actor& actor) const {
    if (!actor.cue || !figure(actor.model)) return false;
    if (actor.awaiting()) return true;
    auto& part = actor.playback->tracks.companion;
    return part && !figure(part->rig);
}
bool Stage::loaded() const {
    return !work.valid() && !cueWork.valid() && queue.empty() && pendingPosters.empty() &&
           std::none_of(actors.begin(), actors.end(), [this](auto& a) { return needsCue(a); });
}
void Stage::pollCue(Gpu& gpu, double now) {
    using namespace std::chrono_literals;
    if (cueWork.valid() && cueWork.wait_for(0s) == std::future_status::ready) {
        auto actor = std::find_if(actors.begin(), actors.end(), [&](auto& a) { return a.job == serial; });
        if (actor != actors.end()) actor->job = 0;
        try {
            auto result = cueWork.get();
            // An interrupted load cannot bind to a replacement in the same slot.
            if (actor != actors.end()) {
                if (result.companion) {
                    auto& rig = result.tracks.companion->rig;
                    residents.try_emplace(rig, gpu, std::move(*result.companion));
                    fallback.erase(rig);
                }
                // A restored actor only needs its GPU piece. Its original
                // playback still holds the clock and consumed contacts.
                if (actor->awaiting()) {
                    actor->transition();
                    const auto& part = result.tracks.companion;
                    if (!part || (actor->partner && actor->partner->model != part->rig))
                        actor->partner.reset();
                    actor->playback = Playback{std::move(result.tracks)};
                }
            }
        } catch (const GraphicsLoss&) {
            throw;
        } catch (const std::exception&) {
            if (actor != actors.end()) {
                actor->select({});
                if (!actor->motion.celebrated) actor->motion.beginPlayback(now);
            }
        }
    }
    if (cueWork.valid()) return;
    for (auto& actor : actors) {
        if (!needsCue(actor)) continue;
        if (!library) library = std::make_shared<CueLibrary>(read);
        std::map<string, std::shared_ptr<const Rig>> rigs;
        for (auto& [name, model] : residents)
            rigs.emplace(name, model.rig);
        // One active read, no unbounded queue. Each slot retains only its
        // newest request while waiting for this worker.
        actor.job = ++serial;
        cueWork = std::async(std::launch::async, [lib = library, reader = read, rigs = std::move(rigs),
                                                  request = *actor.cue, model = actor.model] {
            Prepared result{lib->load(request, model, *rigs.at(model))};
            if (auto& part = result.tracks.companion) {
                const auto& name = part->rig;
                if (auto existing = rigs.find(name); existing != rigs.end())
                    part->check(name, *existing->second);
                else {
                    result.companion = Package::load(reader, name);
                    part->check(name, result.companion->mesh.joints);
                }
            }
            return result;
        });
        break;
    }
}
void Stage::poll(Gpu& gpu, double now) {
    if (work.valid() && work.wait_for(std::chrono::seconds(0)) == std::future_status::ready) {
        auto name = std::exchange(ticket, {});
        try {
            auto package = work.get();
            if (!name.empty()) {
                residents.try_emplace(name, gpu, std::move(package));
                // Loading on a later frame starts playback at the newest cue.
                // Recovery from a low-memory still must not repeat landing.
                bool resume = resuming.erase(name);
                if (!fallback.erase(name) && !resume)
                    for (auto& actor : actors)
                        if (actor.model == name) actor.begin(now);
            }
        } catch (const GraphicsLoss&) {
            if (!name.empty()) queue.push_front(name);
            throw;
        } catch (const std::exception& error) {
            if (!name.empty()) {
                fallback.insert(name);
                std::fprintf(stderr, "Cast fallback for %s (%s)\n", name.c_str(), error.what());
            }
        }
    }
    if (!work.valid() && !queue.empty()) {
        ticket = std::move(queue.front());
        queue.pop_front();
        work = std::async(std::launch::async,
                          [read = read, name = ticket] { return Package::load(read, name); });
    }
    pollCue(gpu, now);
}

Stage::Snapshot Stage::snapshot() const {
    Snapshot saved{actors, resuming, fallback, queue, study};
    for (auto& entry : residents)
        saved.resident.insert(entry.first);
    if (!ticket.empty()) saved.queued.push_front(ticket);
    return saved;
}

void Stage::restore(Snapshot saved) {
    actors = std::move(saved.actors);
    fallback = std::move(saved.fallback);
    resuming = std::move(saved.resident);
    study = std::move(saved.study);
    // Restore the actual cast ahead of speculative preparations. The
    // existing clip clocks and pending interactions remain on each actor.
    for (auto& actor : actors) {
        actor.job = 0;
        actor.contact.reset();
        actor.finish.reset();
        actor.showingStill = false;
        load(actor.model);
        if (actor.paired() || (actor.preview && actor.model == "mascot")) load("snowGauge");
    }
    for (const auto& name : resuming)
        load(name, true);
    for (const auto& name : saved.queued)
        load(name, true);
}

void Stage::clearModels() {
    // Invalidate an in-progress read. A subsequent request can enqueue the
    // same name before its first completion without accepting stale data.
    ticket.clear();
    for (auto& actor : actors) {
        actor.job = 0;
        actor.contact.reset();
    }
    library.reset();
    queue.clear();
    draws.clear();
    residents.clear();
    stills.clear();
    posters.clear();
    pendingPosters.clear();
    requests.clear();
    resuming.clear();
}
void Stage::pressure() {
    clearModels();
    for (auto& [name, fit] : models)
        fallback.insert(name);
}
void Stage::poster(Gpu& gpu, const string& name, int width, int height, Data bytes) {
    if (!pendingPosters.erase(name)) return;
    if (width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        bytes.size() != size_t(width) * height * 4)
        return;
    auto texture = gpu.image(width, height, VK_FORMAT_R8G8B8A8_SRGB);
    gpu.begin();
    gpu.write(texture, bytes);
    gpu.submit();
    posters[name] = texture;
}
void Stage::still(const string& name, V2 foot, float height, V2 size) {
    auto it = posters.find(name);
    if (it == posters.end()) {
        if (pendingPosters.insert(name).second) requests.push_back(name);
        return;
    }
    V4 rect = models.at(name).rect(foot, height) / size.xyxy;
    stills.emplace_back(it->second, rect);
}

void Stage::sample(Gpu& gpu, double now, const Projection& view, bool reduced, bool hot) {
    moving = false;
    triangles = 0;
    draws.clear();
    stills.clear();
    if (study) {
        reduced |= study->reduced;
        hot |= study->flat;
    }
    poll(gpu, study ? 0 : now);
    double time = study ? study->time : now;
    for (auto& a : actors) {
        a.contact.reset();
        a.showingStill = false;
        a.finish.reset();
        auto anchor = a.preview ? Preview::anchor(view, a.model) : a.anchor;
        auto p = anchor.resolve(view);
        if (!p) continue;
        float h = anchor.height;
        if (hot || fallback.contains(a.model) || (a.paired() && fallback.contains("snowGauge"))) {
            auto count = stills.size();
            still(a.model, *p - V2{a.paired() ? .215f * h : 0.f, 0}, h, view.size);
            a.showingStill = stills.size() != count;
            if (a.showingStill && a.activity) a.finish = time;
            if (a.paired()) still("snowGauge", *p + V2{.46f * h, 0}, h * .62f, view.size);
            continue;
        }
        auto item = figure(a.model), gauge = figure("snowGauge");
        if (!item) continue;
        if (a.awaiting() && !a.lastPose) continue;
        auto& take = a.playback;
        auto partner = a.partnerModel();
        auto piece = partner ? figure(*partner) : nullptr;
        if (partner && !piece) continue;
        auto& motion = a.motion;
        bool waiting = a.pending.has_value();
        a.bind(*item, gauge, study ? 0 : time, reduced);
        if (study && waiting && !a.pending) motion.beginPlayback(0);
        if (a.pending && a.preview) continue;
        if (a.preview && (a.model == "mascot" || motion.action)) {
            auto old = motion.action;
            a.preview->advance(motion, time, reduced);
            if (old != motion.action)
                a.level.set(motion.action == Move::hug ? 1 : a.preview->reading, time, reduced);
        }
        float clock = reduced ? 0 : float(fmod(std::max(0., time - motion.started), 600.));
        auto object = [&] {
            return Pose::object(*item->rig, motion.value, clock, reduced, a.model,
                                a.level.response(time, reduced));
        };
        Pose pose;
        if (a.awaiting()) {
            pose = *a.lastPose;
        } else if (take) {
            take->begin(study && a.slot == "demo" ? 0 : time);
            auto& main = *take->tracks.primary;
            auto base = !reduced && main.rig == "city" ? object() : Pose{};
            pose = a.blend(main.sample(float(take->elapsed(time)), reduced, std::move(base)), time, reduced);
            if (take->pending()) a.contact = Actor::ContactFrame{time, reduced};
        } else {
            pose = a.blend(a.model == "mascot" || motion.action ? motion.pose(time, reduced) : object(), time,
                           reduced);
        }
        a.sampled(time, reduced);
        auto fit = models.at(a.model);
        Parameters frame{anchor.model(view, *p, pose.rise, 0, fit.degrees * rad)};
        frame.expression = pose.expression;
        frame.mesh.z = reduced && !take ? 0 : pose.studio.value_or(clock);
        float event = reduced ? 0 : motion.shine(time);
        frame.mesh.w = reduced ? 0 : max(event, pose.light);
        frame.detail = pose.detail;
        if (!take && !a.awaiting()) frame.detail.x = motion.value;
        frame.accent = pose.accent;
        if (event > pose.light) frame.accent.z = motion.reflection(time);
        float plane = anchor.plane == "card" ? 0 : 1;
        auto shadow = [&](V2 foot, float radius, float scale) {
            return V4{foot.x, foot.y, radius, .074f * h * scale} / view.size.xyxy;
        };
        if (piece) {
            // Companion keys are authored in primary space. One anchor,
            // one contact shadow and the same foreground/depth policy.
            const auto& paired = a.partnerPose(time, reduced);
            Parameters tool{frame.model};
            tool.mesh.z = paired.studio.value_or(clock);
            tool.mesh.w = paired.light;
            tool.expression = paired.expression;
            tool.detail = paired.detail;
            tool.accent = paired.accent;
            draws.push_back({{}, {}, piece, tool, paired.matrices(*piece->rig), !anchor.allowCityOverlap});
            triangles += piece->indices / 3;
        } else if (pose.prop && gauge) {
            auto& prop = *pose.prop;
            auto paired = prop.pose();
            Parameters tool{frame.model * prop.model.matrix()};
            tool.mesh.z = frame.mesh.z;
            tool.mesh.w = reduced ? 0 : max(event, prop.glint);
            tool.detail = paired.detail;
            tool.accent = paired.accent;
            if (event > prop.glint) tool.accent.z = motion.reflection(time);
            V2 foot = *p + V2{prop.floor.x, -prop.floor.y} * h * .5f;
            float radius = models.at("snowGauge").shadow * prop.size * h;
            draws.push_back({shadow(foot, radius, prop.size), V4{prop.shadow, plane, 0, 0}, gauge, tool,
                             paired.matrices(*gauge->rig), !anchor.allowCityOverlap});
            triangles += gauge->indices / 3;
        }
        V2 center = *p + V2{pose["base"].shift.x * h * .5f, 0};
        V4 options = {pose.shadow, plane, float(a.model == "mascot"), 0};
        draws.push_back({shadow(center, fit.shadow * h * pose.shadowWidth, 1), options, item, frame,
                         pose.matrices(*item->rig), !anchor.allowCityOverlap});
        triangles += item->indices / 3;
        moving |= !reduced && (a.model.starts_with("city") || !take || take->moving(time) || event > 0);
    }
}

void Actor::sampled(double time, bool reduced) {
    if (!activity || awaiting() || pending || waited) return;
    if (reduced)
        finish = time;
    else if (playback) {
        if (playback->elapsed(time) * 600 + 1e-6 >= playback->tracks.primary->duration) finish = time;
    } else if (preview)
        finish = time;
    else if (motion.action) {
        if (time - motion.started >= durations[int(*motion.action)]) finish = time;
    } else if (model != "mascot" || time - motion.started >= periods[int(motion.clip)])
        finish = time;
}

void Stage::committed(Json& events) {
    for (auto& a : actors) {
        if (a.contact && a.playback)
            a.playback->committed(a.slot, a.contact->time, a.contact->reduced, events);
        a.contact.reset();
    }
    // Contacts precede completions even when several slots share a frame.
    for (auto& a : actors) {
        if (!a.finish || !a.activity) continue;
        a.activity->report(events, "finish", *a.finish, a.playback ? &*a.playback : nullptr);
        a.activity.reset();
        a.finish.reset();
    }
}

string Stage::toyAt(V2 point, const Projection& view) const {
    for (auto it = actors.rbegin(); it != actors.rend(); ++it) {
        if (!it->model.starts_with("city") ||
            (!it->showingStill && (!residents.contains(it->model) || it->awaiting())))
            continue;
        auto anchor = it->preview ? Preview::anchor(view, it->model) : it->anchor;
        auto foot = anchor.resolve(view);
        if (!foot) continue;
        auto b = models.at(it->model).rect(*foot, anchor.height);
        if (point.x >= b.x && point.x < b.x + b.z && point.y >= b.y && point.y < b.y + b.w) return it->model;
    }
    return {};
}

vector<V2> Stage::reservedLabelRows(const Projection& view) const {
    // Reserve the same vertical span while the actor loads, moves or falls back to a still.
    vector<V2> rows;
    for (const auto& actor : actors) {
        auto anchor = actor.preview ? Preview::anchor(view, actor.model) : actor.anchor;
        if (anchor.allowCityOverlap) continue;
        auto foot = anchor.resolve(view);
        float h = anchor.height;
        if (!foot || foot->x < -1.5f * h || foot->x > view.size.x + 1.5f * h) continue;
        float rise = actor.model == "mascot" ? max(1.25f * h + 40, 1.6f * h) : 1.25f * h;
        rows.push_back(V2{foot->y - rise, foot->y + .25f * h});
    }
    return rows;
}

bool Stage::hasForeground() const {
    return std::any_of(draws.begin(), draws.end(), [](const auto& draw) { return draw.foreground; });
}

void Stage::draw(Gpu& gpu, Bindings b, bool foreground) const {
    // Both groups cast contact shadows on the ground before the columns.
    if (!foreground)
        for (auto& draw : draws) {
            if (draw.bounds.z <= 0) continue;
            b.buffers[45] = gpu.uniform(draw.options);
            b.buffers[46] = gpu.uniform(draw.bounds);
            gpu.draw({"contactFragment", "contactVertex", Blend::preserveEmission, Depth::test, true}, b, 4);
        }
    for (auto& draw : draws) {
        if (draw.foreground != foreground) continue;
        auto& model = *draw.figure;
        auto frame = draw.parameters;
        frame.mesh.x = model.vertices;
        frame.mesh.y = model.shapes;
        b.buffers[47] = gpu.uniform(frame);
        b.buffers[48] = gpu.array(draw.bones);
        b.buffers[49] = {model.mesh};
        b.buffers[50] = {model.deltas};
        b.textures[9] = model.albedo;
        b.textures[10] = model.surface;
        gpu.draw({"vinylFragment", "castVertex", Blend::opaque, Depth::solid}, b, model.opaque, 1, 0, 0,
                 model.index);
        if (model.indices > model.opaque)
            gpu.draw({"vinylFragment", "castVertex", Blend::glass, Depth::solid}, b,
                     model.indices - model.opaque, 1, model.opaque, 0, model.index);
    }
}
void Stage::drawStills(Gpu& gpu) const {
    for (auto& [image, rect] : stills) {
        Bindings b;
        b.buffers[42] = gpu.uniform(std::array<V4, 2>{rect, V4{0, 0, 1, 1}});
        b.buffers[43] = gpu.uniform(1.f);
        b.textures[0] = image;
        gpu.draw({"duelTextFragment", "duelTextVertex", Blend::preserveEmission, Depth::none, true}, b, 4);
    }
}
} // namespace earth::cast
