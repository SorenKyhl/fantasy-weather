import AVFAudio
import CryptoKit
import Foundation
import Flutter
import UIKit
import MetalKit
import simd
import Testing
@testable import Runner

struct RunnerTests {
    @MainActor @Test func launchLeavesTheRegisteredEngineInAmbientAudio() {
        // Read the real host session, without setting it up in the test.
        // A fresh plugin registration must not leave the playback default.
        let session = AVAudioSession.sharedInstance()
        #expect(session.category == .ambient)
        #expect(session.mode == .default)
        // Ambient mixes by definition. On the simulator that implicit
        // behavior isn't reflected in the explicit options bitmask.
        #expect(session.categoryOptions.subtracting(.mixWithOthers).isEmpty)
    }

    @MainActor @Test func labAudioOnlyDeactivatesOnAValidRelease() {
        #expect(LabAudio.channel == "fantasy_weather/audio")
        var changes: [Bool] = []
        func send(_ method: String, _ args: Any? = nil) -> Any? {
            LabAudio.response(to: FlutterMethodCall(methodName: method, arguments: args)) {
                changes.append($0)
            }
        }
        let unknown = send("activate")
        #expect(unknown as AnyObject? === FlutterMethodNotImplemented)
        let invalid = send("release", true)
        #expect((invalid as? FlutterError)?.code == "audio_arguments")
        #expect(changes.isEmpty)
        #expect(send("release") == nil)
        #expect(send("release", NSNull()) == nil)
        #expect(changes == [false, false])
    }

    @MainActor @Test func labAudioReportsFailureWithoutRetryOrErrorText() throws {
        var changes: [Bool] = []
        let call = FlutterMethodCall(methodName: "release", arguments: nil)
        let result = LabAudio.response(to: call) { active in
            changes.append(active)
            throw NSError(domain: "private", code: 17)
        }
        let failure = try #require(result as? FlutterError)
        #expect(failure.code == "audio_release")
        #expect(failure.details as? Int == 17)
        #expect(changes == [false])
    }

