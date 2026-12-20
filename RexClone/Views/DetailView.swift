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
            if let cached = RexRemoteImageCache.shared.image(for: raw) {
                remoteImage = cached
                return
            }
            if let loaded = await RexRemoteImageCache.shared.load(raw), !Task.isCancelled {
                remoteImage = loaded
            }
        }
    }
}

private enum DetailSheetItem: Identifiable {
    case playResources([PlayResourceItem], PlayPanSourceFilter)
    case resourceEpisodes(CatSourcePlayResource, [CatSourceResourceEpisode])
    case collectLines([CatSourceHit])
    case liveChannels([CatSourceLiveChannel])
    case liveSite(CatSourceLiveSite)
    case web(title: String, url: URL)
    case panOrder

    var id: String {
        switch self {
        case .playResources(let items, let filter):
            return "play-\(filter.rawValue)-\(items.count)-\(items.first?.id ?? "")"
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
        }
    }
}

private enum PlayResourceTab: String, CaseIterable, Identifiable {
    case pan = "网盘"
    case collect = "采集"
    case live = "直播"

    var id: String { rawValue }
}

struct DetailView: View {
    let item: MediaItem
    @EnvironmentObject private var router: RexRouter

    @State private var selectedSeasonIndex = 0
    @State private var episodePage = 0
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @State private var toast: String?
    @State private var catHits: [CatSourceHit] = []
    @State private var catLoading = false
    @State private var widgetHits: [RexWidgetSearchHit] = []
    @State private var widgetLoading = false
    @State private var playResources: [CatSourcePlayResource] = []
    @State private var playResLoading = false
    @State private var playResourcePan: CatSourcePanCategory? = nil
    @State private var playSourceFilter: PlayPanSourceFilter = .all
    @ObservedObject private var panOrderStore = CatSourcePanOrderStore.shared
    @State private var panItems: [PlayResourceItem] = []
    @State private var tmdbBackdropURL: String?
    @State private var tmdbPosterURL: String?
    @State private var playResourceTab: PlayResourceTab = .pan
    @State private var liveSites: [CatSourceLiveSite] = []
    @State private var liveChannels: [CatSourceLiveChannel] = []
    @State private var liveLoading = false
    @State private var liveSitesExpanded = false
    @State private var detailSheet: DetailSheetItem?
    @State private var resolvingResourceID: String?
    @State private var downloadContext: RexDownloadPickerContext?

    private var liked: Bool { personalStore.isFavorite(item.id) }
    private var inWatchlist: Bool { personalStore.isWatchlisted(item.id) }

    /// 有观看历史时，「立即播放」变成「继续播放」并带上进度
    private var resumeRecord: RexWatchRecord? {
        guard let rec = historyStore.latest(mediaID: item.id, title: item.title), !rec.streamURL.isEmpty else { return nil }
        return rec
    }

    private var seasons: [MediaSeason] { RexCatalog.seasons(for: item) }
    private var relatedItems: [RelatedTitle] { RexCatalog.related(for: item) }
    private var credits: [CastCredit] { RexCatalog.credits(for: item) }

    private var currentSeason: MediaSeason? {
        if seasons.indices.contains(selectedSeasonIndex) { return seasons[selectedSeasonIndex] }
        return seasons.first
    }

    private var episodes: [MediaEpisode] {
        guard let season = currentSeason else { return [] }
        let start = episodePage * 30
        guard start < season.episodes.count else { return [] }
        let end = min(start + 30, season.episodes.count)
        return Array(season.episodes[start..<end])
    }

