// Compile with the app's own FramePacing.swift. All costs and heat levels
// are scripted inputs. This test compares choices, not display performance.
import Foundation

@main struct PacingTrace {
    static func main() throws {
        var clock = FramePacing(heat: .nominal, lowPower: false)
        var activity = InteractionClock()
        var quality = AdaptiveQuality()
        var scenery = GameScenery()
        let window = GPUWindow()
        var compact = false, active = false
        let rows = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        for row in rows.split(separator: "\n") {
            let a = row.split(separator: " ")
            let t = Double(a[0])!, moving = a[1] == "1", sheet = a[2] == "1"
            let heat = ProcessInfo.ThermalState(rawValue: [0,1,1,2,3,3,3][Int(a[3])!])!
            let maxHz = Int(a[5])!, preference = RenderQuality(rawValue: String(a[6]))!
            let week = a[7] == "1", lens = Float(a[8])!, zoom = Float(a[9])!, duel = a[10] == "1"
            let cost = Double(a[11])!, hz = Int(a[12])!
            _ = clock.updatePower(heat: heat, lowPower: a[4] == "1", at:t)
            let shared = week && preference == .automatic
            let mode = GameScenery.mode(preference,week:week)
            compact = scenery.surface(shared:shared,zoom:lens,moving:moving) ?? compact
            let changed = quality.update(at:t,heat:heat,mode:mode,pressure:clock.pressure,zoom:zoom)
            let viewport = scenery.update(at:t,moving:moving,zoom:duel ? 1 : zoom,enabled:shared)
            if changed { clock.resetWorkload() }
            let awake = activity.active(at:t,moving:moving,animating:quality.fading,scripted:false)
            let next = awake && !(sheet && !moving && !quality.fading)
            if next && !active { clock.resetWorkload() }
            active = next
            let request = clock.rate(maximum:maxHz,interacting:active)
            let submitted = hz == 0 ? request : hz
            if cost < 0 && !clock.boost { clock.clearHeadroom() }
            if let mean = window.add(cost,hz:submitted), submitted == request {
                clock.observe(milliseconds:mean,requestedHz:submitted,at:t)
            }
            let level = quality.groundDestination == 1 ? 2 : quality.destination == 1 ? 1 : 0
            print(request,active ? 1 : 0,clock.pressure ? 1 : 0,level,compact ? 1 : 0,
                  quality.fading ? 1 : 0,quality.blend,quality.groundBlend,viewport,separator:",")
        }
    }
}
