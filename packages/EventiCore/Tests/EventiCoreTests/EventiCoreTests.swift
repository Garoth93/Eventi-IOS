import XCTest
@testable import EventiCore

/// Synthetic data only: no real events or races.
enum Synthetic {
    static var cal: Calendar {
        var c = Calendar.eventi
        c.timeZone = TimeZone(identifier: "Europe/Rome")!
        return c
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func race(_ title: String, on day: Date, km: Double? = nil, target: TimeInterval? = nil, final: TimeInterval? = nil, bib: String? = nil) -> Event {
        var e = Event(title: title, categoryID: Presets.raceCategoryID, start: day, now: date(2026, 1, 1))
        let cat = Presets.raceCategory
        if let km { e.set(.number(km), for: cat.field(.distance)!) }
        if let target { e.set(.number(target), for: cat.field(.targetTime)!) }
        if let final { e.set(.number(final), for: cat.field(.finalTime)!) }
        if let bib { e.set(.text(bib), for: cat.field(.bib)!) }
        return e
    }
}

final class CountdownTests: XCTestCase {
    let cal = Synthetic.cal
    let now = Synthetic.date(2026, 11, 27, 18, 30)

    func testUpcomingTodayPast() {
        let tomorrow = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 11, 28, 9))
        XCTAssertEqual(Countdown(event: tomorrow, now: now, calendar: cal), .upcoming(days: 1))
        XCTAssertEqual(Countdown(event: tomorrow, now: now, calendar: cal).label, "Domani")

        let later = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 12, 9))
        XCTAssertEqual(Countdown(event: later, now: now, calendar: cal), .upcoming(days: 12))
        XCTAssertEqual(Countdown(event: later, now: now, calendar: cal).label, "Tra 12 giorni")

        let today = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 11, 27, 8))
        XCTAssertEqual(Countdown(event: today, now: now, calendar: cal), .today)

        let past = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 11, 22))
        XCTAssertEqual(Countdown(event: past, now: now, calendar: cal), .past(days: 5))
        XCTAssertEqual(Countdown(event: past, now: now, calendar: cal).label, "5 giorni fa")
        XCTAssertTrue(Countdown(event: past, now: now, calendar: cal).isPast)
    }

    func testMultiDayOngoing() {
        let e = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 11, 26), end: Synthetic.date(2026, 11, 29))
        XCTAssertEqual(Countdown(event: e, now: now, calendar: cal), .ongoing(day: 2, total: 4))
        XCTAssertTrue(DayMath.event(e, covers: Synthetic.date(2026, 11, 29, 12), calendar: cal))
        XCTAssertFalse(DayMath.event(e, covers: Synthetic.date(2026, 11, 30), calendar: cal))
    }

    func testDSTDoesNotBreakDayCount() {
        // 29 March 2026: clocks go forward in Rome.
        let e = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 3, 30))
        XCTAssertEqual(Countdown(event: e, now: Synthetic.date(2026, 3, 28, 23), calendar: cal), .upcoming(days: 2))
    }
}

final class QueryTests: XCTestCase {
    let cal = Synthetic.cal
    let now = Synthetic.date(2026, 11, 27, 12)

