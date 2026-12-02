import SwiftUI
import MapKit
import EventiCore

extension GeoPlace {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// Live camera, written on every frame without re-rendering the view: used to
/// freeze the globe exactly where it is when the rotation is stopped.
private final class CameraBox {
    var camera: MapCamera?
}

/// The globe of the events (same approach as the Ricettario globe): a
/// satellite Earth that turns by itself in slow animated slices, a glass
/// bubble on every event with a place, tap to fly there and see the event in
/// a sheet. Few controls: the stats on top, rotation and filters in the bar.
struct MapScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(GeocodingService.self) private var geo
    @Environment(\.m3) private var m3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let farDistance: Double = 26_000_000
    static let spinLatitude: Double = 30

    @State private var position: MapCameraPosition = .camera(MapScreen.globe(longitude: 12))
    @State private var center = CLLocationCoordinate2D(latitude: MapScreen.spinLatitude, longitude: 12)
    @State private var spinning = false
    @State private var spinTask: Task<Void, Never>?
    @State private var selected: Event?
    @State private var live = CameraBox()

    static func globe(longitude: Double) -> MapCamera {
        MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: spinLatitude, longitude: longitude),
                  distance: farDistance, heading: 0, pitch: 0)
    }

    var body: some View {
        let settings = model.data.settings
        let events = model.filteredEvents
        let pins = MapLogic.pins(events, filter: settings.mapFilter, now: model.now)
        let route = settings.mapRoute && settings.mapFilter != .past ? MapLogic.route(events, now: model.now) : []

        Map(position: $position, interactionModes: .all) {
            if !route.isEmpty {
                MapPolyline(coordinates: route.map(\.coordinate), contourStyle: .geodesic)
                    .stroke(m3.primary.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [1, 8]))
            }
            // `pins` only holds events with valid coordinates.
            ForEach(pins) { e in
                Annotation(e.title.isEmpty ? model.data.category(of: e).name : e.title, coordinate: e.place!.coordinate, anchor: .center) {
                    EventBubble(event: e, category: model.data.category(of: e), tones: m3.tones(model.data.category(of: e).colorHex),
                                now: model.now, isSelected: selected?.id == e.id)
                        .onTapGesture { focus(e) }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(settings.mapSatellite ? .imagery(elevation: .realistic) : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControls { MapCompass() }
        .onMapCameraChange(frequency: .continuous) { ctx in live.camera = ctx.camera }
        .onMapCameraChange(frequency: .onEnd) { ctx in center = ctx.camera.centerCoordinate }
        // Only a real drag or pinch stops the rotation (a tap does not).
        .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { _ in stopSpin(freeze: false) })
        .simultaneousGesture(MagnifyGesture().onChanged { _ in stopSpin(freeze: false) })
        .overlay(alignment: .top) { header(pins: pins, events: events, route: route) }
        // The map itself already draws under the bars; the overlays stay in
        // the safe area (below the navigation bar, above the tab bar).
        .overlay(alignment: .bottom) { if selected == nil { chips(pins) } }
        .navigationTitle("Mappa")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { spinning ? stopSpin(freeze: true) : resetAndSpin() } label: {
                    Image(systemName: spinning ? "pause.fill" : "globe.europe.africa.fill")
                }
                .accessibilityLabel(spinning ? "Ferma la rotazione" : "Torna al globo e fai girare la Terra")
                filterMenu
            }
        }
        .sheet(item: $selected) { e in
            EventMapSheet(event: e) { id in
                selected = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    model.mapPath.append(EventRoute(id: id))
                }
            }
            .presentationDetents([.fraction(0.4), .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.4)))
            .presentationCornerRadius(32)
        }
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .task { await geo.resolveMissing() }
        .task(id: model.mapFocusID) {
            guard let id = model.mapFocusID, let e = model.data.event(id) else { return }
            model.mapFocusID = nil
            try? await Task.sleep(for: .milliseconds(300))
            focus(e)
        }
        .onAppear { if model.mapFocusID == nil && selected == nil { startSpin(after: 0.8) } }
        .onDisappear { stopSpin(freeze: false) }
    }

    // MARK: Overlays

    private func header(pins: [Event], events: [Event], route: [GeoPlace]) -> some View {
        let located = events.filter { $0.place?.isValid == true }
        let up = MapLogic.pins(located, filter: .upcoming, now: model.now).count
        let past = MapLogic.pins(located, filter: .past, now: model.now).count
        let places = MapLogic.distinctPlaces(located.compactMap(\.place))
        return VStack(spacing: 8) {
            HStack(spacing: 18) {
                stat("\(up)", up == 1 ? "futuro" : "futuri")
                stat("\(past)", past == 1 ? "passato" : "passati")
                stat("\(places)", places == 1 ? "luogo" : "luoghi")
                if !route.isEmpty {
                    stat(Format.number(MapLogic.length(route).rounded(), maxDecimals: 0), "km")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: Capsule())

            if geo.pending > 0 {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(geo.pending == 1 ? "Cerco 1 luogo…" : "Cerco \(geo.pending) luoghi…").font(.m3LabelMedium)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .glassEffect(.regular, in: Capsule())
            } else if pins.isEmpty {
                Text(emptyText(events))
                    .font(.m3LabelLarge)
                    .multilineTextAlignment(.center)
                    .padding(14)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 24)
            }
        }
        .padding(.top, 8)
        .animation(.m3Spatial, value: geo.pending)
    }

    private func emptyText(_ events: [Event]) -> String {
        switch model.data.settings.mapFilter {
        case .past where events.contains(where: { $0.place != nil }):
            return "Nessun evento passato con un luogo. Cambia filtro con il pulsante in alto a destra."
        case .upcoming where events.contains(where: { $0.place != nil }):
            return "Nessun evento futuro con un luogo. Cambia filtro con il pulsante in alto a destra."
        default:
            return "Scrivi il Luogo negli eventi (Modifica › Luogo) per vederli sul globo."
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.m3TitleLarge).monospacedDigit().contentTransition(.numericText())
            Text(label).font(.m3LabelSmall).foregroundStyle(.secondary)
        }
    }

    private var filterMenu: some View {
        let s = model.data.settings
        return Menu {
            Picker("Eventi", selection: Binding(get: { s.mapFilter }, set: { v in model.mutate(sync: false) { $0.settings.mapFilter = v } })) {
                ForEach(MapFilter.allCases, id: \.self) { f in Label(f.title, systemImage: f.icon).tag(f) }
            }
            Section("Categorie") {
                Button {
                    model.mutate(sync: false) { $0.settings.filterCategoryIDs = [] }
                } label: {
                    Label("Tutte", systemImage: s.filterCategoryIDs.isEmpty ? "checkmark" : "square.grid.2x2")
                }
                ForEach(model.data.categories) { cat in
                    Button {
                        model.mutate(sync: false) { d in
                            if d.settings.filterCategoryIDs.contains(cat.id) { d.settings.filterCategoryIDs.remove(cat.id) } else { d.settings.filterCategoryIDs.insert(cat.id) }
                        }
                    } label: {
                        Label(cat.name, systemImage: s.filterCategoryIDs.contains(cat.id) ? "checkmark" : cat.icon)
                    }
                }
            }
            Section {
                Toggle("Percorso dei prossimi eventi", isOn: Binding(get: { s.mapRoute }, set: { v in model.mutate(sync: false) { $0.settings.mapRoute = v } }))
                Toggle("Satellite", isOn: Binding(get: { s.mapSatellite }, set: { v in model.mutate(sync: false) { $0.settings.mapSatellite = v } }))
            }
        } label: {
            Image(systemName: s.filterCategoryIDs.isEmpty && s.mapFilter == .upcoming ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filtri della mappa")
    }

    private func chips(_ pins: [Event]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(pins.prefix(15)) { e in
                    let cat = model.data.category(of: e)
                    Button { focus(e) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: cat.icon).foregroundStyle(m3.tones(cat.colorHex).accent)
                            Text(e.title.isEmpty ? cat.name : e.title).font(.m3LabelLarge).lineLimit(1)
                            Text(Countdown(event: e, now: model.now).shortLabel)
                                .font(.m3LabelLarge).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 12)
    }

    // MARK: Camera

    private func focus(_ e: Event) {
        guard let p = e.place else { return }
        stopSpin(freeze: false)
        // Camera a bit south of the place: the sheet covers the lower part.
        let camera = MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: p.latitude - 1.2, longitude: p.longitude),
                               distance: 900_000, heading: 0, pitch: 30)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .easeInOut(duration: 1.8)) { position = .camera(camera) }
        selected = e
    }

    private func resetAndSpin() {
        selected = nil
        withAnimation(.easeInOut(duration: 1.5)) {
            position = .camera(Self.globe(longitude: center.longitude))
        }
        startSpin(after: 1.6)
    }

    /// Slow rotation: the camera moves east 20° every 4 s (animated slices),
    /// so pinch and drag stay free and stopping is immediate.
    private func startSpin(after delay: Double) {
        guard !reduceMotion else { spinning = false; return }
        spinTask?.cancel()
        spinning = true
        spinTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            var lon = live.camera?.centerCoordinate.longitude ?? center.longitude
            while !Task.isCancelled && spinning {
                lon += 20
                if lon > 180 { lon -= 360 }
                withAnimation(.linear(duration: 4)) { position = .camera(Self.globe(longitude: lon)) }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    /// `freeze`: also stop the slice in progress where the globe is now
    /// (pause button); a gesture already takes over the camera by itself.
    private func stopSpin(freeze: Bool) {
        guard spinning else { return }
        spinning = false
        spinTask?.cancel()
        spinTask = nil
        if freeze, let camera = live.camera {
            withAnimation(.easeOut(duration: 0.35)) { position = .camera(camera) }
        }
    }
}

/// Glass bubble of an event: category icon and days left/ago; tinted with
/// the category color when upcoming, dark when past; a glowing dot marks the
/// exact place. Everything is passed in (map annotations don't receive the
/// app's environment objects).
struct EventBubble: View {
    let event: Event
    let category: EventCategory
    let tones: Tones
    let now: Date
    let isSelected: Bool
    @State private var pulse = false

    var body: some View {
        let countdown = Countdown(event: event, now: now)
        let past = countdown.isPast
        let scale = 0.9 + 0.35 * MapLogic.urgency(countdown)
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: category.icon)
                    .font(.system(size: 15 * scale, weight: .bold))
                Text(countdown.shortLabel)
                    .font(.system(size: 14 * scale, weight: .heavy, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10 * scale)
            .padding(.vertical, 6 * scale)
            .glassEffect(.regular.tint((past ? Color.black : tones.accent).opacity(past ? 0.45 : 0.6)).interactive(), in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.white : .clear, lineWidth: 2))
            Circle()
                .fill(past ? Color.white.opacity(0.7) : tones.accent)
                .frame(width: 7, height: 7)
                .shadow(color: (past ? Color.white : tones.accent).opacity(0.9), radius: pulse ? 8 : 3)
        }
        .scaleEffect(isSelected ? 1.15 : 1)
        .animation(.m3Spatial, value: isSelected)
        .onAppear {
            guard !past else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(countdown.label)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The event tapped on the globe, in a sheet that leaves the map visible.
struct EventMapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let event: Event
    let onOpen: (UUID) -> Void

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        let hero = countdown.hero
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    IconBadge(icon: cat.icon, tones: tones, size: 52, cookie: true, filled: !countdown.isPast)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title.isEmpty ? cat.name : event.title).font(.m3HeadlineSmall).lineLimit(2)
                        Text(Format.eventDate(event)).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(hero.value)
                            .font(.system(size: hero.value.count > 3 ? 28 : 40, weight: .black, design: .rounded))
                            .foregroundStyle(countdown.isPast ? m3.onSurfaceVariant : tones.accent)
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Text(hero.caption).font(.m3LabelSmall).foregroundStyle(m3.onSurfaceVariant)
                    }
                }
                .padding(.top, 18)
                if let label = event.place?.label, !label.isEmpty {
                    Label(label, systemImage: "mappin.and.ellipse").font(.m3BodyMedium).foregroundStyle(m3.onSurface)
                }
                if cat.isRace {
                    let race = RaceMath.info(event, category: cat)
                    HStack(spacing: 6) {
                        if let km = race.km { TagLabel(text: RaceMath.distanceName(km) ?? "\(Format.number(km)) km", icon: "ruler", tones: m3.neutral) }
                        if let t = race.result ?? race.target {
                            TagLabel(text: RaceMath.formatDuration(t), icon: race.result != nil ? "stopwatch.fill" : "target", tones: m3.neutral)
                        }
                        if let b = race.bib { TagLabel(text: "#\(b)", icon: "number", tones: m3.neutral) }
                    }
                }
                PillButton(title: "Apri evento", icon: "arrow.up.right", tones: tones, height: 50) { onOpen(event.id) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }
}

