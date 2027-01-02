import Foundation
import Combine

// MARK: - 搜索源开关（搜索栏「选择搜索源」面板 + 搜索设置共用）

/// 搜索页可开关的搜索源：只负责「查哪些源」，持久化到 UserDefaults。
@MainActor
final class RexSearchSourceStore: ObservableObject {
    static let shared = RexSearchSourceStore()

    enum Source: String, CaseIterable, Identifiable {
        case tmdb
        case douban
        case cat
        case module

        var id: String { rawValue }

        var title: String {
            switch self {
            case .tmdb: return "TMDB"
            case .douban: return "豆瓣"
            case .cat: return "猫源"
            case .module: return "模块"
            }
        }

        var subtitle: String {
            switch self {
            case .tmdb: return "电影 / 剧集资料库"
            case .douban: return "影视条目与人物"
            case .cat: return "猫源站内资源"
            case .module: return "订阅模块"
            }
        }
    }

    @Published private(set) var enabled: Set<Source> = Set(Source.allCases)

    private let key = "rex.search.sources.v1"

    private init() {
        if let saved = UserDefaults.standard.stringArray(forKey: key) {
            enabled = Set(saved.compactMap { Source(rawValue: $0) })
        }
    }

    func isEnabled(_ source: Source) -> Bool { enabled.contains(source) }

    func toggle(_ source: Source) {
        if enabled.contains(source) {
            enabled.remove(source)
        } else {
            enabled.insert(source)
        }
        persist()
    }

    func selectAll() {
        enabled = Set(Source.allCases)
        persist()
    }

    func deselectAll() {
        enabled = []
        persist()
    }

    var isEmpty: Bool { enabled.isEmpty }

    private func persist() {
        UserDefaults.standard.set(enabled.map { $0.rawValue }.sorted(), forKey: key)
    }
}

// MARK: - 搜索历史（聚焦搜索框且未输入时，在搜索栏上方显示历史词胶囊）

@MainActor
final class RexSearchHistoryStore: ObservableObject {
    static let shared = RexSearchHistoryStore()

    @Published private(set) var words: [String] = []

    private let key = "rex.search.history.v1"
    private let maxCount = 12

    private init() {
        words = UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    func record(_ raw: String) {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return }
        var next = words.filter { $0 != word }
        next.insert(word, at: 0)
        if next.count > maxCount { next = Array(next.prefix(maxCount)) }
        guard next != words else { return }
        words = next
        persist()
    }

    func remove(_ word: String) {
        let next = words.filter { $0 != word }
        guard next != words else { return }
        words = next
        persist()
    }

    func clear() {
        guard !words.isEmpty else { return }
        words = []
        UserDefaults.standard.set([String](), forKey: key)
    }

    private func persist() {
        UserDefaults.standard.set(words, forKey: key)
    }
}

// MARK: - 搜索页默认页内容（TMDB 热门电影 / 电视剧 / 人物）

/// 搜索页未输入关键词时展示的电影 / 电视剧 / 人物。
/// 走 TMDB 热门榜（有海报、年份、评分、简介），未配置 TMDB 或请求失败时由搜索页回退到本地目录。
@MainActor
final class RexSearchBrowseStore: ObservableObject {
    static let shared = RexSearchBrowseStore()

    @Published private(set) var movies: [RexTMDBItem] = []
    @Published private(set) var series: [RexTMDBItem] = []
    @Published private(set) var people: [RexTMDBPerson] = []
    @Published private(set) var isLoading = false

    private var moviePage = 1
    private var tvPage = 1
    private var peoplePage = 1
    private var loadedAt = Date.distantPast
    private var loadTask: Task<Void, Never>?
    private let maxPage = 5

    private init() {}

    /// 有内容时缓存 5 分钟，避免每次进搜索页都重新拉
    func loadIfNeeded() {
        guard RexTMDBConfig.isConfigured else { return }
        if (!movies.isEmpty || !series.isEmpty), Date().timeIntervalSince(loadedAt) < 300 { return }
        loadAll()
    }

    /// 分区标题旁的「换一批」：切到下一页热门榜
    func refreshMovies() {
        guard RexTMDBConfig.isConfigured else { return }
        moviePage = moviePage >= maxPage ? 1 : moviePage + 1
        let page = moviePage
        Task { [weak self] in
            guard let items = try? await RexTMDBService.popularMovies(page: page), !items.isEmpty else { return }
            self?.movies = items
        }
    }

    func refreshSeries() {
        guard RexTMDBConfig.isConfigured else { return }
        tvPage = tvPage >= maxPage ? 1 : tvPage + 1
        let page = tvPage
        Task { [weak self] in
            guard let items = try? await RexTMDBService.popularTV(page: page), !items.isEmpty else { return }
            self?.series = items
        }
    }

