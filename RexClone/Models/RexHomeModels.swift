import Foundation
import Combine

// MARK: - 首页统一卡片模型

/// 发现页所有模块共用的卡片数据（TMDB / 豆瓣 / 动漫 / 本地目录统一成这一种）
struct RexHomeItem: Identifiable, Hashable {
    let key: String
    let tmdbID: Int?
    let mediaType: String       // "movie" / "tv"
    let title: String
    let originalTitle: String
    let dateText: String        // YYYY-MM-DD（没有则为年份）
    let posterPath: String?
    let backdropPath: String?
    let overview: String
    let rating: Double
    let genres: String
    let source: String          // tmdb / douban / anime / regional / local
    let localArt: String?       // 本地目录兜底海报 / 横版图（无远程图时展示）

    var id: String { key }

    var yearText: String {
        let y = String(dateText.prefix(4))
        return y.isEmpty ? "—" : y
    }

    var posterURL: String? { RexTMDBService.imageURL(path: posterPath, size: "w500") }
    var posterLargeURL: String? { RexTMDBService.imageURL(path: posterPath, size: "original") ?? posterURL }
    var backdropURL: String? { RexTMDBService.imageURL(path: backdropPath, size: "w780") }
    var backdropLargeURL: String? { RexTMDBService.imageURL(path: backdropPath, size: "original") ?? backdropURL }

    /// 列表卡片副标题：电影显示年份，剧集/动漫显示首播日期（对照 Rex 录屏）
    var listSubtitle: String {
        mediaType == "tv" ? (dateText.isEmpty ? yearText : dateText) : yearText
    }

    /// 横版趋势卡的副标题：2026 · 动作/科幻
    var wideSubtitle: String {
        [yearText, genres].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var tmdbItem: RexTMDBItem? {
        guard let id = tmdbID else { return nil }
        return RexTMDBItem(
            mediaType: mediaType,
            tmdbID: id,
            title: title,
            originalTitle: originalTitle,
            year: yearText == "—" ? "" : yearText,
            posterPath: posterPath,
            backdropPath: backdropPath,
            overview: overview,
            voteAverage: rating,
            genreIDs: [],
            dateText: dateText
        )
    }

    var detailSeed: RexDetailSeed {
        RexDetailSeed(
            id: "home:\(key)",
            title: title,
            originalTitle: originalTitle,
            year: yearText == "—" ? "" : yearText,
            overview: overview,
            posterURL: posterLargeURL ?? "",
            backdropURL: backdropLargeURL ?? "",
            genres: genres.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
            mediaType: mediaType,
            tmdbID: tmdbID ?? 0
        )
    }

    init(key: String, tmdbID: Int?, mediaType: String, title: String, originalTitle: String = "",
         dateText: String = "", posterPath: String? = nil, backdropPath: String? = nil,
         overview: String = "", rating: Double = 0, genres: String = "", source: String = "tmdb",
         localArt: String? = nil) {
        self.key = key
        self.tmdbID = tmdbID
        self.mediaType = mediaType
        self.title = title
        self.originalTitle = originalTitle
        self.dateText = dateText
        self.posterPath = posterPath
        self.backdropPath = backdropPath
        self.overview = overview
        self.rating = rating
        self.genres = genres
        self.source = source
        self.localArt = localArt
    }

    init(tmdb: RexTMDBItem) {
        self.init(
            key: "tmdb:\(tmdb.mediaType):\(tmdb.tmdbID)",
            tmdbID: tmdb.tmdbID,
            mediaType: tmdb.mediaType,
            title: tmdb.title,
            originalTitle: tmdb.originalTitle,
            dateText: tmdb.displayDate,
            posterPath: tmdb.posterPath,
            backdropPath: tmdb.backdropPath,
            overview: tmdb.overview,
            rating: tmdb.voteAverage,
            genres: tmdb.genreNames.prefix(2).joined(separator: "/"),
            source: "tmdb"
        )
    }

    init(local: MediaItem) {
        self.init(
            key: "local:\(local.id)",
            tmdbID: local.tmdbID > 0 ? local.tmdbID : nil,
            mediaType: local.mediaType.isEmpty ? (local.isSeries ? "tv" : "movie") : local.mediaType,
            title: local.title,
            originalTitle: local.originalTitle,
            dateText: local.dateLine,
            posterPath: nil,
            backdropPath: nil,
            overview: local.overview,
            rating: local.ratings.compactMap { Double($0.value) }.max() ?? 0,
            genres: local.genres.prefix(2).joined(separator: "/"),
            source: "local",
            localArt: local.poster.isEmpty ? local.art : local.poster
        )
    }
}

// MARK: - 首页人物

struct RexHomePerson: Identifiable, Hashable {
    let id: Int
    let name: String
    let profilePath: String?
    let department: String

