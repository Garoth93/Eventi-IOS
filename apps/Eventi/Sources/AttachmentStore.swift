import Foundation
import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers
import EventiCore

/// Attachment files on disk: `Application Support/Eventi/attachments/`.
/// Files are immutable; unused ones are removed when the app starts.
enum AttachmentStore {
    static var folder: URL {
        let url = AppFiles.support.appendingPathComponent(AttachmentPlan.folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(_ a: Attachment) -> URL { folder.appendingPathComponent(a.storedName) }

    static func exists(_ a: Attachment) -> Bool { FileManager.default.fileExists(atPath: url(a).path) }

    enum ImportError: LocalizedError {
        case tooBig(String)
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .tooBig(let n): return "«\(n)» supera \(AttachmentPlan.formatSize(AttachmentPlan.maxSize)): non è stato allegato."
            case .unreadable(let n): return "Non riesco a leggere «\(n)»."
            }
        }
    }

    /// Copies a file chosen with the document picker (security-scoped URL).
    static func importFile(at source: URL) throws -> Attachment {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let name = source.lastPathComponent
        let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= AttachmentPlan.maxSize else { throw ImportError.tooBig(name) }
        let a = Attachment(name: name, size: size)
        var coordError: NSError?
        var copyError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: source, options: .forUploading, error: &coordError) { readable in
            do { try FileManager.default.copyItem(at: readable, to: url(a)) } catch { copyError = error }
        }
        if coordError != nil || copyError != nil { throw ImportError.unreadable(name) }
        var out = a
        out.size = (try? url(a).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? size
        return out
    }

    /// Saves bytes (photo from the library).
    static func importData(_ data: Data, name: String) throws -> Attachment {
        guard data.count <= AttachmentPlan.maxSize else { throw ImportError.tooBig(name) }
        let a = Attachment(name: name, size: data.count)
        try data.write(to: url(a), options: .atomic)
        return a
    }

    static func delete(_ names: [String]) {
        for n in names { try? FileManager.default.removeItem(at: folder.appendingPathComponent(n)) }
    }

    /// Removes files no event refers to any more.
    static func pruneOrphans(_ data: AppData) {
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        delete(AttachmentPlan.orphans(existing: existing, data: data))
    }
}

// MARK: - Views

/// Editor of an attachments field: list with remove, plus "Foto" and "File".
struct AttachmentsInput: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let field: FieldDefinition
    @Binding var files: [Attachment]
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickFiles = false
    @State private var importing = false
    @State private var preview: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: field.kind.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
                Text(field.name).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if importing { ShapeLoader(color: m3.primary, size: 22) }
            }
            ForEach(files) { a in
                HStack(spacing: 10) {
                    AttachmentThumb(attachment: a, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.name).font(.subheadline).lineLimit(1)
                        Text(AttachmentPlan.formatSize(a.size)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        withAnimation(.m3Effects) { files.removeAll { $0.id == a.id } }
                    } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 20)).foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Rimuovi \(a.name)")
                }
                .contentShape(Rectangle())
                .onTapGesture { preview = AttachmentStore.url(a) }
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $photoItems, maxSelectionCount: 20, matching: .any(of: [.images, .videos])) {
                    Label("Foto", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button { pickFiles = true } label: {
                    Label("File / PDF", systemImage: "doc.badge.plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .disabled(importing)
        }
        .padding(.vertical, 4)
        .fileImporter(isPresented: $pickFiles, allowedContentTypes: [.pdf, .image, .item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            var errors: [String] = []
            for u in urls {
                do { files.append(try AttachmentStore.importFile(at: u)) } catch { errors.append(error.localizedDescription) }
            }
            if !errors.isEmpty { model.errorMessage = errors.joined(separator: "\n") }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            importing = true
            Task {
                var errors: [String] = []
                for item in items {
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let name = AttachmentPlan.photoName(index: files.count + 1, ext: ext)
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw AttachmentStore.ImportError.unreadable(name) }
                        let a = try AttachmentStore.importData(data, name: name)
                        files.append(a)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
                photoItems = []
                importing = false
                if !errors.isEmpty { model.errorMessage = errors.joined(separator: "\n") }
            }
        }
        .quickLookPreview($preview)
    }
}

/// Thumbnail: the photo itself, else an icon by file type.
struct AttachmentThumb: View {
    @Environment(\.m3) private var m3
    let attachment: Attachment
    var size: CGFloat = 48
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                m3.surfaceContainerHighest
                Image(systemName: AttachmentStore.exists(attachment) ? attachment.kind.icon : "icloud.and.arrow.down")
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(attachment.kind == .pdf ? m3.error : m3.onSurfaceVariant)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        .task(id: attachment.id) {
            guard attachment.kind == .image else { return }
            let url = AttachmentStore.url(attachment)
            let side = size * 3
            image = await Task.detached(priority: .utility) { () -> UIImage? in
                guard let full = UIImage(contentsOfFile: url.path) else { return nil }
                return full.preparingThumbnail(of: CGSize(width: side, height: side))
            }.value
        }
    }
}

/// Attachments in the event detail: tap to open (Quick Look), share.
struct AttachmentsList: View {
    @Environment(\.m3) private var m3
    let field: FieldDefinition
    let files: [Attachment]
    @State private var preview: URL?

    var body: some View {
        let urls = files.filter(AttachmentStore.exists).map(AttachmentStore.url)
        VStack(alignment: .leading, spacing: 8) {
            Text(field.name).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
            ForEach(files) { a in
                HStack(spacing: 12) {
                    AttachmentThumb(attachment: a, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.m3TitleSmall).foregroundStyle(m3.onSurface).lineLimit(2)
                        Text(AttachmentStore.exists(a) ? AttachmentPlan.formatSize(a.size) : "Non ancora scaricato da iCloud")
                            .font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant)
                    }
                    Spacer(minLength: 4)
                    if AttachmentStore.exists(a) {
                        ShareLink(item: AttachmentStore.url(a)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold))
                        }
                        .accessibilityLabel("Condividi \(a.name)")
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { if AttachmentStore.exists(a) { preview = AttachmentStore.url(a) } }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .quickLookPreview($preview, in: urls)
    }
}
