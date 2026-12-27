// Layout only. Place cropped NASA images and untouched simulator pixels on
// the same sRGB canvas. Source crop positions use a top-left origin.
import AppKit
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: swift tool/reference-sheet.swift FRAME_FOLDER OUTPUT_FOLDER\n", stderr)
    exit(2)
}
let frames = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func image(_ path: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(path as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fatalError("Could not load \(path.lastPathComponent)") }
    return image
}

struct Pair {
    let file, title: String
    let target, render: CGImage
    var ratio: CGFloat { CGFloat(target.width)/CGFloat(target.height) }
    var code: String { String(file.prefix(2)) }

    init(_ name: String, _ title: String, y: CGFloat = 0.5, width: CGFloat = 1,
         targetWidth: CGFloat = 1) {
        self.file = name
        self.title = title
        let reference = image(URL(fileURLWithPath: "docs/reference/\(name).jpg"))
        let w = CGFloat(reference.width)
        let h = CGFloat(reference.height)
        target = reference.cropping(to: CGRect(x: w*(1-targetWidth)/2, y: 0,
                                               width: w*targetWidth, height: h).integral)!
        let view = image(frames.appendingPathComponent("\(name.prefix(2)).png"))
        let viewport = CGRect(x: 0, y: 0, width: view.width, height: view.height)
        let rw = viewport.width*width
        let rh = rw*CGFloat(target.height)/CGFloat(target.width)
        let rect = CGRect(x: (viewport.width-rw)/2, y: y*viewport.height-rh/2, width: rw, height: rh)
        precondition(viewport.contains(rect.integral))
        render = view.cropping(to: rect.integral)!
    }
}

let pairs = [
    Pair("01-blue-marble", "Blue Marble"),
    Pair("02-black-marble", "Black Marble"),
    Pair("03-iss-night", "City lights", y: 0.493, width: 0.52),
    Pair("04-iss-clouds", "Cloud tops", y: 0.427),
    Pair("05-iss-glint", "Ocean reflection", y: 0.545),
    Pair("06-iss-twilight", "Twilight", y: 0.435),
    Pair("07-iss-limb", "Orbital sunset", y: 0.402),
    Pair("08-epic", "DSCOVR EPIC", targetWidth: 0.5625),
]

let teal = NSColor(srgbRed: 0.32, green: 0.88, blue: 0.81, alpha: 1)
let muted = NSColor(srgbRed: 0.69, green: 0.75, blue: 0.83, alpha: 1)
struct Page {
    let context: CGContext
    let height: CGFloat

    init(_ w: CGFloat, _ h: CGFloat) {
        height = ceil(h)
        context = CGContext(data: nil, width: Int(ceil(w)), height: Int(height),
                            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.interpolationQuality = .high
        context.setFillColor(red: 0.028, green: 0.045, blue: 0.075, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: ceil(w), height: height))
    }

    func label(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .semibold),
                                                  .foregroundColor: color]
        let text = NSAttributedString(string: s, attributes: style)
        text.draw(at: NSPoint(x: x, y: height-y-text.size().height))
        NSGraphicsContext.restoreGraphicsState()
    }

    func draw(_ p: Pair, x: CGFloat, y: CGFloat, h: CGFloat, gap: CGFloat, font: CGFloat) {
        let w = h*p.ratio
        let right = x+w+gap
        label("\(p.code)   \(p.title)", x, y, font, .white)
        label("NASA", x, y+font*1.42, font*0.78, muted)
        label("iPhone simulator", right, y+font*1.42, font*0.78, teal)
        let bottom = height-y-font*2.75-h
        context.draw(p.target, in: CGRect(x: x, y: bottom, width: w, height: h).integral)
        context.draw(p.render, in: CGRect(x: right, y: bottom, width: w, height: h).integral)
    }

    func save(_ name: String) {
        let url = output.appendingPathComponent("\(name).jpg")
        let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(file, context.makeImage()!,
                                   [kCGImageDestinationLossyCompressionQuality: 0.89] as CFDictionary)
        precondition(CGImageDestinationFinalize(file))
    }
}

for pair in pairs {
    let w: CGFloat = 960, h = w/pair.ratio
    let plate = Page(w*2+104, h+205)
    plate.draw(pair, x: 40, y: 28, h: h, gap: 24, font: 50)
    plate.save(pair.file)
}

let total: CGFloat = 2720, outer: CGFloat = 54, gap: CGFloat = 16, gutter: CGFloat = 64
let heights = stride(from: 0, to: pairs.count, by: 2).map { index in
    floor((total-2*outer-gutter-2*gap)/(2*(pairs[index].ratio+pairs[index+1].ratio)))
}
let sheet = Page(total, 180+heights.reduce(0,+)+CGFloat(heights.count)*156)
sheet.label("Fantasy Snowfall", outer, 40, 68, .white)
sheet.label("Earth studies     /     NASA and the iOS simulator", 1480, 64, 42, muted)
var top: CGFloat = 176
for (row, h) in heights.enumerated() {
    let left = pairs[row*2]
    sheet.draw(left, x: outer, y: top, h: h, gap: gap, font: 39)
    sheet.draw(pairs[row*2+1], x: outer+2*h*left.ratio+gap+gutter, y: top, h: h, gap: gap, font: 39)
    top += 156+h
}
sheet.save("contact-sheet")
