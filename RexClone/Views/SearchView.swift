import SwiftUI
import UIKit
import ImageIO
import CryptoKit

// MARK: - Douban search

struct DoubanHit: Identifiable, Decodable, Equatable, Hashable {
    let id: String
    let title: String
    let img: String?
    let sub_title: String?
    let year: String?
    let episode: String?
    let url: String?
    let type: String?

    var isCelebrity: Bool { type == "celebrity" }
    var isSeries: Bool {
        guard let episode = episode, !episode.isEmpty, episode != "0" else { return false }
        return true
    }
    var yearText: String { (year?.isEmpty ?? true) ? "—" : (year ?? "—") }
}

enum DoubanSearchService {
    static func suggest(_ query: String) async throws -> [DoubanHit] {
        var comps = URLComponents(string: "https://movie.douban.com/j/subject_suggest")!
        comps.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("https://movie.douban.com/", forHTTPHeaderField: "Referer")
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode([DoubanHit].self, from: data)
    }
}

final class RexRemoteImageCache {
    static let shared = RexRemoteImageCache()
    private let cache = NSCache<NSString, UIImage>()
    private let inFlightLock = NSLock()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private init() {
        cache.totalCostLimit = 260 * 1024 * 1024
    }

    /// 内存缓存键带上解码尺寸：同一张图按列表缩略图 / 全屏背景分别缓存，避免互相覆盖
    private func memoryKey(_ key: String, maxPixel: CGFloat) -> String {
        "\(key)#\(Int(maxPixel.rounded()))"
    }

    func image(for key: String, maxPixel: CGFloat = 600) -> UIImage? {
        cache.object(forKey: memoryKey(key, maxPixel: maxPixel) as NSString)
    }

    func store(_ image: UIImage, for key: String, maxPixel: CGFloat = 600) {
        let pixels = image.size.width * image.size.height * image.scale * image.scale
        cache.setObject(image, forKey: memoryKey(key, maxPixel: maxPixel) as NSString, cost: max(1, Int(pixels * 4)))
    }

    /// 后台线程读取磁盘缓存 / 下载 + 下采样解码，完成后写入内存与磁盘缓存；视图层只在主线程接收结果。
    /// 同一 URL + 尺寸并发请求会复用同一个任务，避免列表里重复下载同一张图。
    /// 默认 600px 足够列表封面（最大约 150pt@3x=450px）；全屏背景等大图传入更大的 maxPixel。
    func load(_ raw: String, maxPixel: CGFloat = 600) async -> UIImage? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let mKey = memoryKey(key, maxPixel: maxPixel)
        if let cached = cache.object(forKey: mKey as NSString) { return cached }

        inFlightLock.lock()
        if let existing = inFlight[mKey] {
            inFlightLock.unlock()
            return await existing.value
        }
        let task = Task.detached(priority: .userInitiated) { () -> UIImage? in
            // 1. 先读磁盘缓存，秒出封面、离线也能显示
            if let diskData = Self.readDisk(key: key) {
                let img = Self.downsample(data: diskData, maxPixel: maxPixel) ?? UIImage(data: diskData)
                if let img = img { return img }
            }
            // 2. 再走网络
            guard let url = URL(string: key) else { return nil }
            let data = await Self.fetchImageData(url: url)
            guard let payload = data, !payload.isEmpty else { return nil }
            guard let img = Self.downsample(data: payload, maxPixel: maxPixel) else { return nil }
            Self.writeDisk(key: key, data: payload)
            return img
        }
        inFlight[mKey] = task
        inFlightLock.unlock()

        let decoded = await task.value
        inFlightLock.lock()
        // 同一 key 在任务存续期间只会有一个条目，直接移除即可
        inFlight.removeValue(forKey: mKey)
        inFlightLock.unlock()

        if let decoded = decoded {
            store(decoded, for: key, maxPixel: maxPixel)
        }
        return decoded
    }


    /// 仅对豆瓣图床带 Referer；其他站点（猫源 / TMDB 等）不带伪造 Referer，避免被防盗链拒绝；
    /// 带 Referer 的请求失败后再无 Referer 重试一次。
    private static func fetchImageData(url: URL) async -> Data? {
        func perform(withReferer referer: String?) async -> Data? {
            var request = URLRequest(url: url)
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            request.setValue("image/avif,image/webp,image/apng,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
            if let referer = referer {
                request.setValue(referer, forHTTPHeaderField: "Referer")
            }
            request.timeoutInterval = 8
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty else { return nil }
            return data
        }
        let host = (url.host ?? "").lowercased()
        if host.contains("douban") {
            if let data = await perform(withReferer: "https://movie.douban.com/") { return data }
        }
        return await perform(withReferer: nil)
    }

    // MARK: - Disk cache (Caches/RexImageCache)

    private static let diskQueue = DispatchQueue(label: "rex.remoteimage.disk", qos: .utility)
    private static let diskDirectory: URL? = {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("RexImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static func diskPath(for key: String) -> URL? {
        guard let dir = diskDirectory else { return nil }
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(digest + ".img")
    }

    private static func readDisk(key: String) -> Data? {
        guard let path = diskPath(for: key) else { return nil }
        return diskQueue.sync {
            guard let data = try? Data(contentsOf: path), !data.isEmpty else { return nil }
            // 30 天未访问则视为过期，重新拉取
            if let attrs = try? FileManager.default.attributesOfItem(atPath: path.path),
               let date = attrs[.modificationDate] as? Date,
               Date().timeIntervalSince(date) > 30 * 24 * 3600 {
                return nil
            }
            return data
        }
    }

    private static func writeDisk(key: String, data: Data) {
        guard let path = diskPath(for: key), data.count < 8 * 1024 * 1024 else { return }
        diskQueue.async {
            try? data.write(to: path, options: .atomic)
            trimDiskIfNeeded()
        }
    }

    /// 控制磁盘缓存规模：超过 600 个文件时按最久未使用清理
    private static func trimDiskIfNeeded() {
        guard let dir = diskDirectory,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return }
        guard files.count > 600 else { return }
        let sorted = files.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for file in sorted.prefix(files.count - 500) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func downsample(data: Data, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        if let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return UIImage(cgImage: thumb)
        }
        return UIImage(data: data)
    }
}

