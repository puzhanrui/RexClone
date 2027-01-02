import SwiftUI
import UIKit

/// 详情页背景：先显示本地横版图兜底，TMDB backdrop（w1280）加载完成后淡入覆盖
private struct RexHeroBackdrop: View {
    let artName: String
    let remoteURL: String?
    @State private var remoteImage: UIImage?

    var body: some View {
        ZStack {
            RexArt(name: artName, contentMode: .fill)
            if let ui = remoteImage {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            }
        }
        .task(id: remoteURL) {
            let raw = remoteURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !raw.isEmpty else {
                remoteImage = nil
                return
            }
            if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: 2200) {
                remoteImage = cached
                return
            }
            if let loaded = await RexRemoteImageCache.shared.load(raw, maxPixel: 2200), !Task.isCancelled {
                remoteImage = loaded
            }
        }
    }
}

private enum DetailSheetItem: Identifiable {
    case playResources([PlayResourceItem], PlayPanSourceFilter)
    case playSource(String, [PlayResourceItem])
    case playFilter
    case resourceEpisodes(CatSourcePlayResource, [CatSourceResourceEpisode])
    case collectLines([CatSourceHit])
    case liveChannels([CatSourceLiveChannel])
    case liveSite(CatSourceLiveSite)
    case web(title: String, url: URL)
    case panOrder
    case episodeFinder

    var id: String {
        switch self {
        case .playResources(let items, let filter):
            return "play-\(filter.rawValue)-\(items.count)-\(items.first?.id ?? "")"
        case .playSource(let badge, let items):
            return "playsource-\(badge)-\(items.count)-\(items.first?.id ?? "")"
        case .playFilter:
            return "play-filter"
        case .resourceEpisodes(let res, let episodes):
            return "episodes-\(res.id)-\(episodes.count)"
        case .collectLines(let hits):
            return "collect-\(hits.count)-\(hits.first?.id ?? "")"
        case .liveChannels(let channels):
            return "livechannels-\(channels.count)-\(channels.first?.id ?? "")"
        case .liveSite(let site):
            return "livesite-\(site.id)"
        case .web(let title, let url):
            return "web-\(title)-\(url.absoluteString)"
        case .panOrder:
            return "pan-order"
        case .episodeFinder:
            return "episode-finder"
        }
    }
}

private enum PlayResourceTab: String, CaseIterable, Identifiable {
    case pan = "网盘"
    case collect = "采集"
    case live = "直播"

    var id: String { rawValue }
}

/// 播放资源「来源卡片」的一组数据：同一个猫源 / 模块的网盘资源
private struct PlaySourceGroup: Identifiable {
    let id: String
    let badge: String
    let isModule: Bool
    let items: [PlayResourceItem]
    let panSummary: String
}

struct DetailView: View {
    let item: MediaItem
    /// 由搜索页的外部影片（猫源 / 豆瓣 / TMDB）带入，未内置在目录中时隐藏目录专属的假选集 / 相关推荐等区块
    private let isSeedPage: Bool
    /// 搜索页外部种子：用于「最近打开」完整保存并可重新进入同一详情页
    private let seed: RexDetailSeed?
    @EnvironmentObject private var router: RexRouter

    init(item: MediaItem) {
        self.item = item
        self.isSeedPage = false
        self.seed = nil
        _tmdbBackdropURL = State(initialValue: nil)
        _tmdbPosterURL = State(initialValue: nil)
    }

    init(seed: RexDetailSeed) {
        self.item = seed.mediaItem
        self.isSeedPage = true
        self.seed = seed
        _tmdbBackdropURL = State(initialValue: seed.backdropURL.isEmpty ? nil : seed.backdropURL)
        _tmdbPosterURL = State(initialValue: seed.posterURL.isEmpty ? nil : seed.posterURL)
    }

    @State private var focusedEpisodeNumber: Int?
    @State private var pendingScrollEpisode: Int?
    @State private var tmdbCast: [RexTMDBCast] = []
    @State private var tmdbTVId: Int?
    @State private var tmdbMediaType = ""
    @State private var tmdbEpisodes: [RexTMDBEpisodeInfo] = []
    @State private var tmdbEpisodesKey = ""
    @State private var tmdbSeasonNumbers: [Int] = []
    @State private var catFallbackEpisodes: [MediaEpisode] = []
    @State private var moduleFallbackEpisodes: [MediaEpisode] = []
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @State private var toast: String?
    @State private var catHits: [CatSourceHit] = []
    @State private var catLoading = false
    @State private var widgetHits: [RexWidgetSearchHit] = []
    @State private var widgetLoading = false
    @State private var playResources: [CatSourcePlayResource] = []
    @State private var playResLoading = false
    /// 网盘搜索是否已经出现首条结果（或已结束），用来决定采集搜索何时开始
    @State private var panFirstReady = false
    @State private var playResourcePan: CatSourcePanCategory? = nil
    @State private var playSourceFilter: PlayPanSourceFilter = .all
    @ObservedObject private var panOrderStore = CatSourcePanOrderStore.shared
    @State private var panItems: [PlayResourceItem] = []
    /// 模块命中对应的展示条目缓存：只在模块结果变化时重算，避免猫源流式回传时反复跑正则识别
    @State private var modulePanItems: [PlayResourceItem] = []
    @State private var tmdbBackdropURL: String?
    @State private var tmdbPosterURL: String?
    @State private var posterLoadFailed = false
    @State private var playResourceTab: PlayResourceTab = .pan
    @State private var liveSites: [CatSourceLiveSite] = []
    @State private var liveChannels: [CatSourceLiveChannel] = []
    @State private var liveLoading = false
    @State private var liveSitesExpanded = false
    @State private var detailSheet: DetailSheetItem?
    @State private var resolvingResourceID: String?

    private var liked: Bool { personalStore.isFavorite(item.id) }
    private var inWatchlist: Bool { personalStore.isWatchlisted(item.id) }

    /// 有观看历史时，「立即播放」变成「继续播放」并带上进度
    private var resumeRecord: RexWatchRecord? {
        guard let rec = historyStore.latest(mediaID: item.id, title: item.title), !rec.streamURL.isEmpty else { return nil }
        return rec
    }

    private var relatedItems: [RelatedTitle] { RexCatalog.related(for: item) }
    private var credits: [CastCredit] { RexCatalog.credits(for: item) }

    /// 全部剧集：优先 TMDB 的分集顺序展平成 1…N 集；TMDB 未配置 / 加载中 / 失败 / 匹配不到时，
    /// 依次回退猫源真实剧集列表、模块搜索结果里的集数、本地总集数（不带占位集名）。
    /// 是否为剧集不再看进入页面时解析的 episodeCount，而是看这里是否真的拿到了多集。
    private var episodes: [MediaEpisode] {
        if !tmdbEpisodes.isEmpty {
            return tmdbEpisodes.map { info in
                MediaEpisode(
                    id: "\(item.id)-e\(info.number)",
                    number: info.number,
                    title: info.name,
                    overview: "",
                    dateLine: info.airDate ?? "",
                    durationMinutes: info.runtime ?? item.runtimeMinutes,
                    art: item.art,
                    hasResource: false
                )
            }
        }
        // TMDB 明确是电影，但猫源 / 模块拿到了多集时，仍按剧集展示（例如 TMDB 把动画电影与剧集混在一起）
        if !catFallbackEpisodes.isEmpty { return catFallbackEpisodes }
        if !moduleFallbackEpisodes.isEmpty { return moduleFallbackEpisodes }
        if item.isSeries {
            let total = max(item.episodeCount, 0)
            if total > 0 {
                return (1...total).map { n in
                    MediaEpisode(
                        id: "\(item.id)-e\(n)",
                        number: n,
                        title: "",
                        overview: "",
                        dateLine: item.dateLine,
                        durationMinutes: item.runtimeMinutes,
                        art: item.art,
                        hasResource: false
                    )
                }
            }
        }
        return []
    }

    /// 剧集数据来源，便于日志排查
    private var episodeSourceLabel: String {
        if !tmdbEpisodes.isEmpty { return "TMDB" }
        if !catFallbackEpisodes.isEmpty { return "猫源" }
        if !moduleFallbackEpisodes.isEmpty { return "模块" }
        if item.isSeries { return "本地目录" }
        return "正片"
    }

    /// 是否拿到了真实分集（电影为 false）
    private var isSeriesContent: Bool { !episodes.isEmpty }

    /// 电影 / 尚未拿到分集时，也固定展示一张「正片」卡片，封面走 TMDB 背景图 / 海报兜底
    private var movieSingleEpisode: MediaEpisode {
        MediaEpisode(
            id: "\(item.id)-main",
            number: 1,
            title: item.title,
            overview: "",
            dateLine: item.dateLine,
            durationMinutes: item.runtimeMinutes,
            art: item.art,
            hasResource: false
        )
    }

    /// 剧集区块实际渲染的卡片：有分集用分集，没有分集（电影）也出一张正片卡片
    private var displayEpisodes: [MediaEpisode] {
        episodes.isEmpty ? [movieSingleEpisode] : episodes
    }

    private var isMovieCard: Bool { episodes.isEmpty }

    /// 卡片封面兜底：TMDB 分集剧照 → TMDB 背景图 → TMDB 海报 → 本地图
    private func episodeStillURL(_ ep: MediaEpisode) -> String? {
        if let still = tmdbInfo(for: ep)?.stillURL, !still.isEmpty { return still }
        return nil
    }