    @MainActor @Test func engineDeviceChannelOnlyReportsTheFiveContextFields() throws {
        #expect(DeviceContext.channel == "fantasy_weather/device")
        let call = FlutterMethodCall(methodName: "info",arguments: nil)
        let raw = DeviceContext.response(to: call)
        let info = try #require(raw as? [String:String])
        let bundle = Bundle.main
        let version = try #require(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let build = try #require(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #expect(info == ["platform":"ios","os_version":UIDevice.current.systemVersion,
                         "device_model":FrameProbe.hardwareModel,
                         "app_version":version+"+"+build, "app_build":build])
        #expect(info.values.allSatisfy { !$0.isEmpty })
        #if targetEnvironment(simulator)
        #expect(info["device_model"] == (ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"))
        #endif
        let bad = DeviceContext.response(to: FlutterMethodCall(methodName:"info",arguments:["extra":true]))
        #expect((bad as? FlutterError)?.code == "device_arguments")
        let other = DeviceContext.response(to: FlutterMethodCall(methodName:"name",arguments:nil))
        #expect(other as AnyObject === FlutterMethodNotImplemented)
    }

    @Test func builtAppUsesReadableConsentAndHomeScreenNames() throws {
        let app = Bundle.main
        #expect(app.object(forInfoDictionaryKey: "CFBundleName") as? String == "Fantasy Snowfall")
        #expect(app.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Fantasy Snow")
        let types = try #require(app.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        #expect(schemes.contains { $0.hasPrefix("com.googleusercontent.apps.") })
        #expect(schemes.contains("fantasysnowfall"))
        #expect(app.object(forInfoDictionaryKey: "FlutterDeepLinkingEnabled") as? Bool == true)
    }

    @Test func profilePhotoPickerHasAPurposeInTheBuiltApp() {
        let key = "NSPhotoLibraryUsageDescription"
        let purpose = Bundle.main.object(forInfoDictionaryKey: key) as? String
        #expect(purpose == "Choose a photo for your avatar.")
    }

    private func sun(_ utc: String) -> V3 {
        sunDirection(at: ISO8601DateFormatter().date(from: utc)!)
    }

    @Test func compressedSurfacePreservesColorSpacesAndMipChains() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(device.makeCommandQueue())
        let assets = Assets.bundled
        let store = TextureStore(device: device, queue: queue, assets: assets)
        let maps: [(String, MTLPixelFormat)] = [("day", .astc_4x4_srgb), ("relief", .astc_4x4_ldr)]
        for (name, format) in maps {
            let map = try store.astc(name, format: format)
            #expect(map.storageMode == .private)
            #expect(map.pixelFormat == format)
            #expect(map.usage.contains(.shaderRead))
            #expect(map.mipmapLevelCount == 13)
            #expect(map.width == 4096 && map.height == 2048)
            #expect(!FileManager.default.fileExists(atPath: assets.url("earth/\(name).jpg").path))
        }
    }

    @Test func seasonAndTime() {
        let june = sun("2026-06-21T12:00:00Z")
        let december = sun("2026-12-21T12:00:00Z")
        #expect(abs(asin(june.y)/radians-23.44)<0.08)
        #expect(abs(asin(december.y)/radians+23.44)<0.08)
        #expect(abs(atan2(june.x,june.z)/radians)<1)
        #expect(sun("2026-06-21T18:00:00Z").x < -0.90)
        #expect(sun("2026-03-20T12:00:00Z").z > 0.99)
    }

    @Test func radarStatusFollowsTheViewWithHysteresis() {
        #expect(Pose(25,-73).nearRadar(retaining: false))
        #expect(Pose(43,-79,6.35).nearRadar(retaining: false))
        #expect(!Pose(23,51).nearRadar(retaining: true))
        #expect(!Pose(-15,170).nearRadar(retaining: true))
        #expect(!Pose(40,-47).nearRadar(retaining: false))
        #expect(Pose(40,-47).nearRadar(retaining: true))
        #expect(!Pose(40,-47,2).nearRadar(retaining: true))
    }

    @Test func screenRoundTrip() {
        for zoom: Float in [0.87,1,3.2,6.35] {
            let pose = Pose(42,-77,zoom)
            let p = Projection(pose: pose, size: V2(402,874), tilt: true)
            let center = p.project(pose.normal)!
            #expect(distance(center,V2(201,437))<0.001)
            #expect(p.project(-pose.normal) == nil)
            for offset in [V2(0,0),V2(65,-61),V2(-75,25)] {
                let pos = center+offset
                let hit = p.hit(pos)!
                #expect(distance(p.project(hit)!,pos)<0.005)
            }
        }
    }

    @Test func metroFootprintAndPicking() throws {
        let pose = Pose(37.78,-122.4,GlobeCamera.maxZoom)
        let p = Projection(pose: pose, size: V2(1179,2556), tilt: true)
        let a = try #require(p.hit(V2(0,p.center.y)))
        let b = try #require(p.hit(V2(1179,p.center.y)))
        let span = acos(clamp(dot(a,b),-1,1))*6371
        #expect(abs(span-100) < 0.5)
        #expect(abs(6371000*p.distance/p.focal - 84.82) < 0.1)
        #expect(abs((length(p.eye)-1)*6371-70.81) < 0.1)
        for delta in [V2(-201,-520),V2(0,0),V2(580,950)] {
            let screen = p.center+delta
            let n = try #require(p.hit(screen))
            let projected = try #require(p.project(n))
            #expect(distance(screen,projected) < 0.05)
        }
    }

    @Test func successiveDoubleTapsReachTheNewLimitAndReturn() {
        var c = GlobeCamera(pose: Pose(37,-122), at: 0)
        c.step(at: 0)
        for i in 0..<7 {
            let prior = c.pose.zoom
            c.doubleTap(c.projection.center, at: Double(i*2))
            c.step(at: Double(i*2+2))
            if i<6 { #expect(c.pose.zoom>prior) }
            if i==5 { #expect(c.pose.zoom == GlobeCamera.maxZoom) }
        }
        #expect(c.pose.zoom == 1)
    }

    @Test func coastAndInterrupt() {
        var camera = GlobeCamera(pose: Pose(20,179),at: 0)
        camera.step(at: 0)
        camera.begin(at: 0)
        for i in 1...10 {
            let t = Double(i)/120
            camera.pan(from: V2(201,437),to: V2(198,437),at: t)
            camera.step(at: t)
        }
        #expect(camera.pose.longitude < 0)
        let released = camera.pose.longitude
        let speed = camera.velocity
        camera.end(at: 0.084)
        #expect(camera.velocity == speed)
        camera.step(at: 0.10)
        #expect(camera.pose.longitude > released)
        #expect(length(camera.velocity) < length(speed))
        let moving = camera.velocity
        let before = camera.pose.longitude
        camera.begin(at: 0.101)
        #expect(camera.velocity == moving)
        #expect(camera.pose.longitude == before)
        camera.step(at: 0.11)
        #expect(camera.pose.longitude > before)
        for i in 1...50 { camera.step(at: 0.11+Double(i)/120) }
        #expect(length(camera.velocity) < 0.00001)
    }

    @Test func resistanceHasNoShelfOrKink() {
        for direction in [-1.0,1.0] {
            let edge = direction > 0 ? GlobeCamera.zoomRange.upperBound : GlobeCamera.zoomRange.lowerBound
            var last = edge
            var previousSlope = 1.0
            for i in 1...500 {
                let value = GlobeCamera.elastic(edge+direction*0.01*Double(i))
                let slope = (value-last)*direction*100
                #expect(slope > 0 && slope <= previousSlope+1e-9)
                if i == 1 { #expect(slope > 0.999) }
                previousSlope = slope
                last = value
            }
            #expect(abs(last-edge) < Double.pi/7.4)
        }
    }

    @Test func bothLimitsKeepMovingAndReturnOnce() {
        for frequency in [30,60,120] {
            for direction in [-1.0,1.0] {
                let initial: Float = direction > 0 ? GlobeCamera.maxZoom*0.5 : 1
                var camera = GlobeCamera(pose: Pose(20,-78,initial), at: 0)
                camera.step(at: 0)
                camera.begin(at: 0)
                let ratio = Float(exp(direction*log(4)/Double(frequency)))
                for i in 1...frequency {
                    let t = Double(i)/Double(frequency)
                    let prior = camera.pose.zoom
                    camera.pinch(ratio: ratio, around: V2(201,437), at: t)
                    camera.step(at: t)
                    #expect(Double(camera.pose.zoom-prior)*direction > 0)
                    #expect(camera.zoomSpeed*direction > 0)
                    let tapped = camera.takeLimitFeedback()
                    #expect(!tapped)
                }
                #expect(direction < 0 ? camera.pose.zoom < 0.70 : camera.pose.zoom > GlobeCamera.maxZoom*1.32)
                let release = CameraReading(camera)
                camera.endPinch(at: 1)
                #expect(camera.zoomSpeed == release.speed)
                #expect(Double(camera.pose.zoom) == release.zoom)
                #expect(camera.tiltSpeed == release.pitchSpeed)
                let bound = direction > 0 ? GlobeCamera.maxZoom : GlobeCamera.minZoom
                var taps = 0
                var reversed = false
                for i in 1...frequency*2 {
                    let t = 1+Double(i)/Double(frequency)
                    if i == frequency/10 { camera.end(at: t) }
                    camera.step(at: t)
                    if camera.takeLimitFeedback() { taps += 1 }
                    #expect(Double(camera.pose.zoom-bound)*direction >= -0.000001)
                    let speed = camera.zoomSpeed*direction
                    if i == 1 && frequency == 120 { #expect(speed > 0) }
                    if speed < -1e-6 { reversed = true }
                    if reversed { #expect(speed <= 1e-6) }
                }
                #expect(taps == 1)
                #expect(reversed)
                #expect(abs(camera.pose.zoom-bound)<0.00001)
                // Compare lens velocity in log space, the same screen speed at either edge.
                #expect(abs(camera.zoomSpeed/Double(bound))<0.000001)
            }
        }
    }

    @Test func freeZoomAndTwoToOneFingerRelease() {
        for sign: Double in [-1,1] {
            var camera = GlobeCamera(pose: Pose(31,-84,2.4), at: 0)
            camera.step(at: 0)
            camera.begin(at: 0)
            for i in 1...60 {
                let t = Double(i)/120
                camera.pinch(ratio: Float(exp(sign*0.006)), around: V2(180,424), at: t)
                camera.step(at: t)
            }
            let zoom = camera.pose.zoom
            var velocity = camera.zoomSpeed
            camera.endPinch(at: 0.5)
            #expect(velocity == camera.zoomSpeed)
            for i in 1...120 {
                if i == 9 { camera.end(at: 0.575) }
                camera.step(at: 0.5+Double(i)/120)
                #expect(camera.zoomSpeed*sign > 0)
                #expect(abs(camera.zoomSpeed) < abs(velocity))
                let tapped = camera.takeLimitFeedback()
                #expect(!tapped)
                velocity = camera.zoomSpeed
            }
            #expect(Double(camera.pose.zoom-zoom)*sign > 0.1)
        }
    }

    @Test func coastSplitsAtExactBoundaryAtAnyRefreshRate() {
        for sign: Double in [-1,1] {
            var slow = CameraAxis(0.999*sign)
            slow.velocity = sign*1.25
            slow.release(drag: 4.5)
            var fast = slow
            for _ in 1...30 {
                slow.coast(1.0/30, within: -1...1)
                for _ in 1...4 { fast.coast(1.0/120, within: -1...1) }
                #expect(abs(slow.velocity-fast.velocity) < 1e-9)
                #expect(abs(slow.position-fast.position) < 1e-9)
            }
        }
    }

    @Test func sparsePinchDoesNotPulseBetweenEvents() {
        var camera = GlobeCamera(pose: Pose(30,-83,2.5), at: 0)
        camera.step(at: 0)
        camera.begin(at: 0)
        camera.beginPinch(at: 0)
        var slowest = Double.infinity
        var fastest = 0.0
        // One pinch update every 100 ms, twelve displays per update.
        for i in 1...120 {
            let now = Double(i)/120
            if i.isMultiple(of: 12) {
                camera.pinch(ratio: exp(Float(0.06)), around: V2(201,437), at: now)
            }
            let last = camera.pose.zoom
            camera.step(at: now)
            if i>=24 {
                #expect(camera.pose.zoom>last)
                let speed = camera.zoomSpeed/Double(camera.pose.zoom)
                slowest = min(slowest,speed)
                fastest = max(fastest,speed)
            }
        }
        #expect(slowest > 0.598 && fastest < 0.602)
    }

    @Test func offCenterPinchKeepsAnchor() {
        var camera = GlobeCamera(pose: Pose(36,-87,1.6), at: 0)
        let midpoint = V2(245,400)
        let anchor = camera.projection.hit(midpoint)!
        camera.step(at: 0)
        camera.begin(at: 0)
        for i in 1...180 {
            let now = Double(i)/120
            camera.pinch(ratio: exp(Float(0.01)), around: midpoint, at: now)
            camera.step(at: now)
            #expect(distance(camera.projection.project(anchor)!,midpoint)<0.02)
        }
    }

    @Test func tiltIsContinuousThroughTheLimit() {
        #expect(Projection.tiltDegrees(zoom: 1) == 0)
        #expect(Projection.tiltSlope(zoom: 1.6) == 0)
        for z in [1.6,2.5,5.6,6.35,7,9,48,100,153] {
            let difference = Projection.tiltDegrees(zoom: z+1e-5) - Projection.tiltDegrees(zoom: z-1e-5)
            #expect(abs(difference/2e-5-Projection.tiltSlope(zoom: z)) < 1e-6)
        }
        #expect(Projection.tiltDegrees(zoom: 8)>Projection.tiltDegrees(zoom: 6.35))
    }

    @Test func doubleTapRetargetAndCatchKeepIncomingVelocity() {
        var camera = GlobeCamera(pose: Pose(30,-80),at: 0)
        let point = V2(128,372)
        let expected = camera.projection.hit(point)!
        camera.doubleTap(point, at: 0)
        camera.step(at: 1)
        #expect(distance(expected,camera.pose.normal)<0.0001)
        #expect(camera.pose.zoom>2)
        camera.fly(to: Pose(15,74,1),at: 1)
        camera.step(at: 1.33)
        let a = CameraReading(camera)
        camera.fly(to: Pose(30,-45,4),at: 1.33)
        #expect(a.pan == camera.velocity)
        #expect(a.speed == camera.zoomSpeed)
        camera.step(at: 1.33+1e-6)
        #expect(abs(camera.zoomSpeed-a.speed)<0.001)
        #expect(length(camera.velocity-a.pan)<0.001)
        camera.step(at: 1.68)
        let b = CameraReading(camera)
        camera.begin(at: 1.68)
        #expect(b.speed == camera.zoomSpeed && b.pan == camera.velocity)
        camera.step(at: 1.68+1e-6)
        #expect(abs(camera.zoomSpeed-b.speed)<0.003)
        #expect(length(camera.velocity-b.pan)<0.003)
        for i in 1...60 { camera.step(at: 1.68+Double(i)/120) }
        #expect(length(camera.velocity)<0.00001 && abs(camera.zoomSpeed)<0.00001)
    }


    @Test func dateLineStreaming() {
        #expect(DetailTiles.keys(near: V2(0.03,2.4)).contains(35))
        #expect(DetailTiles.keys(near: V2(11.97,2.4)).contains(24))
        #expect(DetailTiles.keys(near: V2(10.6,0.1)).allSatisfy { (0..<72).contains($0) })
        let weights: [Int: Float] = [24: 1, 35: 0.5, 36: 0.75, 12: 0.25]
        #expect(DetailTiles.edgeWeights(24,weights: weights) == V4(0.5,0,0.25,0.75))
        #expect(DetailTiles.edgeWeights(35,weights: weights) == V4(0,1,0,0))
    }

    @Test func localCoverageMatchesEveryBundledPairAndSkipsOceanBeforeLoading() throws {
        let assets = Assets.bundled
        let bytes = try assets.load("tiles/coverage.json")
        let covered = try #require(DetailTiles.coverage(bytes))
        #expect(covered.count == 63)
        for id in 0..<72 {
            let day = FileManager.default.fileExists(atPath:assets.url("tiles/\(id).jpg").path)
            let night = FileManager.default.fileExists(atPath:assets.url("tiles/n\(id).jpg").path)
            #expect(day == covered.contains(id) && night == day)
            let uv = V2(Float(id%12)+0.5,Float(id/12)+0.5)
            let geographic = DetailTiles.keys(near:uv)
            let selected = DetailTiles.keys(near:uv,covered:covered)
            #expect(selected == geographic.filter { covered.contains($0) })
        }
        #expect(!covered.contains(25) && !covered.contains(35))
        #expect(DetailTiles.coverage(nil) == nil)
        for text in ["[]","[1,1]","[72]","[-1]","bad"] {
            #expect(DetailTiles.coverage(Data(text.utf8)) == nil)
        }
    }

    @Test func packingPreservesColor() {
        var lights = Pixels(grayWidth: 2, height: 1)
        lights.bytes = [0, 241]
        var rgba = Pixels(grayWidth: 8, height: 1)
        rgba.bytes = [192,28,255,255, 75,0,32,255]
        DetailTiles.packNight(lights, into: &rgba)
        #expect(rgba.bytes == [192,28,255,0, 75,0,32,241])
    }

    @Test func weatherSeam() {
        var pixels = Pixels(grayWidth: 4, height: 2)
        pixels.bytes = [255,90,60,255, 10,90,60,12]
        WeatherMaps.repairDateLine(&pixels)
        #expect(pixels.bytes == [80,90,60,70, 10,90,60,12])
    }

    @Test func radarPalette() {
        #expect(WeatherMaps.intensity(0x7B88AE) == 0)
        #expect(WeatherMaps.intensity(0x5085B7) < WeatherMaps.intensity(0x0CAF11))
        #expect(WeatherMaps.intensity(0x0CAF11) < WeatherMaps.intensity(0xF4CA17))
        #expect(WeatherMaps.flash([],seconds: 4) == .zero)
    }

    @Test func offsetCameraAndPickerAgree() {
        var camera = GlobeCamera(pose: Pose(41,170,3.7),at: 0)
        camera.targetOffset = V2(0,-0.21)
        for i in 0...60 { camera.step(at: Double(i)/60) }
        let p = camera.projection
        let position = p.project(camera.pose.normal)!
        #expect(abs(position.y-camera.size.y*0.29) < 0.1)
        #expect(distance(p.hit(position)!, camera.pose.normal) < 0.0001)
    }

    @Test func reducedMotionAndFlags() {
        var camera = GlobeCamera(pose: Pose(12,5),at: 0)
        camera.reducedMotion = true
        camera.elasticity = false
        let destination = Pose(18,-40,2)
        camera.fly(to: destination, at: 0)
        #expect(camera.pose.normal == destination.normal)
        camera.step(at: 4)
        camera.step(at: 9)
        #expect(camera.pose.normal == destination.normal)
        camera.begin(at: 10)
        camera.pinch(ratio: 20, around: V2(201,437), at: 10.1)
        #expect(camera.pose.zoom <= GlobeCamera.maxZoom)
        camera.end(at: 10.2)
        #expect(camera.velocity == .zero)
    }

    @Test func framePercentilesAndMissingSamples() {
        let frames = (0...3).map { i in
            FrameSample(tick: Double(i)/60, phase: "orbit", target: 60, input: nil)
        }
        for i in [0,1,3] {
            frames[i].submitted = frames[i].tick+0.0004
            frames[i].gpuMS = 3
        }
        let stats = FrameSummary.report(frames)
        #expect(stats["skipped"] as? Int == 1)
        #expect(stats["intervalsOver1_5Frames"] as? Int == 1)
        #expect(stats["submitFPS"] as? Double == 40)
        #expect((stats["gpuMS"] as? [String: Any])?["p95"] as? Double == 3)
        #expect((stats["presentationIntervalMS"] as? [String: Any])?["count"] as? Int == 0)
    }

    @Test func reportsRecognizeTestPhoneAndKeepUnknownHardwareCodes() {
        #expect(FrameProbe.modelName(for: "iPhone16,1") == "iPhone 15 Pro")
        #expect(FrameProbe.modelName(for: "iPhone99,9") == "iPhone99,9")
    }

    @Test func sustainedRouteIncludesThePartialFinalLoopWithoutChangingEffects() throws {
        let run = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "sustained", thermal: "nominal")
        #expect(run.duration == 300)
        #expect(run.routeTime(at: run.start+15.5) == 15.5)
        #expect(run.routeTime(at: run.start+16) == 0)
        #expect(run.routeTime(at: run.start+299.5) == 11.5)
        let pacing = FramePacing()
        for second in [0,59,60,120,180,240,299] {
            let row = try #require(run.frame(at: run.start+Double(second), target: 120,
                                             drawable: .zero, pacing: pacing))
            #expect(row.conditions?.omit == "")
            #expect(row.conditions?.thermal == pacing.thermalName)
        }
        let report = run.result(system: "", effects: [], device: "", powerSaving: false, clock: "", mode: run.mode)
        let minutes = try #require(report["minutes"] as? [String: [String: Any]])
        #expect(minutes.count == 5)
        #expect(minutes["1"]?["drawCallbacks"] as? Int == 2)
        #expect(minutes["2"]?["drawCallbacks"] as? Int == 1)
        #expect(report["thermalBeforeWarmup"] as? String == "nominal")
        #expect(run.csv.contains("thermal,low_power,gpu_boost,omit"))
        let short = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "bars")
        #expect(short.duration == 16)
        #expect(short.routeTime(at: short.start+16) == 16)
    }

    @Test func warmCheckUsesOneMinuteOfTheSameSustainedRoute() throws {
        let run = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "sustained",
                             thermal: "fair", warmCheck: true)
        #expect(run.duration == 60)
        #expect(run.routeTime(at: run.start+59.5) == 11.5)
        let pacing = FramePacing(heat:.fair,lowPower:false)
        for second in [0,16,32,48,59] {
            let row = try #require(run.frame(at:run.start+Double(second),
                target:pacing.rate(maximum:120,interacting:true),drawable:.zero,pacing:pacing))
            #expect(row.target == 60 && row.conditions?.boost == false)
            #expect(row.conditions?.omit == "")
        }
        let report = run.result(system: "", effects: [], device: "", powerSaving: false, clock: "", mode: run.mode)
        let minutes = try #require(report["minutes"] as? [String: [String: Any]])
        #expect(minutes.count == 1 && minutes["1"]?["drawCallbacks"] as? Int == 5)
        #expect(report["durationSeconds"] as? Double == 60)
        #expect(report["thermalBeforeWarmup"] as? String == "fair")
        let bars = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "bars", warmCheck: true)
        #expect(bars.duration == 16)
    }

    @Test func skippedCallbacksDoNotConsumeTransitionCaptures() {
        let run = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "sustained")
        let ordinary = FrameProbe(now: 0, home: CityBars.orbit, manual: false, mode: "bars")
        var state = AdaptiveQuality()
        #expect(run.endpoint(for: state) == nil)
        state.update(at: 1,heat: .fair,mode: .automatic)
        #expect(ordinary.endpoint(for: state) == nil)
        #expect(run.endpoint(for: state) == .before)
        run.captured(.before)
        state.update(at: 1.2,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == nil)
        state.update(at: 1.4,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == .after)
        // No drawable on the first fully reduced frame.
        state.update(at: 1.42,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == .after)
        run.captured(.after)
        #expect(run.endpoint(for: state) == nil)
        state.update(at: 2.5,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == .groundBefore)
        run.captured(.groundBefore)
        state.update(at: 2.9,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == .groundAfter)
        state.update(at: 2.92,heat: .fair,mode: .automatic)
        #expect(run.endpoint(for: state) == .groundAfter)
        run.captured(.groundAfter)
        #expect(run.endpoint(for: state) == nil)
    }

    @Test func layerCostSamplesAreBracketedAndBalanced() {
        let omissions = (0..<242).map { FrameProbe.omission(index: $0) }
        let cases = Look.defaults.union(["cityBars", "control"])
        for (i, value) in omissions.enumerated() {
            #expect(value.isEmpty == (i % 2 == 0))
            if !value.isEmpty { #expect(cases.contains(value)) }
        }
        let counts = Dictionary(grouping: omissions.filter { !$0.isEmpty }, by: { $0 })
        #expect(counts.count == 11)
        #expect(counts.values.allSatisfy { $0.count == 11 })
    }

    @Test func frameMilestonesReportOnlyKnownMeasurements() {
        let frame = FrameSample(tick: 10.001, phase: "touch", target: 60, input: 10.0)
        frame.displayCallback = 10.0005
        frame.drawableRequest = 10.0011
        frame.drawableReady = 10.0014
        frame.encoded = 10.0018
        frame.submitted = 10.002
        frame.presented = 10.016
        frame.gpuMS = 3.4
        let stats = FrameSummary.report([frame])
        for (key, value) in [("drawableWaitMS",0.3), ("encodingMS",0.4), ("commitMS",0.2),
                             ("inputToCommitMS",2.0), ("inputToDisplayMS",16.0), ("callbackToDisplayMS",15.5)] {
            #expect((stats[key] as? [String: Any])?["p50"] as? Double == value)
        }
        let row = FrameSummary.csv([frame], start: 10).split(separator: "\n").last
        #expect(row == "touch,60,500,0,1000,1100,1400,1800,2000,,16000,3400")
        #expect(stats["presented"] as? Int == 1)
        frame.presented = nil
        let missing = FrameSummary.report([frame])
        #expect((missing["inputToDisplayMS"] as? [String: Any])?["count"] as? Int == 0)
        #expect(missing["presented"] as? Int == 0)
    }

    @Test func automaticStartsFullAndChangesTheSkyFirst() {
        #expect(!Look.allowed.contains("efficient"))
        let points = CGSize(width: 393,height: 852)
        for scale: CGFloat in [1,2,3] {
            let output = CGSize(width: points.width*scale,height: points.height*scale)
            let sky = AdaptiveQuality.pixels(points,drawable: output)
            #expect(sky.width == points.width*min(2,scale))
            #expect(sky.height == points.height*min(2,scale))
        }
        var state = AdaptiveQuality()
        #expect(state.blend == 0)
        let warmed = state.update(at: 1,heat: .fair,mode: .automatic)
        #expect(warmed)
        #expect(state.blend == 0 && state.destination == 1)
        state.update(at: 1+AdaptiveQuality.fade/2,heat: .fair,mode: .automatic)
        #expect(abs(state.blend-0.5)<0.0001)
        state.update(at: 2,heat: .nominal,mode: .automatic)
        state.update(at: 2+AdaptiveQuality.cooldown-0.1,heat: .nominal,mode: .automatic)
        #expect(state.blend == 1 && state.destination == 1)
        state.update(at: 47,heat: .fair,mode: .automatic)
        state.update(at: 48,heat: .nominal,mode: .automatic)
        let early = state.update(at: 92.9,heat: .nominal,mode: .automatic)
        let cooled = state.update(at: 93,heat: .nominal,mode: .automatic)
        #expect(!early && cooled)
        #expect(state.blend == 1 && state.destination == 0)
        state.update(at: 94,heat: .nominal,mode: .automatic)
        #expect(state.blend == 0)
    }

    @Test func overridesCanReverseMidFadeWithoutJumping() {
        var state = AdaptiveQuality(.efficient,zoom: 100)
        #expect(state.blend == 1)
        state.update(at: 1,heat: .fair,mode: .full)
        state.update(at: 1.18,heat: .fair,mode: .automatic)
        #expect(abs(state.blend-0.5)<0.0001 && state.destination == 1)
        state.update(at: 2,heat: .fair,mode: .full)
        state.update(at: 3,heat: .fair,mode: .full)
        #expect(state.blend == 0)
        state.update(at: 4,heat: .nominal,mode: .efficient)
        state.update(at: 5,heat: .nominal,mode: .efficient)
        #expect(state.blend == 1)
    }

    @Test func twoStepPressureAndRecoveryKeepOneFractionalMix() {
        var state = AdaptiveQuality()
        var skyEnd: Double?, groundStart: Double?, groundEnd: Double?
        var terrainRestored: Double?, skyReturned: Double?
        var lastAir: Float = 0, lastGround: Float = 0
        var ordered = true, smooth = true
        for tick in 0...6200 {
            let time = Double(tick)/120
            state.update(at: time, heat: time < 4 ? .fair : .nominal, mode: .automatic, zoom: 5.8)
            let air = state.blend, ground = state.groundBlend
            if ground > 0 && air != 1 { ordered = false }
            if abs(air-lastAir) > 0.035 || abs(ground-lastGround) > 0.042 { smooth = false }
            if air == 1 && skyEnd == nil { skyEnd = time }
            if ground > 0 && groundStart == nil { groundStart = time }
            if ground == 1 && groundEnd == nil { groundEnd = time }
            if time > 4 && ground == 0 && terrainRestored == nil { terrainRestored = time }
            if time > 4 && air < 1 && skyReturned == nil { skyReturned = time }
            lastAir = air
            lastGround = ground
        }
        #expect(ordered && smooth)
        #expect((groundStart ?? 0)-(skyEnd ?? 5) >= AdaptiveQuality.groundDelay)
        #expect((groundEnd ?? 5) < 1.72)
        #expect((terrainRestored ?? 0) >= 49.30)
        #expect((skyReturned ?? 0) > (terrainRestored ?? 60))
        #expect(!state.fading && lastAir == 0 && lastGround == 0)
    }

    @Test func distantGroundWaitsForContinuingPressureAndRestoresBeforeMetro() {
        var state = AdaptiveQuality()
        state.update(at: 0,heat: .nominal,mode: .automatic,pressure: true)
        state.update(at: 0.4,heat: .nominal,mode: .automatic)
        state.update(at: 2,heat: .nominal,mode: .automatic)
        #expect(state.blend == 1 && state.groundDestination == 0)
        state.update(at: 3,heat: .nominal,mode: .automatic,pressure: true)
        state.update(at: 4,heat: .nominal,mode: .automatic)
        #expect(state.groundBlend == 1)
        for (zoom,weight) in [(Float(7),Float(1)),(9,0.5),(11,0),(100,0)] {
            state.update(at: 4,heat: .fair,mode: .automatic,zoom: zoom)
            #expect(abs(state.groundBlend-weight) < 0.001)
        }
        state.update(at: 5,heat: .fair,mode: .automatic,zoom: 6.8)
        #expect(state.groundBlend == 0 && state.groundDestination == 0)
        state.update(at: 6,heat: .fair,mode: .automatic,zoom: 6.3)
        state.update(at: 7,heat: .fair,mode: .automatic,zoom: 6.8)
        #expect(state.groundBlend == 1 && state.groundDestination == 1)
        #expect(AdaptiveQuality(.efficient,zoom: 100).groundBlend == 0)
    }

    @Test func distantTerrainFadesOutRemotePagesAndRestoresTheFullLens() {
        for zoom in stride(from: Float(1),through: 100,by: 0.25) {
            let native = SurfaceStream.weight(zoom: zoom,distant: 0)
            let light = SurfaceStream.weight(zoom: zoom,distant: 1)
            #expect(native == ramp(3.5,6,zoom))
            if zoom <= 6 { #expect(light == 0) }
            if zoom >= 8.5 { #expect(light == 1 && native == light) }
            #expect(abs(SurfaceStream.weight(zoom: zoom,distant: 0.5)-(native+light)/2) < 0.0001)
        }
    }

    @Test func changingManualQualityDoesNotStepEitherLayer() {
        var state = AdaptiveQuality(.efficient)
        state.update(at: 1,heat: .nominal,mode: .full)
        state.update(at: 1.15,heat: .nominal,mode: .full)
        let partial = state.groundBlend
        #expect(abs(partial-0.5)<0.001 && state.blend == 1)
        state.update(at: 1.15,heat: .nominal,mode: .efficient)
        #expect(partial == state.groundBlend)
        state.update(at: 2,heat: .nominal,mode: .efficient)
        #expect(state.groundBlend == 1 && !state.fading)
        for tick in 0...120 {
            state.update(at: 3+Double(tick)/120,heat: .fair,mode: .full)
        }
        #expect(state.blend == 0 && state.groundBlend == 0)
    }

    @Test func aStationaryHomeAndPassiveRecorderDoNotHoldTheInteractiveClock() {
        var clock = InteractionClock()
        let pacing = FramePacing(heat: .nominal,lowPower: false)
        func rate(_ time: Double, moving: Bool = false, animating: Bool = false, scripted: Bool = false) -> Int {
            let active = clock.active(at: time,moving: moving,animating: animating,scripted: scripted)
            return pacing.rate(maximum: 120,interacting: active)
        }
        #expect(rate(0,moving: true) == 120)
        #expect(rate(1,animating: true) == 120)
        #expect(rate(1.7) == 120)
        #expect(rate(1.81) == 30)
        clock.wake(at: 5)
        #expect(rate(5) == 120)
        #expect(rate(6) == 30)
        #expect(rate(7,scripted: true) == 120)
        #expect(rate(307,scripted: true) == 120)
    }

    @Test func coldClockRampCannotStrandTheDisplayAtSixty() {
        var policy = FramePacing(heat: .nominal,lowPower: false)
        for ms in [47.8,32,27,17,14,8.8,7.8,6.3,6.1,6.3] {
            policy.observe(milliseconds: ms)
            #expect(policy.rate(maximum: 120,interacting: true) == 120)
            #expect(!policy.pressure)
        }
        #expect(policy.rate(maximum: 60,interacting: true) == 60)
        #expect(policy.rate(maximum: 120,interacting: false) == 30)
    }

    @Test func fairCapsTheFirstRequestAndNeverRetriesWhileWarm() {
        var policy = FramePacing(heat:.fair,lowPower:false)
        #expect(!policy.boost && policy.rate(maximum:120,interacting:true) == 60)
        #expect(policy.rate(maximum:120,interacting:false) == 30)
        // Five minutes of implausibly fast windows, fresh touches and
        // quality changes cannot open a thermal gate.
        var unexpected = 0
        for n in 1...2250 {
            if n%37 == 0 { policy.resetWorkload() }
            policy.observe(milliseconds:2,requestedHz:60,at:Double(n)*8/60)
            if policy.boost || policy.rate(maximum:120,interacting:true) != 60 { unexpected += 1 }
        }
        #expect(unexpected == 0)
        #expect(FramePacing(heat:.serious,lowPower:false).rate(maximum:120,interacting:true) == 60)
        #expect(FramePacing(heat:.serious,lowPower:false).rate(maximum:120,interacting:false) == 15)
        #expect(FramePacing(heat:.critical,lowPower:false).rate(maximum:120,interacting:true) == 30)
        #expect(FramePacing(heat:.critical,lowPower:false).rate(maximum:120,interacting:false) == 15)
        #expect(FramePacing(heat:.nominal,lowPower:true).rate(maximum:120,interacting:true) == 60)
        #expect(FramePacing(heat:.nominal,lowPower:true).rate(maximum:120,interacting:false) == 20)
    }

    @Test func fairCutsDuringStartupBeforeAnyGpuSamplesAndCannotHunt() {
        var policy = FramePacing(heat:.nominal,lowPower:false)
        #expect(policy.rate(maximum:120,interacting:true) == 120)
        let edge = policy.updatePower(heat:.fair,lowPower:false,at:0)
        #expect(edge == ["from":0,"to":1])
        #expect(policy.rate(maximum:120,interacting:true) == 60)
        // The old trace tried to return to 120 Hz four times while fair.
        for n in 0..<4 {
            let start = Double(n)*31+1
            _ = policy.updatePower(heat:.nominal,lowPower:false,at:start)
            for i in 1...224 {
                policy.observe(milliseconds:5,requestedHz:60,at:start+Double(i)*8/60)
            }
            #expect(!policy.boost)
            _ = policy.updatePower(heat:.fair,lowPower:false,at:start+29.99)
            policy.resetWorkload()
            #expect(!policy.boost)
        }
        _ = policy.updatePower(heat:.nominal,lowPower:false,at:130)
        for n in 1...224 { policy.observe(milliseconds:6,requestedHz:60,at:130+Double(n)*8/60) }
        #expect(!policy.boost)
        let same = policy.updatePower(heat:.nominal,lowPower:false,at:159.9)
        #expect(same == nil)
        policy.observe(milliseconds:6,requestedHz:60,at:160)
        #expect(policy.boost && policy.rate(maximum:120,interacting:true) == 120)
        #expect(policy.rate(maximum:60,interacting:true) == 60)
        _ = policy.updatePower(heat:.fair,lowPower:false,at:160.001)
        #expect(!policy.boost && policy.rate(maximum:120,interacting:true) == 60)
    }

    @Test func thermalRecoveryRequiresFreshConsecutiveActiveHeadroom() {
        var policy = FramePacing(heat:.fair,lowPower:false)
        _ = policy.updatePower(heat:.nominal,lowPower:false,at:1)
        // Elapsed time, idle draws, stale 120 Hz completions and a
        // moderately loaded 60 Hz GPU each fall short of the proof.
        for n in 0..<50 {
            policy.observe(milliseconds:2,requestedHz:30,at:45+Double(n))
            policy.observe(milliseconds:2,requestedHz:120,at:45+Double(n))
            policy.observe(milliseconds:7.51,requestedHz:60,at:45+Double(n))
        }
        #expect(!policy.boost)
        func almost(_ start: Double) {
            for n in 0..<11 { policy.observe(milliseconds:7.5,requestedHz:60,at:start+Double(n)*0.13) }
        }
        almost(100)
        #expect(!policy.boost)
        policy.observe(milliseconds:7.51,requestedHz:60,at:101.43)
        almost(101.56)
        #expect(!policy.boost)
        policy.resetWorkload()
        almost(102.99)
        #expect(!policy.boost)
        almost(150) // no stale credit across a long gap
        #expect(!policy.boost)
        policy.clearHeadroom() // failed submission
        almost(151.43)
        #expect(!policy.boost)
        policy.observe(milliseconds:7.5,requestedHz:60,at:152.86)
        #expect(policy.boost)
    }

    @Test func restoringPowerCannotBypassTheThermalCooldown() {
        var policy = FramePacing(heat:.critical,lowPower:false)
        _ = policy.updatePower(heat:.fair,lowPower:true,at:1)
        _ = policy.updatePower(heat:.nominal,lowPower:true,at:2)
        for n in 0..<120 { policy.observe(milliseconds:4,requestedHz:60,at:60+Double(n)*0.14) }
        #expect(!policy.boost)
        _ = policy.updatePower(heat:.nominal,lowPower:false,at:80)
        for n in 0..<20 { policy.observe(milliseconds:4,requestedHz:60,at:107.2+Double(n)*0.14) }
        #expect(!policy.boost)
        policy.observe(milliseconds:4,requestedHz:60,at:110)
        #expect(policy.boost)
        _ = policy.updatePower(heat:.nominal,lowPower:true,at:111)
        #expect(!policy.boost && policy.rate(maximum:120,interacting:true) == 60)
    }

    @Test func sustainedGpuDemandFadesSkyBeforeBackingOff() {
        var sky = AdaptiveQuality()
        var policy = FramePacing(heat: .nominal,lowPower: false)
        for _ in 0..<10 { policy.observe(milliseconds: 8.5) }
        #expect(!policy.pressure)
        policy.observe(milliseconds: 8.5)
        #expect(policy.pressure && policy.boost)
        sky.update(at: 1,heat: .nominal,mode: .automatic,pressure: policy.pressure)
        #expect(sky.destination == 1 && sky.blend == 0)
        policy.resetWorkload()
        for _ in 0..<6 { policy.observe(milliseconds: 15.8) }
        #expect(!policy.pressure && policy.boost)
        sky.update(at: 2,heat: .nominal,mode: .automatic)
        #expect(sky.blend == 1)
        sky.update(at: 46,heat: .nominal,mode: .automatic)
        #expect(sky.destination == 1)
        sky.update(at: 47,heat: .nominal,mode: .automatic)
        #expect(sky.destination == 0)
    }

    @Test func skylineHasRoomForNormalProMotionVariation() {
        var policy = FramePacing(heat: .nominal,lowPower: false)
        for _ in 0..<40 {
            for ms in [7.092,7.249,7.099,7.389,7.190,7.401,7.527,6.937] {
                policy.observe(milliseconds: ms)
                #expect(policy.boost && !policy.pressure)
            }
        }
        policy.observe(milliseconds: 13)
        #expect(policy.boost && !policy.pressure)
    }

    @Test func timingWindowCoversAllFramesAndSeparatesRates() {
        let window = GPUWindow()
        for _ in 0..<7 { #expect(window.add(7.0, hz: 120) == nil) }
        #expect(window.add(9.0, hz: 120) == 7.25)
        #expect(window.add(7.0, hz: 120) == nil)
        for _ in 0..<30 { #expect(window.add(18, hz: 30) == nil) }
        for _ in 0..<7 { #expect(window.add(6.0, hz: 120) == nil) }
        #expect(window.add(6.0, hz: 120) == 6.0)
        for _ in 0..<2 {
            for _ in 0..<7 { #expect(window.add(6.0, hz: 120) == nil) }
            #expect(window.add(6.0, hz: 120) == 6.0)
        }
        #expect(window.add(14, hz: 120) == nil)
        for _ in 0..<6 { #expect(window.add(6, hz: 120) == nil) }
        #expect(window.add(6, hz: 120) == 7)
        #expect(window.add(.nan, hz: 120) == nil)
        for _ in 0..<7 { #expect(window.add(5.0, hz: 60) == nil) }
        #expect(window.add(5.0, hz: 60) == 5.0)
    }

    @Test func coldDrawableIsMeasuredWithinTheRamp() {
        let window = GPUWindow()
        #expect(window.add(18, hz: 120) == nil)
        for _ in 0..<6 { #expect(window.add(6, hz: 120) == nil) }
        #expect(window.add(6, hz: 120) == 7.5)
        for _ in 0..<7 { #expect(window.add(14, hz: 120) == nil) }
        #expect(window.add(14, hz: 120) == 14)
    }

    @Test func briefMetricChangesPreserveCadenceButSustainedLoadBacksOff() {
        for spike in 0..<8 {
            let window = GPUWindow()
            var policy = FramePacing(heat:.nominal,lowPower:false)
            for i in 0..<240 {
                let ms = i % 8 == spike ? 9.0 : 7.12
                if let mean = window.add(ms, hz: 120) { policy.observe(milliseconds: mean) }
                #expect(policy.boost)
            }
            for _ in 0..<(16*8) {
                if let mean = window.add(10.5, hz: 120) { policy.observe(milliseconds: mean) }
            }
            #expect(!policy.boost)
        }
    }

    @Test func repeatedNominalOverloadBacksOffAcrossWorkloadChanges() {
        var policy = FramePacing(heat:.nominal,lowPower:false)
        var start = 0.0
        for delay in [4.0,12.0,36.0,60.0,60.0] {
            for _ in 0..<24 { policy.observe(milliseconds:14,at:start) }
            #expect(!policy.boost)
            policy.resetWorkload()
            #expect(!policy.boost)
            for i in 0..<15 {
                policy.observe(milliseconds:7,requestedHz:60,at:start+delay-1.95+Double(i)*0.13)
            }
            #expect(!policy.boost)
            policy.observe(milliseconds:7,requestedHz:60,at:start+delay)
            #expect(policy.boost)
            start += delay+2
        }
    }

    @Test func recordedCameraMatchesDuringShiftAndFlight() throws {
        var camera = GlobeCamera(pose: GlobeNavigation.matchup,at: 0)
        camera.matchup = true
        camera.step(at: 0)
        camera.targetOffset = V2(0.03,-0.2)
        camera.fly(to: Pose(45,-85,5.8),at: 0)
        camera.step(at: 0.38)
        let view = camera.snapshot(at: 0.38,selected: 2)
        let saved = try JSONEncoder().encode(view)
        var bare = GlobeCamera(pose: CityBars.orbit,at: 0)
        bare.restore(try JSONDecoder().decode(GlobeCamera.Viewpoint.self,from: saved))
        #expect(bare.projection.eye == camera.projection.eye)
        #expect(bare.projection.center == camera.projection.center)
        #expect(bare.projection.forward == camera.projection.forward)
        #expect(bare.pose.zoom == camera.pose.zoom)
    }

    @Test func overloadRecoveryCannotBeForcedByIdleOrQualityChanges() {
        var policy = FramePacing(heat:.nominal,lowPower:false)
        for _ in 0..<24 { policy.observe(milliseconds:12,at:10) }
        #expect(!policy.boost)
        for n in 0..<30 {
            policy.observe(milliseconds:13,requestedHz:60,at:15+Double(n)*0.14)
            policy.resetWorkload()
        }
        #expect(!policy.boost)
        for n in 0..<12 { policy.observe(milliseconds:7,requestedHz:60,at:22+Double(n)*0.14) }
        #expect(policy.boost)
        for _ in 0..<8 { policy.observe(milliseconds:11) }
        for _ in 0..<40 { policy.observe(milliseconds:7.2) }
        #expect(policy.boost && !policy.pressure)
    }
}

struct GameSceneryTests {
    @Test func reserveCompositionTimeOnlyForAutomaticInTheGame() {
        #expect(GameScenery.mode(.automatic,week: true) == .efficient)
        #expect(GameScenery.mode(.automatic,week: false) == .automatic)
        #expect(GameScenery.mode(.full,week: true) == .full)
        #expect(GameScenery.mode(.efficient,week: true) == .efficient)
    }

    @Test func aStaticSweepTouchesEveryRowOnceAndBreaksOnMotionOrClockChange() {
        var refresh = SceneryRefresh()
        let height = 1704
        #expect(refresh.rows(at: 0,height: height,matching: false) == 0..<height)
        var rows = [Int]()
        for i in 1...SceneryRefresh.bands {
            let time = Double(i)/30
            #expect(refresh.rows(at: time-0.012,height: height,matching: true) == nil)
            let slice = refresh.rows(at: time,height: height,matching: true)
            rows += Array(slice ?? 0..<0)
        }
        #expect(rows == Array(0..<height))
        #expect(refresh.rows(at: 0.17,height: height,matching: false) == 0..<height)
        #expect(refresh.rows(at: 1,height: height,matching: true) == 0..<height)
        #expect(refresh.rows(at: 0,height: height,matching: true) == 0..<height)
    }

    @Test func twoPointSurfaceOnlyChangesAtRestAndRespectsFullAndNearViews() {
        var scenery = GameScenery()
        #expect(scenery.surface(shared: false,zoom: 1.92,moving: false) == nil)
        #expect(scenery.surface(shared: true,zoom: 1.92,moving: false) == true)
        #expect(scenery.surface(shared: true,zoom: 5.8,moving: false) == nil)
        #expect(scenery.surface(shared: true,zoom: 22,moving: true) == nil)
        #expect(scenery.surface(shared: true,zoom: 22,moving: false) == false)
        #expect(scenery.surface(shared: true,zoom: 6.8,moving: false) == nil)
        #expect(scenery.surface(shared: true,zoom: 6.4,moving: false) == true)
        #expect(scenery.surface(shared: true,zoom: 6.8,moving: false) == nil)
        #expect(scenery.surface(shared: false,zoom: 1.92,moving: true) == false)
        #expect(GameScenery.coverage(0.625,drawable: V2(786,1704),density: 2) == V2(648,1406))
        #expect(GameScenery.coverage(0.625,drawable: V2(393,852),density: 1) == V2(393,852))
    }

    @Test func movingHDRAlwaysFitsTheDrawableAndPreservesFraming() {
        let drawable = V2(1179,2556)
        var previous = V2.zero
        for i in 0...100 {
            let weight = 0.625 + Float(i)*0.00375
            let size = GameScenery.coverage(weight,drawable: drawable)
            #expect(size.x >= previous.x && size.y >= previous.y)
            #expect(size.x >= 648 && size.x <= drawable.x)
            #expect(abs(size.x/drawable.x-size.y/drawable.y) < 0.0007)
            previous = size
        }
        #expect(previous == drawable)
        #expect(GameScenery.coverage(1,drawable: drawable) == drawable)
        #expect(GameScenery.coverage(0,drawable: V2(1,1)) == V2(1,1))
    }

    @Test func movementEasesTheViewportAndNeverReducesNearGround() {
        var grid = GameScenery()
        var last: Float = 1
        for i in 0...150 {
            let active = (1...45).contains(i) || (68...83).contains(i)
            let value = grid.update(at: Double(i)/120,moving: active,zoom: 5.8,enabled: true)
            #expect(abs(value-last) < 0.10)
            if active { #expect(value <= last) }
            if i == 32 { #expect(value == 0.625) }
            if i == 67 { #expect(value < 1 && value > 0.63) }
            last = value
        }
        #expect(last == 1)
        for i in 151...195 {
            let value = grid.update(at: Double(i)/120,moving: true,zoom: 6.4,enabled: true)
            #expect(value == 1)
        }
        #expect(grid.update(at: 2,moving: true,zoom: 2,enabled: false) == 1)
    }
}

struct GlobeNavigationTests {
    private let mine = CityPoint(["name":"Buffalo","latitude":42.9489,"longitude":-78.7367,"roster":"mine"])!
    private let other = CityPoint(["name":"Cleveland","latitude":41.4133,"longitude":-81.86,"roster":"opponent"])!
    private let far = CityPoint(["name":"Far","latitude":-42.9489,"longitude":101.2633])!

    @Test func twoRostersAndClearedSelection() {
        let cities = Array(repeating: mine,count: 8)+Array(repeating: other,count: 8)
        let rosters = CityPoint.rosters(cities)
        #expect(rosters["mine"] == Array(0...7))
        #expect(rosters["opponent"] == Array(8...15))
        let last = CityPoint.selection(15,cities: cities)
        #expect(last["index"] as? Int == 15)
        #expect(last["roster"] as? String == "opponent")
        #expect(CityPoint.selection(0,cities: cities)["roster"] as? String == "mine")
        #expect(CityPoint.selection(nil,cities: cities)["roster"] is NSNull)
        #expect(CityPoint.selection(99,cities: cities)["index"] as? Int == -1)
    }

    @Test func homeTracksLimbThroughResizeAndBackKeepsMomentum() {
        var camera = GlobeCamera(pose: Pose(29,-91),at: 0)
        var navigation = GlobeNavigation()
        camera.rotation = false
        camera.step(at: 0)
        navigation.moveHome(&camera,at: 0)
        for (i,size) in [V2(393,852),V2(852,393),V2(430,932)].enumerated() {
            camera.size = size
            navigation.layout(&camera)
            for j in 1...120 { camera.step(at: Double(i)+Double(j)/120) }
            let p = camera.projection
            let limb = V2(size.x/2,GlobeNavigation.horizon*size.y)
            #expect(p.hit(limb-V2(0,0.2)) == nil)
            #expect(p.hit(limb+V2(0,0.2)) != nil)
            #expect(camera.tiltDegrees>30 && camera.tiltDegrees<60)
        }
        let home = camera.pose
        navigation.focus(&camera,target: other.target,at: 3)
        for j in 1...30 { camera.step(at: 3+Double(j)/120) }
        let velocity = camera.velocity, lens = camera.zoomSpeed, tilt = camera.tiltSpeed
        #expect(abs(lens)>0.1 && abs(tilt)>0.1)
        navigation.back(&camera,at: 3.25)
        #expect(camera.velocity == velocity && camera.zoomSpeed == lens && camera.tiltSpeed == tilt)
        for j in 1...150 { camera.step(at: 3.25+Double(j)/120) }
        #expect(distance(camera.pose.normal,home.normal)<0.00001)
        #expect(abs(camera.pose.zoom-home.zoom)<0.00001)
        #expect(distance(camera.offset,GlobeNavigation.offsetForHome(camera.size))<0.0001)
        #expect(navigation.low)
        navigation.moveHome(&camera,pose: CityBars.skyline,at: 4.5)
        for j in 1...150 { camera.step(at: 4.5+Double(j)/120) }
        #expect(!navigation.low && !camera.matchup)
        #expect(abs(camera.tiltDegrees - Projection.tiltDegrees(zoom: 4.97))<0.001)
    }

    @Test func matchupFitsBothTeamsForEveryComparison() throws {
        let stations: [(String,Double,Double)] = [
            ("Buffalo",42.9489,-78.7367),
            ("Seattle",47.4447,-122.3144),
            ("Phoenix",33.4278,-112.0036),
            ("San Antonio",29.5442,-98.4839),
            ("Miami",25.7881,-80.3169),
            ("Denver",39.8467,-104.6561),
            ("Chicago",41.9603,-87.9317),
            ("New Orleans",29.9975,-90.2778),
            ("Portland",45.5958,-122.6092),
            ("Orlando",28.4183,-81.3242),
            ("Cleveland",41.4133,-81.86),
            ("Reno",39.5078,-119.7683),
            ("Kansas City",39.2975,-94.7308),
            ("Sioux Falls",43.5878,-96.7294),
            ("Bangor",44.7978,-68.8186),
            ("Los Angeles",33.9381,-118.3867),
        ]
        let cities = try stations.enumerated().map { i, station in
            try #require(CityPoint(["name":station.0, "latitude":station.1,
                                    "longitude":station.2, "roster":i < 8 ? "mine" : "opponent"]))
        }
        let sample = Bundle.main.bundleURL.appendingPathComponent(
            "Frameworks/App.framework/flutter_assets/assets/draft/city-bars.json")
        let decoded = try JSONSerialization.jsonObject(with: Data(contentsOf: sample))
        let data = try #require(decoded as? [String:Any])
        let reports = try #require(data["cities"] as? [String:Any])
        #expect(cities.count == 16 && Set(cities.map(\.name)) == Set(reports.keys))
        for size in [V2(320,568), V2(375,667), V2(393,852), V2(402,874), V2(440,956)] {
            var camera = GlobeCamera(pose: Pose(6,-86.5),at: 0)
            camera.size = size
            camera.reducedMotion = true
            var nav = GlobeNavigation()
            nav.moveHome(&camera,at: 0)
            camera.step(at: 0)
            let p = camera.projection
            for x in [Float.zero,size.x] {
                #expect(p.hit(V2(x,size.y*0.94)) != nil)
            }
            for metric in BarMetric.allCases {
                for period in [BarPeriod.week,.season] {
                    var bars = CityBars()
                    bars.load(reports,metric: metric,period: period)
                    bars.set(true,metric: metric,period: period,cities: cities,at: 0,immediate: true)
                    let items = bars.drawables(p,zoom: camera.pose.zoom,selected: nil,time: 0,reduced: true)
                    let anchors = CityAnchor.project(cities,view: p,bars: items,markers: true)
                    #expect(anchors.count == 16 && anchors.allSatisfy(\.visible))
                    for item in items {
                        let base = try #require(p.project(item.model.axis))
                        let top = try #require(p.project(item.model.tip))
                        let tick = try #require(p.project(item.model.axis*(1+item.model.tick)))
                        for point in [base,top,tick] {
                            #expect(point.x > size.x*0.018 && point.x < size.x*0.982)
                            #expect(point.y > size.y*0.30 && point.y < size.y*0.81)
                        }
                        let pickable = (0...8).contains { step in
                            let point = base+(top-base)*Float(step)/8
                            return CityBar.pick(point,in: items,projection: p) == item.id
                        }
                        #expect(pickable)
                    }
                }
            }
        }
    }

    @Test func matchupSlopeRemainsContinuousThroughZoom() {
        for z in [0.90,1,1.1,1.5,1.92,2.5,5.8,18,100] {
            let delta = Projection.tiltDegrees(zoom: z+1e-5,matchup: true)
                - Projection.tiltDegrees(zoom: z-1e-5,matchup: true)
            #expect(abs(delta/2e-5-Projection.tiltSlope(zoom: z,matchup: true)) < 1e-6)
        }
    }

    @Test func anchorEventsCoalesceDuringMotionAndGrowth() {
        var events = AnchorEvents()
        let initial = events.update(cameraMoving: false,barsSettled: true)
        #expect(initial == .anchors)
        let start = events.update(cameraMoving: true,barsSettled: true)
        #expect(start == .moving)
        for _ in 0..<180 {
            events.request()
            let next = events.update(cameraMoving: true,barsSettled: true)
            #expect(next == nil)
        }
        let pending = events.update(cameraMoving: false,barsSettled: false)
        #expect(pending == nil)
        let settled = events.update(cameraMoving: false,barsSettled: true)
        #expect(settled == .anchors)
        let quiet = events.update(cameraMoving: false,barsSettled: true)
        #expect(quiet == nil)
        events.request()
        let resized = events.update(cameraMoving: false,barsSettled: true)
        #expect(resized == .anchors)
    }

    @Test func anchorsMatchRealRoofsAndKeepFarSideIndices() throws {
        let cities = [mine,other,far]
        let view = Projection(pose: CityBars.skyline,size: V2(393,852),tilt: true)
        let markers = CityAnchor.project(cities,view: view,bars: [],markers: true)
        #expect(markers[0].point == view.project(mine.target.normal))
        #expect(!markers[2].visible && markers[2].index == 2)
        #expect(!CityAnchor.project(cities,view: view,bars: [],markers: false)[0].visible)
        var layer = CityBars()
        let metric = ["rain":["week":["actual":0.54,"normal":0.68]]]
        layer.load(["Buffalo":metric,"Cleveland":metric,"Far":metric],metric: .rain,period: .week)
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 0)
        #expect(!layer.settled(at: 0.2,reduced: false))
        #expect(layer.settled(at: 1,reduced: false))
        let bars = layer.drawables(view,zoom: 4.97,selected: 1,time: 1,reduced: false)
        #expect(bars.count == 2)
        let tips = CityAnchor.project(cities,view: view,bars: bars,markers: false)
        let a = try #require(bars.first?.model)
        let b = try #require(bars.last?.model)
        #expect(tips[1].point == view.project(b.tip))
        #expect(distance(tips[1].point,markers[1].point)>1)
        #expect(!tips[2].visible && tips[2].index == 2)
        #expect(a.reference.w == 0 && b.reference.w == 1)
        #expect(a.reference.y == 0 && b.reference.y == 1)
        #expect(a.pigmentGlow == b.pigmentGlow)
        #expect(a.pigmentGlow.x == BarMetric.rain.pigment.x)
    }
}

struct CityBarTests {
    private let size = V2(393,852)
    private let cities = [
        CityPoint(["name":"Buffalo","latitude":42.9489,"longitude":-78.7367])!,
        CityPoint(["name":"New Orleans","latitude":29.9975,"longitude":-90.2778])!,
        CityPoint(["name":"Miami","latitude":25.7881,"longitude":-80.3169])!,
    ]

    private func layer() -> CityBars {
        var layer = CityBars()
        layer.load([
            "Buffalo":["rain":["week":["actual":1.21,"normal":0.66],
                               "season":["actual":3.21,"normal":2.71]]],
            "New Orleans":["rain":["week":["actual":2.67,"normal":0.63],
                                  "season":["actual":7.21,"normal":2.01]]],
            "Miami":["rain":["week":["actual":0.04,"normal":0.11],"season":NSNull()]]
        ], metric: .rain, period: .week)
        return layer
    }

    @Test func relativeHeightIsBoundedAndHasAnUnambiguousNormal() throws {
        var previous: Float = -1
        for ratio: Float in [0,0.01,0.3,0.7,1,1.1,1.5,2,4,100] {
            let reading = try #require(BarComparison(metric: .rain,observed: ratio,baseline: 1))
            #expect(reading.actual > previous)
            #expect(reading.actual > 0 && reading.actual <= 2.061)
            if ratio == 1 { #expect(abs(reading.actual-reading.normal)<0.00001) }
            if ratio < 1 { #expect(reading.actual<reading.normal && reading.glow == 0) }
            if ratio > 1 { #expect(reading.actual>reading.normal) }
            if ratio > 2 { #expect(reading.glow == 1) }
            previous = reading.actual
        }
        let zero = try #require(BarComparison(metric: .snow,observed: 0,baseline: 0))
        let unusual = try #require(BarComparison(metric: .snow,observed: 5,baseline: 0))
        #expect(zero.normal == zero.actual && zero.glow == 0)
        #expect(unusual.actual > unusual.normal && unusual.glow > 0)
        #expect(BarComparison(metric: .rain,observed: -.infinity,baseline: 0) == nil)
        #expect(BarComparison(metric: .snow,observed: -1,baseline: 0) == nil)
        let cold = try #require(BarComparison(metric: .temperature,observed: 51.8,baseline: 55.26))
        let warm = try #require(BarComparison(metric: .temperature,observed: 41.2,baseline: 29.54))
        #expect(cold.actual < cold.normal && warm.actual > warm.normal)
        #expect(cold.glow == 0 && warm.glow == 1)
    }

    @Test func geometryAndPickingShareTheCamera() throws {
        var value = layer()
        #expect(!Look.defaults.contains("cityBars"))
        #expect(!value.enabled)
        #expect(MemoryLayout<BarInstance>.stride == 64)
        value.set(true,metric: .rain,period: .week,cities: cities,at: 0)
        for pose in [CityBars.orbit,CityBars.skyline] {
            let p = Projection(pose: pose,size: size,tilt: true)
            let bars = value.drawables(p,zoom: pose.zoom,selected: 1,time: 1.5,reduced: false)
            for (id, city) in cities.prefix(2).enumerated() {
                let item = try #require(bars.first(where: { $0.id == id }))
                let n = city.target.normal
                #expect(simd_distance(item.model.axis,n) < 0.00001)
                #expect(simd_distance(normalize(item.model.tip-n),n) < 0.00001)
                #expect(abs(dot(n,item.model.east)) < 0.00001)
                let cap = try #require(p.project(item.model.tip))
                #expect(cap.x > 8 && cap.x < size.x-8)
                #expect(CityBar.pick(cap,in: bars,projection: p) == id)
                let middle = try #require(p.project(n*(1+item.model.height*0.55)))
                #expect(CityBar.pick(middle,in: bars,projection: p) == id)
            }
            #expect(CityBar.pick(V2(3,8),in: bars,projection: p) == nil)
        }
        let hidden = Projection(pose: Pose(-30,90),size: size,tilt: true)
        #expect(value.drawables(hidden,zoom: 1,selected: nil,time: 1,reduced: false).isEmpty)
    }

    @Test func growthStaggersWithoutLosingAnObservationOrFillingGaps() {
        let p = Projection(pose: CityBars.orbit,size: size,tilt: true)
        var value = layer()
        func frame(_ time: Double, reduced: Bool = false) -> [CityBar] {
            value.drawables(p,zoom: 1,selected: nil,time: time,reduced: reduced)
        }
        #expect(frame(0).isEmpty)
        value.set(true,metric: .rain,period: .week,cities: cities,at: 0)
        #expect(frame(0.02).count == 1)
        #expect(frame(0.045).count == 2)
        #expect(frame(0.045,reduced: true).count == 3)
        #expect(frame(1.2).count == 3)
        value.set(true,metric: .rain,period: .season,cities: cities,at: 1.3)
        #expect(frame(1.3).count == 3)
        #expect(value.represents(0) && !value.represents(2))
        #expect(frame(1.435).map(\.id) == [1,2])
        for tick in 0..<70 {
            let items = frame(1.3+Double(tick)/120)
            #expect(!items.isEmpty)
            #expect(Set(items.map(\.id)).count == items.count)
        }
        #expect(frame(2.4).map(\.id) == [0,1])
        value.set(false,metric: .rain,period: .season,cities: cities,at: 2.5)
        #expect(frame(2.8).isEmpty)
        #expect(CityBars.rise(0) == 0 && CityBars.rise(1.1) == 1)
        #expect(CityBars.rise(0.26) > 1 && CityBars.rise(0.26) < 1.04)
    }
}

struct BarWeekTests {
    private let cities = [
        CityPoint(["id":"buffalo","name":"Buffalo","latitude":42.9489,"longitude":-78.7367])!,
        CityPoint(["id":"new-orleans","name":"New Orleans","latitude":29.9975,
                   "longitude":-90.2778,"roster":"opponent"])!,
        CityPoint(["id":"atlanta","name":"Atlanta","latitude":33.63,"longitude":-84.44,"roster":"none"])!,
    ]
    private let view = Projection(pose: CityBars.orbit,size: V2(402,874),tilt: true)

    private func row(_ id: String, _ actual: Double, _ ring: String? = nil) -> [String: Any] {
        var data: [String: Any] = ["id":id,"readings":[
            "rain":["actual":actual,"normal":1,"days":3],
            "temperature":["actual": -7,"normal": -9,"days":2],
            "snow":NSNull()
        ] as [String: Any]]
        if let ring { data["ring"] = ring }
        return data
    }

    @Test func keyedByCityAndMissingIsDifferentFromZero() throws {
        var neutral = row("atlanta",2)
        neutral["metric"] = "temperature"
        neutral["weather"] = ["rain":0.25,"thunder":1.0]
        var monday = row("new-orleans",1)
        monday["readings"] = ["rain":["actual":NSNull(),"normal":NSNull(),"days":0] as [String: Any]]
        let list = [neutral,monday,row("buffalo",0,"opponent")]
        let week = try #require(BarWeek(["cities":list,"animate":false,"bottomInset":180],cities: cities))
        #expect(week.ids == [0,1,2])
        #expect(!week.animate && week.bottomInset == 180)
        #expect(week.conditions[2] == CityConditions(rain: 0.25,thunder: 1))
        #expect(week.conditions[0] == CityConditions())
        let live = try #require(BarWeek(["cities":list,"liveWeather":true],cities: cities))
        #expect(live.conditions[2] == week.conditions[2] && live.conditions[0] == nil)
        #expect(CityPoint.rosters(cities,week: week)["opponent"] == [0,1])
        #expect(CityPoint.rosters(cities,week: week)["none"] == [2])
        #expect(CityPoint.selection(2,cities: cities,week: week)["roster"] as? String == "none")
        var layer = CityBars()
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 0,immediate: true,week: week)
        let items = layer.drawables(view,zoom: 1,selected: nil,time: 0,reduced: false)
        #expect(items.map(\.id) == [0,2])
        let foot = try #require(items.first?.model)
        let temp = try #require(items.last?.model)
        #expect(foot.height > 0 && foot.height < foot.tick && foot.reference.w == 1)
        #expect(temp.pigmentGlow.x == BarMetric.temperature.pigment.x && temp.height > temp.tick)
        #expect(temp.reference.y == -1)
        let anchors = CityAnchor.project(cities,view: view,bars: items,markers: true,ids: week.ids)
        #expect(anchors[1].point == view.project(cities[1].target.normal))
        #expect(anchors[2].point == view.project(temp.tip))
        #expect(anchors[2].payload["id"] as? String == "atlanta")
        layer.set(true,metric: .snow,period: .week,cities: cities,at: 1,week: week)
        #expect(layer.dotScale(0,at: 1,reduced: false) == 0)
        #expect(abs(layer.dotScale(0,at: 1.15,reduced: false)-0.5) < 0.0001)
        #expect(layer.dotScale(0,at: 1,reduced: true) == 1)
        let snow = layer.drawables(view,zoom: 1,selected: nil,time: 1,reduced: true)
        #expect(snow.map(\.id) == [2])
    }

    @Test func retargetsLastPresentedHeightsWithNoDipOrStagger() throws {
        var layer = CityBars()
        func frame(_ time: Double) -> [BarInstance] {
            layer.drawables(view,zoom: 1,selected: nil,time: time,reduced: false).map(\.model)
        }
        let first = try #require(BarWeek(["cities":[row("buffalo",0),row("atlanta",3)]],cities: cities))
        let second = try #require(BarWeek(["cities":[row("atlanta",0),row("buffalo",3,"opponent")]],cities: cities))
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 0,immediate: true,week: first)
        let low = frame(0)
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 1,week: second)
        let middle = frame(1.15)
        #expect(middle.count == 2 && !layer.settled(at: 1.299,reduced: false))
        #expect(layer.settled(at: 1.300,reduced: false))
        #expect(abs(middle[0].height - (low[0].height+low[1].height)*0.5) < 0.000001)
        #expect(abs(middle[0].height-middle[1].height) < 0.000001)
        #expect(abs(middle[0].reference.w-0.5) < 0.00001)
        // The input arrived after the last frame but before its successor.
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 1.157,week: first,lastFrame: 1.15)
        for (a,b) in zip(middle,frame(1.157)) {
            #expect(a.axisHeight == b.axisHeight && a.eastWidth == b.eastWidth)
            #expect(a.reference == b.reference && a.pigmentGlow == b.pigmentGlow)
        }
        var height = middle[0].height
        for tick in 1...36 {
            let now = 1.157+Double(tick)/120
            let next = frame(now)
            #expect(next[0].height <= height && next[0].height >= low[0].height - 0.000001)
            #expect(next[1].height >= middle[1].height && next[1].height <= low[1].height + 0.000001)
            height = next[0].height
        }
        let empty = try #require(BarWeek(["cities":[]],cities: cities))
        layer.set(false,metric: .rain,period: .week,cities: cities,at: 2,week: empty)
        let shrinking = frame(2.16)
        #expect(shrinking.count == 2 && shrinking[1].height < low[1].height)
        layer.set(true,metric: .rain,period: .week,cities: cities,at: 2.16,week: second)
        #expect(frame(2.16)[1].height == shrinking[1].height)
        layer.set(false,metric: .rain,period: .week,cities: cities,at: 3,week: empty)
        #expect(frame(3.301).isEmpty)
    }

    @Test func invalidBatchRejectedAsAUnit() {
        let first = row("buffalo",1)
        func invalid(_ entry: [String:Any]) -> Bool {
            BarWeek(["cities":[first,entry]],cities: cities) == nil
        }
        #expect(invalid(first) && invalid(row("missing",1)))
        #expect(invalid(row("atlanta",.infinity)) && invalid(row("atlanta",.nan)))
        #expect(invalid(row("atlanta",-0.1)) && invalid(row("atlanta",1,"red")))
        var bad = row("atlanta",1)
        bad["weather"] = ["snow":1.1]
        #expect(invalid(bad))
        bad["weather"] = ["rain":true]
        #expect(invalid(bad))
        bad["weather"] = nil
        bad["readings"] = ["rain":["days":0.5,"actual":0,"normal":0]]
        #expect(invalid(bad))
        #expect(BarWeek(["cities":[first],"bottomInset": -1],cities: cities) == nil)
        #expect(BarWeek(["cities":[first],"animate":1],cities: cities) == nil)
    }

    @MainActor @Test func nativeInsetUsesTheLiveBoundsAndOnlyChangesHitTesting() {
        let view = TouchSurface(frame: CGRect(x: 0,y: 0,width: 402,height: 874))
        let point = CGPoint(x: 300,y: 684)
        #expect(view.point(inside: point,with: nil))
        view.bottomInset = 190
        #expect(!view.point(inside: point,with: nil))
        #expect(view.point(inside: CGPoint(x: 300,y: 683),with: nil))
        view.bounds.size.height = 900
        #expect(view.point(inside: point,with: nil))
    }
}

struct DuelTests {
    private let phone = V2(402,874)
    private let cities = [
        CityPoint(["id":"buffalo","name":"Buffalo","latitude":42.9489,"longitude":-78.7367])!,
        CityPoint(["id":"cleveland","name":"Cleveland","latitude":41.4133,"longitude":-81.86])!,
        CityPoint(["id":"seattle","name":"Seattle","latitude":47.4447,"longitude":-122.3144])!,
        CityPoint(["id":"orlando","name":"Orlando","latitude":28.4183,"longitude":-81.3242])!,
        CityPoint(["id":"honolulu","name":"Honolulu","latitude":21.32,"longitude":-157.93])!,
        CityPoint(["id":"bangor","name":"Bangor","latitude":44.7978,"longitude":-68.8186])!,
    ]

    private func input(_ a: String, _ b: String, points: (Float,Float) = (19.4,14.4),
                       elevation: Float = 13, aid: String = "plain") -> [String:Any] {
        ["left":["id":a,"points":points.0,"metric":"snow"] as [String:Any],
         "right":["id":b,"points":points.1,"metric":"rain"] as [String:Any],
         "insets":[0,210,0,190],"elevation":elevation,"aid":aid]
    }

    @Test func duelLensResistsBothWaysAndReturnsWithoutChangingTeamOrder() throws {
        let req = try #require(DuelRequest(input("buffalo","cleveland"),cities:cities))
        let layout = DuelLayout(req,cities:cities,size:phone)
        let dt = 1.0/120
        for sign in [-1.0,1.0] {
            var lens = DuelElasticLens()
            func pose() -> DuelPose { lens.apply(layout.camera,window:layout.window,size:phone) }
            func scale() -> Float { layout.camera.distance/pose().distance }
            var last: Float = 1
            var firstDelta: Float = 0
            for i in 0...48 {
                let t = Double(i)*dt
                let sample = TouchSample(point:V2(200,410),span:Float(140*exp(sign*t)),time:t,count:2,
                                         angle:Float(t)*0.5+(i%2==0 ? 0 : .pi))
                let exit = lens.input(sample,cancelled:false)
                #expect(!exit)
                lens.step(dt)
                let s = scale()
                if i > 0 { #expect((s-last)*Float(sign) > 0) }
                if i == 10 { firstDelta = abs(s-last) }
                if i == 48 { #expect(abs(s-last) < firstDelta*0.45) }
                let view = pose().projection(phone)
                let a = layout.bars[0].model.axis, b = layout.bars[1].model.axis
                #expect(abs(length(a-view.eye)-length(b-view.eye)) < 0.0001)
                let left = try #require(view.project(a))
                let right = try #require(view.project(b))
                #expect(left.x < right.x)
                last = s
            }
            #expect(abs(last-1)>0.05 && abs(last-1)<0.15)
            #expect(pose().roll>0.03 && pose().roll<0.054)
            let release = TouchSample(point:.zero,span:0,time:0.4,count:0)
            let before = pose().projection(phone)
            let dismissed = lens.input(release,cancelled:false)
            #expect(!dismissed)
            #expect(last == scale())
            lens.step(dt)
            #expect(abs(scale()-last)<0.004)
            for _ in 0..<9 { lens.step(dt) }
            #expect(abs(scale()-1) < abs(last-1)*0.72)
            for _ in 0..<140 { lens.step(dt) }
            #expect(abs(scale()-1)<0.00001 && abs(pose().roll)<0.00001 && !lens.moving)
            #expect(length(before.center-pose().projection(phone).center)>3)
        }
    }

    @Test func pinchCrossesExitOnceAndResetsAfterAnInterruptedContact() {
        var lens = DuelElasticLens()
        func move(_ width: Float, cancel: Bool = false) -> Bool {
            lens.input(TouchSample(point:V2(200,400),span:width,time:0,count:2),cancelled:cancel)
        }
        #expect(!move(200))
        #expect(!move(142))
        #expect(!move(60,cancel:true))
        #expect(!move(110))
        #expect(!move(68))
        #expect(move(65))
        #expect(!move(45))
        #expect(!move(100))
    }

    @Test func labelsAreOptionalAndRetireBeforeTheReturn() throws {
        let source = input("buffalo","cleveland",points:(36.5,0.5),aid:"arc")
        let request = try #require(DuelRequest(source,cities:cities))
        #expect(request.labels)
        let base = Projection(pose:CityBars.orbit,size:phone,tilt:true)
        let session = DuelSession(request,cities:cities,from:base,bars:[],arc:nil,
                                  velocity:DuelVelocity(),reduced:false)
        func frame(_ t: Double) -> DuelFrame { session.frame(at:t,cities:cities,base:base,list:[]) }
        #expect(frame(0).labels == nil)
        var t = 0.0
        while !session.settled && t < 1.2 { t += 1/120.0; _ = frame(t) }
        let entering = try #require(frame(t+0.1).labels)
        #expect(entering.alpha > 0.3 && entering.alpha < 0.6)
        let visible = frame(t+0.6)
        let ink = try #require(visible.labels)
        #expect(ink.alpha == 1)
        #expect(ink.words.lines.map { $0[0].text } == ["Buffalo","Cleveland","36.5","0.5"])
        #expect(ink.words.lines[2][0].mine && !ink.words.lines[3][0].mine)
        let back = DuelSession(request,cities:cities,from:ink.view,bars:visible.bars,arc:visible.arc,
                               velocity:DuelVelocity(),reduced:false,returningTo:(base,[]),previousLabels:ink)
        _ = back.frame(at:0,cities:cities,base:base,list:[])
        let fading = back.frame(at:0.06,cities:cities,base:base,list:[])
        #expect(abs((fading.labels?.alpha ?? 0)-0.5)<0.01)
        #expect(abs(fading.pose.distance-visible.pose.distance)<0.0001)
        #expect(back.frame(at:0.13,cities:cities,base:base,list:[]).labels == nil)
        var hidden = source
        hidden["labels"] = false
        let noLabels = try #require(DuelRequest(hidden,cities:cities))
        let clean = DuelSession(noLabels,cities:cities,from:base,bars:[],arc:nil,
                                velocity:DuelVelocity(),reduced:false)
        _ = clean.frame(at:0,cities:cities,base:base,list:[])
        let end = clean.frame(at:2,cities:cities,base:base,list:[])
        #expect(end.labels == nil && end.arc != nil && clean.words == nil)
        hidden["labels"] = 1
        #expect(DuelRequest(hidden,cities:cities) == nil)
    }

    @Test func measuredPillsStayClearOfTheGuideAndItsExtension() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        for (a,b) in [(0,1),(2,3),(4,5),(5,4)] {
            for values: (Float,Float) in [(36.5,0.5),(19.4,14.4),(104.6,106.9),(0,0)] {
                let request = try #require(DuelRequest(input(cities[a].key,cities[b].key,points:values,
                                                            aid:"arc"),cities:cities))
                let words = DuelWords(request,cities:cities)
                let stamp = try #require(DuelInk.make(words,device:gpu,assets:.bundled))
                #expect(stamp.widths.count == 4 && stamp.widths.allSatisfy { $0 > 32 && $0 < 120 })
                for size in [V2(320,568),phone,V2(834,1194)] {
                    let l = DuelLayout(request,cities:cities,size:size)
                    let p = l.camera.projection(size)
                    let frame = DuelLabelFrame(words:words,view:p,window:l.window,bars:l.bars,arc:l.arc,alpha:1)
                    let boxes = frame.boxes(widths:stamp.widths)
                    try #require(boxes.count == 4)
                    for (i,v) in boxes.enumerated() {
                        let center = V2(v.x+v.z*0.5,v.y+v.w*0.5)
                        #expect(frame.city(at:center,widths:stamp.widths) == l.bars[i%2].id)
                        #expect(v.x >= 6 && v.y >= 214 && v.x+v.z <= size.x-6 && v.y+v.w <= size.y-194)
                        for b in boxes.prefix(i) {
                            let clear = v.x+v.z <= b.x || v.x >= b.x+b.z || v.y+v.w <= b.y || v.y >= b.y+b.w
                            #expect(clear)
                        }
                        if let arc = l.arc {
                            let m = V3(arc.summit.x,arc.summit.y,arc.summit.z)
                            let x = V3(arc.tangent.x,arc.tangent.y,arc.tangent.z)
                            let base = V3(arc.extensionBase.x,arc.extensionBase.y,arc.extensionBase.z)
                            func misses(_ point: V2, _ pad: Float) -> Bool {
                                point.x < v.x-pad || point.x > v.x+v.z+pad
                                    || point.y < v.y-2 || point.y > v.y+v.w+2
                            }
                            var clear = true
                            for j in 0...32 {
                                let t = Float(j)/32
                                let a = arc.tangent.w*(2*t-1)
                                let n = (m*cos(a)+x*sin(a))*(1+arc.summit.w)
                                let h = arc.extensionBase.w+t*(arc.summit.w-arc.extensionBase.w)
                                let u = try #require(p.project(n))
                                let w = try #require(p.project(base*(1+h)))
                                let radius = arc.style.y*p.focal/dot(base-p.eye,p.forward)
                                clear = clear && misses(u,2) && misses(w,radius)
                            }
                            #expect(clear)
                        }
                    }
                }
            }
        }
    }

    @Test func contributionUsesTheScreenShareEvenAtTheHorizon() throws {
        for ids in [(0,1),(4,5)] {
            for angle: Float in [6,13,30] {
                for reading in ["team","day"] {
                    var payload = input(cities[ids.0].key,cities[ids.1].key,
                                        points:(36.5,0.5),elevation:angle,aid:"arc")
                    let team = reading == "team"
                    payload["segment"] = ["mode":reading,"left":team ? 106.9 : 1.4,
                                          "right":team ? 104.6 : 0.4] as [String:Any]
                    let pair = try #require(DuelRequest(payload,cities:cities))
                    let l = DuelLayout(pair,cities:cities,size:phone)
                    let view = l.camera.projection(phone)
                    let words = DuelWords(pair,cities:cities)
                    #expect(words.lines[2].first?.text == (team ? "Team " : "City "))
                    #expect(words.lines[2].last?.text == (team ? "36.5" : "+1.4"))
                    #expect(pair.left.city == 36.5 && pair.right.city == 0.5)
                    for (i,side) in [pair.left,pair.right].enumerated() {
                        let b = l.bars[i].model
                        let bottom = try #require(view.project(b.axis))
                        let top = try #require(view.project(b.tip))
                        let cut = try #require(view.project(b.axis*(1+b.height*l.cuts[i])))
                        let pixels = (bottom.y-top.y)*side.part/side.points
                        #expect(abs((cut.y-top.y)-pixels)<0.02)
                    }
                }
            }
        }
    }

    @Test func noInventedSegmentForAnEmptyOrNegativeDay() throws {
        var data = input("buffalo","cleveland",points:(36.5,0.5))
        for invalid: Any in [
            false, ["mode":"unexpected"], ["mode":"day","left":1,"right":3] as [String:Any],
            ["mode":"team","left":36.4,"right":104.6] as [String:Any],
            ["mode":"day","left":true,"right":0.5] as [String:Any],
            ["mode":"team","left":106.9] as [String:Any]
        ] {
            data["segment"] = invalid
            #expect(DuelRequest(data,cities:cities) == nil)
        }
        data["segment"] = ["mode":"day","left":0,"right":-0.2] as [String:Any]
        let pair = try #require(DuelRequest(data,cities:cities))
        let layout = DuelLayout(pair,cities:cities,size:phone)
        #expect(layout.cuts == V2(-1,-1))
        #expect(DuelSession.segment(cuts:layout.cuts,age:1,reduced:false,animated:true) == .zero)
        data["segment"] = ["mode":"day","left":36.5,"right":0] as [String:Any]
        let full = try #require(DuelRequest(data,cities:cities))
        #expect(DuelLayout(full,cities:cities,size:phone).cuts == V2(0,-1))
    }

    @Test func glassMovesSlowlyAndReduceMotionFreezesTheHighlight() {
        func light(_ age: Double, _ reduced: Bool = false) -> V4 {
            DuelSession.segment(cuts:V2(0.417,0.98),age:age,reduced:reduced,animated:true)
        }
        #expect(light(0).z == 0 && light(0.27).z == 1)
        #expect(light(1.2).w == 1 && light(2.4).w == -1)
        #expect(light(1.2) == light(3.6))
        #expect(abs(light(1.2).w-light(1.2+1/120).w) < 0.001)
        #expect(light(0,true) == V4(0.417,0.98,1,0))
        #expect(light(0,true) == light(1.2,true))
    }

    @Test func aPinchCannotSwitchTheScoresToTheOtherSideOfTheGuide() throws {
        // A 12% gap projects near the former 44 pt placement threshold.
        // The capsule must keep one relationship to the guide for all
        // magnifications and pitches in a given free rectangle.
        for values: (Float,Float) in [(100,88),(88,100),(19.4,14.4),(0.5,36.5)] {
            let request = try #require(DuelRequest(input("buffalo","cleveland",points:values,aid:"arc"),cities:cities))
            let words = DuelWords(request,cities:cities)
            let i = request.left.points < request.right.points ? 0 : 1
            var stayedAbove: Bool?
            for angle: Float in [6,13,30] {
                let l = DuelLayout(request,cities:cities,size:phone,elevation:angle*radians)
                for factor: Float in [0.85,0.98,1,1.04,1.09] {
                    var pose = l.camera
                    pose.distance /= factor
                    let view = pose.projection(phone)
                    let frame = DuelLabelFrame(words:words,view:view,window:l.window,bars:l.bars,arc:l.arc,alpha:1)
                    let score = frame.boxes(widths:[90,90,157,148])[2+i]
                    let summit = try #require(l.arc).summit
                    let end = try #require(view.project(l.bars[i].model.axis*(1+summit.w)))
                    let above = score.y+score.w < end.y
                    if let previous = stayedAbove { #expect(above == previous) }
                    stayedAbove = above
                }
            }
        }
    }

    @Test func validateTheWholeDuelBeforeAFlight() throws {
        let valid = input("honolulu","bangor")
        let pair = try #require(DuelRequest(valid,cities:cities))
        #expect(pair.left.id == 4 && pair.right.id == 5)
        #expect(pair.left.ring == .mine && pair.right.ring == .opponent)
        #expect(pair.left.metric == .snow && pair.right.metric == .rain)
        #expect(pair.animate && pair.aid == .plain)
        for other in [input("missing","bangor"),input("buffalo","buffalo"),
                      input("buffalo","bangor",points:(-1,9)),input("buffalo","bangor",points:(5,.nan)),
                      input("buffalo","bangor",elevation:.infinity),input("buffalo","bangor",aid:"both")] {
            #expect(DuelRequest(other,cities:cities) == nil)
        }
        for inset in [[1,2,3], [0,-1,0,0], [0,0,0,12000]] {
            var invalid = valid
            invalid["insets"] = inset
            #expect(DuelRequest(invalid,cities:cities) == nil)
        }
        var invalid = valid
        invalid["left"] = ["id":"buffalo","metric":"rain","points":true] as [String:Any]
        #expect(DuelRequest(invalid,cities:cities) == nil)
    }

    @Test func symmetricFootprintsWithTrueScreenRatiosAndRoomForBothRoofs() throws {
        for (i,j) in [(0,1),(2,3),(3,2),(4,5)] {
            for angle: Float in [6,13,24,30] {
                let source = input(cities[i].key,cities[j].key,points:(7.5,15),elevation:angle,aid:"arc")
                let request = try #require(DuelRequest(source,cities:cities))
                for size in [V2(320,568),V2(375,667),phone,V2(440,956),V2(834,1194)] {
                    let layout = DuelLayout(request,cities:cities,size:size)
                    let p = layout.camera.projection(size)
                    let l = layout.bars[0].model, r = layout.bars[1].model
                    let a = try #require(p.project(l.axis)), b = try #require(p.project(r.axis))
                    let u = try #require(p.project(l.tip)), v = try #require(p.project(r.tip))
                    let level = try #require(p.project(l.axis*(1+r.height)))
                    #expect(abs(length(l.axis-p.eye)-length(r.axis-p.eye)) < 0.00002)
                    #expect(abs(a.y-b.y) < 0.03 && abs(a.x+b.x-size.x) < 0.03)
                    #expect(abs(level.y-v.y) < 0.03 && abs(level.x+v.x-size.x) < 0.03)
                    #expect(a.x < b.x && b.x-a.x > 0.4*size.x)
                    #expect(level.x > 0.1*size.x && v.x < 0.9*size.x)
                    #expect(v.y > 210 && a.y < size.y-190)
                    #expect(abs(b.y-v.y-layout.height) < 0.03)
                    #expect(abs((a.y-u.y)-0.5*(b.y-v.y)) < 0.03)
                    let arc = try #require(layout.arc)
                    #expect(arc.summit.w == r.height && arc.extensionBase.w == l.height)
                    #expect(dot(p.up,layout.camera.normal) > 0.8)
                }
            }
        }
    }

    @Test func placeCountsAreDistinctFromWeeklyReadingsAndIndependentOfTheWinner() throws {
        var reference: DuelPose?
        for (a,b) in [(Float(36.5),Float(0.5)),(0.5,36.5),(0,0),(19.4,19.2),(15,15)] {
            var row = input("buffalo","cleveland",points:(a,b))
            row["insets"] = [14,210,36,190]
            let request = try #require(DuelRequest(row,cities:cities))
            let layout = DuelLayout(request,cities:cities,size:phone)
            let p = layout.camera.projection(phone)
            let left = layout.bars[0].model, right = layout.bars[1].model
            let l = try #require(p.project(left.axis)), r = try #require(p.project(right.axis))
            let u = try #require(p.project(left.tip)), v = try #require(p.project(right.tip))
            #expect(abs(l.x+r.x-(phone.x+14-36)) < 0.04)
            #expect(left.tick == 0 && right.tick == 0)
            #expect(layout.arc == nil)
            if a == b { #expect(abs(u.y-v.y) < 0.02) }
            if a == 0 { #expect(abs(l.y-u.y-3) < 0.02) }
            if min(a,b) == 0.5 { #expect(abs(min(l.y-u.y,r.y-v.y)-6) < 0.02) }
            if a > b { #expect(u.y < v.y) }
            if a < b { #expect(u.y > v.y) }
            if a > 0, let reference {
                #expect(reference.center == layout.camera.center)
                #expect(reference.distance == layout.camera.distance)
            } else if a > 0 { reference = layout.camera }
        }
    }

    @Test func twoWeatherCellsOnlyForTheWeatherStudy() throws {
        let pair = try #require(DuelRequest(input("seattle","orlando",aid:"weather"),cities:cities))
        let view = Projection(pose:CityBars.orbit,size:phone,tilt:true)
        let session = DuelSession(pair,cities:cities,from:view,bars:[],arc:nil,
                                  velocity:DuelVelocity(),reduced:false)
        let first = session.frame(at:0,cities:cities,base:view,list:[])
        #expect(first.weather == nil)
        let frame = session.frame(at:1.2,cities:cities,base:view,list:[])
        let air = try #require(frame.weather)
        let local = CityWeather(cities:cities,study:WeatherStudy())
        local.replace(Array(repeating:CityConditions(rain:1),count:cities.count))
        func render(_ t: Double, _ heat: ProcessInfo.ThermalState) {
            local.update(frame.bars,selected:nil,view:frame.pose.projection(phone),zoom:1.2,settled:true,
                         time:t,seconds:2,fixed:true,enabled:true,reduced:false,heat:heat,pressure:false,pair:air)
        }
        render(1.3,.nominal)
        #expect(local.cloudCount == 2 && local.drops > 0)
        #expect(local.cells.prefix(2).allSatisfy { $0.dropCount > 0 })
        render(1.4,.fair)
        #expect(local.cloudCount == 1 && local.focus == pair.leader.id)
        #expect(local.cells[0].dropCount > 0 && local.cells[1].dropCount == 0)
    }

    @Test func retargetCarriesOrientationZoomAndFramingVelocityWithoutRolling() throws {
        let view = Projection(pose:CityBars.orbit,size:phone,tilt:true,offset:V2(0,-0.13))
        let a = try #require(DuelRequest(input("seattle","orlando"),cities:cities))
        let b = try #require(DuelRequest(input("orlando","seattle",elevation:24),cities:cities))
        let start = DuelLayout(a,cities:cities,size:phone).camera
        let end = DuelLayout(b,cities:cities,size:phone).camera
        let first = DuelFlight(from:DuelPose(view),to:start,velocity:DuelVelocity(),returning:false)
        let t = first.duration*0.43
        let dt = 0.00025
        let mid = first.sample(t)
        let v = DuelVelocity(first.sample(t-dt),mid,dt:dt)
        let redirect = DuelFlight(from:mid,to:end,velocity:v,returning:false)
        let after = DuelVelocity(redirect.sample(0),redirect.sample(dt),dt:dt)
        #expect(length(v.angular-after.angular) < 0.04)
        #expect(abs(v.logDistance-after.logDistance) < 0.03)
        #expect(abs(v.elevation-after.elevation) < 0.02)
        #expect(length(v.center-after.center) < 0.01)
        let turn = DuelFlight(from:start,to:end,velocity:DuelVelocity(),returning:false)
        var previous = start
        for frame in 0...120 {
            let now = turn.sample(turn.duration*Double(frame)/120)
            let p = now.projection(phone)
            #expect(length(previous.right-now.right) < 0.06)
            #expect(abs(dot(now.normal,now.right)) < 1e-5)
            #expect(dot(p.up,now.normal) > 0.9 && length(p.eye) > 1)
            previous = now
        }
        #expect(length(previous.right-end.right) < 1e-5)
        let back = DuelFlight(from:end,to:start,velocity:DuelVelocity(),returning:true)
        #expect(abs(back.duration-0.7*turn.duration) < 0.0001)
    }

    @Test func arcDelayOneEventAndExactReturnToSavedSheet() throws {
        let row = try #require(DuelRequest(input("buffalo","cleveland",aid:"arc"),cities:cities))
        let p = Projection(pose:CityBars.orbit,size:phone,tilt:true,offset:V2(0.02,-0.15))
        let list = DuelLayout(try #require(DuelRequest(input("seattle","orlando"),cities:cities)),
                              cities:cities,size:phone).bars
        let focus = DuelSession(row,cities:cities,from:p,bars:list,arc:nil,velocity:DuelVelocity(),reduced:false)
        func frame(_ t: Double) -> DuelFrame { focus.frame(at:t,cities:cities,base:p,list:list) }
        _ = frame(0)
        let withdrawn = frame(0.185)
        #expect(withdrawn.bars.allSatisfy { $0.id < 2 })
        #expect(focus.takeEvent(cities:cities) == nil)
        var t = 0.19
        while !focus.settled && t < 1.2 { _ = frame(t); t += 1/120.0 }
        #expect(focus.takeEvent(cities:cities)?["state"] == "settled")
        #expect(focus.takeEvent(cities:cities) == nil)
        #expect(frame(t+0.03).arc?.style.x == 0)
        let half = try #require(frame(t+0.24).arc)
        #expect(half.style.x > 0 && half.style.x < 1)
        let settled = frame(t+0.45)
        #expect(settled.bars.map(\.id) == [0,1])
        #expect(settled.arc?.style.x == 1)
        let back = DuelSession(row,cities:cities,from:settled.pose.projection(phone),bars:settled.bars,
                               arc:settled.arc,velocity:DuelVelocity(),reduced:false,returningTo:(p,list))
        _ = back.frame(at:0,cities:cities,base:p,list:list)
        let done = back.frame(at:0.8,cities:cities,base:p,list:list)
        let recovered = done.pose.projection(phone)
        #expect(length(recovered.eye-p.eye) < 0.00001 && length(recovered.up-p.up) < 0.00001)
        #expect(length(recovered.center-p.center) < 0.0001)
        #expect(done.bars.map(\.id) == list.map(\.id))
        #expect(back.takeEvent(cities:cities)?["state"] == "cleared")
        #expect(back.takeEvent(cities:cities) == nil)
    }

    @Test func lowViewRubberBandsInTheBisectorAndCanPinchAway() throws {
        let request = try #require(DuelRequest(input("honolulu","bangor",elevation:6),cities:cities))
        let target = DuelLayout(request,cities:cities,size:phone)
        let p = target.camera.projection(phone)
        let session = DuelSession(request,cities:cities,from:p,bars:target.bars,arc:nil,
                                  velocity:DuelVelocity(),reduced:false,dots:0)
        func frame(_ t: Double) -> DuelFrame { session.frame(at:t,cities:cities,base:p,list:[]) }
        #expect(frame(0).dots == 0)
        _ = frame(1.2)
        var old = TouchSample(point:V2(200,610),span:0,time:1.2,count:1)
        var previous = target.camera.elevation
        for i in 1...30 {
            let t = 1.2+Double(i)/60
            let touch = TouchSample(point:V2(200,610-12*Float(i)),span:0,time:t,count:1)
            #expect(!session.input(touch,previous:old,cancelled:false))
            let pose = frame(t).pose
            #expect(pose.elevation < previous)
            #expect(pose.normal == target.camera.normal && pose.right == target.camera.right)
            let view = pose.projection(phone)
            #expect(target.bars.allSatisfy { view.project($0.model.axis) != nil })
            old = touch
            previous = pose.elevation
        }
        let lift = TouchSample(point:.zero,span:0,time:1.7,count:0)
        #expect(!session.input(lift,previous:old,cancelled:false))
        var end = previous
        for i in 1...180 { end = frame(1.7+Double(i)/60).pose.elevation }
        #expect(abs(end-target.camera.elevation) < 0.0001 && end > previous)
        let wide = TouchSample(point:V2(202,400),span:150,time:5,count:2)
        let small = TouchSample(point:V2(202,400),span:110,time:5.1,count:2)
        let close = TouchSample(point:V2(202,400),span:85,time:5.2,count:2)
        #expect(!session.input(wide,previous:nil,cancelled:false))
        #expect(!session.input(small,previous:wide,cancelled:false))
        #expect(session.input(close,previous:small,cancelled:false))
    }

    @Test func reduceMotionDissolvesTwoStationaryPictures() throws {
        let row = try #require(DuelRequest(input("seattle","orlando"),cities:cities))
        let p = Projection(pose:CityBars.orbit,size:phone,tilt:true)
        let focus = DuelSession(row,cities:cities,from:p,bars:[],arc:nil,
                                velocity:DuelVelocity(),reduced:true,dots:0)
        let start = focus.frame(at:0,cities:cities,base:p,list:[])
        guard case .save = start.dissolve else { Issue.record("missing snapshot"); return }
        #expect(start.dots == 0 && start.bars.isEmpty)
        let half = focus.frame(at:0.11,cities:cities,base:p,list:[])
        guard case .blend(let opacity) = half.dissolve else { Issue.record("no dissolve"); return }
        #expect(abs(opacity-0.5) < 0.001)
        let end = focus.frame(at:0.23,cities:cities,base:p,list:[])
        #expect(half.pose.normal == end.pose.normal && half.pose.distance == end.pose.distance)
        #expect(focus.settled && !focus.animating)
    }

    @Test func defaultAltitudeArcSoftensAtTheCrownAndFadesNearATie() throws {
        func layout(_ i: Int, _ j: Int, _ a: Float, _ b: Float) throws -> DuelLayout {
            var raw = input(cities[i].key,cities[j].key,points:(a,b))
            raw.removeValue(forKey:"aid")
            raw.removeValue(forKey:"elevation")
            let request = try #require(DuelRequest(raw,cities:cities))
            #expect(request.aid == .arc)
            #expect(abs(request.elevation/radians-13) < 1e-4)
            return DuelLayout(request,cities:cities,size:phone)
        }
        let equal = try layout(0,1,12,12)
        let zero = try layout(0,1,0,0)
        let sliver = try layout(0,1,12,11.95)
        #expect(equal.arc == nil && zero.arc == nil && sliver.arc == nil)
        let barely = try #require(try layout(0,1,19.4,19.2).arc)
        let close = try #require(try layout(0,1,19.4,18.8).arc)
        let usual = try #require(try layout(0,1,36.5,0.5).arc)
        #expect(barely.style.z > 0 && barely.style.z < 0.04)
        #expect(close.style.z > barely.style.z && close.style.z < usual.style.z)
        #expect(usual.style.z == 1 && usual.style.w == 0)
        let wide = try layout(4,5,2.8,24.4)
        let line = try #require(wide.arc)
        #expect(line.style.w > 0.99 && line.style.z == 1)
        let m = V3(line.summit.x,line.summit.y,line.summit.z)
        let tangent = V3(line.tangent.x,line.tangent.y,line.tangent.z)
        let leader = wide.bars[1].model
        #expect(length(cos(line.tangent.w)*m-sin(line.tangent.w)*tangent-leader.axis) < 1e-5)
        #expect(leader.height == line.summit.w)
        #expect(line.extensionBase == wide.bars[0].model.axisHeight)
    }
}

struct NativeControlTests {
    @MainActor @Test func menuSupportsBothDirectionsAndUpdatesWithOnePayload() throws {
        let initial: [[String: Any]] = [
            ["id": "4", "title": "Week 4", "subtitle": "Now", "checked": true],
            ["id": "3", "title": "Week 3", "subtitle": "Won 51–43", "checked": false],
            ["id": "2", "title": "Week 2", "subtitle": NSNull(), "checked": false],
        ]
        let button = UIButton(type: .custom)
        var selected: [String] = []
        let first = try #require(PullDownItems(["label": "Choose a week", "items": initial]))
        button.overrideUserInterfaceStyle = .light
        first.apply(to: button) { selected.append($0) }
        #expect(button.overrideUserInterfaceStyle == .dark)
        #expect(button.accessibilityLabel == "Choose a week")
        #expect(button.accessibilityValue == "Week 4")
        let actions = try #require(button.menu?.children as? [UIAction])
        #expect(actions.map(\.title) == ["Week 4", "Week 3", "Week 2"])
        #expect(actions.map(\.state) == [.on, .off, .off])
        #expect((actions[1] as UIMenuElement).subtitle == "Won 51–43")
        #expect((actions[2] as UIMenuElement).subtitle == nil)
        let target = UIButton(type: .custom)
        target.addAction(actions[1], for: .touchUpInside)
        target.sendActions(for: .touchUpInside)
        #expect(selected == ["3"])
        var next = initial
        next[0]["checked"] = false
        next[1]["checked"] = true
        let replacement = try #require(PullDownItems(next))
        replacement.apply(to: button) { selected.append($0) }
        #expect(button.accessibilityLabel == "Choose a week")
        #expect(button.accessibilityValue == "Week 3")
        let update = try #require(button.menu?.children as? [UIAction])
        #expect(update.map(\.state) == [.off, .on, .off])
        #expect(selected == ["3"])
        let empty = try #require(PullDownItems([]))
        empty.apply(to: button) { _ in }
        #expect(!button.isEnabled && button.menu == nil)
        #expect(PullDownItems([initial[0], initial[0]]) == nil)
        #expect(PullDownItems([["id": "4", "title": "Week 4", "checked": 1] as [String: Any]]) == nil)
    }

    @MainActor @Test func sharePreservesPNGAndClipsTheSourceAnchor() throws {
        let canvas = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 24))
        let data = canvas.pngData { context in
            UIColor.cyan.setFill()
            context.fill(CGRect(x: 1, y: 1, width: 16, height: 16))
        }
        let bytes = FlutterStandardTypedData(bytes: data)
        let card = try #require(ResultCard(["text": "Week 4", "png": bytes, "sourceRect": [370, 20, 44, 44]]))
        #expect(card.items.count == 2)
        let shared = try #require(card.items.first as? ResultImage)
        #expect(shared.image === card.image && shared.caption == card.text)
        #expect(card.items.last as? String == "Week 4")
        let image = try #require(card.image?.cgImage)
        #expect(image.width * 24 == image.height * 40)
        let bounds = CGRect(x: 0, y: 0, width: 402, height: 874)
        #expect(card.anchor(in: bounds) == CGRect(x: 370, y: 20, width: 32, height: 44))
        let text = try #require(ResultCard(["text": "Score"]))
        #expect(text.image == nil && text.items.count == 1)
        #expect(text.anchor(in: bounds) == CGRect(x: 200.5, y: 436.5, width: 1, height: 1))
        let offscreen = try #require(ResultCard(["text": "Score", "sourceRect": [600, 0, 32, 32]]))
        #expect(offscreen.anchor(in: bounds) == text.anchor(in: bounds))
        #expect(ResultCard(["text": "   "]) == nil)
        #expect(ResultCard(["text": "OK", "sourceRect": [0, 1, 2]]) == nil)
        #expect(ResultCard(["text": "OK", "sourceRect": [0.0, Double.nan, 1, 2]]) == nil)
        #expect(ResultCard(["text": "OK", "png": FlutterStandardTypedData(bytes: Data([1, 2, 3]))]) == nil)
    }
}

struct SatelliteTests {
    func scene(_ pose: Pose, daylight: Bool = true, width: Float = 1179) -> MapPyramid {
        let p = Projection(pose: pose,size: V2(width,width*2.165),tilt: true)
        return MapPyramid(view: p,sun: daylight ? pose.normal : -pose.normal,night: true,zoom: pose.zoom)
    }

    @Test func mercatorAndTileMatrixMatchGIBS() {
        let uv = MapTile.mercator(Pose(37.78,-122.4).normal)
        let coast = MapTile(.color,11,uv: uv)
        #expect(coast.x == 327 && coast.y == 791)
        #expect(coast.url.host == "tiles.maps.eox.at")
        #expect(coast.url.path == "/wmts/1.0.0/s2cloudless_3857/default/g/11/791/327.jpg")
        #expect(coast.name.hasPrefix("s2-2016-"))
        #expect(MapTile(.terrain,10,uv: uv).url.host == "gibs.earthdata.nasa.gov")
        #expect(coast.metres > 60 && coast.metres < 61)
        #expect(coast.parent == MapTile(.color,10,uv: uv))
        #expect(MapTile(.color,7,uv: uv).url.path.contains("BlueMarble_NextGeneration"))
        #expect(MapTile(.lights,8,uv: uv).url.path.hasSuffix("/2016-01-01/GoogleMapsCompatible_Level8/8/98/40.png"))
        let left = MapTile(.terrain,9,0,60)
        #expect(left.neighbor(-1,0).x == 511)
        let distant = left.neighbor(16,0)
        #expect(left.address == distant.address && left.tag != distant.tag)
    }

    @Test func levelFollowsProjectedPixelSizeAndNight() {
        let pose = Pose(37.78,-122.4,100)
        let view = scene(pose)
        let uv = MapTile.mercator(pose.normal)
        let high = MapTile(.color,11,uv: uv)
        let plan = view.plan()
        #expect(plan.contains(high))
        #expect(plan.contains(high.parent))
        #expect(plan.contains(high.parent.parent))
        #expect(plan.contains(MapTile(.terrain,10,uv: uv)))
        #expect(!plan.contains(where: { $0.layer == .lights }))
        #expect(scene(pose,daylight: false).plan().contains(MapTile(.lights,8,uv: uv)))
        #expect(scene(Pose(0,80,1.3)).plan().isEmpty)
        #expect(!scene(Pose(37.78,-122.4,25)).plan().contains(high))
        let low = scene(pose,width: 1179/2)
        #expect(abs(view.level(pose.normal,depth: view.view.distance)
                   - low.level(pose.normal,depth: low.view.distance)-1) < 0.0001)
    }

    @Test func quadtreeWrapsWithoutAmbiguousAddresses() {
        for lat: Float in [-85,-63,0,41,84] {
            for zoom: Float in [4,8,30,100,151] {
                let pages = scene(Pose(lat,179.99,zoom),daylight: false).plan()
                #expect(pages.count <= MapPyramid.workingSet)
                #expect(Set(pages.map(\.address)).count == pages.count)
                #expect(pages.allSatisfy { tile in
                    tile.address >= 0 && tile.address < MapTile.tableLength &&
                    tile.y >= 0 && tile.y < 1 << tile.z && tile.x >= 0 && tile.x < 1 << tile.z &&
                    (tile.layer != .lights || tile.z <= 8)
                })
                #expect(pages.contains { $0.x == 0 })
                #expect(pages.contains { $0.x == (1 << $0.z)-1 })
            }
        }
    }

    @Test func cacheTouchesReopensAndBoundsCompressedBytes() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let cache = MapCache(root: path,limit: 100)
        let a = MapTile(.color,6,10,10), b = MapTile(.terrain,6,10,10), c = a.neighbor(1,0)
        let data = Data(repeating: 73,count: 40)
        cache.put(data,for: a)
        cache.put(data,for: b)
        #expect(cache.get(a) == data)
        cache.put(data,for: c)
        #expect(cache.bytes == 80)
        #expect(cache.get(b) == nil)
        cache.put(Data(repeating: 1,count: 110),for: c)
        let reopened = MapCache(root: path,limit: 100)
        #expect(reopened.get(a) == data)
        #expect(reopened.get(c) == data)
        reopened.discard(c)
        #expect(reopened.bytes == 40)
        #expect(throws: EarthError.self) { _ = try MapPixels.decode(data,tile: a) }
    }

    @Test func terrainSobelOrientationAndWater() {
        #expect(MapPixels.height(0) == 0 && MapPixels.height(50) == 248)
        #expect(MapPixels.height(101) == 763 && MapPixels.height(249) == 7350.5)
        let n = MapTile.side
        var height = [UInt8](repeating: 20,count: n*n)
        var rgb = [UInt8](repeating: 0,count: n*n*4)
        for y in 0..<n {
            for x in 0..<n { height[y*n+x] = UInt8(min(49,x+y)) }
        }
        MapPixels.normals(height,metres: 100,into: &rgb)
        let i = (10*n+10)*4
        #expect(rgb[2] == 255)
        #expect(rgb[i] < 128 && rgb[i+1] > 128 && rgb[i+2] == 0 && rgb[i+3] == 255)
    }
}

struct WelcomeMoodTests {
    @Test func interruptedFadesKeepTheirWeightsAndDoNotRestartTheStorm() throws {
        var mood = WelcomeMood()
        #expect(MemoryLayout<WelcomeMood.Frame>.stride == 32)
        #expect(mood.sample(at: 10,reduced: false) == nil)
        _ = mood.select("snow",at: 10,reduced: false,hasRoster: false)
        #expect(mood.sample(at: 10.2,reduced: false)?.weights == V4(0.5,0,0,0))
        _ = mood.select("rain",at: 10.2,reduced: false,hasRoster: false)
        #expect(mood.sample(at: 10.2,reduced: false)?.weights == V4(0.5,0,0,0))
        #expect(mood.sample(at: 10.4,reduced: false)?.weights == V4(0.25,0.5,0,0))
        _ = mood.select("rain",at: 10.4,reduced: false,hasRoster: false)
        #expect(mood.sample(at: 10.65,reduced: false)?.timing.y == 1)
        #expect(mood.sample(at: 11.2,reduced: false)?.timing.y == 0)
        _ = mood.select(nil,at: 12,reduced: false,hasRoster: false)
        #expect(mood.sample(at: 12.2,reduced: false)?.weights == V4(0,0.5,0,0))
        #expect(mood.sample(at: 12.4,reduced: false) == nil)
        #expect(!mood.visible)
    }

    @Test func reduceMotionShowsOneStablePoseForEachWeatherCue() {
        var mood = WelcomeMood()
        for (index, name) in ["snow","rain","heat","cold"].enumerated() {
            _ = mood.select(name,at: 1,reduced: true,hasRoster: false)
            let first = mood.sample(at: 1,reduced: true)
            #expect(first?.weights[index] == 1)
            #expect(mood.sample(at: 58,reduced: true) == first)
        }
        _ = mood.select(NSNull(),at: 60,reduced: true,hasRoster: false)
        #expect(mood.sample(at: 60,reduced: true) == nil)
    }

    @MainActor @Test func channelProtectsTheLeagueAndUsesTheWelcomeClockOnlyOnStage() throws {
        let display = DisplayLoop()
        let city = try #require(CityPoint(["name":"Seattle","id":"seattle","latitude":47,"longitude":-122]))
        let scene = GlobeScene(cities:[city],display:display,layer:CAMetalLayer(),look:Look(),
                               pacing:FramePacing(heat:.nominal,lowPower:false))
        scene.resize(V2(402,874),pixels:CGSize(width:1206,height:2622),maximum:120,visible:true)
        func error(_ method: String,_ value: Any?) -> String? {
            var code: String? = "no reply"
            scene.command(FlutterMethodCall(methodName:method,arguments:value)) { reply in
                code = (reply as? FlutterError)?.code
            }
            return code
        }
        #expect(error("attach",[:]) == nil)
        #expect(error("setBarValues",["cities":[]]) == nil)
        #expect(error("mood","heat") == nil)
        #expect(display.rate == 60 && scene.mood.visible)
        #expect(error("mood","fog") == "mood")
        #expect(error("mood",["snow"]) == "mood")
        #expect(error("setBarValues",["cities":[["id":"bad"]]]) == "bar_values")
        #expect(scene.mood.visible)
        let cityRow: [String:Any] = ["id":"seattle","readings":["rain":NSNull()]]
        #expect(error("setBarValues",["cities":[cityRow]]) == nil)
        #expect(!scene.mood.visible && display.rate == 120)
        #expect(error("mood","cold") == nil)
        #expect(!scene.mood.visible)
        #expect(error("mood",nil) == nil)
    }

    // Exercise HDR blending and the particle pipeline on the real
    // bundled maps. Read only initialized rows of a 256-byte aligned image.
    @MainActor @Test func welcomeCoversThePlanetAndClearsToIdenticalMetalPixels() async throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try GlobeRenderer(device:gpu,assets:.bundled,display:DisplayLoop())
        let layer = CAMetalLayer()
        layer.device = gpu
        layer.pixelFormat = GlobeRenderer.outputFormat
        layer.framebufferOnly = false
        layer.drawableSize = CGSize(width:256,height:512)
        let pose = Pose(25,-73)
        let view = Projection(pose:pose,size:V2(128,256),tilt:false)
        let local = CityWeather(cities:[],study:WeatherStudy())
        var look = Look()
        look.mode = "offline"
        look.flags = ["atmosphere","clouds","night","stars","tone","bloom"]
        func render(_ weather: WelcomeMood.Frame?) async throws -> Data {
            let sample = FrameSample(tick:1,phase:"welcome",target:60,input:nil)
            let probe = FrameProbe(now:0,home:pose,manual:false,mode:"sustained")
            probe.captured(.before)
            renderer.draw(to:layer,drawable:nil,rate:60,look:look,quality:AdaptiveQuality(.efficient),
                          view:view,pose:pose,now:Date(timeIntervalSince1970:0),seconds:1,
                          markers:[],bars:[],arc:nil,labels:nil,segment:.zero,comparison:0,
                          dissolve:.none,local:local,sample:sample,probe:probe,shared:true,viewport:1,
                          welcome:weather)
            try #require(sample.submitted != nil)
            for _ in 0..<200 where sample.photo == nil {
                try await Task.sleep(nanoseconds:10_000_000)
            }
            let image = try #require(sample.photo?.image())
            let data = try #require(image.dataProvider?.data)
            return data as Data
        }
        let before = try await render(nil)
        var mood = WelcomeMood()
        var outcomes = Set<Data>()
        for name in ["snow","rain","heat","cold"] {
            _ = mood.select(name,at:0,reduced:true,hasRoster:false)
            let shot = try await render(mood.sample(at:1,reduced:true))
            #expect(shot.prefix(96*1024) == before.prefix(96*1024))
            #expect(shot != before)
            outcomes.insert(shot)
        }
        #expect(outcomes.count == 4)
        _ = mood.select(nil,at:1,reduced:false,hasRoster:false)
        let after = try await render(mood.sample(at:1.5,reduced:false))
        #expect(before == after)
    }
}

struct CityWeatherTests {
    private let cities = [
        CityPoint(["name":"One","latitude":37,"longitude":-90])!,
        CityPoint(["name":"Two","latitude":37.3,"longitude":-89])!,
    ]

    private func scene(_ reports: [CityConditions]) -> CityWeather {
        let air = CityWeather(cities: cities,study: WeatherStudy())
        air.replace(reports)
        return air
    }

    private func frame(_ air: CityWeather, _ t: Double, selected: Int? = 0, zoom: Float = 12,
                       settled: Bool = true, fixed: Bool = false, enabled: Bool = true,
                       reduced: Bool = false, heat: ProcessInfo.ThermalState = .nominal) {
        let view = Projection(pose: Pose(37,-90,zoom),size: V2(402,874),tilt: true)
        let bars = cities.enumerated().map { i, city in
            CityBar(id: i,model: BarInstance(axisHeight: V4(city.target.normal,0.02),
                eastWidth: V4(0,0,1,0.003),pigmentGlow: V4.zero,reference: V4(0.02,0,1,0)))
        }
        air.update(bars,selected: selected,view: view,zoom: zoom,settled: settled,time: t,
                   seconds: Float(t),fixed: fixed,enabled: enabled,reduced: reduced,heat: heat,pressure: false)
    }

    @Test func studyIsExplicitAndPairsEveryDrawingWithControls() {
        #expect(MemoryLayout<WeatherInstance>.stride == 64)
        #expect(!WeatherStudy().isFixture)
        #expect(WeatherStudy(["GLOBE_LOCAL_VARIANT":"A"]).variant == .B)
        #expect(WeatherStudy(["GLOBE_MODE":"capture","GLOBE_LOCAL_STUDY":"film"]).film)
        #expect(!WeatherStudy(["GLOBE_LOCAL_STUDY":"film"]).film)
        for chunk in 0..<16 {
            let order = (0..<6).map { WeatherStudy.comparison(chunk*6+$0)?.label ?? "-" }
            #expect(order == Array(order.reversed()))
            #expect(order[0] == "-")
            #expect(Set(order.prefix(3)) == ["-","A","B"])
        }
        let views = (0..<18).map { WeatherComparison(second: $0) }
        #expect(Set(views.map(\.phase)).count == 9)
        #expect(views.filter(\.night).count == 9)
    }

    @Test func missingReportsAndSwitchNeverInventAnEvent() {
        let air = scene([])
        frame(air,2,fixed: true)
        #expect(!air.hasWeather && !air.needsMotion && air.focus == nil)
        air.replace([CityConditions(rain: 0.65)])
        frame(air,3,fixed: true)
        #expect(air.rendered == 1 && air.cells[0].levels.x == 0.65 && !air.cells[1].active)
        let moderate = air.drops
        air.replace([CityConditions(rain: 1)])
        frame(air,3.1,fixed: true)
        #expect(air.drops > moderate && air.drops == 900)
        frame(air,3.2,fixed: true,enabled: false)
        #expect(air.drops == 0 && !air.hasWeather && air.flash == .zero)
        air.replace([])
        frame(air,4,fixed: true)
        #expect(!air.hasWeather)
    }

    @Test func orbitToApproachOnlyAddsParticlesToTheFocusedColumn() {
        let air = scene([CityConditions(snow: 1),CityConditions(rain: 1)])
        frame(air,1,selected: nil,zoom: 1,fixed: true)
        #expect(air.rendered == 2 && air.focus == nil && air.drops == 0)
        var previous: Float = 0
        for i in 0...120 {
            frame(air,1.2,zoom: 1+Float(i)/30,fixed: true)
            let weight = air.cells[0].clock.w
            #expect(weight >= previous && weight-previous < 0.02)
            #expect(air.cells[1].dropCount == 0)
            previous = weight
        }
        frame(air,2,selected: nil,zoom: 8,fixed: true)
        #expect(air.focus == 0 && air.drops == 520)
        frame(air,2.1,selected: 1,zoom: 8,fixed: true)
        #expect(air.focus == 1 && air.cells[0].dropCount == 0 && air.drops == 900)
        #expect(distance(CityConditions.wind(from: 270,knots: 10), V2(5.14444,0)) < 0.0001)
    }

    @Test func onlyNearbyWeatherGetsLightTilesAndAnInterruptionDoesNotReuseItsNeighbors() {
        let air = scene([CityConditions(snow: 1),CityConditions(rain: 1)])
        frame(air,0,zoom: 1,fixed: true)
        #expect(air.cloudCount == 0 && air.cloudIndices == SIMD4(repeating: -1))
        for i in 1...140 { frame(air,Double(i)/120) }
        #expect(air.cloudCount == 1 && air.cloudIndices == SIMD4(0,-1,-1,-1))
        for i in 141...173 { frame(air,Double(i)/120,selected: 1) }
        #expect(air.cloudCount == 2 && air.cloudIndices == SIMD4(1,0,-1,-1))
        for i in 174...300 { frame(air,Double(i)/120,selected: 1) }
        #expect(air.cloudCount == 1 && air.cloudIndices == SIMD4(1,-1,-1,-1))
        frame(air,3,selected: 1,fixed: true,enabled: false)
        #expect(air.cloudCount == 0 && air.cloudIndices == SIMD4(repeating: -1))
    }

    @Test func interruptionStartsAtThePreviousSnowHeightAndWaitsForSettlement() {
        let air = scene([CityConditions(snow: 1),CityConditions(rain: 1)])
        for f in 0...80 { frame(air,Double(f)/120,settled: false) }
        #expect(air.drops == 0 && air.cells[0].flow.z == 0)
        for f in 81...222 { frame(air,Double(f)/120) }
        let cap = air.cells[0].flow.z
        #expect(cap > 0.5 && cap < 1)
        frame(air,223.0/120,selected: 1,settled: false)
        let falling = air.cells[0].flow.z
        #expect(falling < cap && cap-falling < 0.1 && air.cells[1].dropCount == 0)
        for f in 224...360 { frame(air,Double(f)/120,selected: 1) }
        #expect(air.cells[0].flow.z == 0 && air.cells[0].dropCount == 0)
        #expect(air.cells[1].dropCount == 900)
    }

    @Test func liveWeatherFollowsMeasuredCellsAndExpiresIndependently() {
        let air = scene([])
        let input = CityWeatherSources(cities: cities)
        let t = 1_798_540_000.0
        let row: [String:Any] = ["observed":t,"rain":1,"snow":0,"thunder":false,
                                 "from":270,"knots":10]
        input.stations([row,NSNull()])
        input.wind([V2(0,10),V2(0,5)],validTime: t)
        input.lightning([false,true],observed: t)
        input.refresh(air,at: t,useWind: false)
        frame(air,1.2,fixed: true)
        #expect(air.rendered == 2 && air.cells[0].levels.x == 0.34)
        #expect(air.cells[0].flow.x > 0.3 && abs(air.cells[0].flow.y) < 0.0001)
        #expect(air.cells[1].levels.z == 1 && air.cells[1].dropCount == 0)
        #expect(air.cells[1].style.y == 0 && air.cells[1].style.z == 0)
        input.refresh(air,at: t+1,useWind: true)
        frame(air,1.3,fixed: true)
        #expect(air.cells[0].flow.x == 0 && air.cells[0].flow.y > 0.5)
        input.refresh(air,at: t+1800,useWind: true)
        frame(air,2,fixed: true)
        #expect(air.rendered == 1 && !air.cells[1].active)
        input.refresh(air,at: t+5400,useWind: true)
        frame(air,3,fixed: true)
        #expect(!air.hasWeather)
        input.lightning([true,true],observed: nil)
        input.refresh(air,at: t+5410,useWind: true)
        frame(air,4,fixed: true)
        #expect(!air.hasWeather)
    }

    @Test func weekWeatherIsIndependentOfTheLatestStationRefresh() {
        let air = scene([])
        let input = CityWeatherSources(cities: cities)
        let t = 1_798_540_000.0
        let row: [String:Any] = ["observed":t,"rain":2,"snow":0,"thunder":false,
                                 "from":270,"knots":10]
        input.week = [CityConditions(),CityConditions(snow: 0.8)]
        input.stations([row,row])
        input.lightning([true,true], observed: t)
        input.refresh(air,at: t,useWind: false)
        frame(air,1,fixed: true)
        #expect(!air.cells[0].active && air.cells[1].levels.y == 0.8)
        #expect(air.cells[1].levels.x == 0 && air.cells[1].levels.z == 0)
        input.week = [nil,CityConditions()]
        input.refresh(air,at: t+1,useWind: false)
        frame(air,2,fixed: true)
        #expect(air.cells[0].levels.x == 0.67 && air.cells[0].levels.z == 1)
        #expect(!air.cells[1].active)
    }

    @Test func nearLightningAndForecastUseTheCorrectGeographicCell() {
        let cells = [cities[0].target.normal]
        #expect(CityWeatherSources.nearbyLightning(cells,cities: cities) == [true,false])
        #expect(CityWeatherSources.nearbyLightning([],cities: cities) == [false,false])
        var grid = [Int16](repeating: 0,count: 360*181*2)
        let center = 2*(53*360 + 270)
        grid[center] = 256
        grid[center+1] = -512
        grid[center+2] = 2560
        grid[center+3] = -1024
        let vectors = grid.withUnsafeBytes { CityWeatherSources.winds(Data($0),cities: cities) }
        #expect(simd_distance(vectors[0],V2(1,-2)) < 0.001)
        #expect(simd_distance(vectors[1],V2(7,-2.8)) < 0.001)
        #expect(CityWeatherSources.winds(Data([1,2]),cities: cities).isEmpty)
    }

    @Test func archivedThunderIsExplicitAndNeverFillsAnEmptyFeed() {
        let city = CityPoint(["name":"New Orleans","latitude":37,"longitude":-90])!
        let air = CityWeather(cities: [city],study: WeatherStudy())
        let input = CityWeatherSources(cities: [city])
        for show in [false,true,false] {
            input.replay = show
            input.refresh(air,at: 1_798_540_000,useWind: false)
            frame(air,1.2,fixed: true)
            #expect(air.hasWeather == show)
            #expect((air.flash.w == 1) == show)
        }
    }

    @Test func aMovingSheetOrFlightKeepsCurtainsButRetiresAllCloseWork() {
        let air = scene([CityConditions(rain: 1,thunder: 1),CityConditions(snow: 1)])
        for i in 0...145 { frame(air,Double(i)/120) }
        #expect(air.cloudCount == 1 && air.drops == 900 && air.flash.w > 0)
        var last = air.cells[0].clock.w
        for i in 146...231 {
            frame(air,Double(i)/120,settled: false)
            #expect(air.rendered == 2 && air.hasWeather && !air.feedback)
            let value = air.cells[0].clock.w
            #expect(value <= last && last-value < 0.10)
            last = value
            if i >= 163 {
                #expect(air.cloudCount == 0 && air.drops == 0 && !air.needsMotion)
                #expect(air.cells[0].levels.w == 0 && air.flash.w == 0)
            }
        }
        for i in 232...340 {
            frame(air,Double(i)/120)
            #expect(!air.feedback && air.flash.w == 0)
        }
        #expect(air.cloudCount == 1 && air.drops == 900)
        // A new motion edge before the previous fade finishes must
        // never resurrect the first cloud at full opacity.
        for i in 341...377 {
            let rest = i >= 349 && i <= 354
            let weight = air.cells[0].levels.w
            frame(air,Double(i)/120,settled: rest)
            #expect(abs(air.cells[0].levels.w-weight) < 0.1)
        }
        #expect(air.drops == 0 && air.cloudCount == 0)
    }

    @Test func singleImpactDelayedThunderAndCancellation() {
        let air = scene([CityConditions(rain: 1,thunder: 1)])
        var peaks = [Double](), requests = [Double]()
        var previous: Float = 0
        for f in 0...400 {
            let t = Double(f)/120
            frame(air,t)
            if air.flash.w > 0.95 { peaks.append(t) }
            if air.feedback { requests.append(t) }
            if previous > 0 { #expect(air.flash.w < previous) }
            previous = air.flash.w
        }
        #expect(peaks.count == 1 && requests.count == 1)
        if let a = peaks.first, let b = requests.first { #expect(abs(b-a-0.245) < 0.009) }
        let cut = scene([CityConditions(thunder: 1)])
        for f in 0...145 { frame(cut,Double(f)/120) }
        #expect(cut.flash.w > 0.4)
        frame(cut,146.0/120,selected: 1)
        #expect(cut.flash.w > 0)
        for f in 147...288 {
            frame(cut,Double(f)/120,selected: 1)
            #expect(!cut.feedback)
        }
    }

    @Test func reduceMotionFreezesWeatherAndPressureShedsParticlesFirst() {
        let air = scene([CityConditions(rain: 1,thunder: 1)])
        frame(air,1.2,fixed: true,reduced: true)
        #expect(air.hasWeather && air.drops == 0 && air.cells[0].clock == .zero)
        #expect(!air.feedback && !air.needsMotion)
        for f in 0...600 { frame(air,2+Double(f)/120,heat: .fair) }
        #expect(air.hasWeather && air.drops > 0 && air.drops <= 316)
        for f in 601...810 { frame(air,2+Double(f)/120,heat: .fair) }
        #expect(air.hasWeather && air.drops == 0 && air.cells[0].levels.w == 0)
        #expect(!air.needsMotion && air.flash == .zero)
        for f in 811...2000 { frame(air,2+Double(f)/120) }
        #expect(air.drops == 900)
    }
}

struct CastTests {
    @Test func rejectInvalidCastContainers() {
        for count in [0, 16, 27, 28, 2048] {
            #expect(throws: CastMesh.Failure.self) { try CastMesh(glb: Data(repeating: 255,count: count)) }
        }
        // A valid magic number cannot authorize reading past the JSON chunk.
        let header: [UInt32] = [0x46546c67,2,28,.max,0x4e4f534a,0,0x004e4942]
        #expect(throws: CastMesh.Failure.self) {
            try CastMesh(glb: header.withUnsafeBytes { Data($0) })
        }
        #expect(MemoryLayout<CastFrame>.stride == 144)
        #expect(CastMesh.stride == 48)
    }

    @Test func deformationKeepsPivotAndWaveRepeats() {
        let point = V3(-0.2,1.12,0.52)
        let joint = CastTransform(shift: V3(0.05,0.08,0),turn: V3(0.1,0.45,1.2),size: V3(0.72,1.24,1))
        let moved = joint.matrix(at: point)*V4(point,1)
        #expect(simd_distance(moved,V4(point+joint.shift,1)) < 1e-5)
        for step in 0...8 {
            let t = Float(step)/4
            let pose = CastPose.wave(t)
            let end = CastPose.wave(t+2)
            for (name,rig) in pose.joints {
                #expect(simd_distance(rig.turn,end[name].turn) < 0.00001)
                #expect(simd_distance(rig.shift,end[name].shift) < 0.00001)
            }
        }
    }

    @Test func projectedFeetMatchRequestedAnchorWhenDisplayScaleChanges() throws {
        let demo = Projection(pose: Pose(29,-88,1),size: V2(402,874),tilt: true)
        for scale: Float in [1,2,3] {
            let view = demo.scaled(to: demo.size*scale)
            let anchor = V2(197,258)*scale
            let pose = CastPlacement(in: view,anchor: anchor,height: 182*scale)
            let foot = try #require(view.project(pose.focus))
            #expect(simd_distance(foot,anchor) < 0.004)
            #expect(abs(simd_length(pose.focus)-1) < 0.00001)
            #expect(simd_distance(pose.model*V4(0,0,0,1),V4(pose.focus,1)) < 1e-5)
        }
    }
}

struct CastAnimationTests {
    @Test func allPosesUseFiniteContinuousTransformsAndValidFacialWeights() {
        var bad = Set<String>()
        for clip in CastClip.allCases {
            var last: V3?
            for step in 0...240 {
                let p = CastPose.sample(clip,at: Float(step)/120)
                let face = p.expression
                if face.x < 0 || face.y < 0 || face.x+face.y > 1.00001 ||
                    face.z < 0 || face.z > 1 || face.w < 0 || face.w > 1 {
                    bad.insert(clip.rawValue)
                }
                for transform in p.joints.values {
                    let point = transform.matrix(at: .zero)*V4(1,1,1,1)
                    if !simd_length(point).isFinite { bad.insert(clip.rawValue) }
                }
                let wrist = p["handR"].shift
                if let last, simd_distance(last,wrist)>0.09 { bad.insert(clip.rawValue) }
                last = wrist
            }
        }
        #expect(bad.isEmpty)
    }

    @Test func interruptionKeepsCurrentPalmAndPartiallyVisibleProp() {
        var actions = CastAnimator(.wave,at: 0)
        actions.play(.heat,at: 0.6,reduced: false)
        let before = actions.pose(at: 0.723,reduced: false)
        #expect(before["fan"].size.x > 0.1 && before["fan"].size.x < 0.9)
        actions.play(.wait,at: 0.723,reduced: false)
        let after = actions.pose(at: 0.723,reduced: false)
        for joint in ["handL","handR","band","fan","armR5"] {
            #expect(before[joint].shift == after[joint].shift)
            #expect(before[joint].size == after[joint].size)
            #expect(before[joint].rotation.vector == after[joint].rotation.vector)
        }
        #expect(after.expression == before.expression)
        #expect(actions.pose(at: 1,reduced: false)["fan"].size == .zero)
    }

    @Test func paperEntranceAndCelebrationAreOneShot() {
        var player = CastAnimator(.welcome,at: 0)
        #expect(player.pose(at: 0.3,reduced: false).rise == 40)
        #expect(player.pose(at: 0.62,reduced: false).rise < 0.001)
        #expect(player.pose(at: 0.71,reduced: false).rise > 4.9)
        #expect(player.pose(at: 0.8,reduced: false).rise == 0)
        player.play(.landing,at: 1,reduced: false)
        #expect(player.pose(at: 1.145,reduced: false)["base"].shift.y == 0)
        #expect(player.pose(at: 1.4,reduced: false)["base"].shift.y > 0.28)
        #expect(player.pose(at: 1.65,reduced: false)["base"].shift.y == 0)
        #expect(player.pose(at: 1.88,reduced: false)["paper0"].size == .zero)
        player.play(.landing,at: 2,reduced: false)
        #expect(player.started == 1)
        #expect(player.pose(at: 2.4,reduced: false)["base"].shift.y == 0)
    }

    @Test func accessibilityFreezesBothDancesAndDisablesScoreFlash() {
        for clip: CastClip in [.dance,.shuffle,.landing] {
            var animator = CastAnimator(clip,at: 0)
            animator.score(at: 0.5)
            let p = animator.pose(at: 0.6,reduced: true)
            let q = animator.pose(at: 1.7,reduced: true)
            #expect(p["body"].shift == q["body"].shift && p["paper1"].size == .zero)
            #expect(p["handR"].shift == q["handR"].shift)
            #expect(animator.shine(at: 0.59,reduced: true) == 0)
            #expect(animator.shine(at: 0.6,reduced: false) > 0.98)
            #expect(animator.shine(at: 1.08,reduced: false) == 0)
        }
    }
}

struct CastCommandTests {
    /// Exercise the real HDR, depth, resolve and marker passes. The first dot
    /// is on the mascot, the second is on bare ground. A deliberately tall
    /// column points straight at the camera through the middle of the model.
    @MainActor @Test func landingStaysInFrontAtRestAndDuringReducedResolutionMotion() async throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try GlobeRenderer(device: gpu,assets: .bundled,display: DisplayLoop())
        let layer = CAMetalLayer()
        layer.device = gpu
        layer.pixelFormat = GlobeRenderer.outputFormat
        layer.framebufferOnly = false
        layer.drawableSize = CGSize(width: 384,height: 480)
        let pose = Pose(0,0)
        let view = Projection(pose: pose,size: V2(128,160),tilt: false)
        let local = CityWeather(cities: [],study: WeatherStudy())
        var look = Look()
        look.mode = "offline"
        look.flags = ["tone","cities","cityBars"]
        let column = CityBar(id: 0,model: BarInstance(axisHeight: V4(pose.normal,0.86),
            eastWidth: V4(1,0,0,0.06),pigmentGlow: V4(0,0.2,1,0),reference: .zero))
        let dots = [64,106].map {
            Marker(center: V2(Float($0),80),id: $0,selected: false,roster: .mine,scale: 1)
        }
        let stage = renderer.cast
        stage.configure(["GLOBE_CAST_DEMO":"on","GLOBE_CAST_CLIP":"landing",
                         "GLOBE_CAST_AT":"0.5,0.65,52","GLOBE_CAST_TIME":"1.5"])
        stage.begin(at: 1)
        func capture(_ scale: Float, markers: [Marker] = [], bars: [CityBar] = [],
                     dissolve: DuelDissolve = .none) async throws -> [UInt32] {
            _ = stage.sample(now: 2.5,view: view,hot: false,reduced: false)
            let sample = FrameSample(tick: 2.5,phase: "landing",target: 60,input: nil)
            let probe = FrameProbe(now: 0,home: pose,manual: false,mode: "sustained")
            probe.captured(.before) // Capture a fully settled quality endpoint.
            renderer.draw(to: layer,drawable: nil,rate: 60,look: look,quality: AdaptiveQuality(.efficient),
                          view: view,pose: pose,now: Date(timeIntervalSince1970: 0),seconds: 1.5,
                          markers: markers,bars: bars,arc: nil,labels: nil,segment: .zero,comparison: 0,
                          dissolve: dissolve,local: local,sample: sample,probe: probe,shared: true,viewport: scale)
            try #require(sample.submitted != nil)
            for _ in 0..<200 {
                if sample.photo != nil { break }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            let image = try #require(sample.photo?.image())
            let data = try #require(image.dataProvider?.data)
            let pixels = try #require(CFDataGetBytePtr(data))
            return withExtendedLifetime(data) {
                dots.map { dot in
                    let i = Int(dot.center.y*3)*image.bytesPerRow + Int(dot.center.x*3)*4
                    return UInt32(pixels[i]) | UInt32(pixels[i+1])<<8 | UInt32(pixels[i+2])<<16
                }
            }
        }
        for scale: Float in [1,0.625] {
            let plain = try await capture(scale)
            try #require(stage.visible && stage.hasForeground)
            let marked = try await capture(scale,markers: dots,bars: [column])
            #expect(marked[0] == plain[0])
            #expect(marked[1] != plain[1])
        }
        let hero = CastAnchor(plane: .globe,coordinate: V2(0.5,0.65),height: 52,allowCityOverlap: true)
        stage.apply(.place("demo",.mascot,hero,.landing,0),now: 2.5,reduced: false)
        let optIn = try await capture(1)
        #expect(stage.visible && !stage.hasForeground)
        let bar = try await capture(1,bars: [column])
        let marker = try await capture(1,markers: dots,dissolve: .save)
        #expect(marker[0] != optIn[0] && bar[0] != optIn[0])
        // A saved Reduce Motion picture contains its own annotations.
        // Restoring the default must protect this actor immediately.
        var front = hero
        front.allowCityOverlap = false
        stage.apply(.place("demo",.mascot,front,.landing,0),now: 2.5,reduced: false)
        let transition = try await capture(1,dissolve: .blend(1))
        #expect(transition[0] == optIn[0] && transition[1] == marker[1])
    }

    @Test func overlapNeedsAnExplicitBooleanOnThisPlacement() throws {
        var request: [String:Any] = ["action":"place","model":"mascot","slot":"hero",
            "clip":"landing","x":0.5,"y":0.6,"height":220,"plane":"globe","fill":0]
        for value: Bool? in [nil,true,false] {
            request["allowCityOverlap"] = value
            let command = try #require(CastCommand.read(request))
            guard case .place(_,_,let anchor,_,_,_) = command else {
                Issue.record("Expected a placement")
                return
            }
            #expect(anchor.allowCityOverlap == (value ?? false))
        }
        for invalid: Any in [1,"true",NSNull()] {
            request["allowCityOverlap"] = invalid
            #expect(CastCommand.read(request) == nil)
        }
    }

    @Test func flutterLabelsLeaveRoomForTheCastUntilClearedOrReplaced() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device: gpu,queue: queue,assets: .bundled)
        let stage = CastStage(store: store,display: DisplayLoop())
        stage.memoryWarning() // Still art needs the same protection as the mesh.
        let view = Projection(pose: Pose(0,0,1),size: V2(390,844),tilt: false)
        let city = try #require(CityPoint(["name":"Center","latitude":0,"longitude":0]))
        func label() -> CityAnchor {
            CityAnchor.project([city],view: view,bars: [],markers: true,
                               reservedRows: stage.reservedLabelRows(in: view))[0]
        }
        let original = label()
        #expect(original.visible)
        func place(_ slot: String, _ at: CastAnchor) {
            stage.apply(.place(slot,.mascot,at,.landing,0),now: 1,reduced: false)
        }
        place("far",CastAnchor(plane: .location,coordinate: V2(0,180),height: 172))
        place("above",CastAnchor(plane: .card,coordinate: V2(0.5,0.2),height: 90))
        #expect(label().visible)
        var hero = CastAnchor(plane: .globe,coordinate: V2(0.5,0.6),height: 150)
        place("hero",hero)
        #expect(!label().visible)
        #expect(label().point == original.point && label().key == original.key)
        hero.allowCityOverlap = true
        place("hero",hero)
        #expect(label().visible)
        place("pin",CastAnchor(plane: .location,coordinate: .zero,height: 60))
        #expect(!label().visible)
        stage.apply(.clear("pin"),now: 2,reduced: false)
        #expect(label().visible)
    }

    @Test func malformedModelAndLocationStayOutsideTheAssetLoader() {
        var request: [String:Any] = ["action":"place","model":"mascot","slot":"hero",
                                     "clip":"wave","x":0.5,"y":0.3,"height":160,"plane":"globe","fill":0.4]
        #expect(CastCommand.read(request) != nil)
        for (key,value) in ["slot":"" as Any,"model":"../other","plane":"unknown",
                            "height":true,"fill":1.2,"x":Double.nan,"clip":"unknown"] {
            let previous = request.updateValue(value,forKey: key)
            #expect(CastCommand.read(request) == nil)
            request[key] = previous
        }
        #expect(CastCommand.read(["action":"fill","value":Double.infinity,"slot":"hero"]) == nil)
        #expect(CastCommand.read(["action":"prepare","model":"../file"]) == nil)
        #expect(CastCommand.read(["action":"clear"]) != nil)
    }

    @Test func anchorsOccludeTheFarSideAndStayAtTheSpecifiedScreenHeight() throws {
        for zoom: Float in [1,5,100] {
            let view = Projection(pose: Pose(0,0,zoom),size: V2(393,852),tilt: true)
            let anchor = CastAnchor(plane: .card,coordinate: V2(0.4,0.52),height: 161)
            let point = try #require(anchor.resolve(view))
            let model = anchor.model(view,foot: point,rise: 0,angle: 0)
            func project(_ h: Float) -> V2 {
                let q = model*V4(0,h,0,1)
                let ray = V3(q.x,q.y,q.z)-view.eye
                return view.center+V2(dot(ray,view.right),-dot(ray,view.up))*(view.focal/dot(ray,view.forward))
            }
            #expect(simd_distance(project(0),point) < 0.015)
            #expect(abs(project(0).y-project(2).y-161) < 0.03)
            let back = CastAnchor(plane: .location,coordinate: V2(0,180),height: 160)
            #expect(back.resolve(view) == nil)
        }
    }
}

struct CastLifetimeTests {
    @Test func clearingDuringPrewarmDoesNotRestoreOldResources() throws {
        var requests = CastLoads()
        let first = requests.begin(.mascot)
        let old = try #require(first)
        let duplicate = requests.begin(.mascot)
        #expect(duplicate == nil)

        requests = CastLoads()
        let next = requests.begin(.mascot)
        let current = try #require(next)
        let late = requests.accept(old,for: .mascot)
        let fresh = requests.accept(current,for: .mascot)
        let repeatResult = requests.accept(current,for: .mascot)
        #expect(!late && fresh && !repeatResult)
    }

    @Test func lateModelStartsOnLatestCommandAndHonoursLandingOnce() {
        var actor = CastAnimator(.landing,at: 1)
        actor.play(.wave,at: 1.2,reduced: false)
        actor.score(at: 1.3)
        actor.beginPlayback(at: 2)
        actor.play(.landing,at: 2.05,reduced: false)
        #expect(actor.started == 2 && actor.clip == .wave && actor.celebrated)
        #expect(actor.shine(at: 2.1,reduced: false) > 0.98)
    }

    @Test func memoryPressureAndClearRestoreTheStillLayer() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device: gpu,queue: queue,assets: .bundled)
        let stage = CastStage(store: store,display: DisplayLoop())
        var updates = [[CastStill]]()
        stage.reportStills = { updates.append($0) }
        stage.memoryWarning()
        let view = Projection(pose: Pose(0,0,1),size: V2(393,852),tilt: true)
        func sample(_ time: Double) {
            _ = stage.sample(now: time,view: view,hot: false,reduced: false)
        }
        stage.apply(.place("hero",.mascot,.hero,.dance,0),now: 2,reduced: false)
        sample(2)
        sample(2.1)
        #expect(!stage.visible && !stage.moving)
        #expect(updates.count == 1 && updates.first?.first?.slot == "hero")
        stage.apply(.clear(nil),now: 2.2,reduced: false)
        sample(2.2)
        #expect(updates.count == 2 && updates.last?.isEmpty == true)
    }

    @Test func shippedModelIncludesTheFullRigAndTwoASTCMipChains() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let data = try Assets.bundled.load("cast/mascot.cast")
        let asset = try CastAsset(device: gpu,package: data)
        #expect(asset.mesh.indices.count/6 <= 30_000)
        #expect(asset.mesh.joints.count == 59)
        #expect(!asset.mesh.joints.contains { $0.name == "prop" })
        #expect(CastHands(asset.mesh) != nil)
        #expect(asset.mesh.shapes == ["blink","wink","smile","open"])
        #expect(asset.albedo.pixelFormat == .astc_4x4_srgb)
        #expect(asset.surface.pixelFormat == .astc_4x4_ldr)
        #expect(asset.albedo.mipmapLevelCount == 11 && asset.surface.mipmapLevelCount == 11)
        let malformed = try (Data(repeating: 0,count: 32) as NSData).compressed(using: .lzfse)
        #expect(throws: CastMesh.Failure.self) {
            try CastAsset(device: gpu,package: malformed as Data)
        }
    }
}

