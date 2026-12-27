import MetalKit
import simd

struct CityPoint {
    let name: String
    let target: Pose

    init?(_ data: [String: Any]) {
        guard let name = data["name"] as? String,
              let lat = data["latitude"] as? NSNumber,
              let lon = data["longitude"] as? NSNumber else { return nil }
        self.name = name
        target = Pose(lat.floatValue, lon.floatValue, 3.7)
    }
}

struct Marker {
    let center: V2
    let id: Int
    let selected: Bool
}

struct TouchSample {
    let point: V2
    let span: Float
    let time: Double
    let count: Int
}

/// Use touch locations directly instead of waiting for a pan recognizer's
/// distance threshold. Flutter owns controls positioned above this view.
final class TouchSurface: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    var viewport: ((V2, CGSize, Int, Bool) -> Void)?
    var efficient = false {
        didSet { if efficient != oldValue { updateViewport() } }
    }

    static func renderScale(native: CGFloat, efficient: Bool) -> CGFloat {
        efficient ? min(native, 2) : native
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
        let scale = Self.renderScale(native: screen?.scale ?? traitCollection.displayScale,
                                     efficient: efficient)
        let size = V2(max(1,Float(bounds.width)),max(1,Float(bounds.height)))
        let pixels = CGSize(width: (CGFloat(size.x)*scale).rounded(), height: (CGFloat(size.y)*scale).rounded())
        if metalLayer.drawableSize != pixels {
            metalLayer.contentsScale = scale
            metalLayer.drawableSize = pixels
        }
        viewport?(size, pixels, screen?.maximumFramesPerSecond ?? 60, window != nil && !bounds.isEmpty)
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
        let span = points.count == 2 ? simd_distance(points[0],points[1]) : 0
        input?(TouchSample(point: center, span: span, time: event.timestamp, count: points.count),phase)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.began) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.moved) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.ended) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { send(event,.cancelled) }
}
