import Foundation
import MapKit
import EventiCore

/// A place found by the search.
struct PlaceResult: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    func geoPlace(query: String, manual: Bool) -> GeoPlace {
        GeoPlace(latitude: latitude, longitude: longitude, label: subtitle.isEmpty ? name : "\(name), \(subtitle)", query: query, manual: manual)
    }
}

/// Turns the "Luogo" text of the events into coordinates with Apple's
/// search (MapKit, free, no key). Each place is looked up once: the result
/// is stored in the event (`Event.place`) and travels with the backup.
/// Requests go one at a time with a pause, so Apple never throttles them.
@MainActor
@Observable
final class GeocodingService {
    static let shared = GeocodingService()

    /// Events still waiting for coordinates (shown on the map).
    private(set) var pending = 0
    private(set) var isRunning = false
    /// Place texts that found nothing in this session (not retried until relaunch).
    @ObservationIgnored private var notFound: Set<String> = []
    @ObservationIgnored private var scheduled: Task<Void, Never>?

    private var model: AppModel { AppModel.shared }

    /// Search for a place; best results first.
    func search(_ query: String, limit: Int = 8) async -> [PlaceResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = q
        request.resultTypes = [.address, .pointOfInterest]
        do {
            let response = try await MKLocalSearch(request: request).start()
            return response.mapItems.prefix(limit).map { item in
                let c = item.placemark.coordinate
                let name = item.name ?? q
                let subtitle = Self.subtitle(item, name: name)
                return PlaceResult(name: name, subtitle: subtitle, latitude: c.latitude, longitude: c.longitude)
            }
        } catch {
            return []
        }
    }

    private static func subtitle(_ item: MKMapItem, name: String) -> String {
        let p = item.placemark
        var parts: [String] = []
        for part in [p.locality, p.administrativeArea, p.country] {
            if let part, !part.isEmpty, part != name, !parts.contains(part) { parts.append(part) }
        }
        return parts.prefix(2).joined(separator: ", ")
    }

    /// After a change: look up the places that need it, a moment later.
    func schedule() {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.resolveMissing()
        }
    }

    /// Finds coordinates for every event whose place text has none (or changed).
    func resolveMissing() async {
        guard !isRunning else { return }
        isRunning = true
        defer {
            isRunning = false
            pending = 0
        }
        while true {
            let todo = model.data.events.filter { MapLogic.needsGeocoding($0) && !notFound.contains(MapLogic.normalizedQuery($0.location)) }
            pending = todo.count
            guard let event = todo.first else { return }
            let query = MapLogic.normalizedQuery(event.location)
            let found = await search(event.location, limit: 1).first
            if Task.isCancelled { return }
            if let found {
                // Same text in other events: same place, no extra request.
                let place = found.geoPlace(query: event.location, manual: false)
                model.mutate { d in
                    for i in d.events.indices where MapLogic.normalizedQuery(d.events[i].location) == query && MapLogic.needsGeocoding(d.events[i]) {
                        d.events[i].place = place
                    }
                }
            } else {
                notFound.insert(query)
            }
            try? await Task.sleep(for: .milliseconds(700))
        }
    }

    /// Text of the event's place with no result (shown in the editor).
    func wasNotFound(_ location: String) -> Bool {
        notFound.contains(MapLogic.normalizedQuery(location))
    }

    func retry(_ location: String) {
        notFound.remove(MapLogic.normalizedQuery(location))
        schedule()
    }
}