    private var episodeFallbackURL: String? {
        if let b = tmdbBackdropURL?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty { return b }
        if let p = tmdbPosterURL?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { return p }
        return nil
    }

    /// 片名下方信息行：剧集数优先用实际拿到的分集数（TMDB 最新集数 / 采集线路集数）
    private var detailMetaLine: String {
        let count = episodes.count
        guard item.isSeries || count > 0 else { return item.detailMetaLine }
        let tail = count > 0 ? "\(count)集" : "\(item.episodeCount)集"
        return [item.chineseDateText, item.region, tail].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .top) {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    main
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
                .padding(.top, 44)
                .ignoresSafeArea(edges: .top)

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 36)
                }
            }
        }
        .task(id: item.id) {
            if let seed = seed {
                RexRecentOpenedStore.shared.record(seed: seed)
            } else {
                RexRecentOpenedStore.shared.record(item: item)
            }
            await loadCatResources()
        }
        .task(id: item.id) {
            await loadTMDBArtwork()
        }
        .sheet(item: $detailSheet) { sheet in
            switch sheet {
            case .playResources(let items, let filter):
                PlayResourceListSheet(
                    items: items,
                    initialSourceFilter: filter,
                    resolvingID: resolvingResourceID,
                    onPickCat: { res in
                        openResource(res)
                    },
                    onPickModule: { hit in
                        detailSheet = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            router.push(.widgetItem(hit.widgetURL, hit.item))
                        }
                    }
                )
            case .playSource(let badge, let items):
                PlaySourceListSheet(
                    title: badge,
                    items: items,
                    resolvingID: resolvingResourceID,
                    onPickCat: { res in
                        openResource(res)
                    },
                    onPickModule: { hit in
                        detailSheet = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            router.push(.widgetItem(hit.widgetURL, hit.item))
                        }
                    }
                )
            case .playFilter:
                PlayFilterSheet(
                    sourceFilter: $playSourceFilter,
                    totalCount: panItems.count,
                    catCount: panItems.filter { $0.kind == .catSource }.count,
                    moduleCount: panItems.filter { $0.kind == .module }.count,
                    panCounts: Dictionary(grouping: panItems, by: { $0.panCategory }).mapValues { $0.count }
                )
            case .resourceEpisodes(let res, let episodes):
                CatSourceEpisodeSheet(
                    resource: res,
                    episodes: episodes,
                    resolvingID: resolvingResourceID,
                    onPick: { ep in
                        playEpisode(res, ep, allEpisodes: episodes)
                    },
                    onDownload: { chosen in
                        enqueueResourceDownloads(res: res, episodes: chosen)
                    }
                )
            case .collectLines(let hits):
                CatSourceCollectSheet(hits: hits) { hit in
                    detailSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        router.push(.catDetail(hit))
                    }
                }
            case .liveChannels(let channels):
                CatSourceLiveChannelsSheet(channels: channels) { channel in
                    playLive(channel)
                }
            case .liveSite(let site):
                CatSourceLiveSiteSheet(site: site) { channel in
                    playLive(channel)
                }
            case .web(let title, let url):
                ResourceLinkWebSheet(title: title, url: url)
            case .panOrder:
                PanOrderSheet()
            case .episodeFinder:
                EpisodeFinderSheet(
                    episodes: episodes,
                    currentNumber: highlightedEpisodeNumber,
                    hasSource: resumeRecord != nil
                ) { number in
                    detailSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        focusedEpisodeNumber = number
                        pendingScrollEpisode = number
                    }
                }
            }
        }
    }

    /// 用 TMDB 的 backdrop_path（w1280）做背景、poster_path（w500）做封面；未配置时走本地图
    private func loadTMDBArtwork() async {
        await MainActor.run {
            tmdbCast = []
            tmdbTVId = nil
            tmdbMediaType = ""
            tmdbSeasonNumbers = []
            tmdbEpisodes = []
            tmdbEpisodesKey = ""
        }
        guard RexTMDBConfig.isConfigured else {
            if !isSeedPage {
                tmdbBackdropURL = nil
                tmdbPosterURL = nil
            }
            RexLog.info(.app, "详情页 TMDB 未配置 \"\(item.title)\"，剧集改用猫源 / 模块 / 本地兜底")
            return
        }
        // TMDB 搜索结果自带 ID 与类型：直接按 ID 拉详情和分集，避免片名带后缀 / 别名时重新搜索匹配不到
        if item.tmdbID > 0, !item.mediaType.isEmpty {
            let mediaType = item.mediaType
            let tmdbID = item.tmdbID
            await MainActor.run {
                tmdbMediaType = mediaType
                if mediaType == "tv" { tmdbTVId = tmdbID }
            }
            await loadTMDBDetail(mediaType: mediaType, id: tmdbID)
            if mediaType == "tv" {
                await loadEpisodesIfNeeded()
            }
            return
        }

        let lookup = await RexTMDBService.lookupArtwork(title: item.title, originalTitle: item.originalTitle)
        guard !Task.isCancelled else { return }
        await MainActor.run {
            if let backdrop = lookup?.backdropURL, !backdrop.isEmpty {
                tmdbBackdropURL = backdrop
            } else if !isSeedPage {
                tmdbBackdropURL = nil
            }
            // 封面用 w500（约几十 KB），不用 original 原图：原图常 1~3MB，弱网 / 代理下半天加载不出来
            let poster = lookup?.posterURL ?? lookup?.posterLargeURL
            if let poster = poster, !poster.isEmpty {
                tmdbPosterURL = poster
            } else if !isSeedPage {
                tmdbPosterURL = nil
            }
            if let poster = lookup?.posterURL, !poster.isEmpty {
                RexMediaPosterStore.shared.set(poster, for: item.id)
            }
        }
        // 演职人员头像：用 TMDB credits 的 profile_path，失败时保留首字母占位
        if let lookup = lookup {
            RexLog.info(.app, "详情页 TMDB 匹配 \"\(item.title)\" → \(lookup.mediaType) \(lookup.tmdbID) \"\(lookup.title)\"")
            await MainActor.run { tmdbMediaType = lookup.mediaType }
            if lookup.mediaType == "tv" {
                await MainActor.run { tmdbTVId = lookup.tmdbID }
            }
            await loadTMDBDetail(mediaType: lookup.mediaType, id: lookup.tmdbID)
            if lookup.mediaType == "tv" {
                await loadEpisodesIfNeeded()
            }
        } else {
            RexLog.info(.app, "详情页 TMDB 未匹配 \"\(item.title)\"，剧集改用猫源 / 模块 / 本地兜底")
        }
    }

    /// 拉 TMDB 详情里的演职人员与季列表（用于分集请求）
    private func loadTMDBDetail(mediaType: String, id: Int) async {
        guard let detail = try? await RexTMDBService.detail(mediaType: mediaType, id: id) else { return }
        guard !Task.isCancelled else { return }
        let cast = Array((detail.credits?.cast ?? []).prefix(16)).filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let seasonNumbers = (detail.seasons ?? [])
            .compactMap { $0.seasonNumber }
            .filter { $0 > 0 }
            .sorted()
        await MainActor.run {
            tmdbCast = cast
            if mediaType == "tv" {
                tmdbSeasonNumbers = seasonNumbers
            }
            // 电影 / 详情页拿到的背景图与海报：保证剧集卡片（正片）有 TMDB 封面可用
            if let backdrop = RexTMDBService.imageURL(path: detail.backdropPath, size: "w1280"),
               (tmdbBackdropURL ?? "").isEmpty {
                tmdbBackdropURL = backdrop
            }
            if let poster = RexTMDBService.imageURL(path: detail.posterPath, size: "w500"),
               (tmdbPosterURL ?? "").isEmpty {
                tmdbPosterURL = poster
            }
        }
    }

    /// 拉取 TMDB 的全部剧集（剧照 / 集名 / 日期 / 时长），按各季顺序展平并重编为全剧连续集号 1…N。
    /// 《凡人修仙传》在 TMDB 只有 1 季 211 集，所以卡片「第 N 集」直接等于 TMDB episode_number；
    /// 分多季的剧集则按季顺序首尾相接。失败时不写入，保持本地回退列表。
    @MainActor
    private func loadEpisodesIfNeeded() async {
        guard let tvID = tmdbTVId, tvID > 0 else { return }
        let seasonNumbers = tmdbSeasonNumbers.isEmpty ? [1] : tmdbSeasonNumbers
        let key = "\(tvID)-\(seasonNumbers.map(String.init).joined(separator: ","))"
        if tmdbEpisodesKey == key { return }

        var fetched: [RexTMDBEpisodeInfo] = []
        for seasonNumber in seasonNumbers {
            let eps = await RexTMDBService.seasonEpisodes(tvID: tvID, seasonNumber: seasonNumber)
            if Task.isCancelled { return }
            fetched.append(contentsOf: eps)
        }
        guard !Task.isCancelled, !fetched.isEmpty else { return }
        let list = fetched.enumerated().map { idx, ep in
            RexTMDBEpisodeInfo(
                number: idx + 1,
                name: ep.name,
                stillURL: ep.stillURL,
                airDate: ep.airDate,
                runtime: ep.runtime
            )
        }
        tmdbEpisodesKey = key
        tmdbEpisodes = list
        focusedEpisodeNumber = nil
        RexLog.info(.app, "详情页 TMDB 分集 \"\(item.title)\": \(list.count) 集（tv \(tvID)）")
        // 预取首屏及当前集附近的剧照，滑到时直接命中内存缓存，避免逐个等待网络
        let focus = highlightedEpisodeNumber > 0 ? highlightedEpisodeNumber : 1
        let lo = max(0, focus - 5)
        let hi = min(list.count - 1, focus + 8)
        if lo <= hi {
            let prefetchURLs = list[lo...hi].compactMap { $0.stillURL }
            Task.detached(priority: .utility) {
                await withTaskGroup(of: Void.self) { group in
                    for u in prefetchURLs {
                        group.addTask { _ = await RexRemoteImageCache.shared.load(u, maxPixel: 480) }
                    }
                }
            }
        }
    }

    /// 某一集对应的 TMDB 信息
    private func tmdbInfo(for ep: MediaEpisode) -> RexTMDBEpisodeInfo? {
        guard !tmdbEpisodes.isEmpty, ep.number >= 1, tmdbEpisodes.indices.contains(ep.number - 1) else { return nil }
        return tmdbEpisodes[ep.number - 1]
    }

    private func episodeTitle(_ ep: MediaEpisode) -> String {
        ep.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func episodeDateLine(_ ep: MediaEpisode) -> String {
        ep.dateLine.isEmpty ? item.dateLine : ep.dateLine
    }

    private func episodeRuntime(_ ep: MediaEpisode) -> Int {
        ep.durationMinutes > 0 ? ep.durationMinutes : item.runtimeMinutes
    }

    @MainActor
    private func loadCatResources() async {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        catLoading = true
        widgetLoading = true
        playResLoading = true
        catHits = []
        catFallbackEpisodes = []
        moduleFallbackEpisodes = []
        widgetHits = []
        modulePanItems = []
        playResources = []
        panFirstReady = false
        rebuildPanItems()
        liveSites = []
        liveChannels = []
        liveLoading = true
        let catResources = RexResourceStore.shared.searchableCatSources
        let moduleVisible = RexResourceStore.shared.isGroupVisible("模块")
        // 网盘优先：先启动网盘（猫源节点搜索）和模块搜索，等网盘首条结果出现（最多 1.5 秒）后再启动采集搜索，
        // 避免采集的脚本下载 / 解析 / 并发请求抢占网盘所需的节点启动与网络，网盘先出、采集随后补齐。
        async let playTask: Void = loadPlayResources(title: title, resources: catResources)
        async let modTask = searchModulesIfVisible(title: title)
        await waitForPanFirstResult(timeout: 1.5)
        if Task.isCancelled { return }
        async let catTask = CatSourceService.shared.hits(forTitle: title) { partial in
            Task { @MainActor in
                guard !Task.isCancelled, partial.count >= catHits.count else { return }
                catHits = partial
                refreshCatFallback()
            }
        }
        let mods = await modTask
        if Task.isCancelled { return }
        widgetHits = mods
        modulePanItems = mods.map { PlayResourceItem.module($0) }
        applyModuleFallback(mods)
        rebuildPanItems()
        widgetLoading = false
        RexLog.info(.module, "详情页模块搜索 \"\(title)\": \(mods.count) 条\(moduleVisible ? "" : "（资源库「模块」分组已关闭）")")
        let hits = await catTask
        if Task.isCancelled { return }
        catHits = hits
        catLoading = false
        absorbCover(from: hits)
        refreshCatFallback()
        loadCatDetailIfNeeded(hits)
        RexLog.info(.app, "详情页剧集来源 \"\(title)\": \(episodeSourceLabel) · \(displayEpisodes.count) 集（TMDB \(tmdbEpisodes.count) / 猫源 \(catFallbackEpisodes.count) / 模块 \(moduleFallbackEpisodes.count)）")
        await playTask
        if Task.isCancelled { return }
        await loadLiveResources(title: title, resources: catResources)
    }

    /// 等网盘出现第一条结果（或超时 / 搜索结束），再让采集搜索开始，保证网盘先出
    @MainActor
    private func waitForPanFirstResult(timeout: TimeInterval) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !panFirstReady && Date() < deadline {
            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    /// 用猫源搜索结果刷新剧集兜底列表（取集数最多的那条真实播放列表）
    private func refreshCatFallback() {
        guard let best = catHits.max(by: { $0.episodes.count < $1.episodes.count }), best.episodes.count > 1 else {
            catFallbackEpisodes = []
            return
        }
        catFallbackEpisodes = best.episodes.enumerated().map { idx, ep in
            MediaEpisode(
                id: "\(item.id)-e\(idx + 1)",
                number: idx + 1,
                title: cleanedEpisodeTitle(ep.name),
                overview: "",
                dateLine: item.dateLine,
                durationMinutes: item.runtimeMinutes,
                art: item.art,
                hasResource: false
            )
        }
    }

    /// 搜索结果通常不带播放列表（JS 猫源 / 部分 MacCMS 源），进入详情页后再调 detail 补全真实分集
    private func loadCatDetailIfNeeded(_ hits: [CatSourceHit]) {
        let targets = hits.filter { $0.episodes.isEmpty }.prefix(2)
        guard !targets.isEmpty else { return }
        for target in targets {
            Task {
                guard let loaded = await CatSourceService.shared.loadDetail(hit: target) else { return }
                if let idx = catHits.firstIndex(where: { $0.id == target.id }) {
                    catHits[idx] = loaded
                } else {
                    catHits.append(loaded)
                }
                refreshCatFallback()
                RexLog.info(.cat, "详情页补全猫源 \(loaded.sourceName) \"\(item.title)\": \(loaded.episodes.count) 集")
            }
        }
    }

    /// 模块搜索结果兜底：优先用详情里的 episodeItems，其次从 episode / 标题文本解析「更新至 N 集」
    private func applyModuleFallback(_ hits: [RexWidgetSearchHit]) {
        guard !hits.isEmpty else {
            moduleFallbackEpisodes = []
            return
        }
        let norm = RexTitleMatcher.normalize(item.title)
        let matched = hits.filter { hit in
            let n = RexTitleMatcher.normalize(hit.item.displayTitle)
            guard !n.isEmpty, !norm.isEmpty else { return false }
            return n.contains(norm) || norm.contains(n)
        }
        // 只接受标题能对上的模块结果，避免把不相关条目的集数套到当前影片上
        let pool = matched
        guard !pool.isEmpty else {
            moduleFallbackEpisodes = []
            return
        }
        if let best = pool.max(by: { $0.item.episodeItems.count < $1.item.episodeItems.count }),
           best.item.episodeItems.count > 1 {
            moduleFallbackEpisodes = best.item.episodeItems.enumerated().map { idx, ep in
                MediaEpisode(
                    id: "\(item.id)-e\(idx + 1)",
                    number: idx + 1,
                    title: cleanedEpisodeTitle(ep.displayTitle),
                    overview: "",
                    dateLine: item.dateLine,
                    durationMinutes: item.runtimeMinutes,
                    art: item.art,
                    hasResource: false
                )
            }
            return
        }
        let counts = pool.map { hit -> Int in
            let text = [hit.item.episode, hit.item.displayTitle].joined(separator: " ")
            return RexDetailSeed.parseEpisodeCount(from: text)
        }
        guard let total = counts.max(), total > 1 else {
            moduleFallbackEpisodes = []
            return
        }
        moduleFallbackEpisodes = (1...total).map { n in
            MediaEpisode(
                id: "\(item.id)-e\(n)",
                number: n,
                title: "",
                overview: "",
                dateLine: item.dateLine,
                durationMinutes: item.runtimeMinutes,
                art: item.art,
                hasResource: false
            )
        }
    }

    /// 猫源 / 模块的集名常带「第 80 集 / 80.」前缀，卡片本身已显示「第 N 集」，避免重复
    private func cleanedEpisodeTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            "^第\\s*[0-9零一二三四五六七八九十百千]+\\s*[集话回期]\\s*",
            "^(?:EP?|E)\\s*[0-9]+\\s*",
            "^[0-9]+\\s*[.、:：\\-]\\s*"
        ]
        for p in patterns {
            guard let regex = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { continue }
            let ns = s as NSString
            if let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
                s = ns.replacingCharacters(in: m.range, with: "")
            }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 从猫源搜索结果里挑出真实海报：缓存起来并补齐历史记录里缺失的封面
    private func absorbCover(from hits: [CatSourceHit]) {
        let lower = item.title.lowercased()
        let exact = hits.first { !$0.pic.isEmpty && $0.title.lowercased() == lower }?.pic
        let fallback = hits.first { !$0.pic.isEmpty }?.pic
        guard let pic = exact ?? fallback, !pic.isEmpty else { return }
        coverStore.set(pic, for: item.id)
        historyStore.backfillCover(mediaID: item.id, title: item.title, coverURL: pic, overwrite: exact != nil)
    }

    private var bestKnownCoverURL: String {
        if let cached = coverStore.url(for: item.id) { return cached }
        let lower = item.title.lowercased()
        if let pic = catHits.first(where: { !$0.pic.isEmpty && $0.title.lowercased() == lower })?.pic { return pic }
        if let pic = catHits.first(where: { !$0.pic.isEmpty })?.pic { return pic }
        if let pic = widgetHits.first(where: { !($0.item.imageURL.isEmpty) })?.item.imageURL { return pic }
        return ""
    }

    @MainActor
    private func loadPlayResources(title: String, resources: [RexResource]) async {
        playResLoading = true
        panFirstReady = false
        playResources = []
        rebuildPanItems()
        guard !resources.isEmpty else {
            playResLoading = false
            panFirstReady = true
            return
        }
        var found = await CatSourceResourceService.shared.search(title: title, resources: resources) { partial in
            Task { @MainActor in
                if !Task.isCancelled, partial.count >= playResources.count {
                    if !partial.isEmpty { panFirstReady = true }
                    playResources = partial
                    rebuildPanItems()
                    syncPlayResourcePan()
                }
            }
        }
        if Task.isCancelled { return }
        let mainTitle = title.components(separatedBy: CharacterSet(charactersIn: "：:")).first?.trimmingCharacters(in: .whitespaces) ?? title
        if found.isEmpty, !mainTitle.isEmpty, mainTitle != title {
            found = await CatSourceResourceService.shared.search(title: mainTitle, resources: resources) { partial in
                Task { @MainActor in
                    if !Task.isCancelled, partial.count >= playResources.count {
                        if !partial.isEmpty { panFirstReady = true }
                        playResources = partial
                        rebuildPanItems()
                        syncPlayResourcePan()
                    }
                }
            }
        }
        if Task.isCancelled { return }
        playResources = found
        rebuildPanItems()
        syncPlayResourcePan()
        playResLoading = false
        panFirstReady = true
    }

    @MainActor
    private func syncPlayResourcePan() {
        if let pan = playResourcePan, !panItems.contains(where: { $0.panCategory == pan }) {
            playResourcePan = nil
        }
    }

    /// 直播资源：先拿到各猫源的直播站点，再用影片名搜索相关直播间
    @MainActor
    private func loadLiveResources(title: String, resources: [RexResource]) async {
        liveLoading = true
        let sites = await CatSourceLiveService.shared.liveSites(resources: resources)
        if Task.isCancelled { return }
        liveSites = sites
        if !sites.isEmpty {
            let channels = await CatSourceLiveService.shared.searchChannels(title: title, sites: sites, catResources: resources)
            if Task.isCancelled { return }
            liveChannels = channels
        }
        liveLoading = false
    }

    /// 点击一条网盘分享：先用源自己的 detail 解析出文件 / 剧集列表；
    /// 多集则弹出选集面板，单文件直接播放，解析失败则打开分享页或提示源返回的原因。
    private func openResource(_ res: CatSourcePlayResource) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = res.id
        Task {
            let catResources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.searchableCatSources
            }
            let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: res, catResources: catResources)
            await MainActor.run {
                resolvingResourceID = nil
                if fetched.episodes.count > 1 {
                    detailSheet = .resourceEpisodes(res, fetched.episodes)
                } else if let first = fetched.episodes.first {
                    playEpisode(res, first, allEpisodes: fetched.episodes)
                } else if let web = fetched.fallbackWebURL, let url = URL(string: web) {
                    detailSheet = .web(title: res.panName.isEmpty ? res.title : res.panName, url: url)
                } else {
                    detailSheet = nil
                    showToast(fetched.message ?? "该资源暂无法播放")
                }
            }
        }
    }

    // MARK: - 追剧日历 / 选集下载

    private var calendarEntryID: String { item.id }

    private var inCalendar: Bool { reminderStore.isReminded(calendarEntryID) }

    private func toggleCalendar() {
        let cover = bestKnownCoverURL.isEmpty ? item.poster : bestKnownCoverURL
        let on = reminderStore.toggleSaved(
            id: calendarEntryID,
            title: item.title,
            poster: cover,
            subtitle: item.genreLine.isEmpty ? "已加入追剧日历" : item.genreLine,
            year: item.year,
            tmdbID: item.tmdbID,
            originalTitle: item.originalTitle
        )
        showToast(on ? "已加入追剧日历" : "已移出追剧日历")
    }

    /// 在「选集」面板里勾选若干集后加入下载队列
    private func enqueueResourceDownloads(res: CatSourcePlayResource, episodes: [CatSourceResourceEpisode]) -> (added: Int, skipped: Int) {
        guard !episodes.isEmpty else { return (0, 0) }
        let cover = !res.pic.isEmpty ? res.pic : bestKnownCoverURL
        let mediaKey = "media:\(item.id)"
        var added = 0
        var skipped = 0
        for ep in episodes {
            let label = ep.episodeLabel.isEmpty ? ep.displayName : ep.episodeLabel
            let ok = RexDownloadManager.shared.enqueue(
                title: item.title,
                subtitle: label,
                coverURL: cover,
                sourceURL: "",
                headers: [:],
                mediaID: item.id,
                mediaKey: mediaKey,
                episodeIndex: ep.index,
                episodeName: label,
                replay: .resource(res, episode: ep)
            )
            if ok { added += 1 } else { skipped += 1 }
        }
        return (added, skipped)
    }

    /// 播放选中的某一集 / 文件
    private func playEpisode(_ res: CatSourcePlayResource, _ episode: CatSourceResourceEpisode, allEpisodes: [CatSourceResourceEpisode] = []) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = episode.id
        Task {
            let catResources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.searchableCatSources
            }
            let result = await CatSourceResourceService.shared.playEpisode(resource: res, episode: episode, catResources: catResources)
            await MainActor.run {
                resolvingResourceID = nil
                switch result {
                case .stream(let url, let headers):
                    detailSheet = nil
                    let epName = episode.episodeLabel
                    let suffix = epName.isEmpty || epName == "正片" ? "" : " \(epName)"
                    let title = "\(res.title)\(suffix)"
                    // 同一部影片的同一集续播：读取上次进度；换集或已看完成从 0 开始
                    var startPosition = 0.0
                    if let rec = historyStore.latest(mediaID: item.id, title: item.title),
                       !rec.isFinished,
                       rec.sourceName == res.sourceName,
                       rec.episodeName == epName {
                        startPosition = rec.position
                    }
                    let cover = !res.pic.isEmpty ? res.pic : bestKnownCoverURL
                    let spec = RexPlayerSpec(
                        url: url,
                        title: title,
                        mediaTitle: item.title,
                        headers: headers,
                        historyKey: "media:\(item.id)",
                        mediaID: item.id,
                        coverURL: cover,
                        episodeName: epName,
                        episodeIndex: episode.index,
                        sourceName: res.sourceName,
                        startPosition: startPosition,
                        isLive: false,
                        episodes: [],
                        resourceEpisodes: allEpisodes,
                        replay: .resource(res, episode: episode)
                    )
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        router.push(.playerSpec(spec))
                    }
                case .web(let urlString):
                    guard let url = URL(string: urlString) else {
                        showToast("资源链接无效")
                        return
                    }
                    detailSheet = .web(title: res.panName.isEmpty ? res.title : res.panName, url: url)
                case .failed(let message):
                    detailSheet = nil
                    showToast(message.isEmpty ? "解析失败，请稍后重试" : message)
                }
            }
        }
    }

    // MARK: - Hero

    private var hero: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .bottom) {
                // 背景大图优先 TMDB backdrop（w1280），没有则用本地横版图
                RexHeroBackdrop(artName: item.art, remoteURL: tmdbBackdropURL)
                    .frame(width: w, height: 360)
                    .clipped()

                // 顶部轻压暗保证状态栏/返回可读，底部渐变过渡到浅色页面背景
                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.36), location: 0.0),
                        .init(color: Color.black.opacity(0.05), location: 0.28),
                        .init(color: Color.black.opacity(0.08), location: 0.52),
                        .init(color: Color.black.opacity(0.52), location: 0.80),
                        .init(color: RexTheme.pageBg.opacity(0.94), location: 0.985),
                        .init(color: RexTheme.pageBg, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack(alignment: .bottom, spacing: 14) {
                    heroPoster
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                            .shadow(color: Color.black.opacity(0.65), radius: 10, x: 0, y: 3)
                        Text(detailMetaLine)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.86))
                            .lineLimit(2)
                            .shadow(color: Color.black.opacity(0.55), radius: 6, x: 0, y: 2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
            .frame(width: w, height: 360)
            .clipped()
        }
        .frame(height: 360)
    }

    /// 竖版封面：TMDB poster（w500）优先，未配置或加载失败时用本地 poster 兜底
    private var heroPoster: some View {
        Group {
            if let url = tmdbPosterURL, !url.isEmpty, !posterLoadFailed {
                RexRemoteImage(urlString: url, maxPixel: 600) {
                    posterLoadFailed = true
                    RexLog.warn(.network, "详情页封面加载失败，回退本地图 \"\(item.title)\"")
                }
            } else {
                RexArt(name: item.poster, contentMode: .fill)
            }
        }
        .frame(width: 92, height: 132)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.38), radius: 12, x: 0, y: 6)
        .onChange(of: tmdbPosterURL) { _ in posterLoadFailed = false }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack {
            Button {
                router.pop()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.75)))
            }
            .buttonStyle(RexPressStyle())
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    /// 播放直播频道：直连 / m3u8 直接进播放器；FLV 或无法直连时打开频道网页播放
    private func playLive(_ channel: CatSourceLiveChannel) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = channel.id
        let hadSheet = detailSheet != nil
        if hadSheet { detailSheet = nil }
        Task {
            let resources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.searchableCatSources
            }
            let result = await CatSourceLiveService.shared.play(channel: channel, catResources: resources)
            await MainActor.run {
                resolvingResourceID = nil
                switch result {
                case .stream(let url, let headers):
                    let title = "\(channel.title) · 直播"
                    let spec = RexPlayerSpec(
                        url: url,
                        title: title,
                        mediaTitle: channel.title,
                        headers: headers,
                        historyKey: nil,
                        mediaID: nil,
                        coverURL: channel.pic,
                        episodeName: "直播",
                        episodeIndex: nil,
                        sourceName: channel.site.sourceName,
                        startPosition: 0,
                        isLive: true,
                        episodes: []
                    )
                    if hadSheet {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            router.push(.playerSpec(spec))
                        }
                    } else {
                        router.push(.playerSpec(spec))
                    }
                case .web(let urlString):
                    guard let url = URL(string: urlString) else {
                        showToast("直播地址无效")
                        return
                    }
                    detailSheet = .web(title: channel.title, url: url)
                case .failed(let message):
                    showToast(message)
                }
            }
        }
    }

    // MARK: - Main content

    private var main: some View {
        VStack(alignment: .leading, spacing: 14) {
            actionRow

            if !item.overview.isEmpty {
                Text(item.overview)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !item.ratings.isEmpty {
                ratingsRow
            }

            if isSeedPage {
                episodeSection
                playResourcesSection
                if !hasPlaySectionContent && !isAnyResourceLoading {
                    emptyState
                }
            } else {
                episodeSection
                playResourcesSection
                if !isSeriesContent {
                    relatedSection
                }
                if !hasPlaySectionContent && !isAnyResourceLoading {
                    emptyState
                }
                providerRow
            }

            if !isSeedPage || !item.cast.isEmpty || !item.director.isEmpty {
                castSection
            }
            if !item.genres.isEmpty {
                categorySection
            }

            Spacer(minLength: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var playButtonTitle: String {
        if resumeRecord != nil { return "继续播放" }
        if panItems.isEmpty && catHits.isEmpty && liveSites.isEmpty && liveChannels.isEmpty {
            return (catLoading || widgetLoading || playResLoading || liveLoading) ? "正在加载资源…" : "未加载到相关资源"
        }
        return "立即播放"
    }

    private func resumeSubtitle(_ rec: RexWatchRecord) -> String {
        let ep = rec.episodeBadge
        let progress = rec.isFinished ? "已看完 · 重新播放" : rec.progressText
        return [ep, progress].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func playDefault() {
        // 立即播放优先挑已经有剧集的猫源，其次能直接打开详情的模块，避免点到空线路 / 过期网盘
        if let playableCat = catHits.first(where: { !$0.episodes.isEmpty }) {
            router.push(.catDetail(playableCat))
        } else if let moduleHit = widgetHits.first(where: {
            !$0.item.videoUrl.isEmpty || !$0.item.episodeItems.isEmpty || !$0.item.childItems.isEmpty || !$0.item.link.isEmpty
        }) {
            router.push(.widgetItem(moduleHit.widgetURL, moduleHit.item))
        } else if let first = panItems.first {
            switch first.kind {
            case .catSource:
                if let res = first.catResource { openResource(res) }
            case .module:
                if let hit = first.moduleHit { router.push(.widgetItem(hit.widgetURL, hit.item)) }
            }
        } else if let first = catHits.first {
            router.push(.catDetail(first))
        } else if let first = liveChannels.first {
            playLive(first)
        } else if let first = liveSites.first {
            detailSheet = .liveSite(first)
        } else {
            showToast((catLoading || widgetLoading || playResLoading || liveLoading) ? "正在加载资源…" : "暂无可用资源")
        }
    }

    private func resumeFromHistory(_ rec: RexWatchRecord) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = "resume-\(rec.id)"
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec, mediaIDFallback: item.id)
            await MainActor.run {
                resolvingResourceID = nil
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    showToast("续播地址已失效，请重新选择资源")
                }
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                if let rec = resumeRecord {
                    resumeFromHistory(rec)
                } else {
                    playDefault()
                }
            } label: {
                VStack(spacing: 1) {
                    Text(playButtonTitle)
                        .font(.system(size: 17, weight: .bold))
                    if let rec = resumeRecord {
                        Text(resumeSubtitle(rec))
                            .font(.system(size: 10.5, weight: .medium))
                            .opacity(0.68)
                            .lineLimit(1)
                    }
                }
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 52)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(RexTheme.surfaceStyle(0.55)))
            }
            .buttonStyle(RexPressStyle())

            circleAction(symbol: inWatchlist ? "rectangle.stack.fill" : "rectangle.stack.badge.plus") {
                let added = personalStore.toggleWatchlist(item.id)
                showToast(added ? "已添加到待看" : "已从待看移除")
            }

            circleAction(symbol: liked ? "heart.fill" : "heart") {
                let added = personalStore.toggleFavorite(item.id)
                showToast(added ? "已收藏" : "已取消收藏")
            }

            circleAction(
                symbol: inCalendar ? "calendar.circle.fill" : "calendar",
                active: inCalendar
            ) {
                toggleCalendar()
            }
            .accessibilityLabel(inCalendar ? "移出追剧日历" : "加入追剧日历")
        }
    }

    private func circleAction(symbol: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(active ? RexTheme.accentSoft : RexTheme.textPrimary)
                .frame(width: 52, height: 52)
                .background(
                    Circle().fill(
                        active
                            ? AnyShapeStyle(RexTheme.accent.opacity(0.42))
                            : AnyShapeStyle(RexTheme.surfaceStyle(0.55))
                    )
                )
                .overlay(
                    Circle().strokeBorder(
                        active ? RexTheme.accentSoft.opacity(0.7) : Color.clear,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - 播放资源（网盘 / 采集 / 直播）

    /// 模块搜索入口：资源库「模块」分组关闭时直接跳过，避免白等一轮超时。
    @MainActor
    private func searchModulesIfVisible(title: String) async -> [RexWidgetSearchHit] {
        guard RexResourceStore.shared.isGroupVisible("模块") else { return [] }
        return await RexSubscriptionStore.shared.search(title, timeout: 8, totalLimit: 12) { partial in
            Task { @MainActor in
                if !Task.isCancelled {
                    applyWidgetHits(partial)
                }
            }
        }
    }

    /// 写入模块命中前按资源库显隐过滤（整组或单项被关闭的模块不会再出现在来源里）。
    @MainActor
    private func applyWidgetHits(_ hits: [RexWidgetSearchHit]) {
        let store = RexResourceStore.shared
        let visible = hits.filter { store.isModuleVisible($0.widgetURL) }
        widgetHits = visible
        modulePanItems = visible.map { PlayResourceItem.module($0) }
        applyModuleFallback(visible)
        rebuildPanItems()
    }

    private func rebuildPanItems() {
        let store = RexResourceStore.shared
        // 展示前统一按资源库当前显隐过滤，开关变动后不会残留已关闭来源的条目
        let visibleKeys = Set(store.searchableCatSources.map { CatSourceConfigStore.key(forAddress: $0.address) })
        let visibleCat = playResources.filter { visibleKeys.contains($0.sourceKey) }
        panItems = visibleCat.map { PlayResourceItem.cat($0) } + modulePanItems
    }

    /// 来源筛选后的全部网盘资源：按「网盘类型顺序」稳定排序（同类型内保持原顺序）
    private var filteredPanItems: [PlayResourceItem] {
        let base: [PlayResourceItem]
        switch playSourceFilter {
        case .all: base = panItems
        case .catSource: base = panItems.filter { $0.kind == .catSource }
        case .module: base = panItems.filter { $0.kind == .module }
        }
        let order = panOrderStore.order
        return base.enumerated().sorted { a, b in
            let ia = order.firstIndex(of: a.element.panCategory) ?? order.count
            let ib = order.firstIndex(of: b.element.panCategory) ?? order.count
            if ia != ib { return ia < ib }
            return a.offset < b.offset
        }.map { $0.element }
    }

    /// 按来源分组的横滑卡片数据：来源出现顺序不变，组内按网盘顺序排
    private var panSourceGroups: [PlaySourceGroup] {
        var order: [String] = []
        var buckets: [String: [PlayResourceItem]] = [:]
        for item in filteredPanItems {
            let key = "\(item.kind.rawValue)|\(item.sourceBadge)"
            if buckets[key] == nil {
                order.append(key)
                buckets[key] = []
            }
            buckets[key]?.append(item)
        }
        return order.compactMap { key in
            guard let items = buckets[key], let first = items.first else { return nil }
            var counts: [(CatSourcePanCategory, Int)] = []
            for pan in panOrderStore.order {
                let n = items.filter { $0.panCategory == pan }.count
                if n > 0 { counts.append((pan, n)) }
            }
            let summary = counts.prefix(3).map { "\($0.0.rawValue) \($0.1)" }.joined(separator: " · ")
            return PlaySourceGroup(
                id: key,
                badge: first.sourceBadge,
                isModule: first.kind == .module,
                items: items,
                panSummary: summary
            )
        }
    }

    private var playTabCount: (pan: Int, collect: Int, live: Int) {
        (panItems.count, catHits.count, liveChannels.isEmpty ? liveSites.count : liveChannels.count)
    }

    private var playTotalCount: Int {
        playTabCount.pan + playTabCount.collect + playTabCount.live
    }

    private var playSourceCount: Int {
        var set = Set<String>()
        for r in playResources { set.insert("cat|\(r.sourceName)") }
        for h in widgetHits { set.insert("mod|\(h.widgetTitle)") }
        for h in catHits { set.insert("cat|\(h.sourceName)") }
        for s in liveSites { set.insert("cat|\(s.sourceName)") }
        return set.count
    }

    private var isAnyResourceLoading: Bool {
        playResLoading || widgetLoading || catLoading || liveLoading
    }

    private var hasPlaySectionContent: Bool {
        isAnyResourceLoading || !panItems.isEmpty || !catHits.isEmpty || !liveSites.isEmpty || !liveChannels.isEmpty
    }

    private func tabCount(_ tab: PlayResourceTab) -> Int {
        switch tab {
        case .pan: return playTabCount.pan
        case .collect: return playTabCount.collect
        case .live: return playTabCount.live
        }
    }

    @ViewBuilder
    private var playResourcesSection: some View {
        if hasPlaySectionContent {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    Text("播放资源")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    if isAnyResourceLoading {
                        ProgressView().scaleEffect(0.7)
                    }
                    Spacer(minLength: 0)
                    if playTotalCount > 0 {
                        Text("共 \(playTotalCount) 条 · \(playSourceCount) 个来源")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                    if playResourceTab == .pan && !panItems.isEmpty {
                        Button {
                            detailSheet = .playFilter
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(playHasActiveFilter ? Color(hex: 0xD6CAFF) : Color(hex: 0xC7B6FF))
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(hex: 0x7A5CF0).opacity(playHasActiveFilter ? 0.3 : 0.15))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color(hex: 0x7A5CF0).opacity(playHasActiveFilter ? 0.55 : 0.26), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                playResourceTabSwitcher

                switch playResourceTab {
                case .pan:
                    panTabContent
                case .collect:
                    collectTabContent
                case .live:
                    liveTabContent
                }
            }
            .padding(.top, 4)
            .onChange(of: playResourceTab) { _ in
                if playResourceTab != .live { liveSitesExpanded = false }
            }
        }
    }

    private var playResourceTabSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(PlayResourceTab.allCases) { tab in
                let active = playResourceTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { playResourceTab = tab }
                } label: {
                    HStack(spacing: 4) {
                        Text(tab.rawValue)
                        Text("\(tabCount(tab))")
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.68)
                    }
                    .font(.system(size: 13.5, weight: active ? .bold : .medium))
                    .foregroundColor(active ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(
                        Group {
                            if active {
                                Capsule().fill(RexTheme.surfaceStyle(0.6))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(RexTheme.track))
    }

    // MARK: 网盘

    private var playHasActiveFilter: Bool {
        playSourceFilter != .all
    }

    @ViewBuilder
    private var panTabContent: some View {
        if panItems.isEmpty {
            Text(playResLoading || widgetLoading ? "正在搜索网盘资源…" : "暂无网盘资源")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else {
            // 来源卡片横滑：每个猫源 / 模块一张卡，先看谁搜得多
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(panSourceGroups) { group in
                        panSourceCard(group)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .padding(.horizontal, -20)
            .padding(.top, 2)

            // 全部资源平铺
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("全部资源")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer(minLength: 0)
                Text("\(filteredPanItems.count) 条 · 按网盘顺序")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .padding(.top, 6)

            if !filteredPanItems.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    let preview = Array(filteredPanItems.prefix(3))
                    ForEach(Array(preview.enumerated()), id: \.element.id) { idx, res in
                        Button {
                            pickPlayResource(res)
                        } label: {
                            panResourceRow(res)
                        }
                        .buttonStyle(.plain)
                        .disabled(resolvingResourceID != nil)
                        if idx < preview.count - 1 {
                            Rectangle()
                                .fill(RexTheme.surfaceStyle(0.28))
                                .frame(height: 1)
                        }
                    }
                }
                Button {
                    detailSheet = .playResources(filteredPanItems, playSourceFilter)
                } label: {
                    Text("查看全部 \(filteredPanItems.count) 条网盘资源")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0xC7B6FF))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(hex: 0x7A5CF0).opacity(0.12))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(hex: 0x7A5CF0).opacity(0.2), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                if playResLoading || widgetLoading {
                    Text("仍在继续搜索其他来源…")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            } else {
                Text("该筛选下暂无资源，可在右上角筛选里切换来源")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
    }

    private func panSourceCard(_ group: PlaySourceGroup) -> some View {
        let dotColor: Color = group.isModule ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0)
        let accentText: Color = group.isModule ? Color(hex: 0x8FC2FF) : Color(hex: 0xC7B6FF)
        return Button {
            detailSheet = .playSource(group.badge, group.items)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                    Text(group.badge)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(group.items.count) 条")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(accentText)
                        .lineLimit(1)
                }
                if !group.panSummary.isEmpty {
                    Text(group.panSummary)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                        .padding(.top, 4)
                }
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(group.items.prefix(3)) { res in
                        HStack(spacing: 7) {
                            RexPanBadge(category: res.panCategory, size: 20)
                            Text(res.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.92))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.top, 9)
                Rectangle()
                    .fill(RexTheme.surfaceStyle(0.3))
                    .frame(height: 1)
                    .padding(.top, 9)
                HStack(spacing: 0) {
                    Text("全部 \(group.items.count) 条")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(accentText)
                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
            }
            .padding(12)
            .frame(width: 252, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func panResourceRow(_ res: PlayResourceItem) -> some View {
        let sourceColor: Color = res.kind == .module ? Color(hex: 0x4E9BF0) : Color(hex: 0x8B6CFF)
        let meta = panRowMeta(res)
        return HStack(alignment: .top, spacing: 10) {
            RexPanBadge(category: res.panCategory, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(res.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle()
                        .fill(sourceColor)
                        .frame(width: 5, height: 5)
                    Text(res.sourceBadge)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(res.kind == .module ? Color(hex: 0x8FC2FF) : Color(hex: 0xB9A8FF))
                        .lineLimit(1)
                    if !meta.isEmpty {
                        Text("·")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text(meta)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if let rid = resolvingResourceID, rid == res.catResource?.id || rid == res.moduleHit?.id || rid.hasPrefix((res.catResource?.id ?? "") + "|") {
                ProgressView().scaleEffect(0.65)
            } else if let size = res.catResource?.sizeText, !size.isEmpty {
                Text(size)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    /// 资源行的副标题：清晰度 / 标签（不含网盘名，网盘由左侧色块表达）
    private func panRowMeta(_ res: PlayResourceItem) -> String {
        var parts: [String] = []
        let quality = res.badgeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !quality.isEmpty, quality != "其他" {
            parts.append(quality)
        }
        for tag in res.tags where !parts.contains(tag) {
            parts.append(tag)
        }
        return parts.prefix(3).joined(separator: " · ")
    }

    private func pickPlayResource(_ res: PlayResourceItem) {
        switch res.kind {
        case .catSource:
            if let cat = res.catResource { openResource(cat) }
        case .module:
            if let hit = res.moduleHit {
                router.push(.widgetItem(hit.widgetURL, hit.item))
            }
        }
    }

    private func sourceBadgePill(_ text: String, isModule: Bool) -> some View {
        let color = isModule ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0)
        return Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    // MARK: 采集

    private var collectSourcesCount: Int {
        Set(catHits.map { $0.sourceName }).count
    }

    @ViewBuilder
    private var collectTabContent: some View {
        if catHits.isEmpty {
            Text(catLoading ? "正在搜索采集线路…" : "暂无采集线路")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("采集线路")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("共 \(catHits.count) 条 · \(collectSourcesCount) 个猫源")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 2)
                ForEach(Array(catHits.prefix(3))) { hit in
                    Button {
                        router.push(.catDetail(hit))
                    } label: {
                        CollectLineRow(hit: hit)
                    }
                    .buttonStyle(.plain)
                }
                if catHits.count > 3 {
                    Rectangle()
                        .fill(RexTheme.surfaceStyle(0.3))
                        .frame(height: 1)
                    Button {
                        detailSheet = .collectLines(catHits)
                    } label: {
                        HStack(spacing: 4) {
                            Text("查看全部 \(catHits.count) 条采集线路")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.45), lineWidth: 1)
            )
            Text("点击线路进入选集，采集资源直接在线播放，不占用网盘账号")
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: 直播

    private var liveSourcesCount: Int {
        let names = liveChannels.isEmpty ? liveSites.map { $0.sourceName } : liveChannels.map { $0.site.sourceName }
        return Set(names).count
    }

    @ViewBuilder
    private var liveTabContent: some View {
        if liveChannels.isEmpty && liveSites.isEmpty {
            Text(liveLoading ? "正在搜索直播频道…" : "暂无直播资源")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else if !liveChannels.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("直播频道")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("共 \(liveChannels.count) 个 · \(liveSourcesCount) 个猫源")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 2)
                ForEach(Array(liveChannels.prefix(3))) { channel in
                    Button {
                        playLive(channel)
                    } label: {
                        LiveChannelRow(channel: channel)
                    }
                    .buttonStyle(.plain)
                    .disabled(resolvingResourceID != nil)
                }
                if liveChannels.count > 3 {
                    Rectangle()
                        .fill(RexTheme.surfaceStyle(0.3))
                        .frame(height: 1)
                    Button {
                        detailSheet = .liveChannels(liveChannels)
                    } label: {
                        HStack(spacing: 4) {
                            Text("查看全部 \(liveChannels.count) 个直播频道")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.45), lineWidth: 1)
            )
            Text("直播资源来自猫源直播站点，点击频道直接播放")
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.horizontal, 4)
        } else {
            let shown = liveSitesExpanded ? Array(liveSites.prefix(12)) : Array(liveSites.prefix(3))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("直播站点")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("共 \(liveSites.count) 个 · \(liveSourcesCount) 个猫源")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 2)
                ForEach(shown) { site in
                    Button {
                        detailSheet = .liveSite(site)
                    } label: {
                        liveSiteRow(site)
                    }
                    .buttonStyle(.plain)
                }
                if liveSites.count > 3 {
                    Rectangle()
                        .fill(RexTheme.surfaceStyle(0.3))
                        .frame(height: 1)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { liveSitesExpanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(liveSitesExpanded ? "收起直播站点" : "查看全部 \(liveSites.count) 个直播站点")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: liveSitesExpanded ? "chevron.up" : "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.45), lineWidth: 1)
            )
            Text("直播资源来自猫源直播站点，点击站点查看频道并播放" + (liveLoading ? "（仍在搜索相关频道…）" : ""))
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.horizontal, 4)
        }
    }

    private func liveSiteRow(_ site: CatSourceLiveSite) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0xE8687A).opacity(0.14))
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE8687A))
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(site.siteName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    sourceBadgePill("猫源 · \(site.sourceName)", isModule: false)
                }
                Text("\(site.category) · 点击进入频道")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("直播中")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xE8687A))
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(Capsule().fill(Color(hex: 0xE8687A).opacity(0.12)))
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.vertical, 7)
    }

    private var ratingsRow: some View {
        HStack(spacing: 10) {
            ForEach(item.ratings) { rating in
                HStack(spacing: 4) {
                    Text(platformLabel(rating.source))
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(platformColor(rating.source))
                        )
                    Text(rating.value)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary.opacity(0.8))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func platformLabel(_ source: String) -> String {
        if source == "豆瓣" { return "豆" }
        if source == "Bangumi" { return "BG" }
        return source
    }

    private func platformColor(_ source: String) -> Color {
        switch source {
        case "TMDB": return Color(hex: 0x01B4E4)
        case "IMDb": return Color(hex: 0xF5C518)
        default: return Color(hex: 0x2F7A4A)
        }
    }

    // MARK: - Series

    private var episodeSection: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 10) {
                episodeHeaderRow(proxy: proxy)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(displayEpisodes) { ep in
                            episodeCard(ep)
                                .id(ep.id)
                                .onTapGesture {
                                    handleEpisodeTap(ep)
                                }
                        }
                    }
                    .padding(.horizontal, 1)
                    .padding(.vertical, 4)
                }
                .frame(height: 134)
            }
            .padding(.top, 6)
            .onAppear {
                scrollToInitialEpisode(proxy: proxy)
            }
            .onChange(of: tmdbEpisodes.count) { _ in
                // TMDB 剧集加载完成后（例如 136 → 211）重新定位到当前集
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    scrollToInitialEpisode(proxy: proxy)
                }
            }
            .onChange(of: pendingScrollEpisode) { value in
                guard let number = value else { return }
                scrollToEpisode(number: number, proxy: proxy)
                pendingScrollEpisode = nil
            }
        }
    }

    /// 进入页面 / TMDB 列表刷新后把当前集滚到可见位置（继续播放的集可能在很后面）
    private func scrollToInitialEpisode(proxy: ScrollViewProxy) {
        guard let ep = episodes.first(where: { $0.number == highlightedEpisodeNumber }) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            proxy.scrollTo(ep.id, anchor: .center)
        }
    }

    /// 观看记录对应的集号；已看完时继续播放会自动切下一集，这里同步 +1
    private var resumeTargetEpisodeNumber: Int? {
        guard let rec = resumeRecord, var n = rec.episodeNumber else { return nil }
        if rec.isFinished { n += 1 }
        return n
    }

    /// 有片源可播：目录自带的 hasResource，或已有观看记录（可以沿用同一片源继续/切集播放）；
    /// 搜索页进入的详情页本身不携带分集数据，只要页面已加载到播放资源就视为可播
    private func episodePlayable(_ ep: MediaEpisode) -> Bool {
        if ep.hasResource || resumeRecord != nil { return true }
        if isSeedPage {
            return !panItems.isEmpty || !catHits.isEmpty || !liveSites.isEmpty || !liveChannels.isEmpty
        }
        return false
    }

    private func handleEpisodeTap(_ ep: MediaEpisode) {
        focusedEpisodeNumber = ep.number
        if isMovieCard {
            showToast(episodePlayable(ep) ? "请从下方「播放资源」选择片源播放" : "暂无可播放片源，请从下方「播放资源」选择")
            return
        }
        let number = ep.number
        guard let rec = resumeRecord else {
            if episodePlayable(ep) {
                showToast("第\(number)集 · 请从下方「播放资源」选择片源播放")
            } else {
                showToast("第\(number)集缺少资源")
            }
            return
        }
        if resumeTargetEpisodeNumber == number {
            resumeFromHistory(rec)
        } else {
            playEpisodeFromHistory(rec, episodeNumber: number)
        }
    }

    /// 点选集卡片：沿用观看记录的同一片源播放该集；当前集保留播放位置，其他集从 0 开始
    private func playEpisodeFromHistory(_ rec: RexWatchRecord, episodeNumber: Int) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = "ep-\(episodeNumber)-\(rec.id)"
        Task {
            let spec = await RexPlaybackLauncher.episodeSpec(for: rec, episodeNumber: episodeNumber, mediaIDFallback: item.id)
            await MainActor.run {
                resolvingResourceID = nil
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    showToast("第\(episodeNumber)集暂无可播放片源，请从下方「播放资源」选择")
                }
            }
        }
    }

    /// 「剧集」+「更新至 N 集」+ 搜索 / 上一集 / 下一集 / 更多
    private func episodeHeaderRow(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 1) {
            Text("剧集")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text(isMovieCard ? "正片" : "更新至 \(episodes.count) 集")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(RexTheme.accentText)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(RexTheme.accentText.opacity(0.14)))
                .padding(.leading, 6)
            Spacer(minLength: 6)
            if !isMovieCard {
                seasonToolButton("magnifyingglass") {
                    detailSheet = .episodeFinder
                }
                seasonToolButton("backward.end.fill") {
                    stepEpisode(-1, proxy: proxy)
                }
                seasonToolButton("forward.end.fill") {
                    stepEpisode(1, proxy: proxy)
                }
                Menu {
                    Button("跳到第一集") {
                        scrollToEpisode(number: episodes.first?.number, proxy: proxy)
                    }
                    Button("跳到最后一集") {
                        scrollToEpisode(number: episodes.last?.number, proxy: proxy)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
            }
        }
    }

    private func seasonToolButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(RexTheme.textSecondary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(RexPressStyle())
    }

    /// 默认高亮：观看记录里正在看的那一集；没有记录时取第一集有资源的，再退化到第一集
    private var defaultCurrentEpisodeNumber: Int {
        if let n = resumeTargetEpisodeNumber, episodes.contains(where: { $0.number == n }) {
            return n
        }
        if let first = episodes.first(where: { $0.hasResource }) {
            return first.number
        }
        return episodes.first?.number ?? 1
    }

    private var highlightedEpisodeNumber: Int {
        focusedEpisodeNumber ?? defaultCurrentEpisodeNumber
    }

    private func scrollToEpisode(number: Int?, proxy: ScrollViewProxy) {
        guard let number = number, let ep = episodes.first(where: { $0.number == number }) else { return }
        focusedEpisodeNumber = ep.number
        withAnimation(.easeInOut(duration: 0.25)) {
            proxy.scrollTo(ep.id, anchor: .center)
        }
    }

    private func stepEpisode(_ delta: Int, proxy: ScrollViewProxy) {
        guard !episodes.isEmpty else { return }
        let current = highlightedEpisodeNumber
        let idx = episodes.firstIndex(where: { $0.number == current }) ?? 0
        let next = max(0, min(episodes.count - 1, idx + delta))
        if next == idx {
            showToast(delta < 0 ? "已经是第一集" : "已经是最后一集")
            return
        }
        scrollToEpisode(number: episodes[next].number, proxy: proxy)
    }

    private func episodeCard(_ ep: MediaEpisode) -> some View {
        let movie = isMovieCard
        let isCurrent = ep.number == highlightedEpisodeNumber
        let playable = episodePlayable(ep)
        let global = ep.number
        let title = episodeTitle(ep)
        let width: CGFloat = 152
        let height: CGFloat = 86
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                DetailEpisodeStill(
                    art: ep.art,
                    url: episodeStillURL(ep),
                    fallbackURL: episodeFallbackURL
                )
                    .frame(width: width, height: height)
                    .clipped()
                    .opacity(movie ? 1 : (playable ? 1 : 0.72))
                LinearGradient(
                    colors: [Color.black.opacity(0.0), Color.black.opacity(playable ? 0.5 : 0.3)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isCurrent ? Color.white : Color.clear, lineWidth: 2.6)
            )
            .overlay(alignment: .topLeading) {
                if movie {
                    Text("正片")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(Color.black.opacity(0.46)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
                        .padding(7)
                } else if playable {
                    Text("第 \(global) 集")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(Color.black.opacity(0.46)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
                        .padding(7)
                } else {
                    Text("缺少资源")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(Color(hex: 0x2B1A05))
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(RexTheme.warningFill))
                        .padding(7)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if playable {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.95))
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(Color(hex: 0x191524))
                            .offset(x: 0.5)
                    }
                    .frame(width: 20, height: 20)
                    .padding(7)
                }
            }
            .shadow(color: Color.black.opacity(isCurrent ? 0.32 : 0.16), radius: isCurrent ? 12 : 8, x: 0, y: 6)

            Text(movie ? item.title : (title.isEmpty ? "第\(global)集" : "第\(global)集 \(title)"))
                .font(.system(size: 11.5, weight: isCurrent ? .heavy : .bold))
                .foregroundColor(isCurrent ? RexTheme.accentText : RexTheme.textPrimary)
                .lineLimit(1)
                .padding(.top, 8)
            Text(playable ? "\(episodeDateLine(ep)) · \(episodeRuntime(ep)) 分钟 · 在线" : "\(episodeDateLine(ep)) · \(episodeRuntime(ep)) 分钟")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
                .padding(.top, 3)
        }
        .frame(width: width, alignment: .leading)
    }

    // MARK: - Related titles (movie)

    @ViewBuilder
    private var relatedSection: some View {
        let related = relatedItems
        if !related.isEmpty {
            let base = item.title.trimmingCharacters(in: CharacterSet.decimalDigits)
            VStack(alignment: .leading, spacing: 12) {
                Text(base.isEmpty ? "相关系列" : "\(base)（系列）")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.top, 6)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(related) { r in
                            relatedCard(r)
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
    }

    private func relatedCard(_ r: RelatedTitle) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                RexArt(name: r.art, contentMode: .fill)
                    .frame(width: 230, height: 130)
                    .clipped()
                if r.progress != nil {
                    LinearGradient(
                        colors: [Color.black.opacity(0.0), Color.black.opacity(0.7)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    VStack(alignment: .leading, spacing: 6) {
                        if let text = r.progressText {
                            Text(text)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        GeometryReader { inner in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.3))
                                Capsule().fill(Color.white)
                                    .frame(width: inner.size.width * CGFloat(r.progress ?? 0))
                            }
                        }
                        .frame(height: 3)
                    }
                    .padding(10)
                }
            }
            .frame(width: 230, height: 130)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text(r.dateLine)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
            Text(r.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
            Text(r.overview)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 230, alignment: .leading)
    }

    // MARK: - Empty state / provider / cast / categories

    private var emptyState: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0x777782))
                    .frame(width: 62, height: 46)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color(hex: 0x3E3E49))
                    .frame(width: 50, height: 34)
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.7))
            }
            .overlay(
                HStack(spacing: 26) {
                    Capsule().fill(Color(hex: 0x777782)).frame(width: 5, height: 9)
                        .rotationEffect(.degrees(20))
                        .offset(y: 27)
                    Capsule().fill(Color(hex: 0x777782)).frame(width: 5, height: 9)
                        .rotationEffect(.degrees(-20))
                        .offset(y: 27)
                },
                alignment: .center
            )
            .frame(height: 64)

            Text("暂无可用资源")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)

            Button {
                personalStore.addWatchlist(item.id)
                showToast("已添加到待看")
            } label: {
                Text("添加到待看")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private var providerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "play.rectangle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color(hex: 0x39A8FF))
            Text(item.providerName)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(RexTheme.textPrimary.opacity(0.75))
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 8)
    }

    private var castSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("演职人员")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(castDisplay) { person in
                        castCard(person)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.top, 4)
    }

    private struct CastDisplay: Identifiable {
        let id: String
        let name: String
        let role: String
        let photoURL: String?
    }

    private var castDisplay: [CastDisplay] {
        if !tmdbCast.isEmpty {
            return tmdbCast.enumerated().map { idx, c in
                let role = (c.character ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return CastDisplay(
                    id: "tmdb-\(c.id ?? idx)-\(idx)",
                    name: c.name,
                    role: role.isEmpty ? "演员" : role,
                    photoURL: c.profileURL
                )
            }
        }
        return credits.map { credit in
            CastDisplay(id: credit.id, name: credit.name, role: credit.role, photoURL: nil)
        }
    }

    private func castCard(_ person: CastDisplay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailCastAvatar(name: person.name, url: person.photoURL)
                .frame(width: 92, height: 92)
                .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .stroke(RexTheme.hairline(0.5), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.16), radius: 10, x: 0, y: 6)

            Text(person.name)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .padding(.top, 7)
            Text(person.role)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
                .padding(.top, 2)
        }
        .frame(width: 92, alignment: .leading)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("分类")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)

            HStack(spacing: 8) {
                ForEach(item.genres, id: \.self) { genre in
                    Text(genre)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.55)))
                }
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Toast

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) {
            toast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeIn(duration: 0.2)) {
                if toast == text {
                    toast = nil
                }
            }
        }
    }
}

