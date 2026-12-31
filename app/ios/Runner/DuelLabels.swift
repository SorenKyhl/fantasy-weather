import Foundation
import simd

/// These words are shaped once per comparison. Their rectangles share
/// the camera and the presentation clock used by the bars.
struct DuelWords: Equatable {
    struct Run: Equatable {
        let text: String
        let numeric, mine: Bool

        init(_ text: String, numeric: Bool = false, mine: Bool = false) {
            self.text = text
            self.numeric = numeric
            self.mine = mine
        }
    }
    let lines: [[Run]] // feet L, R, then caps L, R
    private let difference: Float
    func placeBeside(_ index: Int, span: Float, threshold: Float) -> Bool {
        (index == 0 ? -difference : difference)*span > threshold
    }

    init(_ request: DuelRequest, cities: [CityPoint]) {
        func number(_ value: Float) -> String {
            String(format: "%.1f",locale: Locale(identifier: "en_US_POSIX"),value)
        }
        let sides = [request.left,request.right]
        let total = request.leader.points
        difference = total > 0 ? (request.left.points-request.right.points)/total : 0
        let names = sides.map { [Run(cities[$0.id].name)] }
        let values: [[Run]] = sides.map { side in
            let mine = side.ring == .mine
            let city = Run(number(side.city),numeric: true,mine: mine)
            switch request.measure {
            case .team:
                return [Run("Team "),Run(number(side.points),numeric: true),Run("  ·  City "),city]
            case .day:
                let prefix = side.part > 0 ? "+" : ""
                let delta = Run(prefix+number(side.part),numeric: true,mine: mine)
                return [Run("City "),Run(number(side.city),numeric: true),Run("  ·  Day "),delta]
            case nil:
                return [city]
            }
        }
        lines = names+values
    }
}

/// Logical-point rectangles. Preserve disjoint halves even for two very
/// long names, a small phone and a pair on opposite sides of the Pacific.
struct DuelLabelFrame {
    let words: DuelWords
    let view: Projection
    let window: V4
    let bars: [CityBar]
    let arc: DuelLine?
    var alpha: Float

    func city(at point: V2, widths: [Float]) -> Int? {
        for (index,box) in boxes(widths:widths).enumerated() where box.z > 0 && box.w > 0 {
            if point.x >= box.x, point.x < box.x+box.z, point.y >= box.y, point.y < box.y+box.w {
                return bars[index%2].id
            }
        }
        return nil
    }

    func boxes(widths: [Float]) -> [V4] {
        guard widths.count == 4, bars.count == 2 else { return [] }
        let left = window.x+7, right = window.z-7, mid = (left+right)*0.5
        let top = window.y+5, bottom = window.w-5
        let space = bottom-top
        let h = min(26,space*0.225)
        let scale = min(h/26,(mid-left-4)/max(1,widths.max() ?? 1))
        guard scale >= 0.58 else { return [] }
        let height = 26*scale
        let pad: Float = 6
        let text = widths.map { $0*scale }
        // Project the same great circle as levelVertex, including its
        // width-dependent crown. A line between the endpoints alone
        // underestimates headroom when a pair spans a continent.
        var curve: [V2] = []
        if let arc, arc.style.z > 0 {
            let mid = V3(arc.summit.x,arc.summit.y,arc.summit.z)
            let tangent = V3(arc.tangent.x,arc.tangent.y,arc.tangent.z)
            for i in 0...20 {
                let angle = arc.tangent.w*(Float(i)*0.1-1)
                let n = mid*cos(angle)+tangent*sin(angle)
                if let point = view.project(n*(1+arc.summit.w)) { curve.append(point) }
            }
        }
        func roof(_ x: Float, _ w: Float) -> Float {
            var y = bottom
            for i in curve.indices.dropFirst() {
                let a = curve[i-1], b = curve[i]
                if max(a.x,b.x) >= x-4 && min(a.x,b.x) <= x+w+4 {
                    let span = b.x-a.x
                    if abs(span)<0.00001 { y = min(y,a.y,b.y); continue }
                    let lo = clamp((x-4-a.x)/span), hi = clamp((x+w+4-a.x)/span)
                    y = min(y,a.y+(b.y-a.y)*lo,a.y+(b.y-a.y)*hi)
                }
            }
            return y
        }
        var result = [V4](repeating: .zero,count: 4)
        for i in 0...1 {
            let model = bars[i].model
            guard let foot = view.project(model.axis), let tip = view.project(model.tip) else { return [] }
            let a = i == 0 ? left : mid+3, b = i == 0 ? mid-3 : right
            func centered(_ p: V2, width: Float) -> V4 {
                V4(clamp(p.x-width*0.5,a,b-width),p.y,width,height)
            }
            let radius = model.halfWidth*view.focal/dot(model.axis-view.eye,view.forward)
            let ring = 2.14*radius*abs(dot(model.axis,view.forward))
            let name = centered(V2(foot.x,min(bottom-height,foot.y+ring+pad+2)),width: text[i])
            result[i] = name
            let w = text[2+i]
            let high = min(name.y-height-pad,tip.y-height-radius*0.72-8)
            var score = centered(V2(tip.x,max(top,high)),width: w)
            if let arc, arc.style.z > 0, let altitude = view.project(model.axis*(1+arc.summit.w)) {
                // Decide which side to occupy from the scores and
                // the free rectangle once. A projected gap can cross
                // a threshold mid-pinch or mid-tilt, teleporting a pill.
                let span = min(0.47*space,0.70*(right-left))
                // For a close result put both numbers above the line.
                // The extension is a full-width ghost. Move the lower
                // score to its inside instead of covering either edge.
                let room = radius*1.48+pad
                if words.placeBeside(i,span: span,threshold: height+2*pad+6) {
                    let x = i == 0 ? tip.x+room : tip.x-room-w
                    // A short bar's value can extend across the midline
                    // underneath the other label. Keep the far tower clear.
                    let opposite = bars[1-i].model
                    let otherFoot = view.project(opposite.axis) ?? V2(mid,name.y)
                    let otherTop = view.project(opposite.tip) ?? otherFoot
                    let ceiling = min(name.y,otherFoot.y+pad)
                    let y = min(ceiling-height-pad,max(altitude.y+pad+3,tip.y-height*0.5-6))
                    let t = clamp((otherFoot.y-y-height)/max(1,otherFoot.y-otherTop.y))
                    let farX = otherFoot.x+t*(otherTop.x-otherFoot.x)
                    let width = min(w,max(0,abs(farX-tip.x)-room*2))
                    let preferred = i == 0 ? x : x+w-width
                    score = V4(preferred,y,width,height)
                } else {
                    let arcTop = roof(score.x,score.z)
                    score.y = max(top,min(high,altitude.y-height-pad-radius*0.66,arcTop-height-pad))
                }
            }
            result[2+i] = score
        }
        return result
    }
}
