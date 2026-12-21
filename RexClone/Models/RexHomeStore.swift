import Foundation
import Combine

/// 发现首页各模块的数据缓存与加载状态
@MainActor
final class RexHomeStore: ObservableObject {
    static let shared = RexHomeStore()

    @Published private(set) var results: [String: RexHomeFeedResult] = [:]
    @Published private(set) var loadingIDs: Set<String> = []
    @Published private(set) var pages: [String: Int] = [:]
    @Published private(set) var lastRefresh: Date?

    private var signature: String = ""
    private var inFlight: Set<String> = []
    private var moduleSignatures: [String: String] = [:]

    private init() {}

    func result(for id: String) -> RexHomeFeedResult {
        results[id] ?? RexHomeFeedResult()
    }

    func isLoading(_ id: String) -> Bool {
        loadingIDs.contains(id)
    }

    /// 首页配置变化（增删/排序/参数/模板）后重新加载
    func reloadAll(_ modules: [RexHomeModuleConfig], force: Bool = false) async {
        let visible = modules.filter { !$0.hidden && $0.kind != .banner && $0.kind != .continueWatching }
        // 环境也参与签名：切换环境后即使模块 id 相同也重新拉取
        let envPart = RexEnvironmentScope.currentID
        let sig = envPart + "||" + visible.map { "\($0.id)|\($0.source)|\($0.params.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ","))" }.joined(separator: ";")
        if !force && sig == signature && !results.isEmpty { return }
        signature = sig
        if force {
            results.removeAll()
            pages.removeAll()
            inFlight.removeAll()
            moduleSignatures.removeAll()
        }
        // 清掉已删除模块的缓存
        let ids = Set(visible.map { $0.id })
        results = results.filter { ids.contains($0.key) }
        pages = pages.filter { ids.contains($0.key) }
        moduleSignatures = moduleSignatures.filter { ids.contains($0.key) }
        // 模块参数变了（分类切换 / 地区切换等）就丢弃旧缓存，重新加载
        for module in visible {
            let sig = moduleSignature(module)
            if let old = moduleSignatures[module.id], old != sig {
                results.removeValue(forKey: module.id)
                pages.removeValue(forKey: module.id)
            }
            moduleSignatures[module.id] = sig
        }
        lastRefresh = Date()

        await withTaskGroup(of: Void.self) { group in
            for module in visible {
                group.addTask { [weak self] in
                    guard let self = self else { return }
                    await self.loadIfNeeded(module)
                }
            }
        }
    }

    private func moduleSignature(_ module: RexHomeModuleConfig) -> String {
        let params = module.params.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
        return "\(module.source)|\(params)"
    }

    private func loadIfNeeded(_ module: RexHomeModuleConfig) async {
        if results[module.id] != nil { return }
        if inFlight.contains(module.id) { return }
        inFlight.insert(module.id)
        loadingIDs.insert(module.id)
        let result = await RexHomeFeedService.load(module, page: 1)
        results[module.id] = result
        pages[module.id] = 1
        loadingIDs.remove(module.id)
        inFlight.remove(module.id)
    }

    func reload(_ module: RexHomeModuleConfig) async {
        results.removeValue(forKey: module.id)
        pages[module.id] = 1
        await loadIfNeeded(module)
    }

    /// 单模块换参数后重新加载（分类浏览切换分类等）
    func reloadAfterParamChange(_ module: RexHomeModuleConfig) async {
        loadingIDs.insert(module.id)
        let result = await RexHomeFeedService.load(module, page: 1)
        results[module.id] = result
        pages[module.id] = 1
        loadingIDs.remove(module.id)
    }

    func loadMore(_ module: RexHomeModuleConfig) async {
        guard module.kind == .posterRow || module.kind == .posterWall || module.kind == .categories || module.kind == .wideRow else { return }
        guard !inFlight.contains("more:\(module.id)") else { return }
        guard results[module.id]?.hasMore == true else { return }
        let next = (pages[module.id] ?? 1) + 1
        inFlight.insert("more:\(module.id)")
        let more = await RexHomeFeedService.load(module, page: next)
        if !more.items.isEmpty {
            var merged = results[module.id] ?? RexHomeFeedResult()
            let existing = Set(merged.items.map { $0.key })
            merged.items.append(contentsOf: more.items.filter { !existing.contains($0.key) })
            merged.hasMore = more.hasMore
            results[module.id] = merged
            pages[module.id] = next
        } else {
            var merged = results[module.id] ?? RexHomeFeedResult()
            merged.hasMore = false
            results[module.id] = merged
        }
        inFlight.remove("more:\(module.id)")
    }
}
