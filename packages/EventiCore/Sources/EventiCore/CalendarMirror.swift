import Foundation

/// What the app writes into the "Eventi" calendar of the iPhone for each
/// event (one way: app → calendar). The EventKit I/O lives in the app; this
/// is the pure part, so it can be tested.
public struct CalendarEntry: Equatable, Sendable {
    public var eventID: UUID
    public var title: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var location: String
    /// Coordinates of the place, when found (the Calendar shows a map).
    public var place: GeoPlace?
    public var notes: String
    public var url: URL
    /// Alert offset from the start (seconds), nil for none.
    public var alarmOffset: TimeInterval?

    public init(event e: Event, category: EventCategory, alarm: CalendarAlarm, calendar: Calendar = .eventi) {
        eventID = e.id
        title = e.title.isEmpty ? category.name : e.title
        allDay = e.allDay
        if e.allDay {
            start = calendar.startOfDay(for: e.start)
            let last = calendar.startOfDay(for: e.lastDate)
            // EventKit all-day events end at the last day (inclusive).
            end = last
        } else {
            start = e.start
            if let end = e.end, end > e.start {
                self.end = end
            } else {
                self.end = e.start.addingTimeInterval(CalendarEntry.defaultDuration(e, category: category))
            }
        }
        location = e.location
        place = e.place?.isValid == true ? e.place : nil
        url = e.deepLink
        alarmOffset = alarm.offset(allDay: e.allDay)
        notes = CalendarEntry.notes(e, category: category)
    }

    /// Timed events without an end: race time if known, else one hour.
    static func defaultDuration(_ e: Event, category: EventCategory) -> TimeInterval {
        let race = RaceMath.info(e, category: category)
        if let t = race.result ?? race.target, t > 0 { return max(1_800, (t / 900).rounded(.up) * 900) }
        return 3_600
    }

    /// Category, extra fields and the user's notes.
    public static func notes(_ e: Event, category: EventCategory) -> String {
        var lines = [category.name]
        let race = RaceMath.info(e, category: category)
        for f in category.fields {
            guard let v = e.value(f) else { continue }
            var text = f.kind == .link ? (v.text ?? "") : Format.value(v, of: f)
            if f.role == .targetTime, let p = race.targetPace { text += " (\(RaceMath.formatPace(p)))" }
            if f.role == .finalTime, let p = race.finalPace { text += " (\(RaceMath.formatPace(p)))" }
            lines.append("\(f.name): \(text)")
        }
        let user = e.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !user.isEmpty { lines.append(""); lines.append(user) }
        lines.append("")
        lines.append("Creato dall'app Eventi")
        return lines.joined(separator: "\n")
    }
}

public enum CalendarMirror {
    public static let calendarTitle = "Eventi"

    /// Entries for every event of the app.
    public static func entries(_ data: AppData, calendar: Calendar = .eventi) -> [CalendarEntry] {
        data.events.map { CalendarEntry(event: $0, category: data.category(of: $0), alarm: data.settings.calendarAlarm, calendar: calendar) }
    }

    /// Date range to scan in the calendar: every event, plus a margin to
    /// find the ones deleted in the app.
    public static func scanRange(_ data: AppData, now: Date = Date()) -> (start: Date, end: Date) {
        let year: TimeInterval = 365 * 86_400
        let starts = data.events.map(\.start) + [now.addingTimeInterval(-2 * year)]
        let ends = data.events.map(\.lastDate) + [now.addingTimeInterval(3 * year)]
        return (starts.min()!.addingTimeInterval(-2 * 86_400), ends.max()!.addingTimeInterval(2 * 86_400))
    }

    /// Splits a range in chunks EventKit accepts (it caps predicates at ~4 years).
    public static func chunks(start: Date, end: Date, maxDays: Double = 1_000) -> [(Date, Date)] {
        var out: [(Date, Date)] = []
        var a = start
        let step = maxDays * 86_400
        while a < end {
            let b = min(end, a.addingTimeInterval(step))
            out.append((a, b))
            a = b
        }
        return out
    }
}
