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
        camera.begin(at: 0)
        camera.pan(from: V2(201,437),to: V2(175,437),at: 0.08,throwing: true)
        #expect(camera.pose.longitude < 0)
        let released = camera.pose.longitude
        let speed = length(camera.velocity)
        camera.end(at: 0.081)
        camera.step(at: 0.081)
        camera.step(at: 0.10)
        #expect(camera.pose.longitude > released)
        #expect(length(camera.velocity) < speed)
        camera.begin(at: 0.11)
        #expect(length(camera.velocity) == 0)
        let stopped = camera.pose.longitude
        camera.step(at: 10)
        #expect(camera.pose.longitude == stopped)
    }

    @Test func pinchHysteresisAndRecovery() {
        for amount: Float in [0.1, 19] {
            var camera = GlobeCamera(pose: Pose(20,-78),at: 0)
            camera.begin(at: 0)
            let point = V2(201,437)
            let hitLimit = camera.pinch(ratio: amount, around: point, at: 0.1)
            let repeated = camera.pinch(ratio: amount, around: point, at: 0.12)
            #expect(hitLimit)
            #expect(!repeated)
            #expect(camera.pose.zoom>0.74 && camera.pose.zoom<7.3)
            camera.end(at: 0.13)
            for i in 0...100 { camera.step(at: 0.13+Double(i)/60) }
            let target = amount > 1 ? GlobeCamera.maxZoom : GlobeCamera.minZoom
            #expect(abs(camera.pose.zoom-target)<0.0001)
        }
    }

    @Test func doubleTapIsInterruptibleAndCentersTheHit() {
        var camera = GlobeCamera(pose: Pose(30,-80),at: 0)
        let point = V2(128,372)
        let expected = camera.projection.hit(point)!
        camera.doubleTap(point, at: 0)
        camera.step(at: 1)
        #expect(distance(expected,camera.pose.normal)<0.0001)
        #expect(camera.pose.zoom>2)
        camera.fly(to: Pose(15,74,1),at: 1)
        camera.step(at: 1.33)
        camera.begin(at: 1.34)
        let before = camera.pose.normal
        camera.step(at: 3)
        #expect(camera.pose.normal == before)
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
        _ = camera.pinch(ratio: 20, around: V2(201,437), at: 10.1)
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
