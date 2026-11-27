import Foundation

/// Days of a month laid out in weeks (Monday first), with the leading and
/// trailing days of the nearby months to fill the grid.
public struct MonthGrid: Equatable, Sendable {
    public struct Day: Equatable, Hashable, Sendable, Identifiable {
        public var id: Date { date }
        public let date: Date
        public let number: Int
        public let inMonth: Bool
    }

    public let month: Date
    public let weeks: [[Day]]

    public init(month: Date, calendar: Calendar = .eventi) {
        let first = MonthGrid.startOfMonth(month, calendar: calendar)
        self.month = first
        let weekday = calendar.component(.weekday, from: first)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let cells = Int((Double(lead + count) / 7).rounded(.up)) * 7
        var days: [Day] = []
        for i in 0..<cells {
            guard let d = calendar.date(byAdding: .day, value: i - lead, to: first) else { continue }
            days.append(Day(date: d, number: calendar.component(.day, from: d), inMonth: i >= lead && i < lead + count))
        }
        weeks = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
    }

    public static func startOfMonth(_ date: Date, calendar: Calendar = .eventi) -> Date {
        let c = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: c) ?? calendar.startOfDay(for: date)
    }

    public static func adding(months: Int, to month: Date, calendar: Calendar = .eventi) -> Date {
        calendar.date(byAdding: .month, value: months, to: startOfMonth(month, calendar: calendar)) ?? month
    }

    /// Weekday initials in grid order: L M M G V S D.
    public static func weekdaySymbols(calendar: Calendar = .eventi) -> [String] {
        let it = ["D", "L", "M", "M", "G", "V", "S"] // Sunday first, like Calendar.weekday - 1
        return (0..<7).map { it[(calendar.firstWeekday - 1 + $0) % 7] }
    }
}
