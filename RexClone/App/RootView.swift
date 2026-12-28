import SwiftUI
import UIKit

enum RexRoute: Equatable {
    case detail(String)
    case detailSeed(RexDetailSeed)
    case search
    case module(String)
    case stats
    case playbackSettings
    case danmakuSources
    case appearance
    case dataResources
    case modulesSettings
    case notifications
    case proxy
    case about
    case feedback
    case calendar
    case history
    case watchlist
    case favorites
    case downloads
    case environment
    case addResource
    case explore
    case audioVideo
    case controls
    case aiSubtitles
    case selfHosted
    case libraryGroups
    case privacy
    case terms
    case remoteDetail(DoubanHit)
    case tmdbSettings
    case tmdbDetail(RexTMDBItem)
    case catDetail(CatSourceHit)
    case catSourceDetail(RexResource)
    case player(url: String, title: String)
    case playerWithHeaders(url: String, title: String, headers: [String: String])
    case playerSeries(url: String, title: String, hit: CatSourceHit, episodes: [CatSourceEpisode], index: Int)
    case playerSpec(RexPlayerSpec)
    case subscriptions
    case subscriptionDetail(String)
    case widgetDetail(String)
    case widgetRun(String, String)
    case widgetItem(String, RexWidgetItem)
    case logs
    case homeList(RexHomeModuleConfig)
    case homeContinue
    case homePerson(RexHomePerson)
}

final class RexRouter: ObservableObject {
    /// 真正的导航栈：push 入栈、pop 出栈，返回时会回到来源页（搜索页 / 详情页 / 猫源页）。
    @Published private(set) var stack: [RexRoute] = []
    @Published var tab: RexTab = .discover
    /// 搜索页的搜索词，离开搜索页再返回时用于恢复结果。
    /// 不发布变更：逐字输入时不应触发根视图整体重建，否则键盘输入和滚动会发涩。
    var searchQuery: String = ""

    var route: RexRoute? { stack.last }
    var canPop: Bool { !stack.isEmpty }

    func push(_ route: RexRoute) {
        if stack.last == route { return }
        stack.append(route)
    }

    func pop() {
        guard !stack.isEmpty else { return }
        stack.removeLast()
    }

    func popToRoot() {
        stack.removeAll()
    }
}

struct RootView: View {
    @StateObject private var router = RexRouter()
    @State private var highlightedTab: RexTab = .discover
    @State private var dockMenuVisible = false
    /// 已进入过的 tab 保持存活，切换 tab 只切显隐，不再销毁重建整页
    @State private var visitedTabs: Set<RexTab> = [.discover]
    @ObservedObject private var discoverStore = RexDiscoverStore.shared
    @AppStorage(RexAppearance.storageKey) private var appearanceRaw = RexAppearance.light.rawValue
    @Environment(\.colorScheme) private var systemColorScheme

    private var appearance: RexAppearance {
        RexAppearance(rawValue: appearanceRaw) ?? .light
    }

    /// 发现首页与发现 Feed 是深色影院风格，始终保持深色；其余页面跟随「外观」设置
    private var isDarkHeroPage: Bool {
        router.route == nil && router.tab == .discover
    }

    private var isDarkAppearance: Bool {
        if isDarkHeroPage { return true }
        switch appearance {
        case .light: return false
        case .dark: return true
        case .system: return systemColorScheme == .dark
        }
    }

