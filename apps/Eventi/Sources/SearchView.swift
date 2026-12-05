import SwiftUI
import EventiCore

/// Search over every event (past ones too): title, place, notes, category
/// and text fields. Without a query: categories as shortcuts.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @State private var query = ""
    @State private var category: UUID?

    var body: some View {
        let found = results()
        ScreenScroll {
            if query.isEmpty && category == nil {
                SectionTitle("Sfoglia per categoria")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Array(model.data.categories.enumerated()), id: \.element.id) { i, cat in
                        let tones = m3.tones(cat.colorHex)
                        Button { withAnimation(.m3Spatial) { category = cat.id } } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                ShapedIcon(icon: cat.icon, shape: ShapeSpec.forKey(cat.id.uuidString),
                                           fill: tones.accent, foreground: tones.onAccent, size: 52)
                                Text(cat.name).font(.m3TitleEmphasized).lineLimit(1).minimumScaleFactor(0.7)
                                Text(Format.events(model.data.eventCount(in: cat.id))).font(.m3LabelMedium).opacity(0.8)
                            }
                            .foregroundStyle(tones.onContainer)
                            .padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(tones.container, in: RowPosition.of(i % 2, count: 2).shape(big: 32, small: 14))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            } else {
                if let id = category, let cat = model.data.category(id) {
                    HStack {
                        CategoryChip(category: cat, selected: true) { withAnimation(.m3Spatial) { category = nil } }
                        Spacer()
                    }
                }
                if found.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "Nessun risultato",
                                   message: query.isEmpty ? "Nessun evento in questa categoria." : "Prova con un'altra parola: titolo, luogo, note o pettorale.")
                } else {
                    SectionTitle("Risultati", trailing: Format.events(found.count))
                    EventGroup(events: found)
                }
            }
        }
        .navigationTitle("Cerca")
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .searchable(text: $query, prompt: "Gare, luoghi, note…")
    }

    private func results() -> [Event] {
        var data = model.data
        if let category { data.events = data.events.filter { $0.categoryID == category } }
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            guard category != nil else { return [] }
            return EventQuery.upcoming(data.events, now: model.now) + EventQuery.past(data.events, now: model.now)
        }
        return EventQuery.search(query, in: data, now: model.now)
    }
}
