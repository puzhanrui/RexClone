import UIKit

/// 屏幕方向管理：App 默认竖屏，进入播放页时允许跟随设备旋转并可横屏全屏，退出播放页恢复竖屏。
final class OrientationManager {
    static let shared = OrientationManager()
    private init() {}

    /// 当前允许的屏幕方向（供 AppDelegate 的 supportedInterfaceOrientationsFor 使用）
    static var supportedMask: UIInterfaceOrientationMask = .portrait

    /// 进入播放页：允许竖屏 + 横屏，默认旋转到横屏播放
    func enterPlayer() {
        Self.supportedMask = .allButUpsideDown
        Self.apply(.landscapeRight)
    }

    /// 退出播放页：恢复竖屏
    func exitPlayer() {
        Self.supportedMask = .portrait
        Self.apply(.portrait)
    }

    /// 手动切换横竖屏
    func toggleOrientation() {
        Self.supportedMask = .allButUpsideDown
        let current = Self.currentInterfaceOrientation()
        Self.apply(current.isLandscape ? .portrait : .landscapeRight)
    }

    static func currentInterfaceOrientation() -> UIInterfaceOrientation {
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            return scene.interfaceOrientation
        }
        return .portrait
    }

    private static func apply(_ orientation: UIInterfaceOrientation) {
        if #available(iOS 16.0, *) {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let mask: UIInterfaceOrientationMask
            switch orientation {
            case .landscapeLeft: mask = .landscapeLeft
            case .landscapeRight: mask = .landscapeRight
            case .portraitUpsideDown: mask = .portraitUpsideDown
            default: mask = .portrait
            }
            let prefs = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: mask)
            scene.requestGeometryUpdate(prefs) { error in
                RexLog.debug(.app, "旋转失败: \(error.localizedDescription)")
            }
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        } else {
            UIDevice.current.setValue(orientation.rawValue, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }
}

final class RexAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationManager.supportedMask
    }
}
