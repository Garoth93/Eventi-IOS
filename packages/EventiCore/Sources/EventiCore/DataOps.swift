import Foundation

/// Every change to the data goes through these functions.
extension AppData {
    /// Adds or replaces an event. Values of fields the category does not
    /// have (left over from a category change) are dropped.
    public mutating func upsert(_ event: Event, now: Date = Date()) {
        var e = event
        e.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        e.location = e.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if let end = e.end, end < e.start { e.end = nil }
        if e.location.isEmpty { e.place = nil }
        if let cat = category(e.categoryID) {
            let keep = Set(cat.fields.map(\.id.uuidString))
            e.values = e.values.filter { keep.contains($0.key) && !$0.value.isEmpty }
        }
        e.updatedAt = now
        if let i = events.firstIndex(where: { $0.id == e.id }) {
            e.createdAt = events[i].createdAt
            events[i] = e
        } else {
            e.createdAt = now
            events.append(e)
        }
    }

    public mutating func deleteEvent(_ id: UUID) {
        events.removeAll { $0.id == id }
    }

    /// Copy of an event moved by `years` (next edition of a race): the
    /// "after the event" values (real time) and the bib are not copied.
    public func duplicate(_ e: Event, years: Int, calendar: Calendar = .eventi) -> Event {
        let shift = { (d: Date) in calendar.date(byAdding: .year, value: years, to: d) ?? d }
        var copy = Event(title: e.title, categoryID: e.categoryID, start: shift(e.start), end: e.end.map(shift), allDay: e.allDay,
                         location: e.location, notes: e.notes, values: e.values)
        let cat = category(of: e)
        for f in cat.fields where f.afterEvent || f.role == .bib {
            copy.set(nil, for: f)
        }
        return copy
    }

    public mutating func upsert(_ category: EventCategory) {
        var c = category
        c.name = c.name.trimmingCharacters(in: .whitespacesAndNewlines)
        c.fields = c.fields.map { f in
            var f = f
            f.name = f.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return f
        }.filter { !$0.name.isEmpty }
        if let i = categories.firstIndex(where: { $0.id == c.id }) {
            categories[i] = c
        } else {
            categories.append(c)
        }
    }

    public func eventCount(in categoryID: UUID) -> Int {
        events.filter { $0.categoryID == categoryID }.count
    }

    /// Removes a category: its events move to `moveTo`, or are deleted when nil.
    /// The last category cannot be removed.
    @discardableResult
    public mutating func deleteCategory(_ id: UUID, moveTo: UUID?) -> Bool {
        guard categories.count > 1, categories.contains(where: { $0.id == id }) else { return false }
        if let moveTo, moveTo != id, category(moveTo) != nil {
            for i in events.indices where events[i].categoryID == id {
                events[i].categoryID = moveTo
            }
            // Values of fields the new category does not have are dropped.
            for e in events where e.categoryID == moveTo { upsert(e, now: e.updatedAt) }
        } else {
            events.removeAll { $0.categoryID == id }
        }
        categories.removeAll { $0.id == id }
        settings.filterCategoryIDs.remove(id)
        return true
    }

    public mutating func moveCategories(from source: IndexSet, to destination: Int) {
        let moving = source.sorted().map { categories[$0] }
        var rest = categories.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let before = source.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: max(0, min(rest.count, destination - before)))
        categories = rest
    }

    /// Restores a backup but keeps the device-only settings.
    public mutating func restore(_ backup: BackupFile) {
        let keepSync = settings.calendarSync
        self = backup.data
        settings.calendarSync = keepSync
        if categories.isEmpty { categories = Presets.categories }
        revision += 1
    }
}