struct RexRemoteImage: View {
    let urlString: String?
    /// 解码后的最长边像素；列表封面默认 600 已足够清晰，全屏大图可传 2200
    let maxPixel: CGFloat
    /// 下载或解码失败时回调（用于调用方回退本地封面 / 占位图）
    let onFailure: (() -> Void)?
    @State private var image: UIImage?
    @State private var loadedURL: String?

    init(urlString: String?, maxPixel: CGFloat = 600, onFailure: (() -> Void)? = nil) {
        self.urlString = urlString
        self.maxPixel = maxPixel
        self.onFailure = onFailure
        if let key = urlString?.trimmingCharacters(in: .whitespacesAndNewlines),
           !key.isEmpty,
           let cached = RexRemoteImageCache.shared.image(for: key, maxPixel: maxPixel) {
            _image = State(initialValue: cached)
        } else {
            _image = State(initialValue: nil)
        }
    }

    var body: some View {
        ZStack {
            Color(hex: 0x2E2A45)
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 18))
                    .foregroundColor(Color.white.opacity(0.35))
            }
        }
        .task(id: urlString, priority: .userInitiated) {
            await load()
        }
    }

    private func load() async {
        guard let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
        // 已成功加载过同一地址，避免视图重算时重复走缓存查询
        if loadedURL == raw && image != nil { return }
        // 命中内存缓存先同步显示，避免闪一下占位图
        if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: maxPixel) {
            image = cached
            loadedURL = raw
            return
        }
        // 下载 + 下采样解码全部放到后台线程，避免滚动/刷新时在主线程序列化解码图片造成掉帧
        if let decoded = await RexRemoteImageCache.shared.load(raw, maxPixel: maxPixel), !Task.isCancelled {
            image = decoded
            loadedURL = raw
            return
        }
        // 首次失败（网络抖动 / 图床超时）后短暂重试一次
        guard !Task.isCancelled else { return }
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }
        if let decoded = await RexRemoteImageCache.shared.load(raw, maxPixel: maxPixel), !Task.isCancelled {
            image = decoded
            loadedURL = raw
            return
        }
        guard !Task.isCancelled else { return }
        onFailure?()
    }
}

// MARK: - Search page

struct SearchView: View {
    @EnvironmentObject private var router: RexRouter

    @ObservedObject private var store = RexSearchStore.shared
    @ObservedObject private var recentStore = RexRecentOpenedStore.shared
    @ObservedObject private var sourceStore = RexSearchSourceStore.shared
    @ObservedObject private var historyStore = RexSearchHistoryStore.shared
    @ObservedObject private var browseStore = RexSearchBrowseStore.shared
    @State private var typeFilter = "不限"
    @State private var genreFilter = "不限"
    @State private var yearFilter = "不限"
    @State private var expandedSections: Set<String> = []
    /// 默认页各分区的展开状态：默认空 = 收起（横向小卡片），展开后变为纵向大卡片列表
    @State private var expandedBrowseSections: Set<String> = []
    @State private var showSourcePicker = false
    @State private var toast: String?
    @FocusState private var searchFocused: Bool

    private let collapsedLimit = 8

    private let typeOptions = ["不限", "电影", "剧集"]

    private var trimmedQuery: String {
        store.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isRemoteSearch: Bool { !trimmedQuery.isEmpty }

    private var allGenres: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in RexCatalog.all {
            for genre in item.genres where !seen.contains(genre) {
                seen.insert(genre)
                out.append(genre)
            }
        }
        // 补上 TMDB 分类，筛选菜单才能筛默认页的 TMDB 内容
        for genre in RexTMDBService.allGenreNames where !seen.contains(genre) {
            seen.insert(genre)
            out.append(genre)
        }
        return out
    }

    private var allYears: [String] {
        var seen = Set<Int>()
        var out: [String] = []
        for item in RexCatalog.all where !seen.contains(item.year) {
            seen.insert(item.year)
            out.append(String(item.year))
        }
        for item in browseStore.movies + browseStore.series {
            if let y = Int(item.year), y > 0, !seen.contains(y) {
                seen.insert(y)
                out.append(String(y))
            }
        }
        for hit in store.remoteHits {
            if let y = hit.year, !y.isEmpty, !out.contains(y) {
                out.append(y)
            }
        }
        return out.sorted(by: >)
    }

    private func matchesFilters(_ item: MediaItem) -> Bool {
        if typeFilter == "电影" && item.episodeCount > 1 { return false }
        if typeFilter == "剧集" && item.episodeCount <= 1 { return false }
        if genreFilter != "不限" && !item.genres.contains(genreFilter) { return false }
        if yearFilter != "不限" && String(item.year) != yearFilter { return false }
        return true
    }

    private var movies: [MediaItem] {
        RexCatalog.all.filter { $0.episodeCount <= 1 && matchesFilters($0) }
    }

    private var series: [MediaItem] {
        RexCatalog.all.filter { $0.episodeCount > 1 && matchesFilters($0) }
    }

    // MARK: TMDB 默认页内容（电影 / 电视剧 / 人物）

