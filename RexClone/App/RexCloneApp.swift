import SwiftUI

@main
struct RexCloneApp: App {
    @UIApplicationDelegateAdaptor(RexAppDelegate.self) private var appDelegate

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
        }
    }
}
