import SwiftUI

// MARK: - 列表页参数菜单

struct RexHomeMenuOption: Identifiable, Hashable {
    let id: String
    let title: String
}

struct RexHomeMenuSection: Identifiable, Hashable {
    let id: String
    let title: String
    let param: String
    let options: [RexHomeMenuOption]
}

enum RexHomeMenuBuilder {
    static let mediaType = RexHomeMenuSection(id: "type", title: "接口", param: "type", options: [
        RexHomeMenuOption(id: "movie", title: "电影"),
        RexHomeMenuOption(id: "tv", title: "剧集")
    ])

    static let type = RexHomeMenuSection(id: "type", title: "类型", param: "type", options: [
        RexHomeMenuOption(id: "movie", title: "电影"),
        RexHomeMenuOption(id: "tv", title: "剧集")
    ])

    static let timeWindow = RexHomeMenuSection(id: "time_window", title: "时间窗口", param: "time_window", options: [
        RexHomeMenuOption(id: "day", title: "今日"),
        RexHomeMenuOption(id: "week", title: "本周")
    ])

    static let sort = RexHomeMenuSection(id: "sort_by", title: "排序", param: "sort_by", options: [
        RexHomeMenuOption(id: "popularity.desc", title: "热度从高到低"),
        RexHomeMenuOption(id: "release_date.desc", title: "日期从新到旧"),
        RexHomeMenuOption(id: "release_date.asc", title: "日期从旧到新"),
        RexHomeMenuOption(id: "vote_average.desc", title: "评分从高到低"),
        RexHomeMenuOption(id: "vote_count.desc", title: "评价人数从高到低")
    ])

    static let genres: [RexHomeMenuOption] = [
        RexHomeMenuOption(id: "10751", title: "合家欢"),
        RexHomeMenuOption(id: "16", title: "动画"),
        RexHomeMenuOption(id: "35", title: "喜剧"),
        RexHomeMenuOption(id: "80", title: "犯罪"),
        RexHomeMenuOption(id: "99", title: "纪录"),
        RexHomeMenuOption(id: "18", title: "剧情"),
        RexHomeMenuOption(id: "9648", title: "悬疑"),
        RexHomeMenuOption(id: "37", title: "西部"),
        RexHomeMenuOption(id: "10762", title: "儿童"),
        RexHomeMenuOption(id: "878", title: "科幻"),
        RexHomeMenuOption(id: "28", title: "动作"),
        RexHomeMenuOption(id: "53", title: "惊悚"),
        RexHomeMenuOption(id: "10764", title: "真人秀")
    ]

    static let countries: [RexHomeMenuOption] = [
        RexHomeMenuOption(id: "CN", title: "中国"),
        RexHomeMenuOption(id: "US", title: "美国"),
        RexHomeMenuOption(id: "GB", title: "英国"),
        RexHomeMenuOption(id: "JP", title: "日本"),
        RexHomeMenuOption(id: "KR", title: "韩国")
    ]

    static let regions: [RexHomeMenuOption] = [
        RexHomeMenuOption(id: "auto", title: "跟随语言"),
        RexHomeMenuOption(id: "chinese", title: "中文"),
        RexHomeMenuOption(id: "western", title: "欧美"),
        RexHomeMenuOption(id: "british", title: "英剧"),
        RexHomeMenuOption(id: "taiwan", title: "台剧"),
        RexHomeMenuOption(id: "hong_kong", title: "港剧"),
        RexHomeMenuOption(id: "japanese", title: "日文"),
        RexHomeMenuOption(id: "korean", title: "韩文"),
        RexHomeMenuOption(id: "thai", title: "泰文")
    ]

    static let weekdays: [RexHomeMenuOption] = [
        RexHomeMenuOption(id: "today", title: "今天"),
        RexHomeMenuOption(id: "星期一", title: "星期一"),
        RexHomeMenuOption(id: "星期二", title: "星期二"),
        RexHomeMenuOption(id: "星期三", title: "星期三"),
        RexHomeMenuOption(id: "星期四", title: "星期四"),
        RexHomeMenuOption(id: "星期五", title: "星期五"),
        RexHomeMenuOption(id: "星期六", title: "星期六"),
        RexHomeMenuOption(id: "星期日", title: "星期日")
    ]

