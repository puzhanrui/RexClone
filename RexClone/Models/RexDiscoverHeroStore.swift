import Foundation
import Combine
import SwiftUI

// MARK: - 发现页轮播数据

/// 发现页顶部轮播（hero）的数据源
enum RexDiscoverHeroSource: String, CaseIterable, Identifiable {
    case auto
    case tmdb
    case local

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动"
        case .tmdb: return "TMDB 每日热榜"
        case .local: return "本地精选"
        }
    }

    var shortTitle: String {
        switch self {
        case .auto: return "自动"
        case .tmdb: return "TMDB"
        case .local: return "本地"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "已配置 TMDB 时拉取每日热榜，否则使用本地精选"
        case .tmdb: return "拉取 TMDB /trending/all/day，取前 8 部拼 backdrop（original 高清）"
        case .local: return "使用内置的本地横版图，不发起网络请求"
        }
    }
}

/// 顶部轮播的一屏内容：可以来自 TMDB 实时榜单，也可以来自本地目录兜底
struct RexHeroSlide: Identifiable {
    let id: String
    let title: String
    let metaLine: String
    let overview: String
    let ratings: [MediaRating]
    /// 本地兜底横版图（Bundle 中的 art-xx.jpg），远程图加载前先展示
    let localArt: String
    let backdropURL: String?
    let posterURL: String?
    /// 本地目录匹配到的条目 id：点击优先进入聚合详情页
    let localMediaID: String?
    let tmdbItem: RexTMDBItem?

    static let localFallback: [RexHeroSlide] = RexCatalog.heroItems.map { item in
        RexHeroSlide(
            id: "local:\(item.id)",
            title: item.title,
            metaLine: item.metaLine,
            overview: item.overview,
            ratings: item.ratings,
            localArt: item.art,
            backdropURL: nil,
            posterURL: nil,
            localMediaID: item.id,
            tmdbItem: nil
        )
    }
}

// MARK: - 发现页轮播存储（动态拉取 + 按天缓存）

@MainActor
final class RexDiscoverHeroStore: ObservableObject {
    static let shared = RexDiscoverHeroStore()

    @Published private(set) var slides: [RexHeroSlide] = RexHeroSlide.localFallback
    @Published private(set) var isLoading = false
    @Published private(set) var isUsingRemote = false
    @Published var source: RexDiscoverHeroSource {
        didSet {
            guard source != oldValue else { return }
            UserDefaults.standard.set(source.rawValue, forKey: Self.sourceKey)
            Task { await self.load(force: true) }
        }
    }

    private static let sourceKey = "rex.discover.hero.source.v1"
    private static let cacheKey = "rex.discover.hero.cache.v2"

    private var loadedKey: String?
    private var inFlight = false
    private let lock = NSLock()

    private struct CacheItem: Codable {
        let mediaType: String
        let tmdbID: Int
        let title: String
        let originalTitle: String
        let year: String
        let posterPath: String?
        let backdropPath: String?
        let overview: String
        let voteAverage: Double
        let genreIDs: [Int]

        init(_ item: RexTMDBItem) {
            mediaType = item.mediaType
            tmdbID = item.tmdbID
            title = item.title
            originalTitle = item.originalTitle
            year = item.year
            posterPath = item.posterPath
            backdropPath = item.backdropPath
            overview = item.overview
            voteAverage = item.voteAverage
            genreIDs = item.genreIDs
        }

        var asItem: RexTMDBItem {
            RexTMDBItem(
                mediaType: mediaType,
                tmdbID: tmdbID,
                title: title,
                originalTitle: originalTitle,
                year: year,
                posterPath: posterPath,
                backdropPath: backdropPath,
                overview: overview,
                voteAverage: voteAverage,
                genreIDs: genreIDs
            )
        }
    }

