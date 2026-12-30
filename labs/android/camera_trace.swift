// Compiled with the actual Swift camera and projection for the iOS Simulator.
import Foundation

@main struct Trace {
    static func main() throws {
        var c = GlobeCamera(pose: Pose(25,-73), at: 0)
        var n = GlobeNavigation()
        c.rotation = false
        let rows = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        for row in rows.split(separator: "\n") {
            let fields = row.split(separator: " ")
            let t = Double(fields[0])!
            let a = fields.dropFirst(2).map { Float($0)! }
            let p = V2(a[0],a[1])
            switch fields[1] {
            case "begin": c.begin(at:t)
            case "pan": c.pan(from:p,to:V2(a[2],a[3]),at:t)
            case "pinch": c.pinch(ratio:a[2],around:p,at:t)
            case "lift": c.endPinch(at:t)
            case "end": c.end(at:t)
            case "cancel": c.end(at:t,cancelled:true)
            case "fly": c.fly(to:Pose(a[0],a[1],a[2]),at:t)
            case "double": c.doubleTap(p,at:t)
            case "home": n.moveHome(&c,at:t)
            case "focus": n.focus(&c,target:Pose(a[0],a[1],a[2]),at:t)
            case "back": n.back(&c,at:t)
            case "resize": c.size=p; n.layout(&c)
            case "offset": n.sheet=p; n.layout(&c)
            case "tilt": c.tilt=a[0]>0
            case "rotation": c.rotation=a[0]>0
            case "reduce": c.reducedMotion=a[0]>0
            case "step": break
            default: fatalError("Invalid gesture")
            }
            c.step(at:t)
            let s=c.snapshot(at:t,selected:nil)
            let view=c.projection
            let values = [t, s.longitude, s.latitude, s.logZoom, c.tiltDegrees, s.x, s.y,
                          Double(view.eye.x),Double(view.eye.y),Double(view.eye.z),
                          Double(c.velocity.x),Double(c.velocity.y), c.zoomSpeed,
                          c.takeLimitFeedback() ? 1.0 : 0.0]
            print(values.map { String($0) }.joined(separator:","))
        }
    }
}
