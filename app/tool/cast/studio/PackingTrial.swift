// Local proposal only. Keep both alternative formats in memory. Write the
// recovered originals and a separate compatibility trial under app/.cache.
import Foundation
import simd

@main enum PackingTrial {
    struct Span: Equatable {
        var start, count: Int
        func indices(_ stride: Int) -> Range<Int> { start..<(start+stride*count) }
    }
    struct Layout {
        let verts, elements: Span
        let hands: Set<UInt8>
        init(_ data: Data) throws {
            precondition(data.prefix(4)==Data("CST1".utf8) && data.count<=32<<20 && data.count>48)
            precondition(data[20..<24]==Data("glTF".utf8))
            let size = word(data,32), binary = 48+size
            let end = 20+word(data,8)
            precondition(binary<end && end<data.count && data.count==end+word(data,12)+word(data,16))
            let json = try JSONSerialization.jsonObject(with:data[40..<(binary-8)]) as! [String:Any]
            let views = json["bufferViews"] as! [[String:Any]]
            let access = json["accessors"] as! [[String:Any]]
            let mesh = (json["meshes"] as! [[String:Any]])[0]
            let part = (mesh["primitives"] as! [[String:Any]])[0]
            let attrs = part["attributes"] as! [String:Int]
            let nodes = json["nodes"] as! [[String:Any]]
            let ids = (json["skins"] as! [[String:Any]])[0]["joints"] as! [Int]
            hands = Set(ids.enumerated().compactMap { joint,id in
                let name = nodes[id]["name"] as? String
                return name=="mitt0" || name=="mitt1" ? UInt8(joint) : nil
            })
            func span(_ i: Int, _ width: Int) -> Span {
                let a = access[i]
                let v = views[a["bufferView"] as! Int]
                let s = Span(start:binary+(v["byteOffset"] as? Int ?? 0),count:a["count"] as! Int)
                precondition((a["byteOffset"] as? Int ?? 0)==0 && (v["byteStride"] as? Int ?? width)==width)
                precondition(s.count>0 && s.start>=binary && s.indices(width).upperBound<=end)
                precondition(v["byteLength"] as! Int==s.count*width)
                return s
            }
            verts = span(attrs["POSITION"]!,48)
            elements = span(part["indices"] as! Int,2)
            precondition(verts.count<=65535 && elements.count<=90000 && elements.count%3==0)
            precondition(!verts.indices(48).overlaps(elements.indices(2)))
        }
    }
    static func word(_ data: Data, _ i: Int) -> Int {
        data.withUnsafeBytes { Int(UInt32(littleEndian:$0.loadUnaligned(fromByteOffset:i,as:UInt32.self))) }
    }
    static func expand(_ data: Data) throws -> Data {
        try (data as NSData).decompressed(using:.lzfse) as Data
    }
    static func pack(_ data: Data) throws -> Data {
        try (data as NSData).compressed(using:.lzfse) as Data
    }

