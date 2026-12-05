import SwiftUI
import UniformTypeIdentifiers
import EventiCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(CloudBackupService.self) private var cloud
    @Environment(CalendarSyncService.self) private var calendarSync
    @Environment(\.m3) private var m3
    @Environment(\.openURL) private var openURL
    @State private var showCloudRestore = false
    @State private var exportDoc: DataFileDocument?
    @State private var pickRestore = false
    @State private var confirmDelete = false
    @State private var confirmRemoveCalendar = false

    var body: some View {
        let s = model.data.settings
        Form {
            Section("Aspetto") {
                Picker("Tema", selection: binding(\.appearance)) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(Palette.seeds, id: \.hex) { seed in
                            Button { model.mutate(sync: false) { $0.settings.seedHex = seed.hex } } label: {
                                VStack(spacing: 4) {
                                    Circle().fill(Color(rgb: RGBColor(hex: seed.hex)!)).frame(width: 40, height: 40)
                                        .overlay(Circle().stroke(m3.onSurface, lineWidth: s.seedHex == seed.hex ? 3 : 0).padding(-4))
                                    Text(seed.name).font(.m3LabelSmall).foregroundStyle(m3.onSurfaceVariant)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                }
            }

            Section {
                NavigationLink { CategoriesView() } label: {
                    LabeledContent {
                        Text("\(model.data.categories.count)")
                    } label: {
                        Label("Categorie", systemImage: "square.grid.2x2.fill")
                    }
                }
            } footer: {
                Text("Nome, colore, icona e campi extra di ogni categoria.")
            }

            calendarSection(s)

            Section {
                Toggle("Backup automatico su iCloud Drive", isOn: binding(\.cloudBackup))
                LabeledContent("Ultimo backup", value: cloud.lastBackupAt.map { "\(Format.dayMonthYear($0)), \(Format.time($0))" } ?? "mai")
                Button {
                    Task { await cloud.backup(force: true) }
                } label: {
                    HStack { Label("Esegui backup ora", systemImage: "icloud.and.arrow.up"); if cloud.isWorking { Spacer(); ShapeLoader(color: m3.primary, size: 24) } }
                }
                .disabled(cloud.isWorking)
                Button { showCloudRestore = true } label: { Label("Ripristina da iCloud", systemImage: "icloud.and.arrow.down") }
                if let e = cloud.lastError { Text(e).font(.footnote).foregroundStyle(m3.error) }
            } header: { Text("Backup iCloud") } footer: {
                Text(cloud.available == false
                     ? "iCloud Drive non disponibile: serve l'accesso a iCloud con iCloud Drive attivo."
                     : "In File › iCloud Drive › Backup › Eventi: un file al giorno (ultimi 30) più l'ultimo, con gli allegati. I dati restano solo sul telefono e nel tuo iCloud Drive.")
            }

            Section {
                Button {
                    do { exportDoc = DataFileDocument(data: try model.backupData()) } catch { model.errorMessage = error.localizedDescription }
                } label: { Label("Esporta backup", systemImage: "square.and.arrow.up") }
                Button { pickRestore = true } label: { Label("Ripristina da file", systemImage: "arrow.counterclockwise") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Elimina tutti gli eventi", systemImage: "trash") }
            } header: { Text("Backup su file") } footer: {
                Text("Un file JSON con eventi, categorie e impostazioni, da salvare dove vuoi. Gli allegati (PDF, foto) sono solo nel backup iCloud.")
            }

            Section("Informazioni") {
                LabeledContent("Versione", value: version)
                LabeledContent("Eventi", value: "\(model.data.events.count)")
            }
        }
        .navigationTitle("Impostazioni")
        .fileExporter(isPresented: Binding(get: { exportDoc != nil }, set: { if !$0 { exportDoc = nil } }), document: exportDoc,
                      contentType: .json, defaultFilename: "eventi-backup-\(Format.isoDay(Date())).json") { result in
            if case .success = result { model.show("Backup salvato") }
            exportDoc = nil
        }
        .fileImporter(isPresented: $pickRestore, allowedContentTypes: [.json, .data]) { result in
            if case .success(let url) = result { model.restoreBackup(from: url) }
        }
        .sheet(isPresented: $showCloudRestore) { CloudRestoreView(firstLaunch: false).presentationCornerRadius(32) }
        .confirmationDialog("Eliminare tutti gli eventi?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina tutto", role: .destructive) { model.deleteAllData() }
        } message: {
            Text("Eventi e categorie personalizzate verranno cancellati da questo iPhone (e dal calendario «Eventi», se attivo). I backup su iCloud restano.")
        }
        .confirmationDialog("Rimuovere il calendario «Eventi»?", isPresented: $confirmRemoveCalendar, titleVisibility: .visible) {
            Button("Rimuovi dal Calendario", role: .destructive) { Task { await calendarSync.deleteCalendar() } }
        } message: {
            Text("Il calendario e i suoi eventi spariscono dall'app Calendario. Gli eventi restano in questa app.")
        }
        .onAppear { calendarSync.refreshStatus() }
    }

    @ViewBuilder
    private func calendarSection(_ s: EventiCore.Settings) -> some View {
        Section {
            Toggle(isOn: Binding(get: { s.calendarSync }, set: { on in Task { await calendarSync.setEnabled(on) } })) {
                Label("Scrivi nel Calendario dell'iPhone", systemImage: "calendar.badge.plus")
            }
            if s.calendarSync {
                Picker("Avviso", selection: binding(\.calendarAlarm)) {
                    ForEach(CalendarAlarm.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                LabeledContent("Calendario", value: calendarSync.calendarSource.map { "Eventi · \($0)" } ?? "Eventi")
                LabeledContent("Ultimo aggiornamento",
                               value: calendarSync.lastSyncAt.map { Format.time($0) } ?? (calendarSync.isWorking ? "in corso…" : "—"))
                Button {
                    Task { await calendarSync.sync() }
                } label: {
                    HStack { Label("Aggiorna ora", systemImage: "arrow.triangle.2.circlepath"); if calendarSync.isWorking { Spacer(); ShapeLoader(color: m3.primary, size: 24) } }
                }
                .disabled(calendarSync.isWorking || !calendarSync.hasAccess)
            }
            if calendarSync.isDenied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Consenti l'accesso completo ai calendari", systemImage: "lock.open")
                }
            }
            if calendarSync.hasAccess {
                Button("Rimuovi il calendario «Eventi»", role: .destructive) { confirmRemoveCalendar = true }
            }
            if let e = calendarSync.lastError { Text(e).font(.footnote).foregroundStyle(m3.error) }
        } header: {
            Text("Calendario iPhone")
        } footer: {
            Text("Gli eventi vengono copiati in un calendario dedicato «Eventi» (su iCloud se disponibile). La copia va in un solo verso: le modifiche si fanno qui e il calendario si aggiorna da solo. Dal Calendario, il link dell'evento riapre l'app.")
        }
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    private func binding<T>(_ kp: WritableKeyPath<EventiCore.Settings, T>) -> Binding<T> {
        Binding(get: { model.data.settings[keyPath: kp] }, set: { v in model.mutate { $0.settings[keyPath: kp] = v } })
    }
}
