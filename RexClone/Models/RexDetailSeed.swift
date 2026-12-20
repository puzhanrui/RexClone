import Foundation

/// 搜索页点开外部影片（猫源 / 豆瓣 / TMDB）时带入聚合详情页的种子信息。
/// 构建 `MediaItem` 后复用 `DetailView` 的完整布局：继续播放、追剧日历、网盘 / 采集 / 直播资源等。
struct RexDetailSeed: Hashable {
    let id: String
    let title: String
    let originalTitle: String
    let year: String
    let overview: String
    let posterURL: String
    let backdropURL: String
    let genres: [String]
    let region: String
    let episodeCount: Int
    let director: String
    let cast: [String]
    /// TMDB 搜索结果的类型（"tv" / "movie"），其他入口为空
    let mediaType: String
    /// TMDB 搜索结果的条目 ID，其他入口为 0
    let tmdbID: Int

    init(
        id: String,
        title: String,
        originalTitle: String = "",
        year: String = "",
        overview: String = "",
        posterURL: String = "",
        backdropURL: String = "",
        genres: [String] = [],
        region: String = "",
        episodeCount: Int = 0,
        director: String = "",
        cast: [String] = [],
        mediaType: String = "",
        tmdbID: Int = 0
    ) {
        self.id = id
        self.title = title
        self.originalTitle = originalTitle
        self.year = year
        self.overview = overview
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.genres = genres
        self.region = region
        self.episodeCount = episodeCount
        self.director = director
        self.cast = cast
        self.mediaType = mediaType
        self.tmdbID = tmdbID
    }

    init(cat hit: CatSourceHit) {
        let title = hit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let pic = hit.pic.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = RexDetailSeed.parseEpisodeCount(from: [hit.title, hit.remarks, hit.content].joined(separator: " "))
        let count = max(hit.episodes.count, parsed)
        self.init(
            id: RexDetailSeed.stableID(for: title),
            title: title,
            originalTitle: "",
            year: RexDetailSeed.yearText(from: hit.year),
            overview: hit.content.trimmingCharacters(in: .whitespacesAndNewlines),
            posterURL: pic,
            backdropURL: pic,
            genres: RexDetailSeed.splitList(hit.genre),
            region: "",
            episodeCount: count,
            director: hit.director.trimmingCharacters(in: .whitespacesAndNewlines),
            cast: RexDetailSeed.splitList(hit.actor)
        )
    }

    init(douban hit: DoubanHit) {
        let title = hit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let sub = (hit.sub_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let img = (hit.img ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            id: RexDetailSeed.stableID(for: title),
            title: title,
            originalTitle: sub == title ? "" : sub,
            year: RexDetailSeed.yearText(from: hit.year ?? ""),
            overview: "",
            posterURL: img,
            backdropURL: img,
            genres: [],
            region: "",
            episodeCount: RexDetailSeed.parseEpisodeCount(from: hit.episode ?? ""),
            director: "",
            cast: []
        )
    }

    init(tmdb item: RexTMDBItem) {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let poster = item.posterURL ?? ""
        let backdrop = item.backdropURL ?? poster
        self.init(
            id: RexDetailSeed.stableID(for: title),
            title: title,
            originalTitle: item.originalTitle,
            year: RexDetailSeed.yearText(from: item.year),
            overview: item.overview,
            posterURL: poster,
            backdropURL: backdrop,
            genres: [],
            region: "",
            episodeCount: 0,
            director: "",
            cast: [],
            mediaType: item.mediaType,
            tmdbID: item.tmdbID
        )
    }

    /// 转换为聚合详情页使用的 `MediaItem`
    var mediaItem: MediaItem {
        let numericYear = Int(year.prefix(4)) ?? 0
        let dateLine = year.isEmpty ? "" : "\(year)年"
        return MediaItem(
            id: id,
            title: title,
            originalTitle: originalTitle,
            year: numericYear,
            dateLine: dateLine,
            genres: genres,
            overview: overview,
            art: "",
            poster: "",
            ratings: [],
            episodeCount: episodeCount,
            runtimeMinutes: 0,
            progress: nil,
            progressText: nil,
            cast: cast,
            director: director,
            region: region,
            mediaType: mediaType,
            tmdbID: tmdbID,
            posterURL: posterURL
        )
    }

    /// 与内置目录同名的影片沿用目录 id，历史 / 最近打开 / 收藏可以互通；否则生成稳定 id。
    private static func stableID(for title: String) -> String {
        if let matched = RexCatalog.matchID(title: title) { return matched }
        return "search:\(RexTitleMatcher.normalize(title))"
    }

    private static func yearText(from raw: String) -> String {
        let digits = raw.filter { $0.isNumber }
        guard !digits.isEmpty else { return "" }
        return String(digits.prefix(4))
    }

    private static func splitList(_ raw: String) -> [String] {
        raw.components(separatedBy: CharacterSet(charactersIn: ",，/、|"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func parseEpisodeCount(from text: String) -> Int {
        let patterns = [
            "全\\s*(\\d+)\\s*集",
            "(?:更新至|更新到|连载至|共)\\s*第?\\s*(\\d+)\\s*集",
            "(?<!\\d)(\\d{1,4})\\s*集"
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               match.numberOfRanges > 1 {
                let num = ns.substring(with: match.range(at: 1))
                if let value = Int(num), value > 0 { return value }
            }
        }
        return 0
    }
}
