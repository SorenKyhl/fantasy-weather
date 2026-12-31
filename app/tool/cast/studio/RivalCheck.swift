// Check the original packed skins, including Rain's handed canopy and
// the penguin's flattened flipper. The catalogue binds one opponent.
// Independently test the 8 × 8 authoring combinations at the grip.
import Foundation
import simd

enum RivalCheck {
    static func verify(_ all: [String:CastTake], players: [String:CastMesh]) {
        let keys = ["Stare","Flex","Slump","Shake"]
        let contact = [246,330,330,288]
        var grips = [[String:[V3]]](repeating:[:],count:2)
        var overreach: Float = -10, closest: Float = 10
        var obstacle = "", hand = ""
        var tested = 0, maxExtent: Float = 0
        for slot in 0...1 {
            let left = slot == 0
            let inward: Float = left ? 1 : -1
            for player in players.keys.sorted() {
                let mesh = players[player]!
                let suffix = String(player.dropLast(6)).capitalized
                let name = left ? "duel" : "rival"
                let glove = left && suffix != "Drop" ? "mitt1" : "mitt0"
                let fingers = Sample.read(mesh) { $0 == glove }
                let skin = Sample.read(mesh) { $0 != glove }
                let start = all[name+"Stare"+suffix]!.sample(0).matrices(mesh.joints)
                var line = [V3]()
                for (k,key) in keys.enumerated() {
                    let take = all[name+key+suffix]!
                    precondition(take.rig == player && take.impacts == (left ? [contact[k]] : []) && !take.loop)
                    for edge in [0,take.duration] {
                        let value = take.sample(Float(edge)/600).matrices(mesh.joints)
                        for (i,bone) in start.enumerated() {
                            for j in 0...3 {
                                precondition(distance(bone[j],value[i][j]) < 0.001,
                                             "Seam \(take.name) \(edge) \(mesh.joints[i].name)")
                            }
                        }
                    }
                    for tick in 0...take.duration {
                        let hold = key == "Shake" && (288...619).contains(tick)
                        guard hold || tick%5 == 0 else { continue }
                        let pose = take.sample(Float(tick)/600)
                        let parts = pose.matrices(mesh.joints)
                        if tick%5 == 0 {
                            for v in skin {
                                if parts[v.first][0] == .zero && (v.weight == 1 || parts[v.second][0] == .zero) { continue }
                                let p = v.position(parts)
                                let margin = -inward*p.x
                                maxExtent = max(margin,maxExtent)
                                if margin < closest {
                                    closest = margin
                                    obstacle = "\(take.name) \(mesh.joints[v.first].name) at \(tick)"
                                }
                            }
                            tested += 1
                        }
                        if pose[glove].size.x == 0 {
                            precondition(!hold)
                            continue
                        }
                        var reach = -Float.infinity, point = V3.zero
                        for v in fingers {
                            let q = v.position(parts)
                            if q.x*inward > reach {
                                reach = q.x*inward
                                point = q
                            }
                        }
                        if reach > overreach {
                            overreach = reach
                            hand = "\(take.name) at \(tick)"
                        }
                        if hold { line.append(point) }
                    }
                }
                grips[slot][player] = line
            }
        }
        var worst: Float = 0, place = ""
        for (l,a) in grips[0] {
            for (r,b) in grips[1] {
                precondition(a.count==332 && b.count==a.count)
                for (i,(p,q)) in zip(a,b).enumerated() {
                    if distance(p,q)>worst {
                        worst = distance(p,q)
                        place = "\(l) + \(r) at \(i+288)"
                    }
                }
            }
        }
        print("Rivalry · \(tested) poses · nearest non-grip \(closest) \(obstacle) · width from centre \(maxExtent)")
        print("Handshake · \(grips[0].count*grips[1].count) pairings · \(worst) gap \(place) · \(overreach) crossing \(hand)")
        precondition(closest > 0.05 && worst < 0.0025 && overreach < 0.0015 && maxExtent < 3.25)
    }
}
