import Foundation

// MARK: - 首页模块数据结果

struct RexHomeFeedResult {
    var items: [RexHomeItem] = []
    var people: [RexHomePerson] = []
    /// 平台 / 公司卡片的拼贴背景图
    var brandBackdrops: [String: [String]] = [:]
    var hasMore: Bool = false
    var usedFallback: Bool = false
}

// MARK: - 发现页数据服务（TMDB + Rex 官方资源 JSON + 本地目录回退）

enum RexHomeFeedService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    // MARK: 入口

    static func load(_ module: RexHomeModuleConfig, page: Int = 1) async -> RexHomeFeedResult {
        switch module.source {
        case "nowPlaying":
            return await loadNowPlaying(module, page: page)
        case "trending":
            return await loadTrending(module, page: page)
        case "popular":
            return await loadPopular(module, page: page)
        case "topRated":
            return await loadTopRated(module, page: page)
        case "immersive":
            return await loadImmersive(module, page: page)
        case "regionalSeries":
            return await loadRegional(module, category: "series")
        case "regionalVariety":
            return await loadRegional(module, category: "variety")
        case "anime":
            return await loadAnime(module)
        case "people":
            return await loadPeople()
        case "networks":
            return await loadBrands(RexHomeBrands.networks, module: module)
        case "companies":
            return await loadBrands(RexHomeBrands.companies, module: module)
        case "categories":
            return await loadCategories(module, page: page)
        case "doubanTrending":
            return await loadDouban(category: "trending")
        case "doubanLatest":
            return await loadDouban(category: "latest")
        default:
            return RexHomeFeedResult()
        }
    }

    // MARK: TMDB 模块

    private static func loadNowPlaying(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        let type = module.typeParam
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.nowPlaying(type: type, page: page), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: list.count >= 20)
        }
        return fallbackLocal(series: type == "tv")
    }

    private static func loadTrending(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        if page > 1 { return RexHomeFeedResult() }
        let window = module.timeWindow
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.trending(window: window), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: false)
        }
        let douban = await loadDouban(category: window == "day" ? "trending" : "latest")
        if !douban.items.isEmpty {
            return RexHomeFeedResult(items: douban.items, hasMore: false, usedFallback: true)
        }
        return fallbackLocal(series: false)
    }

    private static func loadPopular(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        let type = module.typeParam
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.popular(type: type, page: page), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: list.count >= 20)
        }
        return fallbackLocal(series: type == "tv")
    }

    private static func loadTopRated(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        let type = module.typeParam
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.topRated(type: type, page: page), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: list.count >= 20)
        }
        return fallbackLocal(series: type == "tv")
    }

    private static func loadImmersive(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        if page > 1 { return RexHomeFeedResult() }
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.trending(window: "week"), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: false)
        }
        return await loadDouban(category: "latest")
    }

    // MARK: 分类浏览

    private static func loadCategories(_ module: RexHomeModuleConfig, page: Int) async -> RexHomeFeedResult {
        let genre = module.genreParam
        let type = module.typeParam
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.discover(
                type: type,
                genre: genre,
                country: module.countryParam,
                sortBy: module.sortParam,
                page: page
           ), !list.isEmpty {
            return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: list.count >= 20)
        }
        return fallbackLocal(series: type == "tv")
    }

    // MARK: 平台 / 公司

    private static func loadBrands(_ brands: [RexHomeBrand], module: RexHomeModuleConfig) async -> RexHomeFeedResult {
        var result = RexHomeFeedResult()
        // 只为前 8 个品牌拉拼贴图，避免首页请求过多
        for brand in brands.prefix(8) {
            guard RexTMDBConfig.isConfigured else { break }
            var urls: [String] = []
            if !brand.networkID.isEmpty {
                if let list = try? await RexTMDBService.networkTitles(networkID: brand.networkID, type: "tv", sortBy: "popularity.desc", page: 1) {
                    urls = list.prefix(3).compactMap { $0.backdropURL }
                }
            } else if !brand.companyID.isEmpty {
                if let list = try? await RexTMDBService.companyTitles(companyID: brand.companyID, sortBy: "popularity.desc", page: 1) {
                    urls = list.prefix(3).compactMap { $0.backdropURL }
                }
            }
            result.brandBackdrops[brand.id] = urls
        }
        if result.brandBackdrops.values.allSatisfy({ $0.isEmpty }) {
            // 无 TMDB 时用本地目录图做拼贴
            let localBackdrops = RexCatalog.all.prefix(12).map { $0.art }
            for (idx, brand) in brands.enumerated() {
                let start = (idx * 3) % max(localBackdrops.count, 1)
                result.brandBackdrops[brand.id] = (0..<3).compactMap { offset -> String? in
                    guard !localBackdrops.isEmpty else { return nil }
                    return localBackdrops[(start + offset) % localBackdrops.count]
                }
            }
            result.usedFallback = true
        }
        result.hasMore = false
        return result
    }

    // MARK: Rex 官方 JSON：动漫

    private struct AnimeEntry: Decodable {
        let tmdbInfo: AnimeTMDBInfo?
        enum CodingKeys: String, CodingKey { case tmdbInfo = "tmdb_info" }
    }

    private struct AnimeTMDBInfo: Decodable {
        let id: Int?
        let title: String?
        let description: String?
        let releaseDate: String?
        let backdropPath: String?
        let posterPath: String?
        let rating: Double?
        let mediaType: String?
        let genreTitle: String?
        let originalTitle: String?
    }

    static func currentAnimeDayKey() -> String {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: Date())
        let names = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
        return names[max(0, min(6, weekday - 1))]
    }

    private static func loadAnime(_ module: RexHomeModuleConfig) async -> RexHomeFeedResult {
        let urlString = "https://assets.rexnow.tv/scripts/datas/rex/anime/latest.json"
        guard let data = await getData(urlString),
              let dict = try? JSONDecoder().decode([String: [AnimeEntry]].self, from: data) else {
            return fallbackLocal(series: true)
        }
        let day = module.dayParam == "today" ? currentAnimeDayKey() : module.dayParam
        let entries = dict[day] ?? dict[currentAnimeDayKey()] ?? []
        let items: [RexHomeItem] = entries.compactMap { entry in
            guard let info = entry.tmdbInfo, let id = info.id else { return nil }
            let title = (info.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return RexHomeItem(
                key: "anime:\(id)",
                tmdbID: id,
                mediaType: info.mediaType ?? "tv",
                title: title,
                originalTitle: info.originalTitle ?? "",
                dateText: info.releaseDate ?? "",
                posterPath: info.posterPath,
                backdropPath: info.backdropPath,
                overview: info.description ?? "",
                rating: info.rating ?? 0,
                genres: info.genreTitle ?? "",
                source: "anime"
            )
        }
        if items.isEmpty { return fallbackLocal(series: true) }
        return RexHomeFeedResult(items: items, hasMore: false)
    }

    // MARK: Rex 官方 JSON：豆瓣电影

    private struct DoubanEntry: Decodable {
        let id: String?
        let title: String?
        let year: Int?
        let rating: Double?
        let genres: [String]?
        let tmdbInfo: DoubanTMDBInfo?
        enum CodingKeys: String, CodingKey { case id, title, year, rating, genres, tmdbInfo = "tmdb_info" }
    }

    private struct DoubanTMDBInfo: Decodable {
        let id: Int?
        let title: String?
        let originalTitle: String?
        let description: String?
        let releaseDate: String?
        let backdropPath: String?
        let posterPath: String?
        let rating: Double?
        let mediaType: String?
        let genreTitle: String?
        enum CodingKeys: String, CodingKey {
            case id, title, description, releaseDate, backdropPath, posterPath, rating, mediaType, genreTitle
            case originalTitle = "original_title"
        }
    }

    private static func loadDouban(category: String) async -> RexHomeFeedResult {
        let urlString = "https://assets.rexnow.tv/scripts/datas/rex/douban/latest_\(category).json"
        guard let data = await getData(urlString),
              let entries = try? JSONDecoder().decode([DoubanEntry].self, from: data) else {
            return fallbackLocal(series: false)
        }
        let items: [RexHomeItem] = entries.compactMap { entry in
            guard let info = entry.tmdbInfo, let id = info.id else { return nil }
            let title = (entry.title ?? info.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return RexHomeItem(
                key: "douban:\(entry.id ?? String(id))",
                tmdbID: id,
                mediaType: info.mediaType ?? "movie",
                title: title,
                originalTitle: info.originalTitle ?? "",
                dateText: info.releaseDate ?? (entry.year.map { "\($0)" } ?? ""),
                posterPath: info.posterPath,
                backdropPath: info.backdropPath,
                overview: info.description ?? "",
                rating: info.rating ?? entry.rating ?? 0,
                genres: (entry.genres ?? []).prefix(2).joined(separator: "/"),
                source: "douban"
            )
        }
        if items.isEmpty { return fallbackLocal(series: false) }
        return RexHomeFeedResult(items: items, hasMore: false)
    }

    // MARK: Rex 官方 JSON：近一月地区剧集 / 综艺

    private struct RegionalManifest: Decodable {
        let date: String?
        let feeds: [String: [String: RegionalFeed]]?
    }

    private struct RegionalFeed: Decodable {
        let file: String?
        let count: Int?
    }

    private struct RegionalFile: Decodable {
        let items: [RegionalItem]?
    }

    private struct RegionalItem: Decodable {
        let id: String?
        let title: String?
        let originalTitle: String?
        let description: String?
        let releaseDate: String?
        let backdropPath: String?
        let posterPath: String?
        let rating: Double?
        let mediaType: String?
        let genreTitle: String?
    }

    private static func resolvedRegion(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value == "auto" || value.isEmpty { return "chinese" }
        return value
    }

    private static func loadRegional(_ module: RexHomeModuleConfig, category: String) async -> RexHomeFeedResult {
        let root = "https://assets.rexnow.tv/scripts/datas/rex/regional-tv"
        let region = resolvedRegion(module.regionParam)
        if let manifestData = await getData(root + "/latest.json"),
           let manifest = try? JSONDecoder().decode(RegionalManifest.self, from: manifestData),
           let date = manifest.date, !date.isEmpty {
            let feed = manifest.feeds?[region]?[category]
            if let file = feed?.file, let data = await getData("\(root)/\(date)/\(file)"),
               let payload = try? JSONDecoder().decode(RegionalFile.self, from: data),
               let items = payload.items, !items.isEmpty {
                let mapped = mapRegional(items)
                if !mapped.isEmpty {
                    return RexHomeFeedResult(items: mapped, hasMore: false)
                }
            }
            // 综艺数量不足 20 时用欧美补足（对照 rex-tmdb.js）
            if category == "variety", region != "western" {
                if let file = manifest.feeds?["western"]?[category]?.file,
                   let data = await getData("\(root)/\(date)/\(file)"),
                   let payload = try? JSONDecoder().decode(RegionalFile.self, from: data),
                   let items = payload.items {
                    return RexHomeFeedResult(items: mapRegional(items), hasMore: false)
                }
            }
        }
        // 回退：TMDB 热门剧集 / 真人秀
        if RexTMDBConfig.isConfigured {
            var list: [RexTMDBItem]? = nil
            if category == "variety" {
                list = try? await RexTMDBService.discover(type: "tv", genre: "10764", country: "CN", sortBy: "popularity.desc", page: 1)
            } else {
                list = try? await RexTMDBService.popular(type: "tv", page: 1)
            }
            if let list = list, !list.isEmpty {
                return RexHomeFeedResult(items: list.map(RexHomeItem.init(tmdb:)), hasMore: false, usedFallback: true)
            }
        }
        return fallbackLocal(series: true)
    }

    private static func mapRegional(_ items: [RegionalItem]) -> [RexHomeItem] {
        items.compactMap { item in
            guard let rawID = item.id, let id = Int(rawID) else { return nil }
            let title = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return RexHomeItem(
                key: "regional:\(id)",
                tmdbID: id,
                mediaType: item.mediaType ?? "tv",
                title: title,
                originalTitle: item.originalTitle ?? "",
                dateText: item.releaseDate ?? "",
                posterPath: item.posterPath,
                backdropPath: item.backdropPath,
                overview: item.description ?? "",
                rating: item.rating ?? 0,
                genres: item.genreTitle ?? "",
                source: "regional"
            )
        }
    }

    // MARK: Rex 官方 JSON：热门人物

    private struct PeopleFile: Decodable {
        let people: [PeopleEntry]?
    }

    private struct PeopleEntry: Decodable {
        let id: Int?
        let name: String?
        let profilePath: String?
        let knownForDepartment: String?
        enum CodingKeys: String, CodingKey {
            case id, name
            case profilePath = "profile_path"
            case knownForDepartment = "known_for_department"
        }
    }

    private static func loadPeople() async -> RexHomeFeedResult {
        if let data = await getData("https://assets.rexnow.tv/scripts/datas/latest_people.json"),
           let file = try? JSONDecoder().decode(PeopleFile.self, from: data),
           let list = file.people, !list.isEmpty {
            let people: [RexHomePerson] = list.compactMap { entry in
                guard let id = entry.id, let name = entry.name, !name.isEmpty else { return nil }
                return RexHomePerson(id: id, name: name, profilePath: entry.profilePath,
                                     department: entry.knownForDepartment ?? "Acting")
            }
            if !people.isEmpty {
                return RexHomeFeedResult(people: people, hasMore: false)
            }
        }
        if RexTMDBConfig.isConfigured,
           let list = try? await RexTMDBService.popularPeople(page: 1), !list.isEmpty {
            let people = list.map { RexHomePerson(id: $0.id, name: $0.name, profilePath: $0.profilePath, department: $0.department) }
            return RexHomeFeedResult(people: people, hasMore: false, usedFallback: true)
        }
        // 最后回退本地目录里的演员表
        let names = Array(Set(RexCatalog.people.map { $0.name })).sorted().prefix(12)
        let people = names.enumerated().map { idx, name in
            RexHomePerson(id: 100000 + idx, name: name, profilePath: nil, department: "Acting")
        }
        return RexHomeFeedResult(people: Array(people), hasMore: false, usedFallback: true)
    }

    // MARK: 本地目录回退

    private static func fallbackLocal(series: Bool) -> RexHomeFeedResult {
        let local = RexCatalog.all.filter { $0.isSeries == series }
            .sorted { bestScore($0) > bestScore($1) }
        return RexHomeFeedResult(items: local.map(RexHomeItem.init(local:)), hasMore: false, usedFallback: true)
    }

    private static func bestScore(_ item: MediaItem) -> Double {
        item.ratings.compactMap { Double($0.value) }.max() ?? 0
    }

    // MARK: 通用 GET

    private static func getData(_ urlString: String) async -> Data? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_3 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return data
        } catch {
            return nil
        }
    }
}
