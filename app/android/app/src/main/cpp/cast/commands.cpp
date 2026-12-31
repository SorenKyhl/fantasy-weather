#include "stage.hpp"
namespace earth::cast {
namespace {
const std::map<string_view, string> rewards{{"weekTrophy", "revealWeek"},    {"seasonTrophy", "revealSeason"},
                                            {"snowBadge", "revealSnow"},     {"upsetBadge", "revealUpset"},
                                            {"lineupBadge", "revealLineup"}, {"inviteTicket", "showInvite"}};
}

void Preview::advance(Animator& motion, double now, bool reduced) {
    if (reduced) return;
    double origin = start.value_or(motion.started);
    if (!sequence.empty()) {
        double length = 0;
        for (auto move : sequence)
            length += durations[int(move)];
        if (now - origin >= length) {
            origin += floor((now - origin) / length) * length;
            last = -1;
        }
        start = origin;
        for (int i = 0; i < int(sequence.size()); ++i) {
            double end = origin + durations[int(sequence[i])];
            if (now < end) {
                if (last != i) {
                    motion.interact(sequence[i], origin, false);
                    last = i;
                }
                break;
            }
            origin = end;
        }
        return;
    }
    static constexpr std::pair<double, Clip> cues[]{
        {0, Clip::welcome},   {1.15, Clip::wave},  {2.15, Clip::point},  {3.25, Clip::rain},
        {4.5, Clip::snow},    {5.75, Clip::heat},  {7, Clip::cheer},     {8.1, Clip::gauge},
        {9.25, Clip::wait},   {10.35, Clip::oops}, {11.35, Clip::dance}, {13.1, Clip::shuffle},
        {14.9, Clip::landing}};
    double cycles = floor(std::max(0., now - origin) / 16.5);
    if (cycles > 0) {
        origin += cycles * 16.5;
        next = 1;
        motion.celebrated = false;
        motion.play(Clip::welcome, origin, false);
    }
    start = origin;
    while (next < int(std::size(cues))) {
        auto [time, clip] = cues[next];
        if (now < origin + time) break;
        motion.play(clip, origin + time, false);
        if (clip == Clip::cheer || clip == Clip::shuffle) motion.score(origin + time);
        ++next;
    }
}
Anchor Preview::anchor(const Projection& view, std::string_view model) {
    bool wide = view.size.x > view.size.y;
    bool card = model.starts_with("city") || rewards.contains(model) || model == "stamp" ||
                model == "crown" || model == "snowPuff";
    if (card && !wide) {
        // As the selected tower approaches, ease the preview into the
        // clear space below the header. Game placements own their anchors.
        float t = ramp(1.16f, .66f, view.distance);
        float header = std::min(166.f, .235f * view.size.y);
        float start = .394f * view.size.y;
        float end = std::max(header + 64, .286f * view.size.y);
        float bottom = start + (end - start) * t;
        float h = min(174, view.size.x * (.415f - .20f * t), .88f * (bottom - header));
        return {"card", {.5f - .30f * t, bottom / view.size.y}, h};
    }
    return {card ? "card" : "globe", wide ? V2{.30f, .55f} : V2{.50f, .435f},
            min(174, view.size.x * .415f, view.size.y * (wide ? .25f : .196f))};
}
void Actor::begin(double now) {
    motion.beginPlayback(now);
    if (preview && preview->sequence.empty() && model != "mascot") level.rise(now + .2);
}
void Actor::transition() {
    outgoing = lastPose;
    switchedAt.reset();
}
void Actor::select(optional<CueRequest> request, bool restart) {
    if (!restart && request == cue) return;
    if (!request && playback) transition();
    if (!request) partner.reset();
    job = 0;
    cue = std::move(request);
    playback.reset();
    contact.reset();
}
const string* Actor::partnerModel() const {
    if (awaiting()) return partner ? &partner->model : nullptr;
    if (playback && playback->tracks.companion) return &playback->tracks.companion->rig;
    return nullptr;
}
const Pose& Actor::partnerPose(double time, bool reduced) {
    if (!awaiting()) {
        const auto& track = *playback->tracks.companion;
        partner = Partner{track.rig, track.sample(float(playback->elapsed(time)), reduced)};
    }
    return partner->pose;
}
Pose Actor::blend(Pose target, double time, bool reduced) {
    if (outgoing && !reduced) {
        if (!switchedAt) switchedAt = time;
        float dt = max(0, float(time - *switchedAt));
        if (dt < .08f)
            target = outgoing->toward(target, ease(0, .08f, dt));
        else
            outgoing.reset();
    } else
        outgoing.reset();
    lastPose = target;
    return target;
}
void Actor::bind(const Figure& figure, const Figure* gauge, double now, bool reduced) {
    if (model.ends_with("Avatar")) motion.portrait = figure.rig;
    motion.hands = figure.hands;
    if (!gauge && paired())
        waited = true;
    else if (waited) {
        if (motion.clip == Clip::gauge && !motion.action && !pending) motion.play(Clip::gauge, now, reduced);
        waited = false;
    }
    motion.sockets = gauge ? gauge->sockets : nullptr;
    motion.value = level.read(now, reduced);
    if (motion.sockets && pending) {
        motion.interact(*pending, now, reduced);
        pending.reset();
        if (preview) motion.beginPlayback(now);
    }
}

namespace {
struct Command {
    string action, model;
    optional<string> slot;
    optional<Move> move;
    optional<float> fill;
    Clip clip = Clip::wave;
    optional<CueRequest> cue;
    Anchor anchor;
    bool timed() const {
        return action == "place" || action == "play" || action == "interact" || action == "preview" ||
               action == "previewGauge";
    }