    var profileURL: String? { RexTMDBService.imageURL(path: profilePath, size: "w185") }

    var roleText: String {
        switch department {
        case "Acting": return "演员"
        case "Directing": return "导演"
        case "Writing": return "编剧"
        case "Production": return "制片"
        case "Sound": return "音乐"
        case "Camera": return "摄影"
        default: return "演员"
        }
    }
}

// MARK: - 播出平台 / 电影公司

struct RexHomeBrand: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String          // SF Symbol（无 logo 图片时绘制）
    let tintHex: UInt32
    let style: String           // "netflix" / "disney" / "apple" / "hbo" / "hulu" / "prime" / "paramount" / "text"
    var networkID: String = ""
    var companyID: String = ""
}

enum RexHomeBrands {
    static let networks: [RexHomeBrand] = [
        RexHomeBrand(id: "netflix", name: "Netflix", symbol: "n.square.fill", tintHex: 0xE50914, style: "netflix", networkID: "213"),
        RexHomeBrand(id: "disney", name: "Disney+", symbol: "sparkles", tintHex: 0x0B3D91, style: "disney", networkID: "2739"),
        RexHomeBrand(id: "apple", name: "Apple TV+", symbol: "apple.logo", tintHex: 0x111111, style: "apple", networkID: "2552"),
        RexHomeBrand(id: "hbomax", name: "HBO Max", symbol: "play.rectangle.fill", tintHex: 0x5B2BE0, style: "hbo", networkID: "3186"),
        RexHomeBrand(id: "hulu", name: "Hulu", symbol: "h.square.fill", tintHex: 0x1CE783, style: "hulu", networkID: "453"),
        RexHomeBrand(id: "prime", name: "Prime Video", symbol: "play.fill", tintHex: 0x00A8E1, style: "prime", networkID: "1024"),
        RexHomeBrand(id: "paramount", name: "Paramount+", symbol: "mountain.2.fill", tintHex: 0x0064FF, style: "paramount", networkID: "4330"),
        RexHomeBrand(id: "tencent", name: "腾讯视频", symbol: "play.tv.fill", tintHex: 0xFF7A00, style: "text", networkID: "2009"),
        RexHomeBrand(id: "iqiyi", name: "爱奇艺", symbol: "play.tv.fill", tintHex: 0x00BE06, style: "text", networkID: "2008"),
        RexHomeBrand(id: "youku", name: "优酷", symbol: "play.tv.fill", tintHex: 0x1A9CFF, style: "text", networkID: "2007"),
        RexHomeBrand(id: "mango", name: "芒果TV", symbol: "play.tv.fill", tintHex: 0xFF5A1F, style: "text", networkID: "2006")
    ]

    static let companies: [RexHomeBrand] = [
        RexHomeBrand(id: "disney-co", name: "迪士尼", symbol: "castle.fill", tintHex: 0x1B2A6B, style: "text", companyID: "2"),
        RexHomeBrand(id: "wb", name: "华纳兄弟", symbol: "shield.fill", tintHex: 0x0B2E6B, style: "text", companyID: "174"),
        RexHomeBrand(id: "columbia", name: "哥伦比亚影业", symbol: "camera.fill", tintHex: 0x6B5A3E, style: "text", companyID: "5"),
        RexHomeBrand(id: "sony", name: "索尼影业", symbol: "film.fill", tintHex: 0x1F1F1F, style: "text", companyID: "34"),
        RexHomeBrand(id: "universal", name: "环球影业", symbol: "globe.americas.fill", tintHex: 0x1A2B4A, style: "text", companyID: "33"),
        RexHomeBrand(id: "paramount-co", name: "派拉蒙影业", symbol: "mountain.2.fill", tintHex: 0x0A1F44, style: "text", companyID: "4"),
        RexHomeBrand(id: "fox", name: "二十世纪影业", symbol: "sun.haze.fill", tintHex: 0x3A3A3A, style: "text", companyID: "25"),
        RexHomeBrand(id: "marvel", name: "Marvel", symbol: "bolt.fill", tintHex: 0xED1D24, style: "text", companyID: "420")
    ]
}

