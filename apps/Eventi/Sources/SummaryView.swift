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
                .buttonStyle(SquishStyle())
            } else {
                EmptyHero()
            }

            statsRow(events)

            CategoryFilterBar()
                .padding(.top, 4)

            ConnectedButtonGroup(options: [(value: false, title: "In arrivo", icon: "calendar.badge.clock"),
                                           (value: true, title: "Con storico", icon: "clock.arrow.circlepath")],
                                 selection: Binding(
                                    get: { model.data.settings.showPast },
                                    set: { v in withAnimation(.m3Spatial) { model.mutate(sync: false) { $0.settings.showPast = v } } }))

            if upcoming.count > 1 {
                ForEach(EventQuery.groupedByMonth(Array(upcoming.dropFirst()))) { group in
                    SectionTitle(Format.monthYear(group.month).capitalized, trailing: Format.events(group.events.count))
                    EventGroup(events: group.events) { e in AnyView(rowMenu(e)) }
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
                EventGroup(events: past) { e in AnyView(rowMenu(e)) }
            }
            Color.clear.frame(height: 90)
        }
        .navigationTitle("Eventi")
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .overlay(alignment: .bottomTrailing) { NewEventFAB() }
    }

    @ViewBuilder
    private func statsRow(_ events: [Event]) -> some View {
        let s = SummaryStats(data: model.data, events: events, now: model.now)
        HStack(spacing: 10) {
            StatTile(value: "\(s.upcoming)", label: "in programma", icon: "calendar.badge.clock", tones: m3.primaryTones, shape: .cookie9)
            StatTile(value: "\(s.next30Days)", label: "entro 30 giorni", icon: "hourglass", tones: m3.tertiaryTones, shape: .clover)
            if s.racesThisYear > 0 {
                StatTile(value: "\(s.racesDoneThisYear)/\(s.racesThisYear)",
                         label: s.kmRacedThisYear > 0 ? "gare · \(Format.number(s.kmRacedThisYear, maxDecimals: 1)) km" : "gare quest'anno",
                         icon: "medal.fill", tones: m3.tones(Presets.raceCategory.colorHex), shape: .sunny)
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

/// Hero of the next event (M3 Expressive): huge wide numerals, rotating
/// decorative shapes, emphasized title, wavy progress of the wait.
struct NextEventHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let event: Event
    @State private var spin = false

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        let hero = countdown.hero
        let progress = DayMath.waitProgress(event, now: model.now)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ShapedIcon(icon: cat.icon, shape: .cookie9, fill: tones.accent, foreground: tones.onAccent, size: 46)
                VStack(alignment: .leading, spacing: 0) {
                    Text("PROSSIMO").font(.m3LabelSmall).tracking(2)
                    Text(cat.name).font(.m3LabelLarge)
                }
                .foregroundStyle(tones.onContainer.opacity(0.85))
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(tones.onAccent)
                    .frame(width: 40, height: 40)
                    .background(MorphShape(.clover).fill(tones.accent))
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(hero.value)
                    .font(.m3Numeral(hero.value.count > 4 ? 64 : 104))
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Text(hero.caption).font(.m3TitleEmphasized).padding(.bottom, 14)
            }
            .foregroundStyle(tones.onContainer)
            VStack(alignment: .leading, spacing: 6) {
                Text(event.title.isEmpty ? cat.name : event.title)
                    .font(.m3HeadlineEmphasized).foregroundStyle(tones.onContainer).lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(Format.eventDate(event) + (event.location.isEmpty ? "" : " · \(event.location)"))
                    .font(.m3BodyMedium).foregroundStyle(tones.onContainer.opacity(0.8)).lineLimit(2)
            }
            if cat.isRace {
                let race = RaceMath.info(event, category: cat)
                HStack(spacing: 6) {
                    if let km = race.km { heroTag(RaceMath.distanceName(km) ?? "\(Format.number(km)) km", "ruler", tones) }
                    if let t = race.target { heroTag(RaceMath.formatDuration(t), "target", tones) }
                    if let p = race.targetPace { heroTag(RaceMath.formatPace(p), "speedometer", tones) }
                    if let b = race.bib { heroTag("#\(b)", "number", tones) }
                }
            }
            WavyProgress(value: progress, color: tones.accent, track: tones.onContainer.opacity(0.18))
                .padding(.top, 2)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                tones.container
                MorphShape(.sunny)
                    .fill(tones.accent.opacity(0.16))
                    .frame(width: 280, height: 280)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .offset(x: 150, y: -120)
                MorphShape(.clover)
                    .fill(m3.tertiary.opacity(0.14))
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(spin ? -360 : 0))
                    .offset(x: -150, y: 150)
            }
            .clipShape(ExpressiveShape(corner: 48))
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 40).repeatForever(autoreverses: false)) { spin = true }
        }
    }

    private func heroTag(_ text: String, _ icon: String, _ tones: Tones) -> some View {
        Label(text, systemImage: icon)
            .font(.m3LabelLarge)
            .foregroundStyle(tones.onAccent)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(tones.accent, in: Capsule())
    }
}

private struct EmptyHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ShapedIcon(icon: "flag.checkered", shape: .flower, fill: m3.primary, foreground: m3.onPrimary, size: 76)
            Text("Nessun evento in programma").font(.m3HeadlineEmphasized).foregroundStyle(m3.onPrimaryContainer)
            Text("Aggiungi la prossima gara o un appuntamento con il pulsante +: qui vedrai quanti giorni mancano.")
                .font(.m3BodyMedium).foregroundStyle(m3.onPrimaryContainer.opacity(0.8))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(m3.primaryContainer, in: ExpressiveShape(corner: 48))
    }
}
