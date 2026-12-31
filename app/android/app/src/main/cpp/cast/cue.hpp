#pragma once
#include "rig.hpp"
#include <deque>

namespace earth::cast {
struct CueRequest {
    string name, prop, propCue;
    bool operator==(const CueRequest&) const = default;
    static optional<CueRequest> parse(const Json& args);
    static bool valid(string_view key);
};

// Motion only. Bind poses, materials and inverse skinning continue to come
// from the same CST1. See app/tool/cast/studio/Take.swift for the wire format.
struct Take {
    struct Curve {
        string name;
        char kind;
        vector<int> ticks;
        vector<V4> values;
        V4 read(float tick) const;
    };
    string name, rig;
    int duration, still;
    vector<int> impacts;
    bool loop;
    vector<Curve> curves;
    explicit Take(const Json& sheet);
    static Take decode(Data compressed);
    void check(const string& model, const Rig& bones) const;
    Pose sample(float seconds, bool reduced = false, Pose pose = {}) const;
};
using Motion = std::shared_ptr<const Take>;
struct Tracks {
    Motion primary, companion;
};

// Only accessed on the asset worker. Active actors keep their own shared
// references even when the least recently used take is evicted.
class CueLibrary {
  public:
    explicit CueLibrary(Reader reader) : read(std::move(reader)) {}
    Tracks load(const CueRequest& request, const string& model, const Rig& bones);

  private:
    Reader read;
    Json catalog;
    std::deque<Motion> recent;
    Motion take(const string& key);
};

// This is value state, including the contact cursor. Vulkan recovery can
// snapshot it without retaining any device resource or replaying feedback.
struct Playback {
    Tracks tracks;
    optional<double> start;
    size_t cursor = 0;
    void begin(double time) {
        if (!start) start = time;
    }
    double elapsed(double time) const { return std::max(0., time - start.value_or(time)); }
    bool moving(double time) const {
        return tracks.primary->loop || elapsed(time) < tracks.primary->duration / 600.;
    }
    bool pending() const { return cursor < tracks.primary->impacts.size(); }
    void committed(const string& slot, double time, bool reduced, Json& events);
};
} // namespace earth::cast
