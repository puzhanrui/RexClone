import Foundation
import Combine
import SwiftUI

// MARK: - 最近打开

/// 最近打开的一条记录：同时支持内置目录条目和搜索页外部种子（猫源 / 豆瓣 / TMDB），
/// 持久化完整字段，返回搜索页时能直接还原卡片并重新进入同一个详情页。
struct RexRecentOpenedEntry: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var originalTitle: String
    var year: String
    var overview: String
    var posterURL: String
    var backdropURL: String
    var genres: [String]
    var region: String
    var episodeCount: Int
    var director: String
    var cast: [String]
    var mediaType: String
    var tmdbID: Int
    /// 来自搜索页外部种子时为 true，重开走聚合详情页（`.detailSeed`）
    var isSeed: Bool

    init(seed: RexDetailSeed) {
        id = seed.id
        title = seed.title
        originalTitle = seed.originalTitle
        year = seed.year
        overview = seed.overview
        posterURL = seed.posterURL
        backdropURL = seed.backdropURL
        genres = seed.genres
        region = seed.region
        episodeCount = seed.episodeCount
        director = seed.director
        cast = seed.cast
        mediaType = seed.mediaType
        tmdbID = seed.tmdbID
        isSeed = true
    }

    init(item: MediaItem) {
        id = item.id
        title = item.title
        originalTitle = item.originalTitle
        year = item.year > 0 ? String(item.year) : ""
        overview = item.overview
        posterURL = item.posterURL
        backdropURL = ""
        genres = item.genres
        region = item.region
        episodeCount = item.episodeCount
        director = item.director
        cast = item.cast
        mediaType = item.mediaType
        tmdbID = item.tmdbID
        isSeed = false
    }

    var seed: RexDetailSeed {
        RexDetailSeed(
            id: id,
            title: title,
            originalTitle: originalTitle,
            year: year,
            overview: overview,
            posterURL: posterURL,
            backdropURL: backdropURL,
            genres: genres,
            region: region,
            episodeCount: episodeCount,
            director: director,
            cast: cast,
            mediaType: mediaType,
            tmdbID: tmdbID
        )
    }

    var mediaItem: MediaItem {
        MediaItem(
            id: id,
            title: title,
            originalTitle: originalTitle,
            year: Int(year.prefix(4)) ?? 0,
            dateLine: year.isEmpty ? "" : "\(year)年",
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
}

/// 搜索页底部「最近打开」：记录用户打开过的详情页（内置目录 + 搜索页外部剧集 / 电影），
/// 按最近一次打开排序并持久化。
final class RexRecentOpenedStore: ObservableObject {
    static let shared = RexRecentOpenedStore()

    @Published private(set) var entries: [RexRecentOpenedEntry] = []

    private let key = "rex.recentOpened.v2"
    private let legacyKey = "rex.recentOpened.v1"
    private let maxCount = 12

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([RexRecentOpenedEntry].self, from: data) {
            entries = Array(saved.prefix(maxCount))
            return
        }
        var seedEntries: [RexRecentOpenedEntry] = []
        func appendCatalog(_ id: String) {
            guard !seedEntries.contains(where: { $0.id == id }) else { return }
            if let item = RexCatalog.all.first(where: { $0.id == id }) {
                seedEntries.append(RexRecentOpenedEntry(item: item))
            }
        }
        if let savedIDs = UserDefaults.standard.stringArray(forKey: legacyKey) {
            // 旧版只存了内置目录 id，迁移为完整条目
            savedIDs.forEach(appendCatalog)
        } else {
            // 首次升级：用观看历史里的目录条目做初始记录，避免「最近打开」一片空白
            RexWatchHistoryStore.shared.records.compactMap { $0.mediaID }.forEach(appendCatalog)
        }
        entries = Array(seedEntries.prefix(maxCount))
        if !entries.isEmpty { persist() }
    }

    /// 兼容旧调用：内置目录 id 仍可记录；外部条目请用 record(seed:) / record(item:)
    func record(_ id: String) {
        guard let item = RexCatalog.all.first(where: { $0.id == id }) else { return }
        insert(RexRecentOpenedEntry(item: item))
    }

    func record(item: MediaItem) {
        insert(RexRecentOpenedEntry(item: item))
    }

    func record(seed: RexDetailSeed) {
        insert(RexRecentOpenedEntry(seed: seed))
    }

    private func insert(_ entry: RexRecentOpenedEntry) {
        guard !entry.id.isEmpty else { return }
        var next = entries.filter { $0.id != entry.id }
        next.insert(entry, at: 0)
        if next.count > maxCount { next = Array(next.prefix(maxCount)) }
        guard next != entries else { return }
        entries = next
        persist()
    }

    func clear() {
        guard !entries.isEmpty else { return }
        entries = []
        UserDefaults.standard.removeObject(forKey: key)
    }

    var items: [MediaItem] {
        entries.map(\.mediaItem)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 目录条目的远程海报（TMDB poster w500）

/// 内置目录条目的封面修正：用 TMDB `poster_path`（w500）替换目录里重复 / 错配的本地海报。
/// 结果按目录 id 持久化，搜索页 / 最近打开 / 继续观看等卡片共用。
final class RexMediaPosterStore: ObservableObject {
    static let shared = RexMediaPosterStore()

    @Published private(set) var posters: [String: String] = [:]

    private let key = "rex.mediaPosters.v1"
    private var inFlight: Set<String> = []

    private init() {
        if let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: String] {
            posters = saved
        }
    }

    /// TMDB 未配置时返回 nil，调用方回退本地海报
    func url(for id: String) -> String? {
        guard RexTMDBConfig.isConfigured else { return nil }
        let value = posters[id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    func set(_ url: String, for id: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, trimmed.lowercased().hasPrefix("http"), posters[id] != trimmed else { return }
        posters[id] = trimmed
        UserDefaults.standard.set(posters, forKey: key)
    }

    func clearAll() {
        guard !posters.isEmpty else { return }
        posters = [:]
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// 按片名懒加载 TMDB 海报（每个 id 只请求一次，结果写入 UserDefaults）
    func resolve(id: String, title: String, originalTitle: String? = nil) async {
        let shouldStart = await MainActor.run { () -> Bool in
            guard RexTMDBConfig.isConfigured, url(for: id) == nil, !inFlight.contains(id) else { return false }
            inFlight.insert(id)
            return true
        }
        guard shouldStart else { return }
        let lookup = await RexTMDBService.lookupArtwork(title: title, originalTitle: originalTitle)
        await MainActor.run {
            inFlight.remove(id)
            guard !Task.isCancelled else { return }
            if let poster = lookup?.posterURL, !poster.isEmpty {
                set(poster, for: id)
            }
        }
    }
}

/// 详情页 / 搜索页共用的封面视图：优先远程真实海报，加载前或失败时显示本地 poster
struct RexMediaCover: View {
    let item: MediaItem

    @ObservedObject private var posterStore = RexMediaPosterStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @State private var useLocalFallback = false

    private var remoteURL: String? {
        if useLocalFallback { return nil }
        if let url = posterStore.url(for: item.id) ?? coverStore.url(for: item.id) { return url }
        // 播放记录回填的真实封面（历史观看里已显示的那张）优先于目录里的旧占位海报
        if let url = historyStore.latest(mediaID: item.id, title: item.title)?.displayCoverURL { return url }
        let direct = item.posterURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return direct.isEmpty ? nil : direct
    }

    var body: some View {
        Group {
            if let url = remoteURL {
                RexRemoteImage(urlString: url) { useLocalFallback = true }
            } else {
                RexArt(name: item.poster, contentMode: .fill)
            }
        }
        .task(id: item.id) {
            useLocalFallback = false
            await posterStore.resolve(id: item.id, title: item.title, originalTitle: item.originalTitle)
        }
    }
}