struct CastPreviewTests {
    @Test func aCityPreviewClearsTheSelectedBarAsTheCameraFliesIn() {
        let preview = CastPreview()
        for size in [V2(320,568),V2(375,667),V2(402,874),V2(440,956),V2(874,402)] {
            var previous: V2?
            for step in 0...120 {
                let zoom = 1.92 + Float(step)/120*(3.7-1.92)
                let view = Projection(pose: Pose(28,-81,zoom),size: size,tilt: true)
                let toy = preview.anchor(in: view,for: .cityCincinnati)
                let point = toy.coordinate*size
                let bounds = CastModel.cityCincinnati.fit.rect(at: point,height: toy.height)
                #expect(toy.plane == .card)
                #expect(bounds.minX > 0 && bounds.minY > 0)
                if size.x < size.y {
                    #expect(bounds.minY > min(166,CGFloat(size.y)*0.235))
                    #expect(bounds.maxY < CGFloat(size.y*GlobeNavigation.horizon))
                }
                if let previous {
                    #expect(point.x <= previous.x+0.001)
                    #expect(simd_distance(point,previous) < 4)
                }
                if step == 0 {
                    let original = preview.anchor(in: view,for: .mascot)
                    #expect(original.plane == .globe)
                    #expect(toy.coordinate.x == original.coordinate.x)
                    #expect(toy.height <= original.height)
                } else if step == 120 {
                    #expect(bounds.maxX < CGFloat(size.x*0.42))
                    if size.y >= 840 { #expect(bounds.maxY < CGFloat(size.y*0.30)) }
                }
                previous = point
            }
        }
    }

    @Test func loopsAllMovesIncludingBothDancesAndOneLandingPerPass() {
        let preview = CastPreview()
        var player = CastAnimator(.welcome,at: 3)
        for cycle in 0..<3 {
            for cue in CastReel.cues {
                let stamp = 3.0+16.5*Double(cycle)+cue.time
                preview.advance(&player,at: stamp+0.001,reduced: false)
                #expect(player.clip == cue.clip)
                #expect(abs(player.started-stamp)<0.0001)
                #expect(player.celebrated == (cue.clip == .landing))
            }
        }
    }

    @Test func aStillRehearsalCannotTriggerADance() {
        let preview = CastPreview()
        var player = CastAnimator(.welcome,at: 1)
        for t in [1.0,12.9,14.2,15.92,29.92,62.41] {
            preview.advance(&player,at: t,reduced: true)
            #expect(player.clip == .welcome)
            #expect(!player.celebrated)
        }
        #expect(CastCommand.read(["action":"preview","value":1]) == nil)
        #expect(CastCommand.read(["action":"preview","value":true]) != nil)
        #expect(CastCommand.read(["action":"play","slot":"","clip":"cheer"]) == nil)
    }
}

struct GaugeTests {
    @Test func interruptsFromTheLastReadingAndSettlesInReducedMotion() {
        var meter = CastLevel(0.8)
        func reading(_ t: Double, _ still: Bool = false) -> Float {
            meter.read(t,reduced: still)
        }
        meter.rise(at: 5)
        #expect(reading(4.9) == 0)
        #expect(reading(5.05) < 0.008)
        #expect(reading(5.45) > 0.32)
        var complete = meter
        let ramp = (0...144).map { complete.read(5+Double($0)/120,reduced: false) }
        #expect(ramp.max()! > 0.8 && ramp.max()! < 0.85)
        #expect(ramp.allSatisfy { (0...1).contains($0) } && ramp.last == 0.8)
        let at = reading(5.6)
        let incoming = (at-reading(5.5999))*10000
        meter.set(0.1,at: 5.6,reduced: false)
        #expect(reading(5.6) == at)
        let outgoing = (reading(5.6001)-at)*10000
        #expect(abs(incoming-outgoing) < 0.02)
        #expect(reading(6.2) < at && reading(6.2) > 0.09)
        #expect(reading(6.3,true) == 0.1)
        #expect(reading(6.4) == 0.1)
        meter.set(1,at: 7,reduced: true)
        #expect(reading(7) == 1)
        meter.set(0,at: 8,reduced: false)
        #expect(reading(9.2) == 0)
    }

