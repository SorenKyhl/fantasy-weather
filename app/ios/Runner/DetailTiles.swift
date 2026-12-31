import Foundation
import simd
import Metal
import QuartzCore

/// Six slots cost at most ~33 MiB including mips. The base map remains
/// bound throughout. Disk work is serialized and the next job is always
/// chosen using the latest camera, even if the user just crossed the globe.
final class DetailTiles {
    private struct Tile {
        let key: Int
        let map: MTLTexture
        let readyTime: Double
    }

    private static let capacity = 6
    private let store: TextureStore
    private let display: DisplayLoop
    private let decode = DispatchQueue(label: "earth.tiles", qos: .utility)
    private var resident = [Int: Tile]()
    var textureBytes: Int { resident.values.reduce(0) { $0+$1.map.allocatedSize } }
    private var unavailable = Set<Int>()
    private let covered: Set<Int>?
    var loadFailed: ((GlobeLoadFailures.Source,GlobeLoadReason) -> Void)? {
        didSet { if covered == nil { loadFailed?(.bundled,.invalid) } }
    }
    private var pending = false
    private var requested = [Int]()
    private var focus = V2(-1,-1)
    private var lastZoom: CFTimeInterval = 0
    private var coolDown: CFTimeInterval = 0
    private let fallback: MTLTexture
    #if targetEnvironment(simulator)
    private(set) var captureSettled = false
    #endif

    init(store: TextureStore, fallback: MTLTexture, display: DisplayLoop) {
        self.display = display
        self.store = store
        self.fallback = fallback
        covered = Self.coverage(try? store.assets.load("tiles/coverage.json"))
    }

    // The packer leaves open water on the base map. Skip those cells
    // before choosing the nearest six. A damaged index falls back to
    // independent lookups, so any intact land pairs can still load.
    static func coverage(_ data: Data?) -> Set<Int>? {
        guard let data, data.count <= 1024,
              let ids = try? JSONDecoder().decode([Int].self,from:data),
              !ids.isEmpty, ids.allSatisfy({ (0..<72).contains($0) }),
              Set(ids).count == ids.count else { return nil }
        return Set(ids)
    }

    static func keys(near uv: V2, covered: Set<Int>? = nil) -> [Int] {
        var keys = [(Int,Float)]()
        let x = Int(floor(uv.x)), y = Int(floor(uv.y))
        for row in (y-1)...(y+1) where (0..<6).contains(row) {
            for col in (x-1)...(x+1) {
                let key = row*12+(col+12)%12
                if let covered, !covered.contains(key) { continue }
                let offset = V2(Float(col)+0.5,Float(row)+0.5)-uv
                keys.append((key,simd_length_squared(offset)))
            }
        }
        return keys.sorted { $0.1 < $1.1 }.map { $0.0 }
    }

    func releaseForMemoryPressure() {
        resident.removeAll()
        requested.removeAll()
        focus = V2(-1,-1)
        coolDown = CACurrentMediaTime()+15
    }

    func update(pose: Pose, enabled: Bool) {
        let time = CACurrentMediaTime()
        guard enabled, pose.zoom > 1.08, time > coolDown else {
            if !requested.isEmpty {
                requested.removeAll()
                focus = V2(-1,-1)
            }
            if time-lastZoom > 8, !resident.isEmpty { resident.removeAll() }
            return
        }
        lastZoom = time
        let position = V2(6+pose.longitude*(6/Float.pi),3-pose.latitude*(6/Float.pi))
        if simd_length_squared(position-focus) > 0.0036 {
            focus = position
            requested = Self.keys(near: position,covered: covered).filter { !unavailable.contains($0) }
        }
        guard !pending else { return }
        let wanted = requested.prefix(Self.capacity)
        guard let key = wanted.first(where: { resident[$0] == nil }) else { return }
        pending = true
        decode.async { [weak self, store, display] in
            let tile: MTLTexture? = autoreleasepool {
                guard let data = try? store.assets.load("tiles/\(key).jpg"),
                      let gray = try? store.assets.load("tiles/n\(key).jpg"),
                      var image = try? Pixels(data: data, format: .rgba8Unorm_srgb, expected: (1040,1040)),
                      let night = try? Pixels(data: gray, format: .r8Unorm, expected: (1040,1040))
                else { return nil }
                // Keep reflectance in sRGB and use the otherwise empty linear
                // alpha channel for VIIRS energy. No second sample or GPU page.
                Self.packNight(night, into: &image)
                return try? store.upload(image, label: "Surface \(key)")
            }
            display.post {
                guard let self else { return }
                self.pending = false
                guard let tile else {
                    self.loadFailed?(.bundled,.decode)
                    self.unavailable.insert(key)
                    self.requested.removeAll { $0 == key }
                    return
                }
                let current = self.requested.prefix(Self.capacity)
                guard current.contains(key) else { return }
                if self.resident.count >= Self.capacity,
                   let old = self.resident.keys.first(where: { !current.contains($0) }) {
                    self.resident[old] = nil
                }
                self.resident[key] = Tile(key: key, map: tile, readyTime: CACurrentMediaTime())
            }
        }
    }

    static func packNight(_ night: Pixels, into day: inout Pixels) {
        precondition(night.bytes.count*4 == day.bytes.count)
        day.bytes.withUnsafeMutableBufferPointer { dst in
            night.bytes.withUnsafeBufferPointer { src in
                for i in src.indices { dst[i*4+3] = src[i] }
            }
        }
    }

    // West, east, north, south. Use a missing neighbor's base map until
    // its high-resolution page has faded in. Longitude wraps at the date line.
    static func edgeWeights(_ key: Int, weights: [Int: Float]) -> V4 {
        let left = key%12 == 0 ? key+11 : key-1
        let right = key%12 == 11 ? key-11 : key+1
        return V4(weights[left] ?? 0, weights[right] ?? 0, weights[key-12] ?? 0, weights[key+12] ?? 0)
    }

    func encode(_ encoder: MTLRenderCommandEncoder) {
        let now = CACurrentMediaTime()
        var pages = [V4](repeating: V4(-1,-1,0,0), count: Self.capacity*2)
        var weights = [Int: Float]()
        for key in requested.prefix(Self.capacity) {
            if let tile = resident[key] { weights[key] = ramp(0,0.34,Float(now-tile.readyTime)) }
        }
        #if targetEnvironment(simulator)
        // Check the actual bindings for this frame. No outstanding page can
        // replace a placeholder or change its blend on the next draw.
        captureSettled = !pending && now >= coolDown &&
            requested.prefix(Self.capacity).allSatisfy { weights[$0] == 1 }
        #endif
        for i in 0..<Self.capacity {
            if i < requested.count, let tile = resident[requested[i]], let weight = weights[tile.key] {
                pages[i] = V4(Float(tile.key%12),Float(tile.key/12),weight,0)
                pages[Self.capacity+i] = Self.edgeWeights(tile.key, weights: weights)
                encoder.setFragmentTexture(tile.map, index: 8+i)
            } else {
                encoder.setFragmentTexture(fallback, index: 8+i)
            }
        }
        encoder.setFragmentBytes(pages, length: pages.count*MemoryLayout<V4>.stride, index: 1)
    }
}
