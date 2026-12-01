import EventKit
import CoreLocation
import SwiftUI
import UIKit
import EventiCore

/// One-way mirror app → iPhone calendar: every event is written in a
/// dedicated calendar called "Eventi" (created on the iCloud account when
/// there is one, so it also reaches the Mac and the Watch). Calendar events
/// carry the link `eventi://event/<id>`: that is how the app recognizes its
/// own entries, updates them and removes the ones deleted in the app.
/// Events added by hand to the "Eventi" calendar are never touched.
@MainActor
@Observable
final class CalendarSyncService {
    static let shared = CalendarSyncService()

    private(set) var status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    private(set) var isWorking = false
    private(set) var lastSyncAt: Date?
    private(set) var lastError: String?
    /// Name of the account that holds the calendar ("iCloud", "Sul mio iPhone").
    private(set) var calendarSource: String?

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var observer: NSObjectProtocol?
    /// Our own commits also post `EKEventStoreChanged`: ignore those.
    @ObservationIgnored private var lastCommitAt = Date.distantPast

    private enum Keys {
        static let calendarID = "calendarSync.calendarID"
    }

    private var model: AppModel { AppModel.shared }

    var hasAccess: Bool { status == .fullAccess }
    var isDenied: Bool { status == .denied || status == .restricted || status == .writeOnly }

