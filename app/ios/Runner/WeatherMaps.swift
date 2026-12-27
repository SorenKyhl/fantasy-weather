import Metal

// Independently replaceable observations. Worker methods complete their uploads
// before publishing a texture to the main thread. Draws never wait for a feed.
struct WeatherMaps {
    let store: TextureStore
    let cloudKernel: MTLComputePipelineState

    init(store: TextureStore, library: MTLLibrary) throws {
        self.store = store
        guard let function = library.makeFunction(name: "cloudOptics") else { throw EarthError.gpu("clouds") }
        cloudKernel = try store.device.makeComputePipelineState(function: function)
    }

    func clouds(_ data: Data) throws -> MTLTexture {
        let pixels = try Pixels(data: data, format: .r8Unorm, expected: (4096,2048))
        let thermal = try store.upload(pixels, label: "NOAA longwave")
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
            width: pixels.width, height: pixels.height, mipmapped: true)
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        guard let cover = store.device.makeTexture(descriptor: desc),
              let cmd = store.queue.makeCommandBuffer(), let encoder = cmd.makeComputeCommandEncoder()
        else { throw EarthError.gpu("cloud opacity") }
        let baseline = Self.clearSky(pixels)
        cover.label = "Cloud optical thickness"
        encoder.setComputePipelineState(cloudKernel)
        encoder.setTexture(thermal, index: 0)
        encoder.setTexture(cover, index: 1)
        encoder.setBytes(baseline, length: baseline.count * MemoryLayout<Float>.stride, index: 0)
        encoder.dispatchThreadgroups(.init(width: pixels.width/8, height: pixels.height/8, depth: 1),
                                     threadsPerThreadgroup: .init(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        guard let blit = cmd.makeBlitCommandEncoder() else { throw EarthError.gpu("cloud mipmaps") }
        blit.generateMipmaps(for: cover)
        blit.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        if let error = cmd.error { throw error }
        return cover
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
