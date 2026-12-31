import Foundation
import Combine

// MARK: - 发现源（长按底部按钮菜单里的「发现」分组）

enum RexDiscoverSourceID: String, CaseIterable, Codable, Identifiable {
    case home
    case avdb
    case rex
    case tmdb

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "首页"
        case .avdb: return "AVDB"
        case .rex: return "Rex 首页"
        case .tmdb: return "TMDB"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .avdb: return "square.stack.3d.up.fill"
        case .rex: return "sparkles"
        case .tmdb: return "film"
        }
    }

    var tintHex: UInt32 {
        switch self {
        case .home: return 0x2F6BFF
        case .avdb: return 0xF0A83C
        case .rex: return 0xE8557A
        case .tmdb: return 0x01B4E4
        }
    }
}

final class RexDiscoverStore: ObservableObject {
    static let shared = RexDiscoverStore()

    /// 全部发现源的顺序（包含被隐藏的，便于管理列表里恢复）
    @Published private(set) var order: [RexDiscoverSourceID] = RexDiscoverSourceID.allCases
    @Published private(set) var hidden: Set<RexDiscoverSourceID> = []
    @Published private(set) var selected: RexDiscoverSourceID = .home

    private let keySelected = "rex.discover.selected.v1"
    private let keyOrder = "rex.discover.order.v1"
    private let keyHidden = "rex.discover.hidden.v1"

    private init() {
        load()
    }

    var visible: [RexDiscoverSourceID] {
        order.filter { !hidden.contains($0) }
    }

    func isHidden(_ id: RexDiscoverSourceID) -> Bool {
        hidden.contains(id)
    }

    func select(_ id: RexDiscoverSourceID) {
        guard visible.contains(id), id != selected else { return }
        selected = id
        persist()
        RexLog.info(.app, "切换发现源：\(id.title)")
    }

    func setHidden(_ hiddenFlag: Bool, for id: RexDiscoverSourceID) {
        if hiddenFlag {
            guard visible.count > 1 else { return }
            hidden.insert(id)
            if selected == id, let fallback = visible.first {
                selected = fallback
            }
        } else {
            hidden.remove(id)
        }
        persist()
    }

    func move(_ id: RexDiscoverSourceID, offset: Int) {
        guard let idx = order.firstIndex(of: id) else { return }
        let target = idx + offset
        guard order.indices.contains(target) else { return }
        order.swapAt(idx, target)
        persist()
    }

    func reset() {
        order = RexDiscoverSourceID.allCases
        hidden = []
        selected = .home
        persist()
        RexLog.info(.app, "恢复默认发现源")
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let saved = defaults.stringArray(forKey: keyOrder) {
            let ids = saved.compactMap { RexDiscoverSourceID(rawValue: $0) }
            let missing = RexDiscoverSourceID.allCases.filter { !ids.contains($0) }
            order = ids + missing
        }
        if let saved = defaults.stringArray(forKey: keyHidden) {
            hidden = Set(saved.compactMap { RexDiscoverSourceID(rawValue: $0) })
        }
        if let raw = defaults.string(forKey: keySelected),
           let id = RexDiscoverSourceID(rawValue: raw) {
            selected = id
        }
        if hidden.contains(selected), let fallback = visible.first {
            selected = fallback
        }
        if visible.isEmpty {
            hidden = []
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(order.map { $0.rawValue }, forKey: keyOrder)
        defaults.set(hidden.map { $0.rawValue }, forKey: keyHidden)
        defaults.set(selected.rawValue, forKey: keySelected)
    }
}

// MARK: - 长按底部按钮菜单的「打开」分组

enum RexDockOpenEntry: String, CaseIterable, Codable, Identifiable {
    case watching
    case watchlist
    case favorites
    case downloads
    case calendar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .watching: return "在看"
        case .watchlist: return "待看"
        case .favorites: return "收藏"
        case .downloads: return "下载"
        case .calendar: return "日历"
        }
    }

    var symbol: String {
        switch self {
        case .watching: return "play.rectangle.fill"
        case .watchlist: return "bookmark.fill"
        case .favorites: return "heart.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .calendar: return "calendar"
        }
    }
}

