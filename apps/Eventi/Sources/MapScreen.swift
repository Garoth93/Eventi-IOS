import SwiftUI
import MapKit
import EventiCore

extension GeoPlace {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// The globe: every event with a place, colored by category. Opens with
/// the Earth slowly turning, then flies to the next event. Upcoming events
/// pulse (faster when close), past ones are dimmed; the dashed line joins the
/// upcoming events in date order ("season route").
struct MapScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(GeocodingService.self) private var geo
    @Environment(\.m3) private var m3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var position: MapCameraPosition = .camera(MapScreen.globeCamera(longitude: 12))
    @State private var selectedID: UUID?
    @State private var lastCamera: MapCamera?
    @State private var spinTask: Task<Void, Never>?
    @State private var isSpinning = false
    @State private var didIntro = false
    /// Set while the app moves the camera itself (not a user gesture).
    @State private var flying = false
    /// Heights of the glass controls, given to the map as safe area so its
    /// own labels (legal notice, compass) and the camera center avoid them.
    @State private var topHeight: CGFloat = 96
    @State private var bottomHeight: CGFloat = 160
    @Namespace private var mapScope

    static func globeCamera(longitude: Double, latitude: Double = 22) -> MapCamera {
        MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                  distance: 24_000_000, heading: 0, pitch: 0)
    }

    var body: some View {
        let settings = model.data.settings
        let events = model.filteredEvents
        let pins = MapLogic.pins(events, filter: settings.mapFilter, now: model.now)
        let route = settings.mapRoute && settings.mapFilter != .past ? MapLogic.route(events, now: model.now) : []
        let unlocated = events.filter { !$0.location.isEmpty && $0.place == nil }.count

        ZStack {
            map(pins: pins, route: route)
                .safeAreaPadding(.top, topHeight + 8)
                .safeAreaPadding(.bottom, bottomHeight + 8)

            // Controls stay inside the safe area: below the status bar,
            // above the tab bar.
            VStack(spacing: 10) {
                topBar(pins: pins, route: route, unlocated: unlocated)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
                HStack {
                    Spacer()
                    sideButtons(pins: pins)
                }
                Spacer(minLength: 0)
                bottomPanel(pins: pins, events: events)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
            }
        }
        .mapScope(mapScope)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .task {
            await geo.resolveMissing()
        }
        .task(id: model.mapFocusID) {
            if let id = model.mapFocusID, let e = model.data.event(id) {
                didIntro = true
                model.mapFocusID = nil
                try? await Task.sleep(for: .milliseconds(300))
                fly(to: e, select: true)
            }
        }
        .onAppear { if !didIntro { intro(pins: pins) } }
        .onDisappear { stopSpin() }
        .sensoryFeedback(.selection, trigger: selectedID)
    }

    private func map(pins: [Event], route: [GeoPlace]) -> some View {
        let settings = model.data.settings
        return Map(position: $position, selection: $selectedID, scope: mapScope) {
            if !route.isEmpty {
                MapPolyline(coordinates: route.map(\.coordinate), contourStyle: .geodesic)
                    .stroke(LinearGradient(colors: [m3.primary, m3.tertiary, m3.primary], startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [1, 9]))
            }
            // `pins` only holds events with valid coordinates.
            ForEach(pins) { e in
                Annotation(e.title.isEmpty ? model.data.category(of: e).name : e.title, coordinate: e.place!.coordinate, anchor: .bottom) {
                    EventPin(event: e, category: model.data.category(of: e), tones: m3.tones(model.data.category(of: e).colorHex),
                             now: model.now, selected: selectedID == e.id)
                }
                .tag(e.id)
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(settings.mapSatellite
                  ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
                  : .standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
        // The compass lives in the side column (scope); only the scale here.
        .mapControls { MapScaleView() }
        .onMapCameraChange(frequency: .onEnd) { ctx in lastCamera = ctx.camera }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in stopSpin() })
        .onChange(of: selectedID) { _, id in
            guard let id, !flying, let e = model.data.event(id) else { return }
            fly(to: e, select: false)
        }
    }

    // MARK: Camera

    private func intro(pins: [Event]) {
        didIntro = true
        guard !reduceMotion else {
            if let first = pins.first { fly(to: first, select: true) }
            return
        }
        startSpin()
        Task {
            try? await Task.sleep(for: .seconds(4))
            guard isSpinning, let first = MapLogic.pins(model.filteredEvents, filter: model.data.settings.mapFilter, now: model.now).first else { return }
            fly(to: first, select: true)
        }
    }

    /// Turns the Earth eastward (about 8° a second).
    private func startSpin() {
        spinTask?.cancel()
        isSpinning = true
        let start = lastCamera?.centerCoordinate.longitude ?? position.camera?.centerCoordinate.longitude ?? 12
        withAnimation(.smooth(duration: 1.6)) { position = .camera(Self.globeCamera(longitude: start)) }
        spinTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            var lon = start
            while !Task.isCancelled {
                lon += 0.26
                if lon > 180 { lon -= 360 }
                position = .camera(Self.globeCamera(longitude: lon))
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func stopSpin() {
        guard isSpinning else { return }
        spinTask?.cancel()
        spinTask = nil
        isSpinning = false
    }

    private func fly(to e: Event, select: Bool) {
        guard let p = e.place else { return }
        stopSpin()
        flying = true
        if select { selectedID = e.id }
        withAnimation(.smooth(duration: 2.4)) {
            position = .camera(MapCamera(centerCoordinate: p.coordinate, distance: 450_000, heading: 0, pitch: 50))
        }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            flying = false
        }
    }

    private func frameAll(_ pins: [Event]) {
        stopSpin()
        let places = pins.compactMap(\.place)
        guard let c = MapLogic.center(places) else { return }
        withAnimation(.smooth(duration: 2)) {
            position = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude),
                                         distance: MapLogic.cameraDistance(places), heading: 0, pitch: places.count == 1 ? 45 : 0))
        }
    }

    // MARK: Overlays

    private func topBar(pins: [Event], route: [GeoPlace], unlocated: Int) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(MapFilter.allCases, id: \.self) { f in
                    let on = model.data.settings.mapFilter == f
                    Button {
                        withAnimation(.m3Spatial) { model.mutate(sync: false) { $0.settings.mapFilter = f } }
                    } label: {
                        Text(f.title)
                            .font(.m3LabelLarge)
                            .lineLimit(1)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .foregroundStyle(on ? m3.onPrimary : Color.primary)
                            .background(on ? m3.primary : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                categoryMenu
            }
            .padding(4)
            .glassEffect(.regular, in: Capsule())

            HStack(spacing: 8) {
                if !pins.isEmpty {
                    infoChip(icon: "mappin.and.ellipse", text: "\(Format.events(pins.count)) · \(MapLogic.distinctPlaces(pins.compactMap(\.place))) luoghi")
                }
                if !route.isEmpty {
                    infoChip(icon: "point.topleft.down.to.point.bottomright.curvepath", text: "\(Format.number(MapLogic.length(route).rounded(), maxDecimals: 0)) km di viaggio")
                }
                if geo.pending > 0 {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(geo.pending == 1 ? "Cerco 1 luogo…" : "Cerco \(geo.pending) luoghi…").font(.m3LabelMedium)
                    }
                    .padding(.horizontal, 12).frame(height: 30)
                    .glassEffect(.regular, in: Capsule())
                } else if unlocated > 0 {
                    infoChip(icon: "questionmark.circle", text: unlocated == 1 ? "1 luogo non trovato" : "\(unlocated) luoghi non trovati")
                }
            }
        }
        .padding(.top, 6)
        .padding(.horizontal, 12)
        .animation(.m3Spatial, value: geo.pending)
    }

    private var categoryMenu: some View {
        let selected = model.data.settings.filterCategoryIDs
        return Menu {
            Button {
                model.mutate(sync: false) { $0.settings.filterCategoryIDs = [] }
            } label: {
                Label("Tutte le categorie", systemImage: selected.isEmpty ? "checkmark" : "square.grid.2x2")
            }
            Divider()
            ForEach(model.data.categories) { cat in
                Button {
                    model.mutate(sync: false) { d in
                        if d.settings.filterCategoryIDs.contains(cat.id) { d.settings.filterCategoryIDs.remove(cat.id) } else { d.settings.filterCategoryIDs.insert(cat.id) }
                    }
                } label: {
                    Label(cat.name, systemImage: selected.contains(cat.id) ? "checkmark" : cat.icon)
                }
            }
        } label: {
            Image(systemName: selected.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(selected.isEmpty ? Color.primary : m3.primary)
                .frame(width: 38, height: 38)
        }
        .accessibilityLabel("Filtra per categoria")
    }

    private func infoChip(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.m3LabelMedium)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .glassEffect(.regular, in: Capsule())
    }

    private func sideButtons(pins: [Event]) -> some View {
        let s = model.data.settings
        return VStack(spacing: 10) {
            MapCompass(scope: mapScope)
                .mapControlVisibility(.automatic)
            roundButton(isSpinning ? "pause.fill" : "globe.europe.africa.fill", label: isSpinning ? "Ferma la rotazione" : "Fai girare la Terra", on: isSpinning) {
                if isSpinning { stopSpin() } else { selectedID = nil; startSpin() }
            }
            roundButton("scope", label: "Inquadra tutti gli eventi", on: false) { frameAll(pins) }
                .disabled(pins.isEmpty)
            roundButton("point.topleft.down.to.point.bottomright.curvepath", label: "Percorso della stagione", on: s.mapRoute) {
                withAnimation(.m3Spatial) { model.mutate(sync: false) { $0.settings.mapRoute.toggle() } }
            }
            roundButton(s.mapSatellite ? "map.fill" : "globe.americas.fill", label: s.mapSatellite ? "Mappa standard" : "Satellite", on: false) {
                model.mutate(sync: false) { $0.settings.mapSatellite.toggle() }
            }
        }
        .padding(.trailing, 12)
    }

    private func roundButton(_ icon: String, label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(on ? m3.primary : Color.primary)
                .frame(width: 48, height: 48)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func bottomPanel(pins: [Event], events: [Event]) -> some View {
        if pins.isEmpty {
            emptyCard(events: events)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(pins) { e in
                            MapEventCard(event: e, selected: selectedID == e.id) {
                                fly(to: e, select: true)
                            }
                            .id(e.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 16)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
                .padding(.bottom, 8)
                .onChange(of: selectedID) { _, id in
                    guard let id else { return }
                    withAnimation(.m3Spatial) { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
    }

    private func emptyCard(events: [Event]) -> some View {
        let filter = model.data.settings.mapFilter
        let anyPlace = events.contains { !$0.location.isEmpty }
        return HStack(spacing: 14) {
            IconBadge(icon: "mappin.slash", tones: m3.primaryTones, size: 48, cookie: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(filter == .past ? "Nessun evento passato sulla mappa" : "Nessun evento sulla mappa")
                    .font(.m3TitleSmall)
                Text(anyPlace
                     ? "Gli eventi compaiono qui quando il loro luogo viene trovato. Puoi sceglierlo a mano dall'evento › Modifica › Luogo."
                     : "Scrivi il Luogo negli eventi (città, indirizzo, parco…): li vedrai sul globo.")
                    .font(.m3BodySmall).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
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

/// Card of the bottom carousel: tap to fly there, "Apri" for the detail.
struct MapEventCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let event: Event
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        let hero = countdown.hero
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    IconBadge(icon: cat.icon, tones: tones, size: 30, filled: !countdown.isPast)
                    Text(cat.name).font(.m3LabelMedium).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(event.title.isEmpty ? cat.name : event.title)
                    .font(.m3TitleMedium).lineLimit(2)
                    .foregroundStyle(Color.primary)
                Text(Format.eventDate(event)).font(.m3BodySmall).foregroundStyle(.secondary).lineLimit(1)
                if let label = event.place?.label, !label.isEmpty {
                    Label(label, systemImage: "mappin").font(.m3BodySmall).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(hero.value)
                    .font(.system(size: hero.value.count > 3 ? 26 : 36, weight: .black, design: .rounded))
                    .foregroundStyle(countdown.isPast ? Color.secondary : tones.accent)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text(hero.caption).font(.m3LabelSmall).foregroundStyle(.secondary)
                Spacer(minLength: 6)
                if selected {
                    NavigationLink(value: EventRoute(id: event.id)) {
                        Label("Apri", systemImage: "arrow.up.right")
                            .font(.m3LabelLarge)
                            .padding(.horizontal, 12).frame(height: 32)
                            .foregroundStyle(tones.onAccent)
                            .background(tones.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .padding(16)
        .frame(width: 300, height: 150, alignment: .topLeading)
        .glassEffect(selected ? .regular.tint(tones.accent.opacity(0.25)) : .regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(selected ? tones.accent : Color.clear, lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture(perform: onTap)
        .animation(.m3Spatial, value: selected)
    }
}