    @Test func shippedObjectsHaveTheirOwnMaterialMapsAndAlignedFallbacks() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        for model in CastModel.allCases where model != .mascot {
            let data = try Assets.bundled.load("cast/\(model.rawValue).cast")
            let fallback = try Assets.bundled.load("cast/\(model.rawValue).webp")
            #expect(fallback.count > 1000)
            let rect = model.fit.rect(at: V2(80,145),height: 128)
            #expect(abs(rect.midX-80) < 8)
            // The wide ticket uses extra transparent padding below its foot.
            let foot = rect.minY+rect.height*CGFloat(model.fit.foot)
            #expect(abs(foot-145) < 0.001)
            if model != .inviteTicket { #expect(abs(rect.maxY-145) < 23) }
            #expect(abs(rect.height*CGFloat(model.fit.extent)-128) < 0.001)
            let asset = try CastAsset(device: gpu,package: data)
            let mesh = asset.mesh
            #expect((1..<29_858).contains(mesh.indices.count/6))
            #expect((mesh.glassTriangles > 0) == (model == .rainGauge))
            #expect(mesh.shapes.isEmpty)
            #expect(asset.albedo.pixelFormat == .astc_4x4_srgb)
            #expect(asset.surface.pixelFormat == .astc_4x4_ldr)
            for map in [asset.albedo,asset.surface] {
                let side = model.isCity ? 128 : 512
                #expect(map.width == side && map.height == side)
                #expect(map.mipmapLevelCount == side.trailingZeroBitCount + 1)
            }
            for f in [Float(0),0.5,1] {
                let a = CastPose.object(mesh.joints,fill: f,at: 1,still: true)
                let b = CastPose.object(mesh.joints,fill: f,at: 6,still: true)
                #expect(a.detail.x == f)
                #expect(a.matrices(mesh.joints) == b.matrices(mesh.joints))
            }
        }
    }

