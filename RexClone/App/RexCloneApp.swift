import SwiftUI

@main
struct RexCloneApp: App {
    @UIApplicationDelegateAdaptor(RexAppDelegate.self) private var appDelegate

    init() {
        RexLog.shared.bootstrap()
        RexHomeIndicatorState.shared.installIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