    init() {
        // Edits made in the Calendar app (or by iCloud) → write our version back.
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated {
                let service = CalendarSyncService.shared
                guard Date().timeIntervalSince(service.lastCommitAt) > 5 else { return }
                service.schedule(delay: 3)
            }
        }
    }

    func refreshStatus() {
        status = EKEventStore.authorizationStatus(for: .event)
    }

    /// Asks for calendar access (full access is needed to create the
    /// dedicated calendar and to find our events again).
    func requestAccess() async -> Bool {
        do {
            let granted = try await store.requestFullAccessToEvents()
            refreshStatus()
            return granted
        } catch {
            refreshStatus()
            lastError = error.localizedDescription
            return false
        }
    }

    /// Turns the mirror on (asking for access) or off.
    func setEnabled(_ on: Bool) async {
        if on {
            if !hasAccess {
                guard await requestAccess() else {
                    lastError = "Accesso al Calendario negato: puoi concederlo da Impostazioni › App › Eventi › Calendari."
                    return
                }
            }
            model.mutate(sync: false) { $0.settings.calendarSync = true }
            await sync()
        } else {
            model.mutate(sync: false) { $0.settings.calendarSync = false }
        }
    }

    func schedule(delay: Double = 1.5) {
        guard model.data.settings.calendarSync, hasAccess else { return }
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    // MARK: Calendar

    private func findCalendar() -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: Keys.calendarID), let cal = store.calendar(withIdentifier: id) {
            return cal
        }
        let found = store.calendars(for: .event).first { $0.title == CalendarMirror.calendarTitle && $0.allowsContentModifications }
        if let found { UserDefaults.standard.set(found.calendarIdentifier, forKey: Keys.calendarID) }
        return found
    }

    private func createCalendar() throws -> EKCalendar {
        let sources = store.sources
        var candidates: [EKSource] = []
        if let icloud = sources.first(where: { $0.sourceType == .calDAV && $0.title.localizedCaseInsensitiveContains("icloud") }) {
            candidates.append(icloud)
        }
        if let def = store.defaultCalendarForNewEvents?.source, !candidates.contains(where: { $0.sourceIdentifier == def.sourceIdentifier }) {
            candidates.append(def)
        }
        if let local = sources.first(where: { $0.sourceType == .local }) { candidates.append(local) }
        var lastError: Error?
        for source in candidates {
            let cal = EKCalendar(for: .event, eventStore: store)
            cal.title = CalendarMirror.calendarTitle
            cal.cgColor = UIColor(Color(rgb: RGBColor(hex: model.data.settings.seedHex) ?? RGBColor(hex: Palette.defaultAccent)!)).cgColor
            cal.source = source
            do {
                try store.saveCalendar(cal, commit: true)
                UserDefaults.standard.set(cal.calendarIdentifier, forKey: Keys.calendarID)
                return cal
            } catch {
                lastError = error
            }
        }
        throw lastError ?? NSError(domain: "Eventi", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nessun account calendario disponibile."])
    }

    // MARK: Sync

    func sync() async {
        refreshStatus()
        guard model.data.settings.calendarSync, hasAccess, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let calendar = try findCalendar() ?? createCalendar()
            calendarSource = calendar.source?.title
            try write(into: calendar)
            lastSyncAt = Date()
            lastError = nil
        } catch {
            lastError = "Scrittura nel Calendario non riuscita: \(error.localizedDescription)"
        }
    }

    private func write(into calendar: EKCalendar) throws {
        let data = model.data
        let entries = CalendarMirror.entries(data)
        let wanted = Set(entries.map(\.eventID))

        // Our events already in the calendar, by app id.
        let range = CalendarMirror.scanRange(data)
        var existing: [UUID: EKEvent] = [:]
        var changed = false
        for (a, b) in CalendarMirror.chunks(start: range.start, end: range.end) {
            let predicate = store.predicateForEvents(withStart: a, end: b, calendars: [calendar])
            for ek in store.events(matching: predicate) {
                guard let url = ek.url, let id = Event.id(fromDeepLink: url) else { continue }
                if !wanted.contains(id) {
                    try store.remove(ek, span: .thisEvent, commit: false)
                    changed = true
                } else if let first = existing[id], first.eventIdentifier != ek.eventIdentifier {
                    // Duplicate (e.g. after a restore on another iPhone): keep one.
                    try store.remove(ek, span: .thisEvent, commit: false)
                    changed = true
                } else {
                    existing[id] = ek
                }
            }
        }

        for entry in entries {
            let ek = existing[entry.eventID] ?? EKEvent(eventStore: store)
            if apply(entry, to: ek, calendar: calendar) {
                try store.save(ek, span: .thisEvent, commit: false)
                changed = true
            }
        }
        if changed {
            lastCommitAt = Date()
            try store.commit()
        }
    }

    /// Copies the entry on the calendar event; false when nothing changed.
    private func apply(_ entry: CalendarEntry, to ek: EKEvent, calendar: EKCalendar) -> Bool {
        var changed = ek.calendar == nil || ek.calendar.calendarIdentifier != calendar.calendarIdentifier
        func set<T: Equatable>(_ current: T, _ new: T, _ assign: () -> Void) {
            if current != new { assign(); changed = true }
        }
        if changed { ek.calendar = calendar }
        set(ek.title ?? "", entry.title) { ek.title = entry.title }
        set(ek.isAllDay, entry.allDay) { ek.isAllDay = entry.allDay }
        // EventKit stores all-day events as 00:00…23:59:59: compare days only.
        let cal = Calendar.eventi
        let curStart: Date? = ek.startDate
        let curEnd: Date? = ek.endDate
        if entry.allDay {
            set(curStart.map { cal.startOfDay(for: $0) }, Optional(entry.start)) { ek.startDate = entry.start }
            set(curEnd.map { cal.startOfDay(for: $0) }, Optional(cal.startOfDay(for: entry.end))) { ek.endDate = entry.end }
        } else {
            set(curStart, Optional(entry.start)) { ek.startDate = entry.start }
            set(curEnd, Optional(entry.end)) { ek.endDate = entry.end }
        }
        if let p = entry.place {
            let current = ek.structuredLocation?.geoLocation?.coordinate
            let same = current.map { abs($0.latitude - p.latitude) < 1e-5 && abs($0.longitude - p.longitude) < 1e-5 } ?? false
            if !same || (ek.location ?? "") != entry.location {
                let loc = EKStructuredLocation(title: entry.location)
                loc.geoLocation = CLLocation(latitude: p.latitude, longitude: p.longitude)
                ek.structuredLocation = loc
                changed = true
            }
        } else {
            set(ek.location ?? "", entry.location) { ek.location = entry.location.isEmpty ? nil : entry.location }
        }
        set(ek.notes ?? "", entry.notes) { ek.notes = entry.notes }
        set(ek.url, Optional(entry.url)) { ek.url = entry.url }
        let currentAlarms = (ek.alarms ?? []).map(\.relativeOffset)
        let wantedAlarms = entry.alarmOffset.map { [$0] } ?? []
        set(currentAlarms, wantedAlarms) {
            ek.alarms = entry.alarmOffset.map { [EKAlarm(relativeOffset: $0)] }
        }
        return changed
    }

    /// Removes the "Eventi" calendar (and everything in it) from the iPhone.
    func deleteCalendar() async {
        guard hasAccess, let cal = findCalendar() else { return }
        do {
            try store.removeCalendar(cal, commit: true)
            UserDefaults.standard.removeObject(forKey: Keys.calendarID)
            calendarSource = nil
            lastSyncAt = nil
            if model.data.settings.calendarSync { model.mutate(sync: false) { $0.settings.calendarSync = false } }
            model.show("Calendario Eventi rimosso", icon: "calendar.badge.minus", style: .info)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
