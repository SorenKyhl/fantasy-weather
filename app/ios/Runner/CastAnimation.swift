import Foundation
import simd

extension CastPose {
    /// Cross sections follow a quadratic spine. Each has its own
    /// transform in the torso frame, so the full sleeve stays connected
    /// even as the palm turns independently or a clip is interrupted.
    mutating func arm(_ direction: Float, middle: V3, hand: V3, turn: V3,
                      grip: Float, index: Float? = nil, thumb: Float? = nil) {
        let name = direction < 0 ? "L" : "R"
        let root = V3(0.54*direction,0.866,0.094)
        let control = middle*2-(root+hand)*0.5
        var last = V3(direction,0,0)
        var frame = simd_quatf(angle: direction*Float.pi/2,axis: V3(0,0,1))
        for i in 0...6 {
            let t = Float(i)/6
            let a = root+(control-root)*t, b = control+(hand-control)*t
            let p = a+(b-a)*t
            var part = CastTransform()
            part.shift = p-(root-V3(0,t*0.452,0))
            if simd_length_squared(b-a)>0.000001 {
                let tangent = normalize(b-a)
                frame = simd_quatf(from: last,to: tangent)*frame
                last = tangent
                part.axis = frame
            }
            self["arm"+name+String(i)] = part
        }
        let palm = "hand"+name
        self[palm].shift = hand - V3(direction*0.54,0.414,0.094)
        self[palm].turn = turn
        func fold(_ grip: Float) -> CastTransform {
            CastTransform(shift: V3(0,-0.068*grip,0.004*grip),turn: V3(1.42*grip,0,0),
                          size: V3(1-0.08*grip,1-0.50*grip,1+0.21*grip))
        }
        self["fingers"+name] = fold(grip)
        self["index"+name] = fold(index ?? grip)
        let bend = thumb ?? grip
        self["thumb"+name].turn = V3(1.41*bend,0,-direction*1.84*bend)
        self["thumb"+name].shift = V3(direction*0.063*bend,-0.046*bend,-0.002*bend)
        self["thumb"+name].size = V3(1+0.21*bend,1-0.28*bend,1+0.11*bend)
    }
}

enum CastClip: String, CaseIterable {
    case wave, point, rain, snow, heat, cheer, gauge, wait, oops, dance, shuffle
    case welcome, landing

    var still: Self {
        switch self {
        case .welcome: return .wave
        case .landing, .dance, .shuffle: return .cheer
        default: return self
        }
    }
}

/// Display-time sampling. On interruption, carry the incoming velocity of
/// the visible pose, including any prop and partially blended facial keys.
struct CastAnimator {
    private(set) var clip: CastClip
    private(set) var started: Double
    private(set) var action: CastInteraction?
    private var source, previous: CastPose?
    private var release: CastRelease?
    private var arcs = [String:CastArc]()
    private var scoring: Double?
    private(set) var celebrated = false
    var sockets: GaugeSockets?
    var hands: CastHands?
    var portrait: [CastMesh.Joint]?
    var value: Float = 0.74
    var model = "mascot"

    init(_ clip: CastClip, at time: Double) {
        self.clip = clip
        started = time
        celebrated = clip == .landing
    }

    mutating func beginPlayback(at time: Double) {
        started = time
        release = nil
        arcs.removeAll()
        source = nil
        previous = nil
        if scoring != nil { scoring = time }
    }

    private mutating func interrupt(_ t: Double, reduced: Bool) {
        // During a grip, interpolating two completed skeletons would cut
        // through the solid staff. Finish or unwind the physical reach on
        // its own path. A second interruption only changes the destination.
        if !reduced, let release, t < release.end { return }
        if !reduced, let rig = sockets, let hands,
           let old = action ?? (clip == .gauge ? .lean : nil), old != .nudge,
           t-started >= 0.25,
           let departure = CastRelease(old,at: t,began: started,held: action == nil,fill: value) {
            release = departure
            started = departure.end
            previous = departure.pose(at: started-1.0/480,rig: rig,hands: hands)
            source = departure.pose(at: started,rig: rig,hands: hands)
        } else {
            let was = reduced ? nil : pose(at: t-1.0/480,reduced: false)
            let poseNow = reduced ? nil : pose(at: t,reduced: false)
            previous = was
            source = poseNow
            release = nil
            started = t
        }
    }

    private mutating func planTurn() {
        arcs.removeAll(keepingCapacity: true)
        guard let source else { return }
        let middle = sample(0.125,still: false)
        for (name,begin) in source.joints {
            arcs[name] = CastArc(begin,middle[name])
        }
    }

    mutating func play(_ target: CastClip, at t: Double, reduced: Bool) {
        guard target != .landing || !celebrated else { return }
        if target == .landing { celebrated = true }
        interrupt(t,reduced: reduced)
        action = nil
        clip = target
        planTurn()
    }

    mutating func interact(_ target: CastInteraction, at t: Double, reduced: Bool) {
        interrupt(t,reduced: reduced)
        action = target
        planTurn()
    }

    mutating func repeatPreview(at t: Double) {
        celebrated = false
        play(.welcome,at: t,reduced: false)
    }

    mutating func score(at t: Double) { scoring = t }

    func shine(at t: Double, reduced: Bool) -> Float {
        guard let scoring, !reduced else { return 0 }
        let phase = Float(t-scoring)
        return CastBeat.hold(0,0.09,0.1,0.54,phase)
    }

    func reflection(at t: Double) -> Float {
        guard let scoring else { return 0 }
        return CastBeat.ease(0,0.52,Float(t-scoring))
    }

    private func sample(_ elapsed: Float, still: Bool) -> CastPose {
        if let portrait {
            var p = CastPose.object(portrait,fill: value,at: elapsed,still: still,model: model)
            if action == .nudge, let sockets {
                p.look(at: sockets,time: elapsed,fill: value,still: still)
            }
            return p
        }
        if let sockets, let hands, action != nil || clip == .gauge {
            return CastPose.interaction(action ?? .lean,at: elapsed,fill: value,
                                        sockets: sockets,hands: hands,still: still,leaned: action == nil)
        }
        return CastPose.sample(still ? clip.still : clip,at: elapsed,still: still)
    }

    func pose(at t: Double, reduced: Bool) -> CastPose {
        if !reduced, let release, t < release.end, let sockets, let hands {
            return release.pose(at: t,rig: sockets,hands: hands)
        }
        let elapsed: Float = reduced ? 0 : Float(max(0,t-started))
        let target = sample(elapsed,still: reduced)
        guard !reduced, let source, let previous, elapsed < 0.25 else { return target }
        if elapsed == 0 { return source }
        let advance = elapsed*exp(-28*elapsed)*480
        let moving = previous.mix(source,1+advance)
        return moving.mix(target,CastBeat.ease(0,0.25,elapsed),arcs: arcs)
    }
}

extension CastPose {
    static let attachments = [
        "wet","pool","rain0","rain1","rain2","powder","drift","mound","catchL","catchR","flake0","flake1",
        "sun","sweat","tongue","fan","oops","paper0","paper1","paper2","paper3","paper4","paper5",
        "hello"
    ]

    mutating func show(_ name: String, _ size: Float = 1) {
        self[name].size = V3(repeating: max(0,size))
    }
}