// MARK: - 首页模块种类

enum RexHomeKind: String, Codable, CaseIterable {
    case banner          // 顶部轮播
    case continueWatching
    case posterRow       // 竖版海报横滚（正在热映 / 正在播出 / 今日动漫 / 热门电影…）
    case wideRow         // 横版宽卡横滚（本周趋势 / 今日趋势）
    case immersive       // 沉浸探索：超大竖版海报横滚
    case largeGroup      // 大卡片组（上图 + 下方横版小卡）
    case people          // 热门人物
    case networks        // 播出平台
    case categories      // 分类浏览
    case posterWall      // 高分剧集：白色卡片内海报墙
    case companies       // 电影公司

    var title: String {
        switch self {
        case .banner: return "轮播"
        case .continueWatching: return "继续观看"
        case .posterRow: return "海报横滑"
        case .wideRow: return "宽卡横滑"
        case .immersive: return "沉浸探索"
        case .largeGroup: return "大卡片组"
        case .people: return "人物"
        case .networks: return "播出平台"
        case .categories: return "分类浏览"
        case .posterWall: return "海报墙"
        case .companies: return "电影公司"
        }
    }
}

// MARK: - 首页模块配置

struct RexHomeModuleConfig: Codable, Identifiable, Hashable {
    var id: String
    var kind: RexHomeKind
    var title: String
    var source: String
    var params: [String: String] = [:]
    var hidden: Bool = false
    /// 是否开启轮播图（仅 banner 使用）
    var bannerEnabled: Bool = true

    var typeParam: String { params["type"] ?? "movie" }
    var timeWindow: String { params["time_window"] ?? "week" }
    var dayParam: String { params["day"] ?? "today" }
    var genreParam: String { params["with_genres"] ?? "10751" }
    var countryParam: String { params["with_origin_country"] ?? "CN" }
    var sortParam: String { params["sort_by"] ?? "popularity.desc" }
    var networkParam: String { params["with_networks"] ?? "213" }
    var companyParam: String { params["with_companies"] ?? "2" }
    var regionParam: String { params["region"] ?? "auto" }
}

// MARK: - 发现页（自定义页面）

/// 一个「发现页」= 一套可独立编辑的首页配置（头像 / 名称 / 轮播 / 模块），归属于某个观影环境
struct RexHomePage: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var environmentID: String
    var avatar: String = "dino:0"
    var carouselEnabled: Bool = true
    var carouselSource: String = "recommended"
    var templateID: String = "default"
    var modules: [RexHomeModuleConfig] = []
    var createdAt: Date = Date()

    var displayName: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "首页" : t
    }
}

// MARK: - 首页配置存储（多发现页 / 顺序 / 隐藏 / 参数 / 模板）

@MainActor
final class RexHomeConfigStore: ObservableObject {
    static let shared = RexHomeConfigStore()

    @Published private(set) var pages: [RexHomePage] = []
    @Published private(set) var activePageID: String = ""

    private let pagesKey = "rex.home.pages.v1"
    private let activeMapKey = "rex.home.activeByEnv.v1"
    private let legacyModulesKey = "rex.home.modules.v2"
    private let legacyTemplateKey = "rex.home.template.v2"
    private var activeByEnv: [String: String] = [:]
    private var envCancellable: AnyCancellable?

    private init() {
        load()
        envCancellable = RexEnvironmentStore.shared.activeIDPublisher
            .dropFirst()
            .sink { [weak self] id in
                DispatchQueue.main.async {
                    self?.syncActivePage(for: id)
                }
            }
    }

    // MARK: 读取

