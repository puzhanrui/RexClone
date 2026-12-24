import Foundation
import CryptoKit

/// 一条弹幕（兼容弹弹play 的 p/m 格式）
struct RexDanmakuComment: Identifiable, Equatable {
    let id: String
    /// 出现时间（秒）
    let time: Double
    /// 1-3 滚动（右→左）、4 底部固定、5 顶部固定、6 逆向滚动
    let mode: Int
    /// 0xRRGGBB
    let color: UInt32
    let text: String

    var isTop: Bool { mode == 5 }
    var isBottom: Bool { mode == 4 }
    var isScrolling: Bool { !isTop && !isBottom }
}

struct RexDanmakuEpisode {
    let episodeId: String
    let animeTitle: String
    let episodeTitle: String
    /// 番剧类型（tvseries / movie / 电视剧 …），用于匹配时优先 TV 动画
    var animeType: String = ""
    /// 番剧 ID（部分接口返回 bangumiId）
    var animeId: String = ""
}

struct RexDanmakuResult {
    let comments: [RexDanmakuComment]
    let sourceLabel: String
    let episodeTitle: String
}

enum RexDanmakuError: LocalizedError {
    case noAPI
    case requestFailed(String)
    case noMatch(String)

    var errorDescription: String? {
        switch self {
        case .noAPI: return "未配置弹幕接口，请到「设置 → 播放 → 弹幕 → 弹幕接口」添加或启用"
        case .requestFailed(let message): return "弹幕接口请求失败：\(message)"
        case .noMatch(let title): return "没有找到「\(title)」的弹幕"
        }
    }
}

// MARK: - 响应解析

enum RexDanmakuParser {
    /// 接口返回 success=false 时的错误信息
    static func errorMessage(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let success: Bool
        if let b = obj["success"] as? Bool {
            success = b
        } else if let n = obj["success"] as? NSNumber {
            success = n.boolValue
        } else {
            success = true
        }
        guard !success else { return nil }
        return (obj["errorMessage"] as? String) ?? (obj["message"] as? String) ?? "接口返回失败"
    }

    /// 解析弹幕列表：支持 `comments` / `data.comments` / `data.list` / 顶层数组；
    /// 每条兼容 `{p, m}` 与 `{time, mode, color, text}` 两种结构。
    static func parseComments(from data: Data) -> [RexDanmakuComment]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var rawList: [[String: Any]]?
        if let arr = root as? [[String: Any]] {
            rawList = arr
        } else if let dict = root as? [String: Any] {
            if let arr = dict["comments"] as? [[String: Any]] {
                rawList = arr
            } else if let dataDict = dict["data"] as? [String: Any] {
                if let arr = dataDict["comments"] as? [[String: Any]] {
                    rawList = arr
                } else if let arr = dataDict["list"] as? [[String: Any]] {
                    rawList = arr
                }
            } else if let arr = dict["data"] as? [[String: Any]] {
                rawList = arr
            } else if let arr = dict["list"] as? [[String: Any]] {
                rawList = arr
            }
        }
        guard let list = rawList else { return nil }

