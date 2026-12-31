import CoreText
import Foundation
import Metal

/// Four static labels in one small atlas. The worker uses the same variable
/// fonts as This week. The display thread only projects four rectangles.
final class DuelInk {
    struct Stamp {
        let words: DuelWords
        let widths: [Float]
        let texture: MTLTexture
    }
    private struct Quad {
        let rect, uv: V4
    }

    private let queue = DispatchQueue(label: "Duel lettering",qos: .userInitiated)
    private let device: MTLDevice
    private let assets: Assets
    private let display: DisplayLoop
    private var requested: DuelWords?
    private var stamps: [Stamp] = []

    init(device: MTLDevice, assets: Assets, display: DisplayLoop) {
        self.device = device
        self.assets = assets
        self.display = display
    }

    func prepare(_ words: DuelWords?) {
        requested = words
        guard let words else { return }
        if let i = stamps.firstIndex(where: { $0.words == words }) {
            if i != 0 { stamps.swapAt(i,0) }
            return
        }
        queue.async { [weak self,device,assets,display] in
            guard let next = Self.make(words,device: device,assets: assets) else { return }
            display.post {
                guard let self, self.requested == words else { return }
                // Keep the previous row until its fade-out has finished.
                self.stamps = [next]+self.stamps.prefix(1)
            }
        }
    }

    /// Use the same measured score and name rectangles used by the shader.
    func label(at point: V2, in labels: DuelLabelFrame) -> Int? {
        guard labels.alpha > 0, let stamp = stamps.first(where: { $0.words == labels.words }) else { return nil }
        return labels.city(at:point,widths:stamp.widths)
    }

    func encode(_ encoder: MTLRenderCommandEncoder, pipeline: MTLRenderPipelineState,
                labels: DuelLabelFrame, pixels: V2) {
        guard labels.alpha > 0, let stamp = stamps.first(where: { $0.words == labels.words }) else { return }
        let rects = labels.boxes(widths: stamp.widths)
        guard rects.count == 4 else { return }
        let pixel = pixels/labels.view.size
        let quads = rects.enumerated().map { i, rect -> Quad in
            let point = V2(rect.x,rect.y)*pixel
            let size = V2(rect.z,rect.w)*pixel
            let origin = point.rounded(.toNearestOrAwayFromZero)/pixels
            let extent = size/pixels
            let uv = V4(0,Float(i)*0.25,stamp.widths[i]/Self.width,0.25)
            return Quad(rect: V4(origin.x,origin.y,extent.x,extent.y),uv: uv)
        }
        var alpha = labels.alpha
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(quads,length: MemoryLayout<Quad>.stride*4,index: 1)
        encoder.setFragmentTexture(stamp.texture,index: 0)
        encoder.setFragmentBytes(&alpha,length: MemoryLayout<Float>.stride,index: 1)
        encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,instanceCount: 4)
    }

    private static let width: Float = 192
    private static func font(_ family: String, assets: Assets) -> CTFont {
        let url = assets.url("fonts/\(family).ttf") as CFURL
        guard let data = CGDataProvider(url: url), let font = CGFont(data) else {
            return CTFontCreateWithName("Helvetica-Bold" as CFString,12,nil)
        }
        let weight = [NSNumber(value: 0x77676874):NSNumber(value: 800)] // wght
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute:weight] as CFDictionary)
        return CTFontCreateWithGraphicsFont(font,12,nil,descriptor)
    }

    static func make(_ words: DuelWords, device: MTLDevice, assets: Assets) -> Stamp? {
        let scale = 3, w = Int(width)*scale, h = 26*4*scale
        let format = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil,width: w,height: h,bitsPerComponent: 8,bytesPerRow: 4*w,
                                  space: space,bitmapInfo: format),let bytes = ctx.data else { return nil }
        ctx.clear(CGRect(x: 0,y: 0,width: w,height: h))
        ctx.scaleBy(x: CGFloat(scale),y: CGFloat(scale))
        let nunito = font("Nunito",assets: assets), inter = font("Inter",assets: assets)
        let accent = CGColor(red: 59/255,green: 230/255,blue: 210/255,alpha: 1)
        let white = CGColor(gray: 1,alpha: 1)
        var widths: [Float] = []
        for (i,runs) in words.lines.enumerated() {
            let text = NSMutableAttributedString(string: "")
            for run in runs {
                text.append(NSAttributedString(string: run.text,attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String):run.numeric ? inter : nunito,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):run.mine ? accent : white
                ]))
            }
            let line = CTLineCreateWithAttributedString(text)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let length = CGFloat(CTLineGetTypographicBounds(line,&ascent,&descent,nil))
            let span = min(CGFloat(width),ceil(length)+20)
            let y = CGFloat(3-i)*26
            let bounds = CGRect(x: 0,y: y,width: span,height: 26)
            ctx.setFillColor(red: 15/255,green: 21/255,blue: 34/255,alpha: 230/255)
            ctx.addPath(CGPath(roundedRect: bounds,cornerWidth: 13,cornerHeight: 13,transform: nil))
            ctx.fillPath()
            ctx.saveGState()
            ctx.translateBy(x: span*0.5,y: y+13)
            ctx.scaleBy(x: min(1,(span-20)/max(1,length)),y: 1)
            ctx.textPosition = CGPoint(x: -length*0.5,y: (descent-ascent)*0.5)
            CTLineDraw(line,ctx)
            ctx.restoreGState()
            widths.append(Float(span))
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb,
                                                                  width: w,height: h,mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0,0,w,h),mipmapLevel: 0,withBytes: bytes,bytesPerRow: w*4)
        return Stamp(words: words,widths: widths,texture: texture)
    }
}
