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
}