        var comments: [RexDanmakuComment] = []
        comments.reserveCapacity(list.count)
        for (index, item) in list.enumerated() {
            var time: Double = 0
            var mode = 1
            var color: UInt32 = 0xFFFFFF
            var text = ""

            if let p = item["p"] as? String, let m = item["m"] as? String {
                text = m
                let parts = p.split(separator: ",", omittingEmptySubsequences: false).map { String($0) }
                if parts.count >= 1, let t = Double(parts[0]) { time = t }
                if parts.count >= 2, let md = Int(parts[1]) { mode = md }
                if parts.count >= 3 {
                    if let c = UInt32(parts[2]) {
                        color = c
                    } else if parts[2].hasPrefix("0x"), let c = UInt32(parts[2].dropFirst(2), radix: 16) {
                        color = c
                    }
                }
            } else {
                text = (item["text"] as? String) ?? (item["m"] as? String) ?? (item["content"] as? String) ?? ""
                if let t = item["time"] as? Double {
                    time = t
                } else if let t = item["time"] as? NSNumber {
                    time = t.doubleValue
                } else if let t = item["time"] as? String, let d = Double(t) {
                    time = d
                }
                if let md = item["mode"] as? Int {
                    mode = md
                } else if let md = item["mode"] as? NSNumber {
                    mode = md.intValue
                }
                if let c = item["color"] as? UInt32 {
                    color = c
                } else if let c = item["color"] as? Int {
                    color = UInt32(max(0, c))
                } else if let c = item["color"] as? NSNumber {
                    color = c.uint32Value
                } else if let c = item["color"] as? String {
                    let s = c.hasPrefix("#") ? String(c.dropFirst()) : c
                    if let v = UInt32(s, radix: 16) { color = v }
                }
            }

            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let cid = (item["cid"] as? String)
                ?? ((item["cid"] as? NSNumber)?.stringValue)
                ?? "\(index)-\(Int(time * 1000))"
            comments.append(RexDanmakuComment(id: cid, time: max(0, time), mode: mode, color: color, text: trimmed))
        }
        comments.sort { $0.time < $1.time }
        return comments
    }

    /// 解析弹弹play `/api/v2/search/episodes` 返回的番剧与剧集列表
    static func parseEpisodes(from data: Data) -> [RexDanmakuEpisode] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var animes: [[String: Any]] = []
        if let arr = root["animes"] as? [[String: Any]] {
            animes = arr
        } else if let dataDict = root["data"] as? [String: Any],
                  let arr = dataDict["animes"] as? [[String: Any]] {
            animes = arr
        }
        var out: [RexDanmakuEpisode] = []
        for anime in animes {
            let animeTitle = (anime["animeTitle"] as? String) ?? (anime["title"] as? String) ?? ""
            let animeType = (anime["type"] as? String) ?? (anime["typeDescription"] as? String) ?? ""
            let animeId = (anime["animeId"] as? String)
                ?? ((anime["animeId"] as? NSNumber)?.stringValue)
                ?? (anime["bangumiId"] as? String)
                ?? ""
            let eps = (anime["episodes"] as? [[String: Any]]) ?? []
            for ep in eps {
                let epId = (ep["episodeId"] as? String)
                    ?? ((ep["episodeId"] as? NSNumber)?.stringValue)
                    ?? ""
                let epTitle = (ep["episodeTitle"] as? String) ?? (ep["title"] as? String) ?? ""
                if epId.isEmpty { continue }
                out.append(RexDanmakuEpisode(episodeId: epId,
                                             animeTitle: animeTitle,
                                             episodeTitle: epTitle,
                                             animeType: animeType,
                                             animeId: animeId))
            }
        }
        return out
    }
}

// MARK: - 弹幕接口

enum RexDanmakuService {

    // MARK: 接口地址收集（主线程读取本地配置）

    /// 收集弹幕 API：只读「设置 → 播放 → 弹幕 → 弹幕接口」里启用的接口，不依赖猫源配置。
    /// 读取设置统一放到主线程，避免后台线程读 @Published 数组。
    static func candidateAPIs() -> [String] {
        if Thread.isMainThread {
            return RexPlayerSettings.shared.enabledDanmakuAddresses
        }
        return DispatchQueue.main.sync { RexPlayerSettings.shared.enabledDanmakuAddresses }
    }

    // MARK: 拉取弹幕

    /// 并发请求所有启用的弹幕接口，取最先返回且带弹幕的结果；
    /// 某个接口失败或匹配不到不会阻塞其它接口。
    static func fetchComments(title: String,
                              episodeName: String?,
                              episodeIndex: Int?,
                              apis: [String]) async -> Result<RexDanmakuResult, RexDanmakuError> {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return .failure(.noMatch(title)) }
        guard !apis.isEmpty else { return .failure(.noAPI) }

