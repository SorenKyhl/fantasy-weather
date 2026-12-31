// Mac-only integration check. Link the production command parser, track
// cache, display-clock sampler, anchor, camera and CST1 mesh. The only
// adapters are for the asset directory and an unused weather fixture.
import Foundation
import MetalKit
import simd

struct Assets {
    let folder: URL
    func load(_ key: String) throws -> Data {
        precondition(key.hasPrefix("cast/"))
        return try Data(contentsOf: folder.appendingPathComponent(String(key.dropFirst(5))))
    }
}

enum WeatherStudy {
    enum Example {
        case lightning
        var report: Self { fatalError("No weather preview in a cast placement test") }
        var levels: V3 { fatalError("No station observations here") }
    }
}

private struct Skin {
    let joints: [CastMesh.Joint]
    let points: [Sample]
    let deltas: [[V4]]

    init(_ mesh: CastMesh) {
        joints = mesh.joints
        points = Sample.read(mesh) { _ in true }
        precondition(points.count == mesh.count)
        deltas = mesh.deltas.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            mesh.shapes.indices.map { k in
                (0..<mesh.count).map { i in
                    let p = (k*mesh.count+i)*12
                    func scalar(_ j: Int) -> Float {
                        raw.loadUnaligned(fromByteOffset: p+4*j, as: Float.self)
                    }
                    return V4(scalar(0),scalar(1),scalar(2),0)
                }
            }
        }
    }

    // Project each skinned vertex using the same perspective division as
    // castProject. Zero-scale attachments have no covered fragments.
    func bounds(_ pose: CastPose, through lens: CastMatrix) -> V4 {
        let matrices = pose.matrices(joints).map { lens*$0 }
        var bounds = V4(repeating: -Float.infinity)
        for (i,v) in points.enumerated() {
            var p = v.p
            for k in deltas.indices { p += pose.expression[k]*deltas[k][i] }
            var q = matrices[v.first]*p
            if v.weight < 1 { q = q*v.weight+(matrices[v.second]*p)*(1-v.weight) }
            if q.w == 0 { continue }
            precondition(q.z > 0)
            bounds = simd_max(bounds,V4(-q.x,-q.y,q.x,q.y)/q.z)
        }
        return bounds
    }
}

struct Camera {
    let view: Projection
    let modelTransform: CastMatrix
    let size: V2
    let foot: V2
    let height: Float
    let matrix: CastMatrix
    init(_ size: V2, _ height: Float, _ model: CastModel, at point: V2? = nil, card: Bool = false) {
        self.size = size
        self.height = height
        view = Projection(pose: Pose(24,-81),size: size,tilt: false)
        let uv = point.map { $0/size } ?? V2(0.5,0.5)
        let anchor = CastAnchor(plane: card ? .card : .globe,coordinate: uv,height: height)
        foot = anchor.resolve(view)!
        let basis = anchor.model(view,foot: foot,rise: 0,angle: 0,pitch: model.fit.pitch)
        modelTransform = basis
        let x = view.right*view.focal + (view.center.x-foot.x)*view.forward
        let y = -view.up*view.focal + (view.center.y-foot.y)*view.forward
        let eye = view.eye
        func row(_ v: V3) -> V4 { V4(v,-dot(eye,v)) }
        let project = CastMatrix(rows: [row(x),row(y),row(view.forward),V4(0,0,0,1)])
        matrix = project*basis
    }

    // Contact sheets use a wider square film gate so the pixels that would
    // leave the device are still measurable. Centre and focal length in
    // logical points stay unchanged. The screen crop happens afterwards.
    func apply(_ frame: inout [V4], side: Float) {
        frame[0].z = view.focal*side/1000
        frame[1] = V4(view.eye,0)
        frame[2] = V4(view.forward,1)
        frame[3] = V4(view.right,0)
        frame[4] = V4(view.up,0)
        let sun = view.right * -0.22 + view.up * 0.69 - view.forward * 0.84
        frame[5] = V4(normalize(sun),1)
        let center = V2(repeating: side/2) + (view.center-foot)*(side/1000)
        frame[11] = V4(center.x,center.y,0,0)
    }
}

#if !CAST_SCREEN
private struct Extent: Encodable {
    let width, height, anchorHeight: Int
    let foot: V2
    var samples = 0
    var limits = V4.zero
    var peaks = SIMD4<Int32>.zero
    var contact = V4.zero
    var quiet = V4.zero

    init(_ camera: Camera) {
        foot = camera.foot
        width = Int(camera.size.x)
        height = Int(camera.size.y)
        anchorHeight = Int(camera.height)
    }

    mutating func add(_ box: V4, tick: Int, impact: Bool) {
        precondition(box.x.isFinite && box.y.isFinite && box.z.isFinite && box.w.isFinite)
        if tick < 0 { quiet = box; return }
        if impact { contact = box }
        for i in 0..<4 where box[i] > limits[i] {
            limits[i] = box[i]
            peaks[i] = Int32(tick)
        }
        samples += 1
    }
}

private struct Record: Encodable {
    let model, cue: String
    let propCue: String?
    let views: [Extent]
}