// MARK: - Cast avatar & episode finder

/// 演职人员头像：有 TMDB 照片就显示照片，未加载 / 加载失败时显示带首字母的渐变占位
private struct DetailCastAvatar: View {
    let name: String
    let url: String?
    @State private var image: UIImage?

    private static let palettes: [(UInt32, UInt32)] = [
        (0x7FA7FF, 0x2D3E8C),
        (0xFFB3C7, 0x7A2B47),
        (0xA9E6C8, 0x215A46),
        (0xFFD59A, 0x8A4B1F),
        (0xC9B8FF, 0x4A2E8C),
        (0x9AD8F5, 0x1F5673)
    ]

    private var palette: (UInt32, UInt32) {
        var hash = 0
        for scalar in name.unicodeScalars {
            hash = (hash &* 31 &+ Int(scalar.value)) & 0x7FFFFFFF
        }
        return Self.palettes[hash % Self.palettes.count]
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: palette.0), Color(hex: palette.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundColor(Color.white.opacity(0.82))
            }
        }
        .task(id: url) {
            image = nil
            guard let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
            if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: 360) {
                image = cached
                return
            }
            if let loaded = await RexRemoteImageCache.shared.load(raw, maxPixel: 360), !Task.isCancelled {
                image = loaded
            }
        }
    }
}

