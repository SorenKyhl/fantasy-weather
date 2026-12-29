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
    let initial: CastClip
    let control, flat, reduced, fault: Bool
    let anchor: CastAnchor
    private let fixed: Double?
    let delay: Double
    private let tour: Bool
    private let spin: Bool
    private var last = 0
    var start: Double = 0
    var angle: Float = 0
    var action: String { tour ? Self.cues[last].clip.rawValue : initial.rawValue }

    init?(_ env: [String:String]) {
        guard let choice = env["GLOBE_CAST_DEMO"], ["on","off","fault","flat"].contains(choice) else { return nil }
        model = CastModel(rawValue: env["GLOBE_CAST_MODEL"] ?? "") ?? .mascot
        control = choice == "off"
        fault = choice == "fault"
        flat = choice == "flat"
        reduced = env["GLOBE_CAST_REDUCED"] == "1"
        let single = CastClip(rawValue: env["GLOBE_CAST_CLIP"] ?? "")
        initial = single ?? .welcome
        tour = single == nil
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