    @Test func liquidAndCapMeetAtTheReadingAndEmptyGaugesDisappear() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        for model in [CastModel.snowGauge,.rainGauge,.coldGauge,.heatGauge] {
            let data = try Assets.bundled.load("cast/\(model.rawValue).cast")
            let bones = try CastAsset(device: gpu,package: data).mesh.joints
            let bottom = try #require(bones.firstIndex { $0.name == "fill" })
            let top = try #require(bones.firstIndex { $0.name == "level" })
            let lo = bones[bottom].pivot.y
            let hi = bones[top].pivot.y
            let cap = V4(bones[top].pivot,1)
            #expect(hi > lo)
            for i in 0...100 {
                let h = Float(i)/100
                let pose = CastPose.object(bones,fill: h,at: 0,still: false)
                let matrices = pose.matrices(bones)
                let face = matrices[bottom]*cap
                let lid = matrices[top]*cap
                if i == 0 {
                    #expect(face == .zero && lid == .zero)
                    continue
                }
                #expect(abs(lid.y-(lo+(hi-lo)*h)) < 0.0001)
                #expect(abs(face.y-lid.y) < 0.0001)
                if model == .rainGauge {
                    let splash = try #require(bones.firstIndex { $0.name == "splash" })
                    #expect(bones[splash].parent == top)
                    let peak = matrices[splash]*(cap+V4(0,0.455,0,0))
                    #expect(peak.y <= hi+0.067)
                }
            }
        }
    }

