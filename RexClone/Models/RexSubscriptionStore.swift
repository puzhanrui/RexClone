import Foundation
import SwiftUI

@MainActor
final class RexSubscriptionStore: ObservableObject {
    static let shared = RexSubscriptionStore()
    static let defaultSubscriptionURL = "https://fwd.uou.qzz.io/widgets.rex"

    @Published private(set) var subscriptions: [RexSubscription] = []
    @Published private(set) var disabledWidgetIDs: Set<String> = []
    @Published private(set) var paramOverrides: [String: [String: String]] = [:]
    @Published private(set) var globalParamOverrides: [String: [String: String]] = [:]
    @Published private(set) var metadataCache: [String: RexWidgetMetadata] = [:]
    /// 用户在「模块排序」里保存的模块顺序（存 widget.url）
    @Published private(set) var widgetOrder: [String] = []

    private var sourceCache: [String: String] = [:]
    /// 搜索结果短时缓存与同词并发合并：搜索页、详情页用同一个词时不再重复跑模块
    private var searchCache: [String: (hits: [RexWidgetSearchHit], at: Date)] = [:]
    private var activeSearches: [String: (id: UUID, task: Task<[RexWidgetSearchHit], Never>)] = [:]
    private let searchCacheTTL: TimeInterval = 180

    private let keySubscriptionsBase = "rex.subscriptions.v1"
    private let keyDisabledBase = "rex.subscriptions.disabled.v1"
    private let keyParamsBase = "rex.module.params.v1"
    private let keyGlobalParamsBase = "rex.module.globalparams.v1"
    private let keyMetadataBase = "rex.module.metadata.v1"
    private let keyWidgetOrderBase = "rex.module.order.v1"
    private var envObserver: NSObjectProtocol?

    // 模块订阅 / 参数 / 排序同样按观影环境隔离
    private var keySubscriptions: String { RexEnvironmentScope.key(keySubscriptionsBase) }
    private var keyDisabled: String { RexEnvironmentScope.key(keyDisabledBase) }
    private var keyParams: String { RexEnvironmentScope.key(keyParamsBase) }
    private var keyGlobalParams: String { RexEnvironmentScope.key(keyGlobalParamsBase) }
    private var keyMetadata: String { RexEnvironmentScope.key(keyMetadataBase) }
    private var keyWidgetOrder: String { RexEnvironmentScope.key(keyWidgetOrderBase) }

    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    enum StoreError: LocalizedError {
        case badURL
        case http(Int)
        case invalidSubscription
        case unsupportedEncryption
        case emptySource

        var errorDescription: String? {
            switch self {
            case .badURL: return "订阅地址无效"
            case .http(let code): return "订阅源返回 HTTP \(code)"
            case .invalidSubscription: return "订阅内容格式不正确"
            case .unsupportedEncryption: return "该模块已加密，暂不支持"
            case .emptySource: return "模块脚本为空"
            }
        }
    }

