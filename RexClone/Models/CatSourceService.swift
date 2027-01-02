import Foundation

struct CatSourceEpisode: Identifiable, Hashable {
    let id: String
    let name: String
    let url: String
}

struct CatSourceHit: Identifiable, Hashable {
    let id: String
    let sourceName: String
    /// 命中所属站点名：取自猫源脚本站点表 meta.name 原文（如「盘」多多）；
    /// 对不上站点表时为采集接口域名；整源搜索（JS / Node 爬虫）时为空。
    let siteName: String
    /// 站点标签：盘 / 直 / 采 / 源（源 = 整源搜索无站点表）
    let siteTag: String
    let endpoint: String
    let vodID: String
    let title: String
    let pic: String
    let year: String
    let genre: String
    let remarks: String
    let actor: String
    let director: String
    let content: String
    let playFrom: String
    let episodes: [CatSourceEpisode]

    var metaLine: String {
        [year, genre, remarks].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var episodeCount: Int { episodes.count }

    /// 该条结果来自 TVBox / CatVod JS 爬虫（播放地址需再调 play 解析）。
    var isCatVodJS: Bool { endpoint.hasPrefix("catvod:") }

    /// 该条结果来自 CatVod Node 猫源（内嵌 Node 服务，/spider/<key>/<type> 接口）。
    var isNodeSpider: Bool { endpoint.hasPrefix("nodespider:") }

    /// 搜索结果通常不带剧集，需要进详情页后再调源 detail 补全。
    var needsDetail: Bool { isCatVodJS || isNodeSpider }
}

/// 猫源搜索结果的单个来源分组：按「猫源 + 站点」聚合，站点名是猫源自带的 meta.name 原文。
/// 搜索过程中按到达顺序增量追加（不重排），全部搜完后组内排序一次。
struct CatSourceHitGroup: Identifiable, Equatable {
    let catName: String
    let siteName: String
    let tag: String
    let hits: [CatSourceHit]

    var id: String { "\(catName)|\(siteName)" }
    /// 左栏行显示名：有站点名用站点名，整源搜索用猫源名
    var displayName: String { siteName.isEmpty ? catName : siteName }
}

/// 猫源搜索（搜索页「猫源」卡片）结果聚合器：多个猫源 / 多个采集接口并发返回时统一去重、按「猫源+站点」分组、节流推送。
private final class CatSourceSearchAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private let query: String
    private let minEmitInterval: TimeInterval
    /// 界面推送时每个分组最多展示的条数（完整结果仍保留在 fullHits 里，供最终排序与详情页匹配）
    private let displayCapPerGroup: Int
    private var groupOrder: [String] = []
    private var groupMeta: [String: (cat: String, site: String, tag: String)] = [:]
    private var displayByGroup: [String: [CatSourceHit]] = [:]
    private var fullHits: [CatSourceHit] = []
    private var seen = Set<String>()
    private var lastEmit = Date.distantPast
    private var hasPending = false

    init(query: String, displayCapPerGroup: Int = 120, minEmitInterval: TimeInterval = 1.0) {
        self.query = query
        self.displayCapPerGroup = displayCapPerGroup
        self.minEmitInterval = minEmitInterval
    }

    /// 按分组追加一批结果；不排序，到节流间隔才推送分组快照（回调在锁外发出，避免持锁回调）
    func add(_ list: [CatSourceHit], emit: ([CatSourceHitGroup]) -> Void) {
        guard !list.isEmpty else { return }
        lock.lock()
        var added = 0
        for hit in list where seen.insert(hit.id).inserted {
            let key = "\(hit.sourceName)|\(hit.siteName)"
            if displayByGroup[key] == nil {
                displayByGroup[key] = []
                groupMeta[key] = (hit.sourceName, hit.siteName, hit.siteTag)
                groupOrder.append(key)
            }
            fullHits.append(hit)
            added += 1
            if (displayByGroup[key]?.count ?? 0) < displayCapPerGroup {
                displayByGroup[key]?.append(hit)
            }
        }
        guard added > 0 else {
            lock.unlock()
            return
        }
        hasPending = true
        var snapshot: [CatSourceHitGroup]?
        if Date().timeIntervalSince(lastEmit) >= minEmitInterval {
            lastEmit = Date()
            hasPending = false
            snapshot = Self.groups(order: groupOrder, meta: groupMeta, byGroup: displayByGroup)
        }
        lock.unlock()
        if let snapshot { emit(snapshot) }
    }

    /// 搜索结束：对每个分组内按「精确匹配 > 集数多 > 标题」排序一次，推送最终分组，返回排序后的完整结果
    func finish(emit: ([CatSourceHitGroup]) -> Void) -> [CatSourceHit] {
        lock.lock()
        let sortedAll = Self.sorted(fullHits, query: query)
        var sortedByGroup: [String: [CatSourceHit]] = [:]
        for hit in sortedAll {
            let key = "\(hit.sourceName)|\(hit.siteName)"
            if (sortedByGroup[key]?.count ?? 0) < displayCapPerGroup {
                sortedByGroup[key, default: []].append(hit)
            }
        }
        let groups = Self.groups(order: groupOrder, meta: groupMeta, byGroup: sortedByGroup)
        hasPending = false
        lastEmit = Date()
        lock.unlock()
        emit(groups)
        return sortedAll
    }

    private static func groups(order: [String], meta: [String: (cat: String, site: String, tag: String)], byGroup: [String: [CatSourceHit]]) -> [CatSourceHitGroup] {
        order.compactMap { key in
            guard let list = byGroup[key], !list.isEmpty, let m = meta[key] else { return nil }
            return CatSourceHitGroup(catName: m.cat, siteName: m.site, tag: m.tag, hits: list)
        }
    }

    static func sorted(_ unique: [CatSourceHit], query: String) -> [CatSourceHit] {
        let lower = query.lowercased()
        return unique.sorted { a, b in
            let ae = a.title.lowercased() == lower
            let be = b.title.lowercased() == lower
            if ae != be { return ae }
            if a.episodeCount != b.episodeCount { return a.episodeCount > b.episodeCount }
            return a.title < b.title
        }
    }
}

/// 搜索总时限标记：线程安全，标记是否因为超时被取消
private final class CatSearchTimeoutFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    func set() {
        lock.lock()
        flag = true
        lock.unlock()
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return flag
    }
}

/// 一次性回调闸门：确保带超时的等待只恢复一次 continuation
private final class CatOnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func fire(_ action: () -> Void) {
        lock.lock()
        if done {
            lock.unlock()
            return
        }
        done = true
        lock.unlock()
        action()
    }
}