@main enum Placement {
    // Skip a frame over the first contact, then submit a duplicate frame.
    // Feedback belongs solely to the first *submitted* frame past each mark.
    private static func contacts(_ tracks: CastTracks, quiet: Bool) {
        let p = CastPlayback(tracks,slot: "test")
        let c = tracks.primary
        let origin = 55624.031
        p.committed(at: origin,reduced: quiet) { _ in preconditionFailure() }
        p.begin(at: origin)
        var count = 0
        for t in [0] + c.impacts.flatMap({ [$0-1,$0+9,$0+9] }) + [c.duration*3] {
            p.committed(at: origin+Double(t)/600,reduced: quiet) { event in
                let k = c.impacts[count]
                precondition(event["slot"] as? String == "test" && event["cue"] as? String == c.name)
                precondition(event["index"] as? Int == count && event["tick"] as? Int == k)
                precondition(event["hit"] as? Double == Double(k)/600)
                precondition(event["seconds"] as? Double == Double(c.duration)/600)
                precondition(event["reduced"] as? Bool == quiet)
                precondition(quiet ? t == 0 : t >= k)
                count += 1
            }
            precondition(count == (quiet ? min(1,c.impacts.count) : c.impacts.filter { $0 <= t }.count))
        }
        precondition(!p.hasContacts)
    }

    private static func stageViews(_ model: CastModel, _ cue: String) -> [Camera] {
        // Each d2919ad stand is followed by the 7cedf90 placement. The
        // two end slots bound the most oblique views in the eight-toy row.
        var cameras = [Camera]()
        for size in [V2(320,700),V2(360,800),V2(375,667),V2(390,844),V2(393,852),
                     V2(402,874),V2(430,932),V2(440,956),V2(320,568)] {
            let w = size.x
            func add(_ x: Float,_ y: Float,_ h: Float) {
                cameras.append(Camera(size,h,model,at:V2(x*w,y*size.y),card:true))
            }
            switch cue {
            case "pickSmall","pickGood","pickGreat":
                add(0.30,0.62,150)
                add(0.31,0.62,min(150,(w*0.32).rounded(.down)))
            case "sitOut":
                add(0.30,0.62,150)
                add(0.31,0.62,min(150,(w*0.38).rounded(.down)))
            case "drop","backIn":
                add(0.70,0.60,120)
                add(0.76,0.60,min(120,(w*0.26).rounded(.down)))
            case "lineUp":
                for compact in [false,true] {
                    let step: Float = compact ? min(42,(w-16)/8) : 42
                    let height = compact ? step-4 : 42
                    for sign: Float in [-1,1] {
                        add(0.5+sign*3.5*step/w,0.71,height)
                    }
                }
            default:
                add(0.5,0.62,164)
                add(0.5,0.62,w < 360 ? 132 : 164)
            }
        }
        return cameras
    }

    private static func studyViews(_ model: CastModel, _ c: CastTake) -> [Camera] {
        let heights: [Float]
        if model == .mascot { heights = [132,164,220] }
        else if model.isCity { heights = [44,64,96] }
        else if model.rawValue.hasSuffix("Avatar") { heights = [44,96,132] }
        else { heights = [44,96,152] }
        var cameras = [V2(320,700),V2(390,844)].flatMap { size in heights.map { Camera(size,$0,model) } }
        if c.name.hasPrefix("duel") || c.name == "titleBeat" {
            for w in [V2(320,568),V2(320,700),V2(360,800),V2(375,667),V2(390,844),V2(393,852),
                      V2(402,874),V2(430,932),V2(440,956)] {
                if c.name == "titleBeat" {
                    cameras.append(Camera(w,floor(w.x*0.53),model,at:V2(w.x*0.5,w.y*0.715)))
                } else {
                    cameras.append(Camera(w,floor(w.x*0.27),model))
                }
            }
        }
        if ["pickSmall","pickGood","pickGreat"].contains(c.name) {
            // Play table, 150 × 170. Leave 12 pt below the foot and model
            // a 34 pt bottom safe inset on the 390 pt layout only.
            for w in [V2(320,700),V2(390,844)] {
                let pt = V2(w.x-89,w.y-78-(w.x == 390 ? 34 : 0))
                for h: Float in [72,76,80,84,88,96,100,112] {
                    cameras.append(Camera(w,h,model,at:pt))
                }
            }
        }
        return cameras
    }

