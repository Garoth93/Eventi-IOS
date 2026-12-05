import Foundation

/// Where an event is with respect to today, in calendar days.
public enum Countdown: Equatable, Sendable {
    /// Starts in `days` days (≥ 1).
    case upcoming(days: Int)
    case today
    /// Multi-day event in progress: day `day` of `total`.
    case ongoing(day: Int, total: Int)
    /// Ended `days` days ago (≥ 1).
    case past(days: Int)

    public init(event: Event, now: Date = Date(), calendar: Calendar = .eventi) {
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: event.start)
        let last = calendar.startOfDay(for: event.lastDate)
        let toStart = DayMath.days(from: today, to: first, calendar: calendar)
        let fromEnd = DayMath.days(from: last, to: today, calendar: calendar)
        if toStart > 0 {
            self = .upcoming(days: toStart)
        } else if fromEnd > 0 {
            self = .past(days: fromEnd)
        } else if first == last {
            self = .today
        } else {
            let total = DayMath.days(from: first, to: last, calendar: calendar) + 1
            self = .ongoing(day: -toStart + 1, total: total)
        }
    }

    public var isPast: Bool {
        if case .past = self { return true }
        return false
    }

    /// Long label: "Tra 12 giorni", "Domani", "Oggi", "In corso · giorno 2 di 3", "Ieri", "5 giorni fa".
    public var label: String {
        switch self {
        case .upcoming(1): return "Domani"
        case .upcoming(let d): return "Tra \(d) giorni"
        case .today: return "Oggi"
        case .ongoing(let d, let t): return "In corso · giorno \(d) di \(t)"
        case .past(1): return "Ieri"
        case .past(let d): return "\(d) giorni fa"
        }
    }

    /// Compact label for list rows: "tra 12 g", "domani", "oggi", "in corso", "ieri", "5 g fa".
    public var shortLabel: String {
        switch self {
        case .upcoming(1): return "domani"
        case .upcoming(let d): return "tra \(d) g"
        case .today: return "oggi"
        case .ongoing: return "in corso"
        case .past(1): return "ieri"
        case .past(let d): return "\(d) g fa"
        }
    }

    /// Big number for hero cards (days) and the word under it.
    public var hero: (value: String, caption: String) {
        switch self {
        case .upcoming(1): return ("1", "giorno")
        case .upcoming(let d): return ("\(d)", "giorni")
        case .today: return ("Oggi", "è il giorno")
        case .ongoing(let d, let t): return ("\(d)/\(t)", "in corso")
        case .past(1): return ("1", "giorno fa")
        case .past(let d): return ("\(d)", "giorni fa")
        }
    }
}

public enum DayMath {
    /// 0…1: how much of the wait is over, from when the event was added to
    /// the day it starts (1 from that day on). Drives the wavy progress bar.
    public static func waitProgress(_ e: Event, now: Date = Date(), calendar: Calendar = .eventi) -> Double {
        let from = calendar.startOfDay(for: min(e.createdAt, e.start))
        let to = calendar.startOfDay(for: e.start)
        let today = calendar.startOfDay(for: now)
        let total = Double(days(from: from, to: to, calendar: calendar))
        guard total > 0 else { return today >= to ? 1 : 0 }
        return max(0, min(1, Double(days(from: from, to: today, calendar: calendar)) / total))
    }

    /// Whole calendar days between two dates (start of day to start of day).
    public static func days(from a: Date, to b: Date, calendar: Calendar = .eventi) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }

    /// True when the event touches the given day.
    public static func event(_ e: Event, covers day: Date, calendar: Calendar = .eventi) -> Bool {
        let d = calendar.startOfDay(for: day)
        return calendar.startOfDay(for: e.start) <= d && d <= calendar.startOfDay(for: e.lastDate)
    }
}

extension Calendar {
    /// Gregorian calendar, weeks starting on Monday, current time zone.
    public static var eventi: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        c.locale = Locale(identifier: "it_IT")
        c.timeZone = .current
        return c
    }
}
