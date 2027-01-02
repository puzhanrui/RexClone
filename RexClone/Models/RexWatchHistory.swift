import Foundation
#if canImport(Combine)
import Combine
#endif

// MARK: - 标题归一化

enum RexTitleMatcher {
    /// 去掉空白、标点，统一小写，便于跨猫源 / 模块 / 目录匹配同一部影片
    static func normalize(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        for ch in raw.lowercased() {
            if ch.isLetter || ch.isNumber {
                out.append(ch)
            }
        }
        return out
    }

    /// 影片主标题：去掉「第X集 / 第X话」等尾巴，用于显示与匹配
    static func baseTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            "\\s*第\\s*[0-9一二三四五六七八九十百千零两]+\\s*[集话期季部]\\s*$",
            "\\s*EP?\\s*[0-9]+\\s*$",
            "\\s*[\\-–—]\\s*[0-9]+\\s*$"
        ]
        for p in patterns {
            if let regex = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) {
                let ns = s as NSString
                if let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
                    s = ns.replacingCharacters(in: m.range, with: "")
                }
            }
        }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? raw : trimmed
    }
}

/// 从集名里解析集数（1 起始）：支持「第80集」「第 80 话」「EP80 / E80」，最后兜底取第一段数字
enum RexEpisodeNumber {
    static func parse(_ raw: String) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let patterns = [
            "第\\s*(\\d{1,4})\\s*[集话期回]",
            "(?i)\\b(?:EP?|E)\\s*(\\d{1,4})\\b",
            "(\\d{1,4})"
        ]
        for p in patterns {
            if let regex = try? NSRegularExpression(pattern: p),
               let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)),
               m.numberOfRanges > 1,
               let r = Range(m.range(at: 1), in: s),
               let n = Int(s[r]), n > 0 {
                return n
            }
        }
        return nil
    }
}

extension RexCatalog {
    /// 把猫源 / 模块返回的标题对应到本地目录条目（用于「在看」历史与详情页「继续播放」打通）
    static func matchID(title: String) -> String? {
        let norm = RexTitleMatcher.normalize(title)
        guard norm.count >= 2 else { return nil }
        if let exact = all.first(where: { RexTitleMatcher.normalize($0.title) == norm }) {
            return exact.id
        }
        // 包含匹配：取最长的候选（例如「凡人修仙传205集4K」→「凡人修仙传」）
        var best: (id: String, len: Int)?
        for item in all {
            let t = RexTitleMatcher.normalize(item.title)
            guard t.count >= 2 else { continue }
            if norm.contains(t) || (norm.count >= 3 && t.contains(norm)) {
                if best == nil || t.count > (best?.len ?? 0) {
                    best = (item.id, t.count)
                }
            }
        }
        return best?.id
    }
}

// MARK: - 播放历史模型

struct RexHistoryEpisode: Codable, Hashable {
    var id: String
    var name: String
    var url: String
}

/// 猫源结果的轻量快照：用于历史续播时重新解析 `catvod|` 播放地址
struct RexHistoryHit: Codable, Hashable {
    var sourceName: String
    /// 站点名 / 标签为可选：兼容升级前已持久化的历史快照（解码缺失时为 nil）
    var siteName: String?
    var siteTag: String?
    var endpoint: String
    var vodID: String
    var title: String
    var pic: String
    var year: String
    var genre: String
    var remarks: String
    var actor: String
    var director: String
    var content: String
    var playFrom: String
    var episodes: [RexHistoryEpisode]

    init(_ hit: CatSourceHit) {
        sourceName = hit.sourceName
        siteName = hit.siteName
        siteTag = hit.siteTag
        endpoint = hit.endpoint
        vodID = hit.vodID
        title = hit.title
        pic = hit.pic
        year = hit.year
        genre = hit.genre
        remarks = hit.remarks
        actor = hit.actor
        director = hit.director
        content = hit.content
        playFrom = hit.playFrom
        episodes = hit.episodes.map { RexHistoryEpisode(id: $0.id, name: $0.name, url: $0.url) }
    }

    var asHit: CatSourceHit {
        CatSourceHit(
            id: "\(sourceName)|\(endpoint)|\(vodID)|\(title)",
            sourceName: sourceName,
            siteName: siteName ?? "",
            siteTag: siteTag ?? "采",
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
            playFrom: playFrom,
            episodes: episodes.map { CatSourceEpisode(id: $0.id, name: $0.name, url: $0.url) }
        )
    }
}

