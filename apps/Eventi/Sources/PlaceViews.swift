import SwiftUI
import MapKit
import EventiCore

/// Choose the exact place of an event: search results, or a tap on the map.
struct LocationPickerView: View {
    @Environment(GeocodingService.self) private var geo
    @Environment(\.m3) private var m3
    @Environment(\.dismiss) private var dismiss
    let initialQuery: String
    let current: GeoPlace?
    let onPick: (PlaceResult) -> Void

    @State private var query = ""
    @State private var results: [PlaceResult] = []
    @State private var chosen: PlaceResult?
    @State private var searching = false
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                MapReader { proxy in
                    Map(position: $position) {
                        if let chosen {
                            Marker(chosen.name, systemImage: "mappin", coordinate: chosen.coordinate)
                                .tint(m3.primary)
                        }
                    }
                    .mapStyle(.hybrid(elevation: .realistic, pointsOfInterest: .including([.stadium, .park, .beach, .nationalPark, .publicTransport])))
                    .onTapGesture { point in
                        guard let c = proxy.convert(point, from: .local) else { return }
                        let name = query.trimmingCharacters(in: .whitespaces).isEmpty ? "Punto sulla mappa" : query
                        chosen = PlaceResult(name: name, subtitle: String(format: "%.4f, %.4f", c.latitude, c.longitude),
                                             latitude: c.latitude, longitude: c.longitude)
                    }
                }
                .frame(height: 280)
                .overlay(alignment: .bottom) {
                    Text("Tocca la mappa per mettere il punto esatto")
                        .font(.m3LabelMedium)
                        .padding(.horizontal, 12).frame(height: 28)
                        .glassEffect(.regular, in: Capsule())
                        .padding(.bottom, 10)
                }

                List {
                    if searching {
                        HStack { ShapeLoader(color: m3.primary, size: 26); Text("Cerco…").foregroundStyle(.secondary) }
                    } else if results.isEmpty && !query.isEmpty {
                        Text("Nessun risultato: prova con città e nome del luogo, oppure tocca la mappa.").foregroundStyle(.secondary)
                    }
                    ForEach(results) { r in
                        Button {
                            choose(r)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill").font(.system(size: 26)).foregroundStyle(m3.primary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.name).foregroundStyle(Color.primary)
                                    if !r.subtitle.isEmpty { Text(r.subtitle).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                if chosen?.id == r.id { Image(systemName: "checkmark").foregroundStyle(m3.primary) }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Scegli il luogo")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Città, indirizzo, parco…")
            .onSubmit(of: .search) { Task { await runSearch() } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Usa", systemImage: "checkmark") {
                        if let chosen { onPick(chosen) }
                        dismiss()
                    }
                    .disabled(chosen == nil)
                }
            }
            .task {
                query = initialQuery
                if let current {
                    chosen = PlaceResult(name: current.label, subtitle: "", latitude: current.latitude, longitude: current.longitude)
                    position = .camera(MapCamera(centerCoordinate: current.coordinate, distance: 8_000, heading: 0, pitch: 0))
                }
                if !initialQuery.isEmpty { await runSearch() }
            }
        }
    }

    private func choose(_ r: PlaceResult) {
        chosen = r
        withAnimation(.smooth(duration: 1.2)) {
            position = .camera(MapCamera(centerCoordinate: r.coordinate, distance: 8_000, heading: 0, pitch: 0))
        }
    }

    private func runSearch() async {
        searching = true
        results = await geo.search(query)
        searching = false
        if current == nil, let first = results.first { choose(first) }
    }
}

