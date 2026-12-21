import Foundation

// MARK: - TMDB 配置

/// TMDB API 配置（UserDefaults 持久化）。
/// 注意：`rex.tmdb.key` 与模块 JS 桥接的 `__nativeTmdbKey` 使用同一个键，
/// 在这里保存后，订阅模块脚本里读取到的就是同一个 Key。
enum RexTMDBConfig {
    static let keyDefaultsKey = "rex.tmdb.key"
    static let hostDefaultsKey = "rex.tmdb.host"
    static let imageProxyDefaultsKey = "rex.tmdb.imageProxy"
    static let defaultHost = "https://api.themoviedb.org"

    static var apiKey: String {
        (UserDefaults.standard.string(forKey: keyDefaultsKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var host: String {
        let raw = (UserDefaults.standard.string(forKey: hostDefaultsKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalizeHost(raw)
    }

    static var imageProxyEnabled: Bool {
        UserDefaults.standard.bool(forKey: imageProxyDefaultsKey)
    }

    static var isConfigured: Bool { !apiKey.isEmpty }

    /// 以 `eyJ` 开头的长字符串视为 TMDB v4 Read Access Token（走 Bearer 头），否则按 v3 API Key 处理
    static var usesBearerToken: Bool {
        let key = apiKey
        return key.hasPrefix("eyJ") && key.count > 40
    }

    static var maskedKey: String {
        let key = apiKey
        guard !key.isEmpty else { return "" }
        if key.count <= 8 { return String(repeating: "•", count: key.count) }
        return String(key.prefix(4)) + "••••••" + String(key.suffix(4))
    }

    static func normalizeHost(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return defaultHost }
        if !s.contains("://") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    static func save(key: String, host: String, imageProxy: Bool) {
        let defaults = UserDefaults.standard
        defaults.set(key.trimmingCharacters(in: .whitespacesAndNewlines), forKey: keyDefaultsKey)
        defaults.set(normalizeHost(host), forKey: hostDefaultsKey)
        defaults.set(imageProxy, forKey: imageProxyDefaultsKey)
    }

    static func setImageProxy(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: imageProxyDefaultsKey)
    }

    static func clear() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: keyDefaultsKey)
        defaults.removeObject(forKey: hostDefaultsKey)
        defaults.removeObject(forKey: imageProxyDefaultsKey)
    }
}

// MARK: - 错误

enum RexTMDBError: LocalizedError {
    case notConfigured
    case unreachable
    case rejected(Int)
    case invalidResponse
    case http(Int)
    case decoding

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "尚未配置 TMDB API Key"
        case .unreachable:
            return "无法连接到该 API 地址（DNS 解析、连接超时或 TLS 握手失败），请求没有得到服务器响应。中国大陆网络直连 api.themoviedb.org 可能不通，请检查网络或代理，或改填可访问的 API 地址。"
        case .rejected(let code):
            return "已连接到服务器，但请求被拒绝（HTTP \(code)）。请检查 API Key 与 API 地址是否正确。"
        case .invalidResponse:
            return "已连接到服务器，但返回的不是 TMDB 接口数据。请检查 API 地址是否正确。"
        case .http(let code):
            return "TMDB 请求失败（HTTP \(code)）"
        case .decoding:
            return "TMDB 数据解析失败"
        }
    }
}

// MARK: - 列表条目

struct RexTMDBItem: Identifiable, Hashable {
    let mediaType: String   // "movie" / "tv"
    let tmdbID: Int
    let title: String
    let originalTitle: String
    let year: String
    let posterPath: String?
    let backdropPath: String?
    let overview: String
    let voteAverage: Double
    let genreIDs: [Int]
    /// 完整发行/首播日期（YYYY-MM-DD）；列表页卡片副标题显示日期用
    var dateText: String = ""

    var id: String { "\(mediaType):\(tmdbID)" }
    var displayDate: String { dateText.isEmpty ? yearText : dateText }
    var isSeries: Bool { mediaType == "tv" }
    var posterURL: String? { RexTMDBService.imageURL(path: posterPath, size: "w500") }
    /// 详情页大封面使用 original，避免 3x 屏幕上发虚
    var posterLargeURL: String? { RexTMDBService.imageURL(path: posterPath, size: "original") ?? posterURL }
    var backdropURL: String? { RexTMDBService.imageURL(path: backdropPath, size: "w1280") }
    /// 全屏轮播 / 详情页背景使用 original，竖屏裁切后仍然清晰
    var backdropLargeURL: String? { RexTMDBService.imageURL(path: backdropPath, size: "original") ?? backdropURL }
    var scoreText: String? { voteAverage > 0 ? String(format: "%.1f", voteAverage) : nil }
    var yearText: String { year.isEmpty ? "—" : year }
    var metaLine: String { [isSeries ? "剧集" : "电影", yearText].joined(separator: " · ") }
    /// TMDB 只返回 genre_ids，这里映射成中文分类名（搜索页筛选 / 卡片副标题用）
    var genreNames: [String] { RexTMDBService.genreNames(ids: genreIDs, mediaType: mediaType) }
}

