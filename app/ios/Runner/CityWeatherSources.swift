import Foundation
import simd

/// A measured precipitation category can come only from the airport. A
/// nearby recent detection can add thunder, never a guess at rain vs snow.
struct StationReading {
    let conditions: CityConditions
    let observed: TimeInterval

    init?(_ row: Any) {
        guard let data = row as? [String:Any],
              let timestamp = data["observed"] as? NSNumber,
              let rain = data["rain"] as? Int, (0...3).contains(rain),
              let snow = data["snow"] as? Int, (0...3).contains(snow),
              let thunder = data["thunder"] as? Bool,
              let from = data["from"] as? NSNumber,
              let knots = data["knots"] as? NSNumber,
              (0...360).contains(from.floatValue), (0...250).contains(knots.floatValue)
        else { return nil }
        observed = timestamp.doubleValue
        guard observed.isFinite, observed > 0 else { return nil }
        func amount(_ level: Int) -> Float {
            switch level {
            case 1: return 0.34
            case 2: return 0.67
            case 3: return 1
            default: return 0
            }
        }
        let wind = CityConditions.wind(from: from.floatValue,knots: knots.floatValue)
        conditions = CityConditions(rain: amount(rain),snow: amount(snow),
                                    thunder: thunder ? 1 : 0,wind: wind)
    }
}

/// All interpolation and grid searches happen only on arrival of new data.
/// On the display thread only updates, switches and expiry change the batch.
final class CityWeatherSources {
    private var reports: [StationReading?]
    private var output: [CityConditions]
    private let archive: [CityConditions]
    private var detections: [Bool] = []
    private var forecast: [V2] = []
    private var windTime: Double?
    private var lightningTime: Double?
    private var lastWind = false
    private var lastUpdate = -Double.infinity
    private var expires = -Double.infinity
    // A historical snapshot never acquires today's precipitation on a
    // station refresh. nil entries opt specific cities back into live data.
    var week: [CityConditions?]? {
        didSet { expires = -.infinity }
    }
    var replay = false {
        didSet { expires = -.infinity }
    }

    init(cities: [CityPoint]) {
        reports = Array(repeating: nil,count: cities.count)
        output = Array(repeating: CityConditions(),count: cities.count)
        archive = cities.map { city in
            WeatherStudy.Example.allCases.first { $0.city == city.name }?.report ?? CityConditions()
        }
    }

    func stations(_ rows: [Any]) {
        for i in reports.indices {
            reports[i] = rows.indices.contains(i) ? StationReading(rows[i]) : nil
        }
        expires = -.infinity
    }

    func wind(_ vectors: [V2], validTime: Double?) {
        windTime = validTime
        forecast = vectors
        expires = -.infinity
    }

    func lightning(_ activity: [Bool], observed: Double?) {
        lightningTime = observed
        detections = activity
        expires = -.infinity
    }

    func refresh(_ air: CityWeather, at now: TimeInterval, useWind: Bool) {
        guard now >= expires || now < lastUpdate || useWind != lastWind else { return }
        lastWind = useWind
        lastUpdate = now
        expires = .infinity
        if replay {
            air.replace(archive)
            return
        }
        func valid(_ time: Double?, minutes: Double) -> Bool {
            guard let time, time.isFinite, time <= now+300, now < time+minutes*60 else { return false }
            expires = min(expires,time+minutes*60)
            return true
        }
        let lightning = valid(lightningTime,minutes: 30)
        let useGrid = useWind && valid(windTime,minutes: 360)
        for i in output.indices {
            var weather = CityConditions()
            if let r = reports[i], valid(r.observed,minutes: 90) { weather = r.conditions }
            if lightning, detections.indices.contains(i), detections[i] { weather.levels.z = 1 }
            if useGrid, forecast.indices.contains(i) { weather.wind = forecast[i] }
            if let week, week.indices.contains(i), let supplied = week[i] {
                weather = supplied
            }
            output[i] = weather
        }
        air.replace(output)
    }

    // A 2048 × 1024 global pixel is about 20 km north-south. One
    // nearby active density cell is evidence of a storm in the area.
    static func nearbyLightning(_ cells: [V3], cities: [CityPoint]) -> [Bool] {
        let threshold = cos(Float(25)/6371)
        return cities.map { city in
            let axis = city.target.normal
            return cells.contains { dot(axis,$0) >= threshold }
        }
    }

    // Same north-first grid, wrap and bilinear interpolation as windAt
    // in Earth.metal. Decoded U,V use signed 1/256 m/s units.
    static func winds(_ data: Data, cities: [CityPoint]) -> [V2] {
        guard data.count == 360*181*4 else { return [] }
        return data.withUnsafeBytes { bytes in
            func vector(_ x: Int, _ y: Int) -> V2 {
                let i = 4*(min(180,y)*360 + (x%360))
                let u = bytes.loadUnaligned(fromByteOffset: i,as: Int16.self)
                let v = bytes.loadUnaligned(fromByteOffset: i+2,as: Int16.self)
                return V2(Float(Int16(littleEndian: u)),Float(Int16(littleEndian: v)))/256
            }
            return cities.map { city in
                let x = (city.target.longitude/radians+360).truncatingRemainder(dividingBy: 360)
                let y = clamp(90-city.target.latitude/radians,0,180)
                let i = Int(floor(x)), j = Int(floor(y))
                let u = x-Float(i), v = y-Float(j)
                let north = vector(i,j)*(1-u)+vector(i+1,j)*u
                let south = vector(i,j+1)*(1-u)+vector(i+1,j+1)*u
                return north*(1-v)+south*v
            }
        }
    }
}