    private struct CachePayload: Codable {
        let day: String
        let configKey: String
        let savedAt: TimeInterval
        let items: [CacheItem]
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: Self.sourceKey) ?? RexDiscoverHeroSource.auto.rawValue
        source = RexDiscoverHeroSource(rawValue: raw) ?? .auto
    }

    // MARK: 对外入口

    func selectSource(_ newSource: RexDiscoverHeroSource) {
        guard newSource != source else {
            Task { await load(force: true) }
            return
        }
        source = newSource
    }

    /// 清掉当天缓存并立即重新拉取（设置页「刷新轮播缓存」）
    func refresh() async {
        UserDefaults.standard.removeObject(forKey: Self.cacheKey)
        loadedKey = nil
        await load(force: true)
    }

    /// 按需加载：当天缓存命中不发请求；daily 缓存过期后自动拉 TMDB，失败回退旧缓存 / 本地精选
    func load(force: Bool = false) async {
        let day = Self.dayKey()
        let cfg = configKey
        let target = source
        let desiredKey = "\(target.rawValue)|\(day)|\(cfg)"
        if !force && loadedKey == desiredKey {
            return
        }

        if target == .local {
            slides = RexHeroSlide.localFallback
            isUsingRemote = false
            loadedKey = desiredKey
            return
        }

        let cached = readCache()
        let cacheMatches = cached?.day == day && cached?.configKey == cfg
        if !force, cacheMatches, let cached = cached {
            let remote = Self.makeSlides(from: cached.items.map { $0.asItem })
            if !remote.isEmpty {
                slides = remote
                isUsingRemote = true
                loadedKey = desiredKey
                return
            }
        }

        guard RexTMDBConfig.isConfigured else {
            slides = RexHeroSlide.localFallback
            isUsingRemote = false
            loadedKey = desiredKey
            return
        }

        // 同一天强制刷新失败时仍可展示旧缓存
        let staleRemote: [RexHeroSlide] = {
            guard let cached = cached, cached.configKey == cfg else { return [] }
            return Self.makeSlides(from: cached.items.map { $0.asItem })
        }()

        if inFlight { return }
        inFlight = true
        isLoading = true
        defer {
            inFlight = false
            isLoading = false
        }

        var fetched: [RexTMDBItem] = []
        do {
            fetched = try await RexTMDBService.heroTrending()
        } catch {
            if let fallback = try? await RexTMDBService.trending() {
                fetched = fallback
            } else {
                RexLog.warn(.app, "发现页轮播 TMDB 拉取失败：\(error.localizedDescription)")
            }
        }

        let remote = Self.makeSlides(from: fetched)
        if !remote.isEmpty {
            slides = remote
            isUsingRemote = true
            loadedKey = desiredKey
            writeCache(CachePayload(
                day: day,
                configKey: cfg,
                savedAt: Date().timeIntervalSince1970,
                items: fetched.prefix(10).map { CacheItem($0) }
            ))
        } else if !staleRemote.isEmpty {
            slides = staleRemote
            isUsingRemote = true
            loadedKey = desiredKey
        } else if !isUsingRemote {
            slides = RexHeroSlide.localFallback
        }
    }

    // MARK: 组装

    private static func makeSlides(from items: [RexTMDBItem]) -> [RexHeroSlide] {
        let picked = items.filter { item in
            let hasBackdrop = !(item.backdropPath ?? "").isEmpty
            let hasPoster = !(item.posterPath ?? "").isEmpty
            return hasBackdrop || hasPoster
        }
        let limited = Array(picked.prefix(8))
        return limited.enumerated().map { idx, item in
            let ratings: [MediaRating]
            if let score = item.scoreText {
                ratings = [MediaRating(source: "TMDB", value: score)]
            } else {
                ratings = []
            }
            let overview = item.overview.trimmingCharacters(in: .whitespacesAndNewlines)
            return RexHeroSlide(
                id: "tmdb:\(item.mediaType):\(item.tmdbID):\(idx)",
                title: item.title,
                metaLine: item.metaLine,
                overview: overview.isEmpty ? "点击查看详情与播放来源" : overview,
                ratings: ratings,
                localArt: "",
                backdropURL: item.backdropLargeURL ?? item.posterLargeURL ?? item.posterURL,
                posterURL: item.posterLargeURL ?? item.posterURL,
                localMediaID: RexCatalog.matchID(title: item.title),
                tmdbItem: item
            )
        }
    }

    // MARK: 缓存

    private var configKey: String {
        let host = RexTMDBConfig.normalizeHost(RexTMDBConfig.host)
        let masked = RexTMDBConfig.maskedKey
        let proxy = RexTMDBConfig.imageProxyEnabled ? "proxy" : "direct"
        return "\(host)|\(masked)|\(proxy)"
    }

    private static func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func readCache() -> CachePayload? {
        lock.lock()
        let data = UserDefaults.standard.data(forKey: Self.cacheKey)
        lock.unlock()
        guard let data = data else { return nil }
        return try? JSONDecoder().decode(CachePayload.self, from: data)
    }

    private func writeCache(_ payload: CachePayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        lock.lock()
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
        lock.unlock()
    }
}
