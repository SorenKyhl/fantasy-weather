import Foundation
import CoreGraphics
import CoreText
import ImageIO
import Metal

/// Two readbacks per transition in a diagnostic launch. Copy the actual tone-mapped
/// Metal layer before presentation. Never read the Flutter view or screen.
final class QualityCapture {
    let label: String
    private let buffer: MTLBuffer
    private let width, height, stride: Int

    init?(_ label: String, source: MTLTexture, command: MTLCommandBuffer) {
        let width = source.width, height = source.height
        let stride = (width*4+255) & ~255
        guard source.pixelFormat == .bgra8Unorm_srgb, !source.isFramebufferOnly,
              let copy = source.device.makeBuffer(length: stride*height,options: .storageModeShared),
              let blit = command.makeBlitCommandEncoder() else { return nil }
        self.width = width
        self.height = height
        self.stride = stride
        self.label = label
        buffer = copy
        blit.copy(from: source,sourceSlice: 0,sourceLevel: 0,
                  sourceOrigin: MTLOrigin(x: 0,y: 0,z: 0),
                  sourceSize: MTLSize(width: width,height: height,depth: 1),
                  to: copy,destinationOffset: 0,destinationBytesPerRow: stride,
                  destinationBytesPerImage: stride*height)
        blit.endEncoding()
    }

    /// Lossless drawable pixels are available after the GPU completes.
    func image() -> CGImage? {
        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return CGContext(data: buffer.contents(),width: width,height: height,
                         bitsPerComponent: 8,bytesPerRow: stride,space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: layout)?.makeImage()
    }

    /// Only after the run has ended and the GPU has finished. Keep the
    /// original field of view by putting the attribution below the picture.
    func save(in directory: URL) -> String? {
        let footer = Int(ceil(Double(width)*0.12))
        let name = "globe-sky-\(label).jpg"
        let url = directory.appendingPathComponent(name)
        guard let frame = image(), let space = frame.colorSpace,
              let ctx = CGContext(data: nil,width: width,height: height+footer,
                                  bitsPerComponent: 8,bytesPerRow: 0,space: space,bitmapInfo: frame.bitmapInfo.rawValue),
              let file = CGImageDestinationCreateWithURL(url as CFURL,"public.jpeg" as CFString,1,nil)
        else { return nil }
        ctx.setFillColor(red: 0.02,green: 0.03,blue: 0.055,alpha: 1)
        ctx.fill(CGRect(x: 0,y: 0,width: width,height: footer))
        ctx.draw(frame,in: CGRect(x: 0,y: footer,width: width,height: height))
        let lines = [
            "EOxCloudless https://cloudless.eox.at by EOX IT Services GmbH",
            "(Contains modified Copernicus Sentinel data 2016 & 2017)",
            "Color and lighting adapted under CC BY 4.0 · https://creativecommons.org/licenses/by/4.0/"
        ]
        for (i,text) in lines.enumerated() {
            let font = CTFontCreateWithName("Helvetica" as CFString,CGFloat(width)*(i == 2 ? 0.021 : 0.024),nil)
            let string = NSAttributedString(string: text,attributes: [
                .init(kCTFontAttributeName as String): font,
                .init(kCTForegroundColorAttributeName as String): CGColor(gray: 0.87,alpha: 1)
            ])
            let line = CTLineCreateWithAttributedString(string)
            ctx.textPosition = CGPoint(x: CGFloat(width)*0.025,y: CGFloat(footer)*(0.71-CGFloat(i)*0.28))
            CTLineDraw(line,ctx)
        }
        guard let photo = ctx.makeImage() else { return nil }
        CGImageDestinationAddImage(file,photo,[kCGImageDestinationLossyCompressionQuality:0.96] as CFDictionary)
        return CGImageDestinationFinalize(file) ? name : nil
    }
}
