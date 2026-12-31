import Foundation
import Metal
import QuartzCore

/// Immutable, dated source tiles. Store only compressed originals. The file
/// index and all filesystem access are confined to the loader's serial queue.
final class MapCache {
    static let limit = 80*1024*1024
    private struct File {
        let bytes: Int
        var used: Date
    }
    private let root: URL
    private let limit: Int
    private var files = [String:File]()
    private(set) var bytes = 0

    init(root: URL, limit: Int = MapCache.limit) {
        self.root = root
        self.limit = limit
        let fm = FileManager.default
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let keys: Set<URLResourceKey> = [.contentModificationDateKey,.fileSizeKey,.isRegularFileKey]
        let contents = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys))
        for url in contents ?? [] where url.pathExtension == "tile" {
            guard let info = try? url.resourceValues(forKeys: keys), info.isRegularFile == true,
                  let size = info.fileSize else { continue }
            files[url.lastPathComponent] = File(bytes: size, used: info.contentModificationDate ?? .distantPast)
            bytes += size
        }
        trim(for: 0)
    }

    func get(_ tile: MapTile) -> Data? {
        let name = tile.name+".tile"
        guard let entry = files[name] else { return nil }
        let url = root.appendingPathComponent(name)
        guard entry.bytes <= MapLoader.maximumBytes, let data = try? Data(contentsOf: url),
              data.count == entry.bytes else { remove(name); return nil }
        let now = Date()
        files[name]?.used = now
        if now.timeIntervalSince(entry.used)>60 {
            try? FileManager.default.setAttributes([.modificationDate: now],ofItemAtPath: url.path)
        }
        return data
    }

    func put(_ data: Data, for tile: MapTile) {
        let name = tile.name+".tile"
        guard data.count <= min(limit,MapLoader.maximumBytes), !data.isEmpty else { return }
        remove(name)
        trim(for: data.count)
        guard bytes+data.count <= limit else { return }
        do {
            try data.write(to: root.appendingPathComponent(name), options: .atomic)
            files[name] = File(bytes: data.count, used: Date())
            bytes += data.count
        } catch { return } // A full cache volume never prevents rendering.
    }

    func discard(_ tile: MapTile) { remove(tile.name+".tile") }

    private func remove(_ name: String) {
        guard let entry = files[name] else { return }
        let path = root.appendingPathComponent(name)
        do { try FileManager.default.removeItem(at: path) }
        catch where FileManager.default.fileExists(atPath: path.path) { return }
        catch {}
        files.removeValue(forKey: name)
        bytes -= entry.bytes
    }

    private func trim(for incoming: Int) {
        guard bytes+incoming > limit else { return }
        for (name,_) in files.sorted(by: { $0.value.used < $1.value.used }) {
            remove(name)
            if bytes+incoming <= limit*95/100 { break }
        }
    }
}

private final class TileTransport: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

final class MapLoader {
    static let maximumBytes = 256*1024
    static let parallelism = 6
    typealias Response = (MTLTexture?, Bool, GlobeLoadReason?) -> Void
    private let store: TextureStore
    private let io = DispatchQueue(label: "earth.atlas.io",qos: .utility)
    private let decoding = OperationQueue()
    private let session: URLSession
    private var generation = 0
    private let cacheOnly = ProcessInfo.processInfo.environment["GLOBE_TILE_MODE"] == "cache"
    private var nextRequest: Double = 0
    // A failure of one provider must leave the other source available.
    private var retryAfter: [String:Double] = [:]
    private lazy var cache = MapCache(root: FileManager.default.urls(for: .cachesDirectory,
        in: .userDomainMask)[0].appendingPathComponent("surface-v1"))

    init(store: TextureStore) {
        self.store = store
        decoding.qualityOfService = .utility
        decoding.maxConcurrentOperationCount = 2
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = ["User-Agent":"ImageClient/1.0"]
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.httpMaximumConnectionsPerHost = Self.parallelism
        config.waitsForConnectivity = false
        session = URLSession(configuration: config, delegate: TileTransport(), delegateQueue: nil)
    }

    func cancel() {
        io.async { [self] in
            generation += 1
            session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        }
    }

    deinit { session.invalidateAndCancel() }

    func load(_ tile: MapTile, completion: @escaping Response) {
        io.async { [self] in
            if let data = cache.get(tile) {
                decode(data, tile, cached: true, token: generation, completion: completion)
            } else {
                download(tile,token: generation,completion: completion)
            }
        }
    }

    // Share a queue across hosts. A GIBS tile reserves 50 ms and an EOX
    // tile reserves 100 ms. Hits in the disk cache never consume this budget.
    private func download(_ tile: MapTile, token: Int, completion: @escaping Response) {
        let now = CACurrentMediaTime()
        guard !cacheOnly, let host = tile.url.host, now >= retryAfter[host,default: 0],
              token == generation else { completion(nil,false,nil); return }
        let start = max(now,nextRequest)
        nextRequest = start+(tile.sentinel ? 0.10 : 0.05)
        io.asyncAfter(deadline: .now()+(start-now)) { [self] in
            guard token == generation, CACurrentMediaTime() >= retryAfter[host,default: 0] else {
                completion(nil,false,nil); return
            }
            var request = URLRequest(url: tile.url)
            request.setValue("ImageClient/1.0",forHTTPHeaderField: "User-Agent")
            request.setValue(tile.layer == .color ? "image/jpeg" : "image/png",forHTTPHeaderField: "Accept")
            session.dataTask(with: request) { [self] data,response,error in
                io.async { [self] in
                    let status = response as? HTTPURLResponse
                    guard token == generation else { completion(nil,false,nil); return }
                    guard error == nil, status?.statusCode == 200, status?.url == tile.url,
                          let data, (1...Self.maximumBytes).contains(data.count) else {
                        if error != nil || status?.statusCode == 429 || (status?.statusCode ?? 0) >= 500 {
                            let delay = Double(status?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
                            retryAfter[host] = max(retryAfter[host,default: 0],
                                                   CACurrentMediaTime()+max(60,delay))
                        }
                        let reason = GlobeLoadReason.classify(status:status?.statusCode,error:error)
                        completion(nil,false,reason)
                        return
                    }
                    decode(data,tile,cached: false,token: token,completion: completion)
                }
            }.resume()
        }
    }

    private func decode(_ data: Data, _ tile: MapTile, cached: Bool, token: Int,
                        completion: @escaping Response) {
        decoding.addOperation { [self] in
            let texture: MTLTexture? = autoreleasepool {
                guard let image = try? MapPixels.decode(data,tile: tile) else { return nil }
                return try? store.upload(image,label: "Surface staging")
            }
            io.async { [self] in
                guard token == generation else { completion(nil,cached,nil); return }
                if cached && texture == nil {
                    cache.discard(tile)
                    download(tile,token: token,completion: completion)
                    return
                }
                if !cached, texture != nil { cache.put(data,for: tile) }
                completion(texture,cached,texture == nil ? .decode : nil)
            }
        }
    }
}