    @Test func previewUsesRecordedThunderAndCannotReplaceAGameActor() throws {
        func preview(_ name: String, _ value: Float) -> CastCommand? {
            CastCommand.read(["action":"preview","value":true,"model":name,"fill":value])
        }
        #expect(preview("cloud",0.4) == nil)
        #expect(preview("rainGauge",1.12) == nil)
        #expect(preview("coldGauge",.nan) == nil)
        let bolt = try #require(preview("lightning",0))
        guard case .preview(true,.lightning,let x) = bolt else {
            Issue.record("No thunderstorm")
            return
        }
        #expect(x == WeatherStudy.Example.lightning.report.levels.z && x > 0)
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device: gpu,queue: queue,assets: .bundled)
        let stage = CastStage(store: store,display: DisplayLoop())
        stage.memoryWarning()
        let view = Projection(pose: Pose(0,0,1),size: V2(393,852),tilt: true)
        var stills = [CastStill]()
        stage.reportStills = { stills = $0 }
        func show(_ cmd: CastCommand) -> Bool {
            let ok = stage.apply(cmd,now: 2,reduced: false)
            _ = stage.sample(now: 2,view: view,hot: true,reduced: false)
            return ok
        }
        #expect(show(.place("hero",.snowGauge,.hero,.wave,0.73)))
        #expect(!show(.play("hero",.dance)))
        #expect(show(bolt))
        #expect(stills.map(\.model) == [.snowGauge,.lightning])
        #expect(show(.preview(true,.rainGauge,0.3)))
        #expect(stills.map(\.model) == [.snowGauge,.rainGauge])
        #expect(show(.preview(false,.mascot,0)))
        #expect(stills.map(\.slot) == ["hero"])
    }
}

struct PortraitTests {
    @Test func theNeckMovesTheBaseStaysPutAndReducedMotionIsExact() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let avatars = CastModel.allCases.filter { $0.rawValue.hasSuffix("Avatar") }
        #expect(avatars.count == 8)
        for model in avatars {
            let raw = try Assets.bundled.load("cast/\(model.rawValue).cast")
            let rig = try CastAsset(device: gpu,package: raw).mesh.joints
            let neck = try #require(rig.firstIndex { $0.name == "portrait" })
            #expect(rig.first?.name == "base" && rig[neck].parent == 0)
            func pose(_ t: Float, _ quiet: Bool = false) -> CastPose {
                CastPose.object(rig,fill: 0,at: t,still: quiet)
            }
            let first = pose(0).matrices(rig)
            let left = pose(1).matrices(rig), right = pose(3).matrices(rig)
            #expect(first[0] == matrix_identity_float4x4)
            #expect(left[0] == first[0] && right[0] == first[0])
            #expect(left[neck] != right[neck])
            #expect(pose(1.4,true).matrices(rig) == pose(3.5,true).matrices(rig))
            let movingEyes = rig.filter { $0.name.hasPrefix("blink") }
            #expect(movingEyes.count == ([CastModel.sunAvatar,.snowmanAvatar].contains(model) ? 0 : 2))
            for eye in movingEyes {
                #expect(eye.parent == neck)
                #expect(pose(1.4)[eye.name].size.y < 0.1)
                #expect(pose(1.4,true)[eye.name].size.y == 1)
                #expect(pose(1.6)[eye.name].size.y == 1)
            }
            let loop = pose(4).matrices(rig)
            for i in rig.indices {
                for column in 0..<4 {
                    #expect(simd_length(first[i][column]-loop[i][column]) < 0.00001)
                }
            }
        }
    }
}

struct CityObjectTests {
    @Test func tiltedPartsStayOnTheirAuthoredAxes() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let cases: [(CastModel,String,Int)] = [
            (.cityOklahomaCity,"funnel",1), (.cityMemphis,"disc",2),
            (.cityLosAngeles,"reel0",2), (.cityAnchorage,"propeller",1),
            (.cityNewOrleans,"key0",1), (.cityRochester,"lens",2),
        ]
        for (model, name, component) in cases {
            let key = model.rawValue
            let raw = try Assets.bundled.load("cast/\(key).cast")
            let rig = try CastAsset(device: gpu,package: raw).mesh.joints
            let index = try #require(rig.firstIndex { $0.name == name })
            let joint = rig[index]
            let parent = try #require(joint.parent)
            let basis = try #require(joint.motionBasis)
            let axis = V4(basis[component],0)
            #expect(abs(axis[component]) < 0.995)
            let pivot = V4(joint.pivot,1)
            for step in 0...29 {
                let frame = CastPose.object(rig,fill: 1,at: Float(step)*6/29,still: false,model: key)
                let matrices = frame.matrices(rig)
                let relative = matrices[parent].inverse * matrices[index]
                #expect(simd_length(relative*axis-axis) < 0.00001)
                let offset = relative*pivot-pivot
                #expect(simd_length(offset-dot(offset,axis)*axis) < 0.00001)
            }
        }
    }

    @Test func everyCityHasThreeTransparentPlatesAndAContinuousIdle() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let ids = CastModel.allCases.filter(\.isCity)
        #expect(Set(ids.compactMap(\.cityID)).count == 72)
        #expect(CastModel.cityStLouis.cityID == "st-louis")
        #expect(CastModel.citySaltLakeCity.cityID == "salt-lake-city")
        #expect(CastModel.mascot.cityID == nil)
        #expect(ids.count == 72)
        for model in ids {
            let key = model.rawValue
            for (suffix, pixels) in [("-28",84),("-44",132),("",288)] {
                let data = try Assets.bundled.load("cast/\(key)\(suffix).webp")
                let image = try #require(UIImage(data: data)?.cgImage)
                #expect(image.width == pixels && image.height == pixels)
                #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipLast)
            }
            let raw = try Assets.bundled.load("cast/\(key).cast")
            let mesh = try CastAsset(device: gpu,package: raw).mesh
            #expect(mesh.joints.first?.name == "base")
            #expect(mesh.indices.count / 6 < 15_000)
            var pigments = Set<Data>()
            for offset in stride(from: 40, to: mesh.vertices.count, by: CastMesh.stride) {
                pigments.insert(mesh.vertices.subdata(in: offset..<(offset+3)))
            }
            #expect((1...3).contains(pigments.count))
            func pose(_ t: Float, still: Bool = false) -> [CastMatrix] {
                CastPose.object(mesh.joints,fill: 1,at: t,still: still,model: key).matrices(mesh.joints)
            }
            let a = pose(0.09), b = pose(1.27)
            #expect(a[0] != b[0])
            #expect(pose(0,still: true) == pose(3.2,still: true))
            #expect(pose(0) == pose(6))
            #expect(pose(0) == pose(600))
            // A moving parent can hide a misspelled joint. Check each
            // authored local transform independently of the shared sway.
            let cycle = (0..<23).map {
                CastPose.object(mesh.joints,fill: 1,at: Float($0)*6/23,still: false,model: key)
            }
            for joint in mesh.joints.dropFirst() {
                let changes = cycle.dropFirst().contains { frame in
                    frame[joint.name].matrix(at: joint.pivot) != cycle[0][joint.name].matrix(at: joint.pivot)
                }
                #expect(changes, "\(key) · \(joint.name) is static")
            }
            let end = pose(5.999), start = pose(0.001)
            for i in end.indices {
                for col in 0..<4 {
                    #expect(simd_length(end[i][col]-start[i][col]) < 0.01)
                }
            }
        }
    }
}

struct CastInteractionTests {
    private func mesh(_ name: String) throws -> CastMesh {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let data = try Assets.bundled.load("cast/"+name+".cast")
        return try CastAsset(device: gpu,package: data).mesh
    }

    @Test func discreteCommandAndPairedFallback() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let store = TextureStore(device: gpu,queue: try #require(gpu.makeCommandQueue()),assets: .bundled)
        var args: [String:Any] = ["action":"interact","move":"measure",
                                   "slot":"hero","prop":"snowGauge","fill":0.62]
        let command = try #require(CastCommand.read(args))
        for (key,bad) in ["slot":"" as Any,"prop":"rainGauge","move":"jump","fill":true] {
            let previous = args.updateValue(bad,forKey: key)
            #expect(CastCommand.read(args) == nil)
            args[key] = previous
        }
        for bad in [Double.nan,-1,1.001] {
            args["fill"] = bad
            #expect(CastCommand.read(args) == nil)
        }
        #expect(CastCommand.read(["action":"previewGauge","move":"nudge","fill":0.7]) != nil)
        #expect(CastCommand.read(["action":"previewGauge","move":"bad","fill":0.7]) == nil)
        let stage = CastStage(store: store,display: DisplayLoop())
        var stills = [CastStill]()
        stage.reportStills = { stills = $0 }
        stage.memoryWarning()
        func send(_ cmd: CastCommand) -> Bool { stage.apply(cmd,now: 1,reduced: false) }
        #expect(!send(command))
        #expect(send(.place("hero",.mascot,.hero,.wave,0)))
        #expect(!send(.interact("hero",.nudge,nil)))
        #expect(send(command))
        let view = Projection(pose: Pose(0,0,1),size: V2(393,852),tilt: true)
        _ = stage.sample(now: 1.1,view: view,hot: false,reduced: false)
        #expect(stills.map(\.model) == [.mascot,.snowGauge])
        #expect(stills[0].slot != stills[1].slot && stills[0].rect.midX < stills[1].rect.midX)
        #expect(send(.place("hero",.yetiAvatar,.hero,.wave,0)))
        #expect(!send(command))
        #expect(send(.interact("hero",.nudge,nil)))
        _ = stage.sample(now: 1.2,view: view,hot: false,reduced: false)
        #expect(stills.map(\.model) == [.yetiAvatar,.snowGauge])
        #expect(send(.clear(nil)))
        _ = stage.sample(now: 1.3,view: view,hot: false,reduced: false)
        #expect(stills.isEmpty)
    }

    @Test func skinLocksToTheMovingSocketsAt120Hz() throws {
        let actor = try mesh("mascot")
        let hands = try #require(CastHands(actor))
        let gauge = try mesh("snowGauge")
        let rig = try #require(GaugeSockets(gauge.joints))
        #expect(gauge.indices.count/6 <= 30_000 && rig.grains.count == 11)
        let r = try #require(actor.joints.firstIndex { $0.name == "handR" })
        let l = try #require(actor.joints.firstIndex { $0.name == "handL" })
        let grips: [(CastInteraction,Float,Float)] = [
            (.welcome,0.53,2.32),(.lean,0.72,2),(.measure,1.80,1.91),(.hug,1.06,2),
            (.snow,0.43,1.59),(.bump,0.74,0.82),(.spin,0.44,2.63),(.peek,1.03,2.23),(.slip,0.82,1.57)
        ]
        for (move,from,to) in grips {
            var error: Float = 0
            for i in Int(ceil(from*120))...Int(to*120) {
                let t = Float(i)/120
                let p = CastPose.interaction(move,at: t,fill: 0.62,sockets: rig,hands: hands)
                guard let gauge = p.prop else { Issue.record("Missing gauge"); return }
                let bones = p.matrices(actor.joints)
                func separation(_ index: Int, _ grip: CastGrip, _ site: V3) -> Float {
                    let hand = actor.joints[index].pivot + hands.contact(grip,index == l ? -1 : 1)
                    return simd_distance(bones[index].point(hand),gauge.matrix.point(site))
                }
                switch move {
                case .lean:
                    let top = gauge.pose["cap"].matrix(at: rig.cap).point(rig.lean)
                    error = max(error,separation(r,.flat,top))
                case .measure:
                    let y = rig.reading(0.62).y
                    error = max(error,separation(r,.tap,V3(rig.left.x,y,0)))
                case .hug:
                    error = max(error,separation(r,.clasp,rig.right),separation(l,.clasp,rig.left))
                case .peek: error = max(error,separation(r,.clasp,rig.right))
                case .spin: error = max(error,separation(r,.clasp,rig.hub))
                default: error = max(error,separation(r,.clasp,rig.left))
                }
            }
            #expect(error < 0.00001, "Socket error for \(move.rawValue) was \(error)")
        }
    }

    @Test func heldLeanClearsTheGaugeBeforeTheNextGesture() throws {
        let actor = try mesh("mascot")
        let gauge = try mesh("snowGauge")
        let hands = try #require(CastHands(actor))
        let sockets = try #require(GaugeSockets(gauge.joints))
        var animator = CastAnimator(.cheer,at: 7)
        animator.hands = hands
        animator.sockets = sockets
        for cue in CastReel.cues where cue.time >= 8.1 && cue.time <= 10.35 {
            animator.play(cue.clip,at: cue.time,reduced: false)
            if cue.clip == .gauge {
                #expect(animator.pose(at: cue.time+1,reduced: false).prop != nil)
            } else if cue.clip == .wait {
                #expect(animator.pose(at: cue.time,reduced: false).prop != nil)
                #expect(animator.pose(at: cue.time+0.9,reduced: false).prop == nil)
            } else {
                #expect(animator.pose(at: cue.time,reduced: false).prop == nil)
            }
        }
    }

    @Test func interruptionsKeepTheIncomingMotionAndReduceMotionHoldsOnePose() throws {
        let actor = try mesh("mascot")
        let gauge = try mesh("snowGauge")
        let rig = try #require(GaugeSockets(gauge.joints))
        let hands = try #require(CastHands(actor))
        let avatar = try mesh("yetiAvatar")
        for move in CastInteraction.allCases {
            var animator = CastAnimator(.wave,at: 1)
            animator.hands = hands
            animator.sockets = rig
            if move == .nudge { animator.portrait = avatar.joints }
            animator.interact(move,at: 1,reduced: false)
            animator.beginPlayback(at: 1)
            let a = animator.pose(at: 1,reduced: true)
            let b = animator.pose(at: 5,reduced: true)
            let skeleton = move == .nudge ? avatar.joints : actor.joints
            #expect(a.matrices(skeleton) == b.matrices(skeleton))
            #expect(a.prop != nil && a.prop?.matrix == b.prop?.matrix)
            #expect(a.prop?.pose.matrices(rig.bones) == b.prop?.pose.matrices(rig.bones))
            #expect(a.prop?.glint == 0)
            let when = 1+Double(move.keyTime)
            let dt = 1.0/2400
            let before = animator.pose(at: when-dt,reduced: false)
            let now = animator.pose(at: when,reduced: false)
            if move == .nudge { animator.interact(move,at: when,reduced: false) }
            else { animator.play(.point,at: when,reduced: false) }
            let first = animator.pose(at: when,reduced: false)
            let after = animator.pose(at: when+dt,reduced: false)
            func tip(_ pose: CastPose) -> V3 { pose.prop?.matrix.point(rig.top) ?? V3.zero }
            #expect(simd_distance(tip(first),tip(now)) < 0.00001)
            let change = simd_length(tip(after)-tip(first)-(tip(now)-tip(before)))/Float(dt)
            #expect(change < 0.3, "Velocity change for \(move.rawValue) was \(change)")
            if move != .nudge {
                #expect(animator.pose(at: when+2.5,reduced: false).prop == nil)
            }
        }
    }

    @Test func repeatingPerformancesMatchAcrossTheSeamAndPreserveVolume() throws {
        let actor = try mesh("mascot")
        let dt: Float = 1/2400
        for clip in CastClip.allCases where clip != .gauge {
            // The initial drop and the jump are one-shots. Test the
            // breathing hold after those events as well as the dances.
            let start: Float = [.cheer,.landing,.welcome].contains(clip) ? 3.1 : 0
            func pose(_ t: Float) -> CastPose { CastPose.sample(clip,at: t) }
            let a = pose(start), b = pose(start+clip.period)
            let x = a.matrices(actor.joints), y = b.matrices(actor.joints)
            let prev = pose(start+clip.period-dt).matrices(actor.joints)
            let next = pose(start+dt).matrices(actor.joints)
            var error: Float = 0, slope: Float = 0
            for i in actor.joints.indices {
                for k in 0...3 {
                    error = max(error,simd_length(x[i][k]-y[i][k]))
                    slope = max(slope,simd_length((next[i][k]-x[i][k])-(y[i][k]-prev[i][k]))/dt)
                }
            }
            #expect(error < 0.0001 && slope < 0.44, "Seam in \(clip) position \(error) velocity \(slope)")
            #expect(simd_distance(a.expression,b.expression) < 0.0001)
            #expect(abs((a.studio ?? 0)-(b.studio ?? 0)) < 0.0001)
            #expect(abs(a.light-b.light) < 0.0001 && abs(a.shadowWidth-b.shadowWidth) < 0.0001)
            var maxError: Float = 0
            for frame in 0...60 {
                let body = pose(Float(frame)*clip.period/60)["body"].size
                maxError = max(maxError,abs(body.x*body.y*body.z-1))
            }
            #expect(maxError < 0.0001)
        }
    }

    @Test func aMovingWristDoesNotSwitchToTheOppositeArcDuringABlend() throws {
        let actor = try mesh("mascot")
        let rig = try #require(GaugeSockets(try mesh("snowGauge").joints))
        let hands = try #require(CastHands(actor))
        let joints = actor.joints.indices.filter { id in
            let key = actor.joints[id].name
            return ["arm","hand","index","thumb","fingers"].contains(where: key.hasPrefix)
        }
        let cuts: [(CastClip,CastClip?,Double)] = [
            (.dance,.wait,0.89),(.wait,.cheer,1.2),(.wave,.wait,0.89),
            (.dance,.gauge,0.37),(.cheer,.gauge,0.37),(.wait,nil,1.2)
        ]
        for (clip,next,when) in cuts {
            var p = CastAnimator(clip,at: 0)
            p.hands = hands
            p.sockets = rig
            var last = [V3](), previous = [V3]()
            var worst: Float = 0
            for i in -2...33 {
                if i == 0 {
                    if let next { p.play(next,at: when,reduced: false) }
                    else { p.interact(.spin,at: when,reduced: false) }
                }
                let frame = p.pose(at: when+Double(i)/120,reduced: false).matrices(actor.joints)
                let markers = joints.map { frame[$0].point(actor.joints[$0].pivot+V3(0,0.125,0.061)) }
                if i >= 0 {
                    for j in markers.indices {
                        worst = max(worst,simd_length(markers[j]-2*last[j]+previous[j]))
                    }
                }
                previous = last
                last = markers
            }
            #expect(worst < 0.055, "Abrupt turn leaving \(clip) at \(when) s")
        }
    }

    @Test func fillProfilesHaveDistinctArrivalsAndNoChangeToTheFinalReading() throws {
        var times = Set<Int>()
        for name in ["snowGauge","rainGauge","heatGauge","coldGauge","lightning"] {
            let rig = try mesh(name).joints
            var level = CastLevel(0.73,model: name)
            level.rise(at: 1)
            var arrival: Int?
            var flex: Float = 0
            for frame in 0...240 {
                let now = 1+Double(frame)/120
                let amount = level.read(now,reduced: false)
                let hit = level.response(now,reduced: false)
                if hit.elapsed >= 0 && arrival == nil { arrival = frame }
                flex = max(flex,hit.glint)
                if frame >= 144 && amount != 0.73 { Issue.record("Unsettled \(name)"); return }
                if name == "rainGauge" {
                    let pose = CastPose.object(rig,fill: amount,at: Float(now),still: false,model: name,response: hit)
                    let span = rig.first { $0.name == "level" }!.pivot.y - rig.first { $0.name == "fill" }!.pivot.y
                    if span*(amount-1)+pose["splash"].size.y*0.455 > 0.067 {
                        Issue.record("Splash escaped the rim"); return
                    }
                }
            }
            times.insert(try #require(arrival))
            #expect(flex > 0.94)
            #expect(level.response(1.8,reduced: true).glint == 0)
            #expect(level.response(3,reduced: false).glint == 0)
        }
        #expect(times.count == 5)
    }

    @Test func eachPortraitReturnsToItsStartingPoseAndGaze() throws {
        var yaws = Set<Float>()
        for id in CastModel.allCases where id.rawValue.hasSuffix("Avatar") {
            let rig = try mesh(id.rawValue).joints
            func sample(_ t: Float) -> CastPose {
                CastPose.object(rig,fill: 0,at: t,still: false,model: id.rawValue)
            }
            yaws.insert(sample(1.28)["portrait"].turn.y)
            #expect(sample(0).matrices(rig) == sample(4).matrices(rig))
            #expect(sample(0).studio == sample(4).studio)
            #expect(sample(0).expression == sample(4).expression)
        }
        #expect(yaws.count == 8)
    }
}

struct WeatherTransportTests {
    @Test func bundledLightningKeepsWeightedCellsInRasterOrder() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(device.makeCommandQueue())
        let store = TextureStore(device:device,queue:queue,assets:.bundled)
        let source = try Assets.bundled.load("shaders/Earth.metal")
        let library = try device.makeLibrary(source:String(decoding:source,as:UTF8.self),options:nil)
        let maps = try WeatherMaps(store:store,library:library)
        let cells = try maps.lightning(Assets.bundled.load("weather/lightning.png"))
        func direction(_ pixel: Int) -> V3 {
            radial(latitude: .pi * (0.5 - (Float(pixel/2048)+0.5)/1024),
                   longitude: 2 * .pi * ((Float(pixel%2048)+0.5)/2048 - 0.5))
        }
        // 3,110 active pixels, with an extra entry for 675 stronger cells.
        #expect(cells.count == 3785)
        #expect(cells.first == direction(628568))
        #expect(cells.last == direction(1338088))
    }

    @Test func preparedRadarIsTheSameIntensityPlaneAsTheNOAAImage() throws {
        let raw = try Assets.bundled.load("weather/radar.png")
        let original = try WeatherMaps.radarPixels(raw)
        let digest = SHA256.hash(data: Data(original.bytes)).map { String(format: "%02x",$0) }.joined()
        #expect(digest == "48cf39de6ceec1f4d1bb3b2b468820d4fecc421047e4246e95146473b0b8b760")
        #expect(original.bytes.filter { $0 != 0 }.count == 95452)
        let provider = try #require(CGDataProvider(data: Data(original.bytes) as CFData))
        let gray = try #require(CGImage(width: original.width, height: original.height,
            bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: original.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let png = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(png,"public.png" as CFString,1,nil))
        CGImageDestinationAddImage(encoder,gray,nil)
        try #require(CGImageDestinationFinalize(encoder))
        let prepared = try WeatherMaps.readyRadar(png as Data)
        #expect(prepared.format == .r8Unorm)
        #expect(prepared.rowBytes == 2048 && prepared.height == 1024)
        let identical = prepared.bytes == original.bytes
        #expect(identical)
        // Never silently reinterpret the original colour PNG as scalar data.
        #expect(throws: EarthError.self) { try WeatherMaps.readyRadar(raw) }
        #expect(throws: EarthError.self) { try WeatherMaps.readyRadar(Data([0,1])) }
        #expect(throws: EarthError.self) { try WeatherMaps.readyRadar(Data((png as Data).prefix(64))) }
    }

    private func request(_ url: String, limit: Int = 4194304, empty: Bool = false) -> WeatherRequest? {
        WeatherRequest(["url":url,"cap":limit,"allowEmpty":empty] as [String:Any])
    }

    @Test func onlyThePublicWeatherBucketAndFixedObjectNamesAreAllowed() throws {
        let bucket = "https://storage.googleapis.com/fantasy-snowfall-dev-weather-maps/"
        let file = "20261227t200957z-abcde123.png"
        let key = "radar/"+file
        let address = bucket+key
        let image = try #require(request(address,limit: 12345))
        #expect(image.url.absoluteString == address)
        #expect(image.get.allHTTPHeaderFields?.count == 1)
        #expect(image.get.value(forHTTPHeaderField: "User-Agent") == "ImageClient/1.0")
        #expect(!image.accepts(status: 204,length: 0))
        #expect(!image.accepts(status: 200,length: 12346))
        #expect(request(address,limit: 4194305) == nil)
        #expect(request(address,empty: true) == nil)
        for (layer, ext) in [("lightning","png"),("goes","jpg"),("clouds","jpg"),("wind","grib2")] {
            let name = bucket+layer+"/20261227t200957z-abcde123."+ext
            #expect(request(name)?.url.absoluteString == name)
        }
        for bad in [address+"?token=a",address+"#x",address+"/",bucket+"other/"+file,
                    bucket+"radar/../"+key,bucket+"radar/%2E%2E/"+key,bucket+"radar/foo.png",
                    bucket+"radar/20261227T200957Z-abcde123.png",bucket+"radar/20261227t200957z-abcde1234.png",
                    bucket+"clouds/"+file,bucket+"radar//"+file,bucket+"radar/"+file+".png",
                    "https://storage.googleapis.com/other/"+key,
                    "http://storage.googleapis.com/fantasy-snowfall-dev-weather-maps/"+key,
                    "http://127.0.0.1:8091/weather-maps/files/"+key] {
            #expect(request(bad) == nil)
        }
        let local = "http://127.0.0.1:8090/weather-maps/files/"+key
        #if targetEnvironment(simulator)
        #expect(request(local) != nil)
        #else
        #expect(request(local) == nil)
        #endif
    }

    @Test func onlyFixedHTTPSWeatherServicesCanBeReached() throws {
        for route in ["nowcoast.noaa.gov/geoserver/observations/satellite/ows",
                      "nowcoast.noaa.gov/geoserver/observations/lightning_detection/ows",
                      "opengeo.ncep.noaa.gov/geoserver/conus/conus_bref_qcd/ows",
                      "nomads.ncep.noaa.gov/cgi-bin/filter_gfs_1p00.pl"] {
            let endpoint = "https://"+route+"?service=WMS"
            let check = try #require(request(endpoint))
            #expect(check.url.absoluteString == endpoint)
            #expect(check.get.value(forHTTPHeaderField: "User-Agent") == "ImageClient/1.0")
            #expect(check.get.httpMethod == "GET")
            #expect(check.get.httpBody == nil)
            #expect(request(endpoint,limit: 4194305) == nil)
            #expect(request(endpoint,empty: true) == nil)
            #expect(request("http://"+route) == nil)
            #expect(request("https://name@"+route) == nil)
            #expect(request("https://"+route+"/other") == nil)
        }
        #expect(request("https://unknown.example/api/data/metar",limit: 1) == nil)
        #expect(request("https://aviationweather.gov:8443/api/data/metar",limit: 1) == nil)
    }

    @Test func enforcesBothDeclaredLengthAndStreamedBytes() throws {
        let endpoint = "https://aviationweather.gov/api/data/metar?format=json"
        let report = try #require(request(endpoint,limit: 131072,empty: true))
        #expect(request(endpoint,limit: 131073) == nil)
        #expect(request(endpoint,limit: 0) == nil)
        #expect(report.accepts(status: 204,length: 0))
        #expect(report.accepts(status: 200,length: -1))
        #expect(!report.accepts(status: 200,length: 131073))
        #expect(!report.accepts(status: 302,length: 0))
        #expect(!report.accepts(status: 503,length: 42))
        #expect(report.permits(received: 131071,next: 1))
        #expect(!report.permits(received: 131071,next: 2))
    }
}

