import simd
import Foundation

/// Coordinates are relative to the native viewport. Height is in logical
/// points so a change of render resolution cannot shift the model.
struct CastAnchor {
    enum Plane: String { case globe, card, location }
    let plane: Plane
    let coordinate: V2
    let height: Float
    // Placement policy is independent of the coordinate system. A geographic
    // pin still disappears on the far side, even in the foreground.
    var allowCityOverlap = false

    static let hero = Self(plane: .globe,coordinate: V2(0.493,0.295),height: 164)

    func resolve(_ view: Projection) -> V2? {
        if plane == .location {
            return view.project(radial(latitude: coordinate.x*radians,longitude: coordinate.y*radians))
        }
        return coordinate*view.size
    }

    /// Face the eye from the actor's middle. The nominal height projects
    /// to the same number of points even well above the horizon.
    func model(_ view: Projection, foot: V2, rise: Float, angle: Float,
               pitch: Float = 0) -> CastMatrix {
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
        guard angle != 0 || pitch != 0 else { return transform }
        let lifted = transform*CastMatrix(simd_quatf(angle: pitch,axis: V3(1,0,0)))
        return lifted*CastMatrix(simd_quatf(angle: angle,axis: V3(0,1,0)))
    }
}

enum CastModel: String, CaseIterable {
    case mascot
    case snowGauge, rainGauge, heatGauge, coldGauge, lightning
    case stamp, crown, snowPuff
    case snowDump, rainBurst, heatShimmer, coldSnap
    case titleGauge
    case weekTrophy, seasonTrophy, snowBadge, upsetBadge, lineupBadge, inviteTicket
    case bearAvatar, boltAvatar, cactusAvatar, dropAvatar
    case penguinAvatar, snowmanAvatar, sunAvatar, yetiAvatar
    // City models
    case cityBuffalo, citySeattle, cityPhoenix, citySanAntonio
    case cityMiami, cityDenver, cityChicago, cityNewOrleans
    case cityPortland, cityOrlando, cityCleveland, cityReno
    case cityKansasCity, citySiouxFalls, cityBangor, cityLosAngeles
    case cityBoston, cityMinneapolis, citySaltLakeCity, cityAtlanta
    case cityFargo, cityLasVegas, cityPittsburgh, citySanFrancisco
    case cityDetroit, cityNashville, cityBoise, cityAlbuquerque
    case cityNewYork, cityRaleigh, cityHouston, cityBillings
    case cityOmaha, citySpokane, cityTampa, cityElPaso
    case cityMilwaukee, cityPhiladelphia, cityDallas, citySanDiego
    case cityBurlington, cityCheyenne, cityCharleston, cityStLouis
    case citySyracuse, cityRochester, cityErie, cityDuluth
    case cityIndianapolis, cityColumbus, cityWashington, cityCaribou
    case cityCharlotte, cityMemphis, cityJacksonville, cityMobile
    case cityAustin, cityOklahomaCity, cityTucson, citySacramento
    case cityAnchorage, cityFairbanks, cityJuneau, cityHonolulu
    case citySavannah, cityRichmond, cityBirmingham, cityTulsa
    case cityMadison, cityDesMoines, cityLouisville, cityCincinnati
    // End city models

    var isCity: Bool { rawValue.hasPrefix("city") }
    var cityID: String? {
        guard isCity else { return nil }
        var key = ""
        for ch in rawValue.dropFirst(4) {
            if ch.isUppercase && !key.isEmpty { key.append("-") }
            key.append(ch.lowercased())
        }
        return key
    }

    /// Previewing a reward in the Camera shelf plays its own reveal.
    /// The game always chooses its own cue and feedback destination.
    var reveal: String? {
        switch self {
        case .weekTrophy: return "revealWeek"
        case .seasonTrophy: return "revealSeason"
        case .snowBadge: return "revealSnow"
        case .upsetBadge: return "revealUpset"
        case .lineupBadge: return "revealLineup"
        case .inviteTicket: return "showInvite"
        default: return nil
        }
    }

    // Calibrated from the square Paper plates. Keep this small table
    // independent of the optional geometry, even if it fails to load.
    struct Fit {
        let center, foot, extent, pitch, shadow, sample: Float
        init(_ x: Float, _ y: Float, _ unit: Float, _ degrees: Float,
             _ radius: Float, _ value: Float = 1) {
            center = x
            foot = y
            extent = 2*unit
            pitch = degrees*radians
            shadow = radius
            sample = value
        }
        func rect(at p: V2, height: Float) -> CGRect {
            let s = height/extent
            return CGRect(x: CGFloat(p.x-center*s),y: CGFloat(p.y-foot*s),width: CGFloat(s),height: CGFloat(s))
        }
    }

