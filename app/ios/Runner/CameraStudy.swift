import Foundation
import simd

/// Deterministic finger geometry in points. Sent to the native touch handler,
/// including the staggered lift of the two fingers. No driver runs on device.
struct CameraStudy {
    enum Action {
        case contact(count: Int, center: V2, span: Float)
        case fly(Pose, Float)
        case rest
    }
    let phase: String
    let action: Action

    init(at t: Double, size: V2, home: Pose) {
        let center = size * 0.5
        let width = min(size.x, size.y)
        // Accelerate from rest. Lift while the two fingers are still moving.
        func progress(_ start: Double, _ end: Double) -> Double {
            let x = min(1,max(0,(t-start)/(end-start)))
            return x*x*(2-x)
        }
        func pinch(_ from: Float, _ to: Float, _ start: Double, _ end: Double) -> Action {
            let fraction = Float(progress(start,end))
            return .contact(count: 2, center: center, span: width*from*pow(to/from,fraction))
        }
        switch t {
        case ..<0.20:
            phase = "ready"; action = .rest
        case ..<1.60:
            phase = "pinchOut"; action = pinch(0.76,0.26,0.20,1.60)
        case ..<1.70:
            phase = "liftMin"; action = .contact(count: 1, center: center, span: 0)
        case ..<3.15:
            phase = "springMin"; action = .rest
        case ..<4.45:
            phase = "pinchMiddle"; action = pinch(0.25,0.72,3.15,4.45)
        case ..<4.56:
            phase = "liftMiddle"; action = .contact(count: 1, center: center, span: 0)
        case ..<5.65:
            phase = "coast"; action = .rest
        case ..<7.20:
            // Approach the new limit before spreading the fingers. Keep the
            // measured pinch physically possible on the same phone.
            phase = "approachMax"; action = .fly(Pose(37.78,-122.4,GlobeCamera.maxZoom*0.48),1.48)
        case ..<8.75:
            phase = "pinchIn"; action = pinch(0.20,0.80,7.20,8.75)
        case ..<10.40:
            phase = "springMax"; action = .rest
        case ..<11.20:
            phase = "pan"
            let dx = 0.24-0.49*Float(progress(10.40,11.20))
            action = .contact(count: 1, center: center+V2(dx*width,0), span: 0)
        case ..<11.70:
            phase = "panCoast"; action = .rest
        case ..<12.47:
            phase = "flight"; action = .fly(Pose(42,15,1.6),1.9)
        case ..<13.10:
            phase = "retarget"; action = .fly(Pose(39,-95,3.7),1.55)
        case ..<13.90:
            phase = "catch"
            let dy = Float(progress(13.10,13.90))*0.16
            action = .contact(count: 1, center: center+V2(0,dy*width), span: 0)
        case ..<14.55:
            phase = "coastNorth"; action = .rest
        default:
            phase = "home"; action = .fly(home,2.3)
        }
    }
}

/// Camera derivatives in physical units. A separate before/after pair at
/// each handoff distinguishes an instantaneous jump from real acceleration
/// during the following frame. No personal touch positions are retained.
struct CameraReading {
    let zoom, speed, tilt, pitchSpeed: Double
    let pan: V2

    init(_ camera: GlobeCamera) {
        zoom = Double(camera.pose.zoom)
        speed = camera.zoomSpeed
        tilt = camera.tiltDegrees
        pitchSpeed = camera.tiltSpeed
        pan = camera.velocity
    }
}

struct CameraEvent {
    let label: String
    let before, after: CameraReading
}

struct MotionRecord {
    let time: Double
    let reading: CameraReading
    let goal: Double?
    let fingers: Int
    let feedback: Bool
    let event: CameraEvent?

    init(time: Double, camera: GlobeCamera, feedback: Bool, event: CameraEvent?) {
        self.time = time
        reading = CameraReading(camera)
        goal = camera.pinching ? camera.zoomTarget : nil
        fingers = camera.pinching ? 2 : (camera.held ? 1 : 0)
        self.feedback = feedback
        self.event = event
    }

    static let columns = [
        "camera_us","zoom","zoom_per_s","tilt_deg","tilt_deg_per_s","east_rad_s","north_rad_s",
        "fingers","target_zoom","limit_feedback","event","pre_zoom","post_zoom",
        "pre_zoom_per_s","post_zoom_per_s","pan_rate_jump","tilt_rate_jump",
    ]

    var fields: [String] {
        func number(_ n: Double) -> String { String((n*1e8).rounded()/1e8) }
        var row = [
            String(Int((time*1e6).rounded())), number(reading.zoom), number(reading.speed),
            number(reading.tilt), number(reading.pitchSpeed), number(Double(reading.pan.x)),
            number(Double(reading.pan.y)), String(fingers), goal.map(number) ?? "", feedback ? "1" : "0",
        ]
        if let e = event {
            row += [
                e.label, number(e.before.zoom), number(e.after.zoom), number(e.before.speed),
                number(e.after.speed), number(Double(simd_distance(e.before.pan, e.after.pan))),
                number(abs(e.before.pitchSpeed-e.after.pitchSpeed)),
            ]
        }
        return row + Array(repeating: "", count: Self.columns.count-row.count)
    }
}
