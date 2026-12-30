import MetalKit
import simd

enum DraftRoster: String, CaseIterable { case mine, opponent, none }

struct CityPoint {
    let name, key: String
    let target: Pose
    let roster: DraftRoster

    static func rosters(_ cities: [CityPoint], week: BarWeek? = nil) -> [String:[Int]] {
        let ids = week?.ids ?? cities.indices.filter { cities[$0].roster != .none }
        let teams: [DraftRoster] = week == nil ? [.mine,.opponent] : DraftRoster.allCases
        return Dictionary(uniqueKeysWithValues: teams.map { team in
            (team.rawValue, ids.filter { (week?.rows[$0]?.ring ?? cities[$0].roster) == team })
        })
    }

    static func selection(_ id: Int?, cities: [CityPoint], week: BarWeek? = nil) -> [String:Any] {
        guard let id, cities.indices.contains(id) else { return ["index":-1,"roster":NSNull()] }
        let ring = week?.rows[id]?.ring ?? cities[id].roster
        return ["id":cities[id].key,"index":id,"roster":ring.rawValue]
    }

    init?(_ data: [String: Any]) {
        guard let name = data["name"] as? String,
              let lat = data["latitude"] as? NSNumber,
              let lon = data["longitude"] as? NSNumber,
              (-90...90).contains(lat.floatValue), (-180...180).contains(lon.floatValue)
        else { return nil }
        key = data["id"] as? String ?? name
        self.name = name
        roster = DraftRoster(rawValue: data["roster"] as? String ?? "") ?? .mine
        target = Pose(lat.floatValue, lon.floatValue, 3.7)
    }
}

struct Marker {
    let center: V2
    let id: Int
    let selected: Bool
    let roster: DraftRoster
    let scale: Float
}

struct TouchSample {
    let point: V2
    let span: Float
    let time: Double
    let count: Int
    // Direction is modulo π. The set of touches has no stable order.
    var angle: Float = 0
}

/// Use touch locations directly instead of waiting for a pan recognizer's
/// distance threshold. Flutter owns controls positioned above this view.
final class TouchSurface: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    var viewport: ((V2, CGSize, Int, Bool) -> Void)?
    var gameSurface = false {
        didSet { if oldValue != gameSurface { updateViewport() } }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateViewport()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateViewport()
    }

    private func updateViewport() {
        let screen = window?.windowScene?.screen
        let native = screen?.scale ?? traitCollection.displayScale
        let scale = gameSurface ? min(2,native) : native
        let size = V2(max(1,Float(bounds.width)),max(1,Float(bounds.height)))
        let pixels = CGSize(width: (CGFloat(size.x)*scale).rounded(), height: (CGFloat(size.y)*scale).rounded())
        if metalLayer.drawableSize != pixels {
            metalLayer.contentsScale = scale
            metalLayer.drawableSize = pixels
        }
        viewport?(size, pixels, screen?.maximumFramesPerSecond ?? 60, window != nil && !bounds.isEmpty)
    }

    /// UIKit hit-tests each contact once. A pan begun in the clear region
    /// can finish under the sheet without losing its velocity or release.
    var bottomInset: CGFloat = 0

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        point.y < bounds.maxY - bottomInset && super.point(inside: point, with: event)
    }

    var input: ((TouchSample, UITouch.Phase) -> Void)?

    private func send(_ event: UIEvent?, _ phase: UITouch.Phase) {
        guard let event else { return }
        let touches = (event.allTouches ?? []).filter {
            $0.phase != .ended && $0.phase != .cancelled && $0.view === self
        }
        let points: [V2] = touches.map { t in
            let p = t.location(in: self)
            return V2(Float(p.x),Float(p.y))
        }
        let center = points.reduce(.zero,+) / Float(max(1,points.count))
        let line = points.count == 2 ? points[1]-points[0] : .zero
        input?(TouchSample(point: center,span: length(line),time: event.timestamp,count: points.count,
                           angle: points.count == 2 ? atan2(line.y,line.x) : 0),phase)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.began) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.moved) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.ended) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.cancelled) }
}