    private static func test(_ tracks: CastTracks, model: CastModel, hero: Skin, prop: Skin?,
                             stages: Bool) -> Record {
        let c = tracks.primary
        let cameras = stages ? stageViews(model,c.name) : studyViews(model,c)
        var output = cameras.map(Extent.init)
        let playback = CastPlayback(tracks,slot:"test")
        playback.begin(at: 0)
        let grid = Set(stride(from:0,through:c.duration,by:5)).union(c.impacts).union([c.still,c.duration,-1])
        for tick in grid.sorted() {
            let t = max(0,Double(tick)/600)
            let pair = playback.sample(at:t,quiet:tick < 0,city:
                CastPose.object(hero.joints,fill:0,at:Float(t),still:false,model:model.rawValue))
            precondition(pair.0.rise == 0)
            for (i,cam) in cameras.enumerated() {
                var box = hero.bounds(pair.0,through:cam.matrix)
                if let mate = pair.1, let prop {
                    box = simd_max(box,prop.bounds(mate,through:cam.matrix))
                }
                output[i].add(box,tick:tick,impact:c.impacts.contains(tick))
            }
        }
        if !stages && c.name.hasPrefix("duel") {
            for box in output.suffix(9) {
                precondition(max(box.limits.x,box.limits.z) < 0.44*Float(box.width),
                             "Opponent too close to the edge in "+c.name)
            }
        }
        return Record(model:model.rawValue,cue:c.name,propCue:tracks.companion?.name,views:output)
    }

    static func main() throws {
        setbuf(stdout,nil)
        let args = CommandLine.arguments
        let stages = args.count == 4 && args[3] == "--stages"
        let stageCues: Set<String> = ["drop","backIn","sitOut","lineUp","stamp","yourTurn",
                                      "pickGreat","pickGood","pickSmall"]
        let assets = Assets(folder:URL(fileURLWithPath:args[1]))
        let library = CastCueLibrary(assets:assets)
        let device = MTLCreateSystemDefaultDevice()!
        var skins = [String:Skin]()
        for model in CastModel.allCases {
            try autoreleasepool {
                let data = try assets.load("cast/"+model.rawValue+".cast")
                skins[model.rawValue] = Skin(try CastAsset(device:device,package:data).mesh)
            }
        }
        struct Catalog: Decodable {
            struct Key: Decodable {
                let rig: String
                let prop, propCue: String?
                let optionalProp: Bool?
            }
            struct Piece: Decodable {}
            let pieces: [String:Piece]
            let cues: [String:Key]
        }
        let book = try JSONDecoder().decode(Catalog.self,from:assets.load("cast/motion-catalog.json"))
        let props = Set(book.cues.values.compactMap { $0.propCue })
        // The v1 reader accepts a catalog piece as a companion even
        // before the native owners make it a standalone anchor model.
        // Exercise the real primary place/play route and require coverage
        // of every companion via that route in a full pass.
        var viaPair = Set<String>()
        var companionsOnly = Set<String>()
        for name in props.sorted() {
            let rig = book.cues[name]!.rig
            if CastModel(rawValue:rig) != nil { continue }
            precondition(book.pieces[rig] != nil && CastCueRequest.valid(rig))
            if skins[rig] == nil {
                let data = try assets.load("cast/"+rig+".cast")
                skins[rig] = Skin(try CastAsset(device:device,package:data).mesh)
            }
            companionsOnly.insert(name)
        }
        var records = [Record]()
        var plays = 0
        for (name,entry) in book.cues.sorted(by: { $0.key < $1.key }) {
            if stages && !stageCues.contains(name) &&
                !name.hasPrefix("picked") && !name.hasPrefix("arrive") { continue }
            let actors = CastModel.allCases.filter { entry.rig == "city" ? $0.isCity : entry.rig == $0.rawValue }
            if actors.isEmpty && companionsOnly.contains(name) { continue }
            precondition(!actors.isEmpty,name)
            for model in actors {
                let hero = skins[model.rawValue]!
                for explicit in entry.prop == nil ? [false] : [false,true] {
                    var place: [String:Any] = ["action":"place","slot":"test","model":model.rawValue,
                        "cue":name,"plane":"globe","x":0.5,"y":0.5,"height":164,"fill":0]
                    if explicit { place["prop"] = entry.prop; place["propCue"] = entry.propCue }
                    guard case .place(_,_,_,_,_,let req?) = CastCommand.read(place) else { preconditionFailure(name) }
                    let tracks = try library.load(req,model:model,joints:hero.joints)
                    let paired = explicit || (entry.prop != nil && entry.optionalProp != true)
                    precondition(tracks.companion?.name == (paired ? entry.propCue : nil))
                    place["action"] = "play"
                    guard case .play(_,_,let replay?) = CastCommand.read(place), replay == req else { preconditionFailure(name) }
                    if let c = tracks.companion {
                        try c.check(model:c.rig,bones:skins[c.rig]!.joints)
                        viaPair.insert(c.name)
                    }
                    contacts(tracks,quiet:false)
                    contacts(tracks,quiet:true)
                    plays += 1
                    if props.contains(name) || (explicit && entry.optionalProp != true) { continue }
                    let prop = tracks.companion.map { skins[$0.rig]! }
                    if stages && name == "drop" && prop == nil { continue }
                    records.append(test(tracks,model:model,hero:hero,prop:prop,stages:stages))
                }
            }
            print(name,plays,"requests",records.count,"studies")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(records).write(to:URL(fileURLWithPath:args[2]),options:.atomic)
        if !stages {
            precondition(viaPair == props)
            print("Companion tracks without a separate anchor",companionsOnly.sorted())
        }
        print("PASS",skins.count,"stems",book.cues.count,"tracks",plays,"place / play pairs")
    }
}
#endif
