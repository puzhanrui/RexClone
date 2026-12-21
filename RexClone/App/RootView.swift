import SwiftUI
import UIKit

enum RexRoute: Equatable {
    case detail(String)
    case detailSeed(RexDetailSeed)
    case search
    case module(String)
    case stats
    case playbackSettings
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
    @ObservedObject private var discoverStore = RexDiscoverStore.shared
    @AppStorage(RexAppearance.storageKey) private var appearanceRaw = RexAppearance.light.rawValue
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var dragOffset: CGFloat = 0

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

    private var preferredScheme: ColorScheme? {
        if isDarkHeroPage { return .dark }
        return appearance.colorScheme
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if let route = router.route {
                    routeView(route)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                        .offset(x: dragOffset)
                        .gesture(swipeBackGesture)
                } else {
                    tabView(router.tab)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.22), value: router.stack)
            .onChange(of: router.route) { _ in
                dragOffset = 0
            }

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
        .onChange(of: router.tab) { _ in
            if dockMenuVisible { dockMenuVisible = false }
        }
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
    private var canSwipeBack: Bool {
        guard router.canPop else { return false }
        switch router.route {
        case .player, .playerWithHeaders, .playerSeries, .playerSpec: return false
        default: return true
        }
    }

    private var swipeBackGesture: some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .local)
            .onChanged { value in
                guard canSwipeBack,
                      value.startLocation.x < 90,
                      value.translation.width > 0,
                      abs(value.translation.height) < 90 else { return }
                dragOffset = min(value.translation.width, 340)
            }
            .onEnded { value in
                guard dragOffset > 0 else { return }
                let shouldPop = value.translation.width > 64
                    && value.translation.width > abs(value.translation.height) * 1.2
                withAnimation(.easeInOut(duration: 0.2)) {
                    if shouldPop { router.pop() }
                    dragOffset = 0
                }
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
            discoverContent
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
