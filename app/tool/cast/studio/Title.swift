// Use the enamel meter already built from the app icon. The wordmark is
// a second skinned actor with individual letters and no live reading.
import Foundation
import simd

enum Title {
    typealias B = CastBeat
    static var takes: [TakeSource] {
        [
            TakeSource("titleBeat","snowGauge",1.5,1.5,[0.38],fitSegments:true,pins:[384],sample:meter),
            TakeSource("titleSet","titleGauge",1.5,1.5,[],fitSegments:true,
                       pins:[228,384,388,454,546,574,583,612],sample:sign)
        ]
    }

    static func meter(_ t: Float) -> CastPose {
        var p = CastPose()
        let lift = B.hold(0,0.093,0.114,0.314,t)
        let fall = clamp((t-0.104)/0.276)
        let wind = B.hold(0.095,0.233,0.249,0.366,t)
        let press = B.hold(0.334,0.38,0.404,0.553,t)
        let bounce = B.ring(t-0.403,0.539,waves:1.374)
        let tuck = B.hold(0.581,0.64,0.667,0.815,t)
        let shake = B.ring(t-0.643,0.537,waves:1.817)
        let settle = B.ring(t-1.008,0.454,waves:1.273)
        let spring = Toys.hop(t,0.425,0.509,0.64)
        let bank = B.hold(0.291,0.405,0.418,0.883,t)
        let spin = 1-B.ease(0.032,0.405,t)
        let angle = -1.104*spin-0.22*lift+0.232*bounce-0.11*shake+0.08*settle
        let y = 1-0.063*lift+0.11*wind-0.243*press+0.151*bounce-0.091*tuck+0.069*shake
        let up = 0.115+1.298*(1-fall*fall)+0.183*lift+0.111*spring
        let x = -0.153*spin+0.041*bounce-0.058*shake
        let root = CastTransform(shift:V3(x,up,0),turn:V3(0,angle,0),size:B.volume(y))
        p["base"] = root
        // Cancel the fall on the snow bank. X and Z are equal, so the
        // inverse yaw commutes with the volume-preserving scale.
        let fixed = root.matrix(at:.zero).inverse.point(V3(0,0.03,0))
        let roll = V3(1+0.21*bank,1-0.227*press+0.09*bounce-0.104*tuck,1+0.035*shake)
        p["bank"] = CastTransform(shift:fixed,size:roll/root.size,axis:root.rotation.inverse)
        for k in ["fill","level"] { p.show(k,0) }

        // A second, lighter load of snow. The clumps roll off the
        // crown, leaving a clean silhouette for the letters.
        let cap = B.ease(0.378,0.517,t)
        let snow = clamp((t-0.432)/0.208)
        let squash = 1-0.294*tuck+0.156*shake
        let position = V3(0.138*(1-snow),1.018*(1-snow*snow)-0.042*tuck,0)
        p["cap"] = CastTransform(shift:position,turn:V3(0,0,0.159*(1-snow)-0.136*shake),
                                 size:B.volume(squash)*cap)
        for i in 0...10 {
            let u = clamp((t-0.609-0.008*Float(i%3))/(0.309+0.042*Float(i%4)))
            let arc = 4*u*(1-u)
            let d: Float = i < 5 ? -1 : 1
            let spread = Float(i%3)
            let reach = (0.58+0.096*spread)*u*(2-u)
            let height = (0.231+0.084*spread)*arc-0.837*u*u
            let bone = "powder"+String(i)
            p[bone].shift = V3(d*reach,height,0.167*arc+0.073*spread*u)
            p[bone].size = V3(repeating:(1+0.844*arc)*(1-B.ease(0.63,1,u)))
        }
        for i in 0...2 {
            let lag = Float(i)*0.039
            let show = B.spring(t-0.347-lag,0.411,waves:1.139,drag:4.911)
            let kick = B.ring(t-0.62-lag,0.567,waves:1.34)
            let twist = B.ring(t-0.849-lag,0.469,waves:1.267)
            let d: Float = i==1 ? 1 : -1
            let bone = "flake"+String(i)
            let slide: Float = i==2 ? 0.087 : 0
            p[bone].shift = V3(d*(-0.458*(1-show)+0.133*kick),
                               slide-0.292*(1-show)+0.18*kick-0.061*twist,0)
            p[bone].turn = V3(0,0.719*twist,d*(2.214*(1-show)+0.571*kick))
            p[bone].size = V3(repeating:show*(1+0.117*twist))
        }
        p.shadow = 1-0.723*spin
        p.shadowWidth = 1+0.17*press
        p.studio = 0.773*press-0.913*bounce+0.769*shake
        p.light = 0.529*press+0.352*tuck
        return p
    }

