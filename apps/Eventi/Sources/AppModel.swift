import SwiftUI
import EventiCore

enum AppTab: Hashable {
    case summary, calendar, map, settings, search
}

/// Where the app keeps its data (Application Support, not visible in Files).
enum AppFiles {
    static var support: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Eventi", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var data: URL { support.appendingPathComponent("eventi-data.json") }
}

/// Request to open the event editor (new event, or an existing one).
struct EditorRequest: Identifiable {
    let id = UUID()
    var event: Event?
    var day: Date?
    var categoryID: UUID?
}

/// App state: the data, the selected tab and the sheets. Every change goes
/// through `mutate`, which saves (debounced), schedules the iCloud backup
/// and the write to the iPhone calendar.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var data = AppData.initial()
    private(set) var isLoaded = false
    var tab: AppTab = .summary
    var editor: EditorRequest?
    /// Event opened from a deep link (eventi://event/<id>) or from search.
    var openedEventID: UUID?
    /// Event to fly to when the Map tab opens.
    var mapFocusID: UUID?
    /// Navigation of the Map tab (the event sheet pushes the detail here).
    var mapPath: [EventRoute] = []
    var toast: Toast?
    var errorMessage: String?
    /// "Now", refreshed when the app comes back to the foreground and at midnight.
    private(set) var now = Date()

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var midnightTask: Task<Void, Never>?
    @ObservationIgnored private let store = JSONFileStore<AppData>(url: AppFiles.data)

    init() {
        load()
    }

    // MARK: Persistence

    private func load() {
        do {
            if let saved = try store.load() {
                data = saved
                if data.categories.isEmpty { data.categories = Presets.categories }
            }
        } catch {
            // Never overwrite a file we could not read: keep a copy aside.
            let aside = AppFiles.support.appendingPathComponent("eventi-data-unreadable-\(Format.isoDay(Date())).json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.copyItem(at: AppFiles.data, to: aside)
            errorMessage = "I dati salvati non sono leggibili: ne ho messo una copia da parte. Puoi ripristinare un backup da Impostazioni."
            isLoaded = true
            return
        }
        isLoaded = true
        AttachmentStore.pruneOrphans(data)
    }

    /// Single entry point for changes. `sync: false` for UI-only state
    /// (filters, toggles) that the calendar does not care about.
    func mutate(sync: Bool = true, _ change: (inout AppData) -> Void) {
        change(&data)
        data.revision += 1
        scheduleSave()
        CloudBackupService.shared.schedule()
        if sync {
            CalendarSyncService.shared.schedule()
            GeocodingService.shared.schedule()
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = data
        let store = self.store
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            do { try store.save(snapshot) } catch {
                await MainActor.run { AppModel.shared.show("Salvataggio non riuscito", icon: "exclamationmark.triangle.fill", style: .error) }
            }
        }
    }

    /// Writes immediately (app going to background).
    func saveNow() {
        saveTask?.cancel()
        try? store.save(data)
    }

    // MARK: Lifecycle

    func setActive(_ active: Bool) {
        if active {
            now = Date()
            scheduleMidnightRefresh()
            CalendarSyncService.shared.refreshStatus()
            CalendarSyncService.shared.schedule(delay: 1)
            GeocodingService.shared.schedule()
            Task { await CloudBackupService.shared.offerRestoreIfNeeded() }
        } else {
            saveNow()
            Task { await CloudBackupService.shared.backup(force: false) }
            BackgroundRefresh.schedule()
        }
    }

    /// Countdowns change at midnight: refresh `now` then.
    private func scheduleMidnightRefresh() {
        midnightTask?.cancel()
        let cal = Calendar.eventi
        guard let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) else { return }
        let wait = max(1, midnight.timeIntervalSinceNow + 1)
        midnightTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.now = Date()
            self?.scheduleMidnightRefresh()
        }
    }

    // MARK: Events

    func save(_ event: Event) {
        let isNew = data.event(event.id) == nil
        mutate { $0.upsert(event) }
        show(isNew ? "Evento aggiunto" : "Evento salvato", icon: "checkmark.circle.fill")
    }

    func delete(_ event: Event) {
        mutate { $0.deleteEvent(event.id) }
        AttachmentStore.pruneOrphans(data)
        if openedEventID == event.id { openedEventID = nil }
        show("Evento eliminato", icon: "trash.fill", style: .info)
    }

    /// Next edition of an event (same day next year), to edit before saving.
    func nextYearCopy(_ event: Event) -> Event {
        data.duplicate(event, years: 1)
    }

    func newEvent(day: Date? = nil, categoryID: UUID? = nil) {
        editor = EditorRequest(event: nil, day: day, categoryID: categoryID)
    }

    /// Events after the category filter of the summary/calendar.
    var filteredEvents: [Event] {
        EventQuery.filter(data.events, categories: data.settings.filterCategoryIDs)
    }

    // MARK: Deep links

    func handle(url: URL) {
        guard let id = Event.id(fromDeepLink: url), data.event(id) != nil else { return }
        tab = .summary
        openedEventID = id
    }

    // MARK: Backup and restore

    func restore(_ file: BackupFile) {
        mutate { $0.restore(file) }
        show("Backup ripristinato", icon: "arrow.counterclockwise.circle.fill")
    }

    func backupData() throws -> Data {
        try BackupFile(data: data).encoded(compact: false)
    }

    func restoreBackup(from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let file = try BackupFile.decode(try Data(contentsOf: url))
            restore(file)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func deleteAllData() {
        let keepSettings = data.settings
        mutate { d in
            d = AppData.initial()
            d.settings = keepSettings
            d.settings.filterCategoryIDs = []
        }
        AttachmentStore.pruneOrphans(data)
        show("Dati eliminati", icon: "trash.fill", style: .info)
    }

    // MARK: Toast

    func show(_ message: String, icon: String = "checkmark.circle.fill", style: Toast.Style = .success) {
        toast = Toast(message: message, icon: icon, style: style)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
