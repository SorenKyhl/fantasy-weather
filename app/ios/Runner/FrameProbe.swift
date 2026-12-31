import Foundation
import QuartzCore
import simd

/// The display loop records tick, input and submission. Metal completions
/// publish GPU and presentation times on main, where the finished series
/// is read. No per-frame sample allocation outside a measurement.
final class FrameSample {
    let tick: Double
    let phase: String
    let target: Int
    let input: Double?
    var displayCallback: Double?
    var deadline: Double?
    var drawableRequest, drawableReady, encoded: Double?
    var submitted: Double?
    var gpuMS: Double?
    var presented: Double?
    var motion: MotionRecord?
    var bars: BarSample?
    var local: WeatherReading?
    var conditions: FrameConditions?
    var surface: SurfaceReading?
    var quality: QualityReading?
    var photo: QualityCapture?
    var cast: CastReading?

    init(tick: Double, phase: String, target: Int, input: Double?) {
        self.tick = tick
        self.phase = phase
        self.target = target
        self.input = input
    }
}

struct QualityReading {
    static let columns = ["quality","sky_mix","surface_width","surface_height","sky_width","sky_height",
                          "ground_mix","ground_width","ground_height","quality_zoom","capture","scenery_reused","scenery_rows",
                          "hdr_width","hdr_height"]
    let mode: RenderQuality
    let weight: Float
    let width, height, skyWidth, skyHeight: Int
    let ground, zoom: Float
    var reused = false
    var rows = 0
    var rasterWidth, rasterHeight: Int?
    var capture = ""
    var fields: [String] {
        [mode.rawValue,String(weight),String(width),String(height),String(skyWidth),String(skyHeight),
         String(ground),String(ground > 0 ? skyWidth : width),String(ground > 0 ? skyHeight : height),
         String(zoom),capture,reused ? "1" : "0",String(rows),
         String(rasterWidth ?? width),String(rasterHeight ?? height)]
    }
}

/// Live texture allocations retained by this renderer, in bytes. The final
/// device column includes other allocations and may include in-flight work.
struct SurfaceReading {
    static let columns = ["lens","pages","uploads","network_pages","cached_pages","unavailable",
                          "earth_bytes","local_bytes","weather_bytes","atlas_bytes","staging_bytes",
                          "targets_bytes","resident_bytes","device_bytes"]
    let lens: Float
    let pages, uploads, downloads, hits, unavailable: Int
    let earth, local, weather, atlas, staging, targets, device: Int
    var resident: Int { earth+local+weather+atlas+staging+targets }
    var fields: [String] {
        [String(lens)] + [pages,uploads,downloads,hits,unavailable,earth,local,weather,
                          atlas,staging,targets,resident,device].map(String.init)
    }
}

/// Only long and diagnostic runs add these columns. "hz" is the request
/// sent to the display link, never a rate inferred from actual intervals.
struct FrameConditions {
    let thermal: String
    let lowPower: Bool
    let boost: Bool
    let omit: String

    var fields: [String] { [thermal, lowPower ? "1" : "0", boost ? "1" : "0", omit] }
}

struct FrameSummary {
    static func round3(_ value: Double) -> Double { (value * 1000).rounded()/1000 }

    static func stats(_ series: [Double]) -> [String: Any] {
        let s = series.filter { $0.isFinite && $0 >= 0 }.sorted()
        guard let peak = s.last else { return ["count": 0] }
        func percentile(_ fraction: Double) -> Double {
            round3(s[max(0,Int(ceil(Double(s.count)*fraction))-1)])
        }
        return [
            "count": s.count, "p50": percentile(0.50), "p95": percentile(0.95),
            "p99": percentile(0.99), "max": round3(peak), "mean": round3(s.reduce(0,+)/Double(s.count)),
        ]
    }

