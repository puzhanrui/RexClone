import Foundation

/// 猫源里的直播站点（虎牙 / 斗鱼 / 直播点播 / 体育站点 …）
struct CatSourceLiveSite: Identifiable, Hashable {
    let id: String
    let sourceKey: String
    let sourceName: String
    let rawKey: String
    let siteType: Int
    let siteName: String
    /// 直播 / 体育
    let category: String
}

/// 直播站点里的一个频道 / 直播间
struct CatSourceLiveChannel: Identifiable, Hashable {
    let id: String
    let site: CatSourceLiveSite
    let roomID: String
    let title: String
    let pic: String
    let anchor: String
    let category: String
    let webURL: String

    var subtitle: String {
        var parts: [String] = []
        if !anchor.isEmpty { parts.append(anchor) }
        if !category.isEmpty { parts.append(category) }
        parts.append("直播中")
        return parts.joined(separator: " · ")
    }
}

enum CatSourceLivePlayResult {
    case stream(url: String, headers: [String: String])
    case web(url: String)
    case failed(String)
}

/// 通过猫源自带的直播站点（`/spider/<key>/<type>/search|home|category|detail|play`）拉取频道并播放。
final class CatSourceLiveService {
    static let shared = CatSourceLiveService()

    private var channelCache: [String: (channels: [CatSourceLiveChannel], at: Date)] = [:]
    private let cacheLock = NSLock()
    private let cacheTTL: TimeInterval = 150

    private init() {}

    /// 汇总所有已启用猫源里的直播站点
    func liveSites(resources: [RexResource]) async -> [CatSourceLiveSite] {
        var out: [CatSourceLiveSite] = []
        var seen = Set<String>()
        for resource in resources {
            if Task.isCancelled { break }
            guard let lite = await CatSourceService.shared.liteBundle(for: resource) else { continue }
            let sourceKey = CatSourceConfigStore.key(forAddress: resource.address)
            for site in lite.sites where site.category == .live || site.category == .sports {
                let raw = CatSourceResourceService.rawKey(site.id)
                guard !raw.isEmpty else { continue }
                let id = "\(sourceKey)|\(raw)"
                guard seen.insert(id).inserted else { continue }
                out.append(CatSourceLiveSite(
                    id: id,
                    sourceKey: sourceKey,
                    sourceName: resource.name,
                    rawKey: raw,
                    siteType: max(site.type, 0),
                    siteName: site.name,
                    category: site.category.rawValue
                ))
            }
        }
        return out
    }

