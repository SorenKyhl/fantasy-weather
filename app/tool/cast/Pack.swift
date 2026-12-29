// Build the cast from the same KTX 1 / ASTC writer as the planet.
// The outer LZFSE stream packs one GLB, albedo and linear normal/roughness.
import Foundation

@main enum Pack {
    static func main() throws {
        precondition(CommandLine.arguments.count == 3)
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        let destination = URL(fileURLWithPath: CommandLine.arguments[2])
        func read(_ name: String) throws -> Data {
            try Data(contentsOf: folder.appendingPathComponent(name))
        }
        let text = String(decoding: try read("size"),as: UTF8.self)
        let size = Int(text.trimmingCharacters(in: .whitespacesAndNewlines))!
        precondition((128...2048).contains(size))
        func encode(_ name: String, color: Bool) throws -> Data {
            try ASTCWriter(width: size,height: size,bytes: [UInt8](read(name))).ktx(name,sRGB: color)
        }
        let items = [try read("model.glb"),try encode("color.rgba",color: true),
                     try encode("surface.rgba",color: false)]
        var bundle = Data("CST1".utf8)
        for item in [size]+items.map(\.count) {
            withUnsafeBytes(of: UInt32(item).littleEndian) { bundle.append(contentsOf: $0) }
        }
        items.forEach { bundle.append($0) }
        let compressed = try (bundle as NSData).compressed(using: .lzfse) as Data
        try compressed.write(to: destination,options: .atomic)
        print("\(destination.lastPathComponent) · \(size)² · \(bundle.count) unpacked · \(compressed.count) bytes")
    }
}