    // Signed offsets from the start of the sample window. Empty cells denote
    // missing observations. The CSV contains no touch coordinates or IDs.
    static func csv(_ frames: [FrameSample], start: Double) -> String {
        func offset(_ time: Double?) -> String {
            guard let time, time.isFinite else { return "" }
            return String(Int(((time-start)*1_000_000).rounded()))
        }
        let capturesMotion = frames.contains { $0.motion != nil }
        let capturesBars = frames.contains { $0.bars != nil }
        let conditions = frames.contains { $0.conditions != nil }
        let surface = frames.contains { $0.surface != nil }
        let quality = frames.contains { $0.quality != nil }
        let local = frames.contains { $0.local != nil }
        let cast = frames.contains { $0.cast != nil }
        let suffix = (capturesMotion ? "," + MotionRecord.columns.joined(separator: ",") : "")
            + (capturesBars ? ",metric,period,instances,on_screen" : "")
            + (conditions ? ",thermal,low_power,gpu_boost,omit" : "")
            + (surface ? "," + SurfaceReading.columns.joined(separator: ",") : "")
            + (quality ? "," + QualityReading.columns.joined(separator: ",") : "")
            + (local ? "," + WeatherReading.columns.joined(separator: ",") : "")
            + (cast ? "," + CastReading.columns.joined(separator: ",") : "")
        var lines = ["phase,hz,callback_us,input_us,draw_us,request_us,acquired_us,encoded_us,submitted_us,deadline_us,presented_us,gpu_us" + suffix]
        lines.reserveCapacity(frames.count+1)
        for f in frames {
            let gpu = f.gpuMS.map { String(Int(($0*1000).rounded())) } ?? ""
            let cells = [f.phase, String(f.target), offset(f.displayCallback), offset(f.input),
                          offset(f.tick), offset(f.drawableRequest), offset(f.drawableReady),
                          offset(f.encoded), offset(f.submitted), offset(f.deadline),
                          offset(f.presented.flatMap { $0 > 0 ? $0 : nil }), gpu]
            let barFields = capturesBars ? (f.bars?.fields ?? ["","","",""]) : []
            let details = conditions ? (f.conditions?.fields ?? ["","","",""]) : []
            let map = surface ? (f.surface?.fields ?? Array(repeating: "",count: SurfaceReading.columns.count)) : []
            let row = cells + (f.motion?.fields ?? []) + barFields + details
            let air = quality ? (f.quality?.fields ?? Array(repeating: "",count: QualityReading.columns.count)) : []
            let weather = local ? (f.local?.fields ?? Array(repeating: "",count: WeatherReading.columns.count)) : []
            let actor = cast ? (f.cast?.fields ?? Array(repeating: "",count: CastReading.columns.count)) : []
            lines.append((row+map+air+weather+actor).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Intervals between consistently sampled points. A frame that fails to
    /// obtain a drawable still counts as a missed submission.
    static func report(_ frames: [FrameSample]) -> [String: Any] {
        let sent = frames.filter { $0.submitted != nil }
        let targets = Array(Set(frames.map(\.target))).sorted()
        let intervals = zip(sent,sent.dropFirst()).map { ($1.tick-$0.tick)*1000 }
        let late = zip(intervals,sent).filter { $0.0 > 1500/Double($0.1.target) }
        let lateTimes = late.prefix(32).map { item -> [String: Any] in
            ["atSecond": round3(item.1.tick - (frames.first?.tick ?? 0)),
             "durationMS": round3(item.0), "duringMove": item.1.input != nil,
             "phase": item.1.phase]
        }
        let callbacks = sent.compactMap(\.displayCallback)
        let tickIntervals = zip(callbacks,callbacks.dropFirst()).map { ($1-$0)*1000 }
        let slack = sent.compactMap { frame -> Double? in
            guard let target = frame.deadline, let time = frame.submitted else { return nil }
            return (target-time)*1000
        }
        let gpu = sent.compactMap(\.gpuMS)
        let over = sent.filter { ($0.gpuMS ?? 0) > 1000/Double($0.target) }.count
        let cpu = sent.compactMap { f in f.submitted.map { ($0-f.tick)*1000 } }
        let touch = sent.compactMap { f -> Double? in
            guard let input = f.input, let end = f.submitted else { return nil }
            return (end-input)*1000
        }
        func elapsed(_ start: KeyPath<FrameSample,Double?>, _ end: KeyPath<FrameSample,Double?>) -> [String: Any] {
            stats(sent.compactMap { frame -> Double? in
                guard let a = frame[keyPath: start], let b = frame[keyPath: end], b >= a else { return nil }
                return (b-a)*1000
            })
        }
        let times = sent.compactMap(\.presented).filter { $0 > 0 }.sorted()
        let screen = zip(times,times.dropFirst()).map { ($1-$0)*1000 }
        let total = intervals.reduce(0,+)
        let displayed = screen.reduce(0,+)
        return [
            "drawCallbacks": frames.count, "submitted": sent.count, "skipped": frames.count-sent.count,
            "requestedHz": targets,
            "submitFPS": total > 0 ? round3(1000*Double(intervals.count)/total) : 0,
            "presentFPS": displayed > 0 ? round3(1000*Double(screen.count)/displayed) : 0,
            "displayCallbackIntervalMS": stats(tickIntervals),
            "submittedAfterTarget": slack.filter { $0<0 }.count,
            "presented": times.count,
            "presentationIntervalsOver25MS": screen.filter { $0 > 25 }.count,
            "callbackToDisplayMS": elapsed(\.displayCallback, \.presented),
            "positiveCommitHeadroomMS": stats(slack),
            "drawIntervalMS": stats(intervals), "cpuToCommitMS": stats(cpu), "gpuMS": stats(gpu),
            "drawableWaitMS": elapsed(\.drawableRequest, \.drawableReady),
            "encodingMS": elapsed(\.drawableReady, \.encoded),
            "commitMS": elapsed(\.encoded, \.submitted),
            "inputToDisplayMS": elapsed(\.input, \.presented),
            "inputToCommitMS": stats(touch), "presentationIntervalMS": stats(screen),
            "intervalsOver1_5Frames": late.count, "longIntervals": lateTimes, "gpuOverBudget": over,
        ]
    }
}

/// Repeat the same camera transitions with the normal hit test, inertia,
/// texture streamer, bloom and display link. All times are monotonic seconds.
final class FrameProbe {
    static let cycle = 16.0
    let mode: String
    let duration: Double
    let initialThermal: String
    var restSeconds = 0.0
    let start: Double
    let manual: Bool
    let study: Bool
    var handoff: CameraEvent?
    // Explicit device comparison only. Record a synthetic camera on one
    // launch, then replay its rendered viewpoints without any Flutter UI.
    private static let trackFile = FileManager.default.urls(for: .cachesDirectory,
        in: .userDomainMask)[0].appendingPathComponent("globe-comparison.json")
    private var track = [GlobeCamera.Viewpoint]()
    private var cursor = 0
    let recording: Bool

    func record(_ camera: GlobeCamera, selected: Int?, at time: Double) {
        guard recording, time >= start else { return }
        track.append(camera.snapshot(at: time-start,selected: selected))
    }

    func writeComparison() throws {
        guard recording else { return }
        try JSONEncoder().encode(track).write(to: Self.trackFile,options: .atomic)
    }

    func viewpoint(at time: Double) -> GlobeCamera.Viewpoint? {
        guard mode == "replay", !track.isEmpty else { return nil }
        let elapsed = time-start
        while cursor+1 < track.count && abs(track[cursor+1].time-elapsed) < abs(track[cursor].time-elapsed) {
            cursor += 1
        }
        return track[cursor]
    }

    var comparisonCount: Int { track.count }
    private let initial: Pose
    private var phase = ""
    var comparisonIndex: Int { samples.count }
    private var previousAmount: Float = 0
    private var samples = [FrameSample]()
    private var thermal = Set<String>()
    private var sizes = Set<String>()
    private var warmup = [[String: Int]]()
    private var lastInput: Double?
    private var inputCount = 0
    enum Endpoint: String {
        case before, after, groundBefore = "ground-before", groundAfter = "ground-after"
    }
    private var encoded = Set<Endpoint>()
    var photos: [QualityCapture] { samples.compactMap { $0.photo } }
    let rehearsing: Bool

    // A display callback can run without a drawable or an available Metal
    // slot. Consume a transition endpoint only when its blit was encoded.
    // A skipped callback must leave the next eligible frame free to retry.
    func endpoint(for quality: AdaptiveQuality) -> Endpoint? {
        guard mode == "sustained" || rehearsing, encoded.count < 4 else { return nil }
        if quality.destination == 1, quality.blend == 0, !encoded.contains(.before) {
            return .before
        }
        guard quality.blend == 1 else { return nil }
        if encoded.contains(.before), !encoded.contains(.after) { return .after }
        if quality.groundDestination == 1, quality.groundBlend == 0, !encoded.contains(.groundBefore) {
            return .groundBefore
        }
        if encoded.contains(.groundBefore), !encoded.contains(.groundAfter), quality.groundBlend == 1 {
            return .groundAfter
        }
        return nil
    }

    func captured(_ endpoint: Endpoint) {
        encoded.insert(endpoint)
    }

    init(now: Double, home: Pose, manual: Bool, study: Bool = false,
         mode: String = "", thermal: String = "unknown", rehearsing: Bool = false,
         warmCheck: Bool = false) {
        self.rehearsing = rehearsing
        recording = manual && mode.isEmpty && ProcessInfo.processInfo.environment["GLOBE_RECORD_ROUTE"] == "1"
        start = now + (mode == "replay" ? 5.5 : 1.5)
        if mode == "replay",
           let data = try? Data(contentsOf: Self.trackFile), data.count < 1_000_000,
           let recorded = try? JSONDecoder().decode([GlobeCamera.Viewpoint].self,from: data) {
            track = recorded
        }
        self.manual = manual
        self.study = study
        self.mode = mode
        initialThermal = thermal
        if mode == "sustained" {
            duration = warmCheck ? 60 : 300
        } else {
            duration = mode == "metro" ? 22 :
                (study || mode == "weatherCost" || mode == "weatherViews" ? 18 : Self.cycle)
        }
        initial = home
        samples.reserveCapacity(Int(duration*120)+80)
    }

    func routeTime(at time: Double) -> Double {
        let t = max(0, time-start)
        return mode == "sustained" ? t.truncatingRemainder(dividingBy: Self.cycle) : t
    }

    // Paired diagnostic only. Bracket each change with two intact renders
    // at adjacent camera positions. The control omits nothing and estimates
    // measurement noise. Rotate order to vary the alignment with GPU windows.
    private static let omissions = ["clouds", "atmosphere", "bloom", "cityBars", "water",
                                     "night", "detail", "radar", "shadows", "terrain", "control"]
    static func omission(index: Int) -> String {
        guard index % 2 == 1 else { return "" }
        let count = omissions.count
        let pair = index/2
        return omissions[(pair + pair/count) % count]
    }

    func enter(_ name: String) -> Bool {
        defer { phase = name }
        return phase != name
    }

    func recordWarmup(_ cost: Double, hz: Int, at time: Double) {
        guard time < start else { return }
        warmup.append(["hz": hz, "gpuUS": Int((cost*1000).rounded()),
                       "beforeStartMS": Int(((start-time)*1000).rounded())])
    }

    func changed(at time: Double) {
        if time >= start {
            inputCount += 1
            lastInput = time
        }
    }

    func frame(at time: Double, target: Int, drawable: CGSize, pacing: FramePacing) -> FrameSample? {
        guard time >= start else { return nil }
        let sample = FrameSample(tick: time, phase: phase, target: target, input: lastInput)
        let state = pacing.thermalName
        if manual || mode == "replay" || mode == "sustained" || mode == "costs" || mode == "metro" || mode == "bars" || WeatherStudy.routes.contains(mode) {
            sample.conditions = FrameConditions(thermal: state, lowPower: pacing.lowPower, boost: pacing.boost,
                omit: mode == "costs" ? Self.omission(index: samples.count) : "")
        }
        samples.append(sample)
        lastInput = nil
        thermal.insert(state)
        if samples.count % 30 == 1 {
            sizes.insert("\(Int(drawable.width))×\(Int(drawable.height))")
        }
        return sample
    }

    func step(camera: inout GlobeCamera, at now: Double) {
        let t = Float(now-start)
        guard t >= 0 else { return }
        if mode == "replay" { phase = "bare"; return }
        if manual { phase = "touch"; return }
        let center = camera.size*0.5
        let w = min(camera.size.x,camera.size.y)
        func delta(_ value: Float) -> Float {
            defer { previousAmount = value }
            return value-previousAmount
        }
        if mode == "metro" {
            // Start the network work inside the measured window. Observe a
            // cold fill, then pan through new tiles with the lens at 100×.
            if t < 1 { phase = "bundle" }
            else if t < 12 { phase = "stream" }
            else if t < 20 {
                if phase != "metroPan" {
                    phase = "metroPan"
                    camera.begin(at: now)
                }
                let dx = delta(0.7*(1-cos((t-12)*Float.pi/4)))
                camera.pan(from: center,to: center+V2(dx*w,0),at: now)
            } else if phase != "metroSettle" {
                phase = "metroSettle"
                camera.end(at: now)
            }
            return
        }
        if t < 3 {
            if phase != "orbit" {
                phase = "orbit"
                camera.begin(at: now)
            }
            let offset = delta(0.25*sin(t * (2 * Float.pi/3)))*w
            camera.pan(from: center,to: center+V2(offset,0),at: now)
        } else if t < 6 {
            if phase != "pinch" {
                phase = "pinch"
                previousAmount = 0
                camera.end(at: now)
                camera.begin(at: now)
            }
            let change = delta(log(6.0)*ramp(3,5.85,t))
            camera.pinch(ratio: exp(change), around: center+V2(0,-0.11*w), at: now)
        } else if t < 9 {
            if phase != "horizon" {
                phase = "horizon"
                camera.end(at: now)
                camera.begin(at: now)
                previousAmount = 0
            }
            if t < 8.36 {
                let dx = delta(0.45*sin((t-6)*2.4))*w
                camera.pan(from: center,to: center+V2(dx,0),at: now)
            } else if camera.held {
                camera.end(at: now)
            }
        } else if t < 13 {
            if phase != "flight" {
                phase = "flight"
                camera.fly(to: Pose(42,15,1.36),at: now,duration: 3.25)
            }
        } else if phase != "return" {
            phase = "return"
            camera.fly(to: initial,at: now,duration: 2.6)
        }
    }

    var csv: String { FrameSummary.csv(samples, start: start) }

    // Identify the hardware class without collecting the phone name, serial,
    // UDID or an account identifier. Leave unverified model codes intact.
    static var hardwareModel: String {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
        #else
        var system = utsname()
        guard uname(&system) == 0 else { return "Unknown" }
        return withUnsafeBytes(of: &system.machine) {
            String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif
    }

    static func modelName(for code: String) -> String {
        code == "iPhone16,1" ? "iPhone 15 Pro" : code
    }

    func result(system: String, effects: [String], device: String, powerSaving: Bool,
                clock: String, mode: String) -> [String: Any] {
        // Grouping repeated phases across many loops would count the
        // off-phase gaps as missed frames. Use contiguous minutes instead.
        let sustained = mode == "sustained"
        let sections = Dictionary(grouping: samples) { frame in
            sustained ? String(1+Int((frame.tick-start)/60)) : frame.phase
        }
        let hardware = Self.hardwareModel
        let route = study ? "scripted-pinch-limits-coast-retarget" : (manual ? (mode == "cast" ? "cast" : "touch") :
            (Look.barRoutes.contains(mode) ? "city-bars-orbit-skyline-season-return" : "orbit-pinch-horizon-flight-return"))
        return [
            "environment": device, "system": system, "dateUTC": ISO8601DateFormatter().string(from: Date()),
            "hardwareModel": hardware, "deviceModel": Self.modelName(for: hardware),
            "displayLink": clock, "launchMode": mode,
            "route": WeatherStudy.routes.contains(mode) ? "local-weather" :
                (mode == "metro" ? "metro-tiles-pan" : (mode == "replay" ? "bare-camera" : route)),
            "maximumZoom": GlobeCamera.maxZoom, "comparisonFrames": comparisonCount,
            "durationSeconds": duration, "warmupSeconds": mode == "replay" ? 5.5 : 1.5, "drawablePixels": sizes.sorted(),
            "thermalBeforeWarmup": initialThermal, "coolStartRestSeconds": FrameSummary.round3(restSeconds),
            "renderQuality": samples.first?.quality?.mode.rawValue ?? "unsampled",
            "simulatedSkyInput": rehearsing,
            "warmupGPUWindows": warmup,
            "thermal": thermal.sorted(), "lowPower": powerSaving, "effects": effects.sorted(),
            "motionEvents": inputCount, "totals": FrameSummary.report(samples),
            "limitFeedbackRequests": samples.filter { $0.motion?.feedback == true }.count,
            (sustained ? "minutes" : "phases"): sections.mapValues(FrameSummary.report),
        ]
    }
}
