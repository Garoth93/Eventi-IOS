import Foundation

/// Categories of a fresh install and the choices offered by the editors.
/// Preset ids are fixed, so a restored backup keeps pointing to them.
public enum Presets {
    public static let raceCategoryID = UUID(uuidString: "5E1E0001-0000-4000-8000-000000000001")!
    public static let otherCategoryID = UUID(uuidString: "5E1E0001-0000-4000-8000-000000000002")!

    public enum RaceField {
        public static let distance = UUID(uuidString: "5E1E0002-0000-4000-8000-000000000001")!
        public static let targetTime = UUID(uuidString: "5E1E0002-0000-4000-8000-000000000002")!
        public static let bib = UUID(uuidString: "5E1E0002-0000-4000-8000-000000000003")!
        public static let signupLink = UUID(uuidString: "5E1E0002-0000-4000-8000-000000000004")!
        public static let finalTime = UUID(uuidString: "5E1E0002-0000-4000-8000-000000000005")!
    }

    public static var raceCategory: EventCategory {
        EventCategory(id: raceCategoryID, name: "Gare di corsa", colorHex: "#e8590c", icon: "figure.run", fields: [
            FieldDefinition(id: RaceField.distance, name: "Distanza", kind: .number, unit: "km", role: .distance),
            FieldDefinition(id: RaceField.targetTime, name: "Tempo obiettivo", kind: .duration, role: .targetTime),
            FieldDefinition(id: RaceField.bib, name: "Pettorale", kind: .text, role: .bib),
            FieldDefinition(id: RaceField.signupLink, name: "Link iscrizione", kind: .link, role: .signupLink),
            FieldDefinition(id: RaceField.finalTime, name: "Tempo reale", kind: .duration, afterEvent: true, role: .finalTime)
        ])
    }

    public static var otherCategory: EventCategory {
        EventCategory(id: otherCategoryID, name: "Altri eventi", colorHex: "#1565c0", icon: "calendar")
    }

    public static var categories: [EventCategory] { [raceCategory, otherCategory] }

    /// SF Symbols offered for categories.
    public static let icons: [String] = [
        "figure.run", "figure.outdoor.cycle", "figure.hiking", "figure.skiing.downhill", "figure.pool.swim",
        "figure.strengthtraining.traditional", "figure.yoga", "trophy.fill", "medal.fill", "flag.checkered",
        "calendar", "star.fill", "heart.fill", "gift.fill", "birthday.cake.fill",
        "party.popper.fill", "music.note", "ticket.fill", "theatermasks.fill", "film.fill",
        "airplane", "car.fill", "tram.fill", "suitcase.fill", "mountain.2.fill",
        "briefcase.fill", "graduationcap.fill", "book.fill", "stethoscope", "cross.case.fill",
        "house.fill", "pawprint.fill", "leaf.fill", "fork.knife", "cup.and.saucer.fill",
        "person.2.fill", "bell.fill", "doc.text.fill", "wrench.and.screwdriver.fill", "sparkles"
    ]

    /// Common race distances (km) offered as shortcuts.
    public static let raceDistances: [(name: String, km: Double)] = [
        ("5K", 5), ("10K", 10), ("Mezza", 21.0975), ("Maratona", 42.195)
    ]
}
