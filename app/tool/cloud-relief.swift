// Offline relief for the unresolved part of the IR cloud deck. The grid
// wraps on both axes. No observations or ground imagery enter this tile.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let size = 1024
typealias Point = SIMD2<Float>
func sample(_ x: Int, _ y: Int, _ grid: Int, _ seed: UInt32) -> Float {
    let index = UInt32((x & (grid-1)) + ((y & (grid-1)) << 16))
    var n = index &+ seed
    n = (n ^ (n >> 16)) &* 0x7feb352d
    n = (n ^ (n >> 15)) &* 0x846ca68b
    return Float((n ^ (n >> 16)) & 65535)/65535
}

func drift(_ p: Point, _ grid: Int, _ seed: UInt32) -> Float {
    let q = p * Float(grid)
    let i = Int(floor(q.x)), j = Int(floor(q.y))
    let t = q - Point(Float(i),Float(j))
    let w = t*t*(3-2*t)
    let a = sample(i,j,grid,seed)*(1-w.x) + sample(i+1,j,grid,seed)*w.x
    let b = sample(i,j+1,grid,seed)*(1-w.x) + sample(i+1,j+1,grid,seed)*w.x
    return a*(1-w.y) + b*w.y - 0.5
}

// Upper envelope of softly joined domes. The radii and heights vary
// independently so adjacent cells can disappear under a higher cloud.
func billows(_ p: Point, _ grid: Int, _ seed: UInt32) -> Float {
    let q = p*Float(grid)
    let i = Int(floor(q.x)), j = Int(floor(q.y))
    var top: Float = 0
    for y in (j-1)...(j+1) {
        for x in (i-1)...(i+1) {
            let dx = q.x-Float(x)-0.5 - 0.98*(sample(x,y,grid,seed)-0.5)
            let dy = q.y-Float(y)-0.5 - 0.98*(sample(x,y,grid,seed+1)-0.5)
            let curve = 1.3+2.3*sample(x,y,grid,seed+2)
            let h = 0.56+0.55*sample(x,y,grid,seed+3)-curve*(dx*dx+dy*dy)
            let join = max(0,1-abs(top-h)/0.16)
            top = max(top,h)+0.04*join*join
        }
    }
    return sqrt(top)
}

func height(_ p: Point) -> Float {
    // Group the smaller domes into banks. Soft layers and faster rising
    // columns share a boundary without the same curl at every frequency.
    var q = p
    for (k,strength) in [(8,Float(0.036)),(32,0.008),(128,0.0018),(256,0.00071)] {
        q += Point(drift(q,k,1701),drift(q,k,3087))*strength
    }
    let along = Point(q.x+q.y,q.y-q.x)
    let bank = drift(q,8,703) + 0.55*drift(along,8,143)
    let growth = min(1,max(0,0.48+1.6*bank))
    let sheet = 0.41*bank + 0.20*drift(along,16,819)
    let swell = 0.32*billows(q,8,94) + 0.24*billows(along,16,319)
    let heads = 0.29*billows(q,64,307) + 0.16*billows(along,128,509)
    let fringe = 0.105*drift(q,128,171) + 0.08*drift(along,256,298)
    return sheet + swell + (0.22+0.94*growth)*(heads-0.25+fringe)
}

var field = [Float](repeating: 0,count: size*size)
for y in 0..<size {
    for x in 0..<size {
        field[y*size+x] = height((Point(Float(x),Float(y))+0.5)/Float(size))
    }
}
let mean = Double(field.reduce(0.0) { $0+Double($1) }) / Double(field.count)
let deviation = sqrt(field.reduce(0.0) { $0 + pow(Double($1)-mean,2) }/Double(field.count))
let bytes = field.map { UInt8(clamping: Int((127.5+44*(Double($0)-mean)/deviation).rounded())) }
let data = Data(bytes)
let image = CGImage(width: size,height: size,bitsPerComponent: 8,bitsPerPixel: 8,
                    bytesPerRow: size,space: CGColorSpaceCreateDeviceGray(),bitmapInfo: [],
                    provider: CGDataProvider(data: data as CFData)!,decode: nil,
                    shouldInterpolate: false,intent: .defaultIntent)!
let file = URL(fileURLWithPath: "assets/earth/cloud-relief.jpg")
let dst = CGImageDestinationCreateWithURL(file as CFURL,UTType.jpeg.identifier as CFString,1,nil)!
CGImageDestinationAddImage(dst,image,[kCGImageDestinationLossyCompressionQuality: 0.90] as CFDictionary)
precondition(CGImageDestinationFinalize(dst))
print("Cloud microstructure",size,mean,deviation)
