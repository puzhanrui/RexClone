import Foundation

struct CatSourceEpisode: Identifiable, Hashable {
    let id: String
    let name: String
    let url: String
}

struct CatSourceHit: Identifiable, Hashable {
    let id: String
    let sourceName: String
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
}

/// 猫源（CatPaw bundle）里内嵌的是 MacCMS 采集接口。
/// 这里从猫源 JS 里提取 provide/vod 接口，直接按 MacCMS JSON 协议搜索和取播放地址。
final class CatSourceService {
    static let shared = CatSourceService()

    private var endpointCache: [String: [String]] = [:]
    private let lock = NSLock()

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

    private static func fetch(_ url: URL, auth: String?) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue(ua, forHTTPHeaderField: "User-Agent")
        if let auth = auth {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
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
        return Array(out.prefix(8))
    }

    func endpoints(for resource: RexResource) async -> [String] {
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
        guard let (_, auth) = Self.splitCredentials(resource.address),
              let jsURL = URL(string: jsString),
              let data = try? await Self.fetch(jsURL, auth: auth) else {
            return []
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        let found = Self.extractMacCMSURLs(from: text)
        lock.lock()
        endpointCache[jsString] = found
        lock.unlock()
        return found
    }

    // MARK: - 搜索 / 详情

    func search(_ query: String) async -> [CatSourceHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let cats: [RexResource] = await MainActor.run {
            RexResourceStore.shared.resources.filter { $0.kind == .catSource }
        }
        guard !cats.isEmpty else { return [] }
        var hits: [CatSourceHit] = []
        for resource in cats {
            let eps = await endpoints(for: resource)
            for endpoint in eps {
                guard let list = await fetchList(endpoint: endpoint, query: q) else { continue }
                hits.append(contentsOf: list.map { makeHit($0, sourceName: resource.name, endpoint: endpoint) })
            }
        }
        var seen = Set<String>()
        var unique: [CatSourceHit] = []
        for h in hits where seen.insert(h.id).inserted { unique.append(h) }
        let lower = q.lowercased()
        return unique.sorted { a, b in
            let ae = a.title.lowercased() == lower
            let be = b.title.lowercased() == lower
            if ae != be { return ae }
            if a.episodeCount != b.episodeCount { return a.episodeCount > b.episodeCount }
            return a.title < b.title
        }
    }

    func hits(forTitle title: String) async -> [CatSourceHit] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let all = await search(q)
        let lower = q.lowercased()
        let exact = all.filter { $0.title.lowercased() == lower }
        if !exact.isEmpty { return exact }
        return all.filter { $0.title.lowercased().contains(lower) || lower.contains($0.title.lowercased()) }
    }

    private func fetchList(endpoint: String, query: String) async -> [[String: Any]]? {
        var comps = URLComponents(string: endpoint)
        var items = comps?.queryItems ?? []
        items.append(contentsOf: [
            URLQueryItem(name: "ac", value: "videolist"),
            URLQueryItem(name: "wd", value: query)
        ])
        comps?.queryItems = items
        guard let url = comps?.url, let data = try? await Self.fetch(url, auth: nil) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard let list = json["list"] as? [[String: Any]] else { return nil }
        return list
    }

    private func makeHit(_ dict: [String: Any], sourceName: String, endpoint: String) -> CatSourceHit {
        func str(_ key: String) -> String {
            if let v = dict[key] as? String { return v.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let v = dict[key] as? NSNumber { return v.stringValue }
            return ""
        }
        let vodID = str("vod_id")
        let title = str("vod_name")
        let playURL = str("vod_play_url")
        let playFrom = str("vod_play_from")
        let groups = Self.parsePlayGroups(playURL: playURL, playFrom: playFrom, vodID: vodID)
        let best = groups.max(by: { Self.rank($0.episodes) < Self.rank($1.episodes) })
        let content = Self.cleanHTML(str("vod_content"))
        return CatSourceHit(
            id: "\(sourceName)|\(endpoint)|\(vodID)|\(title)",
            sourceName: sourceName,
            endpoint: endpoint,
            vodID: vodID,
            title: title,
            pic: str("vod_pic"),
            year: str("vod_year"),
            genre: str("vod_class"),
            remarks: str("vod_remarks"),
            actor: str("vod_actor"),
            director: str("vod_director"),
            content: content,
            playFrom: best?.name ?? playFrom,
            episodes: best?.episodes ?? []
        )
    }

    private static func rank(_ eps: [CatSourceEpisode]) -> Int {
        let m3u8 = eps.filter { $0.url.lowercased().contains(".m3u8") }.count
        return m3u8 * 100000 + eps.count
    }

    static func parsePlayGroups(playURL: String, playFrom: String, vodID: String) -> [(name: String, episodes: [CatSourceEpisode])] {
        let froms = playFrom.components(separatedBy: "$$$")
        let urlGroups = playURL.components(separatedBy: "$$$")
        var groups: [(name: String, episodes: [CatSourceEpisode])] = []
        for (gi, group) in urlGroups.enumerated() {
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
                guard url.lowercased().hasPrefix("http") else { continue }
                eps.append(CatSourceEpisode(id: "\(vodID)-\(gi)-\(ei)", name: name.isEmpty ? "第\(ei + 1)集" : name, url: url))
            }
            let fromName = froms.indices.contains(gi) ? froms[gi] : "线路\(gi + 1)"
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