    /// 只跟随「外观」设置，不再随 tab 在深浅色之间翻转，避免每次切 tab 整窗重算外观
    private var preferredScheme: ColorScheme? {
        appearance.colorScheme
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // 底层：tab 页面（首次进入后常驻保活；导航栈为空时可交互）
            ZStack {
                ForEach(Array(RexTab.allCases.filter { visitedTabs.contains($0) }), id: \.self) { tab in
                    let active = router.tab == tab
                    tabView(tab)
                        .environment(\.rexTabActive, active)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(active ? 1 : 0)
                        .allowsHitTesting(active && router.stack.isEmpty)
                        .accessibilityHidden(!active)
                        .zIndex(active ? 1 : 0)
                }
            }
            .zIndex(0)

            // 导航栈：逐层保活渲染，右滑时露出的是真正的上一页
            Group {
                ForEach(Array(router.stack.enumerated()), id: \.offset) { item in
                    RexSwipeBackContainer(
                        enabled: item.offset == router.stack.count - 1 && canSwipeBack(item.element),
                        onPop: { router.pop() }
                    ) {
                        routeView(item.element)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(item.offset == router.stack.count - 1)
                    .zIndex(Double(item.offset + 1))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: router.stack)

            if router.route == nil {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RexDockBottomFade(dark: isDarkAppearance)
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)

                RexDockBar(
                    tab: $router.tab,
                    dark: isDarkAppearance,
                    accessorySymbol: accessorySymbol,
                    onAccessory: accessoryAction,
                    onLongPressDiscover: {
                        guard router.route == nil else { return }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            dockMenuVisible = true
                        }
                    }
                )
            }

            if dockMenuVisible && router.route == nil {
                RexDockMenuOverlay(isPresented: Binding(
                    get: { dockMenuVisible },
                    set: { newValue in
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                            dockMenuVisible = newValue
                        }
                    }
                ))
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .environmentObject(router)
        .preferredColorScheme(preferredScheme)
        .onAppear {
            RexStatusBarStyleState.shared.installIfNeeded()
            updateStatusBarStyle()
        }
        .onChange(of: router.tab) { _ in
            visitedTabs.insert(router.tab)
            if dockMenuVisible { dockMenuVisible = false }
            updateStatusBarStyle()
        }
        .onChange(of: router.stack) { _ in
            updateStatusBarStyle()
        }
    }

    /// 深色页面（发现首页 / 发现 Feed）在浅色外观下也使用白色状态栏文字，
    /// 不改根视图 preferredColorScheme，避免整窗外观翻转。
    private func updateStatusBarStyle() {
        RexStatusBarStyleState.shared.setForceLightContent(isDarkHeroPage)
    }

    @ViewBuilder
    private var discoverContent: some View {
        switch discoverStore.selected {
        case .home: DiscoverView()
        case .avdb: AVDBFeedView()
        case .rex: RexHomeFeedView()
        case .tmdb: RexTMDBFeedView()
        }
    }

    /// 播放器页面有自己的手势，不叠加右滑返回；其余 push 页面统一支持从左边缘右滑返回
    private func canSwipeBack(_ route: RexRoute) -> Bool {
        switch route {
        case .player, .playerWithHeaders, .playerSeries, .playerSpec: return false
        default: return true
        }
    }

    private var accessorySymbol: String {
        switch router.tab {
        case .discover: return "magnifyingglass"
        case .me: return "magnifyingglass"
        case .library: return "rectangle.stack.badge.plus"
        case .settings: return "magnifyingglass"
        }
    }

    private func accessoryAction() {
        switch router.tab {
        case .discover, .me, .settings:
            router.push(.search)
        case .library:
            router.push(.addResource)
        }
    }

    @ViewBuilder
    private func tabView(_ tab: RexTab) -> some View {
        switch tab {
        case .discover:
            // 发现页始终是深色影院风格：只在本页子树覆盖 colorScheme，不触发整窗外观切换
            discoverContent
                .environment(\.colorScheme, .dark)
        case .me:
            MeView()
        case .library:
            LibraryView()
        case .settings:
            SettingsView()
        }
    }

