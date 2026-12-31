// Unmodified iOS duel implementations linked into a simulator command.
import Foundation
import simd

@main struct DuelTrace {
    static func main() throws {
        let path = URL(fileURLWithPath: CommandLine.arguments[1])
        let data = try JSONSerialization.jsonObject(with: Data(contentsOf:path)) as! [String:Any]
        let cities = (data["cities"] as! [[String:Any]]).map { CityPoint($0)! }
        let pairs = (data["pairs"] as! [String:Any]).mapValues { DuelRequest($0,cities:cities)! }
        var camera = GlobeCamera(pose:Pose(25,-73),at:0)
        camera.rotation = false
        camera.size = V2(402,874)
        var view = camera.projection
        var frame = DuelFrame(pose:DuelPose(view),bars:[],dots:1)
        var request: DuelRequest!
        var active: DuelSession?
        var previous: TouchSample?
        var velocity = DuelVelocity()
        var last = 0.0
        for tick in data["ticks"] as! [[String:Any]] {
            let now = tick["t"] as! Double
            if let size = tick["size"] as? [NSNumber] {
                camera.size = V2(size[0].floatValue,size[1].floatValue)
            }
            let base = camera.projection
            var exit = false
            if let p = tick["touch"] as? [NSNumber] {
                let sample = TouchSample(point:V2(p[0].floatValue,p[1].floatValue),
                    span:p[2].floatValue,time:now,count:p[3].intValue,angle:p[4].floatValue)
                exit = active!.input(sample,previous:previous,cancelled:p[5].boolValue)
                previous = sample
            }
            let back = exit || tick["back"] as? Bool == true
            if back || tick["pair"] != nil {
                if !back { request = pairs[tick["pair"] as! String]! }
                active = DuelSession(request,cities:cities,from:view,bars:frame.bars,arc:frame.arc,
                    velocity:velocity,reduced:tick["reduced"] as? Bool ?? false,dots:frame.dots,
                    returningTo:back ? (base,[]) : nil,roll:frame.pose.roll,
                    previousLabels:frame.labels,previousSegment:frame.segment)
                previous = nil
            }
            let prior = DuelPose(view,roll:frame.pose.roll)
            var event = 0
            var settled = false, resisting = false, coasting = false, returning = false
            if let duel = active {
                frame = duel.frame(at:now,cities:cities,base:base,list:[])
                settled = duel.settled
                resisting = duel.resisting
                coasting = duel.coasting
                returning = duel.returning
                if duel.takeEvent(cities:cities) != nil {
                    event = returning ? -1 : 1
                    if returning { active = nil }
                }
            } else {
                frame = DuelFrame(pose:DuelPose(base),bars:[],dots:1)
            }
            let p = frame.pose
            view = p.projection(camera.size)
            velocity = active != nil && last > 0 ? DuelVelocity(prior,p,dt:now-last) : DuelVelocity()
            last = now
            func height(_ id:Int) -> Float {
                frame.bars.first { $0.id == id }?.model.height ?? 0
            }
            let guide = frame.arc.map { $0.style.x * $0.style.z } ?? 0
            let fade: Float
            switch frame.dissolve {
            case .none: fade = 0
            case .save: fade = -1
            case .blend(let alpha): fade = alpha
            }
            let fields: [Float] = [
                p.normal.x,p.normal.y,p.normal.z,p.right.x,p.right.y,p.right.z,
                p.elevation,p.distance,p.roll,p.center.x,p.center.y,view.eye.x,view.eye.y,view.eye.z,
                height(request.left.id),height(request.right.id),
                frame.segment.x,frame.segment.y,frame.segment.z,frame.segment.w,
                guide,frame.labels?.alpha ?? 0,frame.dots,fade
            ]
            let flags = [exit,settled,resisting,coasting,returning].map { $0 ? "1" : "0" }
            let row = [String(now)] + fields.map { String(Double($0)) } +
                      [String(frame.bars.count),String(event)] + flags
            print(row.joined(separator:","))
        }
    }
}