final class RexDockMenuStore: ObservableObject {
    static let shared = RexDockMenuStore()

    @Published private(set) var order: [RexDockOpenEntry] = RexDockOpenEntry.allCases
    @Published private(set) var hidden: Set<RexDockOpenEntry> = []

    private let keyOrder = "rex.dockmenu.order.v1"
    private let keyHidden = "rex.dockmenu.hidden.v1"

    private init() {
        load()
    }

    var visibleOpenEntries: [RexDockOpenEntry] {
        order.filter { !hidden.contains($0) }
    }

    func isHidden(_ entry: RexDockOpenEntry) -> Bool {
        hidden.contains(entry)
    }

    func setHidden(_ hiddenFlag: Bool, for entry: RexDockOpenEntry) {
        if hiddenFlag {
            guard visibleOpenEntries.count > 1 else { return }
            hidden.insert(entry)
        } else {
            hidden.remove(entry)
        }
        persist()
    }

    func move(_ entry: RexDockOpenEntry, offset: Int) {
        guard let idx = order.firstIndex(of: entry) else { return }
        let target = idx + offset
        guard order.indices.contains(target) else { return }
        order.swapAt(idx, target)
        persist()
    }

    func reset() {
        order = RexDockOpenEntry.allCases
        hidden = []
        persist()
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let saved = defaults.stringArray(forKey: keyOrder) {
            let entries = saved.compactMap { RexDockOpenEntry(rawValue: $0) }
            let missing = RexDockOpenEntry.allCases.filter { !entries.contains($0) }
            order = entries + missing
        }
        if let saved = defaults.stringArray(forKey: keyHidden) {
            hidden = Set(saved.compactMap { RexDockOpenEntry(rawValue: $0) })
        }
        if visibleOpenEntries.isEmpty {
            hidden = []
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(order.map { $0.rawValue }, forKey: keyOrder)
        defaults.set(hidden.map { $0.rawValue }, forKey: keyHidden)
    }
}

// MARK: - 个人片单（待看 / 收藏 / 下载）

final class RexPersonalStore: ObservableObject {
    static let shared = RexPersonalStore()

    @Published private(set) var watchlistIDs: [String] = []
    @Published private(set) var favoriteIDs: [String] = []

    private let keyWatchlistBase = "rex.personal.watchlist.v1"
    private let keyFavoritesBase = "rex.personal.favorites.v1"
    private var envObserver: NSObjectProtocol?

    private var keyWatchlist: String { RexEnvironmentScope.key(keyWatchlistBase) }
    private var keyFavorites: String { RexEnvironmentScope.key(keyFavoritesBase) }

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

    // 待看

    func isWatchlisted(_ id: String) -> Bool {
        watchlistIDs.contains(id)
    }

    @discardableResult
    func toggleWatchlist(_ id: String) -> Bool {
        if watchlistIDs.contains(id) {
            watchlistIDs.removeAll { $0 == id }
            persist()
            return false
        }
        watchlistIDs.insert(id, at: 0)
        persist()
        return true
    }

    func addWatchlist(_ id: String) {
        guard !watchlistIDs.contains(id) else { return }
        watchlistIDs.insert(id, at: 0)
        persist()
    }

    func removeWatchlist(_ id: String) {
        watchlistIDs.removeAll { $0 == id }
        persist()
    }

    // 收藏

    func isFavorite(_ id: String) -> Bool {
        favoriteIDs.contains(id)
    }

    @discardableResult
    func toggleFavorite(_ id: String) -> Bool {
        if favoriteIDs.contains(id) {
            favoriteIDs.removeAll { $0 == id }
            persist()
            return false
        }
        favoriteIDs.insert(id, at: 0)
        persist()
        return true
    }