    func refreshPeople() {
        guard RexTMDBConfig.isConfigured else { return }
        peoplePage = peoplePage >= maxPage ? 1 : peoplePage + 1
        let page = peoplePage
        Task { [weak self] in
            guard let items = try? await RexTMDBService.popularPeople(page: page), !items.isEmpty else { return }
            self?.people = items
        }
    }

    private func loadAll() {
        loadTask?.cancel()
        isLoading = true
        let mp = moviePage
        let tp = tvPage
        let pp = peoplePage
        loadTask = Task { [weak self] in
            async let movieTask: [RexTMDBItem]? = try? await RexTMDBService.popularMovies(page: mp)
            async let tvTask: [RexTMDBItem]? = try? await RexTMDBService.popularTV(page: tp)
            async let peopleTask: [RexTMDBPerson]? = try? await RexTMDBService.popularPeople(page: pp)
            let (m, t, p) = await (movieTask, tvTask, peopleTask)
            guard !Task.isCancelled, let self = self else { return }
            if let m { self.movies = m }
            if let t { self.series = t }
            if let p { self.people = p }
            self.loadedAt = Date()
            self.isLoading = false
        }
    }
}

/// 搜索页的搜索状态（搜索词与结果）常驻内存：
/// 从搜索页进入猫源详情/选集等页面后再返回，直接恢复上次的搜索结果，不再重新搜索。
@MainActor
final class RexSearchStore: ObservableObject {
    static let shared = RexSearchStore()

    @Published var query: String = ""
    @Published private(set) var remoteHits: [DoubanHit] = []
    @Published private(set) var catHits: [CatSourceHit] = []
    /// 猫源结果按来源分组：搜索过程中按来源增量追加，界面按分组渲染，不再整表重排
    @Published private(set) var catGroups: [CatSourceHitGroup] = []
    @Published private(set) var widgetHits: [RexWidgetSearchHit] = []
    /// TMDB 搜索结果（仅在配置了 TMDB API 后出现）
    @Published private(set) var tmdbHits: [RexTMDBItem] = []
    /// 豆瓣 / 猫源首屏仍在搜索
    @Published private(set) var isSearching = false
    /// 猫源仍在搜索（用于首屏后的提示）
    @Published private(set) var isSearchingCat = false
    @Published private(set) var isSearchingModules = false
    @Published private(set) var isSearchingTMDB = false
    @Published private(set) var searchError: String?
    /// 每个猫源的搜索状态：true = 还在搜（搜索结果页左栏/骨架卡用）
    @Published private(set) var catSearchStates: [String: Bool] = [:]
    /// 参与本次搜索的猫源数量（资源库可见且搜索开关开启）
    @Published private(set) var totalCatCount = 0
    /// 已完成搜索的猫源数量
    @Published private(set) var doneCatCount = 0

    /// 当前正在展示（或已完成）结果对应的搜索词
    private var activeQuery: String?
    private var searchTask: Task<Void, Never>?
    /// 输入防抖：中文输入法逐字变化时不立刻清空结果/发起搜索，停顿后再搜
    private var debounceTask: Task<Void, Never>?
    private var pendingQuery: String?
    private var resourceObserver: NSObjectProtocol?

