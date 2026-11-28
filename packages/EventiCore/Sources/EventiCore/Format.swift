import Foundation

/// Italian formatting of dates and numbers.
public enum Format {
    private static func formatter(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.calendar = .eventi
        f.timeZone = .current
        f.setLocalizedDateFormatFromTemplate(pattern)
        return f
    }

    /// "27 novembre 2026".
    public static func dayMonthYear(_ d: Date) -> String { formatter("dMMMMy").string(from: d) }
    /// "venerdì 27 novembre".
    public static func weekdayDayMonth(_ d: Date) -> String { formatter("EEEEdMMMM").string(from: d) }
    /// "ven 27 nov".
    public static func shortDay(_ d: Date) -> String { formatter("EEEdMMM").string(from: d) }
    /// "27 nov 2026".
    public static func shortDayYear(_ d: Date) -> String { formatter("dMMMy").string(from: d) }
    /// "novembre 2026".
    public static func monthYear(_ d: Date) -> String { formatter("MMMMy").string(from: d) }
    /// "nov".
    public static func shortMonth(_ d: Date) -> String { formatter("MMM").string(from: d) }
    /// "09:30".
    public static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.timeZone = .current
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    /// "2026-11-27" (file names).
    public static func isoDay(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// "21,1" — Italian decimal comma, trailing zeros removed.
    public static func number(_ n: Double, maxDecimals: Int = 2) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxDecimals
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// Parses "21,1", "21.1", "1.000,5" → Double.
    public static func parseNumber(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        if s.contains(",") {
            s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        }
        return Double(s)
    }

    /// Date line of an event: "sab 12 apr 2027", "sab 12 apr 2027 · 09:30",
    /// "12–14 apr 2027" for multi-day events.
    public static func eventDate(_ e: Event, calendar: Calendar = .eventi) -> String {
        let sameDay = calendar.isDate(e.start, inSameDayAs: e.lastDate)
        if sameDay {
            let day = "\(shortDay(e.start)) \(calendar.component(.year, from: e.start))"
            return e.allDay ? day : "\(day) · \(time(e.start))"
        }
        let a = calendar.dateComponents([.year, .month], from: e.start)
        let b = calendar.dateComponents([.year, .month], from: e.lastDate)
        if a == b {
            return "\(calendar.component(.day, from: e.start))–\(shortDayYear(e.lastDate))"
        }
        return "\(shortDayYear(e.start)) – \(shortDayYear(e.lastDate))"
    }

    /// Value of an extra field as text ("21,1 km", "1:45:00", "12 apr 2027", "example.com").
    public static func value(_ v: FieldValue, of field: FieldDefinition) -> String {
        switch field.kind {
        case .text:
            return v.text ?? ""
        case .link:
            return Links.displayHost(v.text ?? "")
        case .number:
            guard let n = v.number else { return "" }
            return field.unit.isEmpty ? number(n) : "\(number(n)) \(field.unit)"
        case .duration:
            return v.number.map(RaceMath.formatDuration) ?? ""
        case .date:
            return v.date.map(dayMonthYear) ?? ""
        case .attachments:
            let files = v.files ?? []
            if files.count == 1 { return files[0].name }
            return files.isEmpty ? "" : "\(files.count) file: " + files.map(\.name).joined(separator: ", ")
        }
    }

    /// "1 evento" / "3 eventi".
    public static func events(_ n: Int) -> String { n == 1 ? "1 evento" : "\(n) eventi" }
}
