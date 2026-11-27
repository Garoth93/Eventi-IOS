import SwiftUI
import UniformTypeIdentifiers
import EventiCore

// MARK: - Surfaces

/// Material 3 card: tonal surface, large continuous corners.
struct M3Card<Content: View>: View {
    @Environment(\.m3) private var m3
    var color: Color?
    var padding: CGFloat
    var corner: CGFloat
    let content: Content

    init(color: Color? = nil, padding: CGFloat = 18, corner: CGFloat = 28, @ViewBuilder content: () -> Content) {
        self.color = color
        self.padding = padding
        self.corner = corner
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color ?? m3.surfaceContainerLow, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

struct SectionTitle: View {
    @Environment(\.m3) private var m3
    let title: String
    var trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.m3TitleLarge).foregroundStyle(m3.onSurface)
            Spacer()
            if let trailing {
                Text(trailing).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}

/// Screen background + scrolling column used by most screens.
struct ScreenScroll<Content: View>: View {
    @Environment(\.m3) private var m3
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
        }
        .background(m3.surface)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Buttons

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct PillButton: View {
    let title: String
    let icon: String
    let tones: Tones
    var filled = true
    var height: CGFloat = 56
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.m3TitleMedium)
            }
            .foregroundStyle(filled ? tones.onAccent : tones.onContainer)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(filled ? tones.accent : tones.container, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

struct Chip: View {
    @Environment(\.m3) private var m3
    let title: String
    var icon: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                } else if let icon {
                    Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                }
                Text(title).font(.m3LabelLarge)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(selected ? m3.onSecondaryContainer : m3.onSurfaceVariant)
            .background(selected ? m3.secondaryContainer : Color.clear, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : m3.outlineVariant, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.m3Effects, value: selected)
    }
}

/// Two-option segmented "connected button group" (M3 Expressive).
struct SegmentedPills<T: Hashable>: View {
    @Environment(\.m3) private var m3
    let options: [(T, String, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                let on = o.0 == selection
                Button {
                    withAnimation(.m3Spatial) { selection = o.0 }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: o.2).font(.system(size: 14, weight: .semibold))
                        Text(o.1).font(.m3LabelLarge)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(on ? m3.onPrimary : m3.onSurfaceVariant)
                    .background(on ? m3.primary : m3.surfaceContainerHigh,
                                in: RoundedRectangle(cornerRadius: on ? 22 : 10, style: .continuous))
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}

// MARK: - Toast

struct Toast: Identifiable, Equatable {
    enum Style { case success, info, error }
    let id = UUID()
    let message: String
    let icon: String
    let style: Style
}

struct ToastView: View {
    @Environment(\.m3) private var m3
    let toast: Toast

    var body: some View {
        let tones: Tones = {
            switch toast.style {
            case .success: return m3.successTones
            case .info: return m3.neutral
            case .error: return m3.errorTones
            }
        }()
        HStack(spacing: 10) {
            Image(systemName: toast.icon).font(.system(size: 15, weight: .bold))
            Text(toast.message).font(.m3LabelLarge)
        }
        .foregroundStyle(tones.onContainer)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(tones.container, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    @Environment(\.m3) private var m3
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            IconBadge(icon: icon, tones: m3.primaryTones, size: 88, cookie: true)
            Text(title).font(.m3TitleLarge).foregroundStyle(m3.onSurface)
            Text(message).font(.m3BodyMedium).foregroundStyle(m3.onSurfaceVariant).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
    }
}

// MARK: - Data pieces

struct StatTile: View {
    @Environment(\.m3) private var m3
    let value: String
    let label: String
    var icon: String?
    var tones: Tones?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tones?.accent ?? m3.primary)
            }
            Text(value)
                .font(.m3TitleLarge)
                .foregroundStyle(tones?.onContainer ?? m3.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(label).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tones?.container ?? m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct TagLabel: View {
    let text: String
    let icon: String?
    let tones: Tones

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text).font(.m3LabelSmall)
        }
        .foregroundStyle(tones.onContainer)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tones.container, in: Capsule())
    }
}

// MARK: - Events

/// Capsule with the days left / ago ("tra 12 g", "oggi", "5 g fa").
struct CountdownPill: View {
    @Environment(\.m3) private var m3
    let countdown: Countdown
    let tones: Tones

    var body: some View {
        let soon: Bool = {
            switch countdown {
            case .today, .ongoing: return true
            case .upcoming(let d): return d <= 7
            case .past: return false
            }
        }()
        Text(countdown.shortLabel)
            .font(.m3LabelLarge)
            .monospacedDigit()
            .foregroundStyle(countdown.isPast ? m3.onSurfaceVariant : (soon ? tones.onAccent : tones.onContainer))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(countdown.isPast ? m3.surfaceContainerHighest : (soon ? tones.accent : tones.container), in: Capsule())
    }
}

/// Event row of every list.
struct EventRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let event: Event
    var showCountdown = true

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        HStack(spacing: 14) {
            IconBadge(icon: cat.icon, tones: tones, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title.isEmpty ? cat.name : event.title)
                    .font(.m3TitleSmall).foregroundStyle(m3.onSurface).lineLimit(2)
                Text(detail(cat, countdown: countdown)).font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant).lineLimit(1)
            }
            Spacer(minLength: 8)
            if showCountdown { CountdownPill(countdown: countdown, tones: tones) }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(m3.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func detail(_ cat: EventCategory, countdown: Countdown) -> String {
        var parts = [Format.eventDate(event)]
        if cat.isRace {
            let race = RaceMath.info(event, category: cat)
            if countdown.isPast, let f = race.result {
                parts.append("⏱ \(RaceMath.formatDuration(f))")
            } else if let km = race.km {
                parts.append(RaceMath.distanceName(km) ?? "\(Format.number(km)) km")
            }
        }
        if !event.location.isEmpty { parts.append(event.location) }
        return parts.joined(separator: " · ")
    }
}

/// Horizontal category filter: "Tutte" plus one chip per category.
struct CategoryFilterBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3

    var body: some View {
        let selected = model.data.settings.filterCategoryIDs
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Tutte", icon: "square.grid.2x2", selected: selected.isEmpty) {
                    model.mutate(sync: false) { $0.settings.filterCategoryIDs = [] }
                }
                ForEach(model.data.categories) { cat in
                    CategoryChip(category: cat, selected: selected.contains(cat.id)) {
                        model.mutate(sync: false) { d in
                            if d.settings.filterCategoryIDs.contains(cat.id) {
                                d.settings.filterCategoryIDs.remove(cat.id)
                            } else {
                                d.settings.filterCategoryIDs.insert(cat.id)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Filter chip in the category color.
struct CategoryChip: View {
    @Environment(\.m3) private var m3
    let category: EventCategory
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let tones = m3.tones(category.colorHex)
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark" : category.icon).font(.system(size: 12, weight: .bold))
                Text(category.name).font(.m3LabelLarge).lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(selected ? tones.onContainer : m3.onSurfaceVariant)
            .background(selected ? tones.container : Color.clear, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : m3.outlineVariant, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.m3Effects, value: selected)
    }
}

/// Large floating action button (M3 Expressive extended FAB).
struct FAB: View {
    @Environment(\.m3) private var m3
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 20, weight: .bold))
                Text(title).font(.m3TitleMedium)
            }
            .foregroundStyle(m3.onPrimaryContainer)
            .padding(.horizontal, 22)
            .frame(height: 60)
            .background(m3.primaryContainer, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
    }
}

/// Plain file wrapper for `fileExporter` (backup JSON).
struct DataFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
