// Run with tool/build-textures.sh. This is an offline, macOS-only asset compiler.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let input = root.appendingPathComponent(".cache/sources")
let output = root.appendingPathComponent("assets")
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let gray = CGColorSpaceCreateDeviceGray()

struct Raster {
    let width: Int
    let height: Int
    let mono: Bool
    var bytes: [UInt8]

    init(_ width: Int, mono: Bool = false) {
        self.width = width
        self.height = width / 2
        self.mono = mono
        bytes = .init(repeating: 0, count: width * height * (mono ? 1 : 4))
    }

    init(_ name: String, width: Int, mono: Bool = false) {
        self.init(width, mono: mono)
        let src = CGImageSourceCreateWithURL(input.appendingPathComponent(name) as CFURL, nil)!
        let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: width,
        ] as CFDictionary)!
        let h = height
        bytes.withUnsafeMutableBytes { ptr in
            let ctx = CGContext(data: ptr.baseAddress, width: width, height: h, bitsPerComponent: 8,
                                bytesPerRow: width * (mono ? 1 : 4), space: mono ? gray : rgb,
                                bitmapInfo: mono ? 0 : CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: h))
        }
    }

    func write(_ name: String, quality: Double) {
        jpeg(bytes, name, width, height, quality, mono)
    }
}