/// 3D view of the event's place in the detail screen.
struct PlaceMapCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.openURL) private var openURL
    let event: Event
    let place: GeoPlace

    var body: some View {
        let cat = model.data.category(of: event)
        let tones = m3.tones(cat.colorHex)
        VStack(spacing: 0) {
            Map(initialPosition: .camera(MapCamera(centerCoordinate: place.coordinate, distance: 5_000, heading: 20, pitch: 60))) {
                Annotation(event.title, coordinate: place.coordinate, anchor: .bottom) {
                    EventPin(event: event, category: cat, tones: tones, now: model.now, selected: false)
                }
                .annotationTitles(.hidden)
            }
            .mapStyle(.hybrid(elevation: .realistic, pointsOfInterest: .excludingAll))
            .disabled(true)
            .frame(height: 220)
            HStack(spacing: 10) {
                Label(place.label.isEmpty ? event.location : place.label, systemImage: "mappin.and.ellipse")
                    .font(.m3BodyMedium).lineLimit(2)
                    .foregroundStyle(m3.onSurface)
                Spacer(minLength: 4)
                Button {
                    model.mapFocusID = event.id
                    model.openedEventID = nil
                    model.tab = .map
                } label: {
                    Image(systemName: "globe.europe.africa.fill").font(.system(size: 17, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .foregroundStyle(tones.onContainer)
                        .background(tones.container, in: Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Mostra sul globo")
                // Tap: Google Maps (app if installed, else the web);
                // long press: choose Google Maps or Apple Maps.
                Menu {
                    Button { Directions.openGoogle(place) } label: { Label("Google Maps", systemImage: "g.circle") }
                    Button { if let url = Self.directionsURL(place) { openURL(url) } } label: { Label("Mappe di Apple", systemImage: "map") }
                } label: {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill").font(.system(size: 17, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .foregroundStyle(tones.onAccent)
                        .background(tones.accent, in: Circle())
                } primaryAction: {
                    Directions.openGoogle(place)
                }
                .accessibilityLabel("Naviga con Google Maps")
            }
            .padding(12)
            .background(m3.surfaceContainerLow)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    /// Apple Maps directions.
    static func directionsURL(_ p: GeoPlace) -> URL? {
        var c = URLComponents(string: "maps://")
        c?.queryItems = [URLQueryItem(name: "daddr", value: "\(p.latitude),\(p.longitude)"),
                         URLQueryItem(name: "q", value: p.label)]
        return c?.url
    }
}

/// Editor row under "Luogo": where the place was found, or how to set it.
struct PlaceStatusRow: View {
    @Environment(GeocodingService.self) private var geo
    @Environment(\.m3) private var m3
    let draft: Event
    /// Opens the place picker. The sheet lives on the whole editor, not on
    /// this row: a sheet attached to a Form row closed itself right away when
    /// the keyboard went down and the Form redrew the row.
    let onChoose: () -> Void

    var body: some View {
        let q = MapLogic.normalizedQuery(draft.location)
        if let p = draft.place, p.isValid, p.query == q, !q.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: p.manual ? "mappin.circle.fill" : "checkmark.seal.fill").foregroundStyle(m3.primary)
                Text(p.label).font(.footnote).lineLimit(2)
                Spacer()
                Button("Cambia", action: onChoose).font(.footnote.weight(.semibold))
            }
        } else if !q.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: geo.wasNotFound(draft.location) ? "questionmark.circle" : "mappin.and.ellipse")
                    .foregroundStyle(.secondary)
                Text(geo.wasNotFound(draft.location) ? "Luogo non trovato sulla mappa." : "Verrà cercato sulla mappa al salvataggio.")
                    .font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button("Scegli", action: onChoose).font(.footnote.weight(.semibold))
            }
        } else {
            Button(action: onChoose) {
                Label("Scegli sulla mappa", systemImage: "map").font(.footnote.weight(.semibold))
            }
        }
    }
}

/// Directions in Google Maps: the app when installed (needs
/// `comgooglemaps` in LSApplicationQueriesSchemes), otherwise Google Maps on
/// the web (which hands over to the app when it can).
enum Directions {
    static func googleAppURL(_ p: GeoPlace) -> URL? {
        URL(string: "comgooglemaps://?daddr=\(p.latitude),\(p.longitude)&directionsmode=driving")
    }

    static func googleWebURL(_ p: GeoPlace) -> URL? {
        var c = URLComponents(string: "https://www.google.com/maps/dir/")
        c?.queryItems = [URLQueryItem(name: "api", value: "1"),
                         URLQueryItem(name: "destination", value: "\(p.latitude),\(p.longitude)")]
        return c?.url
    }

    @MainActor
    static func openGoogle(_ p: GeoPlace) {
        if let app = googleAppURL(p), UIApplication.shared.canOpenURL(app) {
            UIApplication.shared.open(app)
        } else if let web = googleWebURL(p) {
            UIApplication.shared.open(web)
        }
    }
}
