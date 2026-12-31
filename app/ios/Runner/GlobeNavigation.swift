import Foundation
import simd

/// Layout offsets belong to the surrounding screen. Keep a temporary sheet
/// shift separate from the saved camera so Back cannot restore a closed sheet.
struct GlobeNavigation {
    private var saved: (pose: Pose, low: Bool)?
    var canGoBack: Bool { saved != nil }
    private(set) var low = false
    var sheet = V2.zero

    // Frame both teams and leave room for the scoring card. The five-city
    // skyline remains available separately in the look controls.
    static let matchup = Pose(36,-97.45,1.92)
    static let horizon: Float = 0.418

    static func offsetForHome(_ size: V2) -> V2 {
        let view = Projection(pose: matchup,size: size,tilt: true,matchup: 1)
        // Angle between the forward ray and the upper tangent to the sphere.
        let halfAngle = asin(1/simd_length(view.eye))
        let nadir = atan2(dot(view.eye,view.up),-dot(view.eye,view.forward))
        let rise = view.focal * tan(halfAngle-nadir)
        return V2(0,horizon + rise/max(1,size.y) - 0.5)
    }

    func layout(_ camera: inout GlobeCamera) {
        camera.targetOffset = sheet + (low ? Self.offsetForHome(camera.size) : .zero)
    }

    /// The game keeps this lens for interactive zoom, focus and back.
    /// Explicit look-development presets restore the standard lens.
    mutating func moveHome(_ camera: inout GlobeCamera, pose: Pose? = nil, at time: Double,
                           duration: Float = 0.86) {
        saved = nil
        low = pose == nil
        camera.matchup = low
        sheet = .zero
        layout(&camera)
        camera.fly(to: pose ?? Self.matchup,at: time,duration: duration)
    }

    mutating func focus(_ camera: inout GlobeCamera, target: Pose, at time: Double) {
        saved = (camera.pose,low)
        low = false
        layout(&camera)
        camera.fly(to: target,at: time)
    }

    mutating func back(_ camera: inout GlobeCamera, at time: Double) {
        guard let saved else { return }
        self.saved = nil
        low = saved.low
        layout(&camera)
        camera.fly(to: saved.pose,at: time)
    }
}

struct CityAnchor {
    let index: Int
    let key: String
    let point: V2
    let visible: Bool

    var payload: [String:Any] {
        ["id":key,"index":index, "x":Double(point.x), "y":Double(point.y), "visible":visible]
    }

    static func project(_ cities: [CityPoint], view: Projection, bars: [CityBar],
                        markers: Bool, ids: [Int]? = nil, reservedRows: [ClosedRange<Float>] = []) -> [Self] {
        (ids ?? Array(cities.indices)).map { i in
            let city = cities[i]
            let axis = city.target.normal
            let tip = bars.first { $0.id == i }?.model.tip
            // Test the base separately. A very tall column must never
            // bring a city from the far side into the label list.
            guard (markers || tip != nil), view.project(axis) != nil,
                  let point = view.project(tip ?? axis) else {
                return Self(index: i,key: city.key,point: .zero,visible: false)
            }
            // Keep the id and real roof even when Flutter must omit the
            // label. Allow a 26 pt pill, its 6 pt gap and touch padding.
            let visible = point.x >= 0 && point.x < view.size.x && point.y >= 0 && point.y < view.size.y
                && !reservedRows.contains { $0.overlaps((point.y-44)...(point.y+44)) }
            return Self(index: i,key: city.key,point: point,visible: visible)
        }
    }
}

/// Edge-triggered only. Native motion can run at 120 Hz without publishing
/// the projected list on every frame. Coalesce changes while a bar grows.
struct AnchorEvents {
    enum Event { case moving, anchors }
    private var dirty = true
    private var moving = false
    mutating func request() { dirty = true }

    mutating func update(cameraMoving: Bool, barsSettled: Bool) -> Event? {
        if cameraMoving {
            guard !moving else { return nil }
            moving = true
            dirty = true
            return .moving
        }
        guard dirty, barsSettled else { return nil }
        moving = false
        dirty = false
        return .anchors
    }
}