/// 一条观看记录（按影片聚合，记录最近一次播放的集数与进度）
struct RexWatchRecord: Codable, Identifiable, Hashable {
    var id: String
    var mediaID: String?
    var title: String
    var episodeName: String
    var episodeIndex: Int?
    var coverURL: String
    var streamURL: String
    var headers: [String: String]
    var position: Double
    var duration: Double
    var sourceName: String
    var updatedAt: Date
    var episodes: [RexHistoryEpisode]
    var hit: RexHistoryHit?
    var isLive: Bool
    /// 猫源资源 / 采集接口的重新解析信息（续播与下载时用来刷新临时地址）
    var replay: RexReplayDescriptor? = nil

    var progress: Double {
        guard duration > 1 else { return 0 }
        return min(1, max(0, position / duration))
    }

    var isFinished: Bool {
        duration > 5 && position >= duration - 5
    }

    var progressText: String {
        if isFinished { return "已看完" }
        if position > 1 { return "看到 \(Self.formatTime(position))" }
        return "刚开始看"
    }

    var episodeBadge: String {
        episodeName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 当前观看的集数（1 起始）：优先从集名解析（如「第80集」），其次用 episodeIndex + 1
    var episodeNumber: Int? {
        if let n = RexEpisodeNumber.parse(episodeName) { return n }
        if let idx = episodeIndex { return idx + 1 }
        return nil
    }

    var catalogItem: MediaItem? {
        if let mediaID = mediaID, let item = RexCatalog.all.first(where: { $0.id == mediaID }) {
            return item
        }
        return nil
    }

    /// 封面：优先使用播放时记录到的真实远程封面，其次再回退到目录自带的本地图
    var displayCoverURL: String? {
        let trimmed = coverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var displayArtName: String? {
        if displayCoverURL != nil { return nil }
        return catalogItem?.poster ?? catalogItem?.art
    }

    static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}

/// 观看历史持久化：播放器实时写入进度，详情页 / 发现页 / 我的 / 在看页统一读取
final class RexWatchHistoryStore: ObservableObject {
    static let shared = RexWatchHistoryStore()

    @Published private(set) var records: [RexWatchRecord] = []

    private let keyRecordsBase = "rex.watchHistory.v2"
    private let maxRecords = 60
    private var envObserver: NSObjectProtocol?

    private var keyRecords: String { RexEnvironmentScope.key(keyRecordsBase) }

    private init() {
        load()
        envObserver = NotificationCenter.default.addObserver(
            forName: RexEnvironmentScope.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.load()
        }
    }

    /// 写入 / 更新一条播放进度
    func record(_ newRecord: RexWatchRecord) {
        var rec = newRecord
        rec.title = rec.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rec.id.isEmpty, !rec.isLive else { return }
        rec.updatedAt = Date()
        if let idx = records.firstIndex(where: { $0.id == rec.id }) {
            let old = records[idx]
            let restarted = rec.position + 5 < old.position
            let switched = rec.streamURL != old.streamURL || rec.episodeIndex != old.episodeIndex || rec.episodeName != old.episodeName
            records[idx] = rec
            if restarted || switched {
                records.remove(at: idx)
                records.insert(rec, at: 0)
            }
        } else {
            records.insert(rec, at: 0)
        }
        if records.count > maxRecords {
            records = Array(records.prefix(maxRecords))
        }
        persist()
    }

    func latest(mediaID: String?, title: String) -> RexWatchRecord? {
        let norm = RexTitleMatcher.normalize(title)
        for rec in records where !rec.isLive {
            if let mediaID = mediaID, rec.mediaID == mediaID { return rec }
            let rt = RexTitleMatcher.normalize(rec.title)
            if !norm.isEmpty, rt == norm { return rec }
        }
        return nil
    }

    func record(forMediaID mediaID: String) -> RexWatchRecord? {
        records.first { $0.mediaID == mediaID }
    }

    /// 老记录没有封面（或封面过期）时，用详情页搜到的真实封面补齐；
    /// overwrite 为 true 时即使已有封面也替换（用于纠正历史记录里错的封面）
    func backfillCover(mediaID: String?, title: String, coverURL: String, overwrite: Bool = false) {
        let url = coverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return }
        let norm = RexTitleMatcher.normalize(title)
        var changed = false
        for idx in records.indices {
            let rec = records[idx]
            if !overwrite {
                guard rec.coverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            }
            let sameMedia = mediaID != nil && rec.mediaID == mediaID
            let sameTitle = !norm.isEmpty && RexTitleMatcher.normalize(rec.title) == norm
            if (sameMedia || sameTitle) && rec.coverURL != url {
                records[idx].coverURL = url
                changed = true
            }
        }
        if changed { persist() }
    }

    /// 标记为已观看（继续观看长按菜单）
    func markWatched(_ id: String) {
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }
        records[idx].position = max(records[idx].duration, records[idx].position)
        persist()
    }

