import Foundation
import simd

enum DuelAid: String { case plain, arc, weather }

enum DuelMeasure: String { case team, day }

struct DuelSide {
    let id: Int
    let points: Float // total height, in points
    let city: Float
    let part: Float
    let metric: BarMetric
    let ring: DraftRoster

    init?(_ input: Any?, cities: [CityPoint], fallback: DraftRoster,
          measure: DuelMeasure? = nil, amount: Any? = nil) {
        guard let row = input as? [String:Any], let key = row["id"] as? String,
              let index = cities.firstIndex(where: { $0.key == key }),
              let score = BarWeek.number(row["points"]), score >= 0,
              let metric = BarMetric(rawValue: row["metric"] as? String ?? ""),
              let ring = DraftRoster(rawValue: (row["ring"] ?? fallback.rawValue) as? String ?? "")
        else { return nil }
        id = index
        city = score
        if let measure {
            guard let value = BarWeek.number(amount) else { return nil }
            switch measure {
            case .team:
                guard value >= score else { return nil }
                points = value
                part = score
            case .day:
                guard value <= score else { return nil }
                points = score
                part = value
            }
        } else {
            points = score
            part = 0
        }
        self.metric = metric
        self.ring = ring
    }
}

struct DuelRequest {
    let left, right: DuelSide
    let aid: DuelAid
    let measure: DuelMeasure?
    let insets: V4 // left, top, right, bottom in logical points
    let elevation: Float
    let animate, labels: Bool

    init?(_ input: Any?, cities: [CityPoint]) {
        guard let data = input as? [String:Any] else { return nil }
        let segment = data["segment"] as? [String:Any]
        let reading = DuelMeasure(rawValue: segment?["mode"] as? String ?? "")
        guard data["segment"] == nil || reading != nil,
              let a = DuelSide(data["left"],cities: cities,fallback: .mine,
                               measure: reading,amount: segment?["left"]),
              let b = DuelSide(data["right"],cities: cities,fallback: .opponent,
                               measure: reading,amount: segment?["right"]),
              a.id != b.id,
              let edges = data["insets"] as? [Any], edges.count == 4,
              let aid = DuelAid(rawValue: (data["aid"] ?? "arc") as? String ?? ""),
              let degrees = BarWeek.number(data["elevation"] ?? 13), (0...45).contains(degrees),
              let animate = BarWeek.flag(data["animate"] ?? true),
              let labels = BarWeek.flag(data["labels"] ?? true) else { return nil }
        // A repeated location or an antipodal pair has no unique tangent
        // frame. All pairs in the league catalog are comfortably inside.
        let p = cities[a.id].target.normal, q = cities[b.id].target.normal
        guard simd_length_squared(cross(p,q)) > 1e-10 else { return nil }
        let widths = edges.compactMap(BarWeek.number)
        guard widths.count == 4, widths.allSatisfy({ (0...10000).contains($0) }) else { return nil }
        insets = V4(widths)
        left = a
        right = b
        elevation = degrees*radians
        self.aid = aid
        measure = reading
        self.animate = animate
        self.labels = labels
    }

    var leader: DuelSide { left.points >= right.points ? left : right }
    var other: DuelSide { left.points >= right.points ? right : left }
}

/// A level local tangent frame. Turning the view around the summit changes
/// heading without rolling it or driving the sightline through the nadir.
struct DuelPose {
    var normal, right: V3
    var elevation, distance: Float
    var roll: Float = 0
    var center: V2 // fraction of the full platform view

    init(normal: V3, right: V3, elevation: Float, distance: Float, center: V2) {
        self.normal = normal
        self.right = right
        self.elevation = elevation
        self.distance = distance
        self.center = center
    }

    init(_ view: Projection, roll: Float = 0) {
        self.roll = roll
        normal = normalize(view.eye + view.distance*view.forward)
        right = cos(roll)*view.right-sin(roll)*view.up
        let up = sin(roll)*view.right+cos(roll)*view.up
        elevation = atan2(-dot(normal,view.forward),dot(normal,up))
        distance = view.distance
        center = view.center/view.size
    }