    private func load() {
        if let data = UserDefaults.standard.data(forKey: activeMapKey),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            activeByEnv = map
        }
        if let data = UserDefaults.standard.data(forKey: pagesKey),
           let decoded = try? JSONDecoder().decode([RexHomePage].self, from: data),
           !decoded.isEmpty {
            pages = decoded.map { page in
                var p = page
                p.modules = p.modules.filter { $0.kind != .banner }
                return p
            }
        } else {
            // 从 v2.50 的单首页配置迁移
            var mods = RexHomeModuleFactory.defaultModules
            var tpl = "default"
            if let data = UserDefaults.standard.data(forKey: legacyModulesKey),
               let decoded = try? JSONDecoder().decode([RexHomeModuleConfig].self, from: data),
               !decoded.isEmpty {
                let filtered = decoded.filter { $0.kind != .banner }
                if !filtered.isEmpty { mods = filtered }
            }
            if let t = UserDefaults.standard.string(forKey: legacyTemplateKey), !t.isEmpty { tpl = t }
            let envID = RexEnvironmentStore.shared.activeID
            pages = [RexHomePage(id: "page-default", name: "首页", environmentID: envID, avatar: "dino:0", templateID: tpl, modules: mods)]
            activeByEnv[envID] = "page-default"
        }
        syncActivePage(for: RexEnvironmentStore.shared.activeID)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(pages) {
            UserDefaults.standard.set(data, forKey: pagesKey)
        }
        if let data = try? JSONEncoder().encode(activeByEnv) {
            UserDefaults.standard.set(data, forKey: activeMapKey)
        }
    }

    // MARK: 当前发现页

    var activePage: RexHomePage {
        if let page = pages.first(where: { $0.id == activePageID }) { return page }
        return pages.first ?? RexHomePage(id: "page-default", name: "首页", environmentID: RexEnvironmentStore.shared.activeID, modules: RexHomeModuleFactory.defaultModules)
    }

    /// 当前发现页的模块（兼容旧调用）
    var modules: [RexHomeModuleConfig] { activePage.modules }

    var visibleModules: [RexHomeModuleConfig] {
        activePage.modules.filter { !$0.hidden && $0.kind != .banner }
    }

    var templateID: String {
        get { activePage.templateID }
        set { updateActive { $0.templateID = newValue } }
    }

    var pageName: String { activePage.displayName }
    var avatar: String { activePage.avatar }
    var carouselEnabled: Bool { activePage.carouselEnabled }
    var carouselSource: String { activePage.carouselSource }

    private func updateActive(_ mutate: (inout RexHomePage) -> Void) {
        guard let idx = pages.firstIndex(where: { $0.id == activePageID }) else { return }
        mutate(&pages[idx])
        persist()
    }

    // MARK: 多发现页管理

    func pages(in environmentID: String) -> [RexHomePage] {
        pages.filter { $0.environmentID == environmentID }
    }

    var activeEnvironmentPages: [RexHomePage] {
        pages(in: RexEnvironmentStore.shared.activeID)
    }

    /// 切换环境后，切到该环境上次使用的发现页；没有则建一个默认发现页
    func syncActivePage(for environmentID: String) {
        if let saved = activeByEnv[environmentID],
           pages.contains(where: { $0.id == saved && $0.environmentID == environmentID }) {
            if activePageID != saved { activePageID = saved }
            return
        }
        if let first = pages.first(where: { $0.environmentID == environmentID }) {
            activePageID = first.id
            activeByEnv[environmentID] = first.id
            persist()
            return
        }
        let page = makePage(name: "首页", environmentID: environmentID, modules: RexHomeModuleFactory.defaultModules, templateID: "default")
        pages.append(page)
        activePageID = page.id
        activeByEnv[environmentID] = page.id
        persist()
    }

    private func defaultAvatar(for environmentID: String) -> String {
        let seed = RexEnvironmentStore.shared.environments.first(where: { $0.id == environmentID })?.colorSeed ?? 0
        return "dino:\(seed)"
    }

    private func makePage(name: String, environmentID: String, modules: [RexHomeModuleConfig], templateID: String,
                         avatar: String? = nil, carouselEnabled: Bool = true, carouselSource: String = "recommended") -> RexHomePage {
        let id = "page-\(UUID().uuidString.prefix(6))"
        let freshModules: [RexHomeModuleConfig] = modules.filter { $0.kind != .banner }.map { m in
            var c = m
            c.id = "\(m.source)-\(UUID().uuidString.prefix(6))"
            c.hidden = false
            return c
        }
        return RexHomePage(
            id: id,
            name: name,
            environmentID: environmentID,
            avatar: avatar ?? defaultAvatar(for: environmentID),
            carouselEnabled: carouselEnabled,
            carouselSource: carouselSource,
            templateID: templateID,
            modules: freshModules
        )
    }

    @discardableResult
    func addPage(name: String = "首页", environmentID: String? = nil, modules: [RexHomeModuleConfig]? = nil,
                 templateID: String = "default", copyFrom: RexHomePage? = nil, activate: Bool = true) -> RexHomePage {
        let envID = environmentID ?? RexEnvironmentStore.shared.activeID
        let page = makePage(
            name: name,
            environmentID: envID,
            modules: modules ?? copyFrom?.modules ?? RexHomeModuleFactory.defaultModules,
            templateID: copyFrom?.templateID ?? templateID,
            avatar: copyFrom?.avatar,
            carouselEnabled: copyFrom?.carouselEnabled ?? true,
            carouselSource: copyFrom?.carouselSource ?? "recommended"
        )
        pages.append(page)
        if activate {
            activePageID = page.id
            activeByEnv[envID] = page.id
        }
        persist()
        return page
    }

    @discardableResult
    func deletePage(_ id: String) -> Bool {
        guard let page = pages.first(where: { $0.id == id }) else { return false }
        let siblings = pages.filter { $0.environmentID == page.environmentID }
        guard siblings.count > 1 else { return false }
        pages.removeAll { $0.id == id }
        if activePageID == id {
            let next = pages.first(where: { $0.environmentID == page.environmentID })
            activePageID = next?.id ?? pages.first?.id ?? ""
            if let next { activeByEnv[page.environmentID] = next.id }
        }
        persist()
        return true
    }

    func activatePage(_ id: String) {
        guard let page = pages.first(where: { $0.id == id }) else { return }
        activePageID = id
        activeByEnv[page.environmentID] = id
        persist()
    }

    /// 删除观影环境时清掉该环境的全部发现页
    func removePages(in environmentID: String) {
        pages.removeAll { $0.environmentID == environmentID }
        activeByEnv.removeValue(forKey: environmentID)
        if !pages.contains(where: { $0.id == activePageID }) {
            let envID = RexEnvironmentStore.shared.activeID
            if let next = pages.first(where: { $0.environmentID == envID }) ?? pages.first {
                activePageID = next.id
                activeByEnv[next.environmentID] = next.id
            }
        }
        persist()
    }

    func renamePage(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let idx = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[idx].name = trimmed.isEmpty ? "首页" : trimmed
        persist()
    }

    func setAvatar(_ id: String, avatar: String) {
        guard let idx = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[idx].avatar = avatar
        persist()
    }

    func setCarouselEnabled(_ id: String, _ enabled: Bool) {
        guard let idx = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[idx].carouselEnabled = enabled
        persist()
    }

    func setCarouselSource(_ id: String, _ source: String) {
        guard let idx = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[idx].carouselSource = source
        persist()
    }

    func movePages(from offsets: IndexSet, to destination: Int, in environmentID: String) {
        var envPages = pages(in: environmentID)
        envPages.move(fromOffsets: offsets, toOffset: destination)
        let others = pages.filter { $0.environmentID != environmentID }
        pages = envPages + others
        persist()
    }

    /// 把某个模块复制到指定发现页末尾
    @discardableResult
    func copyModule(_ module: RexHomeModuleConfig, toPageID pageID: String) -> Bool {
        guard let idx = pages.firstIndex(where: { $0.id == pageID }) else { return false }
        var copy = module
        copy.id = "\(module.source)-copy-\(UUID().uuidString.prefix(5))"
        copy.hidden = false
        pages[idx].modules.append(copy)
        persist()
        return true
    }

    /// 复制一个环境的全部发现页到另一个环境（只复制配置，不复制观影记录）
    func copyPages(from sourceEnvID: String, to targetEnvID: String) {
        let source = pages(in: sourceEnvID)
        for page in source {
            _ = addPage(
                name: page.displayName,
                environmentID: targetEnvID,
                copyFrom: page,
                activate: false
            )
        }
    }

    // MARK: 当前页模块编辑（兼容旧调用）

    func updateParams(_ id: String, _ mutate: (inout [String: String]) -> Void) {
        updateActive { page in
            guard let idx = page.modules.firstIndex(where: { $0.id == id }) else { return }
            mutate(&page.modules[idx].params)
        }
    }

    func setHidden(_ id: String, hidden: Bool) {
        updateActive { page in
            guard let idx = page.modules.firstIndex(where: { $0.id == id }) else { return }
            page.modules[idx].hidden = hidden
        }
    }

    func toggleBanner(_ id: String) {
        updateActive { page in
            guard let idx = page.modules.firstIndex(where: { $0.id == id }) else { return }
            page.modules[idx].bannerEnabled.toggle()
        }
    }

    func move(_ id: String, offset: Int) {
        updateActive { page in
            guard let idx = page.modules.firstIndex(where: { $0.id == id }) else { return }
            let visibleIdx = page.modules.indices.filter { !page.modules[$0].hidden }
            guard let pos = visibleIdx.firstIndex(of: idx) else { return }
            let targetPos = pos + offset
            guard targetPos >= 0, targetPos < visibleIdx.count else { return }
            page.modules.swapAt(idx, visibleIdx[targetPos])
        }
    }

    func delete(_ id: String) {
        updateActive { page in
            page.modules.removeAll { $0.id == id }
        }
    }

    /// 快速排序：按给定顺序重排可见模块，隐藏模块保持相对顺序排在末尾
    func setOrder(_ ordered: [RexHomeModuleConfig]) {
        updateActive { page in
            let orderMap = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
            let visible = page.modules.filter { !$0.hidden }
                .sorted { (orderMap[$0.id] ?? Int.max) < (orderMap[$1.id] ?? Int.max) }
            let hidden = page.modules.filter { $0.hidden }
            page.modules = visible + hidden
        }
    }

    func add(_ config: RexHomeModuleConfig) {
        updateActive { page in
            var item = config
            item.id = "\(config.source)-\(UUID().uuidString.prefix(6))"
            item.hidden = false
            page.modules.append(item)
        }
    }

    func reset(to template: RexHomeTemplate) {
        updateActive { page in
            page.modules = template.modules.filter { $0.kind != .banner }
            page.templateID = template.id
        }
    }

    func restoreDefault() {
        reset(to: RexHomeTemplates.all[0])
    }
}