    func remove(_ id: String) {
        records.removeAll { $0.id == id }
        persist()
    }

    func clearAll() {
        records.removeAll()
        persist()
    }

    /// 今天 / 近 7 天统计（「我的」页面展示）
    func watchedSeconds(on day: Date) -> Double {
        let cal = Calendar.current
        return records.filter { cal.isDate($0.updatedAt, inSameDayAs: day) }
            .reduce(0) { $0 + max(0, $1.isFinished ? $1.duration : $1.position) }
    }

    func watchedCount(on day: Date) -> (movies: Int, episodes: Int) {
        let cal = Calendar.current
        let todays = records.filter { cal.isDate($0.updatedAt, inSameDayAs: day) }
        var movies = 0
        var episodes = 0
        for rec in todays {
            if rec.episodeIndex != nil || rec.episodes.count > 1 {
                episodes += 1
            } else {
                movies += 1
            }
        }
        return (movies, episodes)
    }

    private func load() {
        // 切换环境时重新读取该环境自己的观看记录
        guard let data = UserDefaults.standard.data(forKey: keyRecords),
              let saved = try? JSONDecoder().decode([RexWatchRecord].self, from: data) else {
            records = []
            return
        }
        records = saved.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: keyRecords)
        }
    }
}

// MARK: - 播放器参数

/// 统一的播放参数：旧路由（.player / .playerWithHeaders / .playerSeries）与新的历史续播都转成它
struct RexPlayerSpec: Equatable {
    var url: String
    /// 播放器顶部显示的标题
    var title: String
    /// 历史记录 / 列表展示的影片名（不含集数）
    var mediaTitle: String? = nil
    var headers: [String: String] = [:]
    var historyKey: String? = nil
    var mediaID: String? = nil
    var coverURL: String? = nil
    var episodeName: String? = nil
    var episodeIndex: Int? = nil
    var sourceName: String? = nil
    var startPosition: Double = 0
    var isLive: Bool = false
    var isLocal: Bool = false
    var hit: CatSourceHit? = nil
    var episodes: [CatSourceEpisode] = []
    /// 猫源网盘/采集资源的完整剧集列表（用于播放页选集与自动下一集；切集时按 replay 重新解析）
    var resourceEpisodes: [CatSourceResourceEpisode] = []
    /// 猫源资源重新解析信息（地址失效时可自动重新解析）
    var replay: RexReplayDescriptor? = nil

    /// 历史记录主键：显式 key > 目录条目 mediaID > 标题归一化
    var resolvedHistoryKey: String? {
        if let key = historyKey, !key.isEmpty { return key }
        if let mediaID = mediaID, !mediaID.isEmpty { return "media:\(mediaID)" }
        let base = mediaTitle ?? RexTitleMatcher.baseTitle(title)
        let norm = RexTitleMatcher.normalize(base)
        return norm.isEmpty ? nil : "title:\(norm)"
    }

    var resolvedMediaTitle: String {
        if let mt = mediaTitle, !mt.isEmpty { return mt }
        if let hit = hit, !hit.title.isEmpty { return hit.title }
        let base = RexTitleMatcher.baseTitle(title)
        return base.isEmpty ? title : base
    }
}

// MARK: - 续播入口

enum RexPlaybackLauncher {
    /// 由观看记录生成续播参数：
    /// - 已看完自动切下一集；
    /// - 猫源 catvod 地址重新解析；
    /// - 猫源网盘/采集资源的本地代理地址（127.0.0.1）失效时自动重新解析，解析不出来返回 nil 由界面提示
    static func resumeSpec(for record: RexWatchRecord, mediaIDFallback: String? = nil) async -> RexPlayerSpec? {
        guard !record.isLive else { return nil }
        var epIndex = record.episodeIndex
        var epName = record.episodeName
        var url = record.streamURL
        var headers = record.headers
        var replay = record.replay
        var start = record.isFinished ? 0 : record.position
        let historyEpisodes = record.episodes
        let catEpisodes = historyEpisodes.map { CatSourceEpisode(id: $0.id, name: $0.name, url: $0.url) }
        let hit = record.hit?.asHit

        if record.isFinished, let idx = epIndex, idx + 1 < catEpisodes.count {
            let next = catEpisodes[idx + 1]
            epIndex = idx + 1
            epName = next.name
            url = next.url
            start = 0
            // 切到下一集后，若保存的 replay 还是上一集的，则不再适用
            replay = nil
        }

        // 1. catvod 占位地址：解析当前集
        if url.hasPrefix("catvod|") {
            guard let hit = hit, let idx = epIndex, catEpisodes.indices.contains(idx),
                  let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: catEpisodes[idx]),
                  !resolved.isEmpty else { return nil }
            url = resolved
        }

