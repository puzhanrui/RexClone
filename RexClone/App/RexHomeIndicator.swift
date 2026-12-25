import UIKit

/// 底部白条（Home Indicator）显隐控制。
///
/// 之前用 SwiftUI 的 `persistentSystemOverlays` 真机上不生效，用自定义容器替换
/// `window.rootViewController` 又会启动崩溃。这里改用系统标准接口
/// `prefersHomeIndicatorAutoHidden`：在 App 启动时对 `UIViewController` 的该 getter
/// 做一次轻量方法交换，播放页按需返回 true 并通知系统刷新。
/// 不触碰视图层级和根控制器，启动路径与之前完全一致。
final class RexHomeIndicatorState {
    static let shared = RexHomeIndicatorState()

    private var installed = false
    private var playerActive = false
    private var wantsHidden = false
    private var applied = false

    /// 是否请求系统隐藏白条
    var shouldHide: Bool { playerActive && wantsHidden }

    /// 在 App init 中调用一次
    func installIfNeeded() {
        guard !installed else { return }
        installed = true
        let original = #selector(UIViewController.prefersHomeIndicatorAutoHidden)
        let replacement = #selector(UIViewController.rex_prefersHomeIndicatorAutoHidden)
        guard let m1 = class_getInstanceMethod(UIViewController.self, original),
              let m2 = class_getInstanceMethod(UIViewController.self, replacement) else { return }
        method_exchangeImplementations(m1, m2)
    }

    func setPlayerActive(_ active: Bool) {
        playerActive = active
        if !active { wantsHidden = false }
        refresh()
    }

    /// 方案 A：跟随播放控制栏 / 弹幕面板
    func setHidden(_ hidden: Bool) {
        wantsHidden = hidden
        refresh()
    }

    private func refresh() {
        let hide = shouldHide
        guard hide != applied else { return }
        applied = hide
        DispatchQueue.main.async {
            for window in Self.activeWindows() {
                var vc = window.rootViewController
                while let current = vc {
                    current.setNeedsUpdateOfHomeIndicatorAutoHidden()
                    vc = current.presentedViewController
                }
            }
        }
    }

    private static func activeWindows() -> [UIWindow] {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        let windows = (scenes.isEmpty
                       ? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                       : scenes)
            .flatMap { $0.windows }
        return windows.filter { !$0.isHidden }
    }
}

private extension UIViewController {
    @objc func rex_prefersHomeIndicatorAutoHidden() -> Bool {
        if RexHomeIndicatorState.shared.shouldHide {
            return true
        }
        return rex_prefersHomeIndicatorAutoHidden()
    }
}