        let outcome: Result<RexDanmakuResult, RexDanmakuError> = await withTaskGroup(
            of: Result<RexDanmakuResult, RexDanmakuError>.self,
            returning: Result<RexDanmakuResult, RexDanmakuError>.self
        ) { group in
            for api in apis {
                group.addTask {
                    await fetchOne(api, title: cleanTitle, episodeName: episodeName, episodeIndex: episodeIndex)
                }
            }
            var emptyResult: RexDanmakuResult?
            var failure: RexDanmakuError?
            while let result = await group.next() {
                switch result {
                case .success(let res):
                    if !res.comments.isEmpty {
                        group.cancelAll()
                        return .success(res)
                    }
                    if emptyResult == nil { emptyResult = res }
                case .failure(let error):
                    // 优先保留请求失败类错误，其次才是「没匹配到」
                    if let current = failure {
                        if case .noMatch = current, case .requestFailed = error {
                            failure = error
                        }
                    } else {
                        failure = error
                    }
                }
            }
            if let emptyResult = emptyResult { return .success(emptyResult) }
            return .failure(failure ?? .noMatch(cleanTitle))
        }
        return outcome
    }

    private static func fetchOne(_ rawAPI: String,
                                 title: String,
                                 episodeName: String?,
                                 episodeIndex: Int?) async -> Result<RexDanmakuResult, RexDanmakuError> {
        let label = hostLabel(rawAPI)
        do {
            let result = try await fetch(from: rawAPI, title: title, episodeName: episodeName, episodeIndex: episodeIndex)
            if result.comments.isEmpty {
                RexLog.info(.app, "弹幕: \(label) 已匹配但无弹幕 · \(result.episodeTitle)")
            } else {
                RexLog.info(.app, "弹幕: \(label) 命中 \(result.comments.count) 条 · \(result.episodeTitle)")
            }
            return .success(result)
        } catch let error as RexDanmakuError {
            RexLog.warn(.app, "弹幕: \(label) 失败 · \(error.localizedDescription)")
            return .failure(error)
        } catch {
            RexLog.warn(.app, "弹幕: \(label) 异常 · \(error.localizedDescription)")
            return .failure(.requestFailed(error.localizedDescription))
        }
    }

    /// 测试接口连通性：请求搜索端点，返回可用的番剧结果数量（0 也代表接口可用）。
    static func testSource(_ rawAddress: String) async -> Result<Int, RexDanmakuError> {
        var value = rawAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return .failure(.requestFailed("接口地址为空")) }
        if !value.lowercased().hasPrefix("http") { value = "https://" + value }
        let creds = splitCredentials(value)
        let base = normalizedBase(creds.base)
        let path = "/api/v2/search/episodes"
        let url = base + path + "?anime=" + percentEncode("进击的巨人")
        do {
            let data = try await getJSON(urlString: url,
                                         headers: signedHeaders(appId: creds.appId, appSecret: creds.appSecret, path: path))
            guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  obj["animes"] != nil || obj["success"] != nil else {
                return .failure(.requestFailed("响应不是弹弹play 兼容接口"))
            }
            if let message = RexDanmakuParser.errorMessage(from: data), !message.isEmpty {
                return .failure(.requestFailed(message))
            }
            let episodes = RexDanmakuParser.parseEpisodes(from: data)
            return .success(episodes.count)
        } catch let error as RexDanmakuError {
            return .failure(error)
        } catch {
            return .failure(.requestFailed(error.localizedDescription))
        }
    }

    private static func fetch(from rawAPI: String,
                              title: String,
                              episodeName: String?,
                              episodeIndex: Int?) async throws -> RexDanmakuResult {
        let trimmed = rawAPI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RexDanmakuError.requestFailed("接口地址为空") }
        let label = hostLabel(trimmed)

        // 模板接口：地址里带 {title} / {episode} 占位符，直接返回弹幕 JSON
        if trimmed.contains("{title}") || trimmed.contains("{episode}") {
            let epNum = episodeNumber(episodeName: episodeName, episodeIndex: episodeIndex)
            var urlString = trimmed
                .replacingOccurrences(of: "{title}", with: percentEncode(title))
                .replacingOccurrences(of: "{episode}", with: String(epNum))
            if !urlString.lowercased().hasPrefix("http") { urlString = "https://" + urlString }
            let data = try await getJSON(urlString: urlString, headers: [:])
            guard let comments = RexDanmakuParser.parseComments(from: data) else {
                throw RexDanmakuError.requestFailed("响应不是弹幕格式")
            }
            return RexDanmakuResult(comments: comments, sourceLabel: label, episodeTitle: "\(title) 第\(epNum)集")
        }

        // 弹弹play 兼容接口：先搜番剧/剧集，再按 episodeId 拉弹幕
        let creds = splitCredentials(trimmed)
        let base = normalizedBase(creds.base)

        let searchPath = "/api/v2/search/episodes"
        let searchURL = base + searchPath + "?anime=" + percentEncode(title)
        let searchHeaders = signedHeaders(appId: creds.appId, appSecret: creds.appSecret, path: searchPath)
        let searchData = try await getJSON(urlString: searchURL, headers: searchHeaders)
        let episodes = RexDanmakuParser.parseEpisodes(from: searchData)
        guard let matched = matchEpisode(episodes, title: title, episodeName: episodeName, episodeIndex: episodeIndex) else {
            throw RexDanmakuError.noMatch(title)
        }

        let commentPath = "/api/v2/comment/\(matched.episodeId)"
        let commentURL = base + commentPath + "?withRelated=true"
        let commentHeaders = signedHeaders(appId: creds.appId, appSecret: creds.appSecret, path: commentPath)
        let commentData = try await getJSON(urlString: commentURL, headers: commentHeaders)
        guard let comments = RexDanmakuParser.parseComments(from: commentData) else {
            throw RexDanmakuError.requestFailed("响应不是弹幕格式")
        }
        return RexDanmakuResult(comments: comments,
                                sourceLabel: label,
                                episodeTitle: matched.episodeTitle.isEmpty ? matched.animeTitle : matched.episodeTitle)
    }

    // MARK: 网络

    private static func getJSON(urlString: String, headers: [String: String]) async throws -> Data {
        guard let url = URL(string: urlString) else { throw RexDanmakuError.requestFailed("地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        config.httpCookieStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RexDanmakuError.requestFailed("无 HTTP 响应") }
        if let message = RexDanmakuParser.errorMessage(from: data), !message.isEmpty {
            throw RexDanmakuError.requestFailed("HTTP \(http.statusCode) \(message)")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw RexDanmakuError.requestFailed("HTTP \(http.statusCode)（接口需要鉴权，可在地址后附带 appId、appSecret 参数）")
            }
            throw RexDanmakuError.requestFailed("HTTP \(http.statusCode)")
        }
        return data
    }

    // MARK: 地址与鉴权

    /// 从接口地址里拆出 appId / appSecret（可选）：
    /// `https://api.dandanplay.net?appId=xxx&appSecret=yyy`
    private static func splitCredentials(_ raw: String) -> (base: String, appId: String?, appSecret: String?) {
        var value = raw
        if !value.lowercased().hasPrefix("http") { value = "https://" + value }
        guard var comps = URLComponents(string: value) else { return (raw, nil, nil) }
        var appId: String?
        var appSecret: String?
        var remaining: [URLQueryItem] = []
        for item in comps.queryItems ?? [] {
            switch item.name.lowercased() {
            case "appid", "app_id":
                appId = item.value
            case "appsecret", "app_secret":
                appSecret = item.value
            default:
                remaining.append(item)
            }
        }
        comps.queryItems = remaining.isEmpty ? nil : remaining
        return (comps.string ?? raw, appId, appSecret)
    }

    private static func normalizedBase(_ raw: String) -> String {
        var base = raw
        while base.hasSuffix("/") { base.removeLast() }
        if base.lowercased().hasSuffix("/api/v2") {
            base = String(base.dropLast("/api/v2".count))
        }
        return base
    }

    /// 弹弹play 签名：X-AppId / X-Timestamp / X-Signature = base64(sha256(AppId + Timestamp + Path + AppSecret))
    private static func signedHeaders(appId: String?, appSecret: String?, path: String) -> [String: String] {
        guard let appId = appId, !appId.isEmpty,
              let appSecret = appSecret, !appSecret.isEmpty else { return [:] }
        let timestamp = String(Int(Date().timeIntervalSince1970))
        let raw = appId + timestamp + path + appSecret
        let digest = SHA256.hash(data: Data(raw.utf8))
        let signature = Data(digest).base64EncodedString()
        return [
            "X-AppId": appId,
            "X-Timestamp": timestamp,
            "X-Signature": signature
        ]
    }

    private static func percentEncode(_ text: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    private static func hostLabel(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.lowercased().hasPrefix("http") { value = "https://" + value }
        return URL(string: value)?.host ?? raw
    }

    // MARK: 剧集匹配

    private static func episodeNumber(episodeName: String?, episodeIndex: Int?) -> Int {
        if let name = episodeName, let n = RexEpisodeNumber.parse(name) { return n }
        if let idx = episodeIndex { return idx + 1 }
        return 1
    }

    private static func matchEpisode(_ episodes: [RexDanmakuEpisode],
                                     title: String,
                                     episodeName: String?,
                                     episodeIndex: Int?) -> RexDanmakuEpisode? {
        guard !episodes.isEmpty else { return nil }
        let target = RexTitleMatcher.normalize(title)
        let targetEp = episodeNumber(episodeName: episodeName, episodeIndex: episodeIndex)
        let normEpisodeName = (episodeName ?? "").isEmpty ? "" : RexTitleMatcher.normalize(episodeName ?? "")

        let groups = Dictionary(grouping: episodes) { RexTitleMatcher.normalize($0.animeTitle) }

        func episodeScore(_ group: [RexDanmakuEpisode]) -> Int {
            if group.contains(where: { ep in
                guard let n = RexEpisodeNumber.parse(ep.episodeTitle) else { return false }
                return n == targetEp
            }) { return 2 }
            if !normEpisodeName.isEmpty,
               group.contains(where: { RexTitleMatcher.normalize($0.episodeTitle).contains(normEpisodeName) }) { return 2 }
            if let idx = episodeIndex, group.indices.contains(idx) { return 1 }
            return 0
        }

        /// TV / 动画优先，电影其次，未知类型居中
        func typeScore(_ group: [RexDanmakuEpisode]) -> Int {
            let types = group.map { $0.animeType.lowercased() }
            if types.contains(where: { $0.contains("tv") || $0.contains("动画") || $0.contains("动漫") || $0.contains("series") || $0.contains("电视剧") }) { return 2 }
            if types.contains(where: { $0.contains("movie") || $0.contains("电影") || $0.contains("剧场") }) { return 0 }
            return 1
        }

        var best: (key: String, title: Int, type: Int, episode: Int)?
        for (key, group) in groups {
            let candidate = (key: key,
                             title: score(key, target: target),
                             type: typeScore(group),
                             episode: episodeScore(group))
            guard let current = best else {
                best = candidate
                continue
            }
            if candidate.title != current.title {
                if candidate.title > current.title { best = candidate }
            } else if candidate.type != current.type {
                if candidate.type > current.type { best = candidate }
            } else if candidate.episode > current.episode {
                best = candidate
            }
        }

        guard let chosen = best, let group = groups[chosen.key] else { return nil }
        if chosen.title == 0 && groups.count > 1 { return nil }
        let candidates = group

        // 再按集数匹配
        if let exact = candidates.first(where: { ep in
            guard let n = RexEpisodeNumber.parse(ep.episodeTitle) else { return false }
            return n == targetEp
        }) {
            return exact
        }
        if !normEpisodeName.isEmpty,
           let byName = candidates.first(where: { RexTitleMatcher.normalize($0.episodeTitle).contains(normEpisodeName) }) {
            return byName
        }
        if let idx = episodeIndex, candidates.indices.contains(idx) {
            return candidates[idx]
        }
        return candidates.first
    }

    private static func score(_ candidate: String, target: String) -> Int {
        guard !candidate.isEmpty, !target.isEmpty else { return 0 }
        if candidate == target { return 3 }
        if candidate.contains(target) || target.contains(candidate) { return 2 }
        let cn = RexTitleMatcher.normalize(RexTitleMatcher.baseTitle(candidate))
        let tn = RexTitleMatcher.normalize(RexTitleMatcher.baseTitle(target))
        if !cn.isEmpty, !tn.isEmpty, cn == tn || cn.contains(tn) || tn.contains(cn) { return 1 }
        return 0
    }
}