    @ViewBuilder
    private func routeView(_ route: RexRoute) -> some View {
        switch route {
        case .detail(let id):
            DetailView(item: RexCatalog.item(id: id))
        case .detailSeed(let seed):
            DetailView(seed: seed)
        case .search:
            SearchView()
        case .module(let id):
            ModuleDetailView(module: RexCatalog.modules.first(where: { $0.id == id }) ?? RexCatalog.modules[0])
        case .stats:
            StatsView()
        case .playbackSettings:
            PlaybackSettingsView()
        case .danmakuSources:
            DanmakuSourcesSettingsView()
        case .appearance:
            AppearanceView()
        case .dataResources:
            DataResourcesView()
        case .modulesSettings:
            ModulesSettingsView()
        case .notifications:
            NotificationsView()
        case .proxy:
            ProxyView()
        case .about:
            AboutView()
        case .feedback:
            FeedbackView()
        case .calendar:
            CalendarView()
        case .history:
            HistoryView()
        case .watchlist:
            WatchlistView()
        case .favorites:
            FavoritesView()
        case .downloads:
            DownloadsView()
        case .environment:
            EnvironmentView()
        case .addResource:
            AddResourceView()
        case .explore:
            ExploreView()
        case .audioVideo:
            AudioVideoSettingsView()
        case .controls:
            ControlsSettingsView()
        case .aiSubtitles:
            AISubtitlesView()
        case .selfHosted:
            SelfHostedSubscriptionView()
        case .libraryGroups:
            LibraryGroupsView()
        case .privacy:
            TextPageView(title: "隐私协议", text: RexLegalText.privacy)
        case .terms:
            TextPageView(title: "使用条款", text: RexLegalText.terms)
        case .remoteDetail(let hit):
            RemoteDetailView(hit: hit)
        case .tmdbSettings:
            RexTMDBSettingsView()
        case .tmdbDetail(let item):
            RexTMDBDetailView(item: item)
        case .catDetail(let hit):
            CatDetailView(hit: hit)
        case .catSourceDetail(let resource):
            CatSourceDetailView(resource: resource)
        case .player(let url, let title):
            PlayerView(urlString: url, title: title)
        case .playerWithHeaders(let url, let title, let headers):
            PlayerView(urlString: url, title: title, headers: headers)
        case .playerSeries(let url, let title, let hit, let episodes, let index):
            PlayerView(urlString: url, title: title, hit: hit, episodes: episodes, episodeIndex: index)
        case .playerSpec(let spec):
            PlayerView(spec: spec)
        case .subscriptions:
            ModuleSubscriptionsView()
        case .subscriptionDetail(let url):
            ModuleSubscriptionDetailView(subscriptionURL: url)
        case .widgetDetail(let url):
            ModuleWidgetDetailView(widgetURL: url)
        case .widgetRun(let url, let moduleID):
            ModuleWidgetRunView(widgetURL: url, moduleID: moduleID)
        case .widgetItem(let url, let item):
            ModuleWidgetItemView(widgetURL: url, item: item)
        case .logs:
            LogsView()
        case .homeList(let config):
            RexHomeListPage(config: config)
        case .homeContinue:
            RexHomeContinuePage()
        case .homePerson(let person):
            RexHomePersonPage(person: person)
        }
    }
}

/// 当前 tab 是否处于前台显示状态（隐藏的保活页面用它暂停轮播、预告片等任务）
private struct RexTabActiveKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var rexTabActive: Bool {
        get { self[RexTabActiveKey.self] }
        set { self[RexTabActiveKey.self] = newValue }
    }
}

/// 发现首页 / 发现 Feed 在浅色外观下仍是深色背景，需要浅色状态栏文字。
/// 不通过根视图 preferredColorScheme 强制深色（那会在切 tab 时触发整窗外观切换），
/// 而是只在这个状态下让 UIViewController 返回 lightContent。
final class RexStatusBarStyleState {
    static let shared = RexStatusBarStyleState()

    private(set) var forceLightContent = false
    private var installed = false

    func installIfNeeded() {
        guard !installed else { return }
        installed = true
        let original = NSSelectorFromString("preferredStatusBarStyle")
        let replacement = NSSelectorFromString("rex_preferredStatusBarStyle")
        guard let m1 = class_getInstanceMethod(UIViewController.self, original),
              let m2 = class_getInstanceMethod(UIViewController.self, replacement) else { return }
        method_exchangeImplementations(m1, m2)
    }

    func setForceLightContent(_ on: Bool) {
        guard on != forceLightContent else { return }
        forceLightContent = on
        DispatchQueue.main.async {
            for window in Self.activeWindows() {
                Self.refreshStatusBar(controller: window.rootViewController)
            }
        }
    }

    private static func refreshStatusBar(controller: UIViewController?) {
        guard let controller = controller else { return }
        controller.setNeedsStatusBarAppearanceUpdate()
        for child in controller.children {
            refreshStatusBar(controller: child)
        }
        refreshStatusBar(controller: controller.presentedViewController)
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
    @objc func rex_preferredStatusBarStyle() -> UIStatusBarStyle {
        if RexStatusBarStyleState.shared.forceLightContent {
            return .lightContent
        }
        return rex_preferredStatusBarStyle()
    }
}

/// 系统式交互式右滑返回容器。
/// 拖拽状态保存在本容器内部，content 在 init 时求值一次并作为存储属性保留，
/// 因此每帧拖动只会重建这个轻量容器，不会触发详情页/资源库等复杂页面整页重绘。
struct RexSwipeBackContainer<Content: View>: View {
    let enabled: Bool
    let onPop: () -> Void
    let content: Content

    @State private var offset: CGFloat = 0

    init(enabled: Bool, onPop: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.enabled = enabled
        self.onPop = onPop
        self.content = content()
    }

