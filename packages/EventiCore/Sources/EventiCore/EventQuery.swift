import Foundation

/// Filtering, search and ordering of events.
public enum EventQuery {
    /// Events not over yet (ongoing included), soonest first.
    public static func upcoming(_ events: [Event], now: Date = Date(), calendar: Calendar = .eventi) -> [Event] {
        let today = calendar.startOfDay(for: now)
        return events
            .filter { calendar.startOfDay(for: $0.lastDate) >= today }
            .sorted(by: chronological)
    }

    /// Events already over, most recent first.
    public static func past(_ events: [Event], now: Date = Date(), calendar: Calendar = .eventi) -> [Event] {
        let today = calendar.startOfDay(for: now)
        return events
            .filter { calendar.startOfDay(for: $0.lastDate) < today }
            .sorted { chronological($1, $0) }
    }

    public static func chronological(_ a: Event, _ b: Event) -> Bool {
        if a.start != b.start { return a.start < b.start }
        return a.title.localizedLowercase < b.title.localizedLowercase
    }

    /// Category filter; an empty set means every category.
    public static func filter(_ events: [Event], categories: Set<UUID>) -> [Event] {
        categories.isEmpty ? events : events.filter { categories.contains($0.categoryID) }
    }

    /// Lowercased, accent-free text for matching ("Città" → "citta").
    public static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "it_IT"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Text an event can be found by: title, place, notes, category and text fields.
    public static func searchableText(_ e: Event, in data: AppData) -> String {
        let cat = data.category(of: e)
        var parts = [e.title, e.location, e.notes, cat.name]
        for f in cat.fields {
            guard let v = e.value(f) else { continue }
            if let t = v.text { parts.append(t) }
            if let files = v.files { parts.append(contentsOf: files.map(\.name)) }
            if f.kind == .number, let n = v.number { parts.append(Format.number(n)) }
        }
        return normalize(parts.joined(separator: " "))
    }

    /// Every word of the query must appear. Upcoming results first (soonest
    /// first), then past ones (most recent first).
    public static func search(_ query: String, in data: AppData, now: Date = Date(), calendar: Calendar = .eventi) -> [Event] {
        let words = normalize(query).split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard !words.isEmpty else { return [] }
        let hits = data.events.filter { e in
            let text = searchableText(e, in: data)
            return words.allSatisfy { text.contains($0) }
        }
        return upcoming(hits, now: now, calendar: calendar) + past(hits, now: now, calendar: calendar)
    }

    /// Events grouped by month of their start, in the given order.
    public static func groupedByMonth(_ events: [Event], calendar: Calendar = .eventi) -> [MonthGroup] {
        var out: [MonthGroup] = []
        for e in events {
            let m = MonthGrid.startOfMonth(e.start, calendar: calendar)
            if let last = out.last, last.month == m {
                out[out.count - 1].events.append(e)
            } else {
                out.append(MonthGroup(month: m, events: [e]))
            }
        }
        return out
    }

    /// Events touching a day, all-day first then by start time.
    public static func on(_ day: Date, _ events: [Event], calendar: Calendar = .eventi) -> [Event] {
        events.filter { DayMath.event($0, covers: day, calendar: calendar) }
            .sorted { a, b in
                if a.allDay != b.allDay { return a.allDay }
                return chronological(a, b)
            }
    }

    /// Events touching a month, chronological.
    public static func inMonth(_ month: Date, _ events: [Event], calendar: Calendar = .eventi) -> [Event] {
        let first = MonthGrid.startOfMonth(month, calendar: calendar)
        guard let next = calendar.date(byAdding: .month, value: 1, to: first) else { return [] }
        return events.filter { calendar.startOfDay(for: $0.start) < next && calendar.startOfDay(for: $0.lastDate) >= first }
            .sorted(by: chronological)
    }
}

/// Events of one month (list sections).
public struct MonthGroup: Equatable, Identifiable, Sendable {
    public var id: Date { month }
    public var month: Date
    public var events: [Event]
}

/// Summary numbers shown on the dashboard.
public struct SummaryStats: Equatable, Sendable {
    public var upcoming: Int
    public var next30Days: Int
    public var racesThisYear: Int
    public var racesDoneThisYear: Int
    public var kmRacedThisYear: Double

    public init(data: AppData, events: [Event], now: Date = Date(), calendar: Calendar = .eventi) {
        let today = calendar.startOfDay(for: now)
        let up = EventQuery.upcoming(events, now: now, calendar: calendar)
        upcoming = up.count
        let limit = calendar.date(byAdding: .day, value: 30, to: today) ?? today
        next30Days = up.filter { $0.start < limit }.count
        let year = calendar.component(.year, from: now)
        var races = 0, done = 0
        var km = 0.0
        for e in events where calendar.component(.year, from: e.start) == year {
            let cat = data.category(of: e)
            guard cat.isRace else { continue }
            races += 1
            if calendar.startOfDay(for: e.lastDate) < today {
                done += 1
                if let f = cat.field(.distance), let d = e.value(f)?.number { km += d }
            }
        }
        racesThisYear = races
        racesDoneThisYear = done
        kmRacedThisYear = km
    }
}
