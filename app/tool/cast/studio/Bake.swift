// Sample on the 600 Hz authoring clock, then reduce each vector separately.
// Integer 1e-4 units and sorted keys keep the shipped bytes reproducible.
import Foundation
import simd

struct TakeSource {
    let name: String
    let rig: String
    let duration: Int
    let still: Int
    let impacts: [Int]
    let loop: Bool
    let fitSegments: Bool
    let pins: [Int]
    let sample: (Float) -> CastPose

    init(_ name: String, _ rig: String, _ seconds: Float, _ still: Float,
         _ hits: [Float], loop: Bool = false, fitSegments: Bool = false,
         pins: [Int] = [], sample: @escaping (Float) -> CastPose) {
        func ticks(_ t: Float) -> Int { Int((t*600).rounded()) }
        self.name = name
        self.rig = rig
        duration = ticks(seconds)
        self.still = ticks(still)
        impacts = hits.map(ticks)
        self.loop = loop
        self.fitSegments = fitSegments
        self.pins = pins
        precondition(pins.allSatisfy { (0...ticks(seconds)).contains($0) })
        self.sample = sample
    }

    func pack() throws -> Data {
        let frames = (0...duration).map { sample(Float($0)/600) }
        var curves = [String:[Int]]()
        func curve(_ name: String, _ values: [V4], _ identity: V4 = .zero, tolerance: Float = 0.001) {
            precondition(values.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }, name)
            guard !values.allSatisfy({ $0 == identity }) else { return }
            let width = name.hasSuffix(".s") || name.hasSuffix(".t") ? 3 : 4
            var keys = [Int]()
            func add(_ index: Int) {
                keys.append(index)
                for k in 0..<width { keys.append(Int((values[index][k]*10000).rounded())) }
            }
            func split(_ start: Int, _ end: Int) {
                var worst = tolerance*tolerance, middle = 0
                for i in (start+1)..<end {
                    let u = Float(i-start)/Float(end-start)
                    let approx = values[start]+u*(values[end]-values[start])
                    let error = length_squared(approx-values[i])
                    if error > worst { worst = error; middle = i }
                }
                if middle > 0 {
                    split(start, middle)
                    add(middle)
                    split(middle, end)
                }
            }
            // Keep the original cuts in published takes. New takes with
            // two full skeletons can spend a little more bake time finding
            // the longest acceptable span before inserting another key.
            // Use the same component tolerances and the same hit/still keys.
            func advance(_ start: Int, _ end: Int) {
                var a = start
                let bound = tolerance*tolerance
                while a+1 < end {
                    var last = a+1
                    while last < end && values[last] == values[a] { last += 1 }
                    if last > a+1 && values[last] != values[a] { last -= 1 }
                    search: while last < end {
                        let step = (values[last+1]-values[a])/Float(last+1-a)
                        for i in (a+1)...last {
                            if length_squared(values[a]+Float(i-a)*step-values[i]) > bound {
                                break search
                            }
                        }
                        last += 1
                    }
                    if last < end { add(last) }
                    a = last
                }
            }
            add(0)
            if !values.allSatisfy({ $0 == values[0] }) {
                // A haptic must coincide with the authored geometry. Keep
                // all contacts and the reduced-motion sample as exact keys.
                var start = 0
                for stop in Set(impacts + pins + [still,duration]).sorted() where stop > start {
                    if fitSegments { advance(start,stop) } else { split(start,stop) }
                    add(stop)
                    start = stop
                }
            }
            curves[name] = keys
        }
        let joints = Set(frames.flatMap { $0.joints.keys })
        for name in joints.sorted() {
            let parts = frames.map { $0[name] }
            curve(name+".t", parts.map { V4($0.shift,0) }, tolerance: 0.00075)
            curve(name+".s", parts.map { V4($0.size,0) }, V4(1,1,1,0), tolerance: 0.0008)
            var last = V4(0,0,0,1)
            curve(name+".q", parts.map { part in
                let next = normalize(part.rotation.vector)
                last = dot(last,next) < 0 ? -next : next
                return last
            }, V4(0,0,0,1), tolerance: 0.0008)
        }
        curve("$.f", frames.map(\.expression))
        curve("$.d", frames.map(\.detail))
        curve("$.a", frames.map(\.accent))
        curve("$.g", frames.map { V4($0.shadow,$0.shadowWidth,$0.studio ?? 0,$0.light) },
              V4(1,1,0,0), tolerance: 0.0015)
        let sheet = CastTake.Sheet(version: 1,rig: rig,name: name,duration: duration,still: still,
                                   impacts: impacts,hit: Double(impacts.first ?? 0)/600,
                                   seconds: Double(duration)/600,loop: loop,curves: curves)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
        let packed = try (encoder.encode(sheet) as NSData).compressed(using: .lzfse) as Data
        let take = try CastTake(data: packed)
        // Compare the complete quaternion, including the seam, modulo sign.
        for (i,original) in frames.enumerated() {
            let read = take.sample(Float(i)/600)
            for j in joints {
                let a = original[j], b = read[j]
                precondition(distance(a.shift,b.shift) < 0.001 && distance(a.size,b.size) < 0.001, "\(name) \(i) \(j)")
                precondition(abs(dot(a.rotation.vector,b.rotation.vector)) > 0.999997, "\(name) \(i) \(j) rotation")
            }
            precondition(distance(read.expression,original.expression) < 0.0012)
            precondition(distance(read.detail,original.detail) < 0.0012)
            precondition(distance(read.accent,original.accent) < 0.0012)
        }
        return packed
    }
}