/// Pin on the globe: category color and icon, a halo pulsing faster as the
/// day gets closer; past events are smaller and dimmed.
///
/// Annotation content is hosted by MapKit outside the normal view tree and
/// does not reliably receive the app's environment objects: everything the
/// pin needs is passed in (reading `AppModel` from the environment here
/// crashed the app).
struct EventPin: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let event: Event
    let category: EventCategory
    let tones: Tones
    let now: Date
    let selected: Bool
    @State private var pulse = false

    var body: some View {
        let cat = category
        let countdown = Countdown(event: event, now: now)
        let past = countdown.isPast
        let urgency = MapLogic.urgency(countdown)
        let size: CGFloat = past ? 30 : 38
        VStack(spacing: 4) {
            ZStack {
                if !past && !reduceMotion {
                    Circle()
                        .fill(tones.accent.opacity(0.45))
                        .frame(width: size, height: size)
                        .scaleEffect(pulse ? 2.2 : 1)
                        .opacity(pulse ? 0 : 0.9)
                        .animation(.easeOut(duration: 2.4 - 1.4 * urgency).repeatForever(autoreverses: false), value: pulse)
                }
                Circle()
                    .fill(past ? Color(white: 0.45) : tones.accent)
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: cat.icon)
                            .font(.system(size: size * 0.45, weight: .bold))
                            .foregroundStyle(past ? Color.white.opacity(0.9) : tones.onAccent)
                    }
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    .shadow(color: (past ? Color.black : tones.accent).opacity(0.5), radius: 8, y: 3)
            }
            Text(countdown.shortLabel)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundStyle(past ? Color.secondary : tones.onContainer)
                .background(past ? AnyShapeStyle(.thinMaterial) : AnyShapeStyle(tones.container), in: Capsule())
        }
        .opacity(past ? 0.8 : 1)
        .scaleEffect(selected ? 1.3 : 1, anchor: .bottom)
        .animation(.m3Spatial, value: selected)
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(countdown.label)")
    }
}