// MARK: - 人物（搜索页默认页「人物」横滑，/3/person/popular）

struct RexTMDBPerson: Identifiable, Hashable {
    let id: Int
    let name: String
    let profilePath: String?
    let department: String

    var profileURL: String? { RexTMDBService.imageURL(path: profilePath, size: "w185") }

    var roleText: String {
        switch department {
        case "Acting": return "演员"
        case "Directing": return "导演"
        case "Writing": return "编剧"
        case "Production": return "制片"
        case "Sound": return "音乐"
        case "Camera": return "摄影"
        default: return "演员"
        }
    }
}

struct RexTMDBPersonRaw: Decodable {
    let id: Int
    let name: String?
    let profilePath: String?
    let knownForDepartment: String?
}

struct RexTMDBPersonList: Decodable {
    let results: [RexTMDBPersonRaw]
}

// MARK: - 预告片（/movie/{id}/videos、/tv/{id}/videos）

struct RexTMDBVideo: Decodable, Hashable {
    let key: String
    let site: String
    let type: String?
    let name: String?
    let official: Bool?
}

struct RexTMDBVideoList: Decodable {
    let results: [RexTMDBVideo]
}

/// 发现页轮播停留后静音自动播放的预告片
struct RexHeroTrailer: Hashable {
    let site: String
    let key: String
    /// IMDb 视频 CDN 的 MP4 直链：用 AVPlayer 静音循环，不受 YouTube 访问限制
    let mp4URL: URL?
    let title: String?
    /// 选中的画质说明（如 "1080p"），用于日志排查
    let quality: String?

    init(site: String, key: String, mp4URL: URL? = nil, title: String? = nil, quality: String? = nil) {
        self.site = site
        self.key = key
        self.mp4URL = mp4URL
        self.title = title
        self.quality = quality
    }

    var id: String {
        if let mp4 = mp4URL?.absoluteString { return "mp4:\(mp4)" }
        return "\(site.lowercased()):\(key)"
    }

    var hasEmbed: Bool { embedURL != nil }

    var embedURL: URL? {
        switch site.lowercased() {
        case "youtube":
            let encoded = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? key
            return URL(string: "https://www.youtube.com/embed/\(encoded)?autoplay=1&mute=1&controls=0&loop=1&playlist=\(encoded)&playsinline=1&modestbranding=1&rel=0&iv_load_policy=3&disablekb=1&fs=0&enablejsapi=1")
        case "vimeo":
            return URL(string: "https://player.vimeo.com/video/\(key)?autoplay=1&muted=1&loop=1&background=1")
        default:
            return nil
        }
    }
}

struct RexTMDBRawItem: Decodable {
    let id: Int
    let mediaType: String?
    let title: String?
    let name: String?
    let originalTitle: String?
    let originalName: String?
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: String?
    let firstAirDate: String?
    let overview: String?
    let voteAverage: Double?
    let genreIds: [Int]?

    var resolvedType: String? {
        if let t = mediaType {
            return (t == "movie" || t == "tv") ? t : nil
        }
        if title != nil { return "movie" }
        if name != nil { return "tv" }
        return nil
    }

    var asItem: RexTMDBItem? {
        guard let type = resolvedType else { return nil }
        let nameValue = (title ?? name ?? originalTitle ?? originalName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nameValue.isEmpty else { return nil }
        let date = releaseDate ?? firstAirDate ?? ""
        return RexTMDBItem(
            mediaType: type,
            tmdbID: id,
            title: nameValue,
            originalTitle: originalTitle ?? originalName ?? "",
            year: String(date.prefix(4)),
            posterPath: posterPath,
            backdropPath: backdropPath,
            overview: overview ?? "",
            voteAverage: voteAverage ?? 0,
            genreIDs: genreIds ?? [],
            dateText: date
        )
    }
}

struct RexTMDBRawList: Decodable {
    let results: [RexTMDBRawItem]
}

// MARK: - 详情

struct RexTMDBGenre: Decodable, Hashable {
    let id: Int?
    let name: String
}

struct RexTMDBCast: Decodable, Identifiable {
    let id: Int?
    let name: String
    let character: String?
    let profilePath: String?

    var profileURL: String? { RexTMDBService.imageURL(path: profilePath, size: "w185") }
}

struct RexTMDBCredits: Decodable {
    let cast: [RexTMDBCast]?
}

struct RexTMDBRecommendations: Decodable {
    let results: [RexTMDBRawItem]?
}

struct RexTMDBSeasonEpisode: Decodable {
    let episodeNumber: Int?
    let name: String?
    let stillPath: String?
    let airDate: String?
    let runtime: Int?
}

struct RexTMDBSeasonDetail: Decodable {
    let episodes: [RexTMDBSeasonEpisode]?
}

struct RexTMDBSeasonSummary: Decodable {
    let seasonNumber: Int?
    let episodeCount: Int?
}

/// 已解析的 TMDB 分集信息：集名、剧照、播出日期、时长
struct RexTMDBEpisodeInfo: Hashable {
    let number: Int
    let name: String
    let stillURL: String?
    let airDate: String?
    let runtime: Int?
}

struct RexTMDBDetail: Decodable {
    let id: Int
    let title: String?
    let name: String?
    let originalTitle: String?
    let originalName: String?
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: String?
    let firstAirDate: String?
    let runtime: Int?
    let episodeRunTime: [Int]?
    let numberOfSeasons: Int?
    let numberOfEpisodes: Int?
    let seasons: [RexTMDBSeasonSummary]?
    let voteAverage: Double?
    let genres: [RexTMDBGenre]?
    let credits: RexTMDBCredits?
    let recommendations: RexTMDBRecommendations?

