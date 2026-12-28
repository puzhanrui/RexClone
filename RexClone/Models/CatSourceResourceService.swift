import Foundation
#if canImport(Combine)
import Combine
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 播放资源清晰度分组（对应猫源影片详情里的 4K / 1080P / 其他）
enum CatSourceQuality: String, CaseIterable, Identifiable, Hashable, Codable {
    case uhd4k = "4K"
    case fhd1080 = "1080P"
    case other = "其他"

    var id: String { rawValue }
}

/// 播放资源网盘分类（对应详情页播放资源的标签：115 / 夸克 / UC / 百度 / 阿里 / 迅雷 / 移动 / 天翼 / 光鸭 / 123 / 其他）
enum CatSourcePanCategory: String, CaseIterable, Identifiable, Hashable {
    case pan115 = "115"
    case quark = "夸克"
    case uc = "UC"
    case baidu = "百度"
    case ali = "阿里"
    case xunlei = "迅雷"
    case yidong = "移动"
    case tianyi = "天翼"
    case guangya = "光鸭"
    case pan123 = "123"
    case other = "其他"

    var id: String { rawValue }

    /// 从识别出的网盘名映射到分类
    static func from(panName: String) -> CatSourcePanCategory {
        switch panName {
        case "115": return .pan115
        case "夸克": return .quark
        case "UC": return .uc
        case "百度": return .baidu
        case "阿里": return .ali
        case "迅雷": return .xunlei
        case "移动": return .yidong
        case "天翼": return .tianyi
        case "光鸭": return .guangya
        case "123": return .pan123
        default: return .other
        }
    }
}

/// 播放资源网盘标签顺序（用户可在标签栏调整顺序，持久化到 UserDefaults）
final class CatSourcePanOrderStore: ObservableObject {
    static let shared = CatSourcePanOrderStore()
    private let defaultsKey = "rex.playResource.panOrder"

    @Published var order: [CatSourcePanCategory] {
        didSet { save() }
    }

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        var list: [CatSourcePanCategory] = []
        for raw in saved {
            if let cat = CatSourcePanCategory(rawValue: raw), !list.contains(cat) {
                list.append(cat)
            }
        }
        for cat in CatSourcePanCategory.allCases where !list.contains(cat) {
            list.append(cat)
        }
        order = list
    }

    private func save() {
        UserDefaults.standard.set(order.map { $0.rawValue }, forKey: defaultsKey)
    }

    func moveUp(_ category: CatSourcePanCategory) {
        guard let index = order.firstIndex(of: category), index > 0 else { return }
        order.swapAt(index, index - 1)
    }

    func moveDown(_ category: CatSourcePanCategory) {
        guard let index = order.firstIndex(of: category), index < order.count - 1 else { return }
        order.swapAt(index, index + 1)
    }

    /// 拖拽排序：把 from 位置的资源标签移动到 to 位置
    func move(from: Int, to: Int) {
        guard order.indices.contains(from), order.indices.contains(to), from != to else { return }
        let category = order.remove(at: from)
        order.insert(category, at: to)
    }

    func reset() {
        order = CatSourcePanCategory.allCases
    }
}

/// 从猫源内置搜索站点（盘搜 / TG搜 / 迷影 / 盘迷 …）返回的一条播放资源
struct CatSourcePlayResource: Identifiable, Hashable, Codable {
    let id: String
    let sourceKey: String
    let sourceName: String
    /// 源内站点原始 key（不带 nodejs_ 前缀）
    let siteID: String
    let siteType: Int
    let siteName: String
    /// 搜索结果的来源/分组（例如 Drivemby (5) / 夸克 (5)）
    let groupName: String
    /// 识别出的网盘名称（夸克 / 百度 / 115 / 迅雷 …）
    let panName: String
    let title: String
    let shareID: String
    let pic: String
    let quality: CatSourceQuality
    let tags: [String]
    let sizeText: String
    let bitrateText: String
    let isAudio: Bool

    var groupKey: String { "\(sourceKey)|\(siteID)|\(groupName)|\(panName)" }

    /// 网盘分类（未识别出的归到「其他」）
    var panCategory: CatSourcePanCategory { CatSourcePanCategory.from(panName: panName) }

    /// 卡片主标题（对应视频里的 Dolby Vision / HDR 10 / 4K）
    var badgeTitle: String {
        let order = ["Dolby Vision", "HDR 10+", "HDR 10", "Dolby Atmos", "HDR", "REMUX", "高码率", "4K", "1080P"]
        for name in order where tags.contains(name) {
            return name
        }
        return quality.rawValue
    }

    /// 网盘 + 大小 + 码率
    var metaLine: String {
        var parts: [String] = []
        if !panName.isEmpty { parts.append(panName) }
        if !sizeText.isEmpty { parts.append(sizeText) }
        if !bitrateText.isEmpty { parts.append(bitrateText) }
        return parts.joined(separator: " · ")
    }
}

/// 同一来源 / 网盘下的一组资源（点击卡片后弹出的半屏列表）
struct CatSourceResourceGroup: Identifiable, Hashable {
    let id: String
    let sourceName: String
    let groupName: String
    let panName: String
    let quality: CatSourceQuality
    let resources: [CatSourcePlayResource]

    var videoResources: [CatSourcePlayResource] { resources.filter { !$0.isAudio } }
    var audioResources: [CatSourcePlayResource] { resources.filter { $0.isAudio } }

    var displayTitle: String {
        groupName.isEmpty ? panName : groupName
    }
}

enum CatSourcePlayTarget {
    case stream(url: String, headers: [String: String])
    case web(url: String)
}

/// 猫源分享里的一个文件 / 剧集（由源 detail 返回的 vod_play_url 解析）
struct CatSourceResourceEpisode: Identifiable, Hashable, Codable {
    let id: String
    let index: Int
    let rawName: String
    let displayName: String
    let episodeLabel: String
    let sizeText: String
    let flag: String
    let fileID: String
    let isAudio: Bool
}

/// 点击分享资源后拿到的剧集 / 文件列表
struct CatSourceEpisodeFetch {
    let episodes: [CatSourceResourceEpisode]
    let message: String?
    let fallbackWebURL: String?
}

