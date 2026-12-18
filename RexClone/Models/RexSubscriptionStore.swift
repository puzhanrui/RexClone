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

    private var sourceCache: [String: String] = [:]

    private let keySubscriptions = "rex.subscriptions.v1"
    private let keyDisabled = "rex.subscriptions.disabled.v1"
    private let keyParams = "rex.module.params.v1"
    private let keyGlobalParams = "rex.module.globalparams.v1"
    private let keyMetadata = "rex.module.metadata.v1"

    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    enum StoreError: LocalizedError {
        case badURL
        case http(Int)
        case invalidSubscription
        case emptySource

        var errorDescription: String? {
            switch self {
            case .badURL: return "订阅地址无效"
            case .http(let code): return "订阅源返回 HTTP \(code)"
            case .invalidSubscription: return "订阅内容格式不正确"
            case .emptySource: return "模块脚本为空"
            }
        }
    }

    init() {
        load()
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
    func addSubscription(_ raw: String) async throws -> RexSubscription {
        let url = Self.normalizeURL(raw)
        guard let u = URL(string: url) else { throw StoreError.badURL }
        let sub = try await fetchSubscription(url: url, requestURL: u)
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
        var sub = try JSONDecoder().decode(RexSubscription.self, from: data)
        sub.url = url
        sub.updatedAt = Date()
        if sub.name.isEmpty { sub.name = requestURL.host ?? url }
        guard !sub.widgets.isEmpty else { throw StoreError.invalidSubscription }
        return sub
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

    func search(_ keyword: String, timeout: TimeInterval = 12) async -> [RexWidgetSearchHit] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var hits: [RexWidgetSearchHit] = []
        // 模块搜索要逐个跑 JS 并访问各自站点，可能很慢：设总时限 + 单模块超时，
        // 并响应 Task 取消，避免切换搜索词时旧任务把整个搜索拖住。
        let deadline = Date().addingTimeInterval(20)
        let enabled = allWidgets.filter { isEnabled($0.widget) }
        RexLog.info(.module, "模块搜索 \"\(trimmed)\": \(enabled.count) 个启用模块")
        for pair in enabled {
            if Task.isCancelled { break }
            if deadline.timeIntervalSinceNow < 1.5 {
                RexLog.warn(.module, "模块搜索达到总时限，提前结束")
                break
            }
            let widget = pair.widget
            let started = Date()
            do {
                let meta = try await metadata(for: widget)
                if Task.isCancelled || deadline.timeIntervalSinceNow < 1.5 { break }
                let src = try await source(for: widget)
                if Task.isCancelled || deadline.timeIntervalSinceNow < 1.5 { break }
                let fnName = meta.search?.functionName ?? "search"
                var params = paramDictionary(for: meta.search?.params ?? [], widget: widget, meta: meta)
                params["keyword"] = trimmed
                params["wd"] = trimmed
                let stepTimeout = min(timeout, max(2, deadline.timeIntervalSinceNow))
                let items = try await RexModuleEngine.shared.runItems(source: src, functionName: fnName, params: params, timeout: stepTimeout)
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                RexLog.debug(.module, "\(widget.title): \(items.count) 条 (\(elapsed)ms)")
                for item in items.prefix(20) {
                    hits.append(RexWidgetSearchHit(id: widget.url + "|" + item.id, widgetURL: widget.url, widgetTitle: widget.title, item: item))
                }
            } catch {
                if Task.isCancelled { break }
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                RexLog.warn(.module, "\(widget.title) 搜索失败 (\(elapsed)ms): \(error.localizedDescription)")
                continue
            }
        }
        RexLog.info(.module, "模块搜索 \"\(trimmed)\" 完成: \(hits.count) 条")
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
        if let data = defaults.data(forKey: keySubscriptions),
           let saved = try? JSONDecoder().decode([RexSubscription].self, from: data) {
            subscriptions = saved
        }
        if let saved = defaults.stringArray(forKey: keyDisabled) {
            disabledWidgetIDs = Set(saved)
        }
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
