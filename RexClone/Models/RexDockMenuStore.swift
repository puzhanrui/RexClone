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
    }

    func isReminded(_ id: String) -> Bool {
        itemIDs.contains(id)
    }

    @discardableResult
    func toggle(_ id: String) -> Bool {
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

    /// 加入 / 移出追剧日历；不在本地目录里的影片会同时保存标题、封面与副标题，日历页可直接展示
    @discardableResult
    func toggleSaved(id: String, title: String, poster: String = "", subtitle: String = "") -> Bool {
        if let idx = itemIDs.firstIndex(of: id) {
            itemIDs.remove(at: idx)
            savedItems.removeAll { $0.id == id }
            persist()
            return false
        }
        itemIDs.insert(id, at: 0)
        if !RexCatalog.all.contains(where: { $0.id == id }) {
            savedItems.removeAll { $0.id == id }
            savedItems.insert(
                RexCalendarSavedItem(id: id, title: title, poster: poster, subtitle: subtitle),
                at: 0
            )
        }
        persist()
        return true
    }

    func add(_ id: String) {
        guard !itemIDs.contains(id) else { return }
        itemIDs.insert(id, at: 0)
        persist()
    }

    func remove(_ id: String) {
        itemIDs.removeAll { $0 == id }
        savedItems.removeAll { $0.id == id }
        persist()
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