    private func matchesFilters(tmdb item: RexTMDBItem) -> Bool {
        if typeFilter == "电影" && item.isSeries { return false }
        if typeFilter == "剧集" && !item.isSeries { return false }
        if genreFilter != "不限" && !item.genreNames.contains(genreFilter) { return false }
        if yearFilter != "不限" && item.year != yearFilter { return false }
        return true
    }

    private var tmdbBrowseMovies: [RexTMDBItem] {
        browseStore.movies.filter { matchesFilters(tmdb: $0) }
    }

    private var tmdbBrowseSeries: [RexTMDBItem] {
        browseStore.series.filter { matchesFilters(tmdb: $0) }
    }

    private var tmdbBrowsePeople: [RexTMDBPerson] {
        browseStore.people
    }

    private var matchedPeople: [CastCredit] {
        Array(RexCatalog.people.prefix(8))
    }

    private var remoteMovies: [DoubanHit] {
        store.remoteHits.filter { hit in
            guard !hit.isCelebrity, !hit.isSeries else { return false }
            if typeFilter == "剧集" { return false }
            if yearFilter != "不限" && hit.year != yearFilter { return false }
            return true
        }
    }

    private var remoteSeries: [DoubanHit] {
        store.remoteHits.filter { hit in
            guard !hit.isCelebrity, hit.isSeries else { return false }
            if typeFilter == "电影" { return false }
            if yearFilter != "不限" && hit.year != yearFilter { return false }
            return true
        }
    }

    private var remotePeople: [DoubanHit] {
        store.remoteHits.filter { $0.isCelebrity }
    }

    private var recentEntries: [RexRecentOpenedEntry] {
        recentStore.entries
    }

    private var showsRecent: Bool {
        trimmedQuery.isEmpty && typeFilter == "不限" && genreFilter == "不限" && yearFilter == "不限"
    }

