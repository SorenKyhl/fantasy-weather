// Equal centre crops of unmodified simulator frames, paired at each zoom.
// swift tool/zoom-plates.swift <media/globe/sharpness> <docs/captures>
import AppKit
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else { exit(2) }
let inputs = URL(fileURLWithPath:CommandLine.arguments[1])
let output = URL(fileURLWithPath:CommandLine.arguments[2])
let color = CGColorSpace(name: CGColorSpace.sRGB)!
let mint = NSColor(srgbRed:0.29,green:0.90,blue:0.82,alpha:1)
let gray = NSColor(srgbRed:0.74,green:0.80,blue:0.87,alpha:1)
let w: CGFloat = 1024, h: CGFloat = 1356
for (city,title) in [("sf","San Francisco  ·  Day"),("ny","New York  ·  Night")] {
    let ctx = CGContext(data: nil,width: Int(w),height: Int(h),bitsPerComponent: 8,
        bytesPerRow: 0,space: color,bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setFillColor(red:0.024,green:0.038,blue:0.063,alpha:1)
    ctx.fill(CGRect(x:0,y:0,width:w,height:h))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
    func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor) {
        let s = NSAttributedString(string:text,attributes:[
            .font:NSFont.systemFont(ofSize:size,weight:.semibold), .foregroundColor:color])
        s.draw(at:NSPoint(x:x,y:h-y-s.size().height))
    }
    label(title,28,22,42,.white)
    label("Bundled",28,94,29,gray)
    label("Streamed",520,94,29,mint)
    for (row,z) in ["6.35","30","100"].enumerated() {
        let y = CGFloat(142+row*372)
        label(z+"×",28,y,27,.white)
        for (column,side) in ["a","b"].enumerated() {
            let url = inputs.appendingPathComponent("\(city)-\(z)-\(side).jpg")
            let reader = CGImageSourceCreateWithURL(url as CFURL,nil)!
            let image = CGImageSourceCreateImageAtIndex(reader,0,nil)!
            let scale = CGFloat(image.width)/476
            let crop = CGRect(x:0,y:(CGFloat(image.height)-312*scale)/2,
                              width:CGFloat(image.width),height:312*scale)
            ctx.draw(image.cropping(to:crop.integral)!,
                     in:CGRect(x:CGFloat(28+492*column),y:h-y-352,width:476,height:312))
        }
    }
    label("EOxCloudless https://cloudless.eox.at by EOX IT Services GmbH",28,1255,22,gray)
    label("(Contains modified Copernicus Sentinel data 2016 & 2017)",28,1283,22,gray)
    label("Color and lighting adapted under CC BY 4.0 · https://creativecommons.org/licenses/by/4.0/",28,1313,20,gray)
    NSGraphicsContext.restoreGraphicsState()
    let path = output.appendingPathComponent("zoom-\(city).jpg")
    let file = CGImageDestinationCreateWithURL(path as CFURL,UTType.jpeg.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(file,ctx.makeImage()!,
                               [kCGImageDestinationLossyCompressionQuality:0.9] as CFDictionary)
    precondition(CGImageDestinationFinalize(file))
}