    func data() -> AppData {
        var d = AppData.initial()
        d.events = [
            Synthetic.race("Mezza TEST di Città", on: Synthetic.date(2027, 3, 15), km: 21.0975, target: 6_300, bib: "B123"),
            Synthetic.race("Corsa TEST passata", on: Synthetic.date(2026, 10, 1), km: 10, target: 2_700, final: 2_640),
            Synthetic.race("Corsa TEST vecchia", on: Synthetic.date(2025, 5, 1), km: 5),
            Event(title: "Visita TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 12, 2, 10), allDay: false, location: "Ambulatorio"),
            Event(title: "Viaggio TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2026, 11, 26), end: Synthetic.date(2026, 11, 28))
        ]
        return d
    }

    func testUpcomingAndPast() {
        let d = data()
        XCTAssertEqual(EventQuery.upcoming(d.events, now: now, calendar: cal).map(\.title), ["Viaggio TEST", "Visita TEST", "Mezza TEST di Città"])
        XCTAssertEqual(EventQuery.past(d.events, now: now, calendar: cal).map(\.title), ["Corsa TEST passata", "Corsa TEST vecchia"])
    }

    func testFilter() {
        let d = data()
        XCTAssertEqual(EventQuery.filter(d.events, categories: [Presets.otherCategoryID]).count, 2)
        XCTAssertEqual(EventQuery.filter(d.events, categories: []).count, 5)
    }

    func testSearchIgnoresAccentsAndCase() {
        let d = data()
        XCTAssertEqual(EventQuery.search("citta", in: d, now: now, calendar: cal).map(\.title), ["Mezza TEST di Città"])
        XCTAssertEqual(EventQuery.search("b123", in: d, now: now, calendar: cal).count, 1, "text fields are searchable")
        XCTAssertEqual(EventQuery.search("ambulatorio visita", in: d, now: now, calendar: cal).count, 1)
        XCTAssertEqual(EventQuery.search("gare corsa", in: d, now: now, calendar: cal).map(\.title),
                       ["Mezza TEST di Città", "Corsa TEST passata", "Corsa TEST vecchia"], "category name; upcoming first, then past")
        XCTAssertTrue(EventQuery.search("   ", in: d, now: now, calendar: cal).isEmpty)
    }

    func testMonthAndDay() {
        let d = data()
        XCTAssertEqual(EventQuery.inMonth(Synthetic.date(2026, 11, 10), d.events, calendar: cal).map(\.title), ["Viaggio TEST"])
        XCTAssertEqual(EventQuery.on(Synthetic.date(2026, 11, 28), d.events, calendar: cal).map(\.title), ["Viaggio TEST"])
        let groups = EventQuery.groupedByMonth(EventQuery.upcoming(d.events, now: now, calendar: cal), calendar: cal)
        XCTAssertEqual(groups.map(\.events.count), [1, 1, 1])
    }

    func testStats() {
        let d = data()
        let s = SummaryStats(data: d, events: d.events, now: now, calendar: cal)
        XCTAssertEqual(s.upcoming, 3)
        XCTAssertEqual(s.next30Days, 2)
        XCTAssertEqual(s.racesThisYear, 1)
        XCTAssertEqual(s.racesDoneThisYear, 1)
        XCTAssertEqual(s.kmRacedThisYear, 10, accuracy: 0.001)
    }
}

final class MonthGridTests: XCTestCase {
    func testNovember2026StartsOnSunday() {
        let g = MonthGrid(month: Synthetic.date(2026, 11, 15), calendar: Synthetic.cal)
        XCTAssertEqual(g.weeks.count, 6)
        XCTAssertTrue(g.weeks.allSatisfy { $0.count == 7 })
        // 1 Nov 2026 is a Sunday: six days of October before it.
        XCTAssertEqual(g.weeks[0].map(\.number), [26, 27, 28, 29, 30, 31, 1])
        XCTAssertEqual(g.weeks[0].map(\.inMonth), [false, false, false, false, false, false, true])
        XCTAssertEqual(g.weeks.flatMap { $0 }.filter(\.inMonth).count, 30)
    }

    func testFebruary2027() {
        let g = MonthGrid(month: Synthetic.date(2027, 2, 1), calendar: Synthetic.cal)
        // 1 Feb 2027 is a Monday, 28 days: exactly four weeks.
        XCTAssertEqual(g.weeks.count, 4)
        XCTAssertEqual(g.weeks[0].first?.number, 1)
    }

    func testWeekdaySymbols() {
        XCTAssertEqual(MonthGrid.weekdaySymbols(calendar: Synthetic.cal), ["L", "M", "M", "G", "V", "S", "D"])
    }

    func testAddingMonths() {
        let cal = Synthetic.cal
        let m = MonthGrid.adding(months: 2, to: Synthetic.date(2026, 11, 30), calendar: cal)
        XCTAssertEqual(cal.dateComponents([.year, .month, .day], from: m), DateComponents(year: 2027, month: 1, day: 1))
    }
}

final class RaceMathTests: XCTestCase {
    func testParseDuration() {
        XCTAssertEqual(RaceMath.parseDuration("1:45:00"), 6_300)
        XCTAssertEqual(RaceMath.parseDuration("45:30"), 2_730)
        XCTAssertEqual(RaceMath.parseDuration("1h45"), 6_300)
        XCTAssertEqual(RaceMath.parseDuration("1h 45m 10s"), 6_310)
        XCTAssertEqual(RaceMath.parseDuration("45'30\""), 2_730)
        XCTAssertEqual(RaceMath.parseDuration("50 min"), 3_000)
        XCTAssertEqual(RaceMath.parseDuration("90"), 5_400)
        XCTAssertNil(RaceMath.parseDuration("1:75"))
        XCTAssertNil(RaceMath.parseDuration("abc"))
        XCTAssertNil(RaceMath.parseDuration(""))
    }

    func testFormat() {
        XCTAssertEqual(RaceMath.formatDuration(6_300), "1:45:00")
        XCTAssertEqual(RaceMath.formatDuration(2_730), "45:30")
        XCTAssertEqual(RaceMath.formatPace(299), "4:59 /km")
        XCTAssertEqual(RaceMath.formatDelta(-60), "−1:00")
        XCTAssertEqual(RaceMath.formatDelta(95), "+1:35")
    }

    func testInfoAndPace() {
        let e = Synthetic.race("TEST", on: Synthetic.date(2026, 10, 1), km: 10, target: 3_000, final: 2_940, bib: "77")
        let i = RaceMath.info(e, category: Presets.raceCategory)
        XCTAssertEqual(i.targetPace, 300)
        XCTAssertEqual(i.finalPace, 294)
        XCTAssertEqual(i.delta, -60)
        XCTAssertEqual(i.bib, "77")
        XCTAssertEqual(RaceMath.distanceName(21.0975), "Mezza maratona")
        XCTAssertTrue(Presets.raceCategory.isRace)
        XCTAssertFalse(Presets.otherCategory.isRace)
    }

    func testLinks() {
        XCTAssertEqual(Links.url("www.example.com/iscrizioni")?.absoluteString, "https://www.example.com/iscrizioni")
        XCTAssertEqual(Links.url("http://example.org")?.absoluteString, "http://example.org")
        XCTAssertNil(Links.url("non un link"))
        XCTAssertEqual(Links.displayHost("https://www.example.com/a"), "example.com")
    }

    func testNumbers() {
        XCTAssertEqual(Format.parseNumber("21,0975"), 21.0975)
        XCTAssertEqual(Format.parseNumber("42.195"), 42.195)
        XCTAssertEqual(Format.parseNumber("1.000,5"), 1_000.5)
        XCTAssertNil(Format.parseNumber("x"))
    }
}

final class DataOpsTests: XCTestCase {
    func testUpsertDropsForeignValues() {
        var d = AppData.initial()
        var e = Synthetic.race("TEST", on: Synthetic.date(2027, 1, 1), km: 10)
        d.upsert(e)
        XCTAssertEqual(d.events.count, 1)
        e.categoryID = Presets.otherCategoryID
        d.upsert(e)
        XCTAssertEqual(d.events.count, 1)
        XCTAssertTrue(d.events[0].values.isEmpty)
    }

    func testDuplicateNextYearDropsResultAndBib() {
        let d = AppData.initial()
        let e = Synthetic.race("TEST", on: Synthetic.date(2026, 4, 12, 9), km: 21.0975, target: 6_300, final: 6_200, bib: "12")
        let copy = d.duplicate(e, years: 1, calendar: Synthetic.cal)
        XCTAssertNotEqual(copy.id, e.id)
        XCTAssertEqual(Synthetic.cal.component(.year, from: copy.start), 2027)
        let i = RaceMath.info(copy, category: Presets.raceCategory)
        XCTAssertEqual(i.km, 21.0975)
        XCTAssertEqual(i.target, 6_300)
        XCTAssertNil(i.result)
        XCTAssertNil(i.bib)
    }

    func testDeleteCategoryMovesOrDeletesEvents() {
        var d = AppData.initial()
        d.upsert(Synthetic.race("A TEST", on: Synthetic.date(2027, 1, 1), km: 5))
        d.upsert(Synthetic.race("B TEST", on: Synthetic.date(2027, 2, 1), km: 5))
        d.settings.filterCategoryIDs = [Presets.raceCategoryID]
        var moved = d
        XCTAssertTrue(moved.deleteCategory(Presets.raceCategoryID, moveTo: Presets.otherCategoryID))
        XCTAssertEqual(moved.events.count, 2)
        XCTAssertTrue(moved.events.allSatisfy { $0.categoryID == Presets.otherCategoryID && $0.values.isEmpty })
        XCTAssertTrue(moved.settings.filterCategoryIDs.isEmpty)
        XCTAssertFalse(moved.deleteCategory(Presets.otherCategoryID, moveTo: nil), "the last category stays")

        var deleted = d
        XCTAssertTrue(deleted.deleteCategory(Presets.raceCategoryID, moveTo: nil))
        XCTAssertTrue(deleted.events.isEmpty)
    }

    func testMoveCategories() {
        var d = AppData.initial()
        let third = EventCategory(name: "TEST", colorHex: "#00838f", icon: "star.fill")
        d.upsert(third)
        d.moveCategories(from: IndexSet(integer: 2), to: 0)
        XCTAssertEqual(d.categories.map(\.name), ["TEST", "Gare di corsa", "Altri eventi"])
        d.moveCategories(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(d.categories.map(\.name), ["Gare di corsa", "Altri eventi", "TEST"])
    }

    func testDeepLink() {
        let e = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Date())
        XCTAssertEqual(Event.id(fromDeepLink: e.deepLink), e.id)
        XCTAssertNil(Event.id(fromDeepLink: URL(string: "https://example.com/event/x")!))
    }
}

final class CalendarAndBackupTests: XCTestCase {
    func testCalendarEntry() {
        let cal = Synthetic.cal
        var e = Synthetic.race("Gara TEST", on: Synthetic.date(2027, 4, 11, 9, 30), km: 10, target: 3_000)
        e.allDay = false
        e.notes = "Ritiro pacco gara il sabato"
        let entry = CalendarEntry(event: e, category: Presets.raceCategory, alarm: .oneDay, calendar: cal)
        XCTAssertEqual(entry.title, "Gara TEST")
        XCTAssertEqual(entry.end.timeIntervalSince(entry.start), 3_600, "50 minutes target rounded up to the quarter hour")
        XCTAssertEqual(entry.alarmOffset, -86_400)
        XCTAssertEqual(entry.url, e.deepLink)
        XCTAssertTrue(entry.notes.contains("Tempo obiettivo: 50:00 (5:00 /km)"))
        XCTAssertTrue(entry.notes.contains("Ritiro pacco gara"))

        var allDay = e
        allDay.allDay = true
        let a = CalendarEntry(event: allDay, category: Presets.raceCategory, alarm: .oneDay, calendar: cal)
        XCTAssertEqual(a.start, Synthetic.date(2027, 4, 11))
        XCTAssertEqual(a.alarmOffset, -86_400 + 9 * 3_600)
        XCTAssertNil(CalendarAlarm.none.offset(allDay: true))
    }

    func testChunks() {
        let a = Date(timeIntervalSince1970: 0)
        let chunks = CalendarMirror.chunks(start: a, end: a.addingTimeInterval(2_500 * 86_400))
        XCTAssertEqual(chunks.count, 3)
        XCTAssertEqual(chunks.last?.1, a.addingTimeInterval(2_500 * 86_400))
    }

    func testBackupRoundTripAndFingerprint() throws {
        var d = AppData.initial()
        d.upsert(Synthetic.race("TEST", on: Synthetic.date(2027, 1, 1), km: 5), now: Synthetic.date(2026, 11, 1))
        let file = BackupFile(data: d, now: Synthetic.date(2026, 11, 27))
        let decoded = try BackupFile.decode(try file.encoded())
        XCTAssertEqual(decoded, file)

        var later = d
        later.revision += 5
        XCTAssertEqual(CloudBackupPlan.fingerprint(file), CloudBackupPlan.fingerprint(BackupFile(data: later)), "time and revision ignored")
        later.events[0].title = "TEST 2"
        XCTAssertNotEqual(CloudBackupPlan.fingerprint(file), CloudBackupPlan.fingerprint(BackupFile(data: later)))
    }

    func testBackupRejectsOtherApps() {
        let json = #"{"version":1,"app":"Cresta","exportedAt":"2026-11-27T10:00:00Z","data":{}}"#
        XCTAssertThrowsError(try BackupFile.decode(Data(json.utf8))) { XCTAssertEqual($0 as? BackupError, .wrongApp) }
        XCTAssertThrowsError(try BackupFile.decode(Data("nope".utf8))) { XCTAssertEqual($0 as? BackupError, .unreadable) }
    }

    func testRestoreKeepsCalendarSyncSetting() {
        var device = AppData.initial()
        device.settings.calendarSync = true
        var other = AppData.initial()
        other.settings.calendarSync = false
        other.upsert(Synthetic.race("TEST", on: Synthetic.date(2027, 1, 1)))
        device.restore(BackupFile(data: other))
        XCTAssertTrue(device.settings.calendarSync)
        XCTAssertEqual(device.events.count, 1)
    }

    func testBackupNames() {
        let names = ["Eventi-backup-latest.json", ".Eventi-backup-2026-11-20.json.icloud", "Eventi-backup-2026-11-27.json", "altro.txt"]
        let entries = CloudBackupPlan.entries(fromFileNames: names)
        XCTAssertEqual(entries.map(\.name), ["Eventi-backup-latest.json", "Eventi-backup-2026-11-27.json", "Eventi-backup-2026-11-20.json"])
        XCTAssertEqual(CloudBackupPlan.namesToPrune(names, keep: 1), ["Eventi-backup-2026-11-20.json"])
    }

    func testTolerantDecoding() throws {
        let json = #"{"categories":[{"name":"X","fields":[{"name":"Campo","kind":"sconosciuto"}]}],"settings":{"showPast":true}}"#
        let d = try JSONFileStore<AppData>.decoder.decode(AppData.self, from: Data(json.utf8))
        XCTAssertEqual(d.categories.first?.fields.first?.kind, .text)
        XCTAssertTrue(d.settings.showPast)
        XCTAssertEqual(d.settings.calendarAlarm, .oneDay)
    }
}

final class AttachmentTests: XCTestCase {
    func category() -> EventCategory {
        var c = Presets.raceCategory
        c.fields.append(FieldDefinition(name: "Documenti", kind: .attachments))
        return c
    }

    func testNamesAndKinds() {
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
        let a = Attachment(id: id, name: "../Certificato TEST.PDF", size: 2_048)
        XCTAssertEqual(a.name, "Certificato TEST.PDF")
        XCTAssertEqual(a.storedName, "00000000-0000-4000-8000-000000000001.pdf")
        XCTAssertEqual(a.kind, .pdf)
        XCTAssertEqual(AttachmentKind(fileName: "x.HEIC"), .image)
        XCTAssertEqual(AttachmentKind(fileName: "senza estensione"), .other)
        XCTAssertEqual(AttachmentPlan.storedName(id: id, originalName: "nota"), id.uuidString)
        XCTAssertEqual(AttachmentPlan.cleanName("   "), "File")
        XCTAssertEqual(AttachmentPlan.formatSize(512), "512 byte")
        XCTAssertEqual(AttachmentPlan.formatSize(2_048), "2 KB")
        XCTAssertTrue(AttachmentPlan.photoName(index: 2, ext: "HEIC").hasSuffix(" 2.heic"))
    }

    func testValueEmptinessAndFormat() {
        let field = FieldDefinition(name: "Documenti", kind: .attachments)
        XCTAssertTrue(FieldValue.files([]).isEmpty)
        let one = FieldValue.files([Attachment(name: "Iscrizione TEST.pdf", size: 10)])
        XCTAssertFalse(one.isEmpty)
        XCTAssertEqual(Format.value(one, of: field), "Iscrizione TEST.pdf")
        let two = FieldValue.files([Attachment(name: "a.pdf", size: 1), Attachment(name: "b.jpg", size: 1)])
        XCTAssertEqual(Format.value(two, of: field), "2 file: a.pdf, b.jpg")
    }

    func testOrphansSearchAndBackup() {
        var d = AppData.initial()
        let cat = category()
        d.upsert(cat)
        let kept = Attachment(name: "Pettorale TEST.jpg", size: 100)
        var e = Synthetic.race("Gara TEST", on: Synthetic.date(2027, 5, 1))
        e.set(.files([kept]), for: cat.fields.last!)
        d.upsert(e)
        XCTAssertEqual(d.events[0].values.count, 1, "attachment value survives upsert")

        XCTAssertEqual(AttachmentPlan.orphans(existing: [kept.storedName, "vecchio.pdf", ".DS_Store"], data: d), ["vecchio.pdf"])
        XCTAssertEqual(BackupFile(data: d).attachmentNames, [kept.storedName])
        XCTAssertEqual(AttachmentPlan.missing([kept.storedName], existing: [".\(kept.storedName).icloud"]), [])
        XCTAssertEqual(AttachmentPlan.missing([kept.storedName], existing: []), [kept.storedName])
        XCTAssertEqual(EventQuery.search("pettorale test", in: d).count, 1, "file names are searchable")

        d.deleteEvent(e.id)
        XCTAssertEqual(AttachmentPlan.orphans(existing: [kept.storedName], data: d), [kept.storedName])
    }

    func testAttachmentDecodingIsTolerant() throws {
        let json = #"{"name":"x.pdf"}"#
        let a = try JSONFileStore<Attachment>.decoder.decode(Attachment.self, from: Data(json.utf8))
        XCTAssertTrue(a.storedName.hasSuffix(".pdf"))
        let old = #"{"text":"ciao"}"#
        let v = try JSONFileStore<FieldValue>.decoder.decode(FieldValue.self, from: Data(old.utf8))
        XCTAssertNil(v.files)
    }
}

final class MapLogicTests: XCTestCase {
    let cal = Synthetic.cal
    let now = Synthetic.date(2026, 12, 1, 10)
    // Synthetic coordinates, invented around 10°N 20°E.
    let a = GeoPlace(latitude: 10, longitude: 20, label: "Luogo A TEST", query: "Luogo A")
    let b = GeoPlace(latitude: 11, longitude: 21, label: "Luogo B TEST", query: "Luogo B")

    func event(_ title: String, _ day: Date, place: GeoPlace?, location: String = "Luogo A") -> Event {
        var e = Event(title: title, categoryID: Presets.otherCategoryID, start: day, location: location)
        e.place = place
        return e
    }

    func testNeedsGeocoding() {
        XCTAssertFalse(MapLogic.needsGeocoding(event("X", now, place: nil, location: "  ")))
        XCTAssertTrue(MapLogic.needsGeocoding(event("X", now, place: nil)))
        XCTAssertFalse(MapLogic.needsGeocoding(event("X", now, place: a, location: "  luogo   A ")), "same text, other spacing/case")
        XCTAssertTrue(MapLogic.needsGeocoding(event("X", now, place: a, location: "Luogo C")), "text changed")
    }

    func testPinsAndRoute() {
        let events = [
            event("Futuro 2 TEST", Synthetic.date(2027, 3, 1), place: b),
            event("Futuro 1 TEST", Synthetic.date(2027, 1, 1), place: a),
            event("Passato TEST", Synthetic.date(2026, 5, 1), place: a),
            event("Senza luogo TEST", Synthetic.date(2027, 2, 1), place: nil)
        ]
        XCTAssertEqual(MapLogic.pins(events, filter: .upcoming, now: now, calendar: cal).map(\.title), ["Futuro 1 TEST", "Futuro 2 TEST"])
        XCTAssertEqual(MapLogic.pins(events, filter: .past, now: now, calendar: cal).map(\.title), ["Passato TEST"])
        XCTAssertEqual(MapLogic.pins(events, filter: .all, now: now, calendar: cal).count, 3)
        XCTAssertEqual(MapLogic.route(events, now: now, calendar: cal).map(\.label), ["Luogo A TEST", "Luogo B TEST"])
        XCTAssertEqual(MapLogic.route(Array(events.prefix(1)), now: now, calendar: cal), [], "one place, no route")
    }

    func testGeometry() {
        XCTAssertEqual(MapLogic.distanceKm(a, a), 0, accuracy: 0.001)
        XCTAssertEqual(MapLogic.distanceKm(a, b), 155, accuracy: 3)
        let west = GeoPlace(latitude: 0, longitude: 179, label: "", query: "")
        let east = GeoPlace(latitude: 0, longitude: -179, label: "", query: "")
        let c = MapLogic.center([west, east])!
        XCTAssertEqual(abs(c.longitude), 180, accuracy: 0.01, "center across the antimeridian")
        XCTAssertEqual(MapLogic.cameraDistance([a]), 800_000)
        XCTAssertGreaterThan(MapLogic.cameraDistance([a, GeoPlace(latitude: -30, longitude: 150, label: "", query: "")]), 5_000_000)
        XCTAssertEqual(MapLogic.distinctPlaces([a, a, b]), 2)
    }

    func testUrgency() {
        XCTAssertEqual(MapLogic.urgency(.today), 1)
        XCTAssertEqual(MapLogic.urgency(.upcoming(days: 1)), 1)
        XCTAssertEqual(MapLogic.urgency(.upcoming(days: 61)), 0)
        XCTAssertEqual(MapLogic.urgency(.past(days: 3)), 0)
    }

    func testPlaceSurvivesUpsertAndBackup() throws {
        var d = AppData.initial()
        d.upsert(event("TEST", Synthetic.date(2027, 1, 1), place: a))
        XCTAssertEqual(d.events[0].place, a)
        var cleared = d.events[0]
        cleared.location = " "
        d.upsert(cleared)
        XCTAssertNil(d.events[0].place, "no place text, no coordinates")
        d.events[0].place = b
        let back = try BackupFile.decode(try BackupFile(data: d, now: Synthetic.date(2026, 12, 1)).encoded())
        XCTAssertEqual(back.data.events[0].place, b)
    }
}

final class WaitProgressTests: XCTestCase {
    func testProgress() {
        let cal = Synthetic.cal
        let e = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2027, 1, 11), now: Synthetic.date(2027, 1, 1))
        XCTAssertEqual(DayMath.waitProgress(e, now: Synthetic.date(2027, 1, 1, 20), calendar: cal), 0)
        XCTAssertEqual(DayMath.waitProgress(e, now: Synthetic.date(2027, 1, 6), calendar: cal), 0.5, accuracy: 0.001)
        XCTAssertEqual(DayMath.waitProgress(e, now: Synthetic.date(2027, 1, 11), calendar: cal), 1)
        XCTAssertEqual(DayMath.waitProgress(e, now: Synthetic.date(2027, 3, 1), calendar: cal), 1)
        let sameDay = Event(title: "TEST", categoryID: Presets.otherCategoryID, start: Synthetic.date(2027, 1, 1, 9), now: Synthetic.date(2027, 1, 1, 8))
        XCTAssertEqual(DayMath.waitProgress(sameDay, now: Synthetic.date(2027, 1, 1, 10), calendar: cal), 1)
    }
}
