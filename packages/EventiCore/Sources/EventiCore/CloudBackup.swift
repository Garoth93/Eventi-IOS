import Foundation

/// Versioned backup file (JSON) with categories, events and settings.
public struct BackupFile: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let appName = "Eventi"

    public var version: Int
    public var app: String
    public var exportedAt: Date
    public var data: AppData

    public init(data: AppData, now: Date = Date()) {
        version = Self.currentVersion
        app = Self.appName
        exportedAt = now
        self.data = data
    }

    public func encoded(compact: Bool = true) throws -> Data {
        try JSONFileStore<BackupFile>.encoder(compact: compact).encode(self)
    }

    /// Attachment files the backup needs next to the JSON.
    public var attachmentNames: Set<String> { AttachmentPlan.storedNames(in: data) }

    public static func decode(_ data: Data) throws -> BackupFile {
        let file: BackupFile
        do {
            file = try JSONFileStore<BackupFile>.decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.unreadable
        }
        guard file.app == appName else { throw BackupError.wrongApp }
        guard file.version <= currentVersion else { throw BackupError.newerVersion }
        return file
    }
}

public enum BackupError: Error, Equatable, LocalizedError {
    case wrongApp
    case unreadable
    case newerVersion

    public var errorDescription: String? {
        switch self {
        case .wrongApp: return "Questo file non è un backup di Eventi."
        case .unreadable: return "Backup non leggibile."
        case .newerVersion: return "Il backup è stato creato da una versione più recente di Eventi: aggiorna l'app."
        }
    }
}

/// Automatic backups in iCloud Drive: shared container
/// `iCloud.com.garoth93.backup`, sub-folder "Eventi", visible in Files as
/// iCloud Drive › Backup › Eventi.
///
/// Files: `Eventi-backup-yyyy-MM-dd.json` (one per day, overwritten during
/// the day, the last `keepDaily` kept) and `Eventi-backup-latest.json`.
public enum CloudBackupPlan {
    public static let containerID = "iCloud.com.garoth93.backup"
    public static let folderName = "Eventi"
    public static let latestName = "Eventi-backup-latest.json"
    public static let prefix = "Eventi-backup-"
    public static let keepDaily = 30
    /// Attachments, uploaded once (they never change).
    public static let attachmentsFolder = "attachments"

    public struct Entry: Equatable, Sendable, Identifiable {
        public var id: String { name }
        public var name: String
        /// Day of the backup (nil for "latest").
        public var day: Date?
        public var isLatest: Bool { day == nil }

        public init(name: String, day: Date?) {
            self.name = name
            self.day = day
        }
    }

    private static func dayFormatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    public static func dailyName(for date: Date) -> String {
        "\(prefix)\(dayFormatter().string(from: date)).json"
    }

    /// iCloud placeholder of a file not downloaded yet: ".name.json.icloud".
    public static func realName(_ fileName: String) -> String {
        guard fileName.hasPrefix("."), fileName.hasSuffix(".icloud") else { return fileName }
        return String(fileName.dropFirst().dropLast(".icloud".count))
    }

    /// Backups found in the folder, newest first ("latest" on top).
    public static func entries(fromFileNames names: [String]) -> [Entry] {
        let f = dayFormatter()
        var latest: Entry?
        var daily: [Entry] = []
        for raw in Set(names.map(realName)) {
            if raw == latestName {
                latest = Entry(name: raw, day: nil)
            } else if raw.hasPrefix(prefix), raw.hasSuffix(".json") {
                let stamp = String(raw.dropFirst(prefix.count).dropLast(5))
                if let d = f.date(from: stamp) { daily.append(Entry(name: raw, day: d)) }
            }
        }
        daily.sort { $0.day! > $1.day! }
        return (latest.map { [$0] } ?? []) + daily
    }

    /// Daily files beyond the newest `keep`.
    public static func namesToPrune(_ names: [String], keep: Int = keepDaily) -> [String] {
        let daily = entries(fromFileNames: names).filter { !$0.isLatest }
        return daily.count > keep ? daily[keep...].map(\.name) : []
    }

    /// Fingerprint of what a backup contains, not of when it was made: an
    /// unchanged fingerprint means no new backup is needed.
    public static func fingerprint(_ backup: BackupFile) -> String {
        var b = backup
        b.exportedAt = Date(timeIntervalSince1970: 0)
        b.data.revision = 0
        guard let data = try? JSONFileStore<BackupFile>.encoder(compact: true).encode(b) else { return "" }
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            h ^= UInt64(byte)
            h = h &* 0x100_0000_01b3
        }
        return String(h, radix: 16) + "-" + String(data.count)
    }
}