    // Parse and validate the entire message before looking up the slot.
    // This distinguishes a malformed command from a valid but inactive one.
    explicit Command(const Json& args) : action(args.at("action").get<string>()) {
        auto fraction = [](const Json& field) {
            float value = number(field);
            validate(value >= 0 && value <= 1);
            return value;
        };
        if (action == "prepare") {
            model = args.at("model").get<string>();
            validate(models.contains(model));
            return;
        }
        if (action == "clear" && !args.contains("slot")) return;
        if (action == "previewGauge") {
            slot = "";
            fill = fraction(args.at("fill"));
            if (args.contains("move")) move = Move(choice(args.at("move"), moves));
            model = move == Move::nudge ? "yetiAvatar" : "mascot";
            return;
        }
        if (action == "preview") {
            slot = "";
            validate(args.at("value").is_boolean());
            model = args.value("model", "mascot");
            validate(models.contains(model));
            fill = args.contains("fill") ? fraction(args.at("fill")) : models.at(model).sample;
            if (!args.at("value").get<bool>()) {
                action = "clear";
                model.clear();
            }
            return;
        }
        slot = args.at("slot").get<string>();
        validate(!slot->empty() && slot->size() <= 48);
        if (action == "score" || action == "clear") return;
        if (action == "fill") {
            fill = fraction(args.at("value"));
            return;
        }
        if (action == "interact") {
            validate(args.at("prop") == "snowGauge");
            move = Move(choice(args.at("move"), moves));
            if (args.contains("fill")) fill = fraction(args.at("fill"));
            return;
        }
        validate(action == "place" || action == "play");
        cue = CueRequest::parse(args);
        if (args.contains("clip")) clip = Clip(choice(args.at("clip"), clips));
        if (action == "play") return;
        model = args.at("model").get<string>();
        validate(models.contains(model));
        auto plane = args.at("plane").get<string>();
        float h = number(args.at("height")), x = number(args.at("x")), y = number(args.at("y"));
        fill = fraction(args.at("fill"));
        validate(h >= 8 && h <= 1600);
        if (plane == "location")
            validate(abs(x) <= 90 && abs(y) <= 180);
        else
            validate((plane == "card" || plane == "globe") && x >= 0 && y >= 0 && x <= 1 && y <= 1);
        anchor = Anchor{plane, {x, y}, h};
        if (args.contains("allowCityOverlap")) {
            const auto& value = args.at("allowCityOverlap");
            validate(value.is_boolean());
            anchor.allowCityOverlap = value.get<bool>();
        }
    }
};
} // namespace

void Activity::report(Json& events, const char* phase, double time, const Playback* verified) const {
    Json properties{{"action", action}, {"phase", phase}, {"model", model}};
    if (clip) properties["clip"] = clips[int(*clip)];
    if (move) properties["move"] = moves[int(*move)];
    if (verified) properties["cue"] = verified->tracks.primary->name;
    std::string_view state(phase);
    if (state == "finish" || state == "cancel") {
        double duration = std::isfinite(time - began) ? std::clamp(time - began, 0., 86400.) : 0;
        properties["duration_ms"] = int(std::lround(duration * 1000));
    }
    events.push_back(
        Json::array({"telemetry", {{"event", "client.globe.cast"}, {"properties", std::move(properties)}}}));
}

void Stage::apply(const Json& args, double now, bool reduced, Json* events) {
    optional<Command> parsed;
    try {
        parsed.emplace(args);
    } catch (const std::exception&) {
        if (events) Activity{"unknown", "unknown", now, {}, {}}.report(*events, "reject", now);
        throw;
    }
    if (study) {
        // The synchronized study reel drives its own timeline. As on Metal
        // only ordinary user commands produce cast activities.
        events = nullptr;
        now = 0;
        reduced |= study->reduced;
    }
    const auto& request = *parsed;
    const auto& action = request.action;
    const auto& slot = request.slot;
    auto findActor = [&] {
        return std::find_if(actors.begin(), actors.end(),
                            [&](const auto& a) { return slot && a.slot == *slot; });
    };
    auto it = findActor();
    const bool exists = it != actors.end();
    const string name = !request.model.empty() ? request.model : exists ? it->model : "unknown";
    Activity activity{action, name, now, {}, request.move};
    if (name == "mascot" && (action == "place" || action == "play")) activity.clip = request.clip;
    const bool preview = action == "preview" || action == "previewGauge";
    const bool keepsMotion = action == "place" && exists && it->model == name && it->cue == request.cue &&
                             (name != "mascot" || it->motion.clip == request.clip);
    // Compare before applying the new anchor. Flutter may place a moving
    // actor every frame while its fill is still travelling toward the target.
    const bool layoutOnly = keepsMotion && it->level.target == *request.fill &&
                            it->anchor.plane == request.anchor.plane &&
                            it->anchor.allowCityOverlap == request.anchor.allowCityOverlap;
    bool accepted = true;
    if (action == "place" || preview)
        accepted = exists || actors.size() < 16;
    else if (action == "interact")
        accepted = exists && (request.move == Move::nudge ? name.ends_with("Avatar") : name == "mascot");
    else if (action == "play")
        accepted = exists && (name == "mascot" || request.cue.has_value());
    else if (action == "fill" || action == "score")
        accepted = exists;
    if (!accepted) {
        if (events) activity.report(*events, "reject", now);
        throw std::invalid_argument("Inactive cast slot or incompatible command");
    }
    // A layout pass may acknowledge a new anchor without interrupting the
    // existing move. Only a successfully decoded take can supply a cue.
    auto cancel = [&](Actor& actor) {
        if (events && actor.activity)
            actor.activity->report(*events, "cancel", now, actor.playback ? &*actor.playback : nullptr);
        actor.activity.reset();
        actor.finish.reset();
    };
    if (action == "clear" && !slot) {
        for (auto& actor : actors)
            cancel(actor);
    } else if (exists && !keepsMotion && (request.timed() || action == "clear"))
        cancel(*it);

    if (action == "prepare")
        load(name, true);
    else if (action == "clear") {
        if (!slot) {
            actors.clear();
            clearModels();
            fallback.clear();
        } else {
            if (exists) actors.erase(it);
            if (slot->empty() && actors.empty()) clearModels();
        }
    } else if (preview) {
        if (exists) actors.erase(it);
        float value = *request.fill;
        if (action == "previewGauge") {
            auto& actor = actors.emplace_back("", name, Anchor{}, Clip::wave,
                                              request.move == Move::hug ? 1 : value, now);
            auto& reel = actor.preview.emplace();
            reel.reading = value;
            if (request.move)
                reel.sequence.push_back(*request.move);
            else
                for (int i = 0; i < int(Move::nudge); ++i)
                    reel.sequence.push_back(Move(i));
            actor.pending = reel.sequence.front();
        } else {
            auto& actor =
                actors.emplace_back("", name, Anchor{}, Clip::welcome, name == "lightning" ? 1 : value, now);
            actor.preview.emplace();
            actor.begin(now);
            if (auto found = rewards.find(name); found != rewards.end())
                actor.select(CueRequest{found->second, {}, {}});
        }
        load(name);
        if (action == "previewGauge" || name == "mascot") load("snowGauge");
    } else if (action == "place") {
        if (exists && it->model == name) {
            it->anchor = request.anchor;
            if (request.cue) it->pending.reset();
            it->select(request.cue);
            if (name == "mascot" && it->motion.clip != request.clip) {
                it->pending.reset();
                it->motion.play(request.clip, now, reduced);
            }
            it->level.set(*request.fill, now, reduced);
        } else {
            if (exists) actors.erase(it);
            auto& actor = actors.emplace_back(*slot, name, request.anchor, request.clip, *request.fill, now);
            actor.select(request.cue);
            if (!request.cue && study && *slot == "demo" && study->move) {
                actor.pending = study->move;
                load("snowGauge");
            }
        }
        load(name);
        if (name == "mascot" && request.clip == Clip::gauge) load("snowGauge");
    } else if (action == "interact") {
        if (request.fill)
            it->level.set(*request.fill, now, reduced);
        else if (request.move == Move::hug)
            it->level.set(1, now, reduced);
        it->select({});
        load("snowGauge");
        it->pending = request.move;
        if (auto model = figure(name)) it->bind(*model, figure("snowGauge"), now, reduced);
    } else if (action == "play") {
        it->pending.reset();
        it->select(request.cue, true);
        if (name == "mascot" && request.clip == Clip::gauge) load("snowGauge");
        if (name == "mascot" || it->motion.action) it->motion.play(request.clip, now, reduced);
    } else if (action == "fill")
        it->level.set(*request.fill, now, reduced);
    else if (action == "score")
        it->motion.score(now);

    if (!events || layoutOnly) return;
    if (request.timed()) activity.report(*events, "start", now);
    if (request.timed() && !keepsMotion)
        findActor()->activity = std::move(activity);
    else
        activity.report(*events, "finish", now, keepsMotion && it->playback ? &*it->playback : nullptr);
}
} // namespace earth::cast
