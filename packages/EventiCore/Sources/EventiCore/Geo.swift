import Foundation

/// Coordinates of an event's place, found from the `location` text (or
/// picked on the map) and stored in the event, so the map works offline and
/// each place is looked up only once.
public struct GeoPlace: Codable, Equatable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    /// Resolved name shown under the pin ("Valencia, Spagna").
    public var label: String
    /// `location` text this place was found for: when the text changes, the
    /// place is looked up again.
    public var query: String
    /// Chosen by hand on the map or from the results list.
    public var manual: Bool

    public init(latitude: Double, longitude: Double, label: String, query: String, manual: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.label = label
        self.query = MapLogic.normalizedQuery(query)
        self.manual = manual
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        query = try c.decodeIfPresent(String.self, forKey: .query) ?? ""
        manual = try c.decodeIfPresent(Bool.self, forKey: .manual) ?? false
    }

    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180
    }
}

public enum MapFilter: String, Codable, CaseIterable, Sendable {
    case upcoming, past, all

    public var title: String {
        switch self {
        case .upcoming: return "Futuri"
        case .past: return "Passati"
        case .all: return "Tutti"
        }
    }

    public var icon: String {
        switch self {
        case .upcoming: return "sparkles"
        case .past: return "clock.arrow.circlepath"
        case .all: return "globe.europe.africa.fill"
        }
    }
}

public enum MapLogic {
    /// Mean Earth radius (km).
    public static let earthRadiusKm = 6_371.0

    public static func normalizedQuery(_ s: String) -> String {
        EventQuery.normalize(s).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The event has a place text but no coordinates for it (yet).
    public static func needsGeocoding(_ e: Event) -> Bool {
        let q = normalizedQuery(e.location)
        guard !q.isEmpty else { return false }
        guard let p = e.place, p.isValid else { return true }
        return p.query != q
    }

    /// Events to show on the map: upcoming soonest first, past most recent first.
    public static func pins(_ events: [Event], filter: MapFilter, now: Date = Date(), calendar: Calendar = .eventi) -> [Event] {
        let located = events.filter { $0.place?.isValid == true }
        let up = EventQuery.upcoming(located, now: now, calendar: calendar)
        let past = EventQuery.past(located, now: now, calendar: calendar)
        switch filter {
        case .upcoming: return up
        case .past: return past
        case .all: return up + past
        }
    }

    /// Upcoming located events in date order, for the "season route" line
    /// (empty with fewer than two distinct places).
    public static func route(_ events: [Event], now: Date = Date(), calendar: Calendar = .eventi) -> [GeoPlace] {
        var out: [GeoPlace] = []
        for e in EventQuery.upcoming(events, now: now, calendar: calendar) {
            guard let p = e.place, p.isValid else { continue }
            if let last = out.last, distanceKm(last, p) < 1 { continue }
            out.append(p)
        }
        return out.count >= 2 ? out : []
    }

    /// 0…1: how strongly a pin pulses (1 = today, 0 = two months away or past).
    public static func urgency(_ c: Countdown) -> Double {
        switch c {
        case .today, .ongoing: return 1
        case .upcoming(let d): return max(0, min(1, 1 - Double(d - 1) / 60))
        case .past: return 0
        }
    }

    /// Great-circle distance (km).
    public static func distanceKm(_ a: GeoPlace, _ b: GeoPlace) -> Double {
        let r = Double.pi / 180
        let dLat = (b.latitude - a.latitude) * r
        let dLon = (b.longitude - a.longitude) * r
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(a.latitude * r) * cos(b.latitude * r) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadiusKm * asin(min(1, sqrt(h)))
    }

    /// Total length of a route (km).
    public static func length(_ route: [GeoPlace]) -> Double {
        zip(route, route.dropFirst()).reduce(0) { $0 + distanceKm($1.0, $1.1) }
    }

    /// Center of a set of places on the sphere (works across the 180° meridian).
    public static func center(_ places: [GeoPlace]) -> (latitude: Double, longitude: Double)? {
        guard !places.isEmpty else { return nil }
        let r = Double.pi / 180
        var x = 0.0, y = 0.0, z = 0.0
        for p in places {
            x += cos(p.latitude * r) * cos(p.longitude * r)
            y += cos(p.latitude * r) * sin(p.longitude * r)
            z += sin(p.latitude * r)
        }
        let n = Double(places.count)
        x /= n; y /= n; z /= n
        guard abs(x) + abs(y) + abs(z) > 1e-9 else { return (places[0].latitude, places[0].longitude) }
        return (atan2(z, sqrt(x * x + y * y)) / r, atan2(y, x) / r)
    }

    /// Camera distance (m) that frames every place around the center:
    /// 800 km for a single place, up to the whole globe.
    public static func cameraDistance(_ places: [GeoPlace]) -> Double {
        guard let c = center(places) else { return 20_000_000 }
        let mid = GeoPlace(latitude: c.latitude, longitude: c.longitude, label: "", query: "")
        let farthest = places.map { distanceKm(mid, $0) }.max() ?? 0
        return min(22_000_000, max(800_000, farthest * 1_000 * 3.2))
    }

    /// Countries/places count for the header: distinct places (1 km apart).
    public static func distinctPlaces(_ places: [GeoPlace]) -> Int {
        var seen: [GeoPlace] = []
        for p in places where !seen.contains(where: { distanceKm($0, p) < 1 }) { seen.append(p) }
        return seen.count
    }
}
