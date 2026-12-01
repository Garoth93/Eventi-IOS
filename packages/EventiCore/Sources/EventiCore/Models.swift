import Foundation

// MARK: - Category fields

/// Type of an extra field of a category.
public enum FieldKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case text, number, duration, date, link, attachments

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .text: return "Testo"
        case .number: return "Numero"
        case .duration: return "Tempo (h:mm:ss)"
        case .date: return "Data"
        case .link: return "Link"
        case .attachments: return "Allegati (PDF, foto, file)"
        }
    }

    public var icon: String {
        switch self {
        case .text: return "textformat"
        case .number: return "number"
        case .duration: return "stopwatch"
        case .date: return "calendar"
        case .link: return "link"
        case .attachments: return "paperclip"
        }
    }
}

/// Meaning of a field the app knows how to use (race distance, times…).
/// Fields created by the user have no role.
public enum FieldRole: String, Codable, Sendable {
    case distance, targetTime, bib, signupLink, finalTime
}

/// Extra field of a category ("Distanza", "Pettorale", …).
public struct FieldDefinition: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: FieldKind
    /// Shown after numbers ("km"); empty for none.
    public var unit: String
    /// Filled in once the event is over (e.g. the real race time).
    public var afterEvent: Bool
    public var role: FieldRole?

    public init(id: UUID = UUID(), name: String, kind: FieldKind, unit: String = "", afterEvent: Bool = false, role: FieldRole? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.unit = unit
        self.afterEvent = afterEvent
        self.role = role
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = (try? c.decodeIfPresent(FieldKind.self, forKey: .kind)) ?? .text
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        afterEvent = try c.decodeIfPresent(Bool.self, forKey: .afterEvent) ?? false
        role = try? c.decodeIfPresent(FieldRole.self, forKey: .role)
    }
}

/// Value of an extra field. Text and links use `text`, numbers and
/// durations (seconds) use `number`, dates use `date`, attachments `files`.
public struct FieldValue: Codable, Equatable, Hashable, Sendable {
    public var text: String?
    public var number: Double?
    public var date: Date?
    public var files: [Attachment]?

    public init(text: String? = nil, number: Double? = nil, date: Date? = nil, files: [Attachment]? = nil) {
        self.text = text
        self.number = number
        self.date = date
        self.files = files
    }

    public static func files(_ f: [Attachment]) -> FieldValue { FieldValue(files: f) }

    public static func text(_ s: String) -> FieldValue { FieldValue(text: s) }
    public static func number(_ n: Double) -> FieldValue { FieldValue(number: n) }
    public static func date(_ d: Date) -> FieldValue { FieldValue(date: d) }

    public var isEmpty: Bool {
        (text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) && number == nil && date == nil
            && (files?.isEmpty ?? true)
    }
}

// MARK: - Category

public struct EventCategory: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// "#rrggbb".
    public var colorHex: String
    /// SF Symbol name.
    public var icon: String
    public var fields: [FieldDefinition]

    public init(id: UUID = UUID(), name: String, colorHex: String, icon: String, fields: [FieldDefinition] = []) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.icon = icon
        self.fields = fields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? Palette.defaultAccent
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "calendar"
        fields = try c.decodeIfPresent([FieldDefinition].self, forKey: .fields) ?? []
    }

    public func field(_ role: FieldRole) -> FieldDefinition? { fields.first { $0.role == role } }

    /// True when the category has the race fields (distance + a time).
    public var isRace: Bool { field(.distance) != nil && (field(.targetTime) != nil || field(.finalTime) != nil) }
}

// MARK: - Event

public struct Event: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var categoryID: UUID
    public var start: Date
    /// Last day (all-day) or end time; nil = single day / no end.
    public var end: Date?
    public var allDay: Bool
    public var location: String
    public var notes: String
    /// Extra field values, keyed by `FieldDefinition.id.uuidString`.
    public var values: [String: FieldValue]
    public var createdAt: Date
    public var updatedAt: Date
    /// Coordinates of `location`, found once and kept (map, offline).
    public var place: GeoPlace?

    public init(id: UUID = UUID(), title: String, categoryID: UUID, start: Date, end: Date? = nil, allDay: Bool = true,
                location: String = "", notes: String = "", values: [String: FieldValue] = [:], now: Date = Date()) {
        self.id = id
        self.title = title
        self.categoryID = categoryID
        self.start = start
        self.end = end
        self.allDay = allDay
        self.location = location
        self.notes = notes
        self.values = values
        self.createdAt = now
        self.updatedAt = now
        self.place = nil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        categoryID = try c.decode(UUID.self, forKey: .categoryID)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        allDay = try c.decodeIfPresent(Bool.self, forKey: .allDay) ?? true
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        values = try c.decodeIfPresent([String: FieldValue].self, forKey: .values) ?? [:]
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? start
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        place = try? c.decodeIfPresent(GeoPlace.self, forKey: .place)
    }

    public func value(_ field: FieldDefinition) -> FieldValue? {
        guard let v = values[field.id.uuidString], !v.isEmpty else { return nil }
        return v
    }

    public mutating func set(_ value: FieldValue?, for field: FieldDefinition) {
        if let value, !value.isEmpty { values[field.id.uuidString] = value } else { values[field.id.uuidString] = nil }
    }

    /// Last moment of the event (end, or start).
    public var lastDate: Date { max(end ?? start, start) }

    /// Link to open this event in the app (also stored on the calendar event).
    public var deepLink: URL { URL(string: "eventi://event/\(id.uuidString)")! }

    public static func id(fromDeepLink url: URL) -> UUID? {
        guard url.scheme == "eventi", url.host == "event" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }
}

