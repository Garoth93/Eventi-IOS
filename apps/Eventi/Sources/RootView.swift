import SwiftUI
import EventiCore

/// Route to an event detail inside a NavigationStack.
struct EventRoute: Hashable {
    let id: UUID
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(CloudBackupService.self) private var cloud
    @Environment(\.m3) private var m3

    var body: some View {
        @Bindable var model = model
        @Bindable var cloud = cloud
        TabView(selection: $model.tab) {
            Tab("Riepilogo", systemImage: "flag.checkered", value: AppTab.summary) {
                NavigationStack { SummaryView() }
            }
            Tab("Calendario", systemImage: "calendar", value: AppTab.calendar) {
                NavigationStack { CalendarScreen() }
            }
            Tab("Mappa", systemImage: "globe.europe.africa.fill", value: AppTab.map) {
                NavigationStack(path: $model.mapPath) { MapScreen() }
            }
            Tab("Impostazioni", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
            Tab(value: AppTab.search, role: .search) {
                NavigationStack { SearchView() }
            }
        }
        .sheet(item: $model.editor) { request in
            EventEditorView(request: request)
                .presentationCornerRadius(32)
                .interactiveDismissDisabled()
        }
        .sheet(isPresented: Binding(
            get: { model.openedEventID != nil },
            set: { if !$0 { model.openedEventID = nil } }
        )) {
            if let id = model.openedEventID {
                NavigationStack {
                    EventDetailView(eventID: id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Chiudi", systemImage: "xmark") { model.openedEventID = nil }
                            }
                        }
                }
                .presentationCornerRadius(32)
            }
        }
        .sheet(isPresented: Binding(
            get: { cloud.offerRestore && model.editor == nil },
            set: { if !$0 { cloud.offerRestore = false } }
        )) {
            CloudRestoreView(firstLaunch: true).presentationCornerRadius(32)
        }
        .alert("Attenzione", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { model.toast = nil }
            }
        }
        .animation(.m3Spatial, value: model.toast)
    }
}
