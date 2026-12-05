import SwiftUI
import EventiCore

struct EventDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarSyncService.self) private var calendarSync
    @Environment(\.m3) private var m3
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    let eventID: UUID
    @State private var editing: EditorRequest?
    @State private var confirmDelete = false

    var body: some View {
        if let event = model.data.event(eventID) {
            content(event)
        } else {
            EmptyStateView(icon: "calendar.badge.exclamationmark", title: "Evento non trovato", message: "Potrebbe essere stato eliminato.")
                .background(m3.surface)
        }
    }

    private func content(_ event: Event) -> some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        return ScreenScroll {
            BibHero(event: event, isDetail: true)
                .padding(.top, 6)

            if let place = event.place, place.isValid {
                PlaceMapCard(event: event, place: place)
            }

            if cat.isRace {
                raceCard(event, cat: cat, tones: tones, countdown: countdown)
            }

            let shown = cat.fields.filter { f in
                guard event.value(f) != nil else { return false }
                // Race fields already shown in the race card.
                return !cat.isRace || f.role == nil || f.role == .signupLink
            }
            if !shown.isEmpty {
                SectionTitle("Dettagli")
                M3Card(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(shown) { f in
                            if f.kind == .attachments {
                                AttachmentsList(field: f, files: event.value(f)?.files ?? [])
                            } else {
                                fieldRow(f, value: event.value(f)!)
                            }
                            if f.id != shown.last?.id { Divider().padding(.leading, 56) }
                        }
                    }
                }
            }

            if !event.notes.isEmpty {
                SectionTitle("Note")
                M3Card {
                    Text(event.notes).font(.m3BodyLarge).foregroundStyle(m3.onSurface).textSelection(.enabled)
                }
            }

            HStack(spacing: 10) {
                PillButton(title: "Modifica", icon: "pencil", tones: tones) { editing = EditorRequest(event: event) }
                PillButton(title: "Anno prossimo", icon: "plus.square.on.square", tones: tones, filled: false) {
                    editing = EditorRequest(event: model.nextYearCopy(event))
                }
            }
            .padding(.top, 8)

            if model.data.settings.calendarSync {
                Label(calendarSync.hasAccess ? "Nel calendario «Eventi» dell'iPhone" : "Calendario non accessibile",
                      systemImage: calendarSync.hasAccess ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark")
                    .font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant)
                    .padding(.horizontal, 4)
            }
        }
        .navigationTitle(event.title.isEmpty ? cat.name : event.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Modifica", systemImage: "pencil") { editing = EditorRequest(event: event) }
                    Button("Duplica per l'anno prossimo", systemImage: "plus.square.on.square") {
                        editing = EditorRequest(event: model.nextYearCopy(event))
                    }
                    ShareLink(item: shareText(event, cat: cat)) { Label("Condividi", systemImage: "square.and.arrow.up") }
                    Divider()
                    Button("Elimina", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .sheet(item: $editing) { request in
            EventEditorView(request: request)
                .presentationCornerRadius(32)
                .interactiveDismissDisabled()
        }
        .confirmationDialog("Eliminare l'evento?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) {
                model.delete(event)
                dismiss()
            }
        } message: {
            Text(model.data.settings.calendarSync ? "Verrà tolto anche dal calendario dell'iPhone." : "L'operazione non si può annullare.")
        }
    }

    // MARK: Pieces

    private func header(_ event: Event, cat: EventCategory, tones: Tones, countdown: Countdown) -> some View {
        let hero = countdown.hero
        let progress = DayMath.waitProgress(event, now: model.now)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ShapedIcon(icon: cat.icon, shape: .cookie9, fill: tones.accent, foreground: tones.onAccent, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cat.name.uppercased()).font(.m3LabelMedium).tracking(1.5).foregroundStyle(tones.onContainer.opacity(0.8))
                    Text(event.title.isEmpty ? cat.name : event.title)
                        .font(.m3HeadlineEmphasized).foregroundStyle(tones.onContainer)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(hero.value)
                    .font(.m3Numeral(hero.value.count > 4 ? 60 : 96))
                    .minimumScaleFactor(0.4).lineLimit(1)
                    .contentTransition(.numericText())
                Text(hero.caption).font(.m3TitleEmphasized).padding(.bottom, 12)
            }
            .foregroundStyle(tones.onContainer)
            if !countdown.isPast {
                WavyProgress(value: progress, color: tones.accent, track: tones.onContainer.opacity(0.18))
            }
            VStack(alignment: .leading, spacing: 10) {
                infoLine(dateText(event), icon: "calendar", tones: tones)
                if !event.location.isEmpty {
                    Button {
                        if let url = event.place.flatMap(PlaceMapCard.directionsURL) ?? mapsURL(event.location) { openURL(url) }
                    } label: {
                        infoLine(event.location, icon: "mappin.and.ellipse", tones: tones)
                    }
                    .buttonStyle(SquishStyle())
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                tones.container
                MorphShape(.flower)
                    .fill(tones.accent.opacity(0.14))
                    .frame(width: 240, height: 240)
                    .rotationEffect(.degrees(18))
                    .offset(x: 150, y: -110)
            }
            .clipShape(ExpressiveShape(corner: 48))
        }
    }

    private func infoLine(_ text: String, icon: String, tones: Tones) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tones.onAccent)
                .frame(width: 30, height: 30)
                .background(MorphShape(.squircle).fill(tones.accent))
            Text(text).font(.m3BodyLarge).foregroundStyle(tones.onContainer).multilineTextAlignment(.leading)
        }
    }

    @ViewBuilder
    private func raceCard(_ event: Event, cat: EventCategory, tones: Tones, countdown: Countdown) -> some View {
        let race = RaceMath.info(event, category: cat)
        SectionTitle("Gara")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            if let km = race.km {
                StatTile(value: RaceMath.distanceName(km) ?? "\(Format.number(km)) km",
                         label: RaceMath.distanceName(km) != nil ? "\(Format.number(km, maxDecimals: 3)) km" : "distanza",
                         icon: "ruler", tones: tones, shape: .cookie9)
            }
            if let b = race.bib {
                StatTile(value: "#\(b)", label: "pettorale", icon: "number", tones: m3.neutral, shape: .gem)
            }
            if let t = race.target {
                StatTile(value: RaceMath.formatDuration(t),
                         label: race.targetPace.map { "obiettivo · \(RaceMath.formatPace($0))" } ?? "obiettivo",
                         icon: "target", tones: m3.tertiaryTones, shape: .clover)
            }
            if let f = race.result {
                StatTile(value: RaceMath.formatDuration(f),
                         label: race.finalPace.map { "tempo reale · \(RaceMath.formatPace($0))" } ?? "tempo reale",
                         icon: "stopwatch.fill", tones: m3.successTones, shape: .sunny)
            }
        }
        if let delta = race.delta {
            let good = delta <= 0
            M3Card(color: good ? m3.successContainer : m3.warningContainer) {
                HStack(spacing: 12) {
                    Image(systemName: good ? "hand.thumbsup.fill" : "chart.line.uptrend.xyaxis")
                        .font(.system(size: 22, weight: .bold))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(good ? "Obiettivo centrato" : "Sopra l'obiettivo").font(.m3TitleMedium)
                        Text("\(RaceMath.formatDelta(delta)) rispetto al tempo obiettivo").font(.m3BodyMedium)
                    }
                }
                .foregroundStyle(good ? m3.onSuccessContainer : m3.onWarningContainer)
            }
        } else if countdown.isPast || countdown == .today, race.result == nil, cat.field(.finalTime) != nil {
            Button { editing = EditorRequest(event: event) } label: {
                M3Card(color: m3.primaryContainer) {
                    HStack(spacing: 12) {
                        Image(systemName: "stopwatch").font(.system(size: 22, weight: .bold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Com'è andata?").font(.m3TitleMedium)
                            Text("Inserisci il tempo reale della gara").font(.m3BodyMedium)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .foregroundStyle(m3.onPrimaryContainer)
                }
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func fieldRow(_ f: FieldDefinition, value: FieldValue) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: f.kind.icon, tones: m3.neutral, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                if f.kind == .link, let url = Links.url(value.text ?? "") {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text(Format.value(value, of: f)).font(.m3BodyLarge)
                            Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold))
                        }
                    }
                } else {
                    Text(Format.value(value, of: f)).font(.m3BodyLarge).foregroundStyle(m3.onSurface).textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
    }

    private func dateText(_ e: Event) -> String {
        let cal = Calendar.eventi
        if cal.isDate(e.start, inSameDayAs: e.lastDate) {
            let day = Format.weekdayDayMonth(e.start).capitalized + " \(cal.component(.year, from: e.start))"
            if e.allDay { return day }
            if let end = e.end, end > e.start { return "\(day), \(Format.time(e.start))–\(Format.time(end))" }
            return "\(day), \(Format.time(e.start))"
        }
        return Format.eventDate(e)
    }

    private func mapsURL(_ place: String) -> URL? {
        var c = URLComponents(string: "maps://")
        c?.queryItems = [URLQueryItem(name: "q", value: place)]
        return c?.url
    }

    private func shareText(_ e: Event, cat: EventCategory) -> String {
        var lines = [e.title.isEmpty ? cat.name : e.title, dateText(e)]
        if !e.location.isEmpty { lines.append(e.location) }
        for f in cat.fields {
            guard let v = e.value(f) else { continue }
            lines.append("\(f.name): \(f.kind == .link ? (v.text ?? "") : Format.value(v, of: f))")
        }
        return lines.joined(separator: "\n")
    }
}