/// 选集搜索：按集数或标题过滤当前季的剧集，点选后跳转定位
private struct EpisodeFinderSheet: View {
    let episodes: [MediaEpisode]
    let currentNumber: Int
    var hasSource: Bool = false
    let onPick: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private func displayNumber(_ ep: MediaEpisode) -> Int {
        ep.number
    }

    private func isPlayable(_ ep: MediaEpisode) -> Bool {
        ep.hasResource || hasSource
    }

    private func title(_ ep: MediaEpisode) -> String {
        let name = ep.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "第\(ep.number)集" : name
    }

    private func dateLine(_ ep: MediaEpisode) -> String {
        ep.dateLine
    }

    private func runtime(_ ep: MediaEpisode) -> Int {
        ep.durationMinutes
    }

    private var filtered: [MediaEpisode] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return episodes }
        let digits = q.filter { $0.isNumber }
        return episodes.filter { ep in
            let shown = String(displayNumber(ep))
            if shown.contains(q) || title(ep).localizedCaseInsensitiveContains(q) { return true }
            if !digits.isEmpty && shown.contains(digits) { return true }
            return false
        }
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("剧集 · 共 \(episodes.count) 集")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button("完成") { dismiss() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    TextField("输入集数或标题，如 12", text: $query)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(RexTheme.hairline(0.8), lineWidth: 1))
                .padding(.horizontal, 18)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { ep in
                            Button {
                                onPick(ep.number)
                            } label: {
                                HStack(spacing: 10) {
                                    Text("\(displayNumber(ep))")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(ep.number == currentNumber ? RexTheme.accentText : RexTheme.textSecondary)
                                        .frame(width: 34, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(title(ep))
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                            .lineLimit(1)
                                        Text("\(dateLine(ep)) · \(runtime(ep)) 分钟 · \(isPlayable(ep) ? "在线" : "缺少资源")")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(isPlayable(ep) ? RexTheme.textSecondary : RexTheme.warning)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if ep.number == currentNumber {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(RexTheme.accentText)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(RexTheme.surfaceStyle(ep.number == currentNumber ? 0.72 : 0.4)))
                            }
                            .buttonStyle(.plain)
                        }
                        if filtered.isEmpty {
                            Text("没有找到匹配的集数")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .padding(.top, 30)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

/// 选集卡片封面：优先 TMDB 分集剧照（still_path），没有 / 加载失败时回退 TMDB 背景图 / 海报，再回退主图
private struct DetailEpisodeStill: View {
    let art: String
    let url: String?
    let fallbackURL: String?
    @State private var image: UIImage?

    private func loadImage(_ raw: String, maxPixel: CGFloat) async -> UIImage? {
        if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: maxPixel) {
            return cached
        }
        return await RexRemoteImageCache.shared.load(raw, maxPixel: maxPixel)
    }

    var body: some View {
        ZStack {
            RexArt(name: art, contentMode: .fill)
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            }
        }
        .task(id: "\(url ?? "")|\(fallbackURL ?? "")", priority: .userInitiated) {
            let candidates = [url, fallbackURL]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            // 卡片显示尺寸 152×86pt，480px 解码足够（@3x 约 456×258），明显快于 780px
            for raw in candidates {
                if Task.isCancelled { return }
                if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: 480) {
                    image = cached
                    return
                }
                if let loaded = await loadImage(raw, maxPixel: 480), !Task.isCancelled {
                    image = loaded
                    return
                }
            }
            image = nil
        }
    }
}
