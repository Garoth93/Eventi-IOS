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
                    NextEventHero(event: next)
                }
                .buttonStyle(PressableStyle())
            } else {
                EmptyHero()
            }

            statsRow(events)

            CategoryFilterBar()
                .padding(.top, 4)

            Toggle(isOn: Binding(
                get: { model.data.settings.showPast },
                set: { v in withAnimation(.m3Spatial) { model.mutate(sync: false) { $0.settings.showPast = v } } }
            )) {
                Label("Mostra storico", systemImage: "clock.arrow.circlepath")
                    .font(.m3TitleSmall)
                    .foregroundStyle(m3.onSurface)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            if upcoming.count > 1 {
                ForEach(EventQuery.groupedByMonth(Array(upcoming.dropFirst()))) { group in
                    SectionTitle(Format.monthYear(group.month).capitalized, trailing: Format.events(group.events.count))
                    ForEach(group.events) { e in
                        NavigationLink(value: EventRoute(id: e.id)) { EventRow(event: e) }
                            .buttonStyle(PressableStyle())
                            .contextMenu { rowMenu(e) }
                    }
                }
            } else if !upcoming.isEmpty {
                Text("Nessun altro evento in programma.")
                    .font(.m3BodyMedium).foregroundStyle(m3.onSurfaceVariant)
                    .padding(.horizontal, 4)
            }

            if showPast {
                SectionTitle("Storico", trailing: Format.events(past.count))
                if past.isEmpty {
                    Text("Nessun evento passato.").font(.m3BodyMedium).foregroundStyle(m3.onSurfaceVariant).padding(.horizontal, 4)
                }
                ForEach(past) { e in
                    NavigationLink(value: EventRoute(id: e.id)) { EventRow(event: e) }
                        .buttonStyle(PressableStyle())
                        .contextMenu { rowMenu(e) }
                }
            }
            Color.clear.frame(height: 72)
        }
        .navigationTitle("Eventi")
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .overlay(alignment: .bottomTrailing) {
            FAB(title: "Nuovo", icon: "plus") { model.newEvent() }
                .padding(.trailing, 18)
                .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func statsRow(_ events: [Event]) -> some View {
        let s = SummaryStats(data: model.data, events: events, now: model.now)
        HStack(spacing: 10) {
            StatTile(value: "\(s.upcoming)", label: "in programma", icon: "calendar.badge.clock", tones: m3.primaryTones)
            StatTile(value: "\(s.next30Days)", label: "nei prossimi 30 giorni", icon: "hourglass", tones: m3.tertiaryTones)
            if s.racesThisYear > 0 {
                StatTile(value: "\(s.racesDoneThisYear)/\(s.racesThisYear)",
                         label: s.kmRacedThisYear > 0 ? "gare · \(Format.number(s.kmRacedThisYear, maxDecimals: 1)) km" : "gare quest'anno",
                         icon: "medal.fill", tones: m3.tones(Presets.raceCategory.colorHex))
            }
        }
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

/// Big card of the next event: days left in display type.
struct NextEventHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let event: Event

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        let hero = countdown.hero
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                IconBadge(icon: cat.icon, tones: tones, size: 40, cookie: true, filled: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("PROSSIMO").font(.m3LabelSmall).tracking(1.4)
                    Text(cat.name).font(.m3LabelLarge)
                }
                .foregroundStyle(tones.onContainer.opacity(0.85))
                Spacer()
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(hero.value)
                    .font(.system(size: hero.value.count > 4 ? 64 : 96, weight: .black, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Text(hero.caption).font(.m3TitleLarge)
            }
            .foregroundStyle(tones.onContainer)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title.isEmpty ? cat.name : event.title)
                    .font(.m3HeadlineSmall).foregroundStyle(tones.onContainer).lineLimit(2)
                Text(Format.eventDate(event) + (event.location.isEmpty ? "" : " · \(event.location)"))
                    .font(.m3BodyMedium).foregroundStyle(tones.onContainer.opacity(0.8)).lineLimit(2)
            }
            if cat.isRace {
                let race = RaceMath.info(event, category: cat)
                HStack(spacing: 6) {
                    if let km = race.km { TagLabel(text: RaceMath.distanceName(km) ?? "\(Format.number(km)) km", icon: "ruler", tones: m3.neutral) }
                    if let t = race.target { TagLabel(text: RaceMath.formatDuration(t), icon: "target", tones: m3.neutral) }
                    if let p = race.targetPace { TagLabel(text: RaceMath.formatPace(p), icon: "speedometer", tones: m3.neutral) }
                    if let b = race.bib { TagLabel(text: "#\(b)", icon: "number", tones: m3.neutral) }
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                ExpressiveShape(corner: 40).fill(tones.container)
                CookieShape(lobes: 10, depth: 0.07)
                    .fill(tones.accent.opacity(0.14))
                    .frame(width: 220, height: 220)
                    .offset(x: 70, y: -60)
                    .clipped()
            }
            .clipShape(ExpressiveShape(corner: 40))
        }
    }
}

private struct EmptyHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3

    var body: some View {
        M3Card(color: m3.primaryContainer, padding: 22, corner: 36) {
            VStack(alignment: .leading, spacing: 12) {
                IconBadge(icon: "flag.checkered", tones: m3.primaryTones, size: 64, cookie: true, filled: true)
                Text("Nessun evento in programma").font(.m3HeadlineSmall).foregroundStyle(m3.onPrimaryContainer)
                Text("Aggiungi la prossima gara o un appuntamento: qui vedrai quanti giorni mancano.")
                    .font(.m3BodyMedium).foregroundStyle(m3.onPrimaryContainer.opacity(0.8))
                PillButton(title: "Aggiungi evento", icon: "plus", tones: m3.primaryTones, height: 48) { model.newEvent() }
                    .padding(.top, 4)
            }
        }
    }
}
