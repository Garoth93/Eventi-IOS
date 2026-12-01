import SwiftUI
import BackgroundTasks
import EventiCore

/// Background refresh: iCloud backup and calendar write every few hours.
enum BackgroundRefresh {
    static let taskID = "com.garoth93.eventi.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3_600)
        try? BGTaskScheduler.shared.submit(request)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: BackgroundRefresh.taskID, using: nil) { task in
            BackgroundRefresh.schedule()
            let work = Task { @MainActor in
                await CloudBackupService.shared.backup(force: false)
                await CalendarSyncService.shared.sync()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
        MainActor.assumeIsolated { _ = AppModel.shared }
        return true
    }
}

@main
struct EventiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared
    @State private var cloud = CloudBackupService.shared
    @State private var calendar = CalendarSyncService.shared
    @State private var geocoding = GeocodingService.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ThemedRoot()
                .environment(model)
                .environment(cloud)
                .environment(calendar)
                .environment(geocoding)
                .onOpenURL { model.handle(url: $0) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: model.setActive(true)
            case .background: model.setActive(false)
            default: break
            }
        }
    }
}

/// Builds the Material palette from the seed color and the appearance.
private struct ThemedRoot: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var systemScheme

    private var scheme: ColorScheme {
        switch model.data.settings.appearance {
        case .system: return systemScheme
        case .light: return .light
        case .dark: return .dark
        }
    }

    var body: some View {
        let theme = M3Theme(seed: model.data.settings.seedHex, dark: scheme == .dark)
        RootView()
            .environment(\.m3, theme)
            .tint(theme.primary)
            .preferredColorScheme(model.data.settings.appearance == .system ? nil : scheme)
            .animation(.easeInOut(duration: 0.4), value: model.data.settings.seedHex)
    }
}