    // Model the additional header too. It sits inside the LZFSE stream.
    // The old loader must fail closed on these scratch-only prefixes.
    static func store(_ body: Data, layout: Layout, vertices: Bool) throws -> Data {
        var blob = Data((vertices ? "LABV" : "LABI").utf8)
        func add(_ s: Span) {
            for n in [s.start,s.count] {
                withUnsafeBytes(of:UInt32(n).littleEndian) { blob.append(contentsOf:$0) }
            }
        }
        add(layout.elements)
        if vertices { add(layout.verts) }
        let base = blob.count
        blob.append(body)
        blob.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
            var last: UInt16 = 0
            for k in stride(from:layout.elements.start,to:layout.elements.indices(2).upperBound,by:2) {
                let n = UInt16(littleEndian:dst.loadUnaligned(fromByteOffset:base+k,as:UInt16.self))
                dst.storeBytes(of:(n &- last).littleEndian,toByteOffset:base+k,as:UInt16.self)
                last = n
            }
            if vertices {
                let v = layout.verts
                body.withUnsafeBytes { (inbound: UnsafeRawBufferPointer) in
                    for field in 0..<12 {
                        var prev: UInt32 = 0
                        let start = base+v.start+field*4*v.count
                        for r in 0..<v.count {
                            let pos = v.start+48*r+4*field
                            let value = UInt32(littleEndian:inbound.loadUnaligned(fromByteOffset:pos,as:UInt32.self))
                            let delta = value &- prev
                            for plane in 0..<4 {
                                dst[start+plane*v.count+r] = UInt8(truncatingIfNeeded:delta>>(8*plane))
                            }
                            prev = value
                        }
                    }
                }
            }
        }
        return try pack(blob)
    }

    static func restore(_ sample: Data) throws -> Data {
        let packed = try expand(sample)
        let vertices = packed.prefix(4)==Data("LABV".utf8)
        let base = vertices ? 20 : 12
        precondition(vertices || packed.prefix(4)==Data("LABI".utf8))
        precondition(packed.count>base+48 && packed.count<=32<<20)
        var bytes = packed.subdata(in:base..<packed.count)
        let layout = try Layout(bytes)
        let e = layout.elements, v = layout.verts
        precondition(e.start==word(packed,4) && e.count==word(packed,8))
        if vertices { precondition(v.start==word(packed,12) && v.count==word(packed,16)) }
        bytes.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            var cursor: UInt16 = 0
            for k in stride(from:e.start,to:e.indices(2).upperBound,by:2) {
                cursor &+= UInt16(littleEndian:out.loadUnaligned(fromByteOffset:k,as:UInt16.self))
                precondition(cursor<v.count)
                out.storeBytes(of:cursor.littleEndian,toByteOffset:k,as:UInt16.self)
            }
            if vertices {
                packed.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
                    for field in 0..<12 {
                        var cursor: UInt32 = 0
                        for row in 0..<v.count {
                            var delta: UInt32 = 0
                            for lane in 0..<4 {
                                let b = src[base+v.start+(4*field+lane)*v.count+row]
                                delta |= UInt32(b) << (8*lane)
                            }
                            cursor &+= delta
                            let dst = v.start+48*row+4*field
                            out.storeBytes(of:cursor.littleEndian,toByteOffset:dst,as:UInt32.self)
                        }
                    }
                }
            }
        }
        return bytes
    }

    // Alternative for unchanged readers. Preserve extrema, every vertex
    // next to a narrow edge and the positions on the original hand tests.
    // The same coordinates on either side of a seam share one decision.
    static func compact(_ data: Data, layout: Layout, name: String) throws -> (Data,Float,Float,Float) {
        let v = layout.verts, e = layout.elements
        typealias P = SIMD3<Float>
        let grid: Float = 8192
        let stationary = ["mascot","stamp","snowGauge","crown"].contains(name)
        var output = data
        var shift: Float = 0, normal: Float = 0, uv: Float = 0
        output.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            func index(_ i: Int) -> Int {
                Int(UInt16(littleEndian:out.loadUnaligned(fromByteOffset:e.start+2*i,as:UInt16.self)))
            }
            func read(_ i: Int, _ at: Int) -> Float {
                Float(bitPattern:UInt32(littleEndian:out.loadUnaligned(fromByteOffset:v.start+48*i+4*at,as:UInt32.self)))
            }
            func vec(_ i: Int, _ at: Int) -> P { P(read(i,at),read(i,at+1),read(i,at+2)) }
            func write(_ i: Int, _ at: Int, _ x: Float) {
                out.storeBytes(of:x.bitPattern.littleEndian,toByteOffset:v.start+48*i+4*at,as:UInt32.self)
            }
            func roundGrid(_ x: Float, _ grid: Float) -> Float {
                let q = (x*grid).rounded(.toNearestOrEven)/grid
                return q==0 ? 0 : q
            }
            let xyz = (0..<v.count).map { vec($0,0) }
            let minimum = xyz.reduce(xyz[0],simd_min), maximum = xyz.reduce(xyz[0],simd_max)
            var keep = Set<P>()
            if name.hasSuffix("Avatar") {
                // Grip alignment uses the extreme point of the original mitten.
                precondition(!layout.hands.isEmpty)
                for i in 0..<v.count where layout.hands.contains(out[v.start+48*i+32]) {
                    keep.insert(xyz[i])
                }
            }
            for i in stride(from:0,to:e.count,by:3) {
                let a = xyz[index(i)], b = xyz[index(i+1)], c = xyz[index(i+2)]
                if min(distance(a,b),distance(b,c),distance(c,a)) < 6/grid {
                    keep.formUnion([a,b,c])
                }
            }
            for i in 0..<v.count {
                let p = xyz[i], n = vec(i,3)
                let s = SIMD2<Float>(read(i,6),read(i,7))
                if !stationary && !keep.contains(p) {
                    for j in 0..<3 where p[j] != minimum[j] && p[j] != maximum[j] {
                        let q = roundGrid(p[j],grid)
                        write(i,j,min(maximum[j],max(minimum[j],q)))
                    }
                }
                for j in 0..<3 { write(i,3+j,roundGrid(n[j],grid*2)) }
                for j in 0..<2 { write(i,6+j,roundGrid(s[j],grid)) }
                shift = max(shift,distance(p,vec(i,0)))
                normal = max(normal,distance(n,vec(i,3)))
                uv = max(uv,distance(s,SIMD2<Float>(read(i,6),read(i,7))))
                precondition(abs(length(vec(i,3))-1)<0.0001)
            }
            // Reject a collapsed or reversed face before the camera tests.
            for i in stride(from:0,to:e.count,by:3) {
                let a = index(i), b = index(i+1), c = index(i+2)
                let old = cross(xyz[b]-xyz[a],xyz[c]-xyz[a])
                let new = cross(vec(b,0)-vec(a,0),vec(c,0)-vec(a,0))
                precondition(length_squared(old)==0 || dot(old,new)>0,name)
            }
        }
        return (try pack(output),shift,normal,uv)
    }

    static func main() throws {
        let root = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        let input = root.appendingPathComponent("assets/cast")
        let work = root.appendingPathComponent(".cache/cast/studio-tools/packing")
        try FileManager.default.createDirectory(at:work,withIntermediateDirectories:true)
        let legacy = work.appendingPathComponent("compatible")
        try FileManager.default.createDirectory(at:legacy,withIntermediateDirectories:true)
        let names = try FileManager.default.contentsOfDirectory(atPath:input.path).filter { $0.hasSuffix(".cast") }.sorted()
        var rows = [[String:Any]]()
        for name in names {
            let record: [String:Any] = try autoreleasepool {
                let original = try Data(contentsOf:input.appendingPathComponent(name))
                let raw = try expand(original)
                let layout = try Layout(raw)
                let simple = try store(raw,layout:layout,vertices:false)
                let full = try store(raw,layout:layout,vertices:true)
                let restored = try restore(simple)
                let restoredFull = try restore(full)
                precondition(raw==restored && raw==restoredFull)
                let repack = try pack(restored)
                precondition(repack==original)
                try repack.write(to:work.appendingPathComponent(name),options:.atomic)
                let stem = String(name.dropLast(5))
                let (small,p,n,u) = try compact(raw,layout:layout,name:stem)
                precondition(small.count<original.count,stem)
                try small.write(to:legacy.appendingPathComponent(name),options:.atomic)
                return ["name":stem,"bytes":original.count,"indices":simple.count,
                        "rounded":small.count,"positionMax":p,"normalMax":n,"uvMax":u,
                        "both":full.count,"clear":raw.count,"triangles":layout.elements.count/3,
                        "vertices":layout.verts.count]
            }
            rows.append(record)
        }
        let table = try JSONSerialization.data(withJSONObject:rows,options:[.sortedKeys,.prettyPrinted])
        try table.write(to:work.appendingPathComponent("packing.json"),options:.atomic)
        for k in ["bytes","indices","both","rounded","clear","triangles","vertices"] {
            print(k,rows.reduce(0) { $0+($1[k] as! Int) })
        }
    }
}
