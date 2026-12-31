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
    job = 0;
    cue = std::move(request);
    playback.reset();
    contact.reset();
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

void Stage::apply(const Json& args, double now, bool reduced) {
    if (study) {
        now = 0;
        reduced |= study->reduced;
    }
    auto action = args.at("action").get<string>();
    auto fraction = [](const Json& field) {
        float value = number(field);
        validate(value >= 0 && value <= 1);
        return value;
    };
    if (action == "prepare") {
        auto name = args.at("model").get<string>();
        validate(models.contains(name));
        load(name, true);
        return;
    }
    if (action == "clear" && !args.contains("slot")) {
        actors.clear();
        clearModels();
        fallback.clear();
        return;
    }
    bool preview = action == "preview" || action == "previewGauge";
    string key = preview ? "" : args.at("slot").get<string>();
    validate(preview || (!key.empty() && key.size() <= 48));
    auto it = std::find_if(actors.begin(), actors.end(), [&](auto& a) { return a.slot == key; });
    auto remove = [&] {
        if (it != actors.end()) actors.erase(it);
    };
    auto room = [&] { validate(it != actors.end() || actors.size() < 16); };
    if (preview) {
        if (action == "previewGauge") {
            float value = fraction(args.at("fill"));
            optional<Move> move;
            if (args.contains("move")) move = Move(choice(args.at("move"), moves));
            string name = move == Move::nudge ? "yetiAvatar" : "mascot";
            room();
            remove();
            auto& actor =
                actors.emplace_back("", name, Anchor{}, Clip::wave, move == Move::hug ? 1 : value, now);
            auto& reel = actor.preview.emplace();
            reel.reading = value;
            if (move)
                reel.sequence.push_back(*move);
            else
                for (int i = 0; i < int(Move::nudge); ++i)
                    reel.sequence.push_back(Move(i));
            actor.pending = reel.sequence.front();
            load(name);
            load("snowGauge");
        } else {
            validate(args.at("value").is_boolean());
            auto name = args.value("model", "mascot");
            validate(models.contains(name));
            float value = args.contains("fill") ? fraction(args.at("fill")) : models.at(name).sample;
            if (args.at("value") == false) {
                remove();
                if (actors.empty()) clearModels();
                return;
            }
            room();
            remove();
            auto& actor =
                actors.emplace_back("", name, Anchor{}, Clip::welcome, name == "lightning" ? 1 : value, now);
            actor.preview.emplace();
            actor.begin(now);
            if (auto found = rewards.find(name); found != rewards.end())
                actor.select(CueRequest{found->second});
            load(name);
            if (name == "mascot") load("snowGauge");
        }
        return;
    }
    if (action == "clear") {
        remove();
        return;
    }
    auto clip = [&] { return args.contains("clip") ? Clip(choice(args.at("clip"), clips)) : Clip::wave; };
    if (action == "place") {
        auto cue = CueRequest::parse(args);
        auto name = args.at("model").get<string>(), plane = args.at("plane").get<string>();
        validate(models.contains(name));
        auto anim = clip();
        float h = number(args.at("height")), x = number(args.at("x")), y = number(args.at("y"));
        float value = fraction(args.at("fill"));
        validate(h >= 8 && h <= 1600);
        if (plane == "location")
            validate(abs(x) <= 90 && abs(y) <= 180);
        else
            validate((plane == "card" || plane == "globe") && x >= 0 && y >= 0 && x <= 1 && y <= 1);
        Anchor anchor{plane, {x, y}, h};
        if (args.contains("allowCityOverlap")) {
            const auto& value = args.at("allowCityOverlap");
            validate(value.is_boolean());
            anchor.allowCityOverlap = value.get<bool>();
        }
        if (it != actors.end() && it->model == name) {
            it->anchor = anchor;
            if (cue) it->pending.reset();
            it->select(cue);
            if (name == "mascot" && it->motion.clip != anim) {
                it->pending.reset();
                it->motion.play(anim, now, reduced);
            }
            it->level.set(value, now, reduced);
        } else {
            room();
            remove();
            auto& actor = actors.emplace_back(key, name, anchor, anim, value, now);
            actor.select(cue);
            if (!cue && study && key == "demo" && study->move) {
                actor.pending = study->move;
                load("snowGauge");
            }
        }
        load(name);
        if (name == "mascot" && anim == Clip::gauge) load("snowGauge");
        return;
    }
    validate(it != actors.end());
    auto& a = *it;
    if (action == "interact") {
        validate(args.at("prop") == "snowGauge");
        auto move = Move(choice(args.at("move"), moves));
        validate(move == Move::nudge ? a.model.ends_with("Avatar") : a.model == "mascot");
        if (args.contains("fill"))
            a.level.set(fraction(args.at("fill")), now, reduced);
        else if (move == Move::hug)
            a.level.set(1, now, reduced);
        a.select({});
        load("snowGauge");
        a.pending = move;
        if (auto model = figure(a.model)) a.bind(*model, figure("snowGauge"), now, reduced);
    } else if (action == "play") {
        auto cue = CueRequest::parse(args);
        validate(a.model == "mascot" || cue.has_value());
        auto anim = clip();
        a.pending.reset();
        a.select(cue, true);
        if (a.model == "mascot" && anim == Clip::gauge) load("snowGauge");
        if (a.model == "mascot" || a.motion.action) a.motion.play(anim, now, reduced);
    } else if (action == "fill")
        a.level.set(fraction(args.at("value")), now, reduced);
    else if (action == "score")
        a.motion.score(now);
    else
        validate(false);
}
} // namespace earth::cast
