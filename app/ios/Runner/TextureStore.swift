import Foundation
import ImageIO
import MetalKit

enum EarthError: Error {
    case missing(String)
    case invalidImage
    case gpu(String)
}

struct Assets {
    let root: URL

    func url(_ name: String) -> URL { root.appendingPathComponent(name) }

    func load(_ name: String) throws -> Data {
        guard let data = try? Data(contentsOf: url(name)) else { throw EarthError.missing(name) }
        return data
    }
}

// Decode in a known orientation and pixel format. Never pass elevation or
// night radiance through the sRGB transfer function.
struct Pixels {
    let width, height: Int
    let format: MTLPixelFormat
    let rowBytes: Int
    var bytes: [UInt8]

    init(grayWidth: Int, height: Int) {
        self.width = grayWidth
        self.height = height
        self.rowBytes = grayWidth
        self.format = .r8Unorm
        bytes = .init(repeating: 0, count: grayWidth*height)
    }

    init(data: Data, format: MTLPixelFormat, expected: (Int, Int)? = nil) throws {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = metadata[kCGImagePropertyPixelWidth] as? Int,
              let h = metadata[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 8192, h <= 4096,
              expected == nil || (expected!.0 == w && expected!.1 == h),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil)
        else { throw EarthError.invalidImage }
        let mono = format == .r8Unorm
        let space = mono ? CGColorSpaceCreateDeviceGray() : CGColorSpace(name: CGColorSpace.sRGB)!
        let stride = w * (mono ? 1 : 4)
        self.width = w
        self.height = h
        self.rowBytes = stride
        self.format = format
        var raw = [UInt8](repeating: 0, count: h*stride)
        try raw.withUnsafeMutableBytes { buffer in
            guard let canvas = CGContext(data: buffer.baseAddress, width: w, height: h,
                                         bitsPerComponent: 8, bytesPerRow: stride, space: space,
                                         bitmapInfo: mono ? 0 : CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw EarthError.invalidImage }
            canvas.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        self.bytes = raw
    }
}

/// Load the fixed surface alongside pipeline creation and the sample
/// weather maps. One worker bounds the extra decoding memory. No image
/// becomes visible until every texture, including its mips, is ready.
final class SurfaceLoad {
    typealias Maps = (day: MTLTexture, relief: MTLTexture, depth: MTLTexture,
                      night: MTLTexture, variation: MTLTexture, cloudRelief: MTLTexture)
    private let group = DispatchGroup()
    private var result: Result<Maps,Error>?

    init(_ store: TextureStore) {
        DispatchQueue.global(qos: .userInteractive).async(group: group) { [self] in
            result = Result {
                try (store.astc("day",format: .astc_4x4_srgb),
                     store.astc("relief",format: .astc_4x4_ldr),
                     store.load("depth",.r8Unorm),
                     store.load("night",.r8Unorm),
                     store.load("variation",.r8Unorm),
                     store.load("cloud-relief",.r8Unorm))
            }
        }
    }

    // Only the renderer initializer joins this worker, never UIKit or a
    // running display clock. The group publishes the worker's single write.
    func finish() throws -> Maps {
        guard group.wait(timeout: .now()+5) == .success else {
            throw RenderFault("no_frame","texture_upload")
        }
        guard let result else { throw EarthError.gpu("surface textures") }
        return try result.get()
    }
}

struct TextureStore {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let assets: Assets
    var health = RenderHealth()

    // Load a complete KTX mip chain on the asset worker. Keeping the
    // original blocks in private memory avoids a full RGBA allocation.
    func astc(_ name: String, format: MTLPixelFormat) throws -> MTLTexture {
        try autoreleasepool {
            let file = try assets.load("earth/\(name).ktx.lzfse")
            let data = try (file as NSData).decompressed(using: .lzfse)
            let loader = MTKTextureLoader(device: device)
            let map = try loader.newTexture(data: data as Data, options: [
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue),
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
            ])
            guard map.pixelFormat == format, map.width == 4096, map.height == 2048,
                  map.mipmapLevelCount == 13, map.textureType == .type2D else {
                throw EarthError.invalidImage
            }
            map.label = name
            return map
        }
    }

    func load(_ name: String, _ format: MTLPixelFormat) throws -> MTLTexture {
        try autoreleasepool {
            let pixels = try Pixels(data: assets.load("earth/\(name).jpg"), format: format)
            return try upload(pixels, label: name)
        }
    }

    // All decoding, GPU blits and waits are on asset workers, never the draw thread.
    func upload(_ pixels: Pixels, label: String) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: pixels.format,
            width: pixels.width, height: pixels.height, mipmapped: true)
        desc.usage = .shaderRead
        desc.storageMode = .private
        guard let map = device.makeTexture(descriptor: desc),
              let cmd = RenderHealth.command(on: queue,stage: "texture_upload"), let blit = cmd.makeBlitCommandEncoder(),
              let staging = device.makeBuffer(bytes: pixels.bytes, length: pixels.bytes.count)
        else { throw EarthError.gpu(label) }
        map.label = label
        blit.label = "texture_upload"
        blit.copy(from: staging, sourceOffset: 0, sourceBytesPerRow: pixels.rowBytes,
                  sourceBytesPerImage: pixels.bytes.count,
                  sourceSize: .init(width: pixels.width, height: pixels.height, depth: 1),
                  to: map, destinationSlice: 0, destinationLevel: 0, destinationOrigin: .init())
        blit.generateMipmaps(for: map)
        blit.endEncoding()
        try health.finish(cmd,stage: "texture_upload")
        return map
    }
}