    func projection(_ size: V2) -> Projection {
        let across = cross(normal,right)
        let forward = cos(elevation)*across - sin(elevation)*normal
        let up = cos(elevation)*normal + sin(elevation)*across
        let lateral = cos(roll)*right+sin(roll)*up
        let vertical = cos(roll)*up-sin(roll)*right
        return Projection(eye: normal - distance*forward,right: lateral,up: vertical,forward: forward,
                          size: size,center: center*size,focal: 1.48*min(size.x,size.y),distance: distance)
    }

    var ground: Pose {
        var result = Pose(0,0,(sqrt(1+pow(1.48/Projection.orbitRadius,2))-1)/distance)
        result.latitude = asin(clamp(normal.y,-1,1))
        result.longitude = atan2(normal.x,normal.z)
        return result
    }
}

/// Matches DuelLine in CityBars.metal. The shared altitude runs from the
/// leader to the point above the other axis at exactly the same radius.
struct DuelLine {
    let summit, tangent, extensionBase: V4
    var style: V4   // draw progress, half width, gap opacity, long-span taper
}

struct DuelLayout {
    let camera: DuelPose
    let bars: [CityBar]
    let arc: DuelLine?
    let weatherUnit: Float
    let cuts: V2 // normalized radial start of each contribution, -1 if absent
    let height: Float
    let pitchRange: ClosedRange<Double>
    let window: V4 // left, top, right, bottom coordinates of the free region

