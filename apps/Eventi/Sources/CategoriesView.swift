import SwiftUI
import EventiCore

/// List of categories: open to edit, drag to reorder, swipe to delete.
struct CategoriesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @State private var editing: EventCategory?
    @State private var deleting: EventCategory?

    var body: some View {
        List {
            Section {
                ForEach(model.data.categories) { cat in
                    Button { editing = cat } label: {
                        HStack(spacing: 14) {
                            ShapedIcon(icon: cat.icon, shape: ShapeSpec.forKey(cat.id.uuidString),
                                       fill: m3.tones(cat.colorHex).container, foreground: m3.tones(cat.colorHex).onContainer, size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cat.name).font(.m3TitleSmall).foregroundStyle(m3.onSurface)
                                Text(subtitle(cat)).font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant).lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if model.data.categories.count > 1 {
                            Button("Elimina", systemImage: "trash", role: .destructive) { askDelete(cat) }
                        }
                    }
                }
                .onMove { from, to in model.mutate(sync: false) { $0.moveCategories(from: from, to: to) } }
            } footer: {
                Text("Ogni categoria ha colore, icona e campi propri (testo, numero, tempo, data, link, allegati). Trascina per cambiare l'ordine.")
            }
            Section {
                Button {
                    editing = EventCategory(name: "", colorHex: Palette.categoryColors[model.data.categories.count % Palette.categoryColors.count], icon: "star.fill")
                } label: {
                    Label("Nuova categoria", systemImage: "plus.circle.fill").font(.m3TitleSmall)
                }
                if model.data.category(Presets.raceCategoryID) == nil {
                    Button {
                        model.mutate { $0.upsert(Presets.raceCategory) }
                    } label: {
                        Label("Ripristina «Gare di corsa»", systemImage: "figure.run")
                    }
                }
            }
        }
        .navigationTitle("Categorie")
        .toolbar { ToolbarItem(placement: .topBarLeading) { EditButton() } }
        .sheet(item: $editing) { cat in
            CategoryEditorView(category: cat).presentationCornerRadius(32)
        }
        .confirmationDialog("Eliminare «\(deleting?.name ?? "")»?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            if let cat = deleting {
                let others = model.data.categories.filter { $0.id != cat.id }
                ForEach(others) { other in
                    Button("Sposta gli eventi in «\(other.name)»") {
                        model.mutate { _ = $0.deleteCategory(cat.id, moveTo: other.id) }
                        deleting = nil
                    }
                }
                Button("Elimina anche gli eventi", role: .destructive) {
                    model.mutate { _ = $0.deleteCategory(cat.id, moveTo: nil) }
                    deleting = nil
                }
            }
        } message: {
            Text("La categoria ha \(Format.events(deleting.map { model.data.eventCount(in: $0.id) } ?? 0)).")
        }
    }

    private func subtitle(_ cat: EventCategory) -> String {
        let n = model.data.eventCount(in: cat.id)
        let fields = cat.fields.isEmpty ? "nessun campo extra" : (cat.fields.count == 1 ? "1 campo" : "\(cat.fields.count) campi")
        return "\(Format.events(n)) · \(fields)"
    }

    private func askDelete(_ cat: EventCategory) {
        if model.data.eventCount(in: cat.id) == 0 {
            model.mutate { _ = $0.deleteCategory(cat.id, moveTo: nil) }
        } else {
            deleting = cat
        }
    }
}

