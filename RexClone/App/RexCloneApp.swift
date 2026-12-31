import SwiftUI

@main
struct RexCloneApp: App {
    @UIApplicationDelegateAdaptor(RexAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        RexLog.shared.bootstrap()
        RexHomeIndicatorState.shared.installIfNeeded()
        RexStatusBarStyleState.shared.installIfNeeded()
        Task { @MainActor in
            CatSourceWarmup.schedule()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .onChange(of: scenePhase) { phase in
                    guard phase == .active else { return }
                    Task { @MainActor in
                        let trakt = RexTraktService.shared
                        guard trakt.isConnected else { return }
                        if let last = trakt.lastSyncedAt, Date().timeIntervalSince(last) < 600 { return }
                        await trakt.refreshAll()
                    }
                }
        }
    }
}