// MARK: - 配置口令（分享 / 导入）

enum RexHomeShareCodec {
    static let prefix = "REXHOME:"

    static func encode(_ page: RexHomePage) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(page) else { return "" }
        return prefix + data.base64EncodedString()
    }

    static func decode(_ text: String) -> RexHomePage? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if raw.hasPrefix(prefix) { raw = String(raw.dropFirst(prefix.count)) }
        raw = raw.replacingOccurrences(of: "\n", with: "")
        guard let data = Data(base64Encoded: raw) ?? raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(RexHomePage.self, from: data)
    }
}

// MARK: - 默认模块与模板

struct RexHomeTemplate: Identifiable, Hashable {
    let id: String
    let name: String
    let previewTitle: String
    let previewYear: String
    let previewStyle: String   // fullWidth / posterWall
    var subtitle: String = ""
    var isCommunity: Bool = false
    let modules: [RexHomeModuleConfig]
}

enum RexHomeModuleFactory {
    static func mod(_ id: String, _ kind: RexHomeKind, _ title: String, _ source: String,
                    _ params: [String: String] = [:]) -> RexHomeModuleConfig {
        RexHomeModuleConfig(id: id, kind: kind, title: title, source: source, params: params)
    }

    /// 与 Rex 录屏一致的默认首页顺序
    static let defaultModules: [RexHomeModuleConfig] = [
        mod("continue", .continueWatching, "继续观看", "continue"),
        mod("nowPlayingMovie", .posterRow, "正在热映", "nowPlaying", ["type": "movie"]),
        mod("onTheAirTV", .posterRow, "正在播出", "nowPlaying", ["type": "tv"]),
        mod("immersive", .immersive, "沉浸探索", "immersive", ["type": "movie"]),
        mod("trendingWeek", .wideRow, "本周趋势", "trending", ["time_window": "week"]),
        mod("regionalVariety", .largeGroup, "近一月 · 热门综艺", "regionalVariety", ["region": "auto"]),
        mod("popularMovie", .largeGroup, "备受欢迎 · 电影", "popular", ["type": "movie"]),
        mod("regionalSeries", .largeGroup, "近一月 · 热门剧集", "regionalSeries", ["region": "auto"]),
        mod("animeToday", .posterRow, "今日动漫", "anime", ["day": "today"]),
        mod("popularPeople", .people, "热门人物", "people"),
        mod("networks", .networks, "播出平台", "networks"),
        mod("categories", .categories, "分类浏览", "categories", ["with_genres": "10751", "type": "movie", "sort_by": "popularity.desc"]),
        mod("topRatedTV", .posterWall, "高分剧集", "topRated", ["type": "tv"]),
        mod("companies", .companies, "电影公司", "companies")
    ]

