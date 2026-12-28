import Foundation
import simd

/// A Web Mercator quadtree. Each layer has independent coverage and time.
/// Level 6 is about 2.44 km/texel at the equator, just finer than the bundle.
struct MapTile: Hashable {
    enum Layer: Int, CaseIterable { case color, terrain, lights }
    let layer: Layer
    let z, x, y: Int
    static let side = 256
    static let first = 6
    static let last = 11
    static let tableLength = Layer.allCases.count * (last-first+1) * 256

    init(_ layer: Layer, _ z: Int, _ x: Int, _ y: Int) {
        self.layer = layer
        self.z = z
        self.x = x & ((1 << z)-1)
        self.y = y
    }

    init(_ layer: Layer, _ z: Int, uv: V2) {
        let p = uv*Float(1 << z)
        self.init(layer,z,Int(floor(p.x)),Int(floor(p.y)))
    }

    var parent: MapTile { MapTile(layer,z-1,x/2,y/2) }
    func neighbor(_ dx: Int, _ dy: Int) -> MapTile { MapTile(layer,z,x+dx,y+dy) }

    static func mercator(_ n: V3) -> V2 {
        V2(0.5+atan2(n.x,n.z)/(2*Float.pi),
           0.5-atanh(clamp(n.y,-0.9999,0.9999))/(2*Float.pi))
    }

    // Direct lookup per level, with an exact coordinate tag. Two distant
    // tiles which alias this window can never display one another's pixels.
    var address: Int { ((layer.rawValue*6+z-6)*256) + (y & 15)*16 + (x & 15) }
    var tag: UInt32 { UInt32((x << 11) | y) }
    var sentinel: Bool { layer == .color && z >= 8 }
    var name: String { (sentinel ? "s2-2016-" : "")+"\(layer.rawValue)-\(z)-\(x)-\(y)" }
    var metres: Float {
        let latitudeScale = 1/cosh(Float.pi*(1-2*(Float(y)+0.5)/Float(1 << z)))
        return (2*Float.pi*6371000/Float(Self.side << z))*latitudeScale
    }

    var url: URL {
        let product: String, limit: Int, ext: String
        switch layer {
        case .color where z < 8:
            product = "BlueMarble_NextGeneration/default"
            limit = 8; ext = "jpeg"
        case .color:
            // The unversioned WMTS identifier is the 2016 CC BY vintage.
            // Never substitute a newer noncommercial mosaic.
            return URL(string: "https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g/\(z)/\(y)/\(x).jpg")!
        case .terrain:
            product = "ASTER_GDEM_Color_Index/default"
            limit = 12; ext = "png"
        case .lights:
            product = "VIIRS_Black_Marble/default/2016-01-01"
            limit = 8; ext = "png"
        }
        return URL(string: "https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/\(product)/GoogleMapsCompatible_Level\(limit)/\(z)/\(y)/\(x).\(ext)")!
    }
}

/// Compute the working set off the render thread. Sampling the actual rays
/// naturally spends finer levels in the foreground than at the horizon.
struct MapPyramid {
    let view: Projection
    let sun: V3
    let night: Bool
    let zoom: Float
    static let capacity = 176
    static let workingSet = 148

    func differs(from old: Self) -> Bool {
        if view.size != old.view.size || night != old.night { return true }
        let d = view.distance
        return abs(d-old.view.distance) > d*0.035 ||
            distance_squared(view.eye,old.view.eye) > d*d*0.00032 ||
            distance_squared(view.forward,old.view.forward) > 0.0005 ||
            distance_squared(view.center,old.view.center) > 625 ||
            distance_squared(sun,old.sun) > 0.0003
    }

    // Target one or fewer source texels per horizontal pixel at native scale.
    // The pitch towards the horizon is larger. Mips handle that second axis.
    func level(_ n: V3, depth: Float) -> Float {
        let pixel = depth/view.focal
        return log2((2*Float.pi/256)*sqrt(max(0.0001,1-n.y*n.y))/pixel)
    }

    func plan() -> [MapTile] {
        guard zoom >= 3.5, let focus = view.hit(view.center) else { return [] }
        let middle = level(focus,depth: view.distance)
        let top = min(MapTile.last,max(MapTile.first,Int(ceil(middle+0.4))))
        var ranks = [MapTile: Float]()
        ranks.reserveCapacity(360)
        for j in 0...32 {
            for i in 0...16 {
                let screen = V2(Float(i)/16,Float(j)/32)
                let point = view.size*screen
                guard let n = view.hit(point), abs(n.y) < 0.99626 else { continue }
                let uv = MapTile.mercator(n)
                let dx = (point-view.center)/view.size
                let radius = length(dx*V2(0.82,1.15))
                let depth = dot(n-view.eye,view.forward)
                let scale = level(n,depth: max(depth,0.0001))
                let daylight = dot(n,sun)
                func request(_ layer: MapTile.Layer, ceiling: Int, bias: Float, priority: Float) {
                    let floor = max(MapTile.first,ceiling-2)
                    let wanted = max(floor,min(ceiling,Int(ceil(scale-bias-0.13))))
                    var tile = MapTile(layer,wanted,uv: uv)
                    while tile.z >= floor {
                        let rank = radius + priority + Float(tile.z-floor)*0.072
                        if rank < (ranks[tile] ?? .infinity) { ranks[tile] = rank }
                        tile = tile.parent
                    }
                }
                request(.color,ceiling: top,bias: 0,priority: 0)
                // The relief also carries the high-resolution land/water mask.
                request(.terrain,ceiling: max(6,top-1),bias: 0.78,priority: 0.038)
                if night, daylight < 0.045 {
                    request(.lights,ceiling: min(8,top),bias: 0,priority: -0.06)
                }
            }
        }
        let sorted = ranks.sorted { a,b in
            if a.value != b.value { return a.value < b.value }
            if a.key.address != b.key.address { return a.key.address < b.key.address }
            return a.key.tag < b.key.tag
        }
        // Reserve spare slots for simultaneous old/new pages during the fade.
        var seen = Set<Int>()
        var plan = [MapTile]()
        for entry in sorted where seen.insert(entry.key.address).inserted {
            plan.append(entry.key)
            if plan.count == Self.workingSet { break }
        }
        return plan
    }
}
