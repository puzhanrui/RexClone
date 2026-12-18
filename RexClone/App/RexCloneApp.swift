import SwiftUI

@main
struct RexCloneApp: App {
    init() {
        RexLog.shared.bootstrap()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
