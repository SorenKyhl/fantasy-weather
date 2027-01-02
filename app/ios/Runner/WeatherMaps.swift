import ImageIO
import Metal

// Independently replaceable observations. Worker methods complete their uploads
// before publishing a texture to the display loop. Draws never wait for a feed.
struct WeatherMaps {
    let store: TextureStore
    let cloudKernel: MTLComputePipelineState

    init(store: TextureStore, library: MTLLibrary) throws {
        self.store = store
        guard let function = library.makeFunction(name: "cloudOptics") else { throw EarthError.gpu("clouds") }
        cloudKernel = try store.device.makeComputePipelineState(function: function)
    }

    func clouds(_ data: Data, regional: Bool = false) throws -> MTLTexture {
        var pixels = try Pixels(data: data, format: .r8Unorm, expected: (4096,2048))
        if !regional { Self.repairDateLine(&pixels) }
        let thermal = try store.upload(pixels, label: "NOAA longwave")
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
            width: pixels.width, height: pixels.height, mipmapped: true)
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        guard let cover = store.device.makeTexture(descriptor: desc) else { throw EarthError.gpu("cloud opacity") }
        let baseline = Self.clearSky(pixels) + [regional ? Float(1) : Float(0)]
        let stage = regional ? "goes" : "clouds"
        cover.label = regional ? "GOES cloud detail" : "Cloud optical thickness"
        // A cold start can receive both 8 MP decks between the empty
        // roster and the real week. Keep only one bounded dispatch in
        // flight on the draw queue. Frames can run between bands. The
        // old cover stays visible until all bands AND mips have finished.
        for rows in Self.bands(height: pixels.height) {
            guard let cmd = RenderHealth.command(on: store.queue,stage: stage),
                  let encoder = cmd.makeComputeCommandEncoder() else { throw EarthError.gpu(stage) }
            var origin = UInt32(rows.lowerBound)
            encoder.label = stage
            encoder.setComputePipelineState(cloudKernel)
            encoder.setTexture(thermal, index: 0)
            encoder.setTexture(cover, index: 1)
            encoder.setBytes(baseline, length: baseline.count * MemoryLayout<Float>.stride, index: 0)
            encoder.setBytes(&origin,length: MemoryLayout<UInt32>.size,index: 1)
            encoder.dispatchThreadgroups(.init(width: pixels.width/8,height: rows.count/8,depth: 1),
                                         threadsPerThreadgroup: .init(width: 8,height: 8,depth: 1))
            encoder.endEncoding()
            if rows.upperBound == pixels.height {
                guard let blit = cmd.makeBlitCommandEncoder() else { throw EarthError.gpu("cloud mipmaps") }
                blit.label = "cloud_mips"
                blit.generateMipmaps(for: cover)
                blit.endEncoding()
            }
            try store.health.finish(cmd,stage: stage)
        }
        return cover
    }

    static func bands(height: Int) -> [Range<Int>] {
        precondition(height > 0 && height.isMultiple(of: 8))
        return stride(from: 0,to: height,by: 256).map { $0..<min($0+256,height) }
    }

    // The WMS bounds leave a white no-data column at each end of the world.
    // Bridge those two columns before building mips or computing local contrast.
    static func repairDateLine(_ pixels: inout Pixels) {
        for y in 0..<pixels.height {
            let a = y*pixels.width, b = a+pixels.width-1
            let l = Int(pixels.bytes[b-1]), r = Int(pixels.bytes[a+1])
            if pixels.bytes[b] >= 245 { pixels.bytes[b] = UInt8((2*l+r)/3) }
            if pixels.bytes[a] >= 245 { pixels.bytes[a] = UInt8((l+2*r)/3) }
        }
    }

    // Clear polar surfaces are colder (brighter in this product) than the tropics.
    // Estimate a warm background per latitude band instead of a global threshold.
    static func clearSky(_ pixels: Pixels) -> [Float] {
        let rows = 128
        let height = pixels.height / rows
        var bands = [Float](repeating: 0, count: rows)
        for i in 0..<rows {
            var counts = [Int](repeating: 0, count: 256)
            var valid = 0
            for y in stride(from: height*i, to: height*(i+1), by: 4) {
                for x in stride(from: 0, to: pixels.width, by: 16) {
                    let v = Int(pixels.bytes[y*pixels.width+x])
                    if v < 251 { counts[v] += 1; valid += 1 }
                }
            }
            var accumulated = 0
            for v in 0..<256 {
                accumulated += counts[v]
                if accumulated > valid / 10 { bands[i] = Float(v); break }
            }
        }
        return bands.indices.map { i in
            let l = bands[max(i-1,0)], r = bands[min(i+1,rows-1)]
            return (l + 2*bands[i] + r) / (4*255)
        }
    }
}

extension WeatherMaps {
    // Sampled in 5 dBZ steps from conus_bref_qcd's GetLegendGraphic.
    // Convert the WMS palette to one approximate intensity before filtering.
    static let reflectivity: [Int] = [
        0x918969,0xA4A16B,0xC2C39B,0xC1C5B4,0xA2A8B4,0x7B88AE,0x536AA3,
        0x5085B7,0x58C1B8,0x30D65B,0x0CAF11,0x0A730C,0x84A004,0xF4CA17,
        0xF4B217,0xD00808,0xA90808,0xF1B9FD,0xF174FD,0x8200E7,
    ]

