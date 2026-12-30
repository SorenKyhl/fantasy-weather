import simd
import Foundation

/// Coordinates are relative to the native viewport. Height is in logical
/// points so a change of render resolution cannot shift the model.
struct CastAnchor {
    enum Plane: String { case globe, card, location }
    let plane: Plane
    let coordinate: V2
    let height: Float

    static let hero = Self(plane: .globe,coordinate: V2(0.493,0.295),height: 164)

    func resolve(_ view: Projection) -> V2? {
        if plane == .location {
            return view.project(radial(latitude: coordinate.x*radians,longitude: coordinate.y*radians))
        }
        return coordinate*view.size
    }

    /// Face the eye from the actor's middle. The nominal height projects
    /// to the same number of points even well above the horizon.
    func model(_ view: Projection, foot: V2, rise: Float, angle: Float) -> CastMatrix {
        let xy = (foot-view.center)/view.focal
        let ray = view.forward+xy.x*view.right-xy.y*view.up
        let unitRay = normalize(ray)
        let nearSide = max(0.002,simd_length(view.eye)-1)
        let sky = view.eye+unitRay*max(nearSide,dot(unitRay,-view.eye))
        let world = plane == .card ? view.eye+ray*(nearSide*0.72)
            : view.hit(foot) ?? sky
        let center = normalize(-ray-(height*0.5/view.focal)*view.up)
        let right = normalize(cross(view.up,center))
        let lift = normalize(cross(center,right))
        let d = max(0.001,dot(world-view.eye,view.forward))
        let fraction = height/view.focal
        let correction = dot(lift,view.up)+(xy.y-fraction)*dot(lift,view.forward)
        let scale = d*fraction/(2*max(0.125,correction))
        let offset = view.up*(rise*d/view.focal)
        let transform = CastMatrix(V4(right*scale,0),V4(lift*scale,0),V4(center*scale,0),
                                   V4(world+offset,1))
        guard angle != 0 else { return transform }
        return transform*CastMatrix(simd_quatf(angle: angle,axis: V3(0,1,0)))
    }
}

enum CastModel: String, CaseIterable {
    case mascot
}

enum CastCommand {
    case prepare(CastModel)
    case preview(Bool)
    case place(String,CastModel,CastAnchor,CastClip,Float)
    case play(String,CastClip)
    case fill(String,Float)
    case score(String)
    case clear(String?)

    static func read(_ data: Any?) -> Self? {
        guard let args = data as? [String:Any],let operation = args["action"] as? String else { return nil }
        if operation == "preview" {
            guard let value = args["value"] as? NSNumber,
                  CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
            return .preview(value.boolValue)
        }
        let key = args["slot"] as? String
        if operation == "clear" && args["slot"] == nil { return .clear(nil) }
        let model = CastModel(rawValue: args["model"] as? String ?? "")
        if operation == "prepare", let model { return .prepare(model) }
        guard let slot = key, !slot.isEmpty, slot.utf8.count <= 48 else { return nil }
        func number(_ id: String) -> Float? {
            guard let n = args[id] as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),
                  n.floatValue.isFinite else { return nil }
            return n.floatValue
        }
        let clip = CastClip(rawValue: args["clip"] as? String ?? "wave")
        switch operation {
        case "clear": return .clear(slot)
        case "play": return clip.map { .play(slot,$0) }
        case "score": return .score(slot)
        case "fill":
            guard let value = number("value"), (0...1).contains(value) else { return nil }
            return .fill(slot,value)
        case "place":
            guard let model, let clip,
                  let plane = CastAnchor.Plane(rawValue: args["plane"] as? String ?? ""),
                  let h = number("height"), (8...1600).contains(h),
                  let x = number("x"),let y = number("y") else { return nil }
            if plane == .location {
                guard abs(x)<=90,abs(y)<=180 else { return nil }
            } else if !(0...1).contains(x) || !(0...1).contains(y) { return nil }
            guard let value = number("fill"),(0...1).contains(value) else { return nil }
            let point = CastAnchor(plane: plane,coordinate: V2(x,y),height: h)
            return .place(slot,model,point,clip,value)
        default: return nil
        }
    }
}

struct CastStill: Equatable {
    let slot: String
    let model: CastModel
    let rect: CGRect
}

struct CastReading {
    static let columns = ["actor","action","playhead_ms","model_count","model_triangles","flat_count"]
    let actor, clip: String
    let time: Double
    let count, triangles, stills: Int
    var fields: [String] {
        [actor,clip,String(Int(time*1000)),String(count),String(triangles),String(stills)]
    }
}