    func removeFavorite(_ id: String) {
        favoriteIDs.removeAll { $0 == id }
        persist()
    }

    var watchlistItems: [MediaItem] {
        watchlistIDs.compactMap { id in RexCatalog.all.first(where: { $0.id == id }) }
    }

    var favoriteItems: [MediaItem] {
        favoriteIDs.compactMap { id in RexCatalog.all.first(where: { $0.id == id }) }
    }

    private func load() {
        let defaults = UserDefaults.standard
        // 切换环境时先清空，再读取当前环境自己的待看 / 收藏
        watchlistIDs = defaults.stringArray(forKey: keyWatchlist) ?? []
        favoriteIDs = defaults.stringArray(forKey: keyFavorites) ?? []
        // 旧版本首次启动时写入的示例待看（热门前 4 部）不是用户主动添加的，升级后清掉（仅默认环境）
        let seedClearedKey = "rex.personal.watchlist.seedCleared.v2"
        if RexEnvironmentScope.currentID == "default", !defaults.bool(forKey: seedClearedKey) {
            let seeded = Set(RexCatalog.trending.prefix(4).map { $0.id })
            let cleaned = watchlistIDs.filter { !seeded.contains($0) }
            if cleaned.count != watchlistIDs.count {
                watchlistIDs = cleaned
                defaults.set(watchlistIDs, forKey: keyWatchlist)
            }
            defaults.set(true, forKey: seedClearedKey)
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(watchlistIDs, forKey: keyWatchlist)
        defaults.set(favoriteIDs, forKey: keyFavorites)
    }
}

// MARK: - 下载记录

struct RexDownloadRecord: Codable, Identifiable, Hashable {
    let id: String
    let mediaID: String
    let title: String
    let quality: String
    let sizeText: String
    let progress: Double
}

final class RexDownloadStore: ObservableObject {
    static let shared = RexDownloadStore()

    @Published private(set) var items: [RexDownloadRecord] = []

    private let keyItems = "rex.downloads.v1"

    private init() {
        load()
    }

    func add(_ record: RexDownloadRecord) {
        guard !items.contains(where: { $0.id == record.id }) else { return }
        items.insert(record, at: 0)
        persist()
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        persist()
    }

    func clear() {
        items.removeAll()
        persist()
    }

    private func load() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: keyItems),
              let saved = try? JSONDecoder().decode([RexDownloadRecord].self, from: data) else { return }
        items = saved
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: keyItems)
        }
    }
}


// MARK: - 追剧日历提醒

