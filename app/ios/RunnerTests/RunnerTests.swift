import Foundation
import simd
import Testing
@testable import Runner

struct RunnerTests {
    private func sun(_ utc: String) -> V3 {
        sunDirection(at: ISO8601DateFormatter().date(from: utc)!)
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
                let initial: Float = direction > 0 ? 3.2 : 1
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
                #expect(direction < 0 ? camera.pose.zoom < 0.70 : camera.pose.zoom > 8.4)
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
                #expect(abs(camera.zoomSpeed)<0.00001)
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
        for z in [1.6,2.5,5.6,6.35,7,9] {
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

    @Test func frameRateHysteresis() {
        var policy = FramePacing()
        policy.observe(milliseconds: 8)
        #expect(!policy.boost)
        for _ in 0..<20 { policy.observe(milliseconds: 6) }
        #expect(!policy.boost)
        for _ in 0..<20 { policy.observe(milliseconds: 4) }
        #expect(policy.boost)
        #expect(policy.rate(maximum: 60,interacting: true) <= 60)
        #expect(policy.rate(maximum: 120,interacting: false) <= 30)
    }

    @Test func motionCanReenterProMotionAfterIdle() {
        var policy = FramePacing()
        policy.observe(milliseconds: 13, requestedHz: 60)
        #expect(!policy.boost)
        policy.beginMotion(at: 10, zoom: 5)
        #expect(!policy.boost)
        policy.beginMotion(at: 11, zoom: 1)
        guard policy.heat == .nominal && !policy.lowPower else {
            #expect(policy.rate(maximum: 120, interacting: true) <= 60)
            return
        }
        policy.observe(milliseconds: 18, requestedHz: 30)
        for _ in 0..<3 { policy.observe(milliseconds: 9) }
        #expect(policy.rate(maximum: 120, interacting: true) == 120)
        policy.observe(milliseconds: 8)
        #expect(!policy.boost)
        policy.beginMotion(at: 14, zoom: 1)
        #expect(!policy.boost)
        policy.beginMotion(at: 18, zoom: 1)
        #expect(policy.boost)
        policy.observe(milliseconds: 14)
        #expect(!policy.boost)
    }
}