    /// 编辑模式「+」里可添加的模块
    static let addableModules: [RexHomeModuleConfig] = [
        mod("add_trendingDay", .wideRow, "今日趋势", "trending", ["time_window": "day"]),
        mod("add_latestMovie", .posterRow, "最新电影", "doubanLatest"),
        mod("add_doubanTrending", .posterRow, "豆瓣热门电影", "doubanTrending"),
        mod("add_popularTV", .posterRow, "热门剧集", "popular", ["type": "tv"]),
        mod("add_popularMovie", .posterRow, "热门电影", "popular", ["type": "movie"]),
        mod("add_topRatedMovie", .posterWall, "高分电影", "topRated", ["type": "movie"]),
        mod("add_topRatedTV", .posterWall, "高分剧集", "topRated", ["type": "tv"]),
        mod("add_popularMovieGroup", .largeGroup, "备受欢迎 · 电影", "popular", ["type": "movie"]),
        mod("add_popularTVGroup", .largeGroup, "备受欢迎 · 剧集", "popular", ["type": "tv"]),
        mod("add_regionalSeries", .largeGroup, "近一月 · 热门剧集", "regionalSeries", ["region": "auto"]),
        mod("add_regionalVariety", .largeGroup, "近一月 · 热门综艺", "regionalVariety", ["region": "auto"]),
        mod("add_animeToday", .posterRow, "今日动漫", "anime", ["day": "today"]),
        mod("add_people", .people, "热门人物", "people"),
        mod("add_networks", .networks, "播出平台", "networks"),
        mod("add_categories", .categories, "分类浏览", "categories", ["with_genres": "10751", "type": "movie"]),
        mod("add_companies", .companies, "电影公司", "companies")
    ]
}