/// 非本地目录影片（搜索 / 猫源详情 / 网盘资源）加入追剧日历后保存的轻量信息
struct RexCalendarSavedItem: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let poster: String
    let subtitle: String
    var year: Int = 0
    var tmdbID: Int = 0
    /// Trakt 上的真实原名（英文），由 Watchlist 回读得到，用于通用匹配任意影片
    var traktTitle: String = ""
    var traktID: Int = 0
    /// 最近一次从 Trakt / 本地排播匹配到的更新日期 yyyy-MM-dd
    var nextAirDate: String = ""
    /// 集数信息，例如 "S01E12 · 标题" 或 "第 207 集"
    var nextEpisodeLine: String = ""
    /// 手动设置的每周更新日（1=周日 ... 7=周六，与 Calendar.component(.weekday) 一致）
    var weekday: Int = 0
    /// 手动设置的更新时间 HH:mm
    var updateTime: String = ""
    /// 是否已同步到 Trakt Watchlist
    var traktSynced: Bool = false

    /// 日历里展示的更新信息：优先真实排播，其次手动周更新，最后明确告知同步状态
    var scheduleLine: String {
        let dateText = nextAirDate.isEmpty ? "" : Self.shortDate(nextAirDate)
        if !dateText.isEmpty && !nextEpisodeLine.isEmpty {
            return "\(dateText) 更新 · \(nextEpisodeLine)"
        }
        if !dateText.isEmpty { return "\(dateText) 更新" }
        if weekday >= 1 && weekday <= 7 {
            let names = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            return "每\(names[weekday])\(updateTime.isEmpty ? "" : " \(updateTime)") 更新"
        }
        if traktSynced { return "已同步 Trakt · 暂无排播时间" }
        return subtitle.isEmpty ? "已加入追剧日历" : subtitle
    }

    private static func shortDate(_ raw: String) -> String {
        let parts = raw.split(separator: "-")
        guard parts.count == 3 else { return raw }
        return "\(parts[1])/\(parts[2])"
    }

    init(id: String, title: String, poster: String = "", subtitle: String = "", year: Int = 0, tmdbID: Int = 0) {
        self.id = id
        self.title = title
        self.poster = poster
        self.subtitle = subtitle
        self.year = year
        self.tmdbID = tmdbID
    }

    /// 兼容 v3.36 及更早的旧记录：新增字段缺失时回退默认值，避免整条中文标题与海报丢失
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        poster = try c.decodeIfPresent(String.self, forKey: .poster) ?? ""
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        year = try c.decodeIfPresent(Int.self, forKey: .year) ?? 0
        tmdbID = try c.decodeIfPresent(Int.self, forKey: .tmdbID) ?? 0
        traktTitle = try c.decodeIfPresent(String.self, forKey: .traktTitle) ?? ""
        traktID = try c.decodeIfPresent(Int.self, forKey: .traktID) ?? 0
        nextAirDate = try c.decodeIfPresent(String.self, forKey: .nextAirDate) ?? ""
        nextEpisodeLine = try c.decodeIfPresent(String.self, forKey: .nextEpisodeLine) ?? ""
        weekday = try c.decodeIfPresent(Int.self, forKey: .weekday) ?? 0
        updateTime = try c.decodeIfPresent(String.self, forKey: .updateTime) ?? ""
        traktSynced = try c.decodeIfPresent(Bool.self, forKey: .traktSynced) ?? false
    }
}

final class RexCalendarReminderStore: ObservableObject {
    static let shared = RexCalendarReminderStore()

    @Published private(set) var itemIDs: [String] = []
    @Published private(set) var savedItems: [RexCalendarSavedItem] = []

    private let keyIDsBase = "rex.calendar.reminders.v1"
    private let keySavedBase = "rex.calendar.saved.v1"
    private var envObserver: NSObjectProtocol?

    private var keyIDs: String { RexEnvironmentScope.key(keyIDsBase) }
    private var keySaved: String { RexEnvironmentScope.key(keySavedBase) }
    private var lastBulkSyncAt: Date?

    private init() {
        reload()
        envObserver = NotificationCenter.default.addObserver(
            forName: RexEnvironmentScope.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reload()
        }
    }

    private func reload() {
        let defaults = UserDefaults.standard
        itemIDs = defaults.stringArray(forKey: keyIDs) ?? []
        if let data = defaults.data(forKey: keySaved),
           let decoded = try? JSONDecoder().decode([RexCalendarSavedItem].self, from: data) {
            savedItems = decoded
        } else {
            savedItems = []
        }
        // 迁移旧版记录：itemIDs 中的本地影片若缺少 savedItem，补建一条，确保总览、日期与手动更新对任意影片一致
        var missing: [RexCalendarSavedItem] = []
        for id in itemIDs where !savedItems.contains(where: { $0.id == id }) {
            if let local = RexCatalog.all.first(where: { $0.id == id }) {
                missing.append(RexCalendarSavedItem(
                    id: local.id, title: local.title, poster: local.posterURL,
                    subtitle: local.genreLine, year: local.year, tmdbID: local.tmdbID
                ))
            }
        }
        if !missing.isEmpty {
            savedItems.append(contentsOf: missing)
            persist()
        }
    }

    func isReminded(_ id: String) -> Bool {
        itemIDs.contains(id)
    }

