import Foundation

/// Race times, paces and results.
public enum RaceMath {
    /// Parses "1:45:00", "45:30", "1h45", "1h 45m 10s", "45'30\"", "90" (minutes).
    /// Returns seconds, nil when not understood.
    public static func parseDuration(_ raw: String) -> TimeInterval? {
        var s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: ",", with: ".")
        if s.contains(":") {
            let parts = s.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2 || parts.count == 3 else { return nil }
            var v: [Double] = []
            for p in parts {
                guard let n = Double(p.trimmingCharacters(in: .whitespaces)), n >= 0 else { return nil }
                v.append(n)
            }
            if v.count == 2 {
                guard v[1] < 60 else { return nil }
                return v[0] * 60 + v[1]
            }
            guard v[1] < 60, v[2] < 60 else { return nil }
            return v[0] * 3_600 + v[1] * 60 + v[2]
        }
        if let minutes = Double(s) { return minutes >= 0 ? minutes * 60 : nil }
        s = s.replacingOccurrences(of: "min", with: "m")
            .replacingOccurrences(of: "'", with: "m")
            .replacingOccurrences(of: "\"", with: "s")
            .replacingOccurrences(of: " ", with: "")
        var total = 0.0
        var number = ""
        var lastUnit: Character?
        for ch in s {
            if ch.isNumber || ch == "." {
                number.append(ch)
                continue
            }
            guard let n = Double(number) else { return nil }
            switch ch {
            case "h": total += n * 3_600
            case "m": total += n * 60
            case "s": total += n
            default: return nil
            }
            number = ""
            lastUnit = ch
        }
        if !number.isEmpty {
            // Trailing number: minutes after hours ("1h45"), seconds after minutes ("45m30").
            guard let n = Double(number) else { return nil }
            switch lastUnit {
            case "h": total += n * 60
            case "m": total += n
            default: return nil
            }
        }
        return lastUnit == nil ? nil : total
    }

    /// "1:45:00" (hours present) or "45:30".
    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3_600, m = (total % 3_600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// Seconds per km, nil without a distance.
    public static func pace(seconds: TimeInterval, km: Double) -> TimeInterval? {
        guard km > 0, seconds > 0 else { return nil }
        return seconds / km
    }

    /// "4:59 /km".
    public static func formatPace(_ secondsPerKm: TimeInterval) -> String {
        let total = Int(secondsPerKm.rounded())
        return String(format: "%d:%02d /km", total / 60, total % 60)
    }

    /// "+1:20" (slower than the target) or "−0:45" (faster).
    public static func formatDelta(_ delta: TimeInterval) -> String {
        let sign = delta > 0 ? "+" : (delta < 0 ? "−" : "±")
        return sign + formatDuration(abs(delta))
    }

    /// Well-known name of a distance ("Mezza maratona"), nil otherwise.
    public static func distanceName(_ km: Double) -> String? {
        if abs(km - 42.195) < 0.1 { return "Maratona" }
        if abs(km - 21.0975) < 0.1 { return "Mezza maratona" }
        if abs(km - 10) < 0.01 { return "10K" }
        if abs(km - 5) < 0.01 { return "5K" }
        return nil
    }

    /// Race values of an event in a race category.
    public struct Info: Equatable, Sendable {
        public var km: Double?
        public var target: TimeInterval?
        public var result: TimeInterval?
        public var bib: String?
        public var signup: URL?

        public var targetPace: TimeInterval? { km.flatMap { k in target.flatMap { RaceMath.pace(seconds: $0, km: k) } } }
        public var finalPace: TimeInterval? { km.flatMap { k in result.flatMap { RaceMath.pace(seconds: $0, km: k) } } }
        /// Final minus target (negative = better than planned).
        public var delta: TimeInterval? { result.flatMap { f in target.map { f - $0 } } }
    }

    public static func info(_ e: Event, category: EventCategory) -> Info {
        var i = Info()
        if let f = category.field(.distance) { i.km = e.value(f)?.number }
        if let f = category.field(.targetTime) { i.target = e.value(f)?.number }
        if let f = category.field(.finalTime) { i.result = e.value(f)?.number }
        if let f = category.field(.bib) { i.bib = e.value(f)?.text }
        if let f = category.field(.signupLink), let t = e.value(f)?.text { i.signup = Links.url(t) }
        return i
    }
}

public enum Links {
    /// URL from what the user typed ("www.x.it" → "https://www.x.it").
    public static func url(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        if s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") { return URL(string: s) }
        guard s.contains(".") else { return nil }
        return URL(string: "https://" + s)
    }

    /// Host for display ("www.example.com" → "example.com").
    public static func displayHost(_ raw: String) -> String {
        guard let host = url(raw)?.host else { return raw }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
