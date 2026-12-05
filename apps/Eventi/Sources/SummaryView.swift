import SwiftUI
import EventiCore

/// Dashboard: next event with a big countdown, a few numbers, the category
/// filter and the upcoming events; past ones with the "Storico" toggle.
struct SummaryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3

    var body: some View {
        let events = model.filteredEvents
        let upcoming = EventQuery.upcoming(events, now: model.now)
        let past = EventQuery.past(events, now: model.now)
        let showPast = model.data.settings.showPast
        ScreenScroll {
            if let next = upcoming.first {
                NavigationLink(value: EventRoute(id: next.id)) {
                    BibHero(event: next)
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 6)
            } else {
                EmptyBib()
            }

            scoreboard(events)

            HStack(alignment: .bottom) {
                CategoryFilterBar()
                Button {
                    withAnimation(.snappy) { model.mutate(sync: false) { $0.settings.showPast.toggle() } }
                } label: {
                    Label(showPast ? "STORICO ✓" : "STORICO", systemImage: "clock.arrow.circlepath")
                        .font(.tag(11)).tracking(1.2)
                        .foregroundStyle(showPast ? Color.paper : Color.ink)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(showPast ? Color.ink : Color.clear)
                        .overlay(Rectangle().strokeBorder(Color.ink, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showPast ? "Nascondi gli eventi passati" : "Mostra gli eventi passati")
            }
            .padding(.top, 6)

            if upcoming.count > 1 {
                ForEach(EventQuery.groupedByMonth(Array(upcoming.dropFirst()))) { group in
                    SectionTitle(Format.monthYear(group.month), trailing: Format.events(group.events.count))
                    EventGroup(events: group.events) { e in AnyView(rowMenu(e)) }
                }
            } else if !upcoming.isEmpty {
                Text("Nessun altro evento in programma.")
                    .font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(Color.inkSoft)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }

            if showPast {
                SectionTitle("Storico", trailing: Format.events(past.count))
                if past.isEmpty {
                    Text("Nessun evento passato.").font(.system(size: 13, design: .monospaced)).foregroundStyle(Color.inkSoft).padding(.horizontal, 4)
                }
                EventGroup(events: past) { e in AnyView(rowMenu(e)) }
            }
            Color.clear.frame(height: 90)
        }
        .navigationTitle("Eventi")
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .overlay(alignment: .bottomTrailing) { StampFAB() }
    }

    private func scoreboard(_ events: [Event]) -> some View {
        let s = SummaryStats(data: model.data, events: events, now: model.now)
        var cells: [(value: String, label: String)] = [("\(s.upcoming)", "in programma"), ("\(s.next30Days)", "entro 30 gg")]
        if s.racesThisYear > 0 {
            cells.append(("\(s.racesDoneThisYear)/\(s.racesThisYear)", "gare \(Calendar.eventi.component(.year, from: model.now))"))
            if s.kmRacedThisYear > 0 { cells.append((Format.number(s.kmRacedThisYear, maxDecimals: 0), "km corsi")) }
        }
        return ScoreStrip(cells: cells)
    }

    @ViewBuilder
    private func rowMenu(_ e: Event) -> some View {
        Button("Modifica", systemImage: "pencil") { model.editor = EditorRequest(event: e) }
        Button("Duplica per l'anno prossimo", systemImage: "plus.square.on.square") {
            model.editor = EditorRequest(event: model.nextYearCopy(e))
        }
        Button("Elimina", systemImage: "trash", role: .destructive) { model.delete(e) }
    }
}

/// No upcoming event: an empty bib.
private struct EmptyBib: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CheckerStrip().padding(.horizontal, -22)
            Text("--").font(.bib(110)).foregroundStyle(Color.bibInk.opacity(0.25))
            Text("NESSUN EVENTO IN PROGRAMMA").font(.poster(24)).foregroundStyle(Color.bibInk)
            Text("Premi + NUOVO per aggiungere la prossima gara o un appuntamento: qui vedrai quanti giorni mancano.")
                .font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(Color.bibInk.opacity(0.6))
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bibPaper)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 14, y: 6)
    }
}