    @discardableResult
    func toggle(_ id: String) -> Bool {
        if let local = RexCatalog.all.first(where: { $0.id == id }) {
            return toggleSaved(
                id: local.id,
                title: local.title,
                poster: local.posterURL,
                subtitle: local.genreLine,
                year: local.year,
                tmdbID: local.tmdbID,
                originalTitle: local.originalTitle
            )
        }
        if let idx = itemIDs.firstIndex(of: id) {
            itemIDs.remove(at: idx)
            savedItems.removeAll { $0.id == id }
            persist()
            return false
        }
        itemIDs.insert(id, at: 0)
        persist()
        return true
    }

    /// 加入 / 移出追剧日历：任意影片都建立统一记录（本地目录 / 猫源 / 搜索一致），
    /// 并同步写入 / 移出 Trakt Watchlist，随后回读 Trakt 原名与排播
    @discardableResult
    func toggleSaved(id: String, title: String, poster: String = "", subtitle: String = "", year: Int = 0, tmdbID: Int = 0, originalTitle: String = "") -> Bool {
        if let idx = itemIDs.firstIndex(of: id) {
            itemIDs.remove(at: idx)
            let removed = savedItems.first { $0.id == id }
            savedItems.removeAll { $0.id == id }
            persist()
            let traktName = removed?.traktTitle ?? ""
            pushWatchlistRemove(
                title: traktName.isEmpty ? (removed?.title ?? title) : traktName,
                year: removed?.year ?? year,
                tmdbID: removed?.tmdbID ?? tmdbID
            )
            return false
        }
        itemIDs.insert(id, at: 0)
        let local = RexCatalog.all.first { $0.id == id }
        let record = RexCalendarSavedItem(
            id: id,
            title: local?.title ?? title,
            poster: local?.posterURL.isEmpty == false ? local!.posterURL : poster,
            subtitle: local?.genreLine.isEmpty == false ? local!.genreLine : subtitle,
            year: year > 0 ? year : (local?.year ?? 0),
            tmdbID: tmdbID > 0 ? tmdbID : (local?.tmdbID ?? 0)
        )
        savedItems.removeAll { $0.id == id }
        savedItems.insert(record, at: 0)
        persist()
        pushWatchlistAdd(
            title: title,
            originalTitle: originalTitle.isEmpty ? (local?.originalTitle ?? "") : originalTitle,
            year: record.year,
            tmdbID: record.tmdbID,
            id: id
        )
        return true
    }

    func add(_ id: String) {
        guard !itemIDs.contains(id) else { return }
        if let item = RexCatalog.all.first(where: { $0.id == id }) {
            toggleSaved(id: item.id, title: item.title, poster: item.posterURL,
                        subtitle: item.genreLine, year: item.year, tmdbID: item.tmdbID,
                        originalTitle: item.originalTitle)
        } else {
            itemIDs.insert(id, at: 0)
            persist()
        }
    }

    func remove(_ id: String) {
        let saved = savedItems.first { $0.id == id }
        let local = RexCatalog.all.first { $0.id == id }
        itemIDs.removeAll { $0 == id }
        savedItems.removeAll { $0.id == id }
        persist()
        pushWatchlistRemove(
            title: saved?.title ?? local?.title ?? "",
            year: saved?.year ?? local?.year ?? 0,
            tmdbID: saved?.tmdbID ?? local?.tmdbID ?? 0
        )
    }

    /// 升级前已加入、但还没同步到 Trakt 的旧记录：进入总览时自动补同步，保证两端追剧清单一致
    func syncUnsyncedToTrakt() {
        Task { @MainActor in
            guard RexTraktService.shared.isConnected else { return }
            if let last = lastBulkSyncAt, Date().timeIntervalSince(last) < 60 { return }
            lastBulkSyncAt = Date()
            let pending = savedItems.filter { !$0.traktSynced }
            guard !pending.isEmpty else { return }
            for item in pending {
                let ok = await RexTraktService.shared.syncWatchlistAdd(
                    title: item.title,
                    originalTitle: item.traktTitle.isEmpty ? "" : item.traktTitle,
                    year: item.year,
                    tmdbID: item.tmdbID
                )
                if ok { self.markSynced(item.id, value: true) }
            }
            await RexTraktService.shared.refreshWatchlistAndCalendar()
        }
    }