    var displayTitle: String {
        let v = (title ?? name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? "未命名" : v
    }

    var originalNameText: String {
        let v = (originalTitle ?? originalName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v == displayTitle ? "" : v
    }

    var year: String { String((releaseDate ?? firstAirDate ?? "").prefix(4)) }

    var runtimeMinutes: Int? {
        if let r = runtime, r > 0 { return r }
        if let r = episodeRunTime?.first, r > 0 { return r }
        return nil
    }

    var genreLine: String {
        (genres ?? []).map { $0.name }.filter { !$0.isEmpty }.joined(separator: " / ")
    }

    var scoreText: String? {
        guard let v = voteAverage, v > 0 else { return nil }
        return String(format: "%.1f", v)
    }

    var recommendationItems: [RexTMDBItem] {
        (recommendations?.results ?? []).compactMap { $0.asItem }
    }
}

// MARK: - 服务

enum RexTMDBService {
    static let language = "zh-CN"

    // MARK: 请求

    private static func request(
        path: String,
        query: [URLQueryItem] = [],
        host: String? = nil,
        key: String? = nil
    ) async throws -> Data {
        let keyValue = (key ?? RexTMDBConfig.apiKey).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyValue.isEmpty else { throw RexTMDBError.notConfigured }
        let base = RexTMDBConfig.normalizeHost(host ?? RexTMDBConfig.host)
        guard var comps = URLComponents(string: base + path) else { throw RexTMDBError.invalidResponse }
        var items = query
        let bearer = keyValue.hasPrefix("eyJ") && keyValue.count > 40
        if !bearer {
            items.append(URLQueryItem(name: "api_key", value: keyValue))
        }
        if !items.isEmpty { comps.queryItems = items }
        guard let url = comps.url else { throw RexTMDBError.invalidResponse }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        if bearer {
            req.setValue("Bearer \(keyValue)", forHTTPHeaderField: "Authorization")
        }
        req.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw RexTMDBError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw RexTMDBError.invalidResponse }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw RexTMDBError.rejected(http.statusCode)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw RexTMDBError.http(http.statusCode)
        }
        return data
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw RexTMDBError.decoding
        }
    }

    // MARK: 配置校验

    /// 校验 API 地址与 Key：请求 /3/configuration 并确认返回 TMDB 结构（包含 images 字段）
    static func testConnection(key: String, host: String) async throws {
        let data = try await request(path: "/3/configuration", host: host, key: key)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              obj["images"] != nil else {
            throw RexTMDBError.invalidResponse
        }
    }

    // MARK: 发现/搜索

