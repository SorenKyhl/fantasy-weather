import Flutter
import Foundation

/// The iOS build uses the system HTTPS stack for both weather and imagery.
/// Requests are built from a fixed provider list. No app or user identity,
/// credentials, cookies, redirect follow-up or persistent HTTP cache.
struct WeatherRequest {
    let url: URL
    let limit: Int
    let allowEmpty: Bool

    init?(_ arguments: Any?) {
        guard let values = arguments as? [String:Any],
              let address = values["url"] as? String,
              let url = URL(string: address),
              let host = url.host, url.user == nil, url.password == nil,
              url.fragment == nil,
              let cap = values["cap"] as? Int, cap > 0,
              let empty = values["allowEmpty"] as? Bool else { return nil }
        if Self.mapObject(address) {
            guard cap <= 4*1024*1024, !empty else { return nil }
            self.url = url
            self.limit = cap
            self.allowEmpty = false
            return
        }
        guard url.scheme == "https", url.port == nil else { return nil }
        switch (host,url.path) {
        case ("nowcoast.noaa.gov","/geoserver/observations/satellite/ows"),
             ("nowcoast.noaa.gov","/geoserver/observations/lightning_detection/ows"),
             ("opengeo.ncep.noaa.gov","/geoserver/conus/conus_bref_qcd/ows"),
             ("nomads.ncep.noaa.gov","/cgi-bin/filter_gfs_1p00.pl"):
            guard cap <= 4*1024*1024, !empty else { return nil }
        case ("aviationweather.gov","/api/data/metar"):
            guard cap <= 128*1024 else { return nil }
        default: return nil
        }
        self.url = url
        self.limit = cap
        self.allowEmpty = empty
    }

    // A document can name exactly one immutable image under a public prefix.
    // Match the original address, before any URL path normalization.
    private static func mapObject(_ address: String) -> Bool {
        let storage = "https://storage.googleapis.com/fantasy-snowfall-dev-weather-maps/"
        let prefix: String
        #if targetEnvironment(simulator)
        let local = "http://127.0.0.1:8090/weather-maps/files/"
        prefix = address.hasPrefix(local) ? local : storage
        #else
        prefix = storage
        #endif
        guard address.hasPrefix(prefix), address.utf8.count < 256 else { return false }
        let path = address.dropFirst(prefix.count)
        let parts = path.split(separator: "/",omittingEmptySubsequences: false)
        guard parts.count == 2,
              let ext = ["radar":"png","goes":"jpg","clouds":"jpg","lightning":"png","wind":"grib2"][String(parts[0])],
              parts[1].hasSuffix("."+ext) else { return false }
        let name = String(parts[1].dropLast(ext.count+1))
        return name.range(of: #"^[0-9]{8}t[0-9]{6}z-[a-f0-9]{8}\z"#,
                          options: .regularExpression) != nil
    }

    var get: URLRequest {
        var request = URLRequest(url: url)
        request.setValue("ImageClient/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    func accepts(status: Int, length: Int64) -> Bool {
        if status == 204 { return allowEmpty }
        return status == 200 && length <= Int64(limit)
    }

    func permits(received: Int, next: Int) -> Bool {
        next <= limit - received
    }

    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "fantasy_weather/weather", binaryMessenger: registrar.messenger())
        channel.setMethodCallHandler { call, reply in
            guard call.method == "get" else { reply(FlutterMethodNotImplemented); return }
            guard let request = WeatherRequest(call.arguments) else {
                reply(FlutterError(code: "weather_request",message: "Invalid weather request",details: nil))
                return
            }
            WeatherTransfer(request,reply: reply).start()
        }
    }
}

/// One task and a serial delegate queue per transfer. Limit decompressed
/// bytes as they arrive, even if the peer omitted a content length.
private final class WeatherTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let request: WeatherRequest
    let reply: FlutterResult
    private var data = Data()
    private var status = 0

    init(_ request: WeatherRequest, reply: @escaping FlutterResult) {
        self.request = request
        self.reply = reply
    }

    func start() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config,delegate: self,delegateQueue: nil)
        session.dataTask(with: request.get).resume()
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard response.url == request.url, let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            return
        }
        status = http.statusCode
        completionHandler(request.accepts(status: status,length: response.expectedContentLength) ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        guard status == 200, request.permits(received: data.count,next: chunk.count) else {
            status = 0
            dataTask.cancel()
            return
        }
        data.append(chunk)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let result: Any
        if error == nil && request.accepts(status: status,length: Int64(data.count)) {
            result = FlutterStandardTypedData(bytes: data)
        } else {
            let reason = GlobeLoadReason.classify(status:status,error:error) ?? .invalid
            result = FlutterError(code: "weather_response",message: "Weather unavailable",details:reason.rawValue)
        }
        DispatchQueue.main.async { [reply] in reply(result) }
    }
}
