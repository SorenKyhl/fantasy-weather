import Metal
import QuartzCore
import simd

/// Display-loop owner of the virtual texture. A worker computes each new
/// footprint. At most two complete MIP chains join a frame on the draw queue.
/// The live table is immutable from bind until GPU completion.
final class SurfaceStream {
    private struct Page {
        let slot: Int
        var start: Double
        var from: Float
        var retiring: Bool
        func weight(_ time: Double) -> Float {
            let fraction = ramp(0,retiring ? 0.25 : 0.48,Float(time-start))
            return from + ((retiring ? 0 : 1)-from)*fraction
        }
    }
    private struct Ready {
        let tile: MapTile
        let texture: MTLTexture
        let cached: Bool
    }

    private let store: TextureStore
    private let display: DisplayLoop
    private let planning = DispatchQueue(label: "earth.atlas.plan",qos: .userInitiated)
    private let loader: MapLoader
    var loadFailed: ((GlobeLoadFailures.Source,GlobeLoadReason) -> Void)?
    private let fallback: MTLTexture
    private var atlas: MTLTexture?
    private var table: MTLBuffer
    private var lookup = [UInt32](repeating: 0,count: MapTile.tableLength)
    private var meta = [V4](repeating: .zero,count: MapPyramid.capacity+2)
    private var free = Array((0..<MapPyramid.capacity).reversed())
    private var resident = [MapTile:Page]()
    private var wanted = Set<MapTile>()
    private var order = [MapTile]()
    private var inflight = Set<MapTile>()
    private var ready = [Ready]()
    private var failures = [MapTile:Double]()
    private var generation = 0
    private var lastView: MapPyramid?
    private var lastPlan = 0.0
    private var lastUsed = 0.0
    private var planningNow = false
    private var changing = false
    private var dirty = false
    private var needsFetch = false
    private var coolDown = 0.0
    private var retry = Double.infinity
    private(set) var downloads = 0
    private(set) var diskHits = 0
    private(set) var uploaded = 0
    private(set) var errors = 0
    var count: Int { resident.count }
    var allocated: Int { (atlas?.allocatedSize ?? 0)+fallback.allocatedSize }
    var staging: Int { ready.reduce(0) { $0+$1.texture.allocatedSize } }
    var settled: Bool {
        !planningNow && !changing && !dirty && !needsFetch && inflight.isEmpty && ready.isEmpty
    }

    init(store: TextureStore, display: DisplayLoop) throws {
        self.store = store
        self.display = display
        loader = MapLoader(store: store)
        guard let stub = Self.makeAtlas(store.device,stub: true),
              let empty = store.device.makeBuffer(length: MapTile.tableLength*4) else {
            throw EarthError.gpu("Surface fallback")
        }
        fallback = stub
        table = empty
    }