    private init() {
        // 资源库分组 / 单项开关或资源增删后，按新的可见范围重搜当前词，
        // 否则关闭的模块 / 猫源会一直留在搜索页结果里。
        resourceObserver = NotificationCenter.default.addObserver(
            forName: RexResourceStore.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let q = self.activeQuery, !q.isEmpty else { return }
                self.searchTask?.cancel()
                self.searchTask = nil
                self.start(q)
            }
        }
    }

    /// 搜索词变化时调用：同一个词且已有结果/正在搜索时不重复请求。
    func searchIfNeeded(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            debounceTask?.cancel()
            debounceTask = nil
            pendingQuery = nil
            reset()
            return
        }
        if activeQuery == q { return }
        if pendingQuery == q { return }
        pendingQuery = q
        debounceTask?.cancel()
        // 输入过程中先停掉上一轮仍在跑的搜索，给键盘/滚动让出 CPU
        searchTask?.cancel()
        searchTask = nil
        activeQuery = nil
        debounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled, let self = self else { return }
            guard self.pendingQuery == q, self.activeQuery != q else { return }
            self.pendingQuery = nil
            self.start(q)
        }
    }

    /// 搜索失败后的手动重试
    func retry(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        start(q)
    }

    /// TMDB 配置变更后清掉当前搜索状态，下一次进入搜索页时会带上/去掉 TMDB 重新搜索
    func invalidateTMDB() {
        tmdbHits = []
        isSearchingTMDB = false
        activeQuery = nil
        pendingQuery = nil
        debounceTask?.cancel()
        debounceTask = nil
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
        isSearchingCat = false
        isSearchingModules = false
    }

    private func reset() {
        searchTask?.cancel()
        searchTask = nil
        debounceTask?.cancel()
        debounceTask = nil
        pendingQuery = nil
        activeQuery = nil
        remoteHits = []
        catHits = []
        catGroups = []
        widgetHits = []
        tmdbHits = []
        isSearching = false
        isSearchingCat = false
        isSearchingModules = false
        isSearchingTMDB = false
        catSearchStates = [:]
        totalCatCount = 0
        doneCatCount = 0
        searchError = nil
    }

    private enum SearchEvent {
        case douban([DoubanHit]?)
        case cat([CatSourceHit])
        case modules([RexWidgetSearchHit])
        case tmdb([RexTMDBItem])
    }

    private final class PartialThrottle {
        private let lock = NSLock()
        private var last = Date.distantPast

        func shouldEmit() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            let now = Date()
            // 模块每完成一个都会回调一次，这里限制推送频率，避免整页频繁重排导致卡顿
            if now.timeIntervalSince(last) >= 0.75 {
                last = now
                return true
            }
            return false
        }
    }

    /// 搜索过程中应用按来源分组的增量快照
    private func applyCatGroups(_ groups: [CatSourceHitGroup]) {
        catGroups = groups
        catHits = groups.flatMap(\.hits)
    }

    /// 搜索结束：用最终排序结果重建「猫源+站点」分组（保持到达顺序，组内为最终排序）
    private func applyCatFinal(_ hits: [CatSourceHit]) {
        var buckets: [String: [CatSourceHit]] = [:]
        var order: [String] = []
        var meta: [String: (cat: String, site: String, tag: String)] = [:]
        for hit in hits {
            let key = "\(hit.sourceName)|\(hit.siteName)"
            if buckets[key] == nil {
                order.append(key)
                meta[key] = (hit.sourceName, hit.siteName, hit.siteTag)
            }
            buckets[key, default: []].append(hit)
        }
        // 沿用流式阶段的分组顺序，最终新增的分组追加在后面
        var mergedOrder = catGroups.map(\.id).filter { buckets[$0] != nil }
        for key in order where !mergedOrder.contains(key) { mergedOrder.append(key) }
        let groups = mergedOrder.compactMap { key -> CatSourceHitGroup? in
            guard let list = buckets[key], !list.isEmpty, let m = meta[key] else { return nil }
            return CatSourceHitGroup(catName: m.cat, siteName: m.site, tag: m.tag, hits: Array(list.prefix(120)))
        }
        catGroups = groups
        catHits = hits
    }

    private func start(_ q: String) {
        searchTask?.cancel()
        debounceTask?.cancel()
        debounceTask = nil
        pendingQuery = nil
        activeQuery = q
        let sources = RexSearchSourceStore.shared
        let tmdbEnabled = sources.isEnabled(.tmdb) && RexTMDBConfig.isConfigured
        let doubanEnabled = sources.isEnabled(.douban)
        let catEnabled = sources.isEnabled(.cat)
        let moduleEnabled = sources.isEnabled(.module)
        searchError = nil
        remoteHits = []
        catHits = []
        catGroups = []
        widgetHits = []
        tmdbHits = []
        let started = Date()
        let resourceStore = RexResourceStore.shared
        let visibleCatCount = resourceStore.searchableCatSources.count
        let subStore = RexSubscriptionStore.shared
        let visibleModuleCount = subStore.allWidgets.filter {
            subStore.isEnabled($0.widget) && resourceStore.isModuleVisible($0.widget.url)
        }.count
        // 资源库整组 / 单项都关掉时，即使搜索源开关开着也不再发起请求
        let catActive = catEnabled && visibleCatCount > 0
        let moduleActive = moduleEnabled && visibleModuleCount > 0
        isSearching = doubanEnabled || catActive
        isSearchingCat = catActive
        isSearchingModules = moduleActive
        isSearchingTMDB = tmdbEnabled
        catSearchStates = [:]
        totalCatCount = catActive ? visibleCatCount : 0
        doneCatCount = 0
        RexLog.info(.search, "搜索 \"\(q)\" 开始（TMDB \(tmdbEnabled ? "开" : "关") · 豆瓣 \(doubanEnabled ? "开" : "关") · 猫源 \(catEnabled ? "开" : "关") · 模块 \(moduleEnabled ? "开" : "关")；资源库可见 猫源 \(visibleCatCount) · 模块 \(visibleModuleCount)）")
        // 独立任务：离开搜索页（进入详情等）时不会被取消，返回时结果已经就绪
        searchTask = Task { [weak self] in
            guard let self = self, self.activeQuery == q else { return }

            let throttle = PartialThrottle()
            var doubanCount = 0
            var catCount = 0
            var moduleCount = 0
            var tmdbCount = 0

            await withTaskGroup(of: SearchEvent.self) { group in
                if doubanEnabled {
                    group.addTask {
                        let hits = await Self.fetchDouban(q)
                        return .douban(hits)
                    }
                }
                if catActive {
                    group.addTask {
                        let cats = await CatSourceService.shared.search(
                            q,
                            onUpdate: { partialGroups in
                                // 聚合器已按 1 秒节流推送分组快照，这里直接落到主线程，不再额外节流
                                Task { @MainActor [weak self] in
                                    guard let self = self, self.activeQuery == q, self.isSearchingCat, !Task.isCancelled else { return }
                                    // 只增不减：避免比最终结果更早的旧快照覆盖掉更新后的列表
                                    let count = partialGroups.reduce(0) { $0 + $1.hits.count }
                                    guard count >= self.catHits.count else { return }
                                    self.applyCatGroups(partialGroups)
                                }
                            },
                            onSourceState: { name, searching in
                                Task { @MainActor [weak self] in
                                    guard let self = self, self.activeQuery == q, !Task.isCancelled else { return }
                                    self.catSearchStates[name] = searching
                                    if !searching { self.doneCatCount = self.catSearchStates.values.filter { !$0 }.count }
                                }
                            }
                        )
                        return .cat(cats)
                    }
                }
                if moduleActive {
                    group.addTask {
                        let modules = await RexSubscriptionStore.shared.search(q) { partial in
                            guard throttle.shouldEmit() else { return }
                            Task { @MainActor [weak self] in
                                guard let self = self, self.activeQuery == q, !Task.isCancelled else { return }
                                self.widgetHits = partial
                            }
                        }
                        return .modules(modules)
                    }
                }
                if tmdbEnabled {
                    group.addTask {
                        let items = await Self.fetchTMDB(q)
                        return .tmdb(items)
                    }
                }

                var doubanPending = doubanEnabled
                var catPending = catActive
                for await event in group {
                    if Task.isCancelled { group.cancelAll(); break }
                    guard self.activeQuery == q else { group.cancelAll(); break }
                    let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                    switch event {
                    case .douban(let hits):
                        doubanPending = false
                        doubanCount = hits?.count ?? 0
                        self.remoteHits = hits ?? []
                        if !catPending { self.isSearching = false }
                        RexLog.info(.search, "搜索 \"\(q)\" 豆瓣: \(doubanCount) 条 · \(elapsed)ms")
                    case .cat(let cats):
                        catPending = false
                        catCount = cats.count
                        self.applyCatFinal(cats)
                        self.isSearchingCat = false
                        if !doubanPending { self.isSearching = false }
                        RexLog.info(.search, "搜索 \"\(q)\" 猫源: \(catCount) 条 · \(elapsed)ms")
                    case .modules(let modules):
                        moduleCount = modules.count
                        self.widgetHits = modules
                        self.isSearchingModules = false
                        RexLog.info(.search, "搜索 \"\(q)\" 模块: \(moduleCount) 条 · \(elapsed)ms")
                    case .tmdb(let items):
                        tmdbCount = items.count
                        self.tmdbHits = items
                        self.isSearchingTMDB = false
                        RexLog.info(.search, "搜索 \"\(q)\" TMDB: \(tmdbCount) 条 · \(elapsed)ms")
                    }
                }
            }

            if Task.isCancelled { return }
            guard self.activeQuery == q else { return }
            self.isSearching = false
            self.isSearchingCat = false
            self.isSearchingModules = false
            self.isSearchingTMDB = false
            let totalMs = Int(Date().timeIntervalSince(started) * 1000)
            RexLog.info(.search, "搜索 \"\(q)\" 完成: 豆瓣 \(doubanCount) · 猫源 \(catCount) · 模块 \(moduleCount) · TMDB \(tmdbCount) · 总计 \(totalMs)ms")
            if self.remoteHits.isEmpty && self.catHits.isEmpty && self.widgetHits.isEmpty && self.tmdbHits.isEmpty {
                self.searchError = sources.isEmpty ? nil : "搜索失败，请检查网络后重试"
            } else {
                self.searchError = nil
            }
        }
    }

    private static func fetchTMDB(_ q: String) async -> [RexTMDBItem] {
        do {
            return try await RexTMDBService.search(q)
        } catch {
            if !Task.isCancelled {
                RexLog.warn(.search, "TMDB 搜索失败 \"\(q)\": \(error.localizedDescription)")
            }
            return []
        }
    }

    private static func fetchDouban(_ q: String) async -> [DoubanHit]? {
        do {
            return try await DoubanSearchService.suggest(q)
        } catch {
            if !Task.isCancelled {
                RexLog.warn(.search, "豆瓣搜索失败 \"\(q)\": \(error.localizedDescription)")
            }
            return nil
        }
    }
}