enum RexHomeTemplates {
    static let all: [RexHomeTemplate] = builtIn + community

    static let builtIn: [RexHomeTemplate] = [
        RexHomeTemplate(
            id: "default",
            name: "Rex 默认首页",
            previewTitle: "星际穿越",
            previewYear: "2014",
            previewStyle: "fullWidth",
            subtitle: "使用 Rex 内置的完整发现页模块",
            modules: RexHomeModuleFactory.defaultModules
        ),
        RexHomeTemplate(
            id: "cinema",
            name: "沉浸影院",
            previewTitle: "沙丘",
            previewYear: "2021",
            previewStyle: "fullWidth",
            subtitle: "大图沉浸，适合大屏观影",
            modules: [
                RexHomeModuleFactory.defaultModules[0],
                RexHomeModuleFactory.defaultModules[4],
                RexHomeModuleFactory.defaultModules[3],
                RexHomeModuleFactory.defaultModules[1],
                RexHomeModuleFactory.defaultModules[2],
                RexHomeModuleFactory.defaultModules[6],
                RexHomeModuleFactory.defaultModules[8],
                RexHomeModuleFactory.defaultModules[9],
                RexHomeModuleFactory.defaultModules[12],
                RexHomeModuleFactory.defaultModules[13]
            ]
        ),
        RexHomeTemplate(
            id: "minimal",
            name: "极简海报墙",
            previewTitle: "寄生虫",
            previewYear: "2019",
            previewStyle: "posterWall",
            subtitle: "只保留最常用的几组内容",
            modules: [
                RexHomeModuleFactory.defaultModules[0],
                RexHomeModuleFactory.defaultModules[12],
                RexHomeModuleFactory.defaultModules[1],
                RexHomeModuleFactory.defaultModules[2],
                RexHomeModuleFactory.defaultModules[8]
            ]
        )
    ]

