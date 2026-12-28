import Foundation
import Metal

/// Decode small fixed-size images away from both UIKit and the display loop.
/// All atlas slices share a linear RGBA8 format. Only RGB photography is
/// converted from the display transfer function, when the shader samples it.
enum MapPixels {
    static func decode(_ data: Data, tile: MapTile) throws -> Pixels {
        let size = MapTile.side
        var image = try Pixels(data: data, format: .rgba8Unorm, expected: (size,size))
        if tile.layer == .terrain {
            // Over open ocean GIBS returns an all-transparent tile with an
            // empty palette. It is a valid, cacheable absence of elevation.
            if image.bytes.allSatisfy({ $0 == 0 }) { return image }
            let index = try elevationIndex(data, rgba: image.bytes)
            normals(index, metres: tile.metres, into: &image.bytes)
        }
        return image
    }

    // NASA GIBS ASTER_GDEM_Color_Index v1.3. Use the centre of each height
    // bin. Index zero is no elevation (water or no data), not a cliff.
    static func height(_ value: UInt8) -> Float {
        let i = Int(value)
        switch i {
        case 0: return 0
        case 1...50: return Float(5*i-2)
        case 51...100: return Float(250+10*(i-50))-4.5
        case 101...180: return Float(750+25*(i-100)-12)
        case 181...225: return Float(2750+50*(i-180))-24.5
        case 226...249: return Float(5000+100*(i-225))-49.5
        default: return Float(7400+200*(i-249))-99.5
        }
    }

    // The PNG carries its own 256-entry palette. ImageIO expands tRNS when
    // decoding, so recover the exact indices from the file's RGB triples.
    static func elevationIndex(_ data: Data, rgba: [UInt8]) throws -> [UInt8] {
        let bytes = [UInt8](data.prefix(4096))
        guard bytes.count >= 33, bytes[25] == 3 else { throw EarthError.invalidImage }
        func rgb(_ data: [UInt8], _ i: Int) -> Int {
            Int(data[i]) << 16 | Int(data[i+1]) << 8 | Int(data[i+2])
        }
        var offset = 8
        while offset+12 <= bytes.count {
            let length = Int(bytes[offset]) << 24 | rgb(bytes,offset+1)
            guard offset+length+12 <= bytes.count else { break }
            if bytes[(offset+4)..<(offset+8)].elementsEqual("PLTE".utf8) {
                let start = offset+8
                guard length == 768, rgb(bytes,start) == 0x0044ca,
                      rgb(bytes,start+3) == 0x007527, rgb(bytes,start+765) == 0xffffff
                else { throw EarthError.invalidImage }
                var palette = [Int:UInt8](minimumCapacity: 256)
                for i in 0..<256 { palette[rgb(bytes,start+3*i)] = UInt8(i) }
                var result = [UInt8](repeating: 0, count: rgba.count/4)
                for i in result.indices where rgba[i*4+3] == 255 {
                    guard let index = palette[rgb(rgba,i*4)] else { throw EarthError.invalidImage }
                    result[i] = index
                }
                return result
            }
            offset += 12+length
        }
        throw EarthError.invalidImage
    }

    static func normals(_ indices: [UInt8], metres: Float, into bytes: inout [UInt8]) {
        let n = MapTile.side
        let heights = indices.map(height)
        let gain = 1/(8*metres)
        func encode(_ x: Float) -> UInt8 {
            UInt8(clamping: Int((128+127*x).rounded()))
        }
        for y in 0..<n {
            let up = max(0,y-1)*n, row = y*n, down = min(n-1,y+1)*n
            for x in 0..<n {
                let i = row+x
                let left = max(0,x-1), right = min(n-1,x+1)
                // Sobel differences smooth the discrete height bins. East and
                // north are tangent directions. Image rows increase south.
                let nw = heights[up+left], ne = heights[up+right]
                let sw = heights[down+left], se = heights[down+right]
                let east = nw+sw-ne-se+2*(heights[row+left]-heights[row+right])
                let north = sw+se-nw-ne+2*(heights[down+x]-heights[up+x])
                bytes[4*i] = encode(gain*east)
                bytes[4*i+1] = encode(gain*north)
                bytes[4*i+2] = indices[i] == 0 ? 255 : 0
                bytes[4*i+3] = 255
            }
        }
    }
}
