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
        let results = results()
        ScreenScroll {
            if query.isEmpty && category == nil {
                SectionTitle("Sfoglia per categoria")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(model.data.categories) { cat in
                        let tones = m3.tones(cat.colorHex)
                        Button { withAnimation(.m3Spatial) { category = cat.id } } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                IconBadge(icon: cat.icon, tones: tones, size: 40, filled: true)
                                Text(cat.name).font(.m3TitleSmall).lineLimit(1)
                                Text(Format.events(model.data.eventCount(in: cat.id))).font(.m3LabelMedium).opacity(0.8)
                            }
                            .foregroundStyle(tones.onContainer)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(tones.container, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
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
                if results.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "Nessun risultato",
                                   message: query.isEmpty ? "Nessun evento in questa categoria." : "Prova con un'altra parola: titolo, luogo, note o pettorale.")
                } else {
                    SectionTitle("Risultati", trailing: Format.events(results.count))
                    ForEach(results) { e in
                        NavigationLink(value: EventRoute(id: e.id)) { EventRow(event: e) }
                            .buttonStyle(PressableStyle())
                    }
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