    /// 手动搜索后把本地影片绑定到选定的 Trakt 剧集，并写入 Trakt Watchlist
    func bindTrakt(id: String, show: RexTraktWatchlistShow) {
        guard let idx = savedItems.firstIndex(where: { $0.id == id }) else { return }
        savedItems[idx].traktTitle = show.title
        savedItems[idx].traktID = show.traktID ?? 0
        if let tmdb = show.tmdbID, tmdb > 0 { savedItems[idx].tmdbID = tmdb }
        savedItems[idx].traktSynced = true
        persist()
        Task { @MainActor in
            let ok = await RexTraktService.shared.syncWatchlistAddByID(traktID: show.traktID ?? 0)
            if !ok { self.markSynced(id, value: false) }
            await RexTraktService.shared.refreshWatchlistAndCalendar()
        }
    }

    /// 手动补充某部剧的每周更新时间（Trakt 没有国产动画排播时仍能在日历里显示）
    func updateSchedule(id: String, weekday: Int, time: String) {
        guard let idx = savedItems.firstIndex(where: { $0.id == id }) else { return }
        savedItems[idx].weekday = weekday
        savedItems[idx].updateTime = time
        persist()
    }

    /// Trakt 刷新后：回读 Watchlist 的真实原名与 TMDB ID，并把排播回填到任意已加入的影片
    func applyTraktSync(entries: [RexTraktCalendarEntry],
                        watching: [RexTraktWatchingShow],
                        watchlist: [RexTraktWatchlistShow] = [],
                        connected: Bool = false) {
        guard !savedItems.isEmpty else { return }
        var changed = false
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        // 优先取未来的下一集，没有未来排播时再退回最近一集
        let future = entries.filter { $0.airDate >= Date() }
        let candidates = future.isEmpty ? entries : future
        for i in savedItems.indices {
            let item = savedItems[i]
            // 1) 通过 Trakt Watchlist 自动建立「中文片名 ↔ Trakt 原名 + TMDB ID」映射
            let wl = watchlist.first { w in
                (item.tmdbID > 0 && w.tmdbID == item.tmdbID) ||
                (item.traktID > 0 && w.traktID == item.traktID) ||
                (!item.traktTitle.isEmpty && RexTraktLocalMatch.isSameShow(item.traktTitle, w.title, tmdbL: item.tmdbID, tmdbR: w.tmdbID ?? 0)) ||
                RexTraktLocalMatch.isSameShow(item.title, w.title, tmdbL: item.tmdbID, tmdbR: w.tmdbID ?? 0)
            }
            if let wl {
                if savedItems[i].traktTitle != wl.title {
                    savedItems[i].traktTitle = wl.title
                    changed = true
                }
                if let tid = wl.tmdbID, tid > 0, savedItems[i].tmdbID != tid {
                    savedItems[i].tmdbID = tid
                    changed = true
                }
                if let tid = wl.traktID, tid > 0, savedItems[i].traktID != tid {
                    savedItems[i].traktID = tid
                    changed = true
                }
            }
            let inWatchlist = connected ? (wl != nil) : savedItems[i].traktSynced
            // 2) 用回填后的 ID / 原名匹配排播，不依赖硬编码别名
            let cur = savedItems[i]
            let hit = candidates.first { e in
                (cur.tmdbID > 0 && e.tmdbID == cur.tmdbID) ||
                (!cur.traktTitle.isEmpty && RexTraktLocalMatch.isSameShow(e.showTitle, cur.traktTitle, tmdbL: e.tmdbID ?? 0, tmdbR: cur.tmdbID)) ||
                RexTraktLocalMatch.isSameShow(e.showTitle, cur.title, tmdbL: e.tmdbID ?? 0, tmdbR: cur.tmdbID)
            }
            let next = watching.first { w in
                (cur.tmdbID > 0 && w.tmdbID == cur.tmdbID) ||
                (!cur.traktTitle.isEmpty && RexTraktLocalMatch.isSameShow(w.title, cur.traktTitle, tmdbL: w.tmdbID ?? 0, tmdbR: cur.tmdbID)) ||
                RexTraktLocalMatch.isSameShow(w.title, cur.title, tmdbL: w.tmdbID ?? 0, tmdbR: cur.tmdbID)
            }
            var airDate = ""
            var epLine = ""
            if let hit {
                airDate = f.string(from: hit.airDate)
                epLine = hit.episodeLine
            } else if let next, let d = next.nextAirDate {
                airDate = f.string(from: d)
                epLine = next.nextEpisodeLine
            }
            if savedItems[i].traktSynced != inWatchlist ||
                savedItems[i].nextAirDate != airDate ||
                savedItems[i].nextEpisodeLine != epLine {
                savedItems[i].traktSynced = inWatchlist
                savedItems[i].nextAirDate = airDate
                savedItems[i].nextEpisodeLine = epLine
                changed = true
            }
        }
        if changed { persist() }
    }

