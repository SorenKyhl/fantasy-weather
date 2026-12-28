// macOS offline asset compiler. Write a complete KTX 1 mip chain so
// Metal can sample it without expanding the ASTC blocks to RGBA.
import AppleTextureEncoder
import Foundation

extension Raster {
    func writeSurface(_ name: String, sRGB: Bool) throws {
        precondition(!mono && width == 4096 && height == 2048)
        guard let encoder = at_encoder_create(at_texel_format_rgba8_unorm, at_alpha_opaque,
                                              at_block_format_astc_4x4_ldr, at_alpha_opaque, nil) else {
            fatalError("Cannot initialize the ASTC encoder")
        }
        let flags = sRGB ? at_flags_default : at_flags_weight_channels_equally
        let filter = BoxFilter(sRGB: sRGB)
        let levels = width.trailingZeroBitCount + 1

        // Little endian, compressed, one face and no array or metadata.
        // GL_COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR or its linear RGBA variant.
        let format = sRGB ? 0x93d0 : 0x93b0
        var data = Data([0xab,0x4b,0x54,0x58,0x20,0x31,0x31,0xbb,0x0d,0x0a,0x1a,0x0a])
        func appendWord(_ value: Int) {
            withUnsafeBytes(of: UInt32(value).littleEndian) { data.append(contentsOf: $0) }
        }
        for x in [0x04030201, 0, 1, 0, format, 0x1908, width, height, 0, 0, 1, levels, 0] {
            appendWord(x)
        }

        var pixels = bytes
        for level in 0..<levels {
            let w = width >> level, h = max(1, height >> level)
            // Even the 2×1 and 1×1 levels occupy one 16-byte block.
            let row = ((w+3)/4)*16
            let count = row * ((h+3)/4)
            let blocks = UnsafeMutableRawPointer.allocate(byteCount: count, alignment: 16)
            defer { blocks.deallocate() }
            var target = at_block_buffer_t(blocks: blocks, rowBytes: row, sliceBytes: count)
            let size = at_size_t(x: UInt32(w), y: UInt32(h), z: 1)
            let error = pixels.withUnsafeMutableBytes { ptr -> Float in
                var region = at_texel_region_t(texels: ptr.baseAddress!, validSize: size,
                                               rowBytes: w*4, sliceBytes: w*h*4)
                return at_encoder_compress_texels(encoder, &region, &target, 0x1p-15, flags)
            }
            if error < 0 { fatalError("ASTC error \(error) on \(name) at mip \(level)") }
            appendWord(count)
            data.append(blocks.assumingMemoryBound(to: UInt8.self), count: count)
            if w > 1 { pixels = filter.reduce(pixels, w, h) }
        }
        // Ocean and flat terrain contain many identical runs. Only this
        // outer lossless layer comes off on the asset worker at startup.
        let blob = try (data as NSData).compressed(using: .lzfse)
        let file = output.appendingPathComponent("earth/\(name).ktx.lzfse")
        try (blob as Data).write(to: file, options: .atomic)
        print("Packed \(name), \(levels) mips, \(blob.length) bytes")
    }
}

// Average albedo in linear light. Relief (R/G) and sea coverage (B)
// already store linear quantities. Never filter the lossy blocks.
private struct BoxFilter {
    let linear: [Float]
    let quantize: [UInt8]

    init(sRGB: Bool) {
        linear = (0...255).map { byte in
            let u = Float(byte)/255
            if !sRGB { return u }
            return u <= 0.04045 ? u/12.92 : pow((u+0.055)/1.055, 2.4)
        }
        quantize = (0...65535).map { index in
            let u = Float(index)/65535
            let v = !sRGB ? u : u <= 0.0031308 ? 12.92*u : 1.055*pow(u,1/2.4)-0.055
            return UInt8(clamping: Int((255*v).rounded()))
        }
    }

    func reduce(_ pixels: [UInt8], _ w: Int, _ h: Int) -> [UInt8] {
        let width = w/2, height = max(1,h/2)
        var mip = [UInt8](repeating: 255, count: width*height*4)
        for y in 0..<height {
            for x in 0..<width {
                let i = 4*(y*2*w+2*x)
                let j = i + (h > 1 ? 4*w : 0)
                for c in 0..<3 {
                    let a = linear[Int(pixels[i+c])] + linear[Int(pixels[i+4+c])]
                    let b = linear[Int(pixels[j+c])] + linear[Int(pixels[j+4+c])]
                    let index = Int(((a+b)*(65535/4)).rounded())
                    mip[(y*width+x)*4+c] = quantize[index]
                }
            }
        }
        return mip
    }
}
