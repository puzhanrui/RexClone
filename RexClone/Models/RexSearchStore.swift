import Foundation
import Combine

/// 搜索页的搜索状态（搜索词与结果）常驻内存：
/// 从搜索页进入猫源详情/选集等页面后再返回，直接恢复上次的搜索结果，不再重新搜索。
@MainActor
final class RexSearchStore: ObservableObject {
    static let shared = RexSearchStore()

    @Published var query: String = ""
    @Published private(set) var remoteHits: [DoubanHit] = []
    @Published private(set) var catHits: [CatSourceHit] = []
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

    /// 当前正在展示（或已完成）结果对应的搜索词
    private var activeQuery: String?
    private var searchTask: Task<Void, Never>?
    /// 输入防抖：中文输入法逐字变化时不立刻清空结果/发起搜索，停顿后再搜
    private var debounceTask: Task<Void, Never>?
    private var pendingQuery: String?

    private init() {}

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
        widgetHits = []
        tmdbHits = []
        isSearching = false
        isSearchingCat = false
        isSearchingModules = false
        isSearchingTMDB = false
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

    private func start(_ q: String) {
        searchTask?.cancel()
        debounceTask?.cancel()
        debounceTask = nil
        pendingQuery = nil
        activeQuery = q
        let tmdbEnabled = RexTMDBConfig.isConfigured
        isSearching = true
        isSearchingCat = true
        isSearchingModules = true
        isSearchingTMDB = tmdbEnabled
        searchError = nil
        remoteHits = []
        catHits = []
        widgetHits = []
        tmdbHits = []
        let started = Date()
        RexLog.info(.search, "搜索 \"\(q)\" 开始")
        // 独立任务：离开搜索页（进入详情等）时不会被取消，返回时结果已经就绪
        searchTask = Task { [weak self] in
            guard let self = self, self.activeQuery == q else { return }

            let throttle = PartialThrottle()
            var doubanCount = 0
            var catCount = 0
            var moduleCount = 0
            var tmdbCount = 0

            await withTaskGroup(of: SearchEvent.self) { group in
                group.addTask {
                    let hits = await Self.fetchDouban(q)
                    return .douban(hits)
                }
                group.addTask {
                    let cats = await CatSourceService.shared.search(q)
                    return .cat(cats)
                }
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
                if tmdbEnabled {
                    group.addTask {
                        let items = await Self.fetchTMDB(q)
                        return .tmdb(items)
                    }
                }

                var doubanDone = false
                var catDone = false
                for await event in group {
                    if Task.isCancelled { group.cancelAll(); break }
                    guard self.activeQuery == q else { group.cancelAll(); break }
                    let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                    switch event {
                    case .douban(let hits):
                        doubanDone = true
                        doubanCount = hits?.count ?? 0
                        self.remoteHits = hits ?? []
                        if catDone { self.isSearching = false }
                        RexLog.info(.search, "搜索 \"\(q)\" 豆瓣: \(doubanCount) 条 · \(elapsed)ms")
                    case .cat(let cats):
                        catDone = true
                        catCount = cats.count
                        self.catHits = cats
                        self.isSearchingCat = false
                        if doubanDone { self.isSearching = false }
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
                self.searchError = "搜索失败，请检查网络后重试"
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