/// 播放某一集 / 文件的结果
enum CatSourceEpisodePlayResult {
    case stream(url: String, headers: [String: String])
    case web(url: String)
    case failed(String)
}

/// 简易异步并发闸门：限制同时发往猫源服务 / 采集接口的请求数，避免多源并发时打爆源服务或抢占 CPU。
final class CatPlayAsyncGate: @unchecked Sendable {
    /// 搜索页：所有猫源的 MacCMS 采集接口共享的全局并发上限，兼顾速度与 CPU
    static let catMacCMS = CatPlayAsyncGate(limit: 32)
    /// 详情页：所有猫源发往内嵌 Node 服务的请求共享的全局并发上限（每个源自身仍限 8 个并发）
    static let catNode = CatPlayAsyncGate(limit: 64)
    /// 详情页站点搜索：所有猫源共享的全局并发上限，避免多个猫源同时把内嵌 Node 单线程压满导致界面卡顿
    static let catSiteSearch = CatPlayAsyncGate(limit: 12)
    /// 详情页目录展开：所有猫源共享的全局并发上限（目录型站点展开请求多，必须统一限流）
    static let catFolderExpand = CatPlayAsyncGate(limit: 12)

    private let lock = NSLock()
    private let limit: Int
    private var active = 0

    init(limit: Int) { self.limit = limit }

    /// 拿到名额返回 true；任务被取消时立刻返回 false（不会让取消后的请求继续发出，也不会卡住超时收尾）
    func acquire() async -> Bool {
        while true {
            if Task.isCancelled { return false }
            lock.lock()
            if active < limit {
                active += 1
                lock.unlock()
                return true
            }
            lock.unlock()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    func release() {
        lock.lock()
        active = max(0, active - 1)
        lock.unlock()
    }
}

/// 播放资源搜索结果聚合器：多个猫源并发搜索时统一去重、限额、节流回传。
/// 单个源先到的站点占不满别的源的名额（每源独立配额），总量上限随源数量增长。
private final class CatPlaySearchCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [CatSourcePlayResource] = []
    private var seen = Set<String>()
    private var perSource: [String: Int] = [:]
    private let perSourceCap: Int
    private let totalCap: Int
    private let minEmitInterval: TimeInterval
    private var lastEmit = Date.distantPast
    private var hasPending = false

    init(perSourceCap: Int, totalCap: Int, minEmitInterval: TimeInterval = 1.0) {
        self.perSourceCap = perSourceCap
        self.totalCap = totalCap
        self.minEmitInterval = minEmitInterval
    }

    /// 追加一批结果；到节流间隔才回调快照（回调在锁内串行发出，保证快照顺序不乱）
    func add(_ batch: [CatSourcePlayResource], sourceKey: String, emit: ([CatSourcePlayResource]) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        var added = 0
        for item in batch {
            let used = perSource[sourceKey] ?? 0
            guard used < perSourceCap, all.count < totalCap else { break }
            if seen.insert(item.id).inserted {
                all.append(item)
                perSource[sourceKey] = used + 1
                added += 1
            }
        }
        guard added > 0 else { return }
        hasPending = true
        if Date().timeIntervalSince(lastEmit) >= minEmitInterval {
            lastEmit = Date()
            hasPending = false
            emit(all)
        }
    }

    /// 搜索结束后把还没推送的尾部结果补发一次
    func flush(emit: ([CatSourcePlayResource]) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard hasPending else { return }
        hasPending = false
        lastEmit = Date()
        emit(all)
    }

    func snapshot() -> [CatSourcePlayResource] {
        lock.lock()
        defer { lock.unlock() }
        return all
    }
}

/// 线程安全计数器（并发搜索时累计条数，仅用于日志）
private final class PlayResourceCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0

    func add(_ n: Int) {
        lock.lock()
        total += n
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return total
    }
}

/// 通过内嵌的猫源 Node 服务调用源自己的搜索站点（`/spider/<key>/<type>/search`、`/category`、`/detail`、`/play`），
/// 复刻猫源影片详情页「播放资源」的网盘/TG 资源搜索与分组展示。
final class CatSourceResourceService {
    static let shared = CatSourceResourceService()

    private var searchCache: [String: (items: [CatSourcePlayResource], at: Date)] = [:]
    private let cacheLock = NSLock()
    private let searchCacheTTL: TimeInterval = 180
    /// 总展示上限与单源上限：多猫源共存时保证每个源都能分到名额，
    /// 不会再出现「前两个源把 360 条占满、后面新增的源一条都看不到」。
    private let maxStoredResources = 960
    private let maxPerSource = 240
    private var changeObserver: NSObjectProtocol?

    private static let searchSiteWhitelist: Set<String> = [
        "pansou", "quanpansou", "tgsou", "tgchannel", "miniyingshi", "jjsou",
        "soaihaiyin", "soaipansoo", "soaiquanpan", "soaiqupanshe",
        "pan123ziyuan", "fake115share", "sokaka"
    ]

    private init() {
        // 资源库增删或分组 / 单项开关变化后清空播放资源缓存，保证与资源库一致
        changeObserver = NotificationCenter.default.addObserver(
            forName: RexResourceStore.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.clearSearchCache()
        }
    }

    func clearSearchCache() {
        cacheLock.lock()
        searchCache.removeAll()
        cacheLock.unlock()
    }

    // MARK: - 搜索