    var fit: Fit {
        switch self {
        case .mascot:    return Fit(0.47,0.89,0.5/1.22,0,0.49,0.74)
        case .snowGauge: return Fit(0.50195,0.97266,0.47461,2.45,0.488,0.73)
        case .rainGauge: return Fit(0.49951,0.96484,0.47656,7.6,0.339,0.6067)
        case .heatGauge: return Fit(0.49805,0.95020,0.45801,0,0.225)
        case .coldGauge: return Fit(0.49609,0.94727,0.45947,3,0.378,0.3018)
        case .lightning: return Fit(0.5,0.90039,0.41895,0,0.412)
        case .bearAvatar:       return Fit(0.5,1,0.46094,0,0.486)
        case .boltAvatar:       return Fit(0.5,1,0.49121,0,0.461)
        case .cactusAvatar:     return Fit(0.5,1,0.48291,0,0.435)
        case .dropAvatar:       return Fit(0.5,1,0.46143,0,0.307)
        case .penguinAvatar:    return Fit(0.5,1,0.48926,0,0.483)
        case .snowmanAvatar:    return Fit(0.5,1,0.46924,0,0.483)
        case .sunAvatar:        return Fit(0.5,1,0.48730,0,0.423)
        case .yetiAvatar:       return Fit(0.5,1,0.48828,0,0.491)
        // Standalone fits from motion-catalog.json. Paired takes share
        // the primary transform and never use these fits.
        case .inviteTicket: return Fit(0.5,0.756,0.437,0,0.388)
        case .stamp, .crown, .snowPuff, .snowDump, .rainBurst, .heatShimmer, .coldSnap, .titleGauge,
             .weekTrophy, .seasonTrophy, .snowBadge, .upsetBadge, .lineupBadge:
            return Fit(0.5,0.934,0.423,5,0.405)
        // The city camera and three list sizes share one square in
        // build_cities.py. Use the 96 pt plate for degraded rendering.
        default: return Fit(0.5,0.934,0.433,5,0.431)
        }
    }
}

enum CastCommand {
    case prepare(CastModel)
    case preview(Bool,CastModel,Float)
    case place(String,CastModel,CastAnchor,CastClip,Float,cue: CastCueRequest? = nil)
    case play(String,CastClip,cue: CastCueRequest? = nil)
    case interact(String,CastInteraction,Float?)
    case previewGauge(CastInteraction?,Float)
    case fill(String,Float)
    case score(String)
    case clear(String?)

    static func read(_ data: Any?) -> Self? {
        guard let args = data as? [String:Any],let operation = args["action"] as? String else { return nil }
        let key = args["slot"] as? String
        if operation == "clear" && args["slot"] == nil { return .clear(nil) }
        let model = CastModel(rawValue: args["model"] as? String ?? "")
        if operation == "prepare", let model { return .prepare(model) }
        func number(_ id: String) -> Float? {
            guard let n = args[id] as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),
                  n.floatValue.isFinite else { return nil }
            return n.floatValue
        }
        if operation == "previewGauge" {
            let action = CastInteraction(rawValue: args["move"] as? String ?? "")
            guard action != nil || args["move"] == nil,
                  let fill = number("fill"), (0...1).contains(fill) else { return nil }
            return .previewGauge(action,fill)
        }
        if operation == "preview" {
            guard let value = args["value"] as? NSNumber,
                  CFGetTypeID(value) == CFBooleanGetTypeID(),
                  args["model"] == nil || model != nil else { return nil }
            let name = model ?? .mascot
            let fraction = args["fill"] == nil ? name.fit.sample : number("fill")
            guard let fraction, (0...1).contains(fraction) else { return nil }
            let reading = name == .lightning ? WeatherStudy.Example.lightning.report.levels.z : fraction
            return .preview(value.boolValue,name,reading)
        }
        guard let slot = key, !slot.isEmpty, slot.utf8.count <= 48 else { return nil }
        let clip = CastClip(rawValue: args["clip"] as? String ?? "wave")
        var cue: CastCueRequest?
        if operation == "place" || operation == "play" {
            if args["cue"] != nil || args["prop"] != nil || args["propCue"] != nil {
                guard let request = CastCueRequest(args) else { return nil }
                cue = request
            }
        }
        switch operation {
        case "interact":
            guard args["prop"] as? String == CastModel.snowGauge.rawValue,
                  let action = CastInteraction(rawValue: args["move"] as? String ?? "") else { return nil }
            let fill = number("fill")
            if args["fill"] != nil, fill.map({ (0...1).contains($0) }) != true { return nil }
            return .interact(slot,action,fill)
        case "clear": return .clear(slot)
        case "play": return clip.map { .play(slot,$0,cue: cue) }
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
            var point = CastAnchor(plane: plane,coordinate: V2(x,y),height: h)
            if let flag = args["allowCityOverlap"] {
                guard let value = flag as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
                point.allowCityOverlap = value.boolValue
            }
            return .place(slot,model,point,clip,value,cue: cue)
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
