import Foundation
import simd

/// A channel argument is a catalog key, never an asset path. An unpaired
/// request uses an authored mandatory prop but leaves optional dust to the UI.
struct CastCueRequest: Equatable {
    let name: String
    let prop, propCue: String?

    static func valid(_ value: String) -> Bool {
        let bytes = value.utf8
        return (1...64).contains(bytes.count) && bytes.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 95
        }
    }

    init?(_ args: [String:Any]) {
        guard let name = args["cue"] as? String, Self.valid(name) else { return nil }
        self.name = name
        if args["prop"] == nil && args["propCue"] == nil {
            prop = nil
            propCue = nil
        } else {
            guard let part = args["prop"] as? String, Self.valid(part),
                  let take = args["propCue"] as? String, Self.valid(take) else { return nil }
            prop = part
            propCue = take
        }
    }
}

/// CPU tracks survive graphics resets. A companion has no independent time,
/// camera transform or feedback stream.
struct CastTracks {
    let primary: CastTake
    let companion: CastTake?
}

/// Asset-worker only. Curves are decoded once for repeated actors on the
/// same shelf. A bounded cache also handles an open-ended catalog.
final class CastCueLibrary {
    private struct Catalog: Decodable {
        struct Entry: Decodable {
            let rig: String
            let duration, still: Int
            let impacts: [Int]
            let loop: Bool
            let prop, propCue: String?
            let optionalProp: Bool?
        }
        struct Piece: Decodable {}
        let version, ticksPerSecond: Int
        let cues: [String:Entry]
        let pieces: [String:Piece]?
    }

    private let assets: Assets
    private var cached: Catalog?
    private var takes = [String:CastTake]()
    private var recent = [String]()

    init(assets: Assets) { self.assets = assets }

    func trim() {
        takes.removeAll()
        recent.removeAll()
    }

    private func catalog() throws -> Catalog {
        if let cached { return cached }
        let data = try assets.load("cast/motion-catalog.json")
        guard data.count <= 1_000_000 else { throw CastTake.Failure.invalidSheet }
        let value = try JSONDecoder().decode(Catalog.self,from: data)
        guard value.version == 1, value.ticksPerSecond == 600 else { throw CastTake.Failure.invalidSheet }
        cached = value
        return value
    }

    private func read(_ key: String, entry: Catalog.Entry) throws -> CastTake {
        if let take = takes[key] {
            recent.removeAll { $0 == key }
            recent.append(key)
            return take
        }
        guard CastCueRequest.valid(key) else { throw CastTake.Failure.invalidSheet }
        let take = try CastTake(data: assets.load("cast/motion-\(key).cue"))
        guard take.name == key, take.rig == entry.rig, take.duration == entry.duration,
              take.impacts == entry.impacts, take.loop == entry.loop, take.still == entry.still else {
            throw CastTake.Failure.invalidSheet
        }
        if recent.count >= 24 { takes.removeValue(forKey: recent.removeFirst()) }
        takes[key] = take
        recent.append(key)
        return take
    }

    // Only these roles share a stage across rigs. Compare complete names:
    // Flex and Slump have identical timing but opposite winners.
    private static let avatars = [
        "bearAvatar":"Bear", "boltAvatar":"Bolt", "cactusAvatar":"Cactus", "dropAvatar":"Drop",
        "penguinAvatar":"Penguin", "snowmanAvatar":"Snowman", "sunAvatar":"Sun", "yetiAvatar":"Yeti"
    ]

    private func partner(for request: CastCueRequest, entry: Catalog.Entry) throws -> (String,String) {
        guard let prop = entry.prop, let key = entry.propCue else { throw CastTake.Failure.wrongRig }
        guard let rig = request.prop, let cue = request.propCue, rig != prop || cue != key else {
            return (prop,key)
        }
        guard entry.optionalProp != true, !entry.loop, entry.impacts.count == 1,
              let left = Self.avatars[entry.rig], let original = Self.avatars[prop],
              let right = Self.avatars[rig],
              let beat = ["Stare","Flex","Slump","Shake"].first(where: { request.name == "duel"+$0+left }),
              key == "rival"+beat+original, cue == "rival"+beat+right else {
            throw CastTake.Failure.wrongRig
        }
        return (rig,cue)
    }

    func load(_ request: CastCueRequest, model: CastModel, joints: [CastMesh.Joint]) throws -> CastTracks {
        let book = try catalog()
        guard let entry = book.cues[request.name], entry.rig == model.rawValue ||
                (entry.rig == "city" && model.isCity) else { throw CastTake.Failure.wrongRig }
        let primary = try read(request.name,entry: entry)
        try primary.check(model: model.rawValue,bones: joints)
        if request.prop == nil && (entry.optionalProp == true || (entry.prop == nil && entry.propCue == nil)) {
            return CastTracks(primary: primary,companion: nil)
        }
        let (prop,key) = try partner(for: request,entry: entry)
        guard CastCueRequest.valid(prop), book.pieces?[prop] != nil || CastModel(rawValue: prop) != nil,
              let other = book.cues[key], other.rig == prop,
              other.prop == nil, other.propCue == nil else { throw CastTake.Failure.wrongRig }
        let part = try read(key,entry: other)
        guard part.duration == primary.duration, part.loop == primary.loop,
              part.still == primary.still, part.impacts.isEmpty else { throw CastTake.Failure.invalidSheet }
        return CastTracks(primary: primary,companion: part)
    }
}

/// Time advances on the display thread. The GPU command must be committed
/// before we consume an impact. A skipped submission cannot lose a contact.
final class CastPlayback {
    let tracks: CastTracks
    let slot: String
    private(set) var started: Double?
    private var cursor = 0

    init(_ tracks: CastTracks, slot: String) {
        self.tracks = tracks
        self.slot = slot
    }

    var hasContacts: Bool { cursor < tracks.primary.impacts.count }

    func begin(at time: Double) {
        if started == nil { started = time }
    }

    func elapsed(at time: Double) -> Double {
        max(0,time-(started ?? time))
    }

    func moving(at time: Double) -> Bool {
        tracks.primary.loop || elapsed(at: time) < Double(tracks.primary.duration)/600
    }

    func sample(at time: Double, quiet: Bool, city: @autoclosure () -> CastPose) -> (CastPose,CastPose?) {
        let t = Float(elapsed(at: time))
        let base = !quiet && tracks.primary.rig == "city" ? city() : CastPose()
        return (tracks.primary.sample(t,reduced: quiet,over: base),
                tracks.companion?.sample(t,reduced: quiet))
    }

    func committed(at time: Double, reduced: Bool, emit: ([String:Any]) -> Void) {
        guard started != nil else { return }
        let main = tracks.primary
        // Tolerate rounding in a subtraction of two long-running media times.
        let tick = elapsed(at: time)*600 + 0.000001
        while cursor < main.impacts.count {
            let contact = main.impacts[cursor]
            guard reduced || Double(contact) <= tick else { break }
            let index = cursor
            cursor = reduced ? main.impacts.count : cursor+1
            if reduced && index != 0 { break }
            emit(["slot":slot,"cue":main.name,"index":index,"tick":contact,
                  "hit":Double(contact)/600,"seconds":Double(main.duration)/600,"reduced":reduced])
        }
    }
}