    private static func makeAtlas(_ device: MTLDevice, stub: Bool) -> MTLTexture? {
        let side = stub ? 1 : MapTile.side
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
            width: side,height: side,mipmapped: !stub)
        desc.textureType = .type2DArray
        desc.arrayLength = stub ? 1 : MapPyramid.capacity
        desc.storageMode = .private
        desc.usage = .shaderRead
        let texture = device.makeTexture(descriptor: desc)
        texture?.label = stub ? "No network imagery" : "Mercator pages"
        return texture
    }

    func releaseForMemoryPressure() {
        reset()
        coolDown = CACurrentMediaTime()+20
    }

    private func reset() {
        generation += 1
        loader.cancel()
        planningNow = false
        lastView = nil
        ready.removeAll()
        inflight.removeAll()
        wanted.removeAll()
        order.removeAll()
        resident.removeAll()
        free = Array((0..<MapPyramid.capacity).reversed())
        lookup = [UInt32](repeating: 0,count: MapTile.tableLength)
        meta[0] = .zero
        atlas = nil
        changing = false
        dirty = false
        needsFetch = false
    }

    // The 2× terrain pass can already resolve most of its centre from
    // the local 12k mosaic. Avoid cycling a hundred detailed pages per
    // flight after this reduction. Keep the full planner on approach.
    static func weight(zoom: Float, distant: Float) -> Float {
        let native = ramp(3.5,6,zoom)
        return native + (ramp(6,8.5,zoom)-native)*distant
    }

    func update(_ view: MapPyramid, enabled: Bool, distant: Float, command: MTLCommandBuffer) {
        let now = CACurrentMediaTime()
        uploaded = 0
        guard enabled, now >= coolDown else {
            if lastView != nil { reset() }
            return
        }
        let weight = Self.weight(zoom: view.zoom,distant: distant)
        if weight <= 0 {
            if lastView != nil {
                if !wanted.isEmpty { setPlan([]) }
                if changing { expire(now); weights(now) }
                needsFetch = false
                if now-lastUsed > 7 { reset() }
            }
            meta[0].w = 0
            return
        }
        lastUsed = now
        if !planningNow && now-lastPlan > 0.1 &&
            (lastView.map { view.differs(from: $0) } != false || order.isEmpty) {
            lastPlan = now
            lastView = view
            planningNow = true
            let token = generation
            let allocate = atlas == nil
            planning.async { [weak self, display, store] in
                let tiles = view.plan()
                let map = allocate ? Self.makeAtlas(store.device,stub: false) : nil
                display.post {
                    guard let self, self.generation == token else { return }
                    self.planningNow = false
                    if allocate { self.atlas = map }
                    guard self.atlas != nil else { self.releaseForMemoryPressure(); return }
                    self.setPlan(tiles)
                }
            }
        }
        if now >= retry {
            failures = failures.filter { $0.value > now }
            retry = failures.values.min() ?? .infinity
            needsFetch = true
        }
        if needsFetch { fetch() }
        if changing { expire(now) }
        if !ready.isEmpty, let atlas { integrate(into: atlas,command: command,time: now) }
        if dirty {
            if let next = store.device.makeBuffer(bytes: lookup,length: lookup.count*4) {
                table = next
                dirty = false
            } else { releaseForMemoryPressure(); return }
        }
        if changing { weights(now) }
        meta[0].w = resident.isEmpty ? 0 : weight
    }

    private func setPlan(_ tiles: [MapTile]) {
        let now = CACurrentMediaTime()
        order = tiles
        wanted = Set(tiles)
        ready.removeAll { !wanted.contains($0.tile) }
        for (tile,page) in resident where page.retiring == wanted.contains(tile) {
            resident[tile] = Page(slot: page.slot, start: now, from: page.weight(now), retiring: !page.retiring)
            changing = true
        }
        needsFetch = true
    }

    private func fetch() {
        let token = generation
        needsFetch = false
        for tile in order {
            if inflight.count+ready.count >= MapLoader.parallelism { break }
            if resident[tile] != nil || inflight.contains(tile) || failures[tile] != nil ||
                ready.contains(where: { $0.tile == tile }) { continue }
            inflight.insert(tile)
            loader.load(tile) { [weak self, display] texture, cached, reason in
                display.post {
                    guard let self, self.generation == token else { return }
                    self.inflight.remove(tile)
                    self.needsFetch = true
                    guard let texture else {
                        if let reason { self.loadFailed?(tile.sentinel ? .eox : .gibs,reason) }
                        self.failures[tile] = CACurrentMediaTime()+90
                        self.retry = min(self.retry,self.failures[tile]!)
                        self.errors += 1
                        return
                    }
                    if self.wanted.contains(tile) {
                        self.ready.append(Ready(tile: tile,texture: texture,cached: cached))
                    }
                }
            }
        }
    }

    private func expire(_ now: Double) {
        for (tile,page) in resident where page.retiring && now-page.start >= 0.25 {
            lookup[tile.address] = 0
            resident.removeValue(forKey: tile)
            free.append(page.slot)
            dirty = true
        }
    }

    private func integrate(into atlas: MTLTexture, command: MTLCommandBuffer, time: Double) {
        guard !free.isEmpty, let blit = command.makeBlitCommandEncoder() else { return }
        blit.label = "tiles"
        while uploaded < 2, let slot = free.last,
              let i = ready.firstIndex(where: { lookup[$0.tile.address] == 0 }) {
            let item = ready.remove(at: i)
            // Order the recycle and copy after all earlier draws that used this
            // slot, before the first draw that references its new contents.
            blit.copy(from: item.texture,sourceSlice: 0,sourceLevel: 0,
                      to: atlas,destinationSlice: slot,destinationLevel: 0,
                      sliceCount: 1,levelCount: item.texture.mipmapLevelCount)
            free.removeLast()
            let tile = item.tile
            lookup[tile.address] = UInt32(slot+1)<<22 | tile.tag
            resident[tile] = Page(slot: slot,start: time,from: 0,retiring: false)
            if item.cached { diskHits += 1 } else { downloads += 1 }
            uploaded += 1
            dirty = true
            changing = true
            needsFetch = true
        }
        blit.endEncoding()
    }

    private func weights(_ now: Double) {
        changing = false
        meta[0] = V4(12,12,12,0)
        meta[1] = .zero
        for (tile,page) in resident {
            let weight = page.weight(now)
            if page.retiring || weight < 1 { changing = true }
            let index = tile.layer.rawValue
            meta[0][index] = min(meta[0][index],Float(tile.z))
            meta[1][index] = max(meta[1][index],Float(tile.z))
            func edge(_ x: Int, _ y: Int) -> UInt32 {
                let w = resident[tile.neighbor(x,y)]?.weight(now) ?? 0
                return UInt32(clamp(w)*255)
            }
            let edges = edge(-1,0) | edge(1,0)<<8 | edge(0,-1)<<16 | edge(0,1)<<24
            meta[2+page.slot] = V4(weight,Float(bitPattern: edges),0,0)
        }
    }

    func encode(_ encoder: MTLRenderCommandEncoder) {
        encoder.setFragmentTexture(atlas ?? fallback,index: 15)
        encoder.setFragmentBuffer(table,offset: 0,index: 3)
        encoder.setFragmentBytes(meta,length: meta.count*MemoryLayout<V4>.stride,index: 4)
    }
}