/// Edit a category: name, color, icon and the extra fields.
struct CategoryEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EventCategory
    @State private var fieldEditing: FieldDefinition?
    private let isNew: Bool

    init(category: EventCategory) {
        _draft = State(initialValue: category)
        isNew = AppModel.shared.data.category(category.id) == nil
    }

    var body: some View {
        let tones = m3.tones(draft.colorHex)
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        ShapedIcon(icon: draft.icon, shape: ShapeSpec.forKey(draft.id.uuidString), fill: tones.accent, foreground: tones.onAccent, size: 68)
                            .animation(.m3Spatial, value: draft.icon)
                        TextField("Nome della categoria", text: $draft.name)
                            .font(.m3TitleLarge)
                    }
                    .padding(.vertical, 4)
                }

                Section("Colore") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 12) {
                        ForEach(Palette.categoryColors, id: \.self) { hex in
                            let t = m3.tones(hex)
                            Button { withAnimation(.m3Effects) { draft.colorHex = hex } } label: {
                                Circle().fill(t.accent)
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        if draft.colorHex == hex {
                                            Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(t.onAccent)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Colore \(hex)")
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Icona") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                        ForEach(Presets.icons, id: \.self) { icon in
                            let on = draft.icon == icon
                            Button { draft.icon = icon } label: {
                                Image(systemName: icon)
                                    .font(.system(size: 18, weight: .semibold))
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(on ? tones.onAccent : m3.onSurfaceVariant)
                                    .background(on ? tones.accent : m3.surfaceContainerHigh,
                                                in: RoundedRectangle(cornerRadius: on ? 22 : 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .animation(.m3Effects, value: on)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section {
                    ForEach(draft.fields) { f in
                        Button { fieldEditing = f } label: {
                            HStack(spacing: 12) {
                                Image(systemName: f.kind.icon).frame(width: 24).foregroundStyle(tones.accent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(f.name).foregroundStyle(m3.onSurface)
                                    Text(fieldSubtitle(f)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                    .onDelete { draft.fields.remove(atOffsets: $0) }
                    .onMove { draft.fields.move(fromOffsets: $0, toOffset: $1) }
                    Button {
                        fieldEditing = FieldDefinition(name: "", kind: .text)
                    } label: {
                        Label("Aggiungi campo", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("Campi extra")
                } footer: {
                    Text("Compaiono nella scheda di ogni evento di questa categoria. Scorri per eliminare un campo: i valori già inseriti negli eventi vengono tolti al salvataggio dell'evento.")
                }
            }
            .navigationTitle(isNew ? "Nuova categoria" : "Categoria")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", systemImage: "checkmark") {
                        model.mutate { $0.upsert(draft) }
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(item: $fieldEditing) { f in
                FieldEditorView(field: f, isNew: !draft.fields.contains { $0.id == f.id }) { updated in
                    if let i = draft.fields.firstIndex(where: { $0.id == updated.id }) {
                        draft.fields[i] = updated
                    } else {
                        draft.fields.append(updated)
                    }
                }
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(32)
            }
        }
        .tint(tones.accent)
    }

    private func fieldSubtitle(_ f: FieldDefinition) -> String {
        var parts = [f.kind.title]
        if !f.unit.isEmpty { parts.append(f.unit) }
        if f.afterEvent { parts.append("a evento concluso") }
        return parts.joined(separator: " · ")
    }
}

/// Name, type, unit and timing of one extra field.
private struct FieldEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var field: FieldDefinition
    let isNew: Bool
    let onSave: (FieldDefinition) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome del campo", text: $field.name)
                    Picker("Tipo", selection: $field.kind) {
                        ForEach(FieldKind.allCases) { k in
                            Label(k.title, systemImage: k.icon).tag(k)
                        }
                    }
                    if field.kind == .number {
                        TextField("Unità (es. km, €, posti)", text: $field.unit)
                    }
                }
                Section {
                    Toggle("Da compilare a evento concluso", isOn: $field.afterEvent)
                } footer: {
                    Text("Per esempio il tempo reale di una gara o il risultato: compare in una sezione a parte.")
                }
            }
            .navigationTitle(isNew ? "Nuovo campo" : "Campo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto", systemImage: "checkmark") {
                        var f = field
                        f.name = f.name.trimmingCharacters(in: .whitespaces)
                        if f.kind != .number { f.unit = "" }
                        onSave(f)
                        dismiss()
                    }
                    .disabled(field.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
