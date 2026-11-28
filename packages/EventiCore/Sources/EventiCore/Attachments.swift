import Foundation

/// A file attached to an event (PDF, photo, any document). The bytes live in
/// `Application Support/Eventi/attachments/<storedName>` and never change:
/// replacing a file means removing it and adding a new one.
public struct Attachment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// Name shown to the user ("Iscrizione.pdf").
    public var name: String
    /// File name on disk and in the iCloud backup ("<uuid>.pdf").
    public var storedName: String
    public var size: Int
    public var addedAt: Date

    public init(id: UUID = UUID(), name: String, size: Int, addedAt: Date = Date()) {
        self.id = id
        let clean = AttachmentPlan.cleanName(name)
        self.name = clean
        self.storedName = AttachmentPlan.storedName(id: id, originalName: clean)
        self.size = size
        self.addedAt = addedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "File"
        storedName = try c.decodeIfPresent(String.self, forKey: .storedName) ?? AttachmentPlan.storedName(id: id, originalName: name)
        size = try c.decodeIfPresent(Int.self, forKey: .size) ?? 0
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date(timeIntervalSince1970: 0)
    }

    public var kind: AttachmentKind { AttachmentKind(fileName: name) }
}

public enum AttachmentKind: Equatable, Sendable {
    case pdf, image, video, audio, text, archive, other

    public init(fileName: String) {
        switch AttachmentPlan.fileExtension(fileName) {
        case "pdf": self = .pdf
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "tif", "tiff", "bmp": self = .image
        case "mov", "mp4", "m4v": self = .video
        case "m4a", "mp3", "wav", "aac": self = .audio
        case "txt", "rtf", "md", "csv", "doc", "docx", "pages", "xls", "xlsx", "numbers", "key", "ppt", "pptx": self = .text
        case "zip", "gpx", "fit", "tcx": self = .archive
        default: self = .other
        }
    }

    /// SF Symbol.
    public var icon: String {
        switch self {
        case .pdf: return "doc.richtext.fill"
        case .image: return "photo.fill"
        case .video: return "film.fill"
        case .audio: return "waveform"
        case .text: return "doc.text.fill"
        case .archive: return "doc.zipper"
        case .other: return "doc.fill"
        }
    }
}

public enum AttachmentPlan {
    public static let folderName = "attachments"
    /// Bigger files are refused (they would bloat the iCloud backup).
    public static let maxSize = 50 * 1_024 * 1_024

    /// Lowercased extension, "" when none.
    public static func fileExtension(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        let ext = name[name.index(after: dot)...].lowercased()
        return ext.count <= 10 && ext.allSatisfy({ $0.isLetter || $0.isNumber }) ? ext : ""
    }

    /// "<uuid>.<ext>": never collides, keeps the type for Quick Look.
    public static func storedName(id: UUID, originalName: String) -> String {
        let ext = fileExtension(originalName)
        return ext.isEmpty ? id.uuidString : "\(id.uuidString).\(ext)"
    }

    /// Display name without path separators or control characters.
    public static func cleanName(_ raw: String) -> String {
        let last = raw.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? raw
        let cleaned = String(last.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "File" : cleaned
    }

    /// Name for a photo picked from the library: "Foto 27-11-2026 1.heic".
    public static func photoName(index: Int, ext: String, date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd-MM-yyyy"
        let e = ext.isEmpty ? "jpg" : ext.lowercased()
        return "Foto \(f.string(from: date)) \(index).\(e)"
    }

    /// "820 KB", "3,4 MB".
    public static func formatSize(_ bytes: Int) -> String {
        if bytes < 1_024 { return "\(bytes) byte" }
        let kb = Double(bytes) / 1_024
        if kb < 1_024 { return "\(Int(kb.rounded())) KB" }
        return "\(Format.number(kb / 1_024, maxDecimals: 1)) MB"
    }

    /// Every attachment referenced by the data.
    public static func all(in data: AppData) -> [Attachment] {
        data.events.flatMap { e in e.values.values.flatMap { $0.files ?? [] } }
    }

    public static func storedNames(in data: AppData) -> Set<String> {
        Set(all(in: data).map(\.storedName))
    }

    /// Local files nobody points to any more (deleted events, removed
    /// attachments, editor cancelled after adding a file).
    public static func orphans(existing: [String], data: AppData) -> [String] {
        let used = storedNames(in: data)
        return existing.filter { !used.contains($0) && !$0.hasPrefix(".") }
    }

    /// Files to upload to iCloud: referenced ones not there yet.
    public static func missing(_ wanted: Set<String>, existing: [String]) -> [String] {
        let have = Set(existing.map(CloudBackupPlan.realName))
        return wanted.subtracting(have).sorted()
    }
}