    /// 某天有更新的「已加入追剧日历」影片 ID（本地排播 / Trakt 排播 / 手动周更新）
    func scheduledIDs(on date: Date, traktEntries: [RexTraktCalendarEntry] = []) -> Set<String> {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let key = f.string(from: date)
        let weekday = Calendar.current.component(.weekday, from: date)
        var out = Set<String>()
        for item in items where item.dateLine == key { out.insert(item.id) }
        for saved in savedItems {
            if saved.nextAirDate == key || saved.weekday == weekday {
                out.insert(saved.id)
            }
        }
        for entry in traktEntries where Calendar.current.isDate(entry.airDate, inSameDayAs: date) {
            if let matched = RexTraktLocalMatch.savedItem(for: entry, in: savedItems) {
                out.insert(matched.id)
            }
        }
        return out
    }

    private func markSynced(_ id: String, value: Bool) {
        guard let idx = savedItems.firstIndex(where: { $0.id == id }),
              savedItems[idx].traktSynced != value else { return }
        savedItems[idx].traktSynced = value
        persist()
    }

    private func pushWatchlistAdd(title: String, originalTitle: String, year: Int, tmdbID: Int, id: String) {
        guard !title.isEmpty else { return }
        Task { @MainActor in
            guard RexTraktService.shared.isConnected else { return }
            let ok = await RexTraktService.shared.syncWatchlistAdd(
                title: title, originalTitle: originalTitle, year: year, tmdbID: tmdbID
            )
            if ok {
                self.markSynced(id, value: true)
                // 立刻回读 Trakt 原名与排播，让新加入的任意影片马上出现在总览和日期上
                await RexTraktService.shared.refreshWatchlistAndCalendar()
            }
        }
    }

    private func pushWatchlistRemove(title: String, year: Int, tmdbID: Int) {
        guard !title.isEmpty else { return }
        Task { @MainActor in
            guard RexTraktService.shared.isConnected else { return }
            let ok = await RexTraktService.shared.syncWatchlistRemove(title: title, year: year, tmdbID: tmdbID)
            if ok { await RexTraktService.shared.refreshWatchlistAndCalendar() }
        }
    }

    var items: [MediaItem] {
        itemIDs.compactMap { id in RexCatalog.all.first(where: { $0.id == id }) }
    }

    var totalCount: Int { itemIDs.count }

    private func persist() {
        UserDefaults.standard.set(itemIDs, forKey: keyIDs)
        if let data = try? JSONEncoder().encode(savedItems) {
            UserDefaults.standard.set(data, forKey: keySaved)
        }
    }
}