    static func intensity(_ rgb: Int) -> UInt8 {
        var best = Int.max, index = 0
        for (i, c) in reflectivity.enumerated() {
            let r = (rgb >> 16) - (c >> 16)
            let g = ((rgb >> 8) & 255) - ((c >> 8) & 255)
            let b = (rgb & 255) - (c & 255)
            let error = r*r+g*g+b*b
            if error < best { best = error; index = i }
        }
        // Fade the very weak and potentially non-meteorological returns.
        return UInt8(clamp((Float(index)*5-27) / 47)*255)
    }

    // Server R8 is already the intensity used by the shader. A CGContext
    // colour conversion or another palette pass would change the data.
    static func readyRadar(_ data: Data) throws -> Pixels {
        let width = 2048, height = 1024
        guard data.starts(with: [137,80,78,71,13,10,26,10]),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let info = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              info[kCGImagePropertyPixelWidth] as? Int == width,
              info[kCGImagePropertyPixelHeight] as? Int == height,
              let image = CGImageSourceCreateImageAtIndex(source,0,nil),
              image.colorSpace?.model == .monochrome, image.alphaInfo == .none,
              image.bitsPerComponent == 8, image.bitsPerPixel == 8,
              image.bytesPerRow == width, let raw = image.dataProvider?.data,
              CFDataGetLength(raw) == width*height, let bytes = CFDataGetBytePtr(raw)
        else { throw EarthError.invalidImage }
        var gray = Pixels(grayWidth: width, height: height)
        gray.bytes.withUnsafeMutableBufferPointer { buffer in
            buffer.baseAddress!.update(from: bytes,count: buffer.count)
        }
        return gray
    }

    static func radarPixels(_ data: Data) throws -> Pixels {
        let image = try Pixels(data: data, format: .rgba8Unorm, expected: (2048,1024))
        var gray = Pixels(grayWidth: image.width, height: image.height)
        var palette = [Int: UInt8]()
        image.bytes.withUnsafeBufferPointer { p in
            // Index directly here and in lightning. Iterating a filtered
            // range for two million mostly empty pixels dominates Debug.
            var i = 0
            while i < image.width * image.height {
                if p[4*i+3] > 160 {
                    let key = Int(p[4*i]) << 16 | Int(p[4*i+1]) << 8 | Int(p[4*i+2])
                    if palette[key] == nil { palette[key] = Self.intensity(key) }
                    gray.bytes[i] = palette[key] ?? 0
                }
                i += 1
            }
        }
        return gray
    }

    func radar(_ data: Data, ready: Bool = false) throws -> MTLTexture {
        let pixels = try ready ? Self.readyRadar(data) : Self.radarPixels(data)
        return try store.upload(pixels, label: "MRMS reflectivity")
    }

    func wind(_ data: Data) throws -> MTLTexture {
        let width = 360, height = 181
        guard data.count == width*height*4 else { throw EarthError.invalidImage }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg16Snorm,
            width: width, height: height, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let grid = store.device.makeTexture(descriptor: desc)
        else { throw EarthError.gpu("wind") }
        grid.label = "GFS 10 m wind"
        data.withUnsafeBytes { source in
            grid.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                         withBytes: source.baseAddress!, bytesPerRow: width*4)
        }
        return grid
    }

    func lightning(_ data: Data) throws -> [V3] {
        let image = try Pixels(data: data, format: .rgba8Unorm, expected: (2048,1024))
        var active = [V3]()
        image.bytes.withUnsafeBufferPointer { p in
            var i = 0
            while i < image.width * image.height {
                if p[4*i+3] > 192 {
                    let lat = 0.5 - (Float(i/image.width)+0.5)/Float(image.height)
                    let lon = (Float(i%image.width)+0.5)/Float(image.width)-0.5
                    let direction = radial(latitude: .pi*lat, longitude: 2 * .pi*lon)
                    active.append(direction)
                    if p[4*i+1] < 180 { active.append(direction) }
                    if active.count >= 32768 { break }
                }
                i += 1
            }
        }
        return active
    }

    // Replay one short event at a time at a measured active cell. Its timing
    // is illustrative. A 15-minute density product cannot timestamp a bolt.
    static func flash(_ cells: [V3], seconds: Float) -> V4 {
        guard !cells.isEmpty else { return .zero }
        let interval: Float = 1.57
        let tick = Int(floor(max(0, seconds)/interval))
        let t = seconds - Float(tick)*interval
        guard t < 0.55 else { return .zero }
        let pulse = ramp(0,0.038,t)*exp(-t*8.0) + 0.43*exp(-pow((t-0.163)/0.037,2))
        var seed = UInt32(truncatingIfNeeded: tick) &+ 0x9e3779b9
        seed = (seed ^ (seed >> 16)) &* 0x21f0aaad
        seed = (seed ^ (seed >> 15)) &* 0x735a2d97
        let n = cells[Int(seed)%cells.count]
        return V4(n,pulse)
    }
}
