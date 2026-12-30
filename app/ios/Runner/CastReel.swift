import Foundation

/// A 16-second route on both the simulator and phone. Image capture,
/// animation and the off control all use normal placement commands.
final class CastReel {
    struct Cue {
        let time: Double
        let clip: CastClip
        init(_ t: Double, _ name: CastClip) { time = t; clip = name }
    }
    static let cues: [Cue] = [
        Cue(0,.welcome),Cue(1.15,.wave),Cue(2.15,.point),Cue(3.25,.rain),Cue(4.5,.snow),
        Cue(5.75,.heat),Cue(7,.cheer),Cue(8.1,.gauge),Cue(9.25,.wait),Cue(10.35,.oops),
        Cue(11.35,.dance),Cue(13.1,.shuffle),Cue(14.90,.landing)
    ]
    let model: CastModel
    let move: CastInteraction?
    var needsProp: Bool { move != nil || tour || initial == .gauge }
    let initial: CastClip
    let fill: Float
    let control, flat, reduced, fault: Bool
    let anchor: CastAnchor
    private let fixed: Double?
    let delay: Double
    private let tour: Bool
    private let spin: Bool
    private var last = 0
    var start: Double = 0
    var angle: Float = 0
    var action: String {
        if let move { return move.rawValue }
        if model != .mascot { return spin ? "turntable" : "idle" }
        return tour ? Self.cues[last].clip.rawValue : initial.rawValue
    }

    init?(_ env: [String:String]) {
        guard let choice = env["GLOBE_CAST_DEMO"], ["on","off","fault","flat"].contains(choice) else { return nil }
        model = CastModel(rawValue: env["GLOBE_CAST_MODEL"] ?? "") ?? .mascot
        let value = Float(env["GLOBE_CAST_FILL"] ?? "") ?? model.fit.sample
        fill = value.isFinite ? clamp(value) : model.fit.sample
        control = choice == "off"
        fault = choice == "fault"
        flat = choice == "flat"
        reduced = env["GLOBE_CAST_REDUCED"] == "1"
        let single = CastClip(rawValue: env["GLOBE_CAST_CLIP"] ?? "")
        initial = single ?? .welcome
        move = CastInteraction(rawValue: env["GLOBE_CAST_ACTION"] ?? "")
        tour = model == .mascot && single == nil && move == nil
        spin = env["GLOBE_CAST_SPIN"] == "1"
        fixed = Double(env["GLOBE_CAST_TIME"] ?? "")
        delay = env["GLOBE_MODE"] == "capture" ? Double(env["GLOBE_CAST_DELAY"] ?? "") ?? 0 : 0
        let pos = (env["GLOBE_CAST_AT"] ?? "").split(separator: ",").compactMap { Float($0) }
        if pos.count == 3, pos.allSatisfy(\.isFinite), pos[2] > 0 {
            let type = CastAnchor.Plane(rawValue: env["GLOBE_CAST_PLANE"] ?? "") ?? .globe
            anchor = CastAnchor(plane: type,coordinate: V2(pos[0],pos[1]),height: pos[2])
        } else { anchor = CastAnchor.hero }
    }

    func tick(_ now: Double, stage: CastStage, reduced enabled: Bool) -> Double {
        guard start > 0 else { return now }
        let t = fixed ?? max(0,now-start)
        angle = spin ? Float(t)*Float.pi/3 : 0
        if let move {
            let lap = Int(t/Double(move.duration))
            if lap > last {
                last = lap
                if !control {
                    let when = start + Double(lap)*Double(move.duration)
                    stage.apply(.interact("demo",move,nil),now: when,reduced: enabled || reduced)
                }
            }
        }
        while tour && last+1 < Self.cues.count, t >= Self.cues[last+1].time {
            last += 1
            let cue = Self.cues[last]
            if !control {
                let when = start+cue.time
                stage.apply(.play("demo",cue.clip),now: when,reduced: enabled || reduced)
                if cue.clip == .cheer || cue.clip == .shuffle {
                    stage.apply(.score("demo"),now: when,reduced: enabled || reduced)
                }
            }
        }
        return start+t
    }
}


/// Clock for the opt-in look-development reel. Do not drive the benchmark
/// clock or re-place the model at the seam. Its last pose crossfades into
/// the next greeting even when the display pauses for several cycles.
final class CastPreview {
    let moves: [CastInteraction]
    private var start: Double?
    private var lastMove = 0

    let reading: Float
    init(moves: [CastInteraction] = [], reading: Float = 0.73) {
        self.moves = moves
        self.reading = reading
    }
    private var next = 1
    private static let duration = 16.5

    func advance(_ motion: inout CastAnimator, at now: Double, reduced: Bool) {
        guard !reduced else { return }
        if !moves.isEmpty {
            var origin = start ?? motion.started
            let length = moves.reduce(0.0) { $0+Double($1.duration) }
            if now-origin >= length {
                origin += floor((now-origin)/length)*length
                lastMove = -1
            }
            start = origin
            var begins = origin
            for (index,move) in moves.enumerated() {
                let end = begins+Double(move.duration)
                if now < end {
                    if lastMove != index {
                        motion.interact(move,at: begins,reduced: false)
                        lastMove = index
                    }
                    break
                }
                begins = end
            }
            return
        }
        // Use the timestamp of the placement, independent of how late
        // the first display callback happens to be.
        var origin = start ?? motion.started
        start = origin
        let cycles = floor(max(0,now-origin)/Self.duration)
        if cycles > 0 {
            origin += cycles*Self.duration
            start = origin
            next = 1
            motion.repeatPreview(at: origin)
        }
        while next < CastReel.cues.count {
            let cue = CastReel.cues[next]
            let when = origin+cue.time
            guard now >= when else { break }
            motion.play(cue.clip,at: when,reduced: false)
            if cue.clip == .cheer || cue.clip == .shuffle { motion.score(at: when) }
            next += 1
        }
    }

    func anchor(in view: Projection, for model: CastModel) -> CastAnchor {
        let wide = view.size.x > view.size.y
        let foot = wide ? V2(0.30,0.55) : V2(0.50,0.435)
        let height = min(174,view.size.x*0.415,view.size.y*(wide ? 0.25 : 0.196))
        if model.isCity {
            // The sample can be unrelated to the bar under the finger. Keep
            // it in the foreground and ease out of the center during focus.
            // Distance is continuous for flight, pinch and the return trip.
            let t = ramp(1.16,0.66,view.distance)
            let small = min(height*0.68,view.size.x*0.28)
            let y = wide ? 0.50 : max(0.34,(145+small*1.08)/view.size.y)
            let corner = V2(0.235,y)
            return CastAnchor(plane: .card,coordinate: foot+(corner-foot)*t,
                              height: height+(small-height)*t)
        }
        return CastAnchor(plane: .globe,coordinate: foot,height: height)
    }
}