@main enum Bake {
    static func mesh(_ model: String) throws -> CastMesh {
        let folder = ProcessInfo.processInfo.environment["CAST_INPUT"] ?? "assets/cast"
        let path = URL(fileURLWithPath: folder).appendingPathComponent(model+".cast")
        let cst = try (Data(contentsOf: path) as NSData).decompressed(using: .lzfse) as Data
        let count = cst.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 8,as: UInt32.self)) }
        return try CastMesh(glb: cst.subdata(in: 20..<(20+count)))
    }

    static func main() throws {
        let target = URL(fileURLWithPath: CommandLine.arguments[1])
        let chosen = CommandLine.arguments.dropFirst(2)
        let hands = CastHands(try mesh("mascot"))!
        var sources = Cloud.takes + Cloud.gestures + Toys.takes + Paired.takes(hands)
        sources += Cloud.picks(hands)
        sources += Cloud.idles
        sources += Cloud.seasons
        sources += CloseGauge(hands,try mesh("snowGauge")).takes
        sources += Prizes.takes
        for style in ["rain","snow","heat","cold"] {
            let model = style+"Gauge"
            let rig = try mesh(model).joints
            sources.append(TakeSource("fillPulse"+style.capitalized,model,0.35,0.25,[0.1]) { t in
                Toys.fillPulse(t,model: model,rig: rig)
            })
        }
        for actor in Portraits.models {
            let mesh = try mesh(actor+"Avatar")
            sources += Portraits(actor,mesh.joints).takes
        }
        sources += try Signature.takes()
        sources += BigWeather.takes
        sources += Title.takes
        for actor in Portraits.models {
            let skin = try mesh(actor+"Avatar")
            for left in [true,false] {
                sources += Rivals(actor,skin,left:left).takes
            }
        }
        let all = Set(sources.map(\.name))
        precondition(all.count == sources.count && all.isSuperset(of: chosen))
        var index = [[String:Any]]()
        for source in sources {
            let file = "motion-\(source.name).cue"
            if chosen.isEmpty || chosen.contains(source.name) {
                let data = try source.pack()
                try data.write(to: target.appendingPathComponent(file),options: .atomic)
                print("\(file) · \(source.duration) ticks · \(data.count) bytes")
            }
            index.append(["name":source.name,"file":file,"rig":source.rig,
                          "duration":source.duration,"still":source.still,
                          "seconds":Double(source.duration)/600,"hit":Double(source.impacts.first ?? 0)/600,
                          "impacts":source.impacts,"loop":source.loop])
        }
        let table = try JSONSerialization.data(withJSONObject: index,options: [.sortedKeys,.prettyPrinted])
        try table.write(to: URL(fileURLWithPath: ".cache/cast/studio-tools/takes.json"),options: .atomic)
    }
}