struct RenderHealthTests {
    @Test func missingSurfacePropagatesInsteadOfShowingAnEmptyEarth() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let missing = Assets(root:Assets.bundled.url("absent"))
        let load = SurfaceLoad(TextureStore(device:gpu,queue:queue,assets:missing))
        #expect(throws: EarthError.self) { _ = try load.finish() }
    }

    @Test func firstFrameWaitsForBothPresentationAndGPURegardlessOfAttachOrder() {
        var early = FirstGlobeFrame()
        early.presented(at:1)
        #expect(early.take(attached:true,visible:true) == false)
        early.gpuCompleted()
        #expect(early.take(attached:false,visible:true) == false)
        #expect(early.take(attached:true,visible:true) == true)
        #expect(early.take(attached:true,visible:true) == false)
        early.newRenderer()
        early.gpuCompleted()
        early.presented(at:2)
        #expect(early.take(attached:true,visible:true) == false)

        var late = FirstGlobeFrame()
        late.gpuCompleted()
        late.presented(at:0)
        #expect(late.take(attached:true,visible:true) == false)
        late.presented(at:1)
        #expect(late.take(attached:true,visible:false) == false)
        #expect(late.take(attached:true,visible:true) == false)
        late.presented(at:2)
        #expect(late.take(attached:true,visible:true) == true)
    }

    @Test func retiredRendererCannotSupplyHalfTheProof() {
        var frame = FirstGlobeFrame()
        frame.gpuCompleted()
        frame.newRenderer()
        frame.presented(at:1)
        #expect(frame.take(attached:true,visible:true) == false)
        frame.newRenderer()
        frame.gpuCompleted()
        #expect(frame.take(attached:true,visible:true) == false)
        frame.presented(at:2)
        #expect(frame.take(attached:true,visible:true) == true)
    }

    @Test func recoveryMapCountCannotArmAStudyOrShortenItsDelay() {
        var disabled = RecoveryStudy(environment: ["GLOBE_RECOVERY_MAPS":"5"])
        #expect(disabled.take(at: 0, acceptedMaps: 5) == nil)
        #expect(disabled.take(at: 20, acceptedMaps: 5) == nil)
        for value: String? in [nil, "0", "-2", "invalid"] {
            var env = ["GLOBE_RECOVERY_STUDY":"clock"]
            env["GLOBE_RECOVERY_MAPS"] = value
            var study = RecoveryStudy(environment: env)
            #expect(study.take(at: 10, acceptedMaps: 0) == nil)
            #expect(study.take(at: 14, acceptedMaps: 0) == nil)
            #expect(study.take(at: 14.01, acceptedMaps: 0) == "clock")
            #expect(study.take(at: 30, acceptedMaps: 5) == nil)
        }
    }

    #if targetEnvironment(simulator)
    @Test func recoveryStudyWaitsForDistinctAcceptedMapsAndFiresOnce() {
        for mode in ["frame","clock"] {
            var study = RecoveryStudy(environment: ["GLOBE_RECOVERY_STUDY":mode,"GLOBE_RECOVERY_MAPS":"5"])
            #expect(study.take(at: 0, acceptedMaps: 0) == nil)
            #expect(study.take(at: 4.1, acceptedMaps: 3) == nil)
            #expect(study.take(at: 8, acceptedMaps: 4) == nil)
            #expect(study.take(at: 12, acceptedMaps: 4) == nil)
            #expect(study.take(at: 12.01, acceptedMaps: 5) == mode)
            #expect(study.take(at: 20, acceptedMaps: 5) == nil)
        }
        var early = RecoveryStudy(environment: ["GLOBE_RECOVERY_STUDY":"frame","GLOBE_RECOVERY_MAPS":"2"])
        #expect(early.take(at: 1, acceptedMaps: 0) == nil)
        #expect(early.take(at: 2, acceptedMaps: 3) == nil)
        #expect(early.take(at: 5.1, acceptedMaps: 3) == "frame")
    }
    #endif

    @Test func aRetiredClockCannotInvalidateTheMetalLinkTwice() {
        final class Link: ClockSource {
            var isPaused = false
            var retired = 0
            func invalidate() { retired += 1 }
            func request(_ fps: Int) {}
        }
        var slot = DisplayClock()
        let first = Link(), second = Link()
        slot.install(first)
        slot.invalidate()
        slot.invalidate()
        #expect(slot.current == nil && first.retired == 1)
        slot.install(second)
        #expect(slot.current === second && first.retired == 1)
        slot.invalidate()
        #expect(second.retired == 1)
    }

    @Test func aLostFrameOrLinkReportsOnceAndNeverWhileHidden() {
        let health = RenderHealth()
        var faults = [RenderFault]()
        var count = 0
        health.observe(error: { faults.append($0) },firstFrame: { count += 1 })
        health.active(true,now: 0)
        health.completed(now: 1)
        health.completed(now: 2)
        health.check(now: 3.9)
        health.active(false,now: 4)
        health.check(now: 900)
        health.active(true,now: 901)
        health.active(true,now: 902.99) // repeat layout cannot mask a stall
        #expect(faults.isEmpty && count == 1)
        health.check(now: 903)
        health.check(now: 904)
        health.failed(RenderFault("command_error","frame",code: 2))
        #expect(faults.map(\.reason) == ["no_frame"])
        let command = RenderHealth()
        command.observe(error: { faults.append($0) },firstFrame: { count += 1 })
        command.failed(RenderFault("command_error","scenery",code: 3))
        command.failed(RenderFault("command_error","frame",code: 2))
        command.completed()
        #expect(faults.map(\.stage) == ["display","scenery"] && count == 1)
        #expect(faults.last?.properties["gpu_code"] as? Int == 3)
        #expect(RenderFault("command_error","frame",code: -4).properties["gpu_code"] as? Int == -4)
    }

    @Test func recoveryHasABoundedRetryWindow() {
        var budget = RecoveryBudget()
        #expect(budget.take(at: 1) == 1)
        #expect(budget.take(at: 2) == 2)
        #expect(budget.take(at: 3) == nil)
        #expect(budget.take(at: 30) == nil)
        #expect(budget.take(at: 32) == 1)
    }

    @Test func cloudDispatchCoversTheTextureExactlyOnce() {
        let bands = WeatherMaps.bands(height: 2048)
        #expect(bands.count == 8)
        #expect(bands.allSatisfy { $0.count == 256 && $0.lowerBound.isMultiple(of: 8) })
        #expect(bands.flatMap { $0 } == Array(0..<2048))
    }

    @Test func bandsMatchWholeCloudDispatchAtEveryMip() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device: gpu,queue: queue,assets: .bundled)
        let source = try Assets.bundled.load("shaders/Earth.metal")
        let library = try gpu.makeLibrary(source: String(decoding: source,as: UTF8.self),options: nil)
        let maps = try WeatherMaps(store: store,library: library)
        for regional in [false,true] {
            let ir = try Assets.bundled.load(regional ? "weather/goes.jpg" : "weather/infrared.jpg")
            let tiled = try maps.clouds(ir,regional: regional)
            var pixels = try Pixels(data: ir,format: .r8Unorm)
            if !regional { WeatherMaps.repairDateLine(&pixels) }
            let input = try store.upload(pixels,label: "test")
            let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                width: 4096,height: 2048,mipmapped: true)
            spec.storageMode = .private
            spec.usage = [.shaderRead,.shaderWrite]
            let reference = try #require(gpu.makeTexture(descriptor: spec))
            let cmd = try #require(queue.makeCommandBuffer())
            let encoder = try #require(cmd.makeComputeCommandEncoder())
            var zero: UInt32 = 0
            let baseline = WeatherMaps.clearSky(pixels) + [regional ? Float(1) : Float(0)]
            encoder.setComputePipelineState(maps.cloudKernel)
            encoder.setTexture(input,index: 0)
            encoder.setTexture(reference,index: 1)
            encoder.setBytes(baseline,length: baseline.count*4,index: 0)
            encoder.setBytes(&zero,length: 4,index: 1)
            encoder.dispatchThreadgroups(.init(width:512,height:256,depth:1),
                                          threadsPerThreadgroup:.init(width:8,height:8,depth:1))
            encoder.endEncoding()
            let blit = try #require(cmd.makeBlitCommandEncoder())
            blit.generateMipmaps(for: reference)
            var buffers = [MTLBuffer]()
            for texture in [tiled,reference] {
                let data = try #require(gpu.makeBuffer(length: 12*1024*1024,options: .storageModeShared))
                buffers.append(data)
                var offset = 0
                for i in 0..<texture.mipmapLevelCount {
                    let w = max(1,texture.width>>i), h = max(1,texture.height>>i)
                    let stride = max(256,w)
                    blit.copy(from: texture,sourceSlice:0,sourceLevel:i,sourceOrigin:.init(),
                              sourceSize:.init(width:w,height:h,depth:1),to:data,destinationOffset:offset,
                              destinationBytesPerRow:stride,destinationBytesPerImage:stride*h)
                    offset += stride*h
                }
            }
            blit.endEncoding()
            try store.health.finish(cmd,stage: "cloud_mips")
            #expect(memcmp(buffers[0].contents(),buffers[1].contents(),buffers[0].length) == 0)
        }
    }

    /// Send actual channel messages on the display thread. No real GPU
    /// fault is manufactured. The replacement queue, clock, frame and
    /// mesh upload must all be real for this test to finish.
    @MainActor @Test func reopenEmptyWeekThenLandingSurvivesADeviceReset() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let layer = CAMetalLayer()
        layer.device = device
        layer.pixelFormat = GlobeRenderer.outputFormat
        let size = CGSize(width: 384,height: 480)
        layer.drawableSize = size
        let display = DisplayLoop()
        let cities: [CityPoint] = try (0..<16).map { i in
            let item: [String:Any] = ["id":"test-\(i)","name":"City \(i)",
                "latitude":32+i/4*4,"longitude":-114+i%4*10,"roster":i<8 ? "mine" : "opponent"]
            return try #require(CityPoint(item))
        }
        var look = Look()
        look.mode = "offline"
        look.flags.subtract(["network","rotation","detail"])
        let scene = GlobeScene(cities: cities,display: display,layer: layer,look: look)
        var events = [String]()
        var contacts = [String]()
        var castRows = [[String:Any]]()
        var loadRows = [[String:Any]]()
        var failedRows = [[String:Any]]()
        var firstFrames = [Bool]()
        scene.emit = { name, data in
            if name == "firstFrame" { firstFrames.append(data == nil) }
            if name == "castHit", let value = data as? [String:Any],
               let cue = value["cue"] as? String { contacts.append(cue) }
            if name == "telemetry", let value = data as? [String:Any],
               let event = value["event"] as? String {
                events.append(event)
                if let row = value["properties"] as? [String:Any] {
                    if event == "client.globe.cast" { castRows.append(row) }
                    if event == "client.globe.load_failed" { loadRows.append(row) }
                    if event == "client.globe.renderer_failed" { failedRows.append(row) }
                }
            }
        }
        display.start(layer: layer) { [weak scene] in scene?.draw() }
        defer { display.stop() }
        func perform<T>(_ work: @escaping () -> T) async -> T {
            await withCheckedContinuation { reply in
                display.post { reply.resume(returning: work()) }
            }
        }
        func call(_ name: String,_ argument: Any?) async -> Bool {
            await withCheckedContinuation { result in
                display.post {
                    scene.command(FlutterMethodCall(methodName: name,arguments: argument)) { response in
                        result.resume(returning: !(response is FlutterError))
                    }
                }
            }
        }
        func eventually(_ condition: @escaping () -> Bool) async -> Bool {
            for _ in 0..<400 {
                if await perform(condition) { return true }
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
            return false
        }
        await perform {
            scene.resize(V2(128,160),pixels: size,maximum: 60,visible: false)
            scene.load(device: device,assets: .bundled)
        }
        try #require(await call("attach",[:]))
        #expect(await perform { firstFrames.isEmpty })
        await perform { scene.resize(V2(128,160),pixels: size,maximum: 60,visible: true) }
        #if targetEnvironment(simulator)
        // A test layer has no real screen to acknowledge hardware presentation.
        try #require(await eventually { firstFrames == [true] })
        #endif
        try #require(await call("pose","home"))
        let empty: [String:Any] = ["cities":[],"animate":false,"liveWeather":false,"bottomInset":0]
        let rows = cities.enumerated().map { i,city -> [String:Any] in
            ["id":city.key,"metric":i%2 == 0 ? "rain" : "snow","ring":city.roster.rawValue,
             "readings":["rain":NSNull(),"snow":NSNull()]]
        }
        var full = empty
        full["cities"] = rows
        for _ in 0..<3 {
            try #require(await call("setBarValues",empty))
            try await Task.sleep(nanoseconds: 60_000_000)
            try #require(await call("setBarValues",full))
            try #require(await call("bars",["metric":"rain","period":"week"]))
            try #require(await call("sheetActive",false))
            try await Task.sleep(nanoseconds: 60_000_000)
        }
        let cast: [String:Any] = ["action":"place","slot":"hero","model":"mascot","clip":"landing",
                                  "plane":"globe","height":62,"x":0.5,"y":0.65,"fill":0.0]
        try #require(await call("cast",cast))
        try #require(await eventually { scene.renderSnapshot.cast })
        let radar = try Assets.bundled.load("weather/radar.png")
        try #require(await call("map",["layer":"radar","bytes":FlutterStandardTypedData(bytes:radar)]))
        let broken = FlutterStandardTypedData(bytes:Data([0,1,2]))
        let accepted = await call("map",["layer":"clouds","bytes":broken])
        #expect(!accepted)
        let loads = await perform { loadRows }
        #expect(loads.count == 1)
        #expect(loads.first?["source"] as? String == "clouds")
        #expect(loads.first?["reason"] as? String == "decode")
        await perform { scene.suspend(); scene.resume() }
        try await Task.sleep(nanoseconds: 750_000_000)
        let before = await perform { scene.renderSnapshot }
        let retired = try #require(before.health)
        #expect(before.lineup.count == 16 && before.bars == 0 && before.cast && before.maps == 1)
        #expect(await perform { !events.contains("client.globe.gpu_reset") })
        // Queue an obsolete take, then replace it before either worker
        // posts a pose. The surviving pair must not replay on recovery.
        let win = ["action":"play","slot":"hero","clip":"cheer","cue":"win"]
        let stamp = ["action":"play","slot":"hero","clip":"cheer","cue":"stamp"]
        try #require(await call("cast",win))
        try #require(await call("cast",stamp))
        // A widget can follow the actor both before and after contact.
        // Neither layout should replace the take or start a second event.
        var moved = cast
        moved["clip"] = "cheer"
        moved["cue"] = "stamp"
        moved["x"] = 0.47
        try #require(await call("cast",moved))
        try #require(await eventually { contacts == ["stamp"] })
        moved["height"] = 67
        try #require(await call("cast",moved))
        retired.failed(RenderFault("command_error","surface_cast",code: 2,simulated:true))
        retired.failed(RenderFault("command_error","markers",code: 2,simulated:true))
        try #require(await eventually {
            events.contains("client.globe.renderer_recovered") && scene.renderSnapshot.cast
        })
        try await Task.sleep(nanoseconds: 650_000_000)
        #expect(await perform { contacts } == ["stamp"])
        let after = await perform { scene.renderSnapshot }
        #expect(after.health != nil && after.health !== retired)
        #expect(after.lineup == before.lineup && after.bars == 0 && after.maps == 1)
        #expect(abs(after.pose.zoom-before.pose.zoom) < 0.01)
        #expect(abs(after.pose.latitude-before.pose.latitude) < 0.01)
        #expect(abs(after.pose.longitude-before.pose.longitude) < 0.01)
        try #require(await eventually {
            castRows.contains { $0["cue"] as? String == "stamp" && $0["phase"] as? String == "finish" }
        })
        await perform { scene.reducedMotion = true }
        try #require(await call("cast",["action":"interact","slot":"hero","move":"spin","prop":"snowGauge"]))
        try #require(await eventually {
            castRows.contains { $0["move"] as? String == "spin" && $0["phase"] as? String == "finish" }
        })
        let performed = await perform { castRows.map {
            ($0["action"] as? String ?? "")+"/"+($0["phase"] as? String ?? "")
        } }
        #expect(performed.filter { $0 == "place/start" }.count == 1)
        #expect(performed.filter { $0 == "play/start" }.count == 2)
        #expect(performed.filter { $0 == "play/finish" }.count == 1)
        #expect(performed.filter { $0 == "play/cancel" }.count == 1)
        #expect(performed.suffix(2) == ["interact/start","interact/finish"])
        try #require(await call("cast",["action":"clear","slot":"hero"]))
        try #require(await eventually { !scene.renderSnapshot.cast })
        let incidents = await perform { events.filter { $0.contains("renderer") || $0.contains("gpu_reset") } }
        #expect(incidents == ["client.globe.gpu_reset","client.globe.renderer_recovered"])
        await perform { display.loseClockForStudy() }
        try #require(await eventually {
            events.filter { $0 == "client.globe.renderer_recovered" }.count == 2
        })
        let restored = await perform { scene.renderSnapshot }
        #expect(restored.health != nil && restored.health !== after.health)
        #expect(restored.bars == 0 && restored.lineup == before.lineup)
        // Exhaust the two retries in this window. A duplicate callback
        // on the retired renderer must not report a second terminal loss.
        let third = RenderFault("command_error","surface",code:2,simulated:true)
        restored.health?.failed(third)
        restored.health?.failed(third)
        try #require(await eventually { failedRows.count == 1 })
        let failure = await perform { failedRows.first }
        #expect((failure as NSDictionary?) == (third.properties as NSDictionary))
        let suffix = await perform { events.filter {
            $0.contains("renderer") || $0.contains("gpu_reset")
        }.suffix(2) }
        #expect(suffix == ["client.globe.gpu_reset","client.globe.renderer_failed"])
        #if targetEnvironment(simulator)
        #expect(await perform { firstFrames == [true] })
        #endif
    }
}

struct CastCueTests {
    private func take(_ name: String) throws -> CastTake {
        try CastTake(data: Assets.bundled.load("cast/motion-\(name).cue"))
    }

    @Test func commandsNeverTreatChannelStringsAsAssetPaths() throws {
        var command: [String:Any] = ["action":"play","slot":"hero","clip":"cheer","cue":"stamp"]
        guard case .play("hero",.cheer,let request) = CastCommand.read(command) else {
            Issue.record("Missing cue request")
            return
        }
        #expect(request?.name == "stamp")
        for name in ["", "..", "../stamp", "a.cue", "win/nested", String(repeating:"a",count:65)] {
            command["cue"] = name
            #expect(CastCommand.read(command) == nil)
        }
        command["cue"] = "win"
        command["prop"] = "crown"
        #expect(CastCommand.read(command) == nil)
        command["propCue"] = "crownLift"
        #expect(CastCommand.read(command) != nil)
        command.removeValue(forKey:"cue")
        #expect(CastCommand.read(command) == nil)
    }

    @Test func weatherAndTitlePiecesCanStandAlone() throws {
        // A catalog companion may work in a pair before it has a public
        // model. These five must also accept a direct placement by name.
        let view = Projection(pose:Pose(0,0),size:V2(320,568),tilt:false)
        for key in ["snowDump","rainBurst","heatShimmer","coldSnap","titleGauge"] {
            let command = CastCommand.read(["action":"place","slot":"piece","model":key,
                                            "plane":"card","x":0.5,"y":0.55,"height":120,"fill":0])
            guard case .place("piece",let model,_,_,_,nil) = command else {
                Issue.record("Missing standalone placement for \(key)")
                continue
            }
            #expect(model.rawValue == key)
            #expect(model.fit.center == 0.5 && model.fit.foot == 0.934)
            #expect(model.fit.extent == 0.846 && model.fit.pitch == 5*radians)
            #expect(CastPreview().anchor(in:view,for:model).plane == .card)
        }
    }

    @Test func catalogMatchesTheActualSkinsAndEverySharedCity() throws {
        let library = CastCueLibrary(assets: .bundled)
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let raw = try Assets.bundled.load("cast/motion-catalog.json")
        let book = try #require(try JSONSerialization.jsonObject(with: raw) as? [String:Any])
        let cues = try #require(book["cues"] as? [String:[String:Any]])
        let pieces = try #require(book["pieces"] as? [String:[String:NSNumber]])
        var pairedOnly = Set<String>()
        for (name,fit) in pieces {
            // Catalog companions share the primary transform. A standalone
            // anchor is optional, but every such rig must load below.
            guard let model = CastModel(rawValue:name) else {
                pairedOnly.insert(name)
                continue
            }
            let placement = model.fit
            #expect(placement.center == fit["center"]?.floatValue)
            #expect(placement.foot == fit["foot"]?.floatValue)
            #expect(placement.extent*0.5 == fit["scale"]?.floatValue)
            #expect(placement.pitch == fit["pitch"].map { $0.floatValue*radians })
            if let reveal = model.reveal { #expect(cues[reveal]?["rig"] as? String == name) }
        }
        var joints = [String:[CastMesh.Joint]]()
        func bones(_ rig: String) throws -> [CastMesh.Joint] {
            if let cached = joints[rig] { return cached }
            let item = try autoreleasepool {
                let model = try Assets.bundled.load("cast/\(rig).cast")
                return try CastAsset(device: gpu,package: model).mesh.joints
            }
            joints[rig] = item
            return item
        }
        var checked = Set<String>()
        for (name,entry) in cues {
            let rig = try #require(entry["rig"] as? String)
            let models = rig == "city" ? CastModel.allCases.filter(\.isCity) : [CastModel(rawValue:rig)].compactMap { $0 }
            var args = ["cue":name]
            if let prop = entry["prop"] as? String {
                args["prop"] = prop
                args["propCue"] = entry["propCue"] as? String
            }
            let request = try #require(CastCueRequest(args))
            for model in models {
                let skeleton = try bones(model.rawValue)
                let tracks = try library.load(request,model: model,joints: skeleton)
                checked.insert(tracks.primary.name)
                if let piece = tracks.companion {
                    try piece.check(model: piece.rig,bones: bones(piece.rig))
                    #expect(piece.impacts.isEmpty && piece.duration == tracks.primary.duration)
                    checked.insert(piece.name)
                    pairedOnly.remove(piece.rig)
                }
                let target = tracks.primary.sample(0.1,reduced: true)
                #expect(target.light == 0)
            }
        }
        #expect(checked == Set(cues.keys))
        #expect(pairedOnly.isEmpty)
        #expect(CastModel.allCases.filter(\.isCity).count == 72)
        let title = try #require(CastCueRequest(["cue":"titleBeat"]))
        let lockup = try library.load(title,model:.snowGauge,joints:bones("snowGauge"))
        #expect(lockup.primary.impacts == [228])
        #expect(lockup.companion?.rig == "titleGauge" && lockup.companion?.name == "titleSet")
        #expect(lockup.companion?.impacts.isEmpty == true)
        #expect(lockup.primary.still == 900 && lockup.companion?.still == 900)
        let drop = try #require(CastCueRequest(["cue":"drop"]))
        let horse = try bones("cityCheyenne")
        let solo = try library.load(drop,model:.cityCheyenne,joints:horse)
        #expect(solo.companion == nil && solo.primary.impacts == [132])
        let hero = try bones("mascot")
        for name in ["stamp","win","leanClose","spinFront"] {
            let request = try #require(CastCueRequest(["cue":name]))
            let pair = try library.load(request,model:.mascot,joints:hero)
            #expect(pair.companion != nil)
        }
        // The primary request loads its companion automatically. Only
        // the primary reports a contact on their shared clock.
        for (weather,prop,tick) in [("Snow","snowDump",285),("Rain","rainBurst",294),
                                    ("Heat","heatShimmer",276),("Cold","coldSnap",285)] {
            for (actor,model,joints) in [("City",CastModel.cityCheyenne,horse),("Hero",.mascot,hero)] {
                let request = try #require(CastCueRequest(["cue":"big"+weather+actor]))
                let pair = try library.load(request,model:model,joints:joints)
                #expect(pair.primary.impacts == [tick])
                #expect(pair.companion?.name == prop+actor)
                #expect(pair.companion?.impacts.isEmpty == true)
            }
        }
        for bad in [["cue":"drop"],["cue":"unknown"],["cue":"stamp","prop":"crown","propCue":"crownLift"]] {
            let request = try #require(CastCueRequest(bad))
            #expect(throws: CastTake.Failure.self) {
                _ = try library.load(request,model:.mascot,joints:hero)
            }
        }
        library.trim()
        let reloaded = try library.load(drop,model:.cityCheyenne,joints:horse)
        #expect(reloaded.primary.name == "drop")
    }

    @Test func everyOrderedRivalryHasOneClockAndOnePrimaryHit() throws {
        let library = CastCueLibrary(assets:.bundled)
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        // Adjacent entries are the original partners, in both directions.
        let cast: [(CastModel,String)] = [
            (.bearAvatar,"Bear"),(.boltAvatar,"Bolt"),(.cactusAvatar,"Cactus"),(.penguinAvatar,"Penguin"),
            (.sunAvatar,"Sun"),(.snowmanAvatar,"Snowman"),(.yetiAvatar,"Yeti"),(.dropAvatar,"Drop")
        ]
        let bones = try cast.map { model,_ in
            try CastAsset(device:gpu,package:Assets.bundled.load("cast/\(model.rawValue).cast")).mesh.joints
        }
        for (beat,tick) in [("Stare",246),("Flex",330),("Slump",330),("Shake",288)] {
            for (i,(left,name)) in cast.enumerated() {
                let key = "duel"+beat+name
                let original = try #require(CastCueRequest(["cue":key]))
                let automatic = try library.load(original,model:left,joints:bones[i])
                #expect(automatic.companion?.name == "rival"+beat+cast[i ^ 1].1)
                for (j,(right,rival)) in cast.enumerated() {
                    let partner = "rival"+beat+rival
                    let request = try #require(CastCueRequest(["cue":key,"prop":right.rawValue,"propCue":partner]))
                    let pair = try library.load(request,model:left,joints:bones[i])
                    let part = try #require(pair.companion)
                    try part.check(model:right.rawValue,bones:bones[j])
                    #expect(pair.primary.name == key && pair.primary.impacts == [tick])
                    #expect(part.name == partner && part.rig == right.rawValue && part.impacts.isEmpty)
                    #expect(part.duration == pair.primary.duration && part.still == pair.primary.still)
                    for quiet in [false,true] {
                        let actor = CastPlayback(pair,slot:"match")
                        let start = 1024.0, time = start+Double(tick)/600
                        actor.begin(at:start)
                        var hits = [[String:Any]]()
                        func commit(_ t: Double) {
                            actor.committed(at:t,reduced:quiet) { hits.append($0) }
                        }
                        let poses = actor.sample(at:time,quiet:quiet,city:CastPose())
                        let seconds = Float(time-start)
                        let a = pair.primary.sample(seconds,reduced:quiet)
                        let b = part.sample(seconds,reduced:quiet)
                        #expect(poses.0.matrices(bones[i]) == a.matrices(bones[i]))
                        #expect(poses.1?.matrices(bones[j]) == b.matrices(bones[j]))
                        if !quiet { commit(time-1.0/600) }
                        #expect(hits.isEmpty)
                        commit(quiet ? start : time)
                        #expect(hits.count == 1)
                        commit(time)
                        commit(time+10)
                        #expect(hits.count == 1 && !actor.hasContacts)
                        let hit = try #require(hits.first)
                        #expect(hit["cue"] as? String == key && hit["slot"] as? String == "match")
                        #expect(hit["tick"] as? Int == tick && hit["reduced"] as? Bool == quiet)
                    }
                }
            }
        }
    }