    private var showsNoResult: Bool {
        isRemoteSearch && !sourceStore.isEmpty && !store.isSearching && !store.isSearchingModules && !store.isSearchingTMDB && store.searchError == nil && store.remoteHits.isEmpty && store.catHits.isEmpty && store.widgetHits.isEmpty && store.tmdbHits.isEmpty
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                filterRow

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        if isRemoteSearch {
                            remoteContent
                        } else {
                            if showsRecent {
                                peopleSection
                            }
                            movieSection
                            tvSection
                            if showsRecent {
                                recentSection
                            }
                        }
                        Spacer(minLength: 120)
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 110)
                }
            }

            if showSourcePicker {
                sourcePickerOverlay
            }

            VStack(spacing: 0) {
                Spacer()
                if searchFocused && trimmedQuery.isEmpty && !historyStore.words.isEmpty {
                    historyChipsRow
                }
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 96)
                }
            }
        }
        .onAppear {
            // 从详情页返回时恢复上次的搜索词与结果（结果保存在 RexSearchStore，不会重新搜索）
            if store.query.isEmpty && !router.searchQuery.isEmpty {
                store.query = router.searchQuery
            }
            store.searchIfNeeded(trimmedQuery)
            browseStore.loadIfNeeded()
        }
        .onChange(of: store.query) { newValue in
            router.searchQuery = newValue
        }
        .task(id: trimmedQuery) {
            store.searchIfNeeded(trimmedQuery)
        }
        .onChange(of: trimmedQuery) { _ in
            expandedSections = []
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { if toast == text { toast = nil } }
        }
    }

    private func isExpanded(_ key: String) -> Bool { expandedSections.contains(key) }

    private func toggleExpanded(_ key: String) {
        withAnimation(.easeInOut(duration: 0.18)) {
            if expandedSections.contains(key) {
                expandedSections.remove(key)
            } else {
                expandedSections.insert(key)
            }
        }
    }

    private func expandButton(_ key: String, total: Int, unit: String = "条") -> some View {
        let expanded = isExpanded(key)
        return Button {
            toggleExpanded(key)
        } label: {
            HStack(spacing: 4) {
                Text(expanded ? "收起" : "展开全部 \(total) \(unit)")
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(RexTheme.textPrimary.opacity(0.8))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
    }

    @ViewBuilder
    private var remoteContent: some View {
        if sourceStore.isEmpty {
            VStack(spacing: 12) {
                Text("请选择至少一个搜索源")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Button {
                    searchFocused = false
                    showSourcePicker = true
                } label: {
                    Text("选择搜索源")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 18)
                        .frame(height: 34)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if (store.isSearching || store.isSearchingModules || store.isSearchingTMDB) && store.remoteHits.isEmpty && store.catHits.isEmpty && store.widgetHits.isEmpty && store.tmdbHits.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("正在搜索…")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if let error = store.searchError {
            VStack(spacing: 12) {
                Text(error)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Button {
                    store.retry(trimmedQuery)
                } label: {
                    Text("重试")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 18)
                        .frame(height: 34)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if showsNoResult {
            VStack(spacing: 14) {
                Text("没有搜索到相关内容")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                Text("试试这些")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(maxWidth: .infinity)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["凡人修仙传", "斗破苍穹", "复仇者联盟", "沙丘"], id: \.self) { word in
                            Button {
                                store.query = word
                            } label: {
                                Text(word)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(Capsule().fill(RexTheme.surfaceStyle(0.6)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
        } else {
            if store.isSearchingModules {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在搜索模块…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .padding(.horizontal, 18)
            }
            if store.isSearching && store.isSearchingCat && (!store.widgetHits.isEmpty || !store.remoteHits.isEmpty) {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("猫源仍在搜索，结果稍后补充…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .padding(.horizontal, 18)
            }
            if store.isSearchingTMDB && (!store.remoteHits.isEmpty || !store.catHits.isEmpty || !store.widgetHits.isEmpty) {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("TMDB 仍在搜索，结果稍后补充…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .padding(.horizontal, 18)
            }
            if !resourceWorks.isEmpty {
                resourceSection
            }
            if !filteredTMDBHits.isEmpty {
                tmdbSection
            }
            remotePeopleSection
            if !remoteMovies.isEmpty {
                remoteMediaSection(title: "电影", hits: remoteMovies, key: "movie")
            }
            if !remoteSeries.isEmpty {
                remoteMediaSection(title: "电视剧", hits: remoteSeries, key: "series")
            }
            if store.remoteHits.count > 0 && remoteMovies.isEmpty && remoteSeries.isEmpty && remotePeople.isEmpty && store.catHits.isEmpty && store.widgetHits.isEmpty && store.tmdbHits.isEmpty {
                Text("当前筛选条件下没有结果")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
            }
        }
    }

    /// 搜索阶段流式返回的猫源结果（按展示上限收敛，避免整表聚合时遍历完整结果）
    private var resourceCatHits: [CatSourceHit] {
        let grouped = store.catGroups.flatMap(\.hits)
        if !grouped.isEmpty { return grouped }
        return Array(store.catHits.prefix(300))
    }

    /// 把猫源与模块的原始命中按「影片」聚合：
    /// 模块 / 猫源只是来源，不再每个来源各占一张卡；同一部片只出一张卡，卡上汇总来源与是否可播。
    private var resourceWorks: [SearchResourceWork] {
        let cats = resourceCatHits
        let modules = store.widgetHits
        guard !cats.isEmpty || !modules.isEmpty else { return [] }

        func workKey(_ title: String) -> String {
            RexTitleMatcher.normalize(title)
        }
        let queryLower = trimmedQuery.lowercased()
        let queryNorm = workKey(trimmedQuery)

        var order: [String] = []
        var catBuckets: [String: [CatSourceHit]] = [:]
        var moduleBuckets: [String: [RexWidgetSearchHit]] = [:]

        for hit in cats {
            let key = workKey(hit.title)
            guard !key.isEmpty else { continue }
            if catBuckets[key] == nil && moduleBuckets[key] == nil { order.append(key) }
            catBuckets[key, default: []].append(hit)
        }
        for hit in modules {
            let key = workKey(hit.item.displayTitle)
            guard !key.isEmpty else { continue }
            if catBuckets[key] == nil && moduleBuckets[key] == nil { order.append(key) }
            moduleBuckets[key, default: []].append(hit)
        }

        let works: [SearchResourceWork] = order.map { key in
            let sortedCat = (catBuckets[key] ?? []).sorted { a, b in
                let ae = a.title.lowercased() == queryLower
                let be = b.title.lowercased() == queryLower
                if ae != be { return ae }
                let ap = !a.pic.isEmpty
                let bp = !b.pic.isEmpty
                if ap != bp { return ap }
                if a.episodeCount != b.episodeCount { return a.episodeCount > b.episodeCount }
                return a.sourceName < b.sourceName
            }
            let sortedMod = (moduleBuckets[key] ?? []).sorted { a, b in
                let ap = !a.item.videoUrl.isEmpty || !a.item.episodeItems.isEmpty || !a.item.childItems.isEmpty
                let bp = !b.item.videoUrl.isEmpty || !b.item.episodeItems.isEmpty || !b.item.childItems.isEmpty
                if ap != bp { return ap }
                let al = !a.item.link.isEmpty
                let bl = !b.item.link.isEmpty
                if al != bl { return al }
                return a.widgetTitle < b.widgetTitle
            }

            let title = sortedCat.first?.title ?? sortedMod.first?.item.displayTitle ?? key
            let catPic = sortedCat.first(where: { !$0.pic.isEmpty })?.pic ?? ""
            let modulePic = sortedMod.first(where: { !$0.item.imageURL.isEmpty })?.item.imageURL ?? ""
            let poster = catPic.isEmpty ? modulePic : catPic
            let overview = sortedCat.first(where: { !$0.content.isEmpty })?.content
                ?? sortedMod.first(where: { !$0.item.summary.isEmpty })?.item.summary
                ?? ""

            let yearFromCat = sortedCat.compactMap { hit -> String? in
                let digits = hit.year.filter { $0.isNumber }
                return digits.isEmpty ? nil : String(digits.prefix(4))
            }.first
            let yearFromModule = sortedMod.compactMap { hit -> String? in
                let value = hit.item.releaseDate
                return value.isEmpty ? nil : String(value.prefix(4))
            }.first
            let year = yearFromCat ?? yearFromModule ?? ""

            let episodes = sortedCat.max(by: { $0.episodeCount < $1.episodeCount })?.episodes ?? []
            let modulePlayable = sortedMod.contains {
                !$0.item.videoUrl.isEmpty || !$0.item.episodeItems.isEmpty || !$0.item.childItems.isEmpty
            }
            let directPlayable = !episodes.isEmpty || modulePlayable

            var labels: [String] = []
            for hit in sortedCat {
                let label = "猫源·\(hit.sourceName)"
                if !labels.contains(label) { labels.append(label) }
            }
            for hit in sortedMod {
                let label = "模块·\(hit.widgetTitle)"
                if !labels.contains(label) { labels.append(label) }
            }
            let shownLabels = labels.prefix(2).joined(separator: " / ")
            let sourceLine = labels.count > 2 ? "\(shownLabels) +\(labels.count - 2)" : shownLabels

            let lineText: String
            if episodes.count > 1 {
                lineText = "\(episodes.count) 条线路"
            } else if directPlayable {
                lineText = "可直接播放"
            } else {
                lineText = "进详情解析"
            }
            let metaLine = [year, lineText].filter { !$0.isEmpty }.joined(separator: " · ")

            return SearchResourceWork(
                id: key,
                title: title,
                posterURL: poster,
                metaLine: metaLine,
                sourceLine: sourceLine,
                overview: overview,
                year: year,
                episodes: episodes,
                directPlayable: directPlayable,
                catHits: sortedCat,
                moduleHits: sortedMod
            )
        }

        return works.sorted { a, b in
            let aKey = workKey(a.title)
            let bKey = workKey(b.title)
            let ae = !queryNorm.isEmpty && aKey == queryNorm
            let be = !queryNorm.isEmpty && bKey == queryNorm
            if ae != be { return ae }
            if a.directPlayable != b.directPlayable { return a.directPlayable }
            let aCount = a.catHits.count + a.moduleHits.count
            let bCount = b.catHits.count + b.moduleHits.count
            if aCount != bCount { return aCount > bCount }
            if a.episodes.count != b.episodes.count { return a.episodes.count > b.episodes.count }
            return a.title < b.title
        }
    }

    private var resourceSection: some View {
        let works = resourceWorks
        let expanded = isExpanded("resources")
        let collapsedCount = 6
        let shown = expanded ? works : Array(works.prefix(collapsedCount))
        let searching = store.isSearchingCat || store.isSearchingModules
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("资源")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("\(works.count) 部")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                if searching {
                    HStack(spacing: 5) {
                        ProgressView()
                            .scaleEffect(0.65)
                        Text("搜索中")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 18)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 16
            ) {
                ForEach(shown) { work in
                    Button {
                        openWork(work)
                    } label: {
                        SearchResourceCard(
                            title: work.title,
                            posterURL: work.posterURL,
                            metaLine: work.metaLine,
                            sourceLine: work.sourceLine,
                            directPlayable: work.directPlayable
                        )
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
            .padding(.horizontal, 16)

            if works.count > collapsedCount {
                expandButton("resources", total: works.count, unit: "部")
            }
        }
    }

    /// 点聚合卡：有猫源就走统一聚合详情（会继续汇总其他猫源 / 模块）；只有模块则直接进模块详情
    private func openWork(_ work: SearchResourceWork) {
        if let cat = work.bestCat {
            openDetail(title: work.title, seed: RexDetailSeed(cat: cat))
        } else if let module = work.bestModule {
            if isRemoteSearch { historyStore.record(trimmedQuery) }
            router.push(.widgetItem(module.widgetURL, module.item))
        }
    }

    private var filteredTMDBHits: [RexTMDBItem] {
        store.tmdbHits.filter { item in
            if typeFilter == "电影" && item.isSeries { return false }
            if typeFilter == "剧集" && !item.isSeries { return false }
            if yearFilter != "不限" && item.year != yearFilter { return false }
            return true
        }
    }

    private var visibleTMDbHits: [RexTMDBItem] {
        let all = filteredTMDBHits
        if isExpanded("tmdb") || all.count <= collapsedLimit { return all }
        return Array(all.prefix(collapsedLimit))
    }

    private var tmdbSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("TMDB")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("\(filteredTMDBHits.count)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(visibleTMDbHits) { item in
                        Button {
                            openDetail(title: item.title, seed: RexDetailSeed(tmdb: item))
                        } label: {
                            RexTMDBCard(item: item)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 18)
            }

            if filteredTMDBHits.count > collapsedLimit {
                expandButton("tmdb", total: filteredTMDBHits.count)
            }
        }
    }

    @ViewBuilder
    private var remotePeopleSection: some View {
        if !remotePeople.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("人物")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 18)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 22) {
                        ForEach(Array(remotePeople.prefix(10))) { hit in
                            Button {
                                openDouban(hit)
                            } label: {
                                remotePersonCell(hit)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    private func remotePersonCell(_ hit: DoubanHit) -> some View {
        VStack(spacing: 6) {
            RexRemoteImage(urlString: hit.img)
                .frame(width: 72, height: 72)
                .clipShape(Circle())
                .overlay(Circle().stroke(RexTheme.hairline(0.85), lineWidth: 2))

            Text(hit.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 84)
            Text(hit.sub_title ?? "演员")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
    }

    private func remoteMediaSection(title: String, hits: [DoubanHit], key: String) -> some View {
        let expanded = isExpanded(key)
        let shown = expanded ? hits : Array(hits.prefix(collapsedLimit))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("\(hits.count)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(shown) { hit in
                        Button {
                            openDetail(title: hit.title, seed: RexDetailSeed(douban: hit))
                        } label: {
                            DoubanResultCard(hit: hit)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 18)
            }

            if hits.count > collapsedLimit {
                expandButton(key, total: hits.count)
            }
        }
    }

    /// 搜索结果统一进入聚合详情页：能匹配内置目录的走目录详情，其余带上搜索结果作为种子
    private func openDetail(title: String, seed: RexDetailSeed) {
        if isRemoteSearch { historyStore.record(trimmedQuery) }
        if let id = RexCatalog.matchID(title: title) {
            router.push(.detail(id))
        } else {
            router.push(.detailSeed(seed))
        }
    }

    /// 最近打开：外部种子回到聚合详情页，内置目录条目回到目录详情页
    private func openRecent(_ entry: RexRecentOpenedEntry) {
        if entry.isSeed || !RexCatalog.all.contains(where: { $0.id == entry.id }) {
            router.push(.detailSeed(entry.seed))
        } else {
            router.push(.detail(entry.id))
        }
    }

    private func openDouban(_ hit: DoubanHit) {
        guard let urlString = hit.url, let url = URL(string: urlString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Filters

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                filterMenu(title: "类型", value: $typeFilter, options: typeOptions)
                filterMenu(title: "分类", value: $genreFilter, options: ["不限"] + allGenres)
                filterMenu(title: "年份", value: $yearFilter, options: ["不限"] + allYears)
            }
            .padding(.leading, 16)
            .padding(.trailing, 16)
            .padding(.vertical, 8)
        }
    }

    private func filterMenu(title: String, value: Binding<String>, options: [String]) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(option) {
                    value.wrappedValue = option
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("\(title)：\(value.wrappedValue)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(Capsule().fill(RexTheme.surfaceStyle(0.55)))
        }
    }

    // MARK: - People (default page, empty store.query)

    /// 分区标题：标题 + 展开/收起按钮（收起显示 rectangle.expand.vertical，展开显示 rectangle.compress.vertical）
    private func sectionTitle(_ title: String, key: String? = nil, trailingTitle: String? = nil, onTrailing: (() -> Void)? = nil) -> some View {
        let expanded = key.map { expandedBrowseSections.contains($0) } ?? false
        return HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
            if let key {
                Button {
                    toggleBrowseSection(key)
                } label: {
                    Image(systemName: expanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded ? "收起" : "展开")
            }
            Spacer(minLength: 0)
            if let trailingTitle, let onTrailing {
                Button(action: onTrailing) {
                    Text(trailingTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
    }

    private func toggleBrowseSection(_ key: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedBrowseSections.contains(key) {
                expandedBrowseSections.remove(key)
            } else {
                expandedBrowseSections.insert(key)
            }
        }
    }

    @ViewBuilder
    private var peopleSection: some View {
        if !tmdbBrowsePeople.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("人物")

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 20) {
                        ForEach(tmdbBrowsePeople.prefix(12)) { person in
                            tmdbPersonCell(person)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        } else {
            let people = matchedPeople
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("人物")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(people) { person in
                            personCell(person)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    private func tmdbPersonCell(_ person: RexTMDBPerson) -> some View {
        VStack(spacing: 6) {
            RexRemoteImage(urlString: person.profileURL)
                .frame(width: 72, height: 72)
                .clipShape(Circle())
                .overlay(Circle().stroke(RexTheme.hairline(0.85), lineWidth: 2))

            Text(person.name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 84)
            Text(person.roleText)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
    }

    private func personCell(_ person: CastCredit) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(RexTheme.surfaceStyle(0.72))
                Text(String(person.name.prefix(1)))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(width: 72, height: 72)
            .overlay(Circle().stroke(RexTheme.hairline(0.85), lineWidth: 2))

            Text(person.name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 84)
            Text(person.role)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
    }

    // MARK: - Default page sections（TMDB 热门内容优先，未配置 / 失败时回退本地目录）

    @ViewBuilder
    private var movieSection: some View {
        if !browseStore.movies.isEmpty {
            if !tmdbBrowseMovies.isEmpty {
                tmdbBrowseSection(title: "电影", key: "movies", items: tmdbBrowseMovies)
            }
        } else if !movies.isEmpty {
            mediaSection(title: "电影", key: "movies", items: movies)
        }
    }

    @ViewBuilder
    private var tvSection: some View {
        if !browseStore.series.isEmpty {
            if !tmdbBrowseSeries.isEmpty {
                tmdbBrowseSection(title: "电视剧", key: "series", items: tmdbBrowseSeries)
            }
        } else if !series.isEmpty {
            mediaSection(title: "电视剧", key: "series", items: series)
        }
    }

    private func tmdbBrowseSection(title: String, key: String, items: [RexTMDBItem]) -> some View {
        let expanded = expandedBrowseSections.contains(key)
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle(title, key: key)

            if expanded {
                // 展开：纵向全宽大卡片列表，展示该分区全部条目
                VStack(spacing: 12) {
                    ForEach(items) { item in
                        Button {
                            openDetail(title: item.title, seed: RexDetailSeed(tmdb: item))
                        } label: {
                            SearchBrowseCard(
                                title: item.title,
                                posterURL: item.posterURL,
                                kindText: item.isSeries ? "剧集" : "电影",
                                yearText: item.yearText,
                                genreText: item.genreNames.first ?? "暂无分类",
                                rating: item.voteAverage,
                                overview: item.overview,
                                fullWidth: true
                            )
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 16)
            } else {
                // 收起：横向滚动小卡片
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(items) { item in
                            Button {
                                openDetail(title: item.title, seed: RexDetailSeed(tmdb: item))
                            } label: {
                                SearchBrowseCard(
                                    title: item.title,
                                    posterURL: item.posterURL,
                                    kindText: item.isSeries ? "剧集" : "电影",
                                    yearText: item.yearText,
                                    genreText: item.genreNames.first ?? "暂无分类",
                                    rating: item.voteAverage,
                                    overview: item.overview
                                )
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    private func mediaSection(title: String, key: String, items: [MediaItem]) -> some View {
        let expanded = expandedBrowseSections.contains(key)
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle(title, key: key)

            if expanded {
                VStack(spacing: 12) {
                    ForEach(items) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            SearchResultCard(item: item, fullWidth: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(items) { item in
                            Button {
                                router.push(.detail(item.id))
                            } label: {
                                SearchResultCard(item: item)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    private var recentSection: some View {
        let expanded = expandedBrowseSections.contains("recent")
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle(
                "最近打开",
                key: "recent",
                trailingTitle: recentEntries.isEmpty ? nil : "清空",
                onTrailing: { recentStore.clear() }
            )

            if recentEntries.isEmpty {
                Text("暂无记录")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 18)
            } else if expanded {
                VStack(spacing: 12) {
                    ForEach(recentEntries) { entry in
                        Button {
                            openRecent(entry)
                        } label: {
                            SearchResultCard(item: entry.mediaItem, fullWidth: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(recentEntries) { entry in
                            Button {
                                openRecent(entry)
                            } label: {
                                SearchResultCard(item: entry.mediaItem)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    // MARK: - Bottom search bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            if !searchFocused {
                Button {
                    searchFocused = false
                    withAnimation(.easeInOut(duration: 0.16)) { showSourcePicker = false }
                    router.popToRoot()
                } label: {
                    Image(systemName: "house.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.82)))
                }
                .buttonStyle(RexPressStyle())
                .accessibilityLabel("返回主页")
            }

            HStack(spacing: 10) {
                Button {
                    searchFocused = false
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showSourcePicker.toggle()
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                TextField("搜索", text: $store.query)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        historyStore.record(trimmedQuery)
                        searchFocused = false
                    }
                if !store.query.isEmpty {
                    Button {
                        store.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(RexTheme.surfaceStyle(0.86)))
            .overlay(Capsule().stroke(RexTheme.hairline(0.8), lineWidth: 1))

            if searchFocused {
                Button {
                    store.query = ""
                    searchFocused = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.86)))
                        .overlay(Circle().stroke(RexTheme.hairline(0.7), lineWidth: 1))
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    // MARK: - 搜索历史（聚焦且未输入时，显示在搜索栏上方）

    private var historyChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(historyStore.words, id: \.self) { word in
                    Button {
                        store.query = word
                        searchFocused = false
                    } label: {
                        Text(word)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(Capsule().fill(RexTheme.surfaceStyle(0.82)))
                            .overlay(Capsule().stroke(RexTheme.hairline(0.6), lineWidth: 1))
                    }
                    .buttonStyle(RexPressStyle())
                }
                // 滑到最右端是清空历史的 X 按钮
                Button {
                    historyStore.clear()
                    showToast("搜索历史已清空")
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(hex: 0x8E8E93)))
                }
                .buttonStyle(RexPressStyle())
                .accessibilityLabel("清空搜索历史")
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 10)
        .transition(.opacity)
    }

    // MARK: - 选择搜索源（搜索栏图标弹出的浮层）

    private var sourcePickerOverlay: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.opacity(0.001)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.16)) { showSourcePicker = false }
                }

            VStack(alignment: .leading, spacing: 0) {
                sourcePickerPanel
                SourcePickerArrow()
                    .fill(RexTheme.surface(0.97))
                    .frame(width: 18, height: 9)
                    .offset(x: 82)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 68)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .bottomLeading)))
    }

    private var sourcePickerPanel: some View {
        VStack(spacing: 0) {
            Text("选择搜索源")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .padding(.bottom, 8)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(RexSearchSourceStore.Source.allCases.enumerated()), id: \.element.id) { idx, source in
                        Button {
                            toggleSource(source)
                        } label: {
                            sourceRow(source)
                        }
                        .buttonStyle(.plain)
                        if idx < RexSearchSourceStore.Source.allCases.count - 1 {
                            Rectangle()
                                .fill(RexTheme.hairline(0.55))
                                .frame(height: 1)
                                .padding(.leading, 66)
                        }
                    }
                }
            }
            .frame(maxHeight: 260)

            HStack {
                Button {
                    sourceStore.selectAll()
                    rerunSearchIfNeeded()
                } label: {
                    Text("全选")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0x2F7CF6))
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    sourceStore.deselectAll()
                    rerunSearchIfNeeded()
                } label: {
                    Text("取消全选")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0x2F7CF6))
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .frame(height: 46)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surface(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(RexTheme.hairline(0.7), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 24, x: 0, y: 10)
    }

    private func sourceRow(_ source: RexSearchSourceStore.Source) -> some View {
        let on = sourceStore.isEnabled(source)
        return HStack(spacing: 12) {
            ZStack {
                if on {
                    Circle()
                        .fill(Color(hex: 0x2F7CF6))
                        .frame(width: 22, height: 22)
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundColor(.white)
                } else {
                    Circle()
                        .stroke(RexTheme.textTertiary.opacity(0.55), lineWidth: 1.6)
                        .frame(width: 22, height: 22)
                }
            }

            sourceIcon(source)

            Text(source.title)
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func sourceIcon(_ source: RexSearchSourceStore.Source) -> some View {
        switch source {
        case .tmdb:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x0D253F))
                Text("TMDB")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundColor(.white)
            }
            .frame(width: 36, height: 36)
        case .douban:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x2FBF71))
                Text("豆瓣")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(.white)
            }
            .frame(width: 36, height: 36)
        case .cat:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x3FA9F5))
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 36, height: 36)
        case .module:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x7B61FF))
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 36, height: 36)
        }
    }

    private func toggleSource(_ source: RexSearchSourceStore.Source) {
        sourceStore.toggle(source)
        rerunSearchIfNeeded()
    }

    private func rerunSearchIfNeeded() {
        if !trimmedQuery.isEmpty {
            store.retry(trimmedQuery)
        }
    }

}

/// 选择搜索源浮层底部的三角箭头（指向搜索栏左侧图标）
private struct SourcePickerArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - 搜索资源聚合

/// 猫源 + 模块按影片聚合后的搜索结果：同一部片只有一张卡
private struct SearchResourceWork: Identifiable {
    let id: String
    let title: String
    let posterURL: String
    let metaLine: String
    let sourceLine: String
    let overview: String
    let year: String
    let episodes: [CatSourceEpisode]
    let directPlayable: Bool
    let catHits: [CatSourceHit]
    let moduleHits: [RexWidgetSearchHit]

    var bestCat: CatSourceHit? { catHits.first }
    var bestModule: RexWidgetSearchHit? { moduleHits.first }
}

private struct SearchResourceCard: View {
    let title: String
    let posterURL: String
    let metaLine: String
    let sourceLine: String
    let directPlayable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            RexRemoteImage(urlString: posterURL)
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topLeading) {
                    Text(directPlayable ? "可播" : "待解析")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(directPlayable ? .white : RexTheme.textPrimary)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(Capsule().fill(directPlayable ? RexTheme.accent : RexTheme.surface(0.88)))
                        .padding(8)
                }

            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(metaLine)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)

            Text(sourceLine)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(RexTheme.accent)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Remote result card

struct DoubanResultCard: View {
    let hit: DoubanHit

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RexRemoteImage(urlString: hit.img)
                .frame(width: 76, height: 108)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(hit.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(hit.isSeries ? "剧集" : "电影") · \(hit.yearText) · 豆瓣")
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                if let sub = hit.sub_title, !sub.isEmpty, sub != hit.title {
                    Text(sub)
                        .font(.system(size: 11.5))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
                if hit.isSeries, let ep = hit.episode, !ep.isEmpty {
                    Text("共 \(ep) 集")
                        .font(.system(size: 11.5))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(width: 292, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.stroke, lineWidth: 1))
    }
}

// MARK: - Remote detail

struct RemoteDetailView: View {
    let hit: DoubanHit
    @EnvironmentObject private var router: RexRouter
    @State private var catHits: [CatSourceHit] = []

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: hit.isSeries ? "剧集" : "电影")

                    HStack(alignment: .top, spacing: 14) {
                        RexRemoteImage(urlString: hit.img)
                            .frame(width: 110, height: 156)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        VStack(alignment: .leading, spacing: 6) {
                            Text(hit.title)
                                .font(.rex(20, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(2)
                            if let sub = hit.sub_title, !sub.isEmpty, sub != hit.title {
                                Text(sub)
                                    .font(.rex(13, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(2)
                            }
                            Text("\(hit.isSeries ? "剧集" : "电影") · \(hit.yearText)")
                                .font(.rex(12.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                            if hit.isSeries, let ep = hit.episode, !ep.isEmpty {
                                Text("共 \(ep) 集")
                                    .font(.rex(12.5, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

                    if let first = catHits.first {
                        Button {
                            router.push(.catDetail(first))
                        } label: {
                            Text("立即播放")
                                .font(.rex(15, .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.accent))
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    if !catHits.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("猫源资源")
                                .font(.rex(19, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            ForEach(catHits.prefix(6)) { cat in
                                Button {
                                    router.push(.catDetail(cat))
                                } label: {
                                    CatSourceRow(hit: cat)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    Button {
                        openDouban()
                    } label: {
                        Text("在豆瓣查看")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
        .task(id: hit.id) {
            let hits = await CatSourceService.shared.hits(forTitle: hit.title)
            if Task.isCancelled { return }
            catHits = hits
        }
    }

    private func openDouban() {
        guard let urlString = hit.url, let url = URL(string: urlString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Local result card

/// 搜索页默认页的 TMDB 卡片：海报 + 标题 + 「电影 · 2026 · 暂无分类」 + 星级评分 + 简介
struct SearchBrowseCard: View {
    let title: String
    let posterURL: String?
    let kindText: String
    let yearText: String
    let genreText: String
    let rating: Double
    let overview: String
    /// 展开列表时撑满整行宽度（收起状态固定 292 宽、横向滚动）
    var fullWidth: Bool = false

    private var starCount: Int {
        guard rating > 0 else { return 0 }
        return min(5, max(0, Int((rating / 2.0).rounded())))
    }

    private var metaLine: String {
        [kindText, yearText, genreText.isEmpty ? "暂无分类" : genreText].joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RexRemoteImage(urlString: posterURL)
                .frame(width: 76, height: 108)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(metaLine)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                ratingLine
                Text(overview.isEmpty ? "暂无简介" : overview)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(fullWidth ? 3 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(width: fullWidth ? nil : 292, alignment: .leading)
        .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.stroke, lineWidth: 1))
    }

    private var ratingLine: some View {
        HStack(spacing: 4) {
            if rating > 0 {
                HStack(spacing: 1) {
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < starCount ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: 0xF5B301))
                    }
                }
                Text(String(format: "%.1f", rating))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: 0xF5B301))
            } else {
                Text("暂无评分")
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
    }
}

struct SearchResultCard: View {
    let item: MediaItem
    var fullWidth: Bool = false

    private var starCount: Int {
        guard let raw = item.ratings.first?.value, let v = Double(raw) else { return 0 }
        return min(5, max(0, Int((v / 2.0).rounded())))
    }

    private var subtitle: String {
        let kind = (item.isSeries || item.mediaType == "tv") ? "剧集" : "电影"
        let genre = item.genres.prefix(2).joined(separator: " / ")
        return [kind, String(item.year), genre.isEmpty ? "暂无分类" : genre].joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RexMediaCover(item: item)
                .frame(width: 76, height: 108)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                ratingLine
                Text(item.overview)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(fullWidth ? 3 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(width: fullWidth ? nil : 292, alignment: .leading)
        .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.stroke, lineWidth: 1))
    }

    private var ratingLine: some View {
        HStack(spacing: 4) {
            if let rating = item.ratings.first {
                HStack(spacing: 1) {
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < starCount ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: 0xF5B301))
                    }
                }
                Text(rating.value)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: 0xF5B301))
            } else {
                Text("暂无评分")
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
    }
}
