import Foundation

/// One atomic game snapshot. Keep the stable catalog index even when a
/// station switches hands, disappears for a week or changes weather type.
struct BarWeek {
    struct Row: Equatable {
        let ring: DraftRoster
        let metric: BarMetric?
        let readings: [BarMetric: BarComparison]
    }

    let rows: [Int: Row]
    let ids: [Int]
    let animate: Bool
    let bottomInset: CGFloat
    // nil follows current weather. An explicit zero means no active weather.
    let conditions: [CityConditions?]

    private static func number(_ value: Any?) -> Float? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.floatValue.isFinite else { return nil }
        return n.floatValue
    }

    private static func flag(_ value: Any?) -> Bool? {
        guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
        return n.boolValue
    }

    init?(_ payload: Any?, cities: [CityPoint]) {
        guard let data = payload as? [String: Any],
              let list = data["cities"] as? [[String: Any]], list.count <= cities.count,
              let animate = Self.flag(data["animate"] ?? true),
              let live = Self.flag(data["liveWeather"] ?? false),
              let inset = Self.number(data["bottomInset"] ?? 0), inset >= 0 else { return nil }
        var rows: [Int: Row] = [:]
        var weather = [CityConditions?](repeating: CityConditions(), count: cities.count)
        for item in list {
            guard let id = item["id"] as? String,
                  let index = cities.firstIndex(where: { $0.key == id }), rows[index] == nil,
                  let readings = item["readings"] as? [String: Any] else { return nil }
            var ring = cities[index].roster
            if let raw = item["ring"] {
                guard let key = raw as? String, let team = DraftRoster(rawValue: key) else { return nil }
                ring = team
            }
            var metric: BarMetric?
            if let raw = item["metric"] {
                guard let key = raw as? String, let kind = BarMetric(rawValue: key) else { return nil }
                metric = kind
            }
            var values: [BarMetric: BarComparison] = [:]
            for (key, report) in readings {
                guard let kind = BarMetric(rawValue: key) else { return nil }
                if report is NSNull { continue }
                guard let fields = report as? [String: Any],
                      let days = Self.number(fields["days"]), (0...7).contains(days),
                      days.rounded() == days else { return nil }
                if fields["actual"] is NSNull || fields["normal"] is NSNull { continue }
                guard let actual = Self.number(fields["actual"]),
                      let normal = Self.number(fields["normal"]),
                      let value = BarComparison(metric: kind, observed: actual, baseline: normal)
                else { return nil }
                if days > 0 { values[kind] = value }
            }
            if let raw = item["weather"] {
                guard let levels = raw as? [String: Any],
                      let rain = Self.number(levels["rain"] ?? 0), (0...1).contains(rain),
                      let snow = Self.number(levels["snow"] ?? 0), (0...1).contains(snow),
                      let thunder = Self.number(levels["thunder"] ?? 0), (0...1).contains(thunder)
                else { return nil }
                weather[index] = CityConditions(rain: rain, snow: snow, thunder: thunder)
            } else if live {
                weather[index] = nil
            }
            rows[index] = Row(ring: ring, metric: metric, readings: values)
        }
        self.rows = rows
        ids = rows.keys.sorted()
        self.animate = animate
        bottomInset = CGFloat(inset)
        conditions = weather
    }
}