    @Test func matchingTimingAloneCannotAuthorizeAPartner() throws {
        let library = CastCueLibrary(assets:.bundled)
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let bear = try CastAsset(device:gpu,package:Assets.bundled.load("cast/bearAvatar.cast")).mesh
        for (cue,prop,part) in [
            ("duelFlexBear","yetiAvatar","rivalSlumpYeti"), // identical duration and still
            ("duelSlumpBear","boltAvatar","rivalFlexBolt"),
            ("duelShakeBear","yetiAvatar","rivalShakeBolt"),
            ("duelStareBear","boltAvatar","rivalStareYeti"),
            ("duelStareBear","bearAvatar","duelStareBear"),
            ("duelFlexBear","yetiAvatar","duelFlexYeti"),
            ("duelStareBear","bearAvatar","arriveBear"),
            ("duelShakeBear","titleGauge","titleSet"),
            ("duelFlexBear","mascot","rivalFlexMascot"),
            ("duelStareBolt","bearAvatar","rivalStareBear"),
            ("rivalFlexBear","boltAvatar","rivalFlexBolt"),
            ("pickedBear","boltAvatar","rivalFlexBolt")
        ] {
            let request = try #require(CastCueRequest(["cue":cue,"prop":prop,"propCue":part]))
            #expect(throws: CastTake.Failure.wrongRig) {
                _ = try library.load(request,model:.bearAvatar,joints:bear.joints)
            }
        }
    }

    @MainActor @Test func loadingAnotherBeatHoldsBothFiguresAndSilencesThePreviousClock() async throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device:gpu,queue:queue,assets:.bundled)
        let view = Projection(pose:Pose(0,0),size:V2(390,844),tilt:false)
        // Defer the worker's display callback until both contacts have
        // passed on the outgoing clock.
        let display = DisplayLoop()
        defer { display.stop() }
        let stage = CastStage(store:store,display:display)
        stage.configure(["GLOBE_CAST_DEMO":"on","GLOBE_CAST_MODEL":"bearAvatar",
                         "GLOBE_CAST_CUE":"duelStareBear","GLOBE_CAST_PROP":"bearAvatar",
                         "GLOBE_CAST_PROP_CUE":"rivalStareBear"])
        stage.begin(at:10)
        var hits = [String]()
        stage.reportHit = { if let cue = $0["cue"] as? String { hits.append(cue) } }
        func frame(_ time: Double) -> Int? {
            let count = stage.sample(now:time,view:view,hot:false,reduced:false)?.count
            stage.committed()
            return count
        }
        #expect(frame(10.1) == 2)
        let play = try #require(CastCommand.read(["action":"play","slot":"demo","cue":"duelFlexBear",
                                                  "prop":"yetiAvatar","propCue":"rivalFlexYeti"]))
        #expect(stage.apply(play,now:10.2,reduced:false))
        #expect(frame(10.45) == 2)
        #expect(frame(11) == 2)
        #expect(hits.isEmpty)
        let layer = CAMetalLayer()
        layer.device = gpu
        display.start(layer:layer) {}
        // Advance synthetic display time, without depending on the load
        // finishing on any particular frame. Rebind at a new position.
        let layout = try #require(CastCommand.read([
            "action":"place","slot":"demo","model":"bearAvatar","cue":"duelFlexBear",
            "prop":"yetiAvatar","propCue":"rivalFlexYeti",
            "plane":"card","x":0.5,"y":0.6,"height":104,"fill":0
        ]))
        for i in 0..<200 {
            let done = await withCheckedContinuation { reply in
                display.post {
                    let t = 12+Double(i)
                    #expect(frame(t) == 2)
                    #expect(stage.apply(layout,now:t+0.1,reduced:false))
                    #expect(frame(t+0.6) == 2)
                    #expect(frame(t+0.9) == 2)
                    reply.resume(returning:!hits.isEmpty)
                }
            }
            if done { break }
            try await Task.sleep(nanoseconds:10_000_000)
        }
        #expect(hits == ["duelFlexBear"])
    }

    @Test func authoredTimingSurvivesSkipsAndReducedMotion() throws {
        for (name,prop,tick) in [("stamp","stampStrike",252),("win","crownLift",540),
                                 ("drop","puffBurst",132),("titleBeat","titleSet",228)] {
            let primary = try take(name), piece = try take(prop)
            let tracks = CastTracks(primary:primary,companion:piece)
            let start = 1_234_567.0
            let when = start+Double(tick)/600
            for reduced in [false,true] {
                let actor = CastPlayback(tracks,slot:"hero")
                actor.begin(at:start)
                var output = [[String:Any]]()
                func commit(_ time: Double) {
                    actor.committed(at: time,reduced:reduced) { output.append($0) }
                }
                let pair = actor.sample(at:when,quiet:reduced,city:CastPose())
                #expect(pair.1 != nil && output.isEmpty)
                if reduced {
                    #expect(pair.0.light == 0 && pair.1?.light == 0)
                    commit(start)
                } else {
                    commit(when-1.0/1200)
                    #expect(output.isEmpty)
                    actor.begin(at:when) // A rebind may not reset the clock.
                    commit(when)
                }
                #expect(output.count == 1)
                commit(when+5)
                #expect(output.count == 1 && !actor.hasContacts)
                let event = try #require(output.first)
                #expect(event["slot"] as? String == "hero")
                #expect(event["cue"] as? String == name)
                #expect(event["tick"] as? Int == tick && event["index"] as? Int == 0)
                #expect(event["hit"] as? Double == Double(tick)/600)
                #expect(event["seconds"] as? Double == Double(primary.duration)/600)
                #expect(event["reduced"] as? Bool == reduced)
            }
        }
    }

    @Test func multiContactLoopsNeverReplayOrEmitIdleFeedback() throws {
        let sheet = CastTake.Sheet(version:1,rig:"city",name:"steps",duration:600,still:300,
                                  impacts:[120,240,360],hit:0.2,seconds:1,loop:true,
                                  curves:["base.t":[0,0,0,0,600,10000,0,0]])
        let compressed = try (JSONEncoder().encode(sheet) as NSData).compressed(using: .lzfse)
        let tracks = CastTracks(primary:try CastTake(data:compressed as Data),companion:nil)
        for quiet in [false,true] {
            let actor = CastPlayback(tracks,slot:"toy")
            actor.begin(at:10)
            var hits = [Int]()
            for t in [10.03,10.51,11.5,12,13] {
                actor.committed(at:t,reduced:quiet) { if let tick = $0["tick"] as? Int { hits.append(tick) } }
            }
            #expect(hits == (quiet ? [120] : [120,240,360]))
            var idle = CastPose()
            idle["tail"].shift.x = 0.4
            let sampled = actor.sample(at:11.25,quiet:quiet,city:idle).0
            #expect(sampled["base"].shift.x == (quiet ? 0.5 : 0.25))
            #expect(sampled["tail"].shift.x == (quiet ? 0 : 0.4))
        }
        let silent = CastPlayback(CastTracks(primary:try take("idleBreath"),companion:nil),slot:"hero")
        silent.begin(at:1)
        #expect(!silent.hasContacts)
    }

    @Test func pairedDrawsAreAtomicAndFallbackCannotProducePhantomHits() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device:gpu,queue:queue,assets:.bundled)
        let view = Projection(pose:Pose(0,0),size:V2(390,844),tilt:false)
        let stage = CastStage(store: store,display:DisplayLoop())
        stage.configure(["GLOBE_CAST_DEMO":"on","GLOBE_CAST_CUE":"stamp"])
        stage.begin(at:10)
        var hits = [String]()
        stage.reportHit = { if let cue = $0["cue"] as? String { hits.append(cue) } }
        func frame(_ tick:Double,hot:Bool = false) -> Int? {
            stage.sample(now:10+tick/600,view:view,hot:hot,reduced:false)?.count
        }
        #expect(frame(251) == 2)
        stage.committed()
        #expect(frame(252) == 2) // Simulated missed drawable, no commit.
        #expect(frame(254,hot:true) == 0)
        stage.committed()
        #expect(hits.isEmpty)
        #expect(frame(260) == 2)
        stage.committed()
        #expect(hits == ["stamp"])
        stage.apply(.clear("demo"),now:11,reduced:false)
        #expect(frame(601) == 0)
        stage.committed()
        #expect(hits == ["stamp"])
    }
}

struct GlobeTelemetryTests {
    private func point(_ time:Double,_ count:Int,_ x:Float=201,_ y:Float=440,
                       span:Float=0, angle:Float=0) -> TouchSample {
        TouchSample(point:V2(x,y),span:span,time:time,count:count,angle:angle)
    }

    @Test func aSingleStrokeOwnsOneTwoAndOneContactAndDoesNotEmitOnMoves() throws {
        var logger = GlobeGesture()
        var camera = GlobeCamera(pose:Pose(33,-90,2),at:1)
        camera.begin(at:1)
        let start = point(1,1), second = point(1.05,2,span:120)
        let pinch = point(1.10,2,220,432,span:230,angle:.pi+0.1)
        let last = point(1.26,1)
        logger.begin(start,previous:nil,reading:GlobeViewReading(camera),duel:false)
        logger.begin(second,previous:start,reading:GlobeViewReading(camera),duel:false)
        logger.begin(pinch,previous:second,reading:GlobeViewReading(camera),duel:false)
        logger.resistance(true)
        logger.explore()
        logger.begin(last,previous:pinch,reading:GlobeViewReading(camera),duel:false)
        #expect(logger.flush(at:2) == nil)
        let output = logger.finish(at:1.32,end:GlobeViewReading(camera),coast:true)
        try #require(output.count == 1)
        let row = output[0]
        #expect(row["kind"] as? String == "pinch")
        #expect(row["fingers"] as? Int == 2 && row["duration_ms"] as? Int == 320)
        #expect(row["start_zoom"] as? Double == 2 && row["end_lon"] as? Double == -90)
        for name in ["coast","panned","pinched","rotated","explored","rubber_band"] {
            #expect(row[name] as? Bool == true)
        }
        #expect(row.count <= 30)
        #expect(logger.finish(at:1.4,end:GlobeViewReading(camera)).isEmpty)
        #expect(!row.keys.contains("point") && !row.keys.contains("slot"))
    }

    @Test func doubleTapReplacesPendingSingleAndSinglesRetainTheirOwnFingerUpTime() throws {
        var logger = GlobeGesture()
        let frame = GlobeViewReading(GlobeCamera(pose:Pose(41,-86),at:0))
        func touch(_ time:Double) {
            logger.begin(point(time,1),previous:nil,reading:frame,duel:false)
        }
        touch(0)
        #expect(logger.finish(at:0.08,end:frame,hit:GlobeHit(target:.bar,city:"chicago"),tap:true,until:0.34).isEmpty)
        #expect(logger.flush(at:0.3) == nil)
        let queued = logger.flush(at:0.35)
        let tap = try #require(queued)
        #expect(tap["duration_ms"] as? Int == 80 && tap["city_id"] as? String == "chicago")
        #expect(logger.flush(at:1) == nil)
        touch(1)
        #expect(logger.finish(at:1.03,end:frame,tap:true,until:1.34).isEmpty)
        touch(1.14)
        let events = logger.finish(at:1.2,end:frame,double:true)
        try #require(events.count == 1)
        #expect(events[0]["kind"] as? String == "double_tap")
        #expect(events[0]["duration_ms"] as? Int == 200)
        #expect(logger.flush(at:2) == nil)
    }

    @Test func tiltAndTwistUseTheActualComparisonCameraAndUnorderedTouches() throws {
        let pose = DuelPose(normal:V3(0,0,1),right:V3(1,0,0),elevation:13*radians,distance:0.6,center:V2(0.5,0.4))
        let frame = GlobeViewReading(pose)
        var logger = GlobeGesture()
        let single = point(0,1)
        logger.begin(single,previous:nil,reading:frame,duel:true)
        logger.begin(point(0.1,1,201,363),previous:single,reading:frame,duel:true)
        let tilt = try #require(logger.finish(at:0.2,end:frame).first)
        #expect(tilt["kind"] as? String == "tilt" && tilt["start_tilt"] as? Double == 77)
        let pair = point(1,2,span:150)
        let reversed = point(1.1,2,span:150,angle:.pi)
        logger.begin(pair,previous:nil,reading:frame,duel:true)
        logger.begin(reversed,previous:pair,reading:frame,duel:true)
        #expect(logger.active?.rotated == false)
        logger.begin(point(1.2,2,span:150,angle:0.4),previous:reversed,reading:frame,duel:true)
        let turn = try #require(logger.finish(at:1.3,end:frame).first)
        #expect(turn["kind"] as? String == "rotate")
        #expect(turn["duel"] as? Bool == true && turn["rubber_band"] as? Bool == true)
    }

    @Test func bothLensLimitsAreRecordedWithoutWaitingForTheSpring() {
        for ratio: Float in [0.01,150] {
            var camera = GlobeCamera(pose:Pose(25,0,2),at:1)
            camera.beginPinch(at:1)
            #expect(!camera.resisting)
            camera.pinch(ratio:ratio,around:V2(201,437),at:1.01)
            #expect(camera.resisting)
        }
    }

    @MainActor @Test func realSceneChangesTheClockOnNotificationAndReportsEachRequestOnce() throws {
        var look = Look()
        look.mode = "offline"
        let display = DisplayLoop()
        let city = try #require(CityPoint(["name":"Seattle","id":"seattle","latitude":47,"longitude":-122]))
        let scene = GlobeScene(cities:[city],display:display,layer:CAMetalLayer(),look:look,
                               pacing:FramePacing(heat:.nominal,lowPower:false))
        var rates = [[String:Any]]()
        var thermal = [[String:Int]]()
        scene.emit = { name,payload in
            guard name == "telemetry", let packet = payload as? [String:Any],
                  let row = packet["properties"] as? [String:Any] else { return }
            #expect(JSONSerialization.isValidJSONObject(packet))
            if packet["event"] as? String == "client.globe.thermal_changed" {
                thermal.append(row as? [String:Int] ?? [:])
            }
            guard packet["event"] as? String == "client.globe.rate_changed" else { return }
            #expect(row["to_hz"] as? Int == display.rate)
            rates.append(row)
        }
        scene.resize(V2(402,874),pixels:CGSize(width:1206,height:2622),maximum:120,visible:true)
        let now = CACurrentMediaTime()
        scene.input(point(now,1),.began,received:now)
        #expect(display.rate == 120)
        // No frame, command buffer, timer or GPU callback in between.
        scene.powerChanged(heat:.fair,lowPower:false)
        #expect(display.rate == 60)
        scene.powerChanged(heat:.fair,lowPower:false)
        scene.input(point(now+0.01,0),.cancelled,received:now+0.01)
        scene.input(point(now+0.1,1),.began,received:now+0.1)
        scene.powerChanged(heat:.critical,lowPower:false)
        scene.powerChanged(heat:.serious,lowPower:false)
        scene.powerChanged(heat:.fair,lowPower:false)
        scene.powerChanged(heat:.nominal,lowPower:false)
        #expect(display.rate == 60)
        #expect(rates.compactMap { $0["from_hz"] as? Int } == [60,120,60,30])
        #expect(rates.compactMap { $0["to_hz"] as? Int } == [120,60,30,60])
        #expect(rates.compactMap { $0["reason"] as? String } == ["active","thermal","thermal","thermal"])
        #expect(rates.compactMap { $0["thermal"] as? Int } == [0,1,3,2])
        #expect(rates.allSatisfy { $0["active"] as? Bool == true && $0["low_power"] as? Bool == false })
        #expect(thermal == [["from":0,"to":1],["from":1,"to":3],["from":3,"to":2],
                            ["from":2,"to":1],["from":1,"to":0]])
    }

    @MainActor @Test func realSceneHandlesCancelDuelPinchExitSheetAndFlightEdgesOnce() throws {
        var look = Look()
        look.mode = "offline"
        look.flags.insert("flight")
        let cities = try ["seattle","portland"].enumerated().map { index,key in
            try #require(CityPoint(["name":key,"id":key,"latitude":47-index*2,"longitude":-122]))
        }
        let scene = GlobeScene(cities:cities,display:DisplayLoop(),layer:CAMetalLayer(),look:look)
        var events = [(String,[String:Any])]()
        scene.emit = { name,payload in
            guard name == "telemetry", let packet = payload as? [String:Any],
                  let event = packet["event"] as? String, let data = packet["properties"] as? [String:Any]
            else { return }
            events.append((event,data))
        }
        func rows(_ name:String) -> [[String:Any]] {
            events.compactMap { $0.0 == "client.globe."+name ? $0.1 : nil }
        }
        func call(_ name:String,_ payload:Any? = nil) {
            scene.command(FlutterMethodCall(methodName:name,arguments:payload)) { value in
                #expect(!(value is FlutterError))
            }
        }
        let t = CACurrentMediaTime()
        func touch(_ dt:Double,_ count:Int,_ phase:UITouch.Phase,_ span:Float=0) {
            scene.input(point(t+dt,count,201,437,span:span),phase,received:t+dt)
        }
        call("attach",[:])
        call("sheetActive",true)
        call("sheetActive",true)
        call("sheetActive",false)
        #expect(rows("sheet_active").compactMap { $0["active"] as? Bool } == [true,false])
        call("focus",0)
        touch(0,1,.began)
        touch(0.02,0,.cancelled)
        #expect(rows("flight").compactMap { $0["phase"] as? String } == ["start","cancel"])
        #expect(rows("flight").first?["city_id"] as? String == "seattle")
        #expect(rows("gesture").first?["cancelled"] as? Bool == true)
        scene.reducedMotion = true
        call("effects",Array(look.flags))
        call("back")
        #expect(rows("flight").last?["phase"] as? String == "finish")
        let pair:[String:Any] = ["left":["id":"seattle","metric":"snow","points":2] as [String:Any],
                                "right":["id":"portland","metric":"snow","points":5] as [String:Any],
                                "insets":[0,200,0,190],"animate":false]
        call("focusPair",pair)
        touch(0.2,2,.began,120)
        touch(0.3,2,.moved,68)
        touch(0.33,1,.ended)
        #expect(rows("gesture").count == 1)
        touch(0.36,0,.ended)
        let exit = try #require(rows("gesture").last)
        #expect(rows("gesture").count == 2)
        #expect(exit["kind"] as? String == "pinch")
        #expect(exit["pinch_exit"] as? Bool == true && exit["rubber_band"] as? Bool == true)
        #expect(rows("duel").compactMap { $0["source"] as? String } == ["button","pinch"])
        call("clearFocus")
        #expect(rows("duel").count == 2)
        touch(1,1,.began)
        scene.suspend()
        scene.suspend()
        #expect(rows("gesture").count == 3 && rows("gesture").last?["cancelled"] as? Bool == true)
    }

    @Test func menuCloseAndShareOutcomeAreBounded() throws {
        var session = MenuSession()
        let t1 = session.begin()
        session.selected()
        let afterChoice = session.dismissed(t1)
        let t2 = session.begin()
        let obsolete = session.dismissed(t1)
        let cancelledOnce = session.dismissed(t2)
        let repeated = session.dismissed(t2)
        #expect(!afterChoice && !obsolete && cancelledOnce && !repeated)
        let cancelled = ResultShare.outcome(false,nil)
        #expect(cancelled["completed"] as? Bool == false && cancelled["activity"] == nil)
        #expect(ResultShare.outcome(true,.copyToPasteboard)["activity"] as? String == "copy")
        let custom = UIActivity.ActivityType(rawValue:"example.private")
        #expect(ResultShare.outcome(true,custom)["activity"] as? String == "other")
    }
}

struct GlobeRenderTelemetryTests {
    @Test func activeWindowsExcludeRestAndTrackGapsAndRefusedDrawsOnce() throws {
        var window = GlobeBudget()
        let costs = GPUWindow()
        // 12 ms at 120 Hz misses budget, 12 ms at 60 Hz does not.
        _ = costs.add(12,hz:120,active:true)
        _ = costs.add(12,hz:60,active:true)
        _ = costs.add(20,hz:60,active:false)
        _ = costs.add(.nan,hz:60,active:true)
        func frame(_ t:Double, _ hz:Int = 120, _ submitted:Bool = true, _ active:Bool = true) -> Bool {
            window.frame(at:t,hz:hz,submitted:submitted,active:active)
        }
        for i in 0...600 where i != 8 {
            #expect(!frame(Double(i)/120,120,i != 20))
        }
        #expect(!frame(5.05,30,true,false))
        #expect(!frame(95,30,true,false))
        for i in 0..<300 { #expect(!frame(100+Double(i)/60,60)) }
        #expect(frame(105,60))
        let event = window.report(gpu:costs.drain(),thermal:1)
        #expect(event["frames"] as? Int == 900)
        #expect(event["missed"] as? Int == 2)
        #expect(event["over_budget"] as? Int == 1)
        #expect(event["duration_ms"] as? Int == 10000)
        #expect(event["requested_hz"] as? Int == 60)
        #expect(event["gpu_ms"] as? Double == 12)
        #expect(event["max_ms"] as? Double == 16.667)
        #expect(event["thermal"] as? Int == 1)
        #expect(costs.drain().samples == 0)
        window.pause()
        #expect(!frame(950,60))
        #expect(!frame(950.01,60))
        #expect(JSONSerialization.isValidJSONObject(event))
    }

    @Test func qualityNamesFollowActualPixelScaleAndOnlyChangeAtEdges() {
        var quality = AdaptiveQuality()
        func tier(_ scale:Float = 3, _ mode:RenderQuality = .automatic) -> GlobeResolution {
            GlobeResolution(mode:mode,density:scale,quality:quality)
        }
        let initial = tier()
        #expect(initial.change(from:nil,hz:120,thermal:0) == nil)
        quality.update(at:1,heat:.fair,mode:.automatic)
        let air = tier()
        #expect(air.change(from:initial,hz:60,thermal:1)?["to"] as? String == "3x_sky2x")
        quality.update(at:1.2,heat:.fair,mode:.automatic)
        #expect(tier().change(from:air,hz:60,thermal:1) == nil)
        quality.update(at:1.5,heat:.fair,mode:.automatic)
        quality.update(at:2.6,heat:.fair,mode:.automatic)
        #expect(tier().change(from:air,hz:60,thermal:1)?["to"] as? String == "3x_scene2x")
        let compact = tier(2)
        #expect(compact.change(from:initial,hz:60,thermal:1)?["from"] as? String == "3x")
        #expect(compact.change(from:initial,hz:60,thermal:1)?["to"] as? String == "2x")
        #expect(tier(2.001).change(from:compact,hz:120,thermal:0) == nil)
        #expect(tier(2,.full).change(from:compact,hz:120,thermal:0)?["mode"] as? String == "full")
    }

    @Test func weatherReportsOnlyNewVisibleEffectsAcrossBothWordsAndMixedPrecipitation() {
        var seen = GlobeWeatherVisible()
        var rows = [String]()
        func draw(_ next:GlobeWeatherVisible) {
            next.appearances(after:seen) { rows.append(String($0)+"/"+$1) }
            seen = next
        }
        var visible = GlobeWeatherVisible()
        visible.include(-1,.one)
        visible.include(72,.one)
        visible.include(63,V3(0,0.6,0))
        visible.include(71,V3(0.2,0,0.9))
        visible.include(0,V3(0.0001,0,0))
        draw(visible)
        for _ in 0..<120 { draw(visible) }
        #expect(rows == ["71/rain","63/snow","71/lightning"])
        visible.include(71,V3(0,0.5,0))
        draw(visible)
        #expect(rows.count == 4 && rows.last == "71/snow")
        draw(GlobeWeatherVisible())
        draw(visible)
        #expect(rows.count == 8)
    }
}

extension GlobeRenderTelemetryTests {
    @Test func everyHeatEdgeAndNoDuplicatePowerNotifications() {
        var power = FramePacing(heat:.nominal,lowPower:false)
        let states:[ProcessInfo.ThermalState] = [.fair,.serious,.critical,.nominal]
        var before = 0
        for state in states {
            let row = power.updatePower(heat:state,lowPower:false,at:1)
            #expect(row == ["from":before,"to":state.rawValue])
            let duplicate = power.updatePower(heat:state,lowPower:true,at:1)
            #expect(duplicate == nil && power.lowPower)
            before = state.rawValue
        }
    }

    @Test func castTracksTheActualClockAndOnlyNamesKnownCues() throws {
        let action = CastAction(action:"play",model:.mascot,began:1,clip:.wave)
        var motion = CastAnimator(.wave,at:1.5)
        func due(_ time:Double, _ playback:CastPlayback? = nil, quiet:Bool = false) -> Bool {
            action.due(at:time,motion:motion,playback:playback,quiet:quiet)
        }
        #expect(!due(4.1))
        #expect(due(4.2))
        #expect(due(1.5,quiet:true))
        motion.interact(.measure,at:5,reduced:false)
        #expect(!due(8.5))
        #expect(due(8.7))
        let take = try CastTake(data:Assets.bundled.load("cast/motion-idleBreath.cue"))
        let playback = CastPlayback(CastTracks(primary:take,companion:nil),slot:"never-log-me")
        playback.begin(at:30)
        let end = 30+Double(take.duration)/600
        #expect(!due(end-1/600,playback))
        #expect(due(end,playback))
        let event = action.event("finish",at:end,verified:playback)
        #expect(event["cue"] as? String == "idleBreath")
        #expect(event["slot"] == nil)
        #expect(action.event("start",at:1)["cue"] == nil)
    }

    @Test func movingCastFollowsEveryFrameWithOnePlacementAndOneFinish() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let store = TextureStore(device:gpu,queue:try #require(gpu.makeCommandQueue()),assets:.bundled)
        let stage = CastStage(store:store,display:DisplayLoop())
        stage.memoryWarning() // Exercise the real fallback rectangles without waiting for asset I/O.
        let view = Projection(pose:Pose(0,0),size:V2(390,844),tilt:false)
        let cue = try #require(CastCueRequest(["cue":"cheerBig"]))
        var events = [[String:Any]](), frames = [CGRect]()
        stage.reportAction = { events.append($0) }
        stage.reportStills = { if let first = $0.first { frames.append(first.rect) } }
        func move(_ anchor: CastAnchor, _ time: Double) -> Bool {
            stage.apply(.place("hero",.mascot,anchor,.cheer,0.5,cue:cue),now:time,reduced:false)
        }
        #expect(move(.hero,1))
        #expect(move(.hero,1.05)) // Duplicate layout while still awaiting its first presentation.
        for i in 0..<120 {
            let now = 1.125 + Double(i)/120
            let anchor = CastAnchor(plane:.globe,coordinate:V2(Float(i+1)/150,0.6),height:80+Float(i))
            #expect(move(anchor,now))
            _ = stage.sample(now:now,view:view,hot:true,reduced:false)
            stage.committed()
            let foot = try #require(anchor.resolve(view))
            #expect(frames.last == CastModel.mascot.fit.rect(at:foot,height:anchor.height))
        }
        #expect(frames.count == 120)
        #expect(events.compactMap { $0["phase"] as? String } == ["start","finish"])
        #expect(events.last?["duration_ms"] as? Int == 125)
    }

    @Test func placementKeepsMeaningfulEditsAndExplicitReplays() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let store = TextureStore(device:gpu,queue:try #require(gpu.makeCommandQueue()),assets:.bundled)
        let stage = CastStage(store:store,display:DisplayLoop())
        stage.memoryWarning()
        let drop = try #require(CastCueRequest(["cue":"drop"]))
        let pair = try #require(CastCueRequest(["cue":"drop","prop":"snowPuff","propCue":"puffBurst"]))
        var phases = [String]()
        stage.reportAction = { phases.append(($0["action"] as? String ?? "")+"/"+($0["phase"] as? String ?? "")) }
        func send(_ command: CastCommand, _ expected: [String]) {
            phases.removeAll()
            #expect(stage.apply(command,now:1,reduced:false))
            #expect(phases == expected)
        }
        var anchor = CastAnchor.hero
        func place(_ cue: CastCueRequest, _ fill: Float = 0.4) -> CastCommand {
            .place("toy",.cityDenver,anchor,.cheer,fill,cue:cue)
        }
        send(place(drop),["place/start"])
        send(place(drop),[])
        send(place(pair),["place/cancel","place/start"])
        send(.play("toy",.cheer,cue:pair),["place/cancel","play/start"])
        send(place(pair),[])
        anchor = CastAnchor(plane:.card,coordinate:V2(0.5,0.7),height:96)
        send(place(pair),["place/start","place/finish"])
        anchor.allowCityOverlap = true
        send(place(pair),["place/start","place/finish"])
        send(place(pair,0.9),["place/start","place/finish"])
        send(place(pair,0.9),[]) // Same target even while the current fill is animating.
        send(.clear("toy"),["play/cancel","clear/finish"])
        send(place(pair),["place/start"])
    }

    @Test func castCancellationLoadFallbackAndRecoveryPreserveOneOutcome() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(gpu.makeCommandQueue())
        let store = TextureStore(device:gpu,queue:queue,assets:.bundled)
        let view = Projection(pose:Pose(0,0),size:V2(390,844),tilt:false)
        let display = DisplayLoop()
        var stage = CastStage(store:store,display:display)
        stage.memoryWarning()
        var events = [[String:Any]]()
        func record(_ item:[String:Any]) { events.append(item) }
        stage.reportAction = record
        let slot = "do-not-log-this"
        func issue(_ cmd:CastCommand, _ t:Double) -> Bool {
            stage.apply(cmd,now:t,reduced:false)
        }
        func frame(_ t:Double) {
            _ = stage.sample(now:t,view:view,hot:true,reduced:false)
            stage.committed()
        }
        #expect(!issue(.play(slot,.wave),0))
        #expect(issue(.place(slot,.mascot,.hero,.landing,0.4),1))
        #expect(issue(.play(slot,.wave),1.3))
        #expect(issue(.place(slot,.mascot,.hero,.wave,0.6),1.5))
        #expect(issue(.interact(slot,.hug,1),1.7))
        let replacement = CastStage(store:store,display:display)
        replacement.reportAction = record
        replacement.resume(from:stage)
        stage = replacement
        frame(2)
        frame(3)
        #expect(issue(.play(slot,.snow),4))
        #expect(issue(.clear(nil),4.1))
        frame(5)
        let pairs = events.map { ($0["action"] as? String ?? "")+"/"+($0["phase"] as? String ?? "") }
        #expect(pairs == ["play/reject","place/start","place/cancel","play/start",
                          "place/start","place/finish","play/cancel",
                          "interact/start","interact/finish","play/start","play/cancel","clear/finish"])
        #expect(events[2]["duration_ms"] as? Int == 300)
        #expect(events[5]["duration_ms"] as? Int == 0)
        #expect(events[6]["duration_ms"] as? Int == 400)
        #expect(events[8]["move"] as? String == "hug")
        #expect(events[8]["model"] as? String == "mascot")
        let data = try JSONSerialization.data(withJSONObject:events)
        #expect(!String(decoding:data,as:UTF8.self).contains(slot))
    }
}

extension GlobeRenderTelemetryTests {
    @Test func loadingFailuresDropCancelledRequestsAndCountEveryAttemptInABurst() throws {
        #expect(GlobeLoadReason.classify(status:nil,error:URLError(.cancelled)) == nil)
        #expect(GlobeLoadReason.classify(status:nil,error:URLError(.timedOut)) == .timeout)
        #expect(GlobeLoadReason.classify(status:429,error:URLError(.cancelled)) == .rateLimit)
        #expect(GlobeLoadReason.classify(status:503,error:nil) == .http)
        #expect(GlobeLoadReason.classify(status:nil,error:URLError(.notConnectedToInternet)) == .network)
        #expect(GlobeLoadReason.classify(status:200,error:nil) == .invalid)
        var failures = GlobeLoadFailures()
        let first = failures.observe(.gibs,.timeout,at:7)
        #expect(first?["count"] as? Int == 1)
        for _ in 0..<5 {
            let next = failures.observe(.gibs,.timeout,at:7.05)
            #expect(next == nil)
        }
        let local = failures.observe(.bundled,.decode,at:8)
        #expect(local?["source"] as? String == "tile_local")
        let other = failures.observe(.eox,.rateLimit,at:12)
        #expect(other?["reason"] as? String == "rate_limit")
        let waiting = failures.flush(at:16.99)
        #expect(waiting.isEmpty && failures.pending)
        let burst = failures.flush(at:17)
        #expect(burst.count == 1 && !failures.pending)
        let tail = try #require(burst.first)
        #expect(tail["count"] as? Int == 5 && tail["source"] as? String == "tile_gibs")
        #expect(Set(tail.keys) == ["source","reason","count"])
    }
}
