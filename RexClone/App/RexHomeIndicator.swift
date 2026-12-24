import UIKit

/// 播放页底部白条（Home Indicator）显示控制。
///
/// 系统只认「窗口根控制器」的 `prefersHomeIndicatorAutoHidden`，SwiftUI 的
/// `.persistentSystemOverlays(.hidden)` 在部分系统版本 / 层级下不会生效。
/// 因此这里在根视图出现时给 SwiftUI 根控制器套一层极薄容器，由它回答系统的询问：
/// 方案 A —— 播放页控制栏隐藏（不点屏幕）时请求隐藏，白条自动淡出；点屏幕控制栏回来，白条一起回来。
final class RexHomeIndicatorState {
    static let shared = RexHomeIndicatorState()

    private weak var container: RexHomeIndicatorContainer?
    private var playerActive = false
    private var wantsHidden = false

    private init() {}

    /// 进入 / 退出播放页
    func setPlayerActive(_ active: Bool) {
        if playerActive == active { return }
        playerActive = active
        if !active { wantsHidden = false }
        apply()
    }

    /// 播放页控制栏隐藏 / 显示时同步（只在播放页生效）
    func setHidden(_ hidden: Bool) {
        guard wantsHidden != hidden else { return }
        wantsHidden = hidden
        apply()
    }

    /// 根视图出现时调用：把 SwiftUI 根控制器包进白条容器（只做一次）
    func installIfNeeded() {
        onMain { [self] in
            if container == nil { installNow() }
            container?.update(hidden: playerActive && wantsHidden)
        }
    }

    private func apply() {
        onMain { [self] in
            if container == nil { installNow() }
            container?.update(hidden: playerActive && wantsHidden)
        }
    }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }

    private func installNow() {
        guard container == nil else { return }
        guard let window = Self.activeWindow(),
              let root = window.rootViewController else { return }
        if let existing = root as? RexHomeIndicatorContainer {
            container = existing
            return
        }
        let host = RexHomeIndicatorContainer()
        host.install(root: root, in: window)
        window.rootViewController = host
        container = host
        RexLog.info(.app, "白条控制: 已接管根控制器")
    }

    private static func activeWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let windows = scene?.windows else { return nil }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }
}

/// 包裹 SwiftUI 根控制器的极薄容器：只负责回答底部白条是否自动隐藏。
final class RexHomeIndicatorContainer: UIViewController {
    private var hidden = false
    private var installed = false

    func install(root: UIViewController, in window: UIWindow) {
        guard !installed else { return }
        installed = true
        view.backgroundColor = .black
        view.frame = window.bounds
        addChild(root)
        root.view.frame = view.bounds
        root.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(root.view)
        root.didMove(toParent: self)
    }

    func update(hidden: Bool) {
        guard self.hidden != hidden else { return }
        self.hidden = hidden
        setNeedsUpdateOfHomeIndicatorAutoHidden()
        children.forEach { $0.setNeedsUpdateOfHomeIndicatorAutoHidden() }
    }

    override var prefersHomeIndicatorAutoHidden: Bool { hidden }

    /// 方向沿用 SwiftUI 根控制器，最终仍受 AppDelegate 的 supportedInterfaceOrientationsFor 限制
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        children.first?.supportedInterfaceOrientations ?? .allButUpsideDown
    }

    override var childForStatusBarStyle: UIViewController? { children.first }
    override var childForStatusBarHidden: UIViewController? { children.first }
}

extension UIWindow {
    /// 是否存在弹层（兼容根控制器被白条容器包裹后，SwiftUI 模态挂在子控制器上的情况）
    var rexHasPresentedModal: Bool {
        guard let root = rootViewController else { return false }
        if root.presentedViewController != nil { return true }
        return root.children.contains { $0.presentedViewController != nil }
    }

    /// 当前最顶层的控制器（兼容根控制器被白条容器包裹）
    var rexTopViewController: UIViewController? {
        guard let root = rootViewController else { return nil }
        var top: UIViewController = root
        while let presented = top.presentedViewController { top = presented }
        if top === root {
            for child in root.children {
                guard var item: UIViewController = child.presentedViewController else { continue }
                while let presented = item.presentedViewController { item = presented }
                return item
            }
        }
        return top
    }
}