    init(_ request: DuelRequest, cities: [CityPoint], size: V2, elevation: Float? = nil) {
        let a = cities[request.left.id].target.normal
        let b = cities[request.right.id].target.normal
        let m = normalize(a+b)
        // Enforce orthogonality after subtracting nearly identical normals.
        let x = normalize(cross(cross(m,b-a),m))
        let q = 0.5*length(b-a), c = 0.5*length(a+b)
        let f = 1.48*min(size.x,size.y)
        let e = request.insets
        // A rotation can temporarily leave old portrait insets on a shorter
        // screen. Fit them proportionally until Flutter sends the new rect.
        let kx = min(1,size.x*0.70/max(1,e.x+e.z))
        let ky = min(1,size.y*0.76/max(1,e.y+e.w))
        let width = size.x-(e.x+e.z)*kx
        let free = size.y-(e.y+e.w)*ky
        window = V4(e.x*kx,e.y*ky,size.x-e.z*kx,size.y-e.w*ky)
        let short = min(width,free)
        let halfWidth = min(14,0.031*short)
        let margin = max(4.05*halfWidth,0.105*width)
        // On a short screen, reserve the capsule height, the roof's
        // projection and spring travel before solving the shared scale.
        let clearance = request.labels ? min(55,free*0.36) : 0
        let desired = min(free*0.634,free-2*clearance)
        // Fit both hypothetical leaders. Do not change the camera when the
        // score changes hands. The widest pairs use more space above the
        // feet than below them. Preserve a distinct gap at ground level.
        var halfGap = min(0.29*width,0.62*free)
        let minimum = min(halfGap,max(0.202*width,3.95*halfWidth))
        // The shortest lens occurs at the widest starting gap. A little
        // extra clearance keeps the foot visible even with spring travel.
        let horizon = (1/c-1)/(f*q/halfGap)
        let low = max(6*radians,asin(min(0.9,horizon+0.066)))
        let high = max(low,max(30*radians,request.elevation))
        pitchRange = Double(low)...Double(high)
        let raw = elevation ?? max(low,request.elevation)
        let edge = clamp(raw,low,high)
        // The axis keeps its entire travel and speed. Only its projection
        // resists, approaching 2.7 degrees past either edge asymptotically.
        let angle = edge+0.03*atan((raw-edge)/0.03)
        let s = sin(angle), k = cos(angle)
        func slope(_ gap: Float) -> Float {
            let d = f*q/gap - (1-c)*s
            return q*(d+s)/(c*d*k)
        }
        let outer = width*0.5-margin
        if halfGap + desired*slope(halfGap) > outer {
            var lo = minimum, hi = halfGap
            for _ in 0..<14 {
                let gap = (lo+hi)*0.5
                if gap+desired*slope(gap) <= outer { lo = gap } else { hi = gap }
            }
            halfGap = lo
        }
        var leaderHeight = min(desired,(outer-halfGap)/slope(halfGap))
        let baseDepth = f*q/halfGap
        let d = baseDepth-(1-c)*s
        let arch = f*k*(1-c)/baseDepth
        let motion = 0.054*halfGap+0.052*free
        let headroom = request.labels ? min(0.332*free,36+motion+0.5*halfWidth) : 0
        let footroom = request.labels ? min(0.33*free,38+motion+2.1*halfWidth*s) : 0
        // Invert the projection at the crown of a hypothetical guide.
        // Its highest pixel can sit well above both equal-altitude ends.
        // Reserve that vertical room for either score order and near ties.
        let freeRise = max(0,free-headroom-footroom-arch)
        let maxH = d*freeRise/(f*k+freeRise*s)
        let maxPixels = c*maxH*f*d*k/(baseDepth*(baseDepth-c*maxH*s))
        leaderHeight = min(leaderHeight,max(0.12*free,maxPixels))
        let maximum = request.leader.points
        func radialHeight(_ y: Float) -> Float {
            y*baseDepth*baseDepth / (c*(f*d*k + y*baseDepth*s))
        }
        let top = radialHeight(leaderHeight)
        let rise = arch+top*f*k/(d-top*s)
        let resting = free*0.512+0.5*leaderHeight
        let centered = clamp(resting,headroom+rise,free-footroom)
        let baseline = e.y*ky + (maximum > 0 ? centered : 0.592*free)
        let center = V2(e.x*kx + width*0.5,baseline - f*k*(1-c)/baseDepth)
        camera = DuelPose(normal: m,right: x,elevation: angle,distance: d,center: center/size)
        height = leaderHeight

        // Equal world lengths would exaggerate the leader because its
        // roof is nearer the lens. Fit screen heights in the same projection.
        let unit = halfWidth*baseDepth/f
        weatherUnit = unit*2.14
        func column(_ item: DuelSide) -> CityBar {
            let ratio = maximum > 0 ? item.points/maximum : 0
            let pixels = max(item.points == 0 ? 3 : 6,leaderHeight*ratio)
            let h = radialHeight(pixels)
            let axis = cities[item.id].target.normal
            let east = normalize(cross(cross(m,x),axis))
            let glow: Float = item.points > 0 ? 0.16+0.42*ratio : 0
            return CityBar(id: item.id,model: BarInstance(
                axisHeight: V4(axis,h),eastWidth: V4(east,unit),
                pigmentGlow: V4(item.metric.pigment,glow),
                reference: V4(0,item.ring == .none ? -1 : 0,1,item.ring == .opponent ? 1 : 0)))
        }
        let pair = [column(request.left),column(request.right)]
        bars = pair
        func cut(_ side: DuelSide, _ bar: BarInstance) -> Float {
            guard side.points > 0, side.part > 0 else { return -1 }
            // Project the rest of the score first. A linear split in world
            // space would enlarge the top segment nearer the camera.
            let pixels = max(6,leaderHeight*(side.points/maximum))
            let rest = pixels*(1-side.part/side.points)
            return clamp(radialHeight(rest)/bar.height)
        }
        cuts = V2(cut(request.left,pair[0].model),cut(request.right,pair[1].model))
        // When the two roofs almost touch a shared level, a bright line
        // makes them read as a tie. Fade by their actual projected gap,
        // independent of the point units, viewport and distance between cities.
        let gap = maximum > 0 ? leaderHeight*(1-request.other.points/maximum) : 0
        let opacity = ramp(2,16,gap)
        if request.aid == .arc && opacity > 0 {
            let leftLeads = request.left.points >= request.right.points
            let shorter = pair[leftLeads ? 1 : 0].model
            let halfAngle = atan2(q,c)
            let wide = ramp(18*radians,35*radians,halfAngle)
            arc = DuelLine(summit: V4(m,top),tangent: V4(leftLeads ? x : -x,halfAngle),
                           extensionBase: V4(shorter.axis,shorter.height),style: V4(1,unit,opacity,wide))
        } else { arc = nil }
    }
}