    private var pageCount: Int {
        guard let season = currentSeason else { return 1 }
        return max(1, (season.episodes.count + 29) / 30)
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
            RexRecentOpenedStore.shared.record(item.id)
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
                    },
                    onDownloadCat: { res in
                        detailSheet = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            openResource(res, forDownload: true)
                        }
                    }
                )
            case .resourceEpisodes(let res, let episodes):
                CatSourceEpisodeSheet(
                    resource: res,
                    episodes: episodes,
                    resolvingID: resolvingResourceID,
                    onPick: { ep in
                        playEpisode(res, ep)
                    },
                    onDownload: { ep in
                        downloadEpisodes(res: res, episodes: [ep])
                    },
                    onDownloadAll: {
                        downloadEpisodes(res: res, episodes: episodes)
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
            }
        }
        .sheet(item: $downloadContext) { ctx in
            RexDownloadPickerSheet(context: ctx) { added, skipped in
                if added > 0 && skipped > 0 {
                    showToast("已加入下载 \(added) 集，\(skipped) 集已在列表中")
                } else if added > 0 {
                    showToast("已加入下载 \(added) 集")
                } else if skipped > 0 {
                    showToast("所选剧集已在下载列表中")
                }
            }
        }
    }

    /// 用 TMDB 的 backdrop_path（w1280）做背景、poster_path（w500）做封面；未配置时走本地图
    private func loadTMDBArtwork() async {
        tmdbBackdropURL = nil
        tmdbPosterURL = nil
        guard RexTMDBConfig.isConfigured else { return }
        let lookup = await RexTMDBService.lookupArtwork(title: item.title, originalTitle: item.originalTitle)
        guard !Task.isCancelled else { return }
        await MainActor.run {
            tmdbBackdropURL = lookup?.backdropURL
            tmdbPosterURL = lookup?.posterURL
            if let poster = lookup?.posterURL, !poster.isEmpty {
                RexMediaPosterStore.shared.set(poster, for: item.id)
            }
        }
    }

    @MainActor
    private func loadCatResources() async {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        catLoading = true
        widgetLoading = true
        playResLoading = true
        catHits = []
        widgetHits = []
        playResources = []
        rebuildPanItems()
        liveSites = []
        liveChannels = []
        liveLoading = true
        let catResources = RexResourceStore.shared.resources.filter { $0.kind == .catSource }
        // 猫源、模块、猫源网盘/频道资源同时搜索：模块每完成一个就刷新一次，不必等最慢的模块
        async let catTask = CatSourceService.shared.hits(forTitle: title)
        async let modTask = RexSubscriptionStore.shared.search(title, timeout: 8, totalLimit: 12) { partial in
            Task { @MainActor in
                if !Task.isCancelled {
                    widgetHits = partial
                    rebuildPanItems()
                }
            }
        }
        async let playTask: Void = loadPlayResources(title: title, resources: catResources)
        let hits = await catTask
        if Task.isCancelled { return }
        catHits = hits
        catLoading = false
        absorbCover(from: hits)
        let mods = await modTask
        if Task.isCancelled { return }
        widgetHits = mods
        rebuildPanItems()
        widgetLoading = false
        RexLog.info(.module, "详情页模块搜索 \"\(title)\": \(mods.count) 条")
        await playTask
        if Task.isCancelled { return }
        await loadLiveResources(title: title, resources: catResources)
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
        playResources = []
        rebuildPanItems()
        guard !resources.isEmpty else {
            playResLoading = false
            return
        }
        var found = await CatSourceResourceService.shared.search(title: title, resources: resources) { partial in
            Task { @MainActor in
                if !Task.isCancelled {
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
                    if !Task.isCancelled {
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
    private func openResource(_ res: CatSourcePlayResource, forDownload: Bool = false) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = res.id
        Task {
            let catResources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.resources.filter { $0.kind == .catSource }
            }
            let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: res, catResources: catResources)
            await MainActor.run {
                resolvingResourceID = nil
                if forDownload {
                    if !fetched.episodes.isEmpty {
                        downloadContext = makeResourceDownloadContext(res, episodes: fetched.episodes)
                    } else {
                        showToast(fetched.message ?? "该资源暂无可下载的剧集")
                    }
                    return
                }
                if fetched.episodes.count > 1 {
                    detailSheet = .resourceEpisodes(res, fetched.episodes)
                } else if let first = fetched.episodes.first {
                    playEpisode(res, first)
                } else if let web = fetched.fallbackWebURL, let url = URL(string: web) {
                    detailSheet = .web(title: res.panName.isEmpty ? res.title : res.panName, url: url)
                } else {
                    detailSheet = nil
                    showToast(fetched.message ?? "该资源暂无法播放")
                }
            }
        }
    }

    // MARK: - 下载（详情页入口）

    private func makeResourceDownloadContext(_ res: CatSourcePlayResource, episodes: [CatSourceResourceEpisode]) -> RexDownloadPickerContext {
        let cover = !res.pic.isEmpty ? res.pic : bestKnownCoverURL
        let items: [RexDownloadPickerItem] = episodes.map { ep in
            let label = ep.episodeLabel.isEmpty ? ep.displayName : ep.episodeLabel
            return RexDownloadPickerItem(
                id: ep.id,
                title: label,
                subtitle: [ep.displayName, ep.sizeText].filter { !$0.isEmpty && $0 != label }.joined(separator: " · "),
                episodeName: label,
                episodeIndex: ep.index,
                replay: .resource(res, episode: ep)
            )
        }
        let title = res.title.isEmpty ? item.title : res.title
        let sub = [res.panName, res.sourceName, "共 \(episodes.count) 个文件"].filter { !$0.isEmpty }.joined(separator: " · ")
        return RexDownloadPickerContext(
            mediaTitle: item.title,
            mediaID: item.id,
            mediaKey: "media:\(item.id)",
            coverURL: cover,
            headerTitle: title,
            headerSubtitle: sub,
            items: items
        )
    }

    private func makeVodDownloadContext(_ hit: CatSourceHit) -> RexDownloadPickerContext {
        let cover = !hit.pic.isEmpty ? hit.pic : bestKnownCoverURL
        let items: [RexDownloadPickerItem] = hit.episodes.enumerated().map { idx, ep in
            RexDownloadPickerItem(
                id: "\(hit.id)-\(ep.id)-\(idx)",
                title: ep.name.isEmpty ? "第\(idx + 1)集" : ep.name,
                subtitle: hit.title,
                episodeName: ep.name.isEmpty ? "第\(idx + 1)集" : ep.name,
                episodeIndex: idx,
                replay: .vod(hit: hit, episode: ep)
            )
        }
        return RexDownloadPickerContext(
            mediaTitle: item.title,
            mediaID: item.id,
            mediaKey: "media:\(item.id)",
            coverURL: cover,
            headerTitle: hit.title.isEmpty ? item.title : hit.title,
            headerSubtitle: "\(hit.sourceName) · 共 \(hit.episodes.count) 集",
            items: items
        )
    }

    /// 从剧集弹层里直接下载单集 / 或打开整部下载选集
    private func downloadEpisodes(res: CatSourcePlayResource, episodes: [CatSourceResourceEpisode]) {
        guard !episodes.isEmpty else { return }
        detailSheet = nil
        let ctx = makeResourceDownloadContext(res, episodes: episodes)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            downloadContext = ctx
        }
    }

    /// 详情页操作行的「下载」按钮：优先用当前筛选出的猫源网盘资源，其次采集接口
    private func startDownloadFlow() {
        guard resolvingResourceID == nil else { return }
        if let res = (filteredPanItems.first(where: { $0.kind == .catSource })?.catResource
                      ?? panItems.first(where: { $0.kind == .catSource })?.catResource) {
            openResource(res, forDownload: true)
            return
        }
        if let hit = catHits.first(where: { !$0.episodes.isEmpty }) {
            downloadContext = makeVodDownloadContext(hit)
            return
        }
        if panItems.isEmpty && catHits.isEmpty {
            showToast((catLoading || widgetLoading || playResLoading) ? "正在加载资源，请稍候" : "暂无可下载的播放资源")
        } else if panItems.contains(where: { $0.kind == .module }) {
            showToast("模块资源暂不支持离线下载，请切换猫源资源")
        } else {
            showToast("暂无可下载的播放资源")
        }
    }

    private func downloadFromCard(_ item: PlayResourceItem) {
        switch item.kind {
        case .catSource:
            if let res = item.catResource { openResource(res, forDownload: true) }
        case .module:
            showToast("模块资源暂不支持离线下载，请切换猫源资源")
        }
    }

    /// 播放选中的某一集 / 文件
    private func playEpisode(_ res: CatSourcePlayResource, _ episode: CatSourceResourceEpisode) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = episode.id
        Task {
            let catResources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.resources.filter { $0.kind == .catSource }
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
                        .init(color: Color(hex: 0xF6EEF6).opacity(0.94), location: 0.985),
                        .init(color: Color(hex: 0xF6EEF6), location: 1.0)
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
                        Text(item.detailMetaLine)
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

    /// 竖版封面：TMDB poster（w500）优先，未配置时用本地 poster 兜底
    private var heroPoster: some View {
        Group {
            if let url = tmdbPosterURL, !url.isEmpty {
                RexRemoteImage(urlString: url)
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
                    .background(Circle().fill(Color.white.opacity(0.75)))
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
                RexResourceStore.shared.resources.filter { $0.kind == .catSource }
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

            Text(item.overview)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            ratingsRow

            playResourcesSection

            if item.isSeries {
                seasonSection
                episodeSection
                if !hasPlaySectionContent && !catLoading && !widgetLoading && !playResLoading && !liveLoading {
                    emptyState
                }
                providerRow
            } else {
                relatedSection
                if !hasPlaySectionContent && !catLoading && !widgetLoading && !playResLoading && !liveLoading {
                    emptyState
                }
                providerRow
            }

            castSection
            categorySection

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
        if let first = panItems.first {
            switch first.kind {
            case .catSource:
                if let res = first.catResource { openResource(res) }
            case .module:
                if let hit = first.moduleHit { router.push(.widgetItem(hit.widgetURL, hit.item)) }
            }
        } else if let first = liveChannels.first {
            playLive(first)
        } else if let first = liveSites.first {
            detailSheet = .liveSite(first)
        } else if let first = catHits.first {
            router.push(.catDetail(first))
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
                .background(Capsule().fill(Color.white.opacity(0.55)))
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

            circleAction(symbol: "arrow.down.circle") {
                startDownloadFlow()
            }
            .accessibilityLabel("下载")
        }
    }

    private func circleAction(symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.white.opacity(0.55)))
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - 播放资源（网盘 / 采集 / 直播）

    private func rebuildPanItems() {
        panItems = playResources.map { PlayResourceItem.cat($0) } + widgetHits.map { PlayResourceItem.module($0) }
    }

    private var availablePanCategories: [CatSourcePanCategory] {
        panOrderStore.order.filter { p in panItems.contains { $0.panCategory == p } }
    }

    private var panBaseItems: [PlayResourceItem] {
        guard let pan = playResourcePan else { return panItems }
        return panItems.filter { $0.panCategory == pan }
    }

    private var filteredPanItems: [PlayResourceItem] {
        switch playSourceFilter {
        case .all: return panBaseItems
        case .catSource: return panBaseItems.filter { $0.kind == .catSource }
        case .module: return panBaseItems.filter { $0.kind == .module }
        }
    }

    private var filteredSourceBadges: [(text: String, isModule: Bool)] {
        var seen = Set<String>()
        var out: [(text: String, isModule: Bool)] = []
        for item in filteredPanItems {
            let key = "\(item.kind.rawValue)|\(item.sourceBadge)"
            if seen.insert(key).inserted {
                out.append((item.sourceBadge, item.kind == .module))
            }
        }
        return out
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
                HStack(alignment: .firstTextBaseline, spacing: 8) {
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
                                Capsule().fill(Color.white.opacity(0.6))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.26)))
    }

    // MARK: 网盘

    @ViewBuilder
    private var panTabContent: some View {
        if panItems.isEmpty {
            Text(playResLoading || widgetLoading ? "正在搜索网盘资源…" : "暂无网盘资源")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else {
            panChipRow
            panSourceFilterRow
            if let first = filteredPanItems.first {
                playResourceCard(
                    first,
                    totalCount: filteredPanItems.count,
                    sourceCount: filteredSourceBadges.count,
                    badges: filteredSourceBadges,
                    onDownload: { downloadFromCard(first) }
                )
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onTapGesture {
                    detailSheet = .playResources(filteredPanItems, playSourceFilter)
                }
                if playResLoading || widgetLoading {
                    Text("仍在继续搜索其他来源…")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            } else {
                Text("该筛选下暂无资源，可切换上方网盘或来源")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
    }

    private var panChipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                panChip(title: "全部", count: panItems.count, active: playResourcePan == nil) {
                    playResourcePan = nil
                }
                ForEach(availablePanCategories) { pan in
                    let count = panItems.filter { $0.panCategory == pan }.count
                    panChip(title: pan.rawValue, count: count, active: playResourcePan == pan) {
                        playResourcePan = pan
                    }
                    .onLongPressGesture(minimumDuration: 0.45) {
                        detailSheet = .panOrder
                    }
                }
                Button {
                    detailSheet = .panOrder
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.26)))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
        }
    }

    private func panChip(title: String, count: Int, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { action() }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: active ? .bold : .medium))
                Text("\(count)")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundColor(active ? RexTheme.textPrimary : RexTheme.textSecondary)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(
                Capsule().fill(active ? Color.white.opacity(0.55) : Color.white.opacity(0.26))
            )
        }
        .buttonStyle(.plain)
    }

    private var panSourceFilterRow: some View {
        let base = panBaseItems
        let catCount = base.filter { $0.kind == .catSource }.count
        let modCount = base.count - catCount
        return HStack(spacing: 7) {
            sourceFilterChip(.all, text: "全部来源")
            sourceFilterChip(.catSource, text: "猫源 \(catCount)")
            sourceFilterChip(.module, text: "模块 \(modCount)")
            Spacer(minLength: 0)
        }
    }

    private func sourceFilterChip(_ filter: PlayPanSourceFilter, text: String) -> some View {
        let active = playSourceFilter == filter
        let color: Color = filter == .catSource ? Color(hex: 0x7A5CF0) : (filter == .module ? Color(hex: 0x4E9BF0) : RexTheme.textPrimary)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { playSourceFilter = filter }
        } label: {
            Text(text)
                .font(.system(size: 11.5, weight: active ? .bold : .medium))
                .foregroundColor(active ? color : RexTheme.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(active ? Color.white.opacity(0.6) : Color.white.opacity(0.22)))
        }
        .buttonStyle(.plain)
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

    /// 折叠后的网盘预览卡片：只展示第一条资源，点击弹出当前筛选下的全部网盘资源
    private func playResourceCard(
        _ first: PlayResourceItem,
        totalCount: Int,
        sourceCount: Int,
        badges: [(text: String, isModule: Bool)],
        onDownload: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(first.badgeTitle)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text(first.panCategory.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary.opacity(0.75))
                            .padding(.horizontal, 7)
                            .frame(height: 20)
                            .background(Capsule().fill(Color.white.opacity(0.34)))
                    }
                    Text(first.title)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !first.metaLine.isEmpty {
                        Text(first.metaLine)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    Button {
                        onDownload()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 12, weight: .bold))
                            Text("下载")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.55)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("下载该来源")
                    HStack(spacing: 3) {
                        Text("全部 \(totalCount)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    if sourceCount > 1 {
                        Text("\(sourceCount) 个来源")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                }
            }
            if !first.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(first.tags.prefix(5), id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.78))
                                .padding(.horizontal, 8)
                                .frame(height: 22)
                                .background(Capsule().fill(Color.white.opacity(0.3)))
                        }
                    }
                }
            }
            Rectangle()
                .fill(Color.white.opacity(0.3))
                .frame(height: 1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(0..<min(badges.count, 3), id: \.self) { idx in
                        sourceBadgePill(badges[idx].text, isModule: badges[idx].isModule)
                    }
                    if badges.count > 3 {
                        Text("等 \(badges.count) 个来源")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.45), lineWidth: 1)
        )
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
                        .fill(Color.white.opacity(0.3))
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
                    .fill(Color.white.opacity(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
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
                        .fill(Color.white.opacity(0.3))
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
                    .fill(Color.white.opacity(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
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
                        .fill(Color.white.opacity(0.3))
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
                    .fill(Color.white.opacity(0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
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

    private var seasonSection: some View {
        let title = currentSeason?.name ?? "第1季"
        return HStack(alignment: .center) {
            Menu {
                Button("特别季（暂无资源）") {
                    showToast("特别季暂无可用资源")
                }
                ForEach(Array(seasons.enumerated()), id: \.element.id) { idx, season in
                    Button {
                        selectedSeasonIndex = idx
                        episodePage = 0
                    } label: {
                        HStack {
                            if idx == selectedSeasonIndex {
                                Image(systemName: "checkmark")
                            }
                            Text(season.hasResource ? season.name : "\(season.name)（暂无资源）")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                }
            }
            Spacer()
            Button {
                showToast("预告片暂无可用资源")
            } label: {
                Text("预告片")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                let cardWidth = max(150, (geo.size.width - 14) / 2)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(episodes) { ep in
                            episodeCard(ep, width: cardWidth)
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
            .frame(height: 252)

            if pageCount > 1 {
                paginationRow
            }
        }
    }

    private func episodeCard(_ ep: MediaEpisode, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RexArt(name: ep.art, contentMode: .fill)
            }
            .frame(width: width, height: width * 0.5625)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(ep.number == 1 ? 0.9 : 0), lineWidth: 2)
            )

            Text("\(ep.dateLine) · \(ep.hasResource ? "在线资源" : "缺少资源")")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
            Text("第\(ep.number)集 · \(ep.durationMinutes)分钟")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
            Text(ep.title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
            Text(ep.overview)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: width, alignment: .leading)
    }

    private var paginationRow: some View {
        let chunks: [(Int, Int)] = stride(from: 0, to: max(1, (currentSeason?.episodes.count ?? 0)), by: 30).map { start in
            let end = min(start + 30, currentSeason?.episodes.count ?? 0)
            return (start + 1, end)
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(0..<chunks.count, id: \.self) { idx in
                    let chunk = chunks[idx]
                    Button {
                        episodePage = idx
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(chunk.0) · \(chunk.1)")
                                .font(.system(size: 13, weight: idx == episodePage ? .bold : .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            if idx == chunks.count - 1 {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(RexTheme.textPrimary)
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(
                            Capsule().fill(idx == episodePage ? Color.white.opacity(0.9) : Color.white.opacity(0.55))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 18) {
                ForEach(credits) { credit in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().fill(Color.white.opacity(0.72))
                            Text(String(credit.name.prefix(1)))
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .frame(width: 66, height: 66)
                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 2))

                        Text(credit.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                            .frame(width: 78)
                        Text(credit.role)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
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
                        .background(Capsule().fill(Color.white.opacity(0.55)))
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