        // 2. 猫源资源 / 普通地址：本地代理地址或探测失败时，用 replay 重新解析
        if let descriptor = replay {
            let local = RexStreamProbe.isLocalHost(url)
            let reachable = local ? false : await RexStreamProbe.isReachable(url, headers: headers)
            if !reachable {
                if let fresh = await RexPlaybackResolver.resolve(descriptor) {
                    url = fresh.url
                    headers = fresh.headers.merging(headers) { new, _ in new }
                    replay = descriptor
                    RexLog.info(.app, "续播重新解析地址成功：\(descriptor.displayKey)")
                } else if local || url.isEmpty {
                    RexLog.warn(.app, "续播重新解析失败：\(descriptor.displayKey)")
                    return nil
                } else {
                    replay = nil
                }
            }
        }

        let lower = url.lowercased()
        guard lower.hasPrefix("http") || url.hasPrefix("file://") else { return nil }

        let baseTitle = record.title
        let displayTitle = epName.isEmpty ? baseTitle : "\(baseTitle) \(epName)"
        return RexPlayerSpec(
            url: url,
            title: displayTitle,
            mediaTitle: baseTitle,
            headers: headers,
            historyKey: record.id,
            mediaID: record.mediaID ?? mediaIDFallback ?? RexCatalog.matchID(title: baseTitle),
            coverURL: record.coverURL,
            episodeName: epName,
            episodeIndex: epIndex,
            sourceName: record.sourceName,
            startPosition: max(0, start),
            isLive: false,
            isLocal: lower.hasPrefix("file://"),
            hit: hit,
            episodes: catEpisodes,
            replay: replay
        )
    }

    /// 用观看记录同一片源播放指定集（1 起始）：
    /// - 当前正在看的集（未看完）直接复用 resumeSpec，保留播放位置；
    /// - 其他集从 0 开始：猫源列表按集数定位后重新解析，猫源网盘资源则按同一资源重新取剧集；
    /// - 记录里没有可用片源信息时返回 nil，由界面提示去「播放资源」选择。
    static func episodeSpec(for record: RexWatchRecord, episodeNumber: Int, mediaIDFallback: String? = nil) async -> RexPlayerSpec? {
        guard !record.isLive, episodeNumber > 0 else { return nil }
        let isSameEpisode = record.episodeNumber == episodeNumber
        if isSameEpisode && !record.isFinished {
            return await resumeSpec(for: record, mediaIDFallback: mediaIDFallback)
        }

        let catEpisodes = record.episodes.map { CatSourceEpisode(id: $0.id, name: $0.name, url: $0.url) }
        let hit = record.hit?.asHit
        var epName = record.episodeName
        var epIndex = record.episodeIndex
        var url = isSameEpisode ? record.streamURL : ""
        var headers = record.headers
        var replay: RexReplayDescriptor? = isSameEpisode ? record.replay : nil
        var resolvedIndex: Int?

        if !catEpisodes.isEmpty {
            let idx: Int?
            if isSameEpisode, let saved = record.episodeIndex, catEpisodes.indices.contains(saved) {
                idx = saved
            } else if isSameEpisode, let saved = record.episodeIndex, saved + 1 == episodeNumber, catEpisodes.indices.contains(episodeNumber - 1) {
                idx = episodeNumber - 1
            } else {
                idx = episodeIndex(forEpisodeNumber: episodeNumber, in: catEpisodes)
            }
            guard let found = idx, catEpisodes.indices.contains(found) else { return nil }
            resolvedIndex = found
            epName = catEpisodes[found].name
            if url.isEmpty { url = catEpisodes[found].url }
            if url.hasPrefix("catvod|") {
                guard let hit = hit,
                      let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: catEpisodes[found]),
                      !resolved.isEmpty else { return nil }
                url = resolved
                replay = .vod(hit: hit, episode: catEpisodes[found])
            } else if !isSameEpisode, replay == nil {
                // 采集源切集：用保存的 hit 重新生成该集的 replay，便于失效后自动重解析
                if let hit = hit {
                    replay = .vod(hit: hit, episode: catEpisodes[found])
                }
            }
        } else if let descriptor = record.replay, descriptor.kind == .catSourceResource, let resource = descriptor.resource {
            // 猫源网盘 / 采集资源：记录里只有当前集，重新拉一次同一资源的剧集列表，按集数匹配
            let catResources = RexResourceStore.shared.resources.filter { $0.kind == .catSource }
            let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: resource, catResources: catResources)
            guard let matched = matchResourceEpisode(episodeNumber, in: fetched.episodes) else { return nil }
            guard let fresh = await RexPlaybackResolver.resolve(.resource(resource, episode: matched)) else { return nil }
            url = fresh.url
            headers = fresh.headers.merging(record.headers) { new, _ in new }
            epName = matched.episodeLabel
            epIndex = matched.index
            replay = .resource(resource, episode: matched)
        } else if isSameEpisode {
            if url.hasPrefix("catvod|") {
                guard let hit = hit, let idx = record.episodeIndex, catEpisodes.indices.contains(idx),
                      let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: catEpisodes[idx]),
                      !resolved.isEmpty else { return nil }
                url = resolved
            }
        } else {
            return nil
        }

        let lower = url.lowercased()
        guard lower.hasPrefix("http") || url.hasPrefix("file://") else { return nil }

        let baseTitle = record.title
        let displayTitle = epName.isEmpty ? baseTitle : "\(baseTitle) \(epName)"
        return RexPlayerSpec(
            url: url,
            title: displayTitle,
            mediaTitle: baseTitle,
            headers: headers,
            historyKey: record.id,
            mediaID: record.mediaID ?? mediaIDFallback ?? RexCatalog.matchID(title: baseTitle),
            coverURL: record.coverURL,
            episodeName: epName,
            episodeIndex: resolvedIndex ?? epIndex,
            sourceName: record.sourceName,
            startPosition: 0,
            isLive: false,
            isLocal: lower.hasPrefix("file://"),
            hit: hit,
            episodes: catEpisodes,
            replay: replay
        )
    }

    /// 在片源剧集列表里按集数定位：先匹配集名里的数字，再退化到「第 N 集 → 下标 N-1」
    static func episodeIndex(forEpisodeNumber number: Int, in episodes: [CatSourceEpisode]) -> Int? {
        if let idx = episodes.firstIndex(where: { RexEpisodeNumber.parse($0.name) == number }) {
            return idx
        }
        let idx = number - 1
        return episodes.indices.contains(idx) ? idx : nil
    }

    /// 在猫源资源剧集列表里按集数定位：先匹配 episodeLabel 里的数字，再退化到「第 N 集 → index == N-1」
    static func matchResourceEpisode(_ number: Int, in episodes: [CatSourceResourceEpisode]) -> CatSourceResourceEpisode? {
        if let matched = episodes.first(where: { RexEpisodeNumber.parse($0.episodeLabel) == number }) {
            return matched
        }
        if let matched = episodes.first(where: { $0.index + 1 == number }) {
            return matched
        }
        let idx = number - 1
        return episodes.indices.contains(idx) ? episodes[idx] : nil
    }
}

// MARK: - 目录条目的真实封面缓存

/// 猫源 / 模块搜索会返回真实海报地址；缓存到本地后，待看 / 收藏 / 历史 / 详情页都优先展示真实封面，
/// 避免目录内置占位图和影片对不上时显示错误的封面。
final class RexCoverOverrideStore: ObservableObject {
    static let shared = RexCoverOverrideStore()

    @Published private(set) var covers: [String: String] = [:]

    private let keyCovers = "rex.coverOverrides.v1"

    private init() {
        if let saved = UserDefaults.standard.dictionary(forKey: keyCovers) as? [String: String] {
            covers = saved
        }
    }

    func url(for key: String) -> String? {
        let value = covers[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    func set(_ url: String, for key: String) {
        var trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("//") { trimmed = "https:" + trimmed }
        guard !key.isEmpty, trimmed.lowercased().hasPrefix("http"), covers[key] != trimmed else { return }
        covers[key] = trimmed
        UserDefaults.standard.set(covers, forKey: keyCovers)
    }
}