    static func search(_ query: String, page: Int = 1) async throws -> [RexTMDBItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let data = try await request(path: "/3/search/multi", query: [
            URLQueryItem(name: "query", value: q),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "page", value: String(page))
        ])
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    static func trending() async throws -> [RexTMDBItem] {
        let data = try await request(path: "/3/trending/all/week", query: [
            URLQueryItem(name: "language", value: language)
        ])
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    /// 发现页顶部轮播的每日热榜（电影 + 剧集），由 RexDiscoverHeroStore 按天缓存
    static func heroTrending() async throws -> [RexTMDBItem] {
        let data = try await request(path: "/3/trending/all/day", query: [
            URLQueryItem(name: "language", value: language)
        ])
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    static func popularMovies(page: Int = 1) async throws -> [RexTMDBItem] {
        let data = try await request(path: "/3/movie/popular", query: [
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "page", value: String(max(1, page)))
        ])
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    static func popularTV(page: Int = 1) async throws -> [RexTMDBItem] {
        let data = try await request(path: "/3/tv/popular", query: [
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "page", value: String(max(1, page)))
        ])
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    /// 搜索页默认页「人物」横滑：TMDB 热门人物（带头像与职业）
    static func popularPeople(page: Int = 1) async throws -> [RexTMDBPerson] {
        let data = try await request(path: "/3/person/popular", query: [
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "page", value: String(max(1, page)))
        ])
        let decoded = try decode(RexTMDBPersonList.self, from: data)
        return decoded.results.compactMap { raw in
            let name = (raw.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return RexTMDBPerson(
                id: raw.id,
                name: name,
                profilePath: raw.profilePath,
                department: raw.knownForDepartment ?? ""
            )
        }
    }

    // MARK: 分类映射（TMDB genre_ids → 中文分类名）

    static let movieGenreNames: [Int: String] = [
        28: "动作", 12: "冒险", 16: "动画", 35: "喜剧", 80: "犯罪", 99: "纪录", 18: "剧情",
        10751: "家庭", 14: "奇幻", 36: "历史", 27: "恐怖", 10402: "音乐", 9648: "悬疑",
        10749: "爱情", 878: "科幻", 10770: "电视电影", 53: "惊悚", 10752: "战争", 37: "西部"
    ]

    static let tvGenreNames: [Int: String] = [
        10759: "动作冒险", 16: "动画", 35: "喜剧", 80: "犯罪", 99: "纪录", 18: "剧情",
        10751: "家庭", 10762: "儿童", 9648: "悬疑", 10763: "新闻", 10764: "真人秀",
        10765: "科幻奇幻", 10766: "肥皂剧", 10767: "谈话", 10768: "战争政治", 37: "西部"
    ]

    /// 全部可用分类名（筛选菜单用，保持稳定顺序）
    static let allGenreNames: [String] = [
        "动作", "冒险", "动作冒险", "动画", "喜剧", "犯罪", "纪录", "剧情", "家庭", "奇幻",
        "历史", "恐怖", "音乐", "悬疑", "爱情", "科幻", "科幻奇幻", "电视电影", "惊悚",
        "战争", "战争政治", "西部", "儿童", "新闻", "真人秀", "肥皂剧", "谈话"
    ]

    static func genreNames(ids: [Int], mediaType: String) -> [String] {
        let table = mediaType == "tv" ? tvGenreNames : movieGenreNames
        var out: [String] = []
        for id in ids {
            if let name = table[id] ?? movieGenreNames[id] ?? tvGenreNames[id], !out.contains(name) {
                out.append(name)
            }
        }
        return out
    }

    static func detail(mediaType: String, id: Int) async throws -> RexTMDBDetail {
        let data = try await request(path: "/3/\(mediaType)/\(id)", query: [
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "append_to_response", value: "credits,recommendations")
        ])
        return try decode(RexTMDBDetail.self, from: data)
    }

    // MARK: 分集信息（剧照 / 集名 / 日期 / 时长）

    private static let seasonStillLock = NSLock()
    private static var seasonEpisodeCache: [String: [RexTMDBEpisodeInfo]] = [:]

    /// 拉取 TMDB 某一季的全部分集（集名、still_path 剧照 w780、播出日期、时长）。
    /// 按 host|key|tvID|season 缓存，失败时返回空数组。
    static func seasonEpisodes(tvID: Int, seasonNumber: Int) async -> [RexTMDBEpisodeInfo] {
        guard RexTMDBConfig.isConfigured, tvID > 0, seasonNumber > 0 else { return [] }
        let cacheKey = "\(RexTMDBConfig.host)|\(RexTMDBConfig.maskedKey)|\(tvID)|\(seasonNumber)"
        seasonStillLock.lock()
        let cached = seasonEpisodeCache[cacheKey]
        seasonStillLock.unlock()
        if let cached = cached { return cached }

        guard let data = try? await request(path: "/3/tv/\(tvID)/season/\(seasonNumber)", query: [
            URLQueryItem(name: "language", value: language)
        ]),
        let decoded = try? decode(RexTMDBSeasonDetail.self, from: data),
        let rawEpisodes = decoded.episodes else { return [] }

        var list: [RexTMDBEpisodeInfo] = []
        for ep in rawEpisodes {
            guard let number = ep.episodeNumber, number > 0 else { continue }
            let name = (ep.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let still = imageURL(path: ep.stillPath, size: "w780")
            let air = (ep.airDate ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            list.append(RexTMDBEpisodeInfo(
                number: number,
                name: name,
                stillURL: still,
                airDate: air.isEmpty ? nil : air,
                runtime: (ep.runtime ?? 0) > 0 ? ep.runtime : nil
            ))
        }
        if !list.isEmpty {
            seasonStillLock.lock()
            seasonEpisodeCache[cacheKey] = list
            seasonStillLock.unlock()
        }
        return list
    }

    // MARK: 目录条目的封面 / 背景查找

    struct ArtworkLookup {
        let tmdbID: Int
        let mediaType: String
        let title: String
        let posterURL: String?
        let posterLargeURL: String?
        let backdropURL: String?
    }

    private static let lookupLock = NSLock()
    private static var lookupCache: [String: ArtworkLookup] = [:]

    /// 用片名在 TMDB 搜索最匹配的一部，拿到 poster_path / backdrop_path 并拼成
    /// 封面 w500、背景 w1280 的地址；未配置 / 网络失败 / 无结果返回 nil，调用方回退本地图。
    static func lookupArtwork(title: String, originalTitle: String? = nil) async -> ArtworkLookup? {
        guard RexTMDBConfig.isConfigured else { return nil }
        let norm = RexTitleMatcher.normalize(title)
        guard norm.count >= 2 else { return nil }
        let origNorm = RexTitleMatcher.normalize(originalTitle ?? "")
        let cacheKey = "\(RexTMDBConfig.host)|\(RexTMDBConfig.maskedKey)|\(norm)|\(origNorm)"
        lookupLock.lock()
        let cached = lookupCache[cacheKey]
        lookupLock.unlock()
        if let cached = cached { return cached }

        let hasBackdrop: (RexTMDBItem) -> Bool = { !($0.backdropPath ?? "").isEmpty }
        for q in searchQueries(title: title, originalTitle: originalTitle) {
            guard let results = try? await search(q), !results.isEmpty else { continue }
            let exact = results.filter { item in
                let t = RexTitleMatcher.normalize(item.title)
                let o = RexTitleMatcher.normalize(item.originalTitle)
                return t == norm || (origNorm.count >= 2 && (o == origNorm || t == origNorm))
            }
            // 非精确同名时只接受标题互相包含的候选（例如「斗破苍穹年番」→「斗破苍穹」），
            // 不再随手拿一个带背景图但完全无关的条目
            let loose = results.filter { item in
                let t = RexTitleMatcher.normalize(item.title)
                let o = RexTitleMatcher.normalize(item.originalTitle)
                guard !t.isEmpty else { return false }
                if t.contains(norm) || norm.contains(t) { return true }
                return origNorm.count >= 2 && (o.contains(origNorm) || origNorm.contains(o))
            }
            let pool = !exact.isEmpty ? exact : loose
            guard !pool.isEmpty else { continue }
            let chosen: RexTMDBItem
            if !exact.isEmpty {
                chosen = exact.first(where: hasBackdrop) ?? exact[0]
            } else {
                // 动画 / 年番在 TMDB 上常只有剧集条目，非精确匹配时优先选 tv
                chosen = pool.first(where: { $0.mediaType == "tv" && hasBackdrop($0) })
                    ?? pool.first(where: hasBackdrop)
                    ?? pool.first(where: { $0.mediaType == "tv" })
                    ?? pool[0]
            }
            let result = ArtworkLookup(
                tmdbID: chosen.tmdbID,
                mediaType: chosen.mediaType,
                title: chosen.title,
                posterURL: chosen.posterURL,
                posterLargeURL: chosen.posterLargeURL,
                backdropURL: chosen.backdropLargeURL ?? chosen.backdropURL
            )
            lookupLock.lock()
            if lookupCache.count > 120 { lookupCache.removeAll() }
            lookupCache[cacheKey] = result
            lookupLock.unlock()
            return result
        }
        return nil
    }

    /// 片名查询列表：原始标题、原名，以及去掉画质 / 集数 / 年份后缀后的标题
    private static func searchQueries(title: String, originalTitle: String?) -> [String] {
        var out: [String] = []
        func add(_ raw: String) {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            if !out.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) { out.append(t) }
        }
        add(title)
        if let o = originalTitle, !o.isEmpty, RexTitleMatcher.normalize(o) != RexTitleMatcher.normalize(title) {
            add(o)
        }
        let cleaned = cleanTitleForSearch(title)
        if cleaned != title, RexTitleMatcher.normalize(cleaned) != RexTitleMatcher.normalize(title) {
            add(cleaned)
        }
        return out
    }

    private static func cleanTitleForSearch(_ raw: String) -> String {
        var s = raw
        let patterns = [
            "\\s*[（(]\\s*(?:19|20)\\d{2}\\s*[)）]",
            "\\s*[\\[【]\\s*(?:19|20)\\d{2}\\s*[\\]】]",
            "\\s*(?:4K|2160P|1080P|720P|HD|BD|TC|TS|国语|粤语|国粤|中字|中文字幕|双语|完结|全集|TV版|动画版)",
            "\\s*(?:更新至|更新到|连载至|全)\\s*第?\\s*\\d+\\s*集.*$",
            "\\s*第\\s*[0-9一二三四五六七八九十]+\\s*季\\s*$"
        ]
        for p in patterns {
            s = s.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 预告片

    private static let trailerCacheLock = NSLock()
    private static var trailerCache: [String: RexHeroTrailer] = [:]

    /// 取当前影片最合适的预告片：优先 IMDb 视频 CDN 的 MP4 直链（AVPlayer 静音循环，国内网络也可播），
    /// 同时并行取 TMDB 的 YouTube/Vimeo 作为占位/回退
    static func bestTrailer(mediaType: String, id: Int) async -> RexHeroTrailer? {
        guard RexTMDBConfig.isConfigured else { return nil }
        let cacheKey = "\(RexTMDBConfig.host)|\(RexTMDBConfig.maskedKey)|\(mediaType):\(id)"
        trailerCacheLock.lock()
        let cached = trailerCache[cacheKey]
        trailerCacheLock.unlock()
        if let cached = cached { return cached }

        async let imdbTask = imdbTrailerMP4(mediaType: mediaType, id: id)
        async let embedTask = tmdbEmbedTrailer(mediaType: mediaType, id: id)
        let imdb = await imdbTask
        let embed = await embedTask

        let picked: RexHeroTrailer?
        if let imdb = imdb {
            picked = RexHeroTrailer(
                site: embed?.site ?? "imdb",
                key: embed?.key ?? "",
                mp4URL: imdb.url,
                title: imdb.title,
                quality: imdb.quality
            )
        } else {
            picked = embed
        }
        guard let result = picked else { return nil }

        trailerCacheLock.lock()
        if trailerCache.count > 200 { trailerCache.removeAll() }
        trailerCache[cacheKey] = result
        trailerCacheLock.unlock()
        return result
    }

    /// TMDB 官方视频列表里的 YouTube / Vimeo 预告片（作为内嵌回退）
    private static func tmdbEmbedTrailer(mediaType: String, id: Int) async -> RexHeroTrailer? {
        var languages = [language, "en-US"]
        if language == "en-US" { languages = ["en-US"] }
        for lang in languages {
            guard let data = try? await request(path: "/3/\(mediaType)/\(id)/videos", query: [
                URLQueryItem(name: "language", value: lang)
            ]) else { continue }
            guard let decoded = try? decode(RexTMDBVideoList.self, from: data) else { continue }
            guard let picked = pickTrailer(from: decoded.results) else { continue }
            return picked
        }
        return nil
    }

    private static func pickTrailer(from videos: [RexTMDBVideo]) -> RexHeroTrailer? {
        let playable = videos.filter { video in
            let site = video.site.lowercased()
            return (site == "youtube" || site == "vimeo") && !video.key.isEmpty
        }
        guard !playable.isEmpty else { return nil }
        func rank(_ video: RexTMDBVideo) -> Int {
            switch (video.type ?? "").lowercased() {
            case "trailer": return 0
            case "teaser": return 1
            case "clip": return 2
            case "featurette": return 3
            default: return 4
            }
        }
        let sorted = playable.sorted { a, b in
            let ra = rank(a)
            let rb = rank(b)
            if ra != rb { return ra < rb }
            let oa = a.official ?? false
            let ob = b.official ?? false
            if oa != ob { return oa }
            if a.site.lowercased() != b.site.lowercased() {
                return a.site.lowercased() == "youtube"
            }
            return false
        }
        guard let best = sorted.first else { return nil }
        return RexHeroTrailer(site: best.site, key: best.key)
    }

    // MARK: IMDb 预告片直链

    private struct RexTMDBExternalIDs: Decodable {
        let imdbId: String?
    }

    private struct IMDbVideoEnvelope: Decodable {
        let data: IMDbVideoData?
    }

    private struct IMDbVideoData: Decodable {
        let title: IMDbVideoTitle?
    }

    private struct IMDbVideoTitle: Decodable {
        let primaryVideos: IMDbVideoConnection?
    }

    private struct IMDbVideoConnection: Decodable {
        let edges: [IMDbVideoEdge]?
    }

    private struct IMDbVideoEdge: Decodable {
        let node: IMDbVideoNode?
    }

    private struct IMDbVideoNode: Decodable {
        let id: String?
        let name: IMDbLocalizedText?
        let contentType: IMDbContentType?
        let playbackURLs: [IMDbPlaybackURL]?
    }

    private struct IMDbLocalizedText: Decodable {
        let value: String?
    }

    private struct IMDbContentType: Decodable {
        let id: String?
    }

    private struct IMDbPlaybackURL: Decodable {
        let url: String?
    }

    /// TMDB external_ids 拿 IMDb id，再查 IMDb GraphQL 的 primaryVideos，取最高清预告片 MP4 直链
    private static func imdbTrailerMP4(mediaType: String, id: Int) async -> (url: URL, title: String?, quality: String)? {
        guard let extData = try? await request(path: "/3/\(mediaType)/\(id)/external_ids"),
              let ext = try? decode(RexTMDBExternalIDs.self, from: extData),
              let rawIMDb = ext.imdbId?.trimmingCharacters(in: .whitespacesAndNewlines),
              rawIMDb.hasPrefix("tt") else { return nil }
        let safeIMDb = rawIMDb.filter { $0.isLetter || $0.isNumber }
        guard !safeIMDb.isEmpty, let endpoint = URL(string: "https://api.graphql.imdb.com/") else { return nil }

        let query = "query { title(id: \"\(safeIMDb)\") { primaryVideos { edges { node { id name { value } contentType { id } playbackURLs { url } } } } } }"
        guard let body = try? JSONSerialization.data(withJSONObject: ["query": query]) else { return nil }
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("imdb-web-next", forHTTPHeaderField: "x-imdb-client-name")
        req.setValue("https://www.imdb.com", forHTTPHeaderField: "origin")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "accept-language")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        req.httpBody = body

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(IMDbVideoEnvelope.self, from: data) else { return nil }

        let nodes = (decoded.data?.title?.primaryVideos?.edges ?? []).compactMap { $0.node }
        guard !nodes.isEmpty else { return nil }
        func rank(_ node: IMDbVideoNode) -> Int {
            let type = (node.contentType?.id ?? "").lowercased()
            let name = (node.name?.value ?? "").lowercased()
            if type.contains("trailer") || name.contains("trailer") { return 0 }
            if type.contains("teaser") || name.contains("teaser") { return 1 }
            if type.contains("clip") || name.contains("clip") { return 2 }
            return 3
        }
        let sorted = nodes.sorted { rank($0) < rank($1) }
        for node in sorted {
            let mp4s = (node.playbackURLs ?? [])
                .compactMap { $0.url }
                .filter { raw in
                    guard let u = URL(string: raw) else { return false }
                    return u.pathExtension.lowercased() == "mp4"
                }
            guard !mp4s.isEmpty else { continue }
            // 新片源文件名带分辨率标记（如 _1080p / _720p / _270p / _480p），且列表末尾往往是 480p，不能直接取最后一个
            let hinted = mp4s.map { (raw: $0, height: resolutionHeight($0)) }
            if let best = hinted.max(by: { $0.height < $1.height }), best.height > 0,
               let url = URL(string: best.raw) {
                return (url, node.name?.value, "\(best.height)p")
            }
            // 老片源文件名无分辨率标记：并发 HEAD 比较 Content-Length，取体积最大（码率最高）的那个
            let bestIndex = await largestMP4Index(in: mp4s)
            if let url = URL(string: mp4s[bestIndex]) {
                return (url, node.name?.value, "最大文件 \(bestIndex + 1)/\(mp4s.count)")
            }
        }
        return nil
    }

    /// 从 MP4 文件名里解析分辨率标记（270p/480p/720p/1080p/2160p 等），没有则返回 0
    private static func resolutionHeight(_ raw: String) -> Int {
        let name = (URL(string: raw)?.lastPathComponent ?? raw).lowercased()
        for token in ["2160p", "1440p", "1080p", "720p", "540p", "480p", "360p", "270p"] {
            if name.contains(token) {
                return Int(token.dropLast()) ?? 0
            }
        }
        return 0
    }

    /// 文件名无分辨率标记时，并发 HEAD 取 Content-Length 最大的 MP4 下标；全部失败则回退列表最后一个
    private static func largestMP4Index(in mp4s: [String]) async -> Int {
        guard mp4s.count > 1 else { return 0 }
        let sizes = await withTaskGroup(of: (Int, Int64).self) { group -> [(Int, Int64)] in
            for (idx, raw) in mp4s.enumerated() {
                guard let url = URL(string: raw) else { continue }
                group.addTask {
                    var req = URLRequest(url: url)
                    req.httpMethod = "HEAD"
                    req.timeoutInterval = 5
                    guard let (_, resp) = try? await URLSession.shared.data(for: req),
                          let http = resp as? HTTPURLResponse,
                          (200..<300).contains(http.statusCode) else { return (idx, 0) }
                    return (idx, http.expectedContentLength)
                }
            }
            var out: [(Int, Int64)] = []
            for await item in group { out.append(item) }
            return out
        }
        let sorted = sizes.sorted { a, b in
            let sa = max(0, a.1)
            let sb = max(0, b.1)
            if sa != sb { return sa > sb }
            return a.0 > b.0
        }
        return sorted.first?.0 ?? (mp4s.count - 1)
    }

    // MARK: 发现页模块（对照 rex.tmdb 官方模块脚本）

    private static func pagedList(path: String, page: Int, extra: [URLQueryItem]) async throws -> [RexTMDBItem] {
        var query = extra
        query.append(URLQueryItem(name: "language", value: language))
        query.append(URLQueryItem(name: "page", value: String(max(1, page))))
        let data = try await request(path: path, query: query)
        let decoded = try decode(RexTMDBRawList.self, from: data)
        return decoded.results.compactMap { $0.asItem }
    }

    /// 正在热映（movie/now_playing）/ 正在播出（tv/on_the_air）
    static func nowPlaying(type: String, page: Int = 1) async throws -> [RexTMDBItem] {
        let path = type == "tv" ? "/3/tv/on_the_air" : "/3/movie/now_playing"
        return try await pagedList(path: path, page: page, extra: [])
    }

    /// 趋势（trending/all/day 或 /week）
    static func trending(window: String) async throws -> [RexTMDBItem] {
        try await pagedList(path: "/3/trending/all/\(window == "day" ? "day" : "week")", page: 1, extra: [])
    }

    static func topRated(type: String, page: Int = 1) async throws -> [RexTMDBItem] {
        let path = type == "tv" ? "/3/tv/top_rated" : "/3/movie/top_rated"
        return try await pagedList(path: path, page: page, extra: [])
    }

    static func popular(type: String, page: Int = 1) async throws -> [RexTMDBItem] {
        let path = type == "tv" ? "/3/tv/popular" : "/3/movie/popular"
        return try await pagedList(path: path, page: page, extra: [])
    }

    /// 分类浏览（discover）：完全沿用 rex-tmdb.js 的规则
    static func discover(type: String, genre: String?, country: String?, sortBy: String?, page: Int = 1) async throws -> [RexTMDBItem] {
        var resolvedType = type == "tv" ? "tv" : "movie"
        var genreID = genre ?? ""
        if genreID == "878" && resolvedType == "tv" { genreID = "10765" }
        if ["28", "53"].contains(genreID) { resolvedType = "movie" }
        if ["10762", "10764", "10766"].contains(genreID) { resolvedType = "tv" }
        var extra: [URLQueryItem] = []
        if !genreID.isEmpty { extra.append(URLQueryItem(name: "with_genres", value: genreID)) }
        if let country = country, !country.isEmpty, genreID == "10764" {
            extra.append(URLQueryItem(name: "with_origin_country", value: country))
        }
        let sort = normalizedSort(sortBy, type: resolvedType)
        if let sort = sort { extra.append(URLQueryItem(name: "sort_by", value: sort)) }
        return try await pagedList(path: "/3/discover/\(resolvedType)", page: page, extra: extra)
    }

    /// 播出平台：剧集走 with_networks；电影走 with_watch_providers + watch_region=US（对照 rex-tmdb.js）
    static func networkTitles(networkID: String, type: String, sortBy: String?, page: Int = 1) async throws -> [RexTMDBItem] {
        let providers: [String: String] = [
            "213": "8", "2739": "337", "2552": "350", "3186": "1899",
            "453": "15", "1024": "9", "4330": "2303|2616"
        ]
        if type == "movie", let provider = providers[networkID] {
            var extra = [
                URLQueryItem(name: "with_watch_providers", value: provider),
                URLQueryItem(name: "watch_region", value: "US")
            ]
            if let sort = normalizedSort(sortBy, type: "movie") {
                extra.append(URLQueryItem(name: "sort_by", value: sort))
            }
            return try await pagedList(path: "/3/discover/movie", page: page, extra: extra)
        }
        var extra = [URLQueryItem(name: "with_networks", value: networkID)]
        if let sort = normalizedSort(sortBy, type: "tv") {
            extra.append(URLQueryItem(name: "sort_by", value: sort))
        }
        return try await pagedList(path: "/3/discover/tv", page: page, extra: extra)
    }

    /// 出品公司（discover/movie）
    static func companyTitles(companyID: String, sortBy: String?, page: Int = 1) async throws -> [RexTMDBItem] {
        var extra = [URLQueryItem(name: "with_companies", value: companyID)]
        if let sort = normalizedSort(sortBy, type: "movie") {
            extra.append(URLQueryItem(name: "sort_by", value: sort))
        }
        return try await pagedList(path: "/3/discover/movie", page: page, extra: extra)
    }

    private static func normalizedSort(_ raw: String?, type: String) -> String? {
        guard let value = raw, !value.isEmpty, value != "default" else { return nil }
        let dateField = type == "movie" ? "primary_release_date" : "first_air_date"
        switch value {
        case "release_date.desc": return "\(dateField).desc"
        case "release_date.asc": return "\(dateField).asc"
        default: return value
        }
    }

    /// 人物参演作品（人物详情页用）
    static func personCredits(id: Int) async throws -> [RexTMDBItem] {
        let data = try await request(path: "/3/person/\(id)/combined_credits", query: [
            URLQueryItem(name: "language", value: language)
        ])
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cast = obj["cast"] as? [[String: Any]] else { return [] }
        let raw = try JSONSerialization.data(withJSONObject: cast)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let decoded = try decoder.decode([RexTMDBRawItem].self, from: raw)
        return decoded.compactMap { $0.asItem }
    }

    /// 人物详情（简介、生日、出生地）
    static func personDetail(id: Int) async -> [String: String] {
        guard RexTMDBConfig.isConfigured else { return [:] }
        guard let data = try? await request(path: "/3/person/\(id)", query: [
            URLQueryItem(name: "language", value: language)
        ]) else { return [:] }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        if let bio = obj["biography"] as? String, !bio.isEmpty { out["bio"] = bio }
        if let birthday = obj["birthday"] as? String { out["birthday"] = birthday }
        if let place = obj["place_of_birth"] as? String { out["place"] = place }
        return out
    }

    // MARK: 图片

    /// 拉取影片/剧集的标题 Logo（透明 PNG），优先简体中文，其次英文，再其次无字版本；失败返回 nil 由界面回退为文字标题
    static func logoURL(mediaType: String, id: Int) async -> String? {
        guard RexTMDBConfig.isConfigured else { return nil }
        guard let data = try? await request(path: "/3/\(mediaType)/\(id)/images", query: [
            URLQueryItem(name: "include_image_language", value: "zh,en,null")
        ]) else { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let logos = obj["logos"] as? [[String: Any]] else { return nil }
        func rank(_ entry: [String: Any]) -> Double {
            let lang = entry["iso_639_1"] as? String ?? ""
            let base: Double
            switch lang {
            case "zh": base = 300
            case "en": base = 200
            case "": base = 100
            default: base = 0
            }
            let vote = entry["vote_average"] as? Double ?? 0
            return base + vote
        }
        let best = logos
            .filter { ($0["file_path"] as? String)?.isEmpty == false }
            .max { rank($0) < rank($1) }
        guard let path = best?["file_path"] as? String else { return nil }
        return imageURL(path: path, size: "w500")
    }

    /// 组装 TMDB 图片地址（封面 w500、背景 w1280）；开启「通过代理加载图片」后改走 wsrv.nl 图片代理
    static func imageURL(path: String?, size: String = "w500") -> String? {
        guard let raw = path?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let normalized = raw.hasPrefix("/") ? raw : "/" + raw
        let direct = "https://image.tmdb.org/t/p/\(size)\(normalized)"
        guard RexTMDBConfig.imageProxyEnabled else { return direct }
        let encoded = direct.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? direct
        return "https://wsrv.nl/?url=\(encoded)"
    }
}