func jpeg(_ bytes: [UInt8], _ file: String, _ w: Int, _ h: Int, _ quality: Double, _ mono: Bool) {
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    let bitmap = CGBitmapInfo(rawValue: mono ? 0 : CGImageAlphaInfo.noneSkipLast.rawValue)
    let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: mono ? 8 : 32,
                        bytesPerRow: w * (mono ? 1 : 4), space: mono ? gray : rgb, bitmapInfo: bitmap,
                        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    let dst = CGImageDestinationCreateWithURL(output.appendingPathComponent(file) as CFURL,
                                              UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dst, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    precondition(CGImageDestinationFinalize(dst))
}

func clip(_ a: Float) -> Float { max(0, min(1, a)) }
func pack(_ x: Float) -> UInt8 { UInt8(clip(x) * 255 + 0.5) }

func baseMaps() throws {
    let width = 4096
    let color = Raster("day.jpg", width: width)
    let height = Raster("elevation.jpg", width: width, mono: true)
    let depth = Raster("depth.jpg", width: width, mono: true)
    var normals = Raster(width)
    let h = height.bytes
    for y in 0..<height.height {
        let eastScale = 1 / max(0.40, sin((Float(y) + 0.5) * .pi / Float(height.height)))
        for x in 0..<width {
            let i = y * width + x
            let dx = Float(Int(h[y*width+(x+1)%width]) - Int(h[y*width+(x+width-1)%width]))
            let dy = Float(Int(h[min(height.height-1, y+1)*width+x]) - Int(h[max(0,y-1)*width+x]))
            // Tangent axes point east and north. Relief is exaggerated at this map scale.
            let nx = -dx * eastScale * 0.024, ny = dy * 0.024
            let scale = 0.5 / sqrt(1 + nx*nx + ny*ny)
            let r = Float(color.bytes[4*i]), g = Float(color.bytes[4*i+1]), b = Float(color.bytes[4*i+2])
            let chroma = clip((b - max(r,g) + 3) / 15)
            let shelf = clip((254 - Float(depth.bytes[i])) / 15)
            let ocean = max(chroma, shelf) * clip((24 - Float(h[i])) / 16)
            normals.bytes[4*i] = pack(0.5 + nx * scale)
            normals.bytes[4*i+1] = pack(0.5 + ny * scale)
            normals.bytes[4*i+2] = pack(ocean)
        }
    }
    try color.writeSurface("day", sRGB: true)
    try normals.writeSurface("relief", sRGB: false)
    depth.write("earth/depth.jpg", quality: 0.74)
    Raster("night.jpg", width: 6144, mono: true).write("earth/night.jpg", quality: 0.91)
}

// Counter the low-pass filter of the downsample and JPEG on land. A small
// luminance residual leaves hue intact. Clamp high-contrast snow and coast
// transitions. Read the shared raster so both skirts agree before encoding.
func recoverTerrain(_ map: Raster) -> [UInt8] {
    let pixels = map.bytes, width = map.width
    var result = pixels
    func luma(_ p: Int) -> Int {
        (54*Int(pixels[p]) + 183*Int(pixels[p+1]) + 19*Int(pixels[p+2])) >> 8
    }
    for y in 1..<(map.height-1) {
        for x in 0..<width {
            let k = (y*width+x)*4, center = luma(k)
            guard center > 16 else { continue }
            let left = x == 0 ? k + (width-1)*4 : k-4
            let right = x == width-1 ? k - (width-1)*4 : k+4
            let row = 4*width
            let axis = luma(left) + luma(right) + luma(k-row) + luma(k+row)
            let diagonal = luma(left-row) + luma(right-row) + luma(left+row) + luma(right+row)
            let diff = Float(12*center - 2*axis - diagonal)/12
            let boost = max(-10, min(10, Int((diff * 0.6 * clip((48-abs(diff))/30)).rounded())))
            for c in 0...2 { result[k+c] = UInt8(clamping: Int(pixels[k+c])+boost) }
        }
    }
    return result
}

// A mip-safe skirt also gives each tile valid samples across the date line.
// Skip empty ocean. The resident map already contains exactly that color.
func tiles() throws {
    let size = 1024, skirt = 8, edge = size + 2 * skirt
    let map = Raster("day.jpg", width: size * 12)
    let terrain = recoverTerrain(map)
    let lights = Raster("night.jpg", width: size * 12, mono: true)
    var radiance = [UInt8](repeating: 0, count: edge * edge)
    var tile = [UInt8](repeating: 0, count: edge * edge * 4)
    var ids = [Int]()
    for j in 0..<6 {
        for i in 0..<12 {
            var detail = 0
            for y in 0..<edge {
                let row = max(0, min(map.height-1, j*size+y-skirt)) * map.width
                for x in 0..<edge {
                    let offset = 4*(row + (i*size+x-skirt + map.width)%map.width)
                    let k = 4*(y*edge+x)
                    radiance[k/4] = lights.bytes[offset/4]
                    for channel in 0...2 { tile[k+channel] = terrain[offset+channel] }
                    if map.bytes[offset] > 8 || map.bytes[offset+1] > 12 { detail += 1 }
                }
            }
            if detail < 900 { continue }
            let id = j*12+i
            ids.append(id)
            autoreleasepool {
                jpeg(tile, "tiles/\(id).jpg", edge, edge, 0.795, false)
                jpeg(radiance, "tiles/n\(id).jpg", edge, edge, 0.77, true)
            }
        }
    }
    // A missing ocean pair is normal. Keep it distinct from a
    // damaged or missing asset at a location we intended to ship.
    let coverage = output.appendingPathComponent("tiles/coverage.json")
    try JSONEncoder().encode(ids).write(to:coverage,options:.atomic)
    print("Packed \(ids.count) local tiles")
}

// Tileable weather-scale detail for cloud breaks and wind roughness on water.
// Only local contrast is modulated. The position of weather comes from NOAA.
func detailMap() {
    let size = 1024
    func hash(_ x: Int, _ y: Int, _ mask: Int) -> Float {
        var n = UInt32(truncatingIfNeeded: (x & mask) + (y & mask)*65536)
        n = (n ^ (n >> 16)) &* 0x7feb352d
        n = (n ^ (n >> 15)) &* 0x846ca68b
        return Float((n ^ (n >> 16)) & 65535)/32767.5 - 1
    }
    func noise(_ px: Float, _ py: Float, _ grid: Int) -> Float {
        let x = px*Float(grid), y = py*Float(grid)
        let i = Int(floor(x)), j = Int(floor(y))
        let u = x-Float(i), v = y-Float(j)
        let a = u*u*(3-2*u), b = v*v*(3-2*v)
        let l = (1-a)*hash(i,j,grid-1)+a*hash(i+1,j,grid-1)
        let r = (1-a)*hash(i,j+1,grid-1)+a*hash(i+1,j+1,grid-1)
        return l*(1-b)+r*b
    }
    // Closest of nine neighboring cells on a wrapping grid. A rounded
    // top and a steep base give the edges an optical thickness gradient.
    func cells(_ u: Float, _ v: Float, _ scale: Int) -> Float {
        let x = u*Float(scale), y = v*Float(scale)
        let i = Int(floor(x)), j = Int(floor(y))
        var nearest: Float = 2
        for b in j-1...j+1 {
            for a in i-1...i+1 {
                let dx = x-Float(a)-0.5-0.46*hash(a,b,scale-1)
                let dy = y-Float(b)-0.5-0.46*hash(b+15,a+5,scale-1)
                nearest = min(nearest, dx*dx+dy*dy)
            }
        }
        return sqrt(clip(1-2.35*nearest))
    }
    var bytes = [UInt8](repeating: 0, count: size*size)
    for y in 0..<size {
        for x in 0..<size {
            let u = Float(x)/Float(size), v = Float(y)/Float(size)
            // Integer transforms close cleanly on each side of the tile.
            // Vary the flow direction before adding the smaller billows.
            let a = u + 0.032*noise(u+v,v-u,8) + 0.004*noise(u+2*v,2*u-v,32)
            let b = v + 0.038*noise(v,u,8) + 0.004*noise(2*u+v,u-2*v,32)
            let i = a + 0.007*noise(a+2*b,2*a-b,16) + 0.0016*noise(u-v,u+v,128)
            let j = b + 0.008*noise(b,a,32) + 0.0016*noise(u+2*v,2*u-v,128)
            let billow = 0.21*cells(i,j,16)+0.29*cells(i,j,64)+0.23*cells(i,j,128)
            let sheets = 0.17*noise(a,2*b,32) + 0.15*noise(i+j,i-j,128) + 0.081*noise(i,j,512)
            bytes[y*size+x] = pack(billow+sheets+0.016+0.12*noise(u-v,u+v,16))
        }
    }
    jpeg(bytes, "earth/variation.jpg", size, size, 0.89, true)
}

extension Raster {
    func writeSurface(_ name: String, sRGB: Bool) throws {
        precondition(!mono && width == 4096 && height == 2048)
        let data = try ASTCWriter(width: width,height: height,bytes: bytes).ktx(name,sRGB: sRGB)
        let levels = width.trailingZeroBitCount + 1
        // Ocean and flat terrain contain many identical runs. Only this
        // outer lossless layer comes off on the asset worker at startup.
        let blob = try (data as NSData).compressed(using: .lzfse)
        let file = output.appendingPathComponent("earth/\(name).ktx.lzfse")
        try (blob as Data).write(to: file, options: .atomic)
        print("Packed \(name), \(levels) mips, \(blob.length) bytes")
    }
}

@main enum PackTextures {
    static func main() throws {
        try autoreleasepool { try baseMaps() }
        try autoreleasepool { try tiles() }
        detailMap()
    }
}