    static let networkOptions: [RexHomeMenuOption] = RexHomeBrands.networks.map {
        RexHomeMenuOption(id: $0.networkID, title: $0.name)
    }

    static let companyOptions: [RexHomeMenuOption] = RexHomeBrands.companies.map {
        RexHomeMenuOption(id: $0.companyID, title: $0.name)
    }

    /// 按模块数据源生成「···」菜单（对照 rex-tmdb.js / bangumi.js 的参数声明）
    static func sections(for config: RexHomeModuleConfig) -> [RexHomeMenuSection] {
        switch config.source {
        case "nowPlaying":
            return [mediaType]
        case "trending":
            return [timeWindow]
        case "popular":
            return [type]
        case "topRated":
            return [mediaType]
        case "categories":
            var list: [RexHomeMenuSection] = [
                RexHomeMenuSection(id: "with_genres", title: "分类", param: "with_genres", options: genres),
                type
            ]
            if config.genreParam == "10764" {
                list.append(RexHomeMenuSection(id: "with_origin_country", title: "国家", param: "with_origin_country", options: countries))
            }
            list.append(sort)
            return list
        case "networks":
            return [
                RexHomeMenuSection(id: "with_networks", title: "播出平台", param: "with_networks", options: networkOptions),
                RexHomeMenuSection(id: "type", title: "类型", param: "type", options: [
                    RexHomeMenuOption(id: "tv", title: "剧集"),
                    RexHomeMenuOption(id: "movie", title: "电影")
                ]),
                sort
            ]
        case "companies":
            return [
                RexHomeMenuSection(id: "with_companies", title: "出品公司", param: "with_companies", options: companyOptions),
                sort
            ]
        case "anime":
            return [RexHomeMenuSection(id: "day", title: "星期", param: "day", options: weekdays)]
        case "regionalSeries", "regionalVariety":
            return [RexHomeMenuSection(id: "region", title: "地区", param: "region", options: regions)]
        default:
            return []
        }
    }
}

// MARK: - 列表页数据

final class RexHomeListStore: ObservableObject {
    @Published var config: RexHomeModuleConfig
    @Published private(set) var items: [RexHomeItem] = []
    @Published private(set) var people: [RexHomePerson] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = false
    @Published private(set) var errorText: String?
    @Published private(set) var usedFallback = false
    @Published private(set) var brandBackdrops: [String: [String]] = [:]

    private var page = 1
    private var loadingMore = false
    private var loadToken = 0

    init(config: RexHomeModuleConfig) {
        self.config = config
    }

    func loadFirst() async {
        loadToken += 1
        let token = loadToken
        isLoading = true
        errorText = nil
        let result = await RexHomeFeedService.load(config, page: 1)
        // 切换参数时可能有多次请求并发，只采用最后一次的结果
        guard token == loadToken else { return }
        items = result.items
        people = result.people
        hasMore = result.hasMore
        usedFallback = result.usedFallback
        brandBackdrops = result.brandBackdrops
        page = 1
        isLoading = false
        if items.isEmpty && people.isEmpty && brandBackdrops.isEmpty {
            errorText = "没有内容"
        }
    }

    func loadMoreIfNeeded(currentItem: RexHomeItem) async {
        guard hasMore, !loadingMore, !isLoading else { return }
        guard let idx = items.firstIndex(of: currentItem), idx >= items.count - 4 else { return }
        loadingMore = true
        let next = page + 1
        let result = await RexHomeFeedService.load(config, page: next)
        if !result.items.isEmpty {
            let existing = Set(items.map { $0.key })
            items.append(contentsOf: result.items.filter { !existing.contains($0.key) })
            hasMore = result.hasMore
            page = next
        } else {
            hasMore = false
        }
        loadingMore = false
    }

