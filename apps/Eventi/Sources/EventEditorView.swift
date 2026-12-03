import SwiftUI
import EventiCore

/// New / edit event: title, category, dates, place, the category's extra
/// fields and notes.
struct EventEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: Event
    @State private var hasEnd: Bool
    /// Text typed in number / duration / text / link fields, by field id.
    @State private var texts: [UUID: String] = [:]
    @State private var confirmDelete = false
    @State private var showCategories = false
    @State private var showPlacePicker = false
    @FocusState private var titleFocused: Bool

    init(request: EditorRequest) {
        let model = AppModel.shared
        if let e = request.event {
            isNew = model.data.event(e.id) == nil
            _draft = State(initialValue: e)
            _hasEnd = State(initialValue: e.end != nil)
        } else {
            isNew = true
            let cal = Calendar.eventi
            let day = cal.startOfDay(for: request.day ?? Date())
            let filter = model.data.settings.filterCategoryIDs
            let cat = request.categoryID
                ?? (filter.count == 1 ? filter.first : nil)
                ?? model.data.categories.first?.id
                ?? Presets.raceCategoryID
            _draft = State(initialValue: Event(title: "", categoryID: cat, start: day))
            _hasEnd = State(initialValue: false)
        }
    }

    private var category: EventCategory { model.data.category(of: draft) }

    var body: some View {
        let cat = category
        let tones = m3.tones(cat.colorHex)
        NavigationStack {
            Form {
                Section {
                    TextField(cat.isRace ? "Nome della gara" : "Titolo", text: $draft.title)
                        .font(.m3TitleMedium)
                        .focused($titleFocused)
                        .submitLabel(.done)
                    Picker(selection: $draft.categoryID) {
                        ForEach(model.data.categories) { c in
                            Label(c.name, systemImage: c.icon).tag(c.id)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            IconBadge(icon: cat.icon, tones: tones, size: 30)
                            Text("Categoria")
                        }
                    }
                    .pickerStyle(.menu)
                } footer: {
                    Button("Gestisci categorie") { showCategories = true }.font(.footnote)
                }

                Section("Quando") {
                    DatePicker("Inizio", selection: startBinding, displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                    Toggle("Tutto il giorno", isOn: allDayBinding)
                    Toggle(draft.allDay ? "Più giorni" : "Ora di fine", isOn: hasEndBinding)
                    if hasEnd {
                        DatePicker(draft.allDay ? "Ultimo giorno" : "Fine", selection: endBinding, in: draft.start...,
                                   displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                    }
                }

                Section("Luogo") {
                    TextField("Città, indirizzo o luogo", text: $draft.location)
                        .textContentType(.fullStreetAddress)
                    PlaceStatusRow(draft: draft) { choosePlace() }
                }

                let before = cat.fields.filter { !$0.afterEvent }
                let after = cat.fields.filter(\.afterEvent)
                if !before.isEmpty {
                    Section(cat.name) {
                        ForEach(before) { fieldInput($0) }
                    }
                }
                if !after.isEmpty {
                    Section {
                        ForEach(after) { fieldInput($0) }
                    } header: {
                        Text("A evento concluso")
                    } footer: {
                        Text(Countdown(event: draft, now: model.now).isPast ? "Inserisci com'è andata." : "Da compilare dopo l'evento.")
                    }
                }

                Section("Note") {
                    TextField("Appunti, logistica, ritiro pettorale…", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...10)
                }

                if !isNew {
                    Section {
                        Button("Elimina evento", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "Nuovo evento" : "Modifica")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", systemImage: "xmark") {
                        // Files attached and then abandoned are not kept.
                        AttachmentStore.pruneOrphans(model.data)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", systemImage: "checkmark") { save() }
                        .disabled(!isValid)
                }
            }
            .confirmationDialog("Eliminare l'evento?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    model.delete(draft)
                    dismiss()
                }
            }
            .sheet(isPresented: $showPlacePicker) {
                LocationPickerView(initialQuery: draft.location, current: draft.place) { r in
                    if draft.location.trimmingCharacters(in: .whitespaces).isEmpty { draft.location = r.name }
                    draft.place = r.geoPlace(query: draft.location, manual: true)
                }
                .presentationCornerRadius(32)
            }
            .sheet(isPresented: $showCategories) {
                NavigationStack {
                    CategoriesView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fine", systemImage: "checkmark") { showCategories = false }
                            }
                        }
                }
                .presentationCornerRadius(32)
            }
            .onAppear { if isNew && draft.title.isEmpty { titleFocused = true } }
            .onChange(of: draft.categoryID) { _, _ in
                if model.data.category(draft.categoryID) == nil, let first = model.data.categories.first {
                    draft.categoryID = first.id
                }
            }
        }
        .tint(tones.accent)
    }

    /// Closes the keyboard first and opens the picker once the Form has
    /// settled (opening it while the keyboard was going down closed it).
    private func choosePlace() {
        titleFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            showPlacePicker = true
        }
    }

    // MARK: Dates

    private var startBinding: Binding<Date> {
        Binding(get: { draft.start }, set: { new in
            let shift = new.timeIntervalSince(draft.start)
            draft.start = new
            // Moving the start moves the end with it.
            if let end = draft.end { draft.end = end.addingTimeInterval(shift) }
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { draft.end ?? draft.start }, set: { draft.end = max($0, draft.start) })
    }

    private var allDayBinding: Binding<Bool> {
        Binding(get: { draft.allDay }, set: { allDay in
            let cal = Calendar.eventi
            draft.allDay = allDay
            if allDay {
                draft.start = cal.startOfDay(for: draft.start)
                draft.end = draft.end.map { cal.startOfDay(for: $0) }
                if let end = draft.end, cal.isDate(end, inSameDayAs: draft.start) { draft.end = nil; hasEnd = false }
            } else {
                // Races usually start in the morning.
                draft.start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: draft.start) ?? draft.start
                draft.end = nil
                hasEnd = false
            }
        })
    }

    private var hasEndBinding: Binding<Bool> {
        Binding(get: { hasEnd }, set: { on in
            hasEnd = on
            if on {
                draft.end = draft.allDay
                    ? Calendar.eventi.date(byAdding: .day, value: 1, to: draft.start)
                    : draft.start.addingTimeInterval(3_600)
            } else {
                draft.end = nil
            }
        })
    }

    // MARK: Fields

    @ViewBuilder
    private func fieldInput(_ f: FieldDefinition) -> some View {
        switch f.kind {
        case .text:
            LabeledField(name: f.name, icon: f.kind.icon) {
                TextField(f.name, text: textBinding(f))
            }
        case .link:
            LabeledField(name: f.name, icon: f.kind.icon) {
                TextField("https://…", text: textBinding(f))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        case .number:
            VStack(alignment: .leading, spacing: 8) {
                LabeledField(name: f.name, icon: f.kind.icon, invalid: !numberValid(f)) {
                    HStack {
                        TextField("0", text: textBinding(f)).keyboardType(.decimalPad)
                        if !f.unit.isEmpty { Text(f.unit).foregroundStyle(.secondary) }
                    }
                }
                if f.role == .distance {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Presets.raceDistances, id: \.name) { d in
                                Chip(title: d.name, selected: Format.parseNumber(textBinding(f).wrappedValue) == d.km) {
                                    texts[f.id] = Format.number(d.km, maxDecimals: 4)
                                }
                            }
                        }
                    }
                }
            }
        case .duration:
            VStack(alignment: .leading, spacing: 4) {
                LabeledField(name: f.name, icon: f.kind.icon, invalid: !durationValid(f)) {
                    TextField("h:mm:ss", text: textBinding(f)).keyboardType(.numbersAndPunctuation)
                }
                if let hint = durationHint(f) {
                    Text(hint).font(.footnote).foregroundStyle(.secondary).padding(.leading, 40)
                }
            }
        case .attachments:
            AttachmentsInput(field: f, files: Binding(
                get: { draft.value(f)?.files ?? [] },
                set: { draft.set($0.isEmpty ? nil : .files($0), for: f) }
            ))
        case .date:
            LabeledField(name: f.name, icon: f.kind.icon) {
                if let d = draft.value(f)?.date {
                    HStack {
                        DatePicker("", selection: Binding(get: { d }, set: { draft.set(.date($0), for: f) }), displayedComponents: .date)
                            .labelsHidden()
                        Spacer()
                        Button { draft.set(nil, for: f) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                    }
                } else {
                    Button("Aggiungi data") { draft.set(.date(draft.start), for: f) }
                }
            }
        }
    }

    private func textBinding(_ f: FieldDefinition) -> Binding<String> {
        Binding(get: { texts[f.id] ?? initialText(f) }, set: { texts[f.id] = $0 })
    }

    private func initialText(_ f: FieldDefinition) -> String {
        guard let v = draft.value(f) else { return "" }
        switch f.kind {
        case .text, .link: return v.text ?? ""
        case .number: return v.number.map { Format.number($0, maxDecimals: 4) } ?? ""
        case .duration: return v.number.map(RaceMath.formatDuration) ?? ""
        case .date, .attachments: return ""
        }
    }

    private func trimmed(_ f: FieldDefinition) -> String {
        textBinding(f).wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func numberValid(_ f: FieldDefinition) -> Bool {
        let t = trimmed(f)
        return t.isEmpty || Format.parseNumber(t) != nil
    }

    private func durationValid(_ f: FieldDefinition) -> Bool {
        let t = trimmed(f)
        return t.isEmpty || RaceMath.parseDuration(t) != nil
    }

    /// "= 1:45:00 · 4:59 /km" under race times.
    private func durationHint(_ f: FieldDefinition) -> String? {
        guard let s = RaceMath.parseDuration(trimmed(f)) else { return nil }
        var parts = ["= \(RaceMath.formatDuration(s))"]
        if let df = category.field(.distance), let km = Format.parseNumber(trimmed(df)), let p = RaceMath.pace(seconds: s, km: km) {
            parts.append(RaceMath.formatPace(p))
        }
        return parts.joined(separator: " · ")
    }

    private var isValid: Bool {
        category.fields.allSatisfy { f in
            switch f.kind {
            case .number: return numberValid(f)
            case .duration: return durationValid(f)
            default: return true
            }
        }
    }

    private func save() {
        var e = draft
        if !hasEnd { e.end = nil }
        for f in category.fields {
            let t = trimmed(f)
            switch f.kind {
            case .text, .link: e.set(t.isEmpty ? nil : .text(t), for: f)
            case .number: e.set(Format.parseNumber(t).map { FieldValue.number($0) }, for: f)
            case .duration: e.set(RaceMath.parseDuration(t).map { FieldValue.number($0) }, for: f)
            case .date, .attachments: break // already in the draft
            }
        }
        model.save(e)
        AttachmentStore.pruneOrphans(model.data)
        dismiss()
    }
}

/// Form row with an icon, the field name above and the input below.
private struct LabeledField<Content: View>: View {
    let name: String
    let icon: String
    var invalid = false
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(invalid ? Color.orange : Color.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(invalid ? "\(name) · formato non valido" : name)
                    .font(.caption)
                    .foregroundStyle(invalid ? Color.orange : Color.secondary)
                content
            }
        }
    }
}