    var body: some View {
        content
            .offset(x: offset)
            .background(
                RexSwipeBackGesture(
                    enabled: enabled,
                    onChanged: { translation in
                        offset = max(0, translation)
                    },
                    onEnded: { translation, velocity in
                        let width = UIScreen.main.bounds.width
                        let shouldPop = translation > width * 0.35
                            || (velocity > 450 && translation > 40)
                        if shouldPop {
                            withAnimation(.easeOut(duration: 0.18)) {
                                offset = width
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                                onPop()
                            }
                        } else {
                            withAnimation(.easeOut(duration: 0.22)) {
                                offset = 0
                            }
                        }
                    }
                )
            )
    }
}

/// UIKit 原生 pan 手势：挂在 window 上，并在左边缘触摸时让页面内 UIScrollView 的滚动手势等待它，
/// 从而保证任何页面（含 ScrollView/List）都能可靠触发、实时跟手，不被滚动视图抢走。
private struct RexSwipeBackGesture: UIViewRepresentable {
    let enabled: Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> GestureHostView {
        let view = GestureHostView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        context.coordinator.hostView = view
        return view
    }

    func updateUIView(_ uiView: GestureHostView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync()
    }

    static func dismantleUIView(_ uiView: GestureHostView, coordinator: Coordinator) {
        coordinator.removeGesture()
    }

    final class GestureHostView: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { coordinator?.installIfNeeded() }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: RexSwipeBackGesture
        weak var hostView: UIView?
        private var gesture: UIPanGestureRecognizer?

        init(_ parent: RexSwipeBackGesture) { self.parent = parent }

        func installIfNeeded() {
            if gesture == nil {
                guard let window = hostView?.window else { return }
                let pan = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
                pan.maximumNumberOfTouches = 1
                pan.cancelsTouchesInView = true
                pan.delegate = self
                window.addGestureRecognizer(pan)
                gesture = pan
            }
            gesture?.isEnabled = parent.enabled
        }

        func sync() {
            installIfNeeded()
            gesture?.isEnabled = parent.enabled
        }

        func removeGesture() {
            if let g = gesture {
                g.view?.removeGestureRecognizer(g)
            }
            gesture = nil
        }

        @objc private func handle(_ g: UIPanGestureRecognizer) {
            guard parent.enabled, let view = g.view else { return }
            let translation = max(0, g.translation(in: view).x)
            switch g.state {
            case .began, .changed:
                parent.onChanged(translation)
            case .ended:
                parent.onEnded(translation, g.velocity(in: view).x)
            case .cancelled, .failed:
                parent.onEnded(0, 0)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard parent.enabled,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let view = pan.view else { return false }
            let translation = pan.translation(in: view)
            let velocity = pan.velocity(in: view)
            // 向右、且以水平方向为主
            guard translation.x > 0, translation.x > abs(translation.y) * 0.8 else { return false }
            guard velocity.x > 0 else { return false }
            return true
        }

        /// 允许与页面内的横滑手势（如模块页左滑删除）同时识别，
        /// 避免子视图的 DragGesture 抢走左边缘右滑返回。
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            guard parent.enabled else { return false }
            return otherGestureRecognizer is UIPanGestureRecognizer
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard parent.enabled, let view = gestureRecognizer.view else { return false }
            // 有弹层（sheet / alert）时不触发返回
            if view.window?.rootViewController?.presentedViewController != nil { return false }
            let point = touch.location(in: view)
            guard point.x <= 55 else { return false }
            // 左边缘起手时，让触摸点所在的所有滚动视图等待本手势失败，避免被 ScrollView 抢走
            if let pan = gestureRecognizer as? UIPanGestureRecognizer {
                var current = touch.view
                while let v = current {
                    if let sv = v as? UIScrollView {
                        sv.panGestureRecognizer.require(toFail: pan)
                    }
                    current = v.superview
                }
            }
            return true
        }
    }
}

// MARK: - Shared page chrome

struct RexNavHeader: View {
    let title: String
    var showsBack: Bool = true
    var trailing: String? = nil
    var onTrailing: (() -> Void)? = nil
    @EnvironmentObject private var router: RexRouter

    var body: some View {
        HStack(spacing: 10) {
            if showsBack {
                Button(action: { router.pop() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
                }
                .buttonStyle(.plain)
            }
            Text(title)
                .font(.rex(22, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            if let trailing = trailing {
                Button(action: { onTrailing?() }) {
                    Text(trailing)
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct RexEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text(title)
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text(message)
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }
}
