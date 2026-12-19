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
    @Published private(set) var isSearching = false
    @Published private(set) var isSearchingModules = false
    @Published private(set) var searchError: String?

    /// 当前正在展示（或已完成）结果对应的搜索词
    private var activeQuery: String?
    private var searchTask: Task<Void, Never>?

    private init() {}

    /// 搜索词变化时调用：同一个词且已有结果/正在搜索时不重复请求。
    func searchIfNeeded(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            reset()
            return
        }
        if activeQuery == q { return }
        start(q)
    }

    /// 搜索失败后的手动重试
    func retry(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        start(q)
    }

    private func reset() {
        searchTask?.cancel()
        searchTask = nil
        activeQuery = nil
        remoteHits = []
        catHits = []
        widgetHits = []
        isSearching = false
        isSearchingModules = false
        searchError = nil
    }

    private func start(_ q: String) {
        searchTask?.cancel()
        activeQuery = q
        isSearching = true
        isSearchingModules = false
        searchError = nil
        remoteHits = []
        catHits = []
        widgetHits = []
        let started = Date()
        RexLog.info(.search, "搜索 \"\(q)\" 开始")
        // 独立任务：离开搜索页（进入详情等）时不会被取消，返回时结果已经就绪
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            async let doubanTask = Self.fetchDouban(q)
            async let catTask = CatSourceService.shared.search(q)
            let (douban, cats) = await (doubanTask, catTask)
            if Task.isCancelled { return }
            guard let self = self, self.activeQuery == q else { return }
            self.remoteHits = douban ?? []
            self.catHits = cats
            self.isSearching = false
            let firstMs = Int(Date().timeIntervalSince(started) * 1000)
            RexLog.info(.search, "搜索 \"\(q)\" 首批: 豆瓣 \(douban?.count ?? 0) · 猫源 \(cats.count) · \(firstMs)ms")

            self.isSearchingModules = true
            // 模块并行搜索，每完成一个模块就把累计结果刷到界面，不必等最慢的模块
            let modules = await RexSubscriptionStore.shared.search(q) { partial in
                Task { @MainActor [weak self] in
                    guard let self = self, self.activeQuery == q, !Task.isCancelled else { return }
                    self.widgetHits = partial
                }
            }
            if Task.isCancelled { return }
            guard let self = self, self.activeQuery == q else { return }
            self.widgetHits = modules
            self.isSearchingModules = false
            let totalMs = Int(Date().timeIntervalSince(started) * 1000)
            RexLog.info(.search, "搜索 \"\(q)\" 完成: 模块 \(modules.count) · 总计 \(totalMs)ms")
            if douban == nil && cats.isEmpty && modules.isEmpty {
                self.searchError = "搜索失败，请检查网络后重试"
            } else {
                self.searchError = nil
            }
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