    func updateParam(_ key: String, value: String) async {
        guard config.params[key] != value else { return }
        config.params[key] = value
        // 分类联动：动作/惊悚强制电影，儿童/真人秀强制剧集（与 rex-tmdb.js 一致）
        if config.source == "categories", key == "with_genres" {
            if ["28", "53"].contains(value) { config.params["type"] = "movie" }
            if ["10762", "10764", "10766"].contains(value) { config.params["type"] = "tv" }
        }
        await loadFirst()
    }
}

// MARK: - 列表页

struct RexHomeListPage: View {
    @EnvironmentObject private var router: RexRouter
    let config: RexHomeModuleConfig
    @StateObject private var store: RexHomeListStore
    @State private var showMenu = false
    @State private var appeared = false

    init(config: RexHomeModuleConfig) {
        self.config = config
        _store = StateObject(wrappedValue: RexHomeListStore(config: config))
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var menuSections: [RexHomeMenuSection] {
        RexHomeMenuBuilder.sections(for: store.config)
    }

    var body: some View {
        ZStack(alignment: .top) {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if store.config.kind == .people {
                        peopleGrid
                    } else if store.config.kind == .networks || store.config.kind == .companies {
                        brandGrid
                    } else {
                        posterGrid
                    }

                    if store.isLoading && store.items.isEmpty && store.people.isEmpty {
                        loadingGrid
                    }

                    if let error = store.errorText, store.items.isEmpty, store.people.isEmpty, !store.isLoading {
                        emptyView(error)
                    }

                    Spacer(minLength: 100)
                }
                .padding(.horizontal, 16)
                .padding(.top, 54)
            }
            .refreshable {
                await store.loadFirst()
            }

            RexHomeNavBar(title: store.config.title, showsMenu: !menuSections.isEmpty, menuOpen: $showMenu)
                .padding(.horizontal, 12)
                .padding(.top, 2)

            if showMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { showMenu = false } }
                menuCard
                    .padding(.trailing, 14)
                    .padding(.top, 48)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                    .zIndex(5)
            }
        }
        .task {
            if !appeared {
                appeared = true
                await store.loadFirst()
            }
        }
    }

    // MARK: 网格

    private var posterGrid: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(store.items) { item in
                Button {
                    open(item)
                } label: {
                    RexHomePosterCard(item: item, subtitle: item.listSubtitle)
                }
                .buttonStyle(RexPressStyle())
                .task {
                    await store.loadMoreIfNeeded(currentItem: item)
                }
            }
        }
    }

    private var peopleGrid: some View {
        LazyVGrid(columns: columns, spacing: 20) {
            ForEach(store.people) { person in
                Button {
                    router.push(.homePerson(person))
                } label: {
                    VStack(spacing: 7) {
                        RexHomePersonAvatar(person: person, size: 92)
                        Text(person.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text(person.roleText)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    private var brandGrid: some View {
        let brands = store.config.kind == .companies ? RexHomeBrands.companies : RexHomeBrands.networks
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 16) {
            ForEach(brands) { brand in
                Button {
                    var cfg = store.config
                    cfg.title = brand.name
                    cfg.params = store.config.kind == .companies
                        ? ["with_companies": brand.companyID, "sort_by": "popularity.desc"]
                        : ["with_networks": brand.networkID, "type": "tv", "sort_by": "popularity.desc"]
                    cfg.source = store.config.kind == .companies ? "companies" : "networks"
                    cfg.id = "brand-\(brand.id)"
                    router.push(.homeList(cfg))
                } label: {
                    RexHomeBrandCard(brand: brand, backdrops: store.brandBackdrops[brand.id] ?? [], compact: false)
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    private var loadingGrid: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(0..<9, id: \.self) { _ in
                VStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.55))
                        .frame(width: 70, height: 11)
                }
            }
        }
    }

    private func emptyView(_ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "questionmark.square.dashed")
                .font(.system(size: 34, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
            Button {
                Task { await store.loadFirst() }
            } label: {
                Text("重试")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 34)
                    .background(Capsule().fill(RexTheme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 120)
    }

    // MARK: 菜单卡片

    private var menuCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(menuSections.enumerated()), id: \.element.id) { index, section in
                if index > 0 {
                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 0.6)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                }
                Text(section.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 16)
                    .padding(.top, index == 0 ? 12 : 8)
                    .padding(.bottom, 4)
                ForEach(section.options) { option in
                    Button {
                        Task {
                            await store.updateParam(section.param, value: option.id)
                        }
                        withAnimation(.easeOut(duration: 0.12)) { showMenu = false }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(width: 16)
                                .opacity(store.config.params[section.param] == option.id ? 1 : 0)
                            Text(option.title)
                                .font(.system(size: 15, weight: store.config.params[section.param] == option.id ? .semibold : .regular))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .frame(width: 220)
        .background(
            RexGlassBackground(dark: false, cornerRadius: 16, tintOpacity: 0.72, highlightOpacity: 0.9, shadowOpacity: 0.18, shadowRadius: 24, shadowOffsetY: 10)
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.65), lineWidth: 1))
    }

    private func open(_ item: RexHomeItem) {
        if let id = item.tmdbID {
            _ = id
            router.push(.detailSeed(item.detailSeed))
        } else if let localID = item.key.split(separator: ":").last, item.key.hasPrefix("local:") {
            router.push(.detail(String(localID)))
        }
    }
}

// MARK: - 通用导航栏（< 返回 + 居中标题 + 菜单/自定义尾部）

struct RexHomeNavBar<Trailing: View>: View {
    let title: String
    var showsMenu: Bool = false
    @Binding var menuOpen: Bool
    let trailing: Trailing

    init(title: String, showsMenu: Bool = false, menuOpen: Binding<Bool>, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.showsMenu = showsMenu
        self._menuOpen = menuOpen
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 88)

            HStack {
                BackButton()
                Spacer()
                trailing
            }
        }
        .frame(height: 44)
    }
}

extension RexHomeNavBar where Trailing == RexHomeMenuTrailing {
    init(title: String, showsMenu: Bool, menuOpen: Binding<Bool>) {
        self.init(title: title, showsMenu: showsMenu, menuOpen: menuOpen) {
            RexHomeMenuTrailing(showsMenu: showsMenu, menuOpen: menuOpen)
        }
    }
}

struct RexHomeMenuTrailing: View {
    let showsMenu: Bool
    @Binding var menuOpen: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { menuOpen.toggle() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(showsMenu ? 1 : 0)
        .allowsHitTesting(showsMenu)
    }
}

struct BackButton: View {
    @EnvironmentObject private var router: RexRouter

    var body: some View {
        Button {
            router.pop()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                Text("返回")
                    .font(.system(size: 16, weight: .medium))
            }
            .foregroundColor(RexTheme.textPrimary)
            .frame(height: 44)
            .padding(.trailing, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 海报卡（列表页 / 首页横滚共用）

struct RexHomePosterCard: View {
    let item: RexHomeItem
    var subtitle: String
    var width: CGFloat? = nil

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: 0xE7E4F0))
                if item.posterURL != nil || item.localArt != nil {
                    RexHomeArt(url: item.posterURL, artName: item.localArt, maxPixel: 600)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(item.title.prefix(2))
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Text(subtitle)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }
}

// MARK: - 人物头像

struct RexHomePersonAvatar: View {
    let person: RexHomePerson
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0xE7E4F0))
            if let url = person.profileURL {
                RexRemoteImage(urlString: url, maxPixel: 400)
                    .frame(width: size, height: size)
            } else {
                Text(String(person.name.prefix(1)))
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
    }
}

// MARK: - 通用封面（远程图优先，其次本地目录兜底图）

struct RexHomeArt: View {
    let url: String?
    let artName: String?
    var maxPixel: CGFloat = 600

    var body: some View {
        if let url = url, !url.isEmpty {
            RexRemoteImage(urlString: url, maxPixel: maxPixel)
        } else if let artName = artName, !artName.isEmpty, let ui = RexArtLoader.image(named: artName) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
        } else {
            Color.clear
        }
    }
}