    /// 社区模板（PRO 已解锁，全部可直接使用）
    static let community: [RexHomeTemplate] = [
        RexHomeTemplate(
            id: "community-trend",
            name: "追剧日历",
            previewTitle: "繁花",
            previewYear: "2023",
            previewStyle: "fullWidth",
            subtitle: "继续观看 + 正在播出 + 本周趋势",
            isCommunity: true,
            modules: [
                RexHomeModuleFactory.mod("c_continue", .continueWatching, "继续观看", "continue"),
                RexHomeModuleFactory.mod("c_onair", .posterRow, "正在播出", "nowPlaying", ["type": "tv"]),
                RexHomeModuleFactory.mod("c_trend", .wideRow, "本周趋势", "trending", ["time_window": "week"]),
                RexHomeModuleFactory.mod("c_popularTV", .largeGroup, "备受欢迎 · 剧集", "popular", ["type": "tv"]),
                RexHomeModuleFactory.mod("c_topTV", .posterWall, "高分剧集", "topRated", ["type": "tv"])
            ]
        ),
        RexHomeTemplate(
            id: "community-anime",
            name: "二次元日常",
            previewTitle: "葬送的芙莉莲",
            previewYear: "2023",
            previewStyle: "posterWall",
            subtitle: "今日动漫 + 热门人物 + 高分动画",
            isCommunity: true,
            modules: [
                RexHomeModuleFactory.mod("ca_continue", .continueWatching, "继续观看", "continue"),
                RexHomeModuleFactory.mod("ca_anime", .posterRow, "今日动漫", "anime", ["day": "today"]),
                RexHomeModuleFactory.mod("ca_people", .people, "热门人物", "people"),
                RexHomeModuleFactory.mod("ca_top", .posterWall, "高分剧集", "topRated", ["type": "tv"]),
                RexHomeModuleFactory.mod("ca_trend", .wideRow, "今日趋势", "trending", ["time_window": "day"])
            ]
        ),
        RexHomeTemplate(
            id: "community-movie",
            name: "电影迷",
            previewTitle: "奥本海默",
            previewYear: "2023",
            previewStyle: "fullWidth",
            subtitle: "正在热映 + 最新电影 + 电影公司",
            isCommunity: true,
            modules: [
                RexHomeModuleFactory.mod("cm_now", .posterRow, "正在热映", "nowPlaying", ["type": "movie"]),
                RexHomeModuleFactory.mod("cm_latest", .posterRow, "最新电影", "doubanLatest"),
                RexHomeModuleFactory.mod("cm_popular", .largeGroup, "备受欢迎 · 电影", "popular", ["type": "movie"]),
                RexHomeModuleFactory.mod("cm_top", .posterWall, "高分电影", "topRated", ["type": "movie"]),
                RexHomeModuleFactory.mod("cm_companies", .companies, "电影公司", "companies")
            ]
        ),
        RexHomeTemplate(
            id: "community-mini",
            name: "极简三件套",
            previewTitle: "花样年华",
            previewYear: "2000",
            previewStyle: "posterWall",
            subtitle: "继续观看 + 正在热映 + 高分电影",
            isCommunity: true,
            modules: [
                RexHomeModuleFactory.mod("cx_continue", .continueWatching, "继续观看", "continue"),
                RexHomeModuleFactory.mod("cx_now", .posterRow, "正在热映", "nowPlaying", ["type": "movie"]),
                RexHomeModuleFactory.mod("cx_top", .posterWall, "高分电影", "topRated", ["type": "movie"])
            ]
        )
    ]

    static func find(_ text: String) -> RexHomeTemplate? {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return all.first { $0.id.lowercased() == key || $0.name.lowercased() == key }
    }
}