    init() {
        load()
        envObserver = NotificationCenter.default.addObserver(
            forName: RexEnvironmentScope.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.load()
            }
        }
        // 资源库分组 / 单项开关或资源增删变化时清空搜索缓存，保证搜索与资源库联动
        NotificationCenter.default.addObserver(
            forName: RexResourceStore.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.clearSearchCache()
            }
        }
    }

    func clearSearchCache() {
        searchCache.removeAll()
    }

    // MARK: - 查询

    var allWidgets: [(subscription: RexSubscription, widget: RexSubscriptionWidget)] {
        subscriptions.flatMap { sub in sub.widgets.map { (sub, $0) } }
    }

    func subscription(forURL url: String) -> RexSubscription? {
        subscriptions.first { $0.url == url }
    }

    func widget(forURL url: String) -> RexSubscriptionWidget? {
        allWidgets.first { $0.widget.url == url }?.widget
    }

    func isEnabled(_ widget: RexSubscriptionWidget) -> Bool {
        !disabledWidgetIDs.contains(widget.url)
    }

    /// 按用户保存的顺序排列模块，未记录的新模块保持原有顺序追加在后面。
    func orderedWidgets(_ widgets: [RexSubscriptionWidget]) -> [RexSubscriptionWidget] {
        guard !widgetOrder.isEmpty else { return widgets }
        let rank = Dictionary(uniqueKeysWithValues: widgetOrder.enumerated().map { ($1, $0) })
        let index = Dictionary(uniqueKeysWithValues: widgets.enumerated().map { ($1.url, $0) })
        return widgets.sorted { a, b in
            let ra = rank[a.url] ?? (widgetOrder.count + (index[a.url] ?? 0))
            let rb = rank[b.url] ?? (widgetOrder.count + (index[b.url] ?? 0))
            return ra < rb
        }
    }

    func saveWidgetOrder(_ urls: [String]) {
        widgetOrder = urls
        UserDefaults.standard.set(urls, forKey: keyWidgetOrder)
        RexLog.info(.module, "保存模块排序：\(urls.count) 个模块")
    }

    func toggle(_ widget: RexSubscriptionWidget) {
        if disabledWidgetIDs.contains(widget.url) {
            disabledWidgetIDs.remove(widget.url)
        } else {
            disabledWidgetIDs.insert(widget.url)
        }
        persistState()
    }

    func removeWidget(_ widget: RexSubscriptionWidget, from subscription: RexSubscription) {
        guard let idx = subscriptions.firstIndex(where: { $0.url == subscription.url }) else { return }
        subscriptions[idx].widgets.removeAll { $0.url == widget.url }
        if subscriptions[idx].widgets.isEmpty {
            subscriptions.remove(at: idx)
        }
        disabledWidgetIDs.remove(widget.url)
        paramOverrides.removeValue(forKey: widget.url)
        globalParamOverrides.removeValue(forKey: widget.url)
        metadataCache.removeValue(forKey: widget.url)
        sourceCache.removeValue(forKey: widget.url)
        try? FileManager.default.removeItem(at: sourceCacheFileURL(widget.url))
        persistState()
    }

    // MARK: - 订阅管理

    static func normalizeURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return s }
        if !s.contains("://") { s = "https://" + s }
        return s
    }

    @discardableResult
    func addSubscription(_ raw: String, name: String? = nil) async throws -> RexSubscription {
        let url = Self.normalizeURL(raw)
        guard let u = URL(string: url) else { throw StoreError.badURL }
        var sub = try await fetchSubscription(url: url, requestURL: u)
        let customName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !customName.isEmpty { sub.name = customName }
        if let idx = subscriptions.firstIndex(where: { $0.url == url }) {
            subscriptions[idx] = sub
        } else {
            subscriptions.append(sub)
        }
        persistState()
        return sub
    }

    @discardableResult
    func refresh(_ sub: RexSubscription) async throws -> RexSubscription {
        guard let u = URL(string: sub.url) else { throw StoreError.badURL }
        let fresh = try await fetchSubscription(url: sub.url, requestURL: u)
        if let idx = subscriptions.firstIndex(where: { $0.url == sub.url }) {
            subscriptions[idx] = fresh
        }
        invalidateMetadata(forSubscription: sub.url)
        persistState()
        return fresh
    }

    func remove(_ sub: RexSubscription) {
        subscriptions.removeAll { $0.url == sub.url }
        for widget in sub.widgets {
            disabledWidgetIDs.remove(widget.url)
            paramOverrides.removeValue(forKey: widget.url)
            globalParamOverrides.removeValue(forKey: widget.url)
            metadataCache.removeValue(forKey: widget.url)
            sourceCache.removeValue(forKey: widget.url)
            try? FileManager.default.removeItem(at: sourceCacheFileURL(widget.url))
        }
        persistState()
    }

    private func fetchSubscription(url: String, requestURL: URL) async throws -> RexSubscription {
        var req = URLRequest(url: requestURL, timeoutInterval: 25)
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw StoreError.http(http.statusCode)
        }

        // 1. 正常订阅 JSON
        if var sub = try? JSONDecoder().decode(RexSubscription.self, from: data),
           !sub.widgets.isEmpty {
            sub.url = url
            sub.updatedAt = Date()
            if sub.name.isEmpty { sub.name = requestURL.host ?? url }
            return sub
        }

        // 2. 单个明文模块脚本：兼容直接粘贴 /raw 模块地址
        let text = String(decoding: data, as: UTF8.self)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("REXENC") || trimmed.hasPrefix("FWENC") {
            throw StoreError.unsupportedEncryption
        }
        guard text.contains("WidgetMetadata") else {
            throw StoreError.invalidSubscription
        }

        let info = Self.parseRawModuleHeader(text)
        let title = info.title ?? requestURL.host ?? "模块"
        return RexSubscription(
            url: url,
            name: title,
            summary: "单模块订阅",
            icon: info.icon ?? "",
            widgets: [
                RexSubscriptionWidget(
                    id: url,
                    title: title,
                    summary: info.summary ?? "",
                    icon: info.icon ?? "",
                    url: url
                )
            ]
        )
    }

    /// 从 /raw 明文模块脚本开头的 WidgetMetadata 对象里读取标题 / 简介 / 图标
    private static func parseRawModuleHeader(_ text: String) -> (title: String?, summary: String?, icon: String?) {
        guard let range = text.range(of: "WidgetMetadata") else { return (nil, nil, nil) }
        let head = String(text[range.lowerBound...].prefix(4000))
        return (
            firstString(in: head, key: "title"),
            firstString(in: head, key: "description"),
            firstString(in: head, key: "iconurl") ?? firstString(in: head, key: "icon")
        )
    }

    private static func firstString(in text: String, key: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: key)
        let pattern = "\\b\(escaped)\\s*:\\s*(['\"])([^'\"\\n]+)\\1"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 3 else { return nil }
        let value = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    // MARK: - 元数据与脚本

    func metadata(for widget: RexSubscriptionWidget) async throws -> RexWidgetMetadata {
        if let cached = metadataCache[widget.url] { return cached }
        let src = try await source(for: widget)
        let meta = try await RexModuleEngine.shared.metadata(source: src)
        metadataCache[widget.url] = meta
        persistMetadata()
        return meta
    }

    func refreshMetadata(for widget: RexSubscriptionWidget) async throws -> RexWidgetMetadata {
        metadataCache.removeValue(forKey: widget.url)
        sourceCache.removeValue(forKey: widget.url)
        try? FileManager.default.removeItem(at: sourceCacheFileURL(widget.url))
        return try await metadata(for: widget)
    }

    func invalidateMetadata(forSubscription url: String) {
        guard let sub = subscription(forURL: url) else { return }
        for widget in sub.widgets {
            metadataCache.removeValue(forKey: widget.url)
            sourceCache.removeValue(forKey: widget.url)
            try? FileManager.default.removeItem(at: sourceCacheFileURL(widget.url))
        }
        persistMetadata()
    }

    func source(for widget: RexSubscriptionWidget) async throws -> String {
        if let cached = sourceCache[widget.url] { return cached }
        let fileURL = sourceCacheFileURL(widget.url)
        if let text = try? String(contentsOf: fileURL, encoding: .utf8), !text.isEmpty {
            sourceCache[widget.url] = text
            return text
        }
        guard let u = URL(string: widget.url) else { throw StoreError.badURL }
        var req = URLRequest(url: u, timeoutInterval: 30)
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw StoreError.http(http.statusCode)
        }
        let text = String(decoding: data, as: UTF8.self)
        guard !text.isEmpty else { throw StoreError.emptySource }
        sourceCache[widget.url] = text
        let dir = sourceCacheDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
        return text
    }

    // MARK: - 参数

    func paramValue(_ param: RexWidgetParam, widget: RexSubscriptionWidget) -> String {
        if let v = paramOverrides[widget.url]?[param.name] { return v }
        if !param.value.isEmpty { return param.value }
        if let first = param.enumOptions.first?.value { return first }
        if let first = param.values.first { return first }
        return ""
    }

    func setParam(_ name: String, value: String, widget: RexSubscriptionWidget) {
        var dict = paramOverrides[widget.url] ?? [:]
        dict[name] = value
        paramOverrides[widget.url] = dict
        persistState()
    }

    func globalParamValue(_ param: RexWidgetParam, widget: RexSubscriptionWidget) -> String {
        if let v = globalParamOverrides[widget.url]?[param.name] { return v }
        if !param.value.isEmpty { return param.value }
        if let first = param.enumOptions.first?.value { return first }
        if let first = param.values.first { return first }
        return ""
    }

    func setGlobalParam(_ name: String, value: String, widget: RexSubscriptionWidget) {
        var dict = globalParamOverrides[widget.url] ?? [:]
        dict[name] = value
        globalParamOverrides[widget.url] = dict
        persistState()
    }

    func paramDictionary(for params: [RexWidgetParam], widget: RexSubscriptionWidget, meta: RexWidgetMetadata? = nil) -> [String: String] {
        var out: [String: String] = [:]
        for param in meta?.globalParams ?? [] {
            out[param.name] = globalParamValue(param, widget: widget)
        }
        for param in params {
            out[param.name] = paramValue(param, widget: widget)
        }
        return out
    }

    // MARK: - 搜索

    private struct ModuleSearchOutcome: @unchecked Sendable {
        let widget: RexSubscriptionWidget
        let items: [RexWidgetItem]
        let error: String?
        let cancelled: Bool
        let elapsedMs: Int
    }

    /// 影视/网盘类模块优先执行，AV/短剧类靠后；同一优先级保持订阅顺序。
    private func searchPriority(_ widget: RexSubscriptionWidget) -> Int {
        let title = widget.title
        if title.contains("影视") { return 0 }
        if title.contains("网盘") || title.contains("搜索") { return 1 }
        if title.contains("短剧") { return 3 }
        return 2
    }

    private func searchOne(
        _ widget: RexSubscriptionWidget,
        keyword: String,
        timeout: TimeInterval,
        deadline: Date
    ) async -> ModuleSearchOutcome {
        let started = Date()
        func elapsed() -> Int { Int(Date().timeIntervalSince(started) * 1000) }
        do {
            if Task.isCancelled { throw CancellationError() }
            if deadline.timeIntervalSinceNow < 0.5 { throw RexModuleEngine.EngineError.timeout }
            let meta = try await metadata(for: widget)
            if Task.isCancelled { throw CancellationError() }
            let src = try await source(for: widget)
            if Task.isCancelled { throw CancellationError() }
            let fnName = meta.search?.functionName ?? "search"
            var params = paramDictionary(for: meta.search?.params ?? [], widget: widget, meta: meta)
            params["keyword"] = keyword
            params["wd"] = keyword
            let stepTimeout = max(1.5, min(timeout, deadline.timeIntervalSinceNow))
            let items = try await RexModuleEngine.shared.runItems(
                source: src, functionName: fnName, params: params, timeout: stepTimeout
            )
            return ModuleSearchOutcome(widget: widget, items: items, error: nil, cancelled: false, elapsedMs: elapsed())
        } catch {
            if error is CancellationError || Task.isCancelled {
                return ModuleSearchOutcome(widget: widget, items: [], error: nil, cancelled: true, elapsedMs: elapsed())
            }
            return ModuleSearchOutcome(widget: widget, items: [], error: error.localizedDescription, cancelled: false, elapsedMs: elapsed())
        }
    }

    /// 并行搜索全部启用模块：慢模块（站点超时）只占自己的 worker，不再拖住整轮搜索；
    /// 每完成一个模块就通过 onUpdate 把当前累计结果推给界面。
    func search(
        _ keyword: String,
        timeout: TimeInterval = 8,
        totalLimit: TimeInterval = 14,
        onUpdate: (([RexWidgetSearchHit]) -> Void)? = nil
    ) async -> [RexWidgetSearchHit] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if let cached = searchCache[trimmed], Date().timeIntervalSince(cached.at) < searchCacheTTL {
            onUpdate?(cached.hits)
            return cached.hits
        }
        if let running = activeSearches[trimmed] {
            return await running.task.value
        }
        let token = UUID()
        let task = Task { [weak self] () async -> [RexWidgetSearchHit] in
            guard let self = self else { return [] }
            let result = await self.performSearch(trimmed, timeout: timeout, totalLimit: totalLimit, onUpdate: onUpdate)
            if !Task.isCancelled {
                self.searchCache[trimmed] = (result, Date())
            }
            if self.activeSearches[trimmed]?.id == token {
                self.activeSearches.removeValue(forKey: trimmed)
            }
            return result
        }
        activeSearches[trimmed] = (token, task)
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func performSearch(
        _ trimmed: String,
        timeout: TimeInterval,
        totalLimit: TimeInterval,
        onUpdate: (([RexWidgetSearchHit]) -> Void)?
    ) async -> [RexWidgetSearchHit] {
        let started = Date()
        let deadline = started.addingTimeInterval(totalLimit)
        // 与资源库「模块」分组开关、单项开关完全联动：
        // 资源库里关闭的模块（整组或单个）不参与搜索
        let resourceStore = RexResourceStore.shared
        let enabled = allWidgets.filter {
            isEnabled($0.widget) && resourceStore.isModuleVisible($0.widget.url)
        }
        let ordered = enabled.enumerated().sorted { a, b in
            let pa = searchPriority(a.element.widget)
            let pb = searchPriority(b.element.widget)
            if pa != pb { return pa < pb }
            return a.offset < b.offset
        }.map { $0.element.widget }
        let concurrency = RexModuleEngine.maxConcurrentWorkers
        RexLog.info(.module, "模块搜索 \"\(trimmed)\": \(ordered.count) 个启用模块 · 并发 \(concurrency) · 单模块 \(Int(timeout))s")

        var hits: [RexWidgetSearchHit] = []
        var okCount = 0
        var failCount = 0
        var cancelCount = 0
        var failedTitles: [String] = []

        await withTaskGroup(of: ModuleSearchOutcome.self) { group in
            var nextIndex = 0
            let initial = min(concurrency, ordered.count)
            while nextIndex < initial {
                let widget = ordered[nextIndex]
                nextIndex += 1
                group.addTask { await self.searchOne(widget, keyword: trimmed, timeout: timeout, deadline: deadline) }
            }
            while let outcome = await group.next() {
                if outcome.cancelled {
                    cancelCount += 1
                } else if let err = outcome.error {
                    failCount += 1
                    if failedTitles.count < 10 { failedTitles.append("\(outcome.widget.title)(\(err.prefix(30)))") }
                    RexLog.warn(.module, "\(outcome.widget.title) 搜索失败 (\(outcome.elapsedMs)ms): \(err)")
                } else {
                    okCount += 1
                    RexLog.debug(.module, "\(outcome.widget.title): \(outcome.items.count) 条 (\(outcome.elapsedMs)ms)")
                    if !outcome.items.isEmpty {
                        for item in outcome.items.prefix(20) {
                            hits.append(RexWidgetSearchHit(
                                id: outcome.widget.url + "|" + item.id,
                                widgetURL: outcome.widget.url,
                                widgetTitle: outcome.widget.title,
                                item: item
                            ))
                        }
                        onUpdate?(hits)
                    }
                }
                if Task.isCancelled { break }
                if nextIndex < ordered.count {
                    if Date() < deadline {
                        let widget = ordered[nextIndex]
                        nextIndex += 1
                        group.addTask { await self.searchOne(widget, keyword: trimmed, timeout: timeout, deadline: deadline) }
                    }
                }
            }
            if Task.isCancelled || Date() >= deadline {
                group.cancelAll()
            }
        }

        let totalMs = Int(Date().timeIntervalSince(started) * 1000)
        let skipped = max(0, ordered.count - okCount - failCount - cancelCount)
        RexLog.info(.module, "模块搜索 \"\(trimmed)\" 完成: \(hits.count) 条 · 成功 \(okCount) · 失败 \(failCount) · 超时/跳过 \(skipped + cancelCount) · \(totalMs)ms")
        if !failedTitles.isEmpty {
            RexLog.info(.module, "未成功模块: \(failedTitles.joined(separator: "、"))")
        }
        return hits
    }

    // MARK: - 持久化

    private var sourceCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("RexModuleSources", isDirectory: true)
    }

    private func sourceCacheFileURL(_ url: String) -> URL {
        var hash: UInt64 = 5381
        for u in url.unicodeScalars { hash = (hash &* 33) ^ UInt64(u.value) }
        return sourceCacheDirectory.appendingPathComponent(String(hash, radix: 16) + ".js")
    }

    private func load() {
        let defaults = UserDefaults.standard
        // 切换环境时先清空，再读取当前环境自己的模块订阅配置
        subscriptions = []
        disabledWidgetIDs = []
        widgetOrder = []
        paramOverrides = [:]
        globalParamOverrides = [:]
        metadataCache = [:]
        sourceCache = [:]
        searchCache = [:]
        if let data = defaults.data(forKey: keySubscriptions),
           let saved = try? JSONDecoder().decode([RexSubscription].self, from: data) {
            subscriptions = saved
        }
        if let saved = defaults.stringArray(forKey: keyDisabled) {
            disabledWidgetIDs = Set(saved)
        }
        widgetOrder = defaults.stringArray(forKey: keyWidgetOrder) ?? []
        if let data = defaults.data(forKey: keyParams),
           let saved = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
            paramOverrides = saved
        }
        if let data = defaults.data(forKey: keyGlobalParams),
           let saved = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
            globalParamOverrides = saved
        }
        if let data = defaults.data(forKey: keyMetadata),
           let saved = try? JSONDecoder().decode([String: RexWidgetMetadata].self, from: data) {
            metadataCache = saved
        }
    }

    private func persistState() {
        searchCache.removeAll()
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(subscriptions) {
            defaults.set(data, forKey: keySubscriptions)
        }
        defaults.set(Array(disabledWidgetIDs), forKey: keyDisabled)
        if let data = try? JSONEncoder().encode(paramOverrides) {
            defaults.set(data, forKey: keyParams)
        }
        if let data = try? JSONEncoder().encode(globalParamOverrides) {
            defaults.set(data, forKey: keyGlobalParams)
        }
    }

    private func persistMetadata() {
        if let data = try? JSONEncoder().encode(metadataCache) {
            UserDefaults.standard.set(data, forKey: keyMetadata)
        }
    }
}