    /// 用影片名在直播站点里搜索相关直播间（有结果才展示；没有则由界面回退到直播站点列表）
    func searchChannels(title: String, sites: [CatSourceLiveSite], catResources: [RexResource]) async -> [CatSourceLiveChannel] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !sites.isEmpty else { return [] }
        let key = q + "#" + sites.map { $0.id }.joined(separator: "|")
        cacheLock.lock()
        if let cached = channelCache[key], Date().timeIntervalSince(cached.at) < cacheTTL {
            cacheLock.unlock()
            return cached.channels
        }
        cacheLock.unlock()
        // 串行处理站点：本地 Node 运行时同一时间只驻留一个猫源，避免并发切换端口
        var out: [CatSourceLiveChannel] = []
        var seen = Set<String>()
        for site in sites {
            if Task.isCancelled { break }
            let list = await search(site: site, title: q, catResources: catResources)
            for channel in list where seen.insert(channel.id).inserted {
                out.append(channel)
            }
        }
        if !Task.isCancelled {
            cacheLock.lock()
            channelCache[key] = (out, Date())
            cacheLock.unlock()
        }
        return out
    }

    /// 某个直播站点的热门频道（分类第一页）
    func hotChannels(site: CatSourceLiveSite, catResources: [RexResource], limit: Int = 60) async -> [CatSourceLiveChannel] {
        guard let endpoint = await endpoint(for: site, catResources: catResources) else { return [] }
        var categoryID = "1"
        if let home = await CatSourceResourceService.postJSON("\(endpoint.base)/home", body: [:], timeout: 12),
           let classes = home["class"] as? [[String: Any]],
           let first = classes.first,
           let id = CatSourceResourceService.str(first, "type_id"), !id.isEmpty {
            categoryID = id
        }
        var items: [[String: Any]] = []
        for body: [String: Any] in [["page": 1, "fid": categoryID], ["page": 1]] {
            if Task.isCancelled { return [] }
            if let json = await CatSourceResourceService.postJSON("\(endpoint.base)/category?id=\(categoryID)", body: body, timeout: 12),
               let list = CatSourceResourceService.listItems(from: json), !list.isEmpty {
                items = list
                break
            }
        }
        var out: [CatSourceLiveChannel] = []
        var seen = Set<String>()
        for item in items where out.count < limit {
            guard let channel = makeChannel(item, site: site), seen.insert(channel.id).inserted else { continue }
            out.append(channel)
        }
        return out
    }

    /// 解析直播播放地址：优先直连 / m3u8；源返回 FLV（iOS 原生播放器不支持）时回退到频道网页播放
    func play(channel: CatSourceLiveChannel, catResources: [RexResource]) async -> CatSourceLivePlayResult {
        guard let endpoint = await endpoint(for: channel.site, catResources: catResources) else {
            return channel.webURL.lowercased().hasPrefix("http") ? .web(url: channel.webURL) : .failed("猫源节点不可用")
        }
        let detail = await CatSourceResourceService.postJSONRaw("\(endpoint.base)/detail", body: ["id": channel.roomID], timeout: 25)
        guard (200..<300).contains(detail.status),
              let json = detail.json,
              let list = CatSourceResourceService.listItems(from: json),
              let first = list.first else {
            let msg = detail.message ?? "直播频道解析失败"
            RexLog.warn(.cat, "直播详情解析失败 \(channel.site.siteName) \(channel.title)：\(msg)")
            return fallbackWeb(channel, message: msg)
        }
        // 列表接口一般不带网页地址，详情里的 vod_content 才是房间页（FLV 回退网页播放时用）
        let content = CatSourceResourceService.str(first, "vod_content") ?? ""
        let detailWeb = content.range(of: #"https?://[^\s]+"#, options: .regularExpression).map { String(content[$0]) } ?? ""
        let webCandidate = detailWeb.isEmpty ? channel.webURL : detailWeb
        let froms = (CatSourceResourceService.str(first, "vod_play_from") ?? "").components(separatedBy: "$$$")
        let groups = (CatSourceResourceService.str(first, "vod_play_url") ?? "").components(separatedBy: "$$$")
        guard !groups.isEmpty else {
            return fallbackWeb(channel, webURL: webCandidate, message: "该频道暂无直播地址")
        }

        var candidates: [(flag: String, line: String)] = []
        for (gi, group) in groups.enumerated() where !group.isEmpty {
            let flag = gi < froms.count ? froms[gi] : ""
            for line in group.components(separatedBy: "#") where !line.isEmpty {
                candidates.append((flag, line))
                break
            }
        }
        // 优先 hls 线路
        let sorted = candidates.filter { $0.flag.lowercased().contains("hls") } + candidates.filter { !$0.flag.lowercased().contains("hls") }
        var lastMessage = "直播地址解析失败"
        for cand in sorted.prefix(4) {
            if Task.isCancelled { return .failed("已取消") }
            let parts = cand.line.components(separatedBy: "$")
            let fileID = (parts.last ?? cand.line).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !fileID.isEmpty else { continue }
            let res = await CatSourceResourceService.postJSONRaw("\(endpoint.base)/play", body: ["flag": cand.flag, "id": fileID], timeout: 25)
            if !(200..<300).contains(res.status) {
                if let msg = res.message, !msg.isEmpty { lastMessage = msg }
                continue
            }
            guard let obj = res.json, let target = CatSourceResourceService.parsePlayTarget(obj, origin: endpoint.origin) else {
                if let msg = res.json.flatMap({ CatSourceResourceService.str($0, "msg") ?? CatSourceResourceService.str($0, "message") }), !msg.isEmpty {
                    lastMessage = msg
                }
                continue
            }
            switch target {
            case .stream(let url, let headers):
                let lower = url.lowercased()
                // AVPlayer 不支持 FLV，改走频道网页播放
                if lower.contains(".flv") || lower.contains("/flv") || lower.contains("format=flv") {
                    return fallbackWeb(channel, webURL: webCandidate, message: lastMessage)
                }
                return .stream(url: url, headers: headers)
            case .web(let url):
                return .web(url: url)
            }
        }
        return fallbackWeb(channel, webURL: webCandidate, message: lastMessage)
    }

    // MARK: - 解析与请求

    private func fallbackWeb(_ channel: CatSourceLiveChannel, webURL: String? = nil, message: String) -> CatSourceLivePlayResult {
        let url = (webURL ?? "").isEmpty ? channel.webURL : (webURL ?? "")
        if url.lowercased().hasPrefix("http") {
            return .web(url: url)
        }
        return .failed(message)
    }

    private func search(site: CatSourceLiveSite, title: String, catResources: [RexResource]) async -> [CatSourceLiveChannel] {
        guard let endpoint = await endpoint(for: site, catResources: catResources) else { return [] }
        guard let json = await CatSourceResourceService.postJSON(
            "\(endpoint.base)/search",
            body: ["wd": title, "key": title, "page": 1],
            timeout: 12
        ), let items = CatSourceResourceService.listItems(from: json), !items.isEmpty else { return [] }
        var out: [CatSourceLiveChannel] = []
        var seen = Set<String>()
        for item in items.prefix(30) {
            guard let channel = makeChannel(item, site: site), seen.insert(channel.id).inserted else { continue }
            out.append(channel)
        }
        return out
    }

    private func makeChannel(_ item: [String: Any], site: CatSourceLiveSite) -> CatSourceLiveChannel? {
        let roomID = (CatSourceResourceService.str(item, "vod_id") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (CatSourceResourceService.str(item, "vod_name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !roomID.isEmpty, !title.isEmpty else { return nil }
        let pic = CatSourceResourceService.str(item, "vod_pic") ?? ""
        let anchor = CatSourceResourceService.str(item, "vod_remarks") ?? ""
        let category = CatSourceResourceService.str(item, "type_name")
            ?? (CatSourceResourceService.str(item, "vod_class") ?? "")
        let content = CatSourceResourceService.str(item, "vod_content") ?? ""
        let web = content.range(of: #"https?://[^\s]+"#, options: .regularExpression).map { String(content[$0]) } ?? ""
        return CatSourceLiveChannel(
            id: "\(site.id)|\(roomID)",
            site: site,
            roomID: roomID,
            title: title,
            pic: pic,
            anchor: anchor,
            category: category,
            webURL: web
        )
    }

    private func endpoint(for site: CatSourceLiveSite, catResources: [RexResource]) async -> (base: String, origin: String)? {
        guard let resource = catResources.first(where: { CatSourceConfigStore.key(forAddress: $0.address) == site.sourceKey }),
              let lite = await CatSourceService.shared.liteBundle(for: resource),
              !lite.script.isEmpty else { return nil }
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: site.sourceKey, script: lite.script)
        } catch {
            RexLog.warn(.cat, "直播资源：猫源节点不可用 \(site.sourceName)：\(error.localizedDescription)")
            return nil
        }
        let origin = "http://127.0.0.1:\(port)"
        return ("\(origin)/spider/\(site.rawKey)/\(site.siteType)", origin)
    }
}
