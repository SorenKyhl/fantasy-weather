import MetalKit

/// One compressed package per model. The disk worker releases the GLB
/// and both KTX containers once the private textures have been created.
struct CastAsset {
    let mesh: CastMesh
    let albedo, surface: MTLTexture

    init(device: MTLDevice, package: Data) throws {
        guard package.count <= 16*1024*1024 else { throw CastMesh.Failure.header }
        let data = try (package as NSData).decompressed(using: .lzfse) as Data
        guard data.count >= 20, data.count <= 32*1024*1024, data.prefix(4) == Data("CST1".utf8)
        else { throw CastMesh.Failure.header }
        func word(_ offset: Int) -> Int {
            data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: offset,as: UInt32.self)) }
        }
        let size = word(4)
        let parts = [word(8),word(12),word(16)]
        guard (128...2048).contains(size), size.nonzeroBitCount == 1,
              parts.reduce(20,+) == data.count, parts.allSatisfy({ $0 > 64 }) else {
            throw CastMesh.Failure.layout
        }
        var index = 20
        func next(_ count: Int) -> Data {
            defer { index += count }
            return data.subdata(in: index..<(index+count))
        }
        mesh = try CastMesh(glb: next(parts[0]))
        let loader = MTKTextureLoader(device: device)
        func read(_ count: Int, _ format: MTLPixelFormat) throws -> MTLTexture {
            let texture = try loader.newTexture(data: next(count),options: [
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue),
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
            ])
            guard texture.pixelFormat == format, texture.textureType == .type2D,
                  texture.width == size, texture.height == size,
                  texture.mipmapLevelCount == size.trailingZeroBitCount+1 else {
                throw CastMesh.Failure.resources
            }
            return texture
        }
        albedo = try read(parts[1],.astc_4x4_srgb)
        surface = try read(parts[2],.astc_4x4_ldr)
    }
}