    func search(
        title: String,
        resources: [RexResource],
        onUpdate: (([CatSourcePlayResource]) -> Void)? = nil
    ) async -> [CatSourcePlayResource] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let key = q + "#" + resources.map { $0.address }.joined(separator: "|")
        cacheLock.lock()
        if let cached = searchCache[key], Date().timeIntervalSince(cached.at) < searchCacheTTL {
            cacheLock.unlock()
            return cached.items
        }
        cacheLock.unlock()
        let started = Date()
        // 每个猫源独立配额、彼此并发搜索：一个慢源（如彩豆展开大量目录）不会再把后面的路遥堵死；
        // 总量上限随可见源数量增长，源多时也能保证每个源都有展示名额。
        let perSourceCap = maxPerSource
        let totalCap = min(max(maxStoredResources, resources.count * perSourceCap), 1440)
        let collector = CatPlaySearchCollector(perSourceCap: perSourceCap, totalCap: totalCap)
        let emit: ([CatSourcePlayResource]) -> Void = { snapshot in onUpdate?(snapshot) }
        await withTaskGroup(of: Void.self) { group in
            for resource in resources {
                if Task.isCancelled { break }
                let sourceKey = CatSourceConfigStore.key(forAddress: resource.address)
                group.addTask {
                    await self.searchSource(title: q, resource: resource) { batch in
                        collector.add(batch, sourceKey: sourceKey, emit: emit)
                    }
                }
            }
        }
        collector.flush(emit: emit)
        let stored = collector.snapshot()
        RexLog.info(.cat, "播放资源搜索 \"\(q)\": \(stored.count) 条（\(resources.count) 个猫源并发）· \(Int(Date().timeIntervalSince(started) * 1000))ms")
        if !Task.isCancelled {
            cacheLock.lock()
            searchCache[key] = (stored, Date())
            cacheLock.unlock()
        }
        return stored
    }

    private func searchSource(
        title: String,
        resource: RexResource,
        onBatch: (([CatSourcePlayResource]) -> Void)? = nil
    ) async {
        guard let lite = await CatSourceService.shared.liteBundle(for: resource) else { return }
        let sites = Self.searchSites(from: lite.sites)
        guard !sites.isEmpty, !lite.script.isEmpty else {
            RexLog.warn(.cat, "播放资源：\(resource.name) 未解析到可搜索站点")
            return
        }
        RexLog.info(.cat, "播放资源：\(resource.name) 命中 \(sites.count) 个可搜索站点")
        let sourceKey = CatSourceConfigStore.key(forAddress: resource.address)
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: sourceKey, script: lite.script)
        } catch {
            RexLog.warn(.cat, "播放资源：猫源节点不可用 \(resource.name)：\(error.localizedDescription)")
            return
        }
        let sourceName = resource.name
        let sourceStarted = Date()
        // 站点按历史命中情况排序：有产出的站点排前，长期超时 / 空结果的排后，
        // 这样时限内能覆盖真正有效的站点，不会被坏站点占满并发槽位。
        let ordered = CatSiteHealth.shared.ordered(sites, sourceKey: sourceKey)
        // 搜索阶段：并发 8 个站点，单站超时 10 秒，总时限 14 秒；
        // 目录展开放到搜索阶段之后独立进行，不再占用搜索槽位
        //（豆儿这类目录型站点多，之前一边搜一边展开会把 8 个槽位全部堵死，后面的站点根本轮不到）。
        let concurrency = 8
        let searchDeadline = Date().addingTimeInterval(14)
        let expandDeadline = Date().addingTimeInterval(22)
        let counter = PlayResourceCounter()
        var pendingFolders: [PendingFolder] = []
        var startedSites = 0

        await withTaskGroup(of: (direct: [CatSourcePlayResource], folders: [PendingFolder]).self) { group in
            var next = 0
            let initial = min(concurrency, ordered.count)
            while next < initial {
                let site = ordered[next]
                next += 1
                startedSites += 1
                group.addTask {
                    await self.searchSiteOnce(port: port, site: site, title: title, sourceKey: sourceKey, sourceName: sourceName, deadline: searchDeadline)
                }
            }
            while let result = await group.next() {
                if !result.direct.isEmpty {
                    counter.add(result.direct.count)
                    onBatch?(result.direct)
                }
                if !result.folders.isEmpty {
                    pendingFolders.append(contentsOf: result.folders)
                }
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                if Date() >= searchDeadline {
                    group.cancelAll()
                    break
                }
                if next < ordered.count {
                    let site = ordered[next]
                    next += 1
                    startedSites += 1
                    group.addTask {
                        await self.searchSiteOnce(port: port, site: site, title: title, sourceKey: sourceKey, sourceName: sourceName, deadline: searchDeadline)
                    }
                }
            }
        }
        let skippedSites = max(0, ordered.count - startedSites)
        if skippedSites > 0 {
            RexLog.info(.cat, "播放资源：\(sourceName) 共 \(ordered.count) 个站点，搜索阶段时间到点取消 \(skippedSites) 个")
        }

        // 第二阶段：展开搜索阶段收集到的目录（独立并发与时限，结果流式回传）
        if !pendingFolders.isEmpty, !Task.isCancelled, Date() < expandDeadline {
            let expandGate = CatPlayAsyncGate(limit: 8)
            let expandConcurrency = 8
            await withTaskGroup(of: [CatSourcePlayResource].self) { group in
                var iterator = pendingFolders.makeIterator()
                let initial = min(expandConcurrency, pendingFolders.count)
                for _ in 0..<initial {
                    guard let folder = iterator.next() else { break }
                    group.addTask {
                        await self.expandFolderTask(folder, sourceKey: sourceKey, sourceName: sourceName, deadline: expandDeadline, gate: expandGate)
                    }
                }
                while let list = await group.next() {
                    if !list.isEmpty {
                        counter.add(list.count)
                        onBatch?(list)
                    }
                    if Task.isCancelled || Date() >= expandDeadline {
                        group.cancelAll()
                        break
                    }
                    if let folder = iterator.next() {
                        group.addTask {
                            await self.expandFolderTask(folder, sourceKey: sourceKey, sourceName: sourceName, deadline: expandDeadline, gate: expandGate)
                        }
                    }
                }
            }
        }
        let ms = Int(Date().timeIntervalSince(sourceStarted) * 1000)
        RexLog.info(.cat, "播放资源搜索 \"\(title)\" [\(resource.name)]: \(counter.value) 条 · \(sites.count) 站 · \(ms)ms")
    }

    private struct PendingFolder {
        let base: String
        let site: CatSourceSite
        let rawKey: String
        let id: String
        let name: String
        let panHint: String?
    }

    private func expandFolderTask(
        _ folder: PendingFolder,
        sourceKey: String,
        sourceName: String,
        deadline: Date,
        gate: CatPlayAsyncGate
    ) async -> [CatSourcePlayResource] {
        let visited: Set<String> = [folder.id]
        return await expandFolder(
            base: folder.base, site: folder.site, rawKey: folder.rawKey,
            sourceKey: sourceKey, sourceName: sourceName,
            folderID: folder.id, folderName: folder.name, panHint: folder.panHint,
            depth: 0, visited: visited, deadline: deadline, gate: gate
        )
    }

    /// 剩余可用时间：单次请求超时不能超过单源整体截止时间
    private static func remainingTimeout(_ wanted: TimeInterval, deadline: Date) -> TimeInterval? {
        let left = deadline.timeIntervalSinceNow
        guard left > 0.15 else { return nil }
        return min(wanted, left)
    }

    private static func gatedJSON(_ gate: CatPlayAsyncGate, url: String, body: [String: Any], timeout: TimeInterval) async -> [String: Any]? {
        guard await gate.acquire() else { return nil }
        defer { gate.release() }
        if Task.isCancelled { return nil }
        return await Self.postJSON(url, body: body, timeout: timeout)
    }

    /// 目录展开请求：先拿全局展开闸门（跨猫源限流），再拿源内闸门，单次请求结束后立刻释放，避免嵌套等待
    private static func expandJSON(_ gate: CatPlayAsyncGate, url: String, body: [String: Any], timeout: TimeInterval) async -> [String: Any]? {
        guard await CatPlayAsyncGate.catFolderExpand.acquire() else { return nil }
        defer { CatPlayAsyncGate.catFolderExpand.release() }
        if Task.isCancelled { return nil }
        return await gatedJSON(gate, url: url, body: body, timeout: timeout)
    }

    /// 只做单站搜索：直接结果返回给调用方立即展示，目录收集起来等搜索阶段结束后统一展开
    private func searchSiteOnce(
        port: Int,
        site: CatSourceSite,
        title: String,
        sourceKey: String,
        sourceName: String,
        deadline: Date
    ) async -> (direct: [CatSourcePlayResource], folders: [PendingFolder]) {
        let rawKey = Self.rawKey(site.id)
        guard !rawKey.isEmpty, !Task.isCancelled else { return ([], []) }
        let started = Date()
        let type = max(site.type, 0)
        let base = "http://127.0.0.1:\(port)/spider/\(rawKey)/\(type)"
        guard let timeout = Self.remainingTimeout(10, deadline: deadline) else { return ([], []) }
        // 站点搜索走全局闸门：多个猫源同时搜索时，避免几十个站点请求一起压到内嵌 Node 单线程上
        guard await CatPlayAsyncGate.catSiteSearch.acquire() else { return ([], []) }
        defer { CatPlayAsyncGate.catSiteSearch.release() }
        if Task.isCancelled || Date() >= deadline { return ([], []) }
        let res = await Self.postJSONRaw("\(base)/search", body: ["wd": title, "key": title, "page": 1], timeout: timeout)
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        guard (200..<300).contains(res.status), let json = res.json else {
            CatSiteHealth.shared.record(sourceKey: sourceKey, siteID: rawKey, count: 0, ms: ms, failed: true)
            return ([], [])
        }
        guard let items = Self.listItems(from: json), !items.isEmpty else {
            CatSiteHealth.shared.record(sourceKey: sourceKey, siteID: rawKey, count: 0, ms: ms, failed: false)
            return ([], [])
        }
        if Task.isCancelled { return ([], []) }

        var out: [CatSourcePlayResource] = []
        var folders: [PendingFolder] = []
        var folderIDs = Set<String>()

        for item in items.prefix(80) {
            let id = Self.str(item, "vod_id") ?? ""
            let name = Self.str(item, "vod_name") ?? ""
            guard !id.isEmpty else { continue }
            let panHint = Self.panName(fromPanType: Self.str(item, "panType") ?? "")
            if Self.isFolder(item) {
                // 蜗牛的目录接口需要内层 id，通用展开拿不到分享（会返回无关影片），直接跳过
                if id.hasPrefix("woniu_") { continue }
                if folders.count < 12, !folderIDs.contains(id) {
                    folderIDs.insert(id)
                    folders.append(PendingFolder(base: base, site: site, rawKey: rawKey, id: id, name: name, panHint: panHint))
                }
            } else {
                let group = Self.str(item, "vod_remarks") ?? site.name
                if let r = Self.makeResource(item, site: site, rawKey: rawKey, sourceKey: sourceKey, sourceName: sourceName, groupName: group, panHint: panHint) {
                    out.append(r)
                }
            }
        }
        CatSiteHealth.shared.record(sourceKey: sourceKey, siteID: rawKey, count: out.count + folders.count, ms: ms, failed: false)
        return (out, folders)
    }

    /// 递归展开分组目录（豆儿 pansou 分组 → 网盘分享；迷影 / 海音 影片 → 网盘分组 → 分享）
    /// 子目录改为并发展开（每组最多 6 个并行），并全程检查取消 / 截止时间，避免热门词目录爆炸拖死整次搜索。
    private func expandFolder(
        base: String,
        site: CatSourceSite,
        rawKey: String,
        sourceKey: String,
        sourceName: String,
        folderID: String,
        folderName: String,
        panHint: String?,
        depth: Int,
        visited: Set<String>,
        deadline: Date,
        gate: CatPlayAsyncGate
    ) async -> [CatSourcePlayResource] {
        guard depth <= 2, !Task.isCancelled, let timeout = Self.remainingTimeout(10, deadline: deadline) else { return [] }
        guard let json = await Self.expandJSON(gate, url: "\(base)/category", body: ["id": folderID, "page": 1], timeout: timeout),
              let items = Self.listItems(from: json), !items.isEmpty else { return [] }
        if Task.isCancelled { return [] }

        var out: [CatSourcePlayResource] = []
        var subFolders: [(id: String, name: String, panHint: String?)] = []
        var subIDs = Set<String>()

        for item in items.prefix(120) {
            let id = Self.str(item, "vod_id") ?? ""
            guard !id.isEmpty else { continue }
            if Self.isFolder(item) {
                guard depth < 2, subFolders.count < 12, !visited.contains(id), !subIDs.contains(id) else { continue }
                subIDs.insert(id)
                let name = Self.str(item, "vod_name") ?? ""
                let hint = Self.panName(fromPanType: Self.str(item, "panType") ?? "")
                    ?? panHint
                    ?? Self.folderPanHint(name)
                subFolders.append((id, name, hint))
            } else {
                let remarks = Self.str(item, "vod_remarks") ?? ""
                let group = folderName.isEmpty ? (remarks.isEmpty ? site.name : remarks) : folderName
                if let r = Self.makeResource(item, site: site, rawKey: rawKey, sourceKey: sourceKey, sourceName: sourceName, groupName: group, panHint: panHint) {
                    out.append(r)
                }
            }
        }

        if depth < 2 && !subFolders.isEmpty {
            let batch = Array(subFolders.prefix(6))
            let nested = await withTaskGroup(of: [CatSourcePlayResource].self) { group in
                for sub in batch {
                    if Task.isCancelled || Date() >= deadline { break }
                    var nextVisited = visited
                    nextVisited.insert(sub.id)
                    group.addTask {
                        await self.expandFolder(
                            base: base, site: site, rawKey: rawKey, sourceKey: sourceKey, sourceName: sourceName,
                            folderID: sub.id, folderName: sub.name, panHint: sub.panHint,
                            depth: depth + 1, visited: nextVisited, deadline: deadline, gate: gate
                        )
                    }
                }
                var all: [CatSourcePlayResource] = []
                for await list in group { all.append(contentsOf: list) }
                return all
            }
            out.append(contentsOf: nested)
        }
        return out
    }

    static func panName(fromPanType raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        switch value {
        case "quark": return "夸克"
        case "uc": return "UC"
        case "baidu": return "百度"
        case "ali", "aliyun", "alipan": return "阿里"
        case "115", "pan115": return "115"
        case "xunlei", "thunder": return "迅雷"
        case "123", "pan123": return "123"
        case "guangya", "guangyapan": return "光鸭"
        case "yidong", "139", "new139", "mobile": return "移动"
        case "tianyi", "189", "pan189": return "天翼"
        default: return nil
        }
    }

    private static func folderPanHint(_ name: String) -> String? {
        let detected = detectPan(name, allowWeak: true)
        return detected == "网盘" ? nil : detected
    }

    /// 从任意猫源 bundle 里挑出可用于「播放资源」搜索的站点：
    /// 不再依赖固定站点名单，凡是被识别为网盘 / 搜索类、或名字带「盘」「搜」「网盘」的站点都参与，
    /// 这样彩豆（「盘」多多 / 木偶 / 花卷 …）和路遥（盘搜 / TG搜 …）这类新源无需单独适配。
    /// 已知常用的站点（pansou / tgsou …）排在最前，首屏先出结果。
    static func searchSites(from bundle: CatSourceBundle) -> [CatSourceSite] {
        searchSites(from: bundle.sites)
    }

    static func searchSites(from sites: [CatSourceSite]) -> [CatSourceSite] {
        var preferred: [CatSourceSite] = []
        var normal: [CatSourceSite] = []
        var seen = Set<String>()
        for site in sites {
            let raw = rawKey(site.id)
            let lower = raw.lowercased()
            let name = site.name
            if lower.hasPrefix("my") || lower == "pans" { continue }
            if site.category == .config || lower == "baseset" || name.contains("配置") { continue }
            let isPreferred = searchSiteWhitelist.contains(lower)
            let hit = isPreferred
                || site.category == .pan
                || site.category == .search
                || name.contains("盘") || name.contains("搜") || name.contains("网盘")
                || lower.contains("pansou") || lower.contains("search")
            guard hit else { continue }
            guard seen.insert("\(raw)|\(site.type)").inserted else { continue }
            if isPreferred {
                preferred.append(site)
            } else {
                normal.append(site)
            }
        }
        return preferred + normal
    }

    static func rawKey(_ id: String) -> String {
        id.hasPrefix("nodejs_") ? String(id.dropFirst("nodejs_".count)) : id
    }

    // MARK: - 播放解析（detail 拿文件列表 → play 解析单集直链）

    /// 找到源端口与站点接口前缀
    private func endpoint(for resource: CatSourcePlayResource, catResources: [RexResource]) async -> (base: String, origin: String)? {
        let targetResource = catResources.first { CatSourceConfigStore.key(forAddress: $0.address) == resource.sourceKey }
        guard let source = targetResource,
              let lite = await CatSourceService.shared.liteBundle(for: source),
              !lite.script.isEmpty else { return nil }
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: resource.sourceKey, script: lite.script)
        } catch {
            RexLog.warn(.cat, "播放资源：猫源节点不可用 \(error.localizedDescription)")
            return nil
        }
        let origin = "http://127.0.0.1:\(port)"
        let base = "\(origin)/spider/\(resource.siteID)/\(resource.siteType)"
        return (base, origin)
    }

    /// 调源自己的 detail，把分享解析成文件 / 剧集列表（多集资源可选集）
    func fetchEpisodes(resource: CatSourcePlayResource, catResources: [RexResource]) async -> CatSourceEpisodeFetch {
        let fallback = Self.fallbackWebURL(for: resource)
        guard let ep = await endpoint(for: resource, catResources: catResources) else {
            return CatSourceEpisodeFetch(episodes: [], message: "猫源节点不可用", fallbackWebURL: fallback)
        }
        var items: [[String: Any]] = []
        var message: String?
        for payload: Any in [[resource.shareID] as [String], resource.shareID] {
            let res = await Self.postJSONRaw("\(ep.base)/detail", body: ["id": payload], timeout: 25)
            if let json = res.json, let list = Self.listItems(from: json), !list.isEmpty {
                items = list
                message = nil
                break
            }
            if message == nil {
                message = res.message ?? res.json.flatMap { Self.str($0, "msg") ?? Self.str($0, "message") }
            }
        }
        guard !items.isEmpty else {
            return CatSourceEpisodeFetch(episodes: [], message: message ?? "没有解析到可播放的文件", fallbackWebURL: fallback)
        }

        var episodes: [CatSourceResourceEpisode] = []
        var seenNames = Set<String>()
        for item in items {
            let froms = (Self.str(item, "vod_play_from") ?? "").components(separatedBy: "$$$")
            let groups = (Self.str(item, "vod_play_url") ?? "").components(separatedBy: "$$$")
            for (gi, group) in groups.enumerated() where !group.isEmpty {
                let flag = gi < froms.count ? froms[gi] : ""
                for line in group.components(separatedBy: "#") where !line.isEmpty {
                    let (name, fileID) = Self.splitLine(line)
                    guard !fileID.isEmpty else { continue }
                    let key = name.isEmpty ? fileID : name
                    guard seenNames.insert(key).inserted else { continue }
                    let cleaned = Self.cleanFileName(name)
                    let idx = episodes.count + 1
                    episodes.append(CatSourceResourceEpisode(
                        id: "\(resource.id)|\(flag)|\(idx)|\(fileID.suffix(24))",
                        index: idx,
                        rawName: name,
                        displayName: cleaned.name,
                        episodeLabel: cleaned.label,
                        sizeText: cleaned.size,
                        flag: flag,
                        fileID: fileID,
                        isAudio: Self.detectAudio("\(name) \(resource.title)")
                    ))
                }
            }
        }
        if episodes.isEmpty {
            return CatSourceEpisodeFetch(episodes: [], message: message ?? "没有解析到可播放的文件", fallbackWebURL: fallback)
        }
        // 没识别出集数的文件：单文件叫「正片」，多文件按序号显示
        let total = episodes.count
        let finalized: [CatSourceResourceEpisode] = episodes.map { ep in
            guard ep.episodeLabel.isEmpty else { return ep }
            let label = total == 1 ? "正片" : "文件 \(ep.index)"
            return CatSourceResourceEpisode(
                id: ep.id, index: ep.index, rawName: ep.rawName, displayName: ep.displayName,
                episodeLabel: label, sizeText: ep.sizeText, flag: ep.flag, fileID: ep.fileID, isAudio: ep.isAudio
            )
        }
        return CatSourceEpisodeFetch(episodes: finalized, message: nil, fallbackWebURL: fallback)
    }

    /// 播放某一集 / 文件：调源自己的 play 解析直链
    func playEpisode(resource: CatSourcePlayResource, episode: CatSourceResourceEpisode, catResources: [RexResource]) async -> CatSourceEpisodePlayResult {
        guard let ep = await endpoint(for: resource, catResources: catResources) else {
            return .failed("猫源节点不可用")
        }
        let res = await Self.postJSONRaw("\(ep.base)/play", body: ["flag": episode.flag, "id": episode.fileID], timeout: 30)
        if (200..<300).contains(res.status), let json = res.json, let target = Self.parsePlayTarget(json, origin: ep.origin) {
            switch target {
            case .stream(let url, let headers):
                return .stream(url: url, headers: headers)
            case .web(let url):
                return .web(url: url)
            }
        }
        let msg = (res.message ?? res.json.flatMap { Self.str($0, "msg") ?? Self.str($0, "message") } ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        RexLog.warn(.cat, "播放资源解析失败 \(resource.siteName) \(resource.title)：\(msg.isEmpty ? "HTTP \(res.status)" : msg)")
        return .failed(msg.isEmpty ? "解析失败，请稍后重试" : msg)
    }

    /// 分享链接 / 源页面兜底：分享地址、或 base64 里带的网页地址（如 123 资源站的帖子）
    static func fallbackWebURL(for resource: CatSourcePlayResource) -> String? {
        let raw = resource.shareID.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.lowercased().hasPrefix("http") {
            return raw.components(separatedBy: "|").first
        }
        if let decoded = decodeBase64JSON(raw) {
            for key in ["url", "shareUrl", "share_url", "link", "href", "webUrl"] {
                if let u = str(decoded, key)?.trimmingCharacters(in: .whitespacesAndNewlines), u.lowercased().hasPrefix("http") {
                    return u
                }
            }
        }
        return nil
    }

    private static func decodeBase64JSON(_ raw: String) -> [String: Any]? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colon = value.firstIndex(of: ":"), !value.lowercased().hasPrefix("http") {
            value = String(value[value.index(after: colon)...])
        }
        value = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while value.count % 4 != 0 { value += "=" }
        guard let data = Data(base64Encoded: value),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    private static func splitLine(_ line: String) -> (name: String, id: String) {
        if let dollar = line.range(of: "$", options: .backwards) {
            let name = String(line[..<dollar.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let id = String(line[dollar.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (name, id)
        }
        return ("", line.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func cleanFileName(_ raw: String) -> (name: String, label: String, size: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var size = ""
        if let range = text.range(of: #"^\s*[\[\(【]\s*([0-9.,]+\s*[KMGT]?i?B)\s*[\]\)】]"#, options: [.regularExpression, .caseInsensitive]) {
            let matched = String(text[range])
            if let inner = matched.range(of: #"[0-9.,]+\s*[KMGT]?i?B"#, options: [.regularExpression, .caseInsensitive]) {
                size = String(matched[inner]).replacingOccurrences(of: " ", with: "").uppercased()
            }
            text.removeSubrange(range)
        }
        if size.isEmpty, let found = detectSize(raw) { size = found }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // 去掉常见视频扩展名
        let exts = [".mkv", ".mp4", ".avi", ".mov", ".ts", ".m2ts", ".rmvb", ".wmv", ".flv", ".webm", ".m4v", ".mp3", ".flac", ".m4a", ".aac", ".wav"]
        let lower = text.lowercased()
        for ext in exts where lower.hasSuffix(ext) {
            text = String(text.dropLast(ext.count))
            break
        }
        let label = detectEpisodeLabel(raw)
        return (text.isEmpty ? raw : text, label, size)
    }

    private static func detectEpisodeLabel(_ raw: String) -> String {
        // 第 12 集 / 第12话 / 第十二集
        if let m = firstMatch(#"第\s*0*(\d{1,4})\s*[集话話期回]"#, in: raw), let n = Int(m) {
            return String(format: "第%02d集", n)
        }
        if let range = raw.range(of: #"第\s*[0-9一二三四五六七八九十百零〇两]+\s*[集话話期回]"#, options: .regularExpression) {
            return String(raw[range]).replacingOccurrences(of: " ", with: "")
        }
        // S01E02
        if let m = firstMatch(#"(?i)s\d{1,2}\s*[._-]?\s*e0*(\d{1,4})"#, in: raw), let n = Int(m) {
            return String(format: "第%02d集", n)
        }
        // EP01 / E01 / Episode 1
        if let m = firstMatch(#"(?i)(?<![a-z])(?:ep|episode|e)[\s._-]*0*(\d{1,4})(?![0-9])"#, in: raw), let n = Int(m) {
            return String(format: "第%02d集", n)
        }
        // 开头的集数：01.mp4 / 01 - 标题.mp4
        if let m = firstMatch(#"^\s*0*(\d{1,4})(?:[\s._-]+|$)"#, in: raw), let n = Int(m) {
            return String(format: "第%02d集", n)
        }
        return ""
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    static func parsePlayTarget(_ json: [String: Any], origin: String) -> CatSourcePlayTarget? {
        var headers: [String: String] = [:]
        if let h = json["header"] as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String { headers[k] = s }
                else if let n = v as? NSNumber { headers[k] = n.stringValue }
            }
        } else if let h = json["headers"] as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String { headers[k] = s }
                else if let n = v as? NSNumber { headers[k] = n.stringValue }
            }
        }
        guard let raw = extractURL(from: json["url"]) ?? extractURL(from: json["data"]) ?? extractURL(from: json),
              !raw.isEmpty else { return nil }
        var urlString = raw
        if !urlString.lowercased().hasPrefix("http") {
            if urlString.hasPrefix("/") {
                urlString = origin + urlString
            } else {
                return nil
            }
        }
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return .stream(url: urlString, headers: headers)
    }

    private static func extractURL(from value: Any?) -> String? {
        if let s = value as? String {
            let trimmedAll = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedAll.lowercased().hasPrefix("http") { return trimmedAll }
            for separator in ["$$$", "#"] {
                for part in trimmedAll.components(separatedBy: separator) {
                    let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.lowercased().hasPrefix("http") { return trimmed }
                    if let dollar = trimmed.lastIndex(of: "$") {
                        let tail = String(trimmed[trimmed.index(after: dollar)...]).trimmingCharacters(in: .whitespaces)
                        if tail.lowercased().hasPrefix("http") || tail.hasPrefix("/") { return tail }
                    }
                }
            }
            return nil
        }
        if let arr = value as? [Any] {
            for v in arr { if let r = extractURL(from: v) { return r } }
            return nil
        }
        if let dict = value as? [String: Any] {
            for key in ["url", "playUrl", "link", "data"] {
                if let r = extractURL(from: dict[key]) { return r }
            }
        }
        return nil
    }

    // MARK: - 解析工具

    private static func makeResource(_ item: [String: Any], site: CatSourceSite, rawKey: String, sourceKey: String, sourceName: String, groupName: String, panHint: String? = nil) -> CatSourcePlayResource? {
        let title = (str(item, "vod_name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shareID = (str(item, "vod_id") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !shareID.isEmpty else { return nil }
        let remarks = str(item, "vod_remarks") ?? ""
        let rawPic = str(item, "vod_pic") ?? ""
        let pic = rawPic.lowercased().hasPrefix("data:") ? "" : rawPic
        let joined = [title, remarks, groupName, site.name].joined(separator: " ")
        let metaText = [remarks, groupName, site.name].joined(separator: " ")
        var pan = panHint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if pan.isEmpty {
            pan = detectPan(metaText, allowWeak: true)
            if pan == "网盘" { pan = detectPan(title, allowWeak: false) }
        }
        let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = trimmedGroup.isEmpty ? (remarks.isEmpty ? pan : remarks) : trimmedGroup
        return CatSourcePlayResource(
            id: "\(sourceKey)|\(rawKey)|\(shareID)|\(title)",
            sourceKey: sourceKey,
            sourceName: sourceName,
            siteID: rawKey,
            siteType: max(site.type, 0),
            siteName: site.name,
            groupName: group,
            panName: pan,
            title: title,
            shareID: shareID,
            pic: pic,
            quality: detectQuality(joined),
            tags: detectTags(joined),
            sizeText: detectSize(joined) ?? "",
            bitrateText: detectBitrate(joined) ?? "",
            isAudio: detectAudio("\(title) \(remarks)")
        )
    }

    /// 是否目录（需要展开）：只认源显式标记的目录，避免把影片条目（如「凡人修仙传(2020)」「虚天战纪(下)」）误当目录丢掉
    private static func isFolder(_ item: [String: Any]) -> Bool {
        if let tag = str(item, "vod_tag"), tag == "folder" { return true }
        if let style = item["style"] as? [String: Any], (style["type"] as? String) == "folder" { return true }
        let id = str(item, "vod_id") ?? ""
        if id.hasPrefix("pansou_group@@@") || id.hasPrefix("hy:") || id.hasPrefix("miniyingshi:") || id.hasPrefix("group")
            || id.hasPrefix("jjsou:") || id.hasPrefix("woniu_video@@@") || id.hasPrefix("woniu_group@@@") || id.hasPrefix("woniu_link@@@") {
            return true
        }
        return false
    }

    static func detectPan(_ text: String, allowWeak: Bool = true) -> String {
        let lowered = text.lowercased()
        // 明确的网盘标记（任意位置都认）
        let rules: [(String, [String])] = [
            ("115", ["115网盘", "115.com", "115cdn", "pansou_group@@@115", "115:"]),
            ("夸克", ["夸克", "quark", "pansou_group@@@quark"]),
            ("UC", ["uc网盘", "uc 网盘", "drive.uc.cn", "pansou_group@@@uc", "uc:"]),
            ("百度", ["百度", "baidu", "pansou_group@@@baidu"]),
            ("阿里", ["阿里", "aliyun", "alipan", "pansou_group@@@ali"]),
            ("迅雷", ["迅雷", "xunlei", "thunder", "pansou_group@@@xunlei"]),
            ("天翼", ["天翼", "tianyi", "cloud.189", "189云盘", "pansou_group@@@189"]),
            ("123", ["123网盘", "123 网盘", "123云盘", "123pan", "pansou_group@@@123"]),
            ("光鸭", ["光鸭", "guangya", "pansou_group@@@guangya"]),
            ("移动", ["移动云盘", "中国移动", "139云盘", "caiyun.139", "pansou_group@@@139", "yidong"])
        ]
        for (name, keys) in rules {
            for key in keys where lowered.contains(key) {
                return name
            }
        }
        guard allowWeak else { return "网盘" }
        // 弱标记（只在备注 / 分组名 / 站点名里匹配，避免影片标题误判，如「移动迷宫」）
        let weakRules: [(String, String)] = [
            ("115", #"(?<![0-9])115(?![0-9])"#),
            ("UC", #"(?<![a-z])uc(?![a-z])"#),
            ("百度", #"百度"#),
            ("阿里", #"阿里"#),
            ("迅雷", #"迅雷"#),
            ("移动", #"移动|(?<![0-9])139(?![0-9])"#),
            ("天翼", #"天翼|(?<![0-9])189(?![0-9])"#),
            ("光鸭", #"光鸭"#),
            ("123", #"(?<![0-9])123(?![0-9])"#)
        ]
        for (name, pattern) in weakRules where has(pattern, in: text) {
            return name
        }
        return "网盘"
    }

    private static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func detectQuality(_ text: String) -> CatSourceQuality {
        if has(#"2160p?"#, in: text)
            || has(#"(?<![a-z0-9])4k(?![a-z0-9])"#, in: text)
            || has(#"(?<![a-z])uhd(?![a-z])"#, in: text)
            || has(#"(?<![a-z])hdr(?:10\+?)?(?![a-z])"#, in: text)
            || has(#"dolby\s*vision|杜比视界"#, in: text)
            || has(#"remux|高码率"#, in: text) {
            return .uhd4k
        }
        if has(#"1080p?"#, in: text) || has(#"(?<![a-z])fhd(?![a-z])"#, in: text) {
            return .fhd1080
        }
        return .other
    }

    static func detectTags(_ text: String) -> [String] {
        let rules: [(String, String)] = [
            ("Dolby Vision", #"dolby\s*vision|杜比视界"#),
            ("HDR 10+", #"hdr\s*10\+|hdr10\+"#),
            ("HDR 10", #"hdr\s*10(?!\+)|hdr10(?!\+)"#),
            ("HDR", #"(?<![a-z])hdr(?![a-z0-9])"#),
            ("Dolby Atmos", #"atmos|杜比全景声"#),
            ("Dolby", #"杜比|dolby"#),
            ("4K", #"2160p?|(?<![a-z0-9])4k(?![a-z0-9])|(?<![a-z])uhd(?![a-z])"#),
            ("1080P", #"1080p?|(?<![a-z])fhd(?![a-z])"#),
            ("HEVC", #"hevc|h\.?265|x265"#),
            ("10bit", #"10\s*bit"#),
            ("高码率", #"高码率"#),
            ("REMUX", #"remux"#),
            ("蓝光", #"蓝光|blu-?ray"#),
            ("中字", #"中字|中文字幕|中英字幕|双语字幕"#)
        ]
        var out: [String] = []
        for (name, pattern) in rules where has(pattern, in: text) {
            if name == "HDR" && (out.contains("HDR 10") || out.contains("HDR 10+")) { continue }
            if name == "Dolby" && (out.contains("Dolby Vision") || out.contains("Dolby Atmos")) { continue }
            if name == "1080P" && out.contains("4K") { continue }
            if !out.contains(name) { out.append(name) }
        }
        return out
    }

    static func detectSize(_ text: String) -> String? {
        guard let range = text.range(of: #"\d+(?:\.\d+)?\s*(?:TB|GB|MB)"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let raw = String(text[range]).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return raw.uppercased()
    }

    static func detectBitrate(_ text: String) -> String? {
        guard let range = text.range(of: #"\d+(?:\.\d+)?\s*Mbps"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let raw = String(text[range]).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return raw
    }

    static func detectAudio(_ text: String) -> Bool {
        let lower = text.lowercased()
        let extensions = [".mp3", ".flac", ".wav", ".m4a", ".aac", ".ape", ".ogg"]
        if extensions.contains(where: { lower.contains($0) }) { return true }
        let keywords = ["原声带", "原声", "ost", "soundtrack", "音频", "纯音乐", "配乐", "主题曲"]
        return keywords.contains(where: { lower.contains($0) })
    }

    // MARK: - JSON / HTTP

    static func postJSONRaw(_ urlString: String, body: [String: Any], timeout: TimeInterval) async -> (json: [String: Any]?, status: Int, message: String?) {
        guard let url = URL(string: urlString) else { return (nil, -1, "地址无效") }
        guard await CatPlayAsyncGate.catNode.acquire() else { return (nil, -1, "cancelled") }
        defer { CatPlayAsyncGate.catNode.release() }
        if Task.isCancelled { return (nil, -1, "cancelled") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return (nil, -1, "网络异常") }
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            var message: String?
            if let obj = obj {
                message = (obj["message"] as? String) ?? (obj["msg"] as? String) ?? (obj["error"] as? String)
            }
            if !(200..<300).contains(http.statusCode) {
                let preview = String(data: data, encoding: .utf8)?.prefix(160) ?? ""
                RexLog.debug(.cat, "播放资源接口 \(http.statusCode) \(url.path) \(preview)")
            }
            return (obj, http.statusCode, message)
        } catch {
            RexLog.debug(.cat, "播放资源接口失败 \(url.path): \(error.localizedDescription)")
            return (nil, -1, error.localizedDescription)
        }
    }

    static func postJSON(_ urlString: String, body: [String: Any], timeout: TimeInterval) async -> [String: Any]? {
        let result = await postJSONRaw(urlString, body: body, timeout: timeout)
        guard (200..<300).contains(result.status) else { return nil }
        return result.json
    }

    static func listItems(from obj: [String: Any]) -> [[String: Any]]? {
        if let list = obj["list"] as? [[String: Any]] { return list }
        if let data = obj["data"] as? [String: Any], let list = data["list"] as? [[String: Any]] { return list }
        if let data = obj["data"] as? [[String: Any]] { return data }
        return nil
    }

    static func str(_ dict: [String: Any], _ key: String) -> String? {
        if let s = dict[key] as? String { return s }
        if let n = dict[key] as? NSNumber { return n.stringValue }
        return nil
    }
}