/// 猫源（CatPaw bundle）里内嵌的是 MacCMS 采集接口。
/// 这里从猫源 JS 里提取 provide/vod 接口，直接按 MacCMS JSON 协议搜索和取播放地址。
final class CatSourceService {
    static let shared = CatSourceService()

    private var endpointCache: [String: [String]] = [:]
    private var jsSourceCache: [String: String] = [:]
    /// 正在下载中的猫源脚本：同一地址只下载一次，网盘与采集同时请求时共享结果
    private var jsDownloads: [String: Task<String?, Never>] = [:]
    private var bundleCache: [String: CatSourceBundle] = [:]
    /// 轻量解析得到的站源列表（详情页网盘 / 直播用，不触发完整配置中心解析）
    private var liteSitesCache: [String: [CatSourceSite]] = [:]
    /// Node 猫源（CatVod Node 源）启动后从 /config 读到的站点列表，按脚本地址缓存
    private var nodeSitesCache: [String: [CatSourceSite]] = [:]
    private var searchCache: [String: (hits: [CatSourceHit], at: Date)] = [:]
    private let lock = NSLock()
    private let searchCacheTTL: TimeInterval = 180
    private var changeObserver: NSObjectProtocol?
    /// 采集接口列表落盘：像路遥这种 14MB 的大脚本，重启后不该再重新下载 + 正则提取才能搜索
    private let endpointsStorageKey = "rex.cat.endpoints.v1"
    private var persistedEndpoints: [String: [String]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: endpointsStorageKey),
           let saved = try? JSONDecoder().decode([String: [String]].self, from: data) {
            persistedEndpoints = saved
            endpointCache = saved
        }
        changeObserver = NotificationCenter.default.addObserver(
            forName: RexResourceStore.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.clearSearchCache()
        }
    }

    /// 资源库增删或开关变化后清空搜索缓存，保证搜索与资源库实时联动
    func clearSearchCache() {
        lock.lock()
        searchCache.removeAll()
        nodeSitesCache.removeAll()
        lock.unlock()
    }

    private static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    // MARK: - 地址解析

    static func splitCredentials(_ raw: String) -> (url: URL, authHeader: String?)? {
        guard var comps = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let user = comps.user ?? ""
        let pass = comps.password ?? ""
        comps.user = nil
        comps.password = nil
        guard let url = comps.url else { return nil }
        var header: String? = nil
        if !user.isEmpty || !pass.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            header = "Basic \(token)"
        }
        return (url, header)
    }

    static func jsURLString(from raw: String) -> String? {
        guard let (base, _) = splitCredentials(raw) else { return nil }
        let s = base.absoluteString
        return s.hasSuffix(".md5") ? String(s.dropLast(4)) : s
    }

    private static func fetch(_ url: URL, auth: String?, timeout: TimeInterval = 25, deadline: Date? = nil, gated: Bool = true) async throws -> Data {
        // 全局并发上限只限制批量采集接口探测；猫源脚本下载不走这个闸门，避免冷启动时被探测请求排队拖住
        if gated {
            guard await CatPlayAsyncGate.catMacCMS.acquire() else { throw CancellationError() }
        }
        defer { if gated { CatPlayAsyncGate.catMacCMS.release() } }
        guard !Task.isCancelled else { throw CancellationError() }
        // 排队拿到名额后已过截止时间就直接放弃，避免超时后仍继续发请求
        if let deadline, Date() >= deadline { throw URLError(.timedOut) }
        var request = URLRequest(url: url)
        var effectiveTimeout = timeout
        if let deadline {
            let left = deadline.timeIntervalSinceNow
            guard left > 0.15 else { throw URLError(.timedOut) }
            effectiveTimeout = min(effectiveTimeout, left)
        }
        request.timeoutInterval = effectiveTimeout
        request.setValue(ua, forHTTPHeaderField: "User-Agent")
        if let auth = auth {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        let started = Date()
        let target = (url.host ?? "") + url.path
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if (200..<300).contains(http.statusCode) {
                RexLog.debug(.cat, "GET \(target) -> \(http.statusCode) \(elapsed)ms \(data.count)B")
                return data
            }
            RexLog.warn(.cat, "GET \(target) -> HTTP \(http.statusCode) \(elapsed)ms")
            throw URLError(.badServerResponse)
        } catch {
            if (error as? URLError)?.code != .badServerResponse && !Task.isCancelled {
                RexLog.warn(.cat, "请求失败 \(target): \(error.localizedDescription)")
            }
            throw error
        }
    }

    // MARK: - 从 bundle 提取 MacCMS 接口

    static func macCMSBase(from raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.lowercased().hasPrefix("http") else { return nil }
        guard s.contains("provide/vod") || s.contains("/api.php/app") else { return nil }
        return s
    }

    static func extractMacCMSURLs(from raw: String) -> [String] {
        let text = raw.replacingOccurrences(of: "\\/", with: "/")
        guard let regex = try? NSRegularExpression(pattern: "https?://[A-Za-z0-9._~:/?#\\[\\]@!$&'()*+,;=%-]+") else { return [] }
        let ns = text as NSString
        var out: [String] = []
        var seen = Set<String>()
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var u = ns.substring(with: m.range)
            while let last = u.last, ".,;:'\"`)]}>".contains(last) { u.removeLast() }
            guard u.contains("provide/vod") || u.contains("/api.php/app") else { continue }
            guard !u.contains("example.com") else { continue }
            if seen.insert(u).inserted { out.append(u) }
        }
        return Array(out.prefix(24))
    }

    func endpoints(for resource: RexResource, deadline: Date? = nil) async -> [String] {
        if let direct = Self.macCMSBase(from: resource.address) {
            return [direct]
        }
        guard let jsString = Self.jsURLString(from: resource.address) else { return [] }
        lock.lock()
        if let cached = endpointCache[jsString] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let text = await jsSource(forRaw: resource.address, deadline: deadline) else { return [] }
        let found = Self.extractMacCMSURLs(from: text)
        lock.lock()
        endpointCache[jsString] = found
        if !found.isEmpty {
            persistedEndpoints[jsString] = found
            persistEndpointsLocked()
        }
        lock.unlock()
        return found
    }

    /// 后台预热：提前下载猫源脚本、提取并落盘采集接口。
    /// 路遥源 index.js 有 14MB，首次搜索若临时下载会挤占整轮搜索时限，预热后搜索直接读缓存。
    @discardableResult
    func prepareSearchEndpoints(for resource: RexResource) async -> [String] {
        if let direct = Self.macCMSBase(from: resource.address) {
            return [direct]
        }
        guard let jsString = Self.jsURLString(from: resource.address) else { return [] }
        guard let text = await jsSource(forRaw: resource.address) else {
            lock.lock()
            let cached = endpointCache[jsString] ?? []
            lock.unlock()
            return cached
        }
        let found = Self.extractMacCMSURLs(from: text)
        lock.lock()
        if found.isEmpty {
            let cached = endpointCache[jsString] ?? []
            lock.unlock()
            return cached
        }
        endpointCache[jsString] = found
        persistedEndpoints[jsString] = found
        persistEndpointsLocked()
        lock.unlock()
        return found
    }

    private func persistEndpointsLocked() {
        if let data = try? JSONEncoder().encode(persistedEndpoints) {
            UserDefaults.standard.set(data, forKey: endpointsStorageKey)
        }
    }

    // MARK: - 猫源内容解析（站源 / 网盘登录 / 设置 / 直播站点）

    func bundle(for resource: RexResource) async -> CatSourceBundle? {
        await bundle(forRaw: resource.address)
    }

    func bundle(forRaw raw: String) async -> CatSourceBundle? {
        guard let jsString = Self.jsURLString(from: raw) else { return nil }
        lock.lock()
        if let cached = bundleCache[jsString] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let text = await jsSource(forRaw: raw) else { return nil }
        let started = Date()
        let parsed = await Task.detached(priority: .userInitiated) {
            CatSourceBundle.parse(js: text)
        }.value
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        let host = URL(string: jsString)?.host ?? "猫源"
        RexLog.info(.cat, "猫源解析 \(host): \(parsed.sites.count) 站源 · \(parsed.liveSites.count) 直播 · \(parsed.panEntries.count) 网盘登录 (\(elapsed)ms)")
        lock.lock()
        bundleCache[jsString] = parsed
        lock.unlock()
        return parsed
    }

    /// 轻量解析：详情页网盘 / 直播只需要站源列表和脚本原文，不解析配置中心。
    /// 完整解析会把几 MB 的脚本整份解码并跑多轮正则（实测 5～25 秒、内存峰值高），
    /// 详情页走这里只需百毫秒级，避免多个猫源同时解析把手机拖卡甚至被系统杀掉。
    func liteBundle(for resource: RexResource) async -> (sites: [CatSourceSite], script: String)? {
        guard let jsString = Self.jsURLString(from: resource.address) else { return nil }
        lock.lock()
        if let full = bundleCache[jsString] {
            lock.unlock()
            return (full.sites, full.sourceScript)
        }
        if let cached = liteSitesCache[jsString] {
            lock.unlock()
            guard let text = await jsSource(forRaw: resource.address) else { return nil }
            return (cached, text)
        }
        lock.unlock()
        guard let text = await jsSource(forRaw: resource.address) else { return nil }
        let started = Date()
        let parsed = await Task.detached(priority: .userInitiated) {
            CatSourceBundle.parseSites(js: text)
        }.value
        if parsed.isEmpty {
            // 没有字面量 meta 站点表的源（少见）回退完整解析，保证站点列表正确
            guard let full = await bundle(for: resource) else { return nil }
            return (full.sites, full.sourceScript)
        }
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        RexLog.info(.cat, "猫源站点轻量解析 \(URL(string: jsString)?.host ?? "猫源"): \(parsed.count) 站源 (\(elapsed)ms)")
        lock.lock()
        liteSitesCache[jsString] = parsed
        lock.unlock()
        return (parsed, text)
    }

    // MARK: - Node 猫源（CatVod Node 源：/spider/<key>/<type>/search|detail|play）

    /// 是否是自带 Node 服务的猫源（导出 start()、监听本地端口并暴露 /spider 接口）。
    /// 这类源的脚本依赖 require('http'/'https') 与 module.exports，只能由内嵌 Node 运行，
    /// 不能走 JavaScriptCore 的 CatVod 执行路径。
    static func looksLikeNodeSpider(_ text: String) -> Bool {
        guard text.contains("module.exports"), text.contains("/spider/") else { return false }
        if text.contains("function start") { return true }
        if text.contains("catServerFactory") { return true }
        return text.contains(".listen(")
    }

    private static func nodeEndpoint(address: String, key: String, type: Int) -> String {
        "nodespider:\(address)|\(key)|\(type)"
    }

    private static func parseNodeEndpoint(_ endpoint: String) -> (address: String, key: String, type: Int)? {
        guard endpoint.hasPrefix("nodespider:") else { return nil }
        let body = String(endpoint.dropFirst("nodespider:".count))
        let parts = body.components(separatedBy: "|")
        guard parts.count >= 3, let type = Int(parts[parts.count - 1]) else { return nil }
        let key = parts[parts.count - 2]
        let address = parts.dropLast(2).joined(separator: "|")
        guard !address.isEmpty, !key.isEmpty else { return nil }
        return (address, key, type)
    }

    /// 启动（或复用）Node 猫源服务；不是 Node 猫源时快速返回 nil，不会启动节点
    private func nodeContext(address: String) async -> (port: Int, script: String)? {
        guard let text = await jsSource(forRaw: address), Self.looksLikeNodeSpider(text) else { return nil }
        let sourceKey = CatSourceConfigStore.key(forAddress: address)
        do {
            let port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: sourceKey, script: text)
            return (port, text)
        } catch {
            RexLog.warn(.cat, "Node 猫源启动失败 \(URL(string: address)?.host ?? "猫源")：\(error.localizedDescription)")
            return nil
        }
    }

    /// 读取 Node 猫源 /config 暴露的站点列表（video.sites），并缓存
    func nodeSpiderSites(for resource: RexResource) async -> [CatSourceSite] {
        guard let jsString = Self.jsURLString(from: resource.address) else { return [] }
        lock.lock()
        if let cached = nodeSitesCache[jsString] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let ctx = await nodeContext(address: resource.address) else { return [] }
        guard let url = URL(string: "http://127.0.0.1:\(ctx.port)/config"),
              let data = try? await Self.fetch(url, auth: nil, timeout: 4, deadline: nil, gated: false),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            RexLog.debug(.cat, "Node 猫源未提供 /config：\(resource.name)")
            return []
        }
        let sites = await Task.detached(priority: .utility) { Self.parseNodeSites(json) }.value
        guard !sites.isEmpty else { return [] }
        lock.lock()
        nodeSitesCache[jsString] = sites
        lock.unlock()
        RexLog.info(.cat, "Node 猫源站点 \(resource.name)：\(sites.map { "\($0.name)（\($0.id)）" }.joined(separator: "、"))")
        return sites
    }

    static func parseNodeSites(_ json: [String: Any]) -> [CatSourceSite] {
        var raw: [[String: Any]] = []
        if let video = json["video"] as? [String: Any], let list = video["sites"] as? [[String: Any]] {
            raw.append(contentsOf: list)
        }
        if let list = json["sites"] as? [[String: Any]] {
            raw.append(contentsOf: list)
        }
        var out: [CatSourceSite] = []
        var seen = Set<String>()
        for item in raw {
            let key = nodeString(item["key"]) ?? nodeString(item["id"]) ?? ""
            let name = nodeString(item["name"]) ?? key
            guard !key.isEmpty else { continue }
            if let s = item["searchable"] as? NSNumber, s.intValue == 0 { continue }
            var type = (item["type"] as? NSNumber)?.intValue ?? 3
            if let api = item["api"] as? String {
                // api 形如 /spider/<key>/<type>，可据此校正 key / 站点类型
                let segs = api.components(separatedBy: "/").filter { !$0.isEmpty }
                if let idx = segs.firstIndex(of: "spider"), segs.count > idx + 2, let t = Int(segs[idx + 2]) {
                    type = t
                }
            }
            if type <= 0 { type = 3 }
            guard seen.insert("\(key)|\(type)").inserted else { continue }
            out.append(CatSourceSite(
                id: key,
                name: name,
                type: type,
                category: CatSourceBundle.classify(name: name, key: key),
                api: (item["api"] as? String) ?? ""
            ))
        }
        return out
    }

    private static func nodeString(_ value: Any?) -> String? {
        if let s = value as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    /// Node 猫源搜索：识别到 Node 猫源后返回 true（即使本次超时/无结果也不再回落到 CatVod JS）
    private func searchNodeSpider(
        resource: RexResource,
        query: String,
        accumulator: CatSourceSearchAccumulator,
        emit: @escaping ([CatSourceHitGroup]) -> Void,
        deadline: Date
    ) async -> Bool {
        guard let text = await jsSource(forRaw: resource.address, deadline: deadline),
              Self.looksLikeNodeSpider(text) else { return false }
        let task = Task { () -> Bool in
            await self.runNodeSpiderSearch(
                resource: resource, query: query,
                accumulator: accumulator, emit: emit, deadline: deadline
            )
            return true
        }
        _ = await awaitResultBeforeDeadline(deadline, task)
        return true
    }

    /// 截止时间前等待结果；到点先返回 nil 不拖住整轮搜索（任务继续在后台跑完并落缓存）
    private func awaitResultBeforeDeadline<T: Sendable>(_ deadline: Date, _ task: Task<T, Never>) async -> T? {
        let left = deadline.timeIntervalSinceNow
        guard left > 0.1 else { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
            let gate = CatOnceGate()
            Task.detached(priority: .utility) {
                let value = await task.value
                gate.fire { continuation.resume(returning: value) }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + left) {
                gate.fire { continuation.resume(returning: nil) }
            }
        }
    }

    private func runNodeSpiderSearch(
        resource: RexResource,
        query: String,
        accumulator: CatSourceSearchAccumulator,
        emit: @escaping ([CatSourceHitGroup]) -> Void,
        deadline: Date
    ) async {
        let sites = await nodeSpiderSites(for: resource)
        guard !sites.isEmpty, let ctx = await nodeContext(address: resource.address) else { return }
        let left = deadline.timeIntervalSinceNow
        guard left > 0.3 else { return }
        // 单次请求超时不超过整轮搜索剩余时间
        let timeout = min(12, left - 0.15)
        let port = ctx.port
        let address = resource.address
        let sourceName = resource.name
        let started = Date()
        var total = 0
        await withTaskGroup(of: [CatSourceHit].self) { group in
            for site in sites.prefix(4) {
                let rawKey = CatSourceResourceService.rawKey(site.id)
                guard !rawKey.isEmpty else { continue }
                let type = max(site.type, 0)
                group.addTask {
                    let base = "http://127.0.0.1:\(port)/spider/\(rawKey)/\(type)"
                    let endpoint = Self.nodeEndpoint(address: address, key: rawKey, type: type)
                    let res = await CatSourceResourceService.postJSONRaw(
                        "\(base)/search",
                        body: ["wd": query, "key": query, "page": 1],
                        timeout: timeout
                    )
                    guard (200..<300).contains(res.status), let json = res.json,
                          let list = CatSourceResourceService.listItems(from: json), !list.isEmpty else {
                        if let msg = res.message, !msg.isEmpty {
                            RexLog.warn(.cat, "Node 猫源搜索失败 \(sourceName) \(rawKey)：\(msg)")
                        }
                        return []
                    }
                    return list.prefix(120).compactMap { self.makeHit($0, sourceName: sourceName, siteTag: "源", endpoint: endpoint) }
                }
            }
            for await hits in group where !hits.isEmpty {
                total += hits.count
                accumulator.add(hits, emit: emit)
            }
        }
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        RexLog.info(.cat, "猫源搜索 \"\(query)\" [\(sourceName)]: \(total) 条 · Node 源（\(sites.count) 站）· \(ms)ms")
    }

    private func resolveNodePlay(hit: CatSourceHit, flag: String, id: String) async -> String? {
        guard let target = Self.parseNodeEndpoint(hit.endpoint),
              let ctx = await nodeContext(address: target.address) else { return nil }
        let base = "http://127.0.0.1:\(ctx.port)/spider/\(target.key)/\(target.type)"
        let res = await CatSourceResourceService.postJSONRaw(
            "\(base)/play",
            body: ["flag": flag, "id": id],
            timeout: 25
        )
        guard (200..<300).contains(res.status), let json = res.json else {
            let msg = (res.message ?? "HTTP \(res.status)").trimmingCharacters(in: .whitespacesAndNewlines)
            RexLog.warn(.cat, "Node 猫源播放解析失败 \(hit.sourceName)：\(msg)")
            return nil
        }
        if let url = Self.extractNodePlayURL(json) {
            return url
        }
        let msg = (json["msg"] as? String) ?? (json["message"] as? String) ?? "响应缺少播放地址"
        RexLog.warn(.cat, "Node 猫源播放解析失败 \(hit.sourceName)：\(msg)")
        return nil
    }

    private static func extractNodePlayURL(_ json: [String: Any]) -> String? {
        for key in ["url", "playUrl", "data"] {
            if let s = json[key] as? String, s.lowercased().hasPrefix("http") { return s }
            if let dict = json[key] as? [String: Any],
               let s = dict["url"] as? String, s.lowercased().hasPrefix("http") { return s }
        }
        return nil
    }

    // MARK: - TVBox / CatVod JS 猫源

    /// 网页版猫源 bundle（唐三 / 豆儿）里也有 UI 用的 `function search`，不能只凭单个函数名判定为 TVBox 爬虫。
    /// 真正的爬虫会同时导出多个入口（home / category / detail / play / search 等）。
    static func looksLikeCatVodJS(_ text: String) -> Bool {
        let pattern = "(?:function\\s+(home|homeVod|category|detail|play|search)\\b)|(?:(home|homeVod|category|detail|play|search)\\s*[:=]\\s*(?:async\\s*)?function)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var names = Set<String>()
        for m in matches {
            for i in 1...2 where m.range(at: i).location != NSNotFound {
                names.insert(ns.substring(with: m.range(at: i)))
            }
        }
        return names.count >= 2
    }

    private func jsSource(forRaw raw: String, deadline: Date? = nil) async -> String? {
        guard let jsString = Self.jsURLString(from: raw) else { return nil }
        lock.lock()
        if let cached = jsSourceCache[jsString] {
            lock.unlock()
            return cached
        }
        // 同一地址已有下载任务时直接等待它：详情页网盘与采集会同时请求同一猫源脚本，
        // 合并后可避免重复下载整包 index.js，也不会两份下载互相抢带宽拖慢网盘首条结果。
        if let running = jsDownloads[jsString] {
            lock.unlock()
            return await Self.awaitSourceValue(running, before: deadline)
        }
        let task = Task.detached(priority: .userInitiated) { [weak self] () -> String? in
            defer {
                if let self {
                    self.lock.lock()
                    self.jsDownloads.removeValue(forKey: jsString)
                    self.lock.unlock()
                }
            }
            guard let self,
                  let (_, auth) = Self.splitCredentials(raw),
                  let jsURL = URL(string: jsString),
                  let data = try? await Self.fetch(jsURL, auth: auth, timeout: 20, deadline: nil, gated: false) else { return nil }
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            self.lock.lock()
            self.jsSourceCache[jsString] = text
            self.lock.unlock()
            return text
        }
        jsDownloads[jsString] = task
        lock.unlock()
        return await Self.awaitSourceValue(task, before: deadline)
    }

    /// 在搜索截止时间前等待脚本下载：超时先返回 nil，后台下载继续并在完成后缓存，
    /// 不会让一个十几 MB 的大源把整轮搜索拖过时限。
    private static func awaitSourceValue(_ task: Task<String?, Never>, before deadline: Date?) async -> String? {
        guard let deadline else { return await task.value }
        let left = deadline.timeIntervalSinceNow
        guard left > 0.2 else { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let gate = CatOnceGate()
            Task.detached(priority: .utility) {
                let value = await task.value
                gate.fire { continuation.resume(returning: value) }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + left) {
                gate.fire { continuation.resume(returning: nil) }
            }
        }
    }

    private func jsSource(for resource: RexResource) async -> String? {
        await jsSource(forRaw: resource.address)
    }

    static func parseList(_ json: String) -> [[String: Any]]? {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let arr = obj as? [[String: Any]] { return arr }
        if let dict = obj as? [String: Any] {
            if let arr = dict["list"] as? [[String: Any]] { return arr }
            if let d = dict["data"] as? [String: Any] {
                if let arr = d["list"] as? [[String: Any]] { return arr }
                return [d]
            }
            return [dict]
        }
        return nil
    }

    private func catvodList(src: String, action: String, args: [Any], timeout: TimeInterval = 15) async -> [[String: Any]]? {
        guard let json = try? await RexModuleEngine.shared.catvod(source: src, action: action, args: args, timeout: timeout) else { return nil }
        return Self.parseList(json)
    }

    /// 详情页补充：搜索结果里没有剧集时，调用爬虫 detail(vodID) 或 MacCMS ac=detail 补全。
    func loadDetail(hit: CatSourceHit) async -> CatSourceHit? {
        guard !hit.vodID.isEmpty else { return nil }
        if hit.endpoint.hasPrefix("nodespider:") {
            guard let target = Self.parseNodeEndpoint(hit.endpoint),
                  let ctx = await nodeContext(address: target.address) else { return nil }
            let base = "http://127.0.0.1:\(ctx.port)/spider/\(target.key)/\(target.type)"
            let res = await CatSourceResourceService.postJSONRaw("\(base)/detail", body: ["id": hit.vodID], timeout: 25)
            guard (200..<300).contains(res.status), let json = res.json,
                  let list = CatSourceResourceService.listItems(from: json),
                  let dict = list.first(where: { (($0["vod_id"] as? String) ?? ($0["id"] as? String) ?? "") == hit.vodID }) ?? list.first else {
                if let msg = res.message, !msg.isEmpty {
                    RexLog.warn(.cat, "Node 猫源详情失败 \(hit.sourceName)：\(msg)")
                }
                return nil
            }
            return makeHit(dict, sourceName: hit.sourceName, endpoint: hit.endpoint, fallback: hit)
        }
        if hit.endpoint.hasPrefix("catvod:") {
            let raw = String(hit.endpoint.dropFirst("catvod:".count))
            guard let src = await jsSource(forRaw: raw) else { return nil }
            guard let list = await catvodList(src: src, action: "detail", args: [hit.vodID]),
                  let dict = list.first(where: { (($0["vod_id"] as? String) ?? ($0["id"] as? String) ?? "") == hit.vodID }) ?? list.first else {
                return nil
            }
            return makeHit(dict, sourceName: hit.sourceName, endpoint: hit.endpoint, fallback: hit)
        }
        guard hit.endpoint.lowercased().hasPrefix("http") else { return nil }
        guard let list = await fetchDetail(endpoint: hit.endpoint, vodID: hit.vodID),
              let dict = list.first(where: { (($0["vod_id"] as? String) ?? ($0["id"] as? String) ?? "") == hit.vodID }) ?? list.first else {
            return nil
        }
        return makeHit(dict, sourceName: hit.sourceName, endpoint: hit.endpoint, fallback: hit)
    }

    /// MacCMS 详情接口：ac=detail&ids=<vod_id>，用于列表结果没带 vod_play_url 的情况
    private func fetchDetail(endpoint: String, vodID: String) async -> [[String: Any]]? {
        var comps = URLComponents(string: endpoint)
        var items = (comps?.queryItems ?? []).filter { !["ac", "wd", "ids"].contains($0.name.lowercased()) }
        items.append(URLQueryItem(name: "ac", value: "detail"))
        items.append(URLQueryItem(name: "ids", value: vodID))
        comps?.queryItems = items
        guard let url = comps?.url, let data = try? await Self.fetch(url, auth: nil, timeout: 12) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["list"] as? [[String: Any]]
    }

    /// 播放：JS 猫源返回的剧集 url 形如 `catvod|<flag>|<id>`，需调爬虫 play(flag, id) 解析成可播地址。
    func resolvePlay(hit: CatSourceHit, episode: CatSourceEpisode) async -> String? {
        let url = episode.url
        if url.hasPrefix("catvod|") {
            let parts = url.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 3 else { return nil }
            let flag = parts[1]
            let vid = parts[2]
            if hit.endpoint.hasPrefix("nodespider:") {
                return await resolveNodePlay(hit: hit, flag: flag, id: vid)
            }
            let raw = String(hit.endpoint.dropFirst("catvod:".count))
            guard let src = await jsSource(forRaw: raw) else { return nil }
            guard let json = try? await RexModuleEngine.shared.catvod(source: src, action: "play", args: [flag, vid], timeout: 15) else { return nil }
            return Self.parsePlayResult(json)
        }
        return url.lowercased().hasPrefix("http") ? url : nil
    }

    static func parsePlayResult(_ json: String) -> String? {
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("http") {
            return trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        guard let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let s = obj as? String {
            return s.lowercased().hasPrefix("http") ? s : nil
        }
        if let dict = obj as? [String: Any] {
            for key in ["url", "playUrl", "data"] {
                if let s = dict[key] as? String, s.lowercased().hasPrefix("http") { return s }
            }
        }
        return nil
    }

    // MARK: - 搜索 / 详情

    func search(_ query: String, onUpdate: (([CatSourceHitGroup]) -> Void)? = nil, onSourceState: ((String, Bool) -> Void)? = nil) async -> [CatSourceHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        lock.lock()
        if let cached = searchCache[q], Date().timeIntervalSince(cached.at) < searchCacheTTL {
            lock.unlock()
            return cached.hits
        }
        lock.unlock()
        let started = Date()
        // 与资源库「猫源」分组开关、单项开关完全联动：
        // 新增任意猫源无需单独适配，只要资源库里可见就自动参与搜索
        let cats: [RexResource] = await MainActor.run {
            RexResourceStore.shared.searchableCatSources
        }
        guard !cats.isEmpty else { return [] }
        let accumulator = CatSourceSearchAccumulator(query: q)
        let emit: ([CatSourceHitGroup]) -> Void = { snapshot in onUpdate?(snapshot) }
        // 每个猫源并发搜索、每个采集接口返回即推；进程内按来源分组增量追加，不每次重排；
        // 整次搜索设 15 秒总时限（单请求超时不超过剩余时间），到点用现有结果定稿并组内排序一次，
        // 避免搜索页长时间停在「猫源仍在搜索」且列表反复刷新。
        // 大猫源（如路遥 14MB）的脚本下载与接口提取已交给启动预热，搜索时通常直接命中缓存。
        let totalTimeout: TimeInterval = 15
        let deadline = started.addingTimeInterval(totalTimeout)
        await withTaskGroup(of: Void.self) { group in
            for resource in cats {
                if Task.isCancelled || Date() >= deadline { break }
                group.addTask {
                    await self.searchOneSource(resource: resource, query: q, accumulator: accumulator, emit: emit, onState: onSourceState, deadline: deadline)
                }
            }
        }
        let sorted = accumulator.finish(emit: emit)
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        let timedOut = Date() >= deadline
        RexLog.info(.cat, "猫源搜索 \"\(q)\": \(sorted.count) 条 · \(cats.count) 个猫源并发 · \(elapsed)ms\(timedOut ? "（到达总时限，已定稿）" : "")")
        // 超时定稿的结果不完整，不缓存，下一次搜索重新拉
        if !Task.isCancelled && !timedOut {
            lock.lock()
            searchCache[q] = (sorted, Date())
            lock.unlock()
        }
        return sorted
    }

    /// 端点与站点名的对应关系：站点名取自猫源脚本站点表 meta.name 原文（「盘」多多这类），
    /// 用 meta.api 与接口的 host 对号；对不上站点表的接口用接口域名，标签为「采」。
    struct EndpointSiteInfo {
        let endpoint: String
        let siteName: String
        let tag: String
    }

    /// 站点标签只依据猫源自带的站点名原文判断，不自行造前缀。
    static func siteTag(forName name: String) -> String {
        if name.contains("「盘」") { return "盘" }
        if name.contains("「直」") { return "直" }
        return "采"
    }

    private static func normalizedEndpoint(_ raw: String) -> String {
        var s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://"] where s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    /// 把采集接口对回站点名：先精确匹配 meta.api，再按 host 匹配；都没有就显示接口域名。
    func endpointSiteInfos(for resource: RexResource, deadline: Date? = nil) async -> [EndpointSiteInfo] {
        let eps = await endpoints(for: resource, deadline: deadline)
        guard !eps.isEmpty else { return [] }
        var byAPI: [String: CatSourceSite] = [:]
        var byHost: [String: CatSourceSite] = [:]
        if let lite = await liteBundle(for: resource) {
            for site in lite.sites where !site.api.isEmpty {
                byAPI[Self.normalizedEndpoint(site.api)] = site
                if let host = URL(string: site.api)?.host?.lowercased(), !host.isEmpty {
                    byHost[host] = site
                }
            }
        }
        return eps.map { ep in
            let norm = Self.normalizedEndpoint(ep)
            let host = URL(string: ep)?.host?.lowercased() ?? ""
            if let site = byAPI[norm] ?? (host.isEmpty ? nil : byHost[host]) {
                return EndpointSiteInfo(endpoint: ep, siteName: site.name, tag: Self.siteTag(forName: site.name))
            }
            return EndpointSiteInfo(endpoint: ep, siteName: host.isEmpty ? "采集接口" : host, tag: "采")
        }
    }

    /// 单个猫源的搜索：MacCMS 采集接口优先（每个接口返回即回调），否则兜底 TVBox / CatVod JS 爬虫。
    private func searchOneSource(
        resource: RexResource,
        query q: String,
        accumulator: CatSourceSearchAccumulator,
        emit: @escaping ([CatSourceHitGroup]) -> Void,
        onState: ((String, Bool) -> Void)? = nil,
        deadline: Date
    ) async {
        if Task.isCancelled || Date() >= deadline { return }
        onState?(resource.name, true)
        defer { onState?(resource.name, false) }
        let sourceStarted = Date()
        // 优先走通用的 MacCMS 采集接口并发探测：
        // 唐三 / 豆儿 / 彩豆 / 路遥及任意同类 CatPaw bundle 都从这里命中
        let siteInfos = await endpointSiteInfos(for: resource, deadline: deadline)
        if Task.isCancelled || Date() >= deadline { return }
        if !siteInfos.isEmpty {
            var sourceCount = 0
            _ = await fetchListsConcurrently(endpoints: siteInfos.map(\.endpoint), query: q, deadline: deadline) { endpoint, list in
                sourceCount += list.count
                let info = siteInfos.first { $0.endpoint == endpoint }
                let hits = list.map {
                    self.makeHit($0, sourceName: resource.name, siteName: info?.siteName ?? "", siteTag: info?.tag ?? "采", endpoint: endpoint)
                }
                accumulator.add(hits, emit: emit)
            }
            let ms = Int(Date().timeIntervalSince(sourceStarted) * 1000)
            RexLog.info(.cat, "猫源搜索 \"\(q)\" [\(resource.name)]: \(sourceCount) 条 · \(siteInfos.count) 个采集接口 · \(ms)ms")
            return
        }
        // 自带 Node 服务的猫源（CatVod Node 源，如 youtube.js）：脚本依赖 http / require，
        // 只能交给内嵌 Node 启动后走 /spider/<key>/<type>/search 搜索，不能落到 JavaScriptCore。
        if Task.isCancelled || Date() >= deadline { return }
        if await searchNodeSpider(resource: resource, query: q, accumulator: accumulator, emit: emit, deadline: deadline) {
            return
        }
        // 没有内嵌 MacCMS 接口时，兜底尝试 TVBox / CatVod JS 爬虫。
        // JS 执行必须按总时限剩余时间收紧：之前用默认 45 秒，一个慢脚本就能把整轮搜索拖过 12 秒上限。
        if Self.macCMSBase(from: resource.address) == nil,
           let text = await jsSource(forRaw: resource.address, deadline: deadline),
           Self.looksLikeCatVodJS(text) {
            let left = deadline.timeIntervalSinceNow
            guard left > 0.2 else { return }
            if let list = await catvodList(src: text, action: "search", args: [q], timeout: min(8, left)),
               !list.isEmpty {
                let endpoint = "catvod:" + resource.address
                let hits = list.map { self.makeHit($0, sourceName: resource.name, siteTag: "源", endpoint: endpoint) }
                accumulator.add(hits, emit: emit)
                let ms = Int(Date().timeIntervalSince(sourceStarted) * 1000)
                RexLog.info(.cat, "猫源搜索 \"\(q)\" [\(resource.name)]: \(list.count) 条 · CatVod JS · \(ms)ms")
                return
            }
        }
        let ms = Int(Date().timeIntervalSince(sourceStarted) * 1000)
        RexLog.warn(.cat, "猫源搜索 \"\(q)\" [\(resource.name)]: 未提取到可用采集接口 (\(ms)ms)")
    }

    func hits(forTitle title: String, onUpdate: (([CatSourceHit]) -> Void)? = nil) async -> [CatSourceHit] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let all = await search(q) { groups in
            guard let onUpdate else { return }
            let flat = groups.flatMap { $0.hits }
            onUpdate(Self.filterHits(flat, forTitle: q))
        }
        return Self.filterHits(all, forTitle: q)
    }

    /// 把搜索结果收敛到与片名对得上的条目：精确 > 包含 > 归一化包含 > 公共前缀兜底
    static func filterHits(_ all: [CatSourceHit], forTitle title: String) -> [CatSourceHit] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !all.isEmpty else { return [] }
        let lower = q.lowercased()
        let norm = RexTitleMatcher.normalize(q)
        let exact = all.filter { $0.title.lowercased() == lower }
        if !exact.isEmpty { return exact }
        let contains = all.filter { $0.title.lowercased().contains(lower) || lower.contains($0.title.lowercased()) }
        if !contains.isEmpty { return contains }
        // 归一化后互相包含：处理空格 / 标点差异，以及「斗破苍穹年番」↔「斗破苍穹」这类带后缀的标题
        let loose = all.filter { hit in
            let n = RexTitleMatcher.normalize(hit.title)
            guard !n.isEmpty, !norm.isEmpty else { return false }
            return n.contains(norm) || norm.contains(n)
        }
        if !loose.isEmpty { return loose }
        // 最后按公共前缀长度兜底，避免标题尾部带「年番 / 4K / 国语」等修饰时完全匹配不到
        let scored: [(CatSourceHit, Int)] = all.compactMap { hit in
            let n = RexTitleMatcher.normalize(hit.title)
            let common = Self.commonPrefixLength(n, norm)
            guard common >= 2 else { return nil }
            return (hit, common)
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(3).map { $0.0 }
    }

    private static func commonPrefixLength(_ a: String, _ b: String) -> Int {
        var count = 0
        for (x, y) in zip(a, b) {
            if x != y { break }
            count += 1
        }
        return count
    }

    /// 并发探测同一猫源的多个采集接口，任一接口返回即回调（不等慢接口），任一接口超时不影响其他接口
    private func fetchListsConcurrently(
        endpoints: [String],
        query: String,
        deadline: Date,
        onResult: ((String, [[String: Any]]) -> Void)? = nil
    ) async -> [(String, [[String: Any]])] {
        let results: [(String, [[String: Any]])] = await withTaskGroup(of: (String, [[String: Any]])?.self) { group in
            for endpoint in endpoints {
                if Task.isCancelled || Date() >= deadline { break }
                group.addTask {
                    let left = deadline.timeIntervalSinceNow
                    guard left > 0.15 else { return nil }
                    let timeout = min(8, left)
                    guard let list = await self.fetchList(endpoint: endpoint, query: query, timeout: timeout, deadline: deadline), !list.isEmpty else {
                        return nil
                    }
                    return (endpoint, list)
                }
            }
            var results: [(String, [[String: Any]])] = []
            for await item in group {
                if let item {
                    results.append(item)
                    onResult?(item.0, item.1)
                }
                if Task.isCancelled || Date() >= deadline {
                    group.cancelAll()
                    break
                }
            }
            return results
        }
        return results
    }

    private func fetchList(endpoint: String, query: String, timeout: TimeInterval = 12, deadline: Date? = nil) async -> [[String: Any]]? {
        var comps = URLComponents(string: endpoint)
        var items = comps?.queryItems ?? []
        items.append(contentsOf: [
            URLQueryItem(name: "ac", value: "videolist"),
            URLQueryItem(name: "wd", value: query)
        ])
        comps?.queryItems = items
        guard let url = comps?.url, let data = try? await Self.fetch(url, auth: nil, timeout: timeout, deadline: deadline) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            RexLog.warn(.cat, "MacCMS 响应非 JSON: \(comps?.host ?? endpoint)")
            return nil
        }
        guard let list = json["list"] as? [[String: Any]] else { return nil }
        return list
    }

    private func makeHit(_ dict: [String: Any], sourceName: String, siteName: String = "", siteTag: String = "采", endpoint: String, fallback: CatSourceHit? = nil) -> CatSourceHit {
        func str(_ keys: String...) -> String {
            for key in keys {
                if let v = dict[key] as? String {
                    let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                } else if let v = dict[key] as? NSNumber {
                    return v.stringValue
                }
            }
            return ""
        }
        let rawID = str("vod_id", "id")
        let vodID = rawID.isEmpty ? (fallback?.vodID ?? "") : rawID
        let rawTitle = str("vod_name", "name")
        let title = rawTitle.isEmpty ? (fallback?.title ?? "") : rawTitle
        let rawPic = str("vod_pic", "pic")
        let pic = rawPic.isEmpty ? (fallback?.pic ?? "") : rawPic
        let rawYear = str("vod_year", "year")
        let year = rawYear.isEmpty ? (fallback?.year ?? "") : rawYear
        let rawGenre = str("vod_class", "vod_type", "type")
        let genre = rawGenre.isEmpty ? (fallback?.genre ?? "") : rawGenre
        let rawRemarks = str("vod_remarks", "remarks", "note")
        let remarks = rawRemarks.isEmpty ? (fallback?.remarks ?? "") : rawRemarks
        let rawActor = str("vod_actor", "actor")
        let actor = rawActor.isEmpty ? (fallback?.actor ?? "") : rawActor
        let rawDirector = str("vod_director", "director")
        let director = rawDirector.isEmpty ? (fallback?.director ?? "") : rawDirector
        let rawContent = str("vod_content", "content", "desc")
        let content = rawContent.isEmpty ? (fallback?.content ?? "") : Self.cleanHTML(rawContent)
        let playURL = str("vod_play_url", "play_url")
        let playFrom = str("vod_play_from", "play_from")
        let allowNonHTTP = endpoint.hasPrefix("catvod:") || endpoint.hasPrefix("nodespider:")
        let groups = Self.parsePlayGroups(playURL: playURL, playFrom: playFrom, vodID: vodID, allowNonHTTP: allowNonHTTP)
        let best = groups.max(by: { Self.rank($0.episodes) < Self.rank($1.episodes) })
        let episodes = best?.episodes ?? (fallback?.episodes ?? [])
        let resolvedFrom = best?.name ?? (playFrom.isEmpty ? (fallback?.playFrom ?? "") : playFrom)
        return CatSourceHit(
            id: "\(sourceName)|\(endpoint)|\(vodID)|\(title)",
            sourceName: sourceName,
            siteName: siteName.isEmpty ? (fallback?.siteName ?? "") : siteName,
            siteTag: siteTag == "采" ? (fallback?.siteTag ?? "采") : siteTag,
            endpoint: endpoint,
            vodID: vodID,
            title: title,
            pic: pic,
            year: year,
            genre: genre,
            remarks: remarks,
            actor: actor,
            director: director,
            content: content,
            playFrom: resolvedFrom,
            episodes: episodes
        )
    }

    private static func rank(_ eps: [CatSourceEpisode]) -> Int {
        let m3u8 = eps.filter { $0.url.lowercased().contains(".m3u8") }.count
        return m3u8 * 100000 + eps.count
    }

    static func parsePlayGroups(playURL: String, playFrom: String, vodID: String, allowNonHTTP: Bool = false) -> [(name: String, episodes: [CatSourceEpisode])] {
        let froms = playFrom.components(separatedBy: "$$$")
        let urlGroups = playURL.components(separatedBy: "$$$")
        var groups: [(name: String, episodes: [CatSourceEpisode])] = []
        for (gi, group) in urlGroups.enumerated() {
            let fromName = froms.indices.contains(gi) ? froms[gi] : "线路\(gi + 1)"
            var eps: [CatSourceEpisode] = []
            for (ei, raw) in group.components(separatedBy: "#").enumerated() {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { continue }
                let parts = line.components(separatedBy: "$")
                let name: String
                let url: String
                if parts.count >= 2 {
                    name = parts.dropLast().joined(separator: "$").trimmingCharacters(in: .whitespaces)
                    url = parts.last!.trimmingCharacters(in: .whitespaces)
                } else {
                    name = "第\(ei + 1)集"
                    url = line
                }
                let epName = name.isEmpty ? "第\(ei + 1)集" : name
                if url.lowercased().hasPrefix("http") {
                    eps.append(CatSourceEpisode(id: "\(vodID)-\(gi)-\(ei)", name: epName, url: url))
                } else if allowNonHTTP && !url.isEmpty {
                    eps.append(CatSourceEpisode(id: "\(vodID)-\(gi)-\(ei)", name: epName, url: "catvod|\(fromName)|\(url)"))
                }
            }
            if !eps.isEmpty { groups.append((name: fromName, episodes: eps)) }
        }
        return groups
    }

    static func cleanHTML(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: "<br/>", with: "\n")
        s = s.replacingOccurrences(of: "<br />", with: "\n")
        s = s.replacingOccurrences(of: "<br>", with: "\n")
        s = s.replacingOccurrences(of: "</p>", with: "\n")
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
        s = s.replacingOccurrences(of: "&quot;", with: "\"")
        s = s.replacingOccurrences(of: "&#39;", with: "'")
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        s = s.replacingOccurrences(of: "&lt;", with: "<")
        s = s.replacingOccurrences(of: "&gt;", with: ">")
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>") {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        s = s.replacingOccurrences(of: "\u{3000}", with: "")
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }
}