    static func sign(_ t: Float) -> CastPose {
        var p = CastPose()
        p.shadow = 0
        let reveal = B.ease(0.647,0.934,t)
        let set = B.ring(t-0.957,0.466,waves:1.47)
        let hit = B.hold(0.867,0.99,1.017,1.14,t)
        p["sign"].shift = V3(0,-0.594-0.098*(1-reveal)+0.022*set,0.831+0.108*hit)
        p["sign"].turn = V3(-0.158*(1-reveal)+0.048*set,0.154*(1-reveal),-0.086*(1-reveal))
        for key in ["upper","lower"] {
            let top = key == "upper"
            let lag: Float = top ? 0 : 0.11
            let u = B.spring(t-0.647-lag,0.464,waves:1.164,drag:4.791)
            let bend = B.ring(t-0.911-lag,0.367,waves:1.194)
            let d: Float = top ? 1 : -1
            // Leave a channel of gold under the first word while the
            // lower plaque overshoots, even at the low launch camera.
            let clearance = (top ? Float(0.076) : -0.017)*B.hold(0.811,0.914,1.013,1.206,t)
            p[key].shift = V3(0.196*d*(1-u),0.146*d*(1-u)+clearance,0.078*bend)
            p[key].size = B.volume(1+0.118*bend)*u
            p[key].turn = V3(0.67*d*(1-u),-d*0.136*bend,0)
            for i in 0..<(top ? 7 : 8) {
                let center: Float = top ? 3 : 3.5
                let delay = 0.018*abs(Float(i)-center)
                let letter = "letter"+(top ? "F" : "S")+String(i)
                let pulse = B.hold(0.811+lag+delay,0.941+lag+delay,0.957+lag+delay,1.105+lag+delay,t)
                let answer = B.ring(t-0.962-lag-delay,0.333,waves:1.443)
                let z = 0.053*pulse-0.016*answer
                p[letter].shift = V3(0,0.024*pulse+0.012*answer,z)
                p[letter].size = V3(1+0.023*pulse,1+0.137*pulse-0.081*answer,1)
                p[letter].turn.x = -0.193*pulse+0.055*answer
            }
        }
        for i in 0...1 {
            let d: Float = i==0 ? -1 : 1
            let lag = 0.047*Float(i)
            let sparkle = B.spring(t-0.91-lag,0.459,waves:1.142,drag:4.269)
            let bone = "spark"+String(i)
            p[bone].size = V3(repeating:sparkle)
            p[bone].turn.z = d*2.184*(1-sparkle)
            let drop = B.ease(0.966+lag,1.195+lag,t)
            let cap = B.ring(t-1.198-lag,0.247,waves:1.222)
            let ice = "icing"+String(i)
            p[ice].shift = V3(-d*0.077*(1-drop),0.361*(1-drop)+0.033*cap,0)
            p[ice].size = B.volume(1-0.207*cap)*B.ease(0.973+lag,1.069+lag,t)
        }
        p.light = 0.41*hit
        p.studio = 1.317*hit-0.69*set
        return p
    }
}