// MARK: - Settings and data

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: return "Automatico"
        case .light: return "Chiaro"
        case .dark: return "Scuro"
        }
    }
}

/// Alert added to the events written in the iPhone calendar.
public enum CalendarAlarm: String, Codable, CaseIterable, Sendable {
    case none, dayOf, oneDay, twoDays, oneWeek

    public var title: String {
        switch self {
        case .none: return "Nessuno"
        case .dayOf: return "Il giorno stesso"
        case .oneDay: return "1 giorno prima"
        case .twoDays: return "2 giorni prima"
        case .oneWeek: return "1 settimana prima"
        }
    }

    /// Offset from the event start (seconds, negative = before). All-day
    /// events start at midnight: their alerts ring at 9:00.
    public func offset(allDay: Bool) -> TimeInterval? {
        let days: Double
        switch self {
        case .none: return nil
        case .dayOf: days = 0
        case .oneDay: days = 1
        case .twoDays: days = 2
        case .oneWeek: days = 7
        }
        if allDay { return -days * 86_400 + 9 * 3_600 }
        return days == 0 ? -2 * 3_600 : -days * 86_400
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var appearance: Appearance = .system
    public var seedHex: String = Palette.defaultAccent
    /// Summary: also show past events ("X giorni fa").
    public var showPast: Bool = false
    /// Summary / calendar filter; empty = every category.
    public var filterCategoryIDs: Set<UUID> = []
    /// Write the events into the "Eventi" calendar of the iPhone.
    public var calendarSync: Bool = false
    public var calendarAlarm: CalendarAlarm = .oneDay
    public var cloudBackup: Bool = true
    /// Map tab: which events, satellite or standard map, season route.
    public var mapFilter: MapFilter = .upcoming
    public var mapSatellite: Bool = true
    public var mapRoute: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        appearance = (try? c.decodeIfPresent(Appearance.self, forKey: .appearance)) ?? d.appearance
        seedHex = try c.decodeIfPresent(String.self, forKey: .seedHex) ?? d.seedHex
        showPast = try c.decodeIfPresent(Bool.self, forKey: .showPast) ?? d.showPast
        filterCategoryIDs = try c.decodeIfPresent(Set<UUID>.self, forKey: .filterCategoryIDs) ?? d.filterCategoryIDs
        calendarSync = try c.decodeIfPresent(Bool.self, forKey: .calendarSync) ?? d.calendarSync
        calendarAlarm = (try? c.decodeIfPresent(CalendarAlarm.self, forKey: .calendarAlarm)) ?? d.calendarAlarm
        cloudBackup = try c.decodeIfPresent(Bool.self, forKey: .cloudBackup) ?? d.cloudBackup
        mapFilter = (try? c.decodeIfPresent(MapFilter.self, forKey: .mapFilter)) ?? d.mapFilter
        mapSatellite = try c.decodeIfPresent(Bool.self, forKey: .mapSatellite) ?? d.mapSatellite
        mapRoute = try c.decodeIfPresent(Bool.self, forKey: .mapRoute) ?? d.mapRoute
    }
}

public struct AppData: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int = AppData.currentVersion
    public var categories: [EventCategory] = []
    public var events: [Event] = []
    public var settings = Settings()
    /// Increased at every change (not part of the backup fingerprint).
    public var revision: Int = 0

    public init(categories: [EventCategory] = [], events: [Event] = [], settings: Settings = Settings()) {
        self.categories = categories
        self.events = events
        self.settings = settings
    }

    /// Data of a fresh install: the preset categories, no events.
    public static func initial() -> AppData { AppData(categories: Presets.categories) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? AppData.currentVersion
        categories = try c.decodeIfPresent([EventCategory].self, forKey: .categories) ?? []
        events = try c.decodeIfPresent([Event].self, forKey: .events) ?? []
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 0
    }

    public func category(_ id: UUID) -> EventCategory? { categories.first { $0.id == id } }

    /// Category of an event; falls back to the first one (or a neutral placeholder).
    public func category(of event: Event) -> EventCategory {
        category(event.categoryID) ?? categories.first ?? EventCategory(id: event.categoryID, name: "Senza categoria", colorHex: "#546e7a", icon: "calendar")
    }

    public func event(_ id: UUID) -> Event? { events.first { $0.id == id } }

    public var isEmpty: Bool { events.isEmpty }
}
