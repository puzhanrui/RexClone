import SwiftUI

private enum DetailSheetItem: Identifiable {
    case resourceGroups([CatSourceResourceGroup])
    case resourceEpisodes(CatSourcePlayResource, [CatSourceResourceEpisode])
    case moduleHits([RexWidgetSearchHit])
    case web(title: String, url: URL)
    case panOrder

    var id: String {
        switch self {
        case .resourceGroups(let groups):
            let key = groups.first?.id ?? ""
            return "groups-\(key)-\(groups.count)"
        case .resourceEpisodes(let res, let episodes):
            return "episodes-\(res.id)-\(episodes.count)"
        case .moduleHits(let hits):
            return "module-\(hits.count)-\(hits.first?.id ?? "")"
        case .web(let title, let url):
            return "web-\(title)-\(url.absoluteString)"
        case .panOrder:
            return "pan-order"
        }
    }
}

private enum PlayResourceTab: String, CaseIterable, Identifiable {
    case catSource = "猫源"
    case module = "模块"

    var id: String { rawValue }
}

struct DetailView: View {
    let item: MediaItem
    @EnvironmentObject private var router: RexRouter

    @State private var selectedSeasonIndex = 0
    @State private var episodePage = 0
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @State private var toast: String?
    @State private var catHits: [CatSourceHit] = []
    @State private var catLoading = false
    @State private var widgetHits: [RexWidgetSearchHit] = []
    @State private var widgetLoading = false
    @State private var playResources: [CatSourcePlayResource] = []
    @State private var playResLoading = false
    @State private var playResourcePan: CatSourcePanCategory = .pan115
    @ObservedObject private var panOrderStore = CatSourcePanOrderStore.shared
    @State private var playResourceTab: PlayResourceTab = .catSource
    @State private var detailSheet: DetailSheetItem?
    @State private var resolvingResourceID: String?

    private var liked: Bool { personalStore.isFavorite(item.id) }
    private var inWatchlist: Bool { personalStore.isWatchlisted(item.id) }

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
            await loadCatResources()
        }
        .sheet(item: $detailSheet) { sheet in
            switch sheet {
            case .resourceGroups(let groups):
                CatSourceResourceSheet(groups: groups, resolvingID: resolvingResourceID) { res in
                    openResource(res)
                }
            case .resourceEpisodes(let res, let episodes):
                CatSourceEpisodeSheet(resource: res, episodes: episodes, resolvingID: resolvingResourceID) { ep in
                    playEpisode(res, ep)
                }
            case .moduleHits(let hits):
                ModuleResourceSheet(hits: hits) { hit in
                    detailSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        router.push(.widgetItem(hit.widgetURL, hit.item))
                    }
                }
            case .web(let title, let url):
                ResourceLinkWebSheet(title: title, url: url)
            case .panOrder:
                PanOrderSheet()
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
        let catResources = RexResourceStore.shared.resources.filter { $0.kind == .catSource }
        // 猫源、模块、猫源网盘/频道资源同时搜索：模块每完成一个就刷新一次，不必等最慢的模块
        async let catTask = CatSourceService.shared.hits(forTitle: title)
        async let modTask = RexSubscriptionStore.shared.search(title, timeout: 10, totalLimit: 18) { partial in
            Task { @MainActor in
                if !Task.isCancelled { widgetHits = partial }
            }
        }
        async let playTask: Void = loadPlayResources(title: title, resources: catResources)
        let hits = await catTask
        if Task.isCancelled { return }
        catHits = hits
        catLoading = false
        let mods = await modTask
        if Task.isCancelled { return }
        widgetHits = mods
        widgetLoading = false
        RexLog.info(.module, "详情页模块搜索 \"\(title)\": \(mods.count) 条")
        await playTask
    }

    @MainActor
    private func loadPlayResources(title: String, resources: [RexResource]) async {
        playResLoading = true
        playResources = []
        guard !resources.isEmpty else {
            playResLoading = false
            return
        }
        var found = await CatSourceResourceService.shared.search(title: title, resources: resources) { partial in
            Task { @MainActor in
                if !Task.isCancelled {
                    playResources = partial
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
                        syncPlayResourcePan()
                    }
                }
            }
        }
        if Task.isCancelled { return }
        playResources = found
        syncPlayResourcePan()
        playResLoading = false
    }

    @MainActor
    private func syncPlayResourcePan() {
        if playResources.contains(where: { $0.panCategory == playResourcePan }) { return }
        if let first = panOrderStore.order.first(where: { p in playResources.contains { $0.panCategory == p } }) {
            playResourcePan = first
        }
    }

    /// 点击一条网盘分享：先用源自己的 detail 解析出文件 / 剧集列表；
    /// 多集则弹出选集面板，单文件直接播放，解析失败则打开分享页或提示源返回的原因。
    private func openResource(_ res: CatSourcePlayResource) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = res.id
        Task {
            let catResources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.resources.filter { $0.kind == .catSource }
            }
            let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: res, catResources: catResources)
            await MainActor.run {
                resolvingResourceID = nil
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
                    let suffix = episode.episodeLabel.isEmpty || episode.episodeLabel == "正片" ? "" : " \(episode.episodeLabel)"
                    let title = "\(res.title)\(suffix)"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        if headers.isEmpty {
                            router.push(.player(url: url, title: title))
                        } else {
                            router.push(.playerWithHeaders(url: url, title: title, headers: headers))
                        }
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
            ZStack {
                RexArt(name: item.art, contentMode: .fill)
                    .frame(width: w + 24, height: 340)
                    .blur(radius: 16)
                    .clipped()
                LinearGradient(
                    colors: [
                        Color(hex: 0xF6EEF6).opacity(0.15),
                        Color(hex: 0xF6EEF6).opacity(0.55),
                        Color(hex: 0xF6EEF6)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                VStack(spacing: 8) {
                    Spacer()
                    Text(item.title)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 4)
                        .padding(.horizontal, 24)
                    Spacer().frame(height: 26)
                }
            }
            .frame(width: w, height: 340)
            .clipped()
        }
        .frame(height: 340)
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

    // MARK: - Main content

    private var main: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(item.detailMetaLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)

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
                catSourceSection
                moduleSourceSection
                if catHits.isEmpty && widgetHits.isEmpty && !widgetLoading { emptyState }
                providerRow
            } else {
                relatedSection
                catSourceSection
                moduleSourceSection
                if catHits.isEmpty && widgetHits.isEmpty && !widgetLoading { emptyState }
                providerRow
            }

            castSection
            categorySection

            Spacer(minLength: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                if let first = playResources.first {
                    openResource(first)
                } else if let first = catHits.first {
                    router.push(.catDetail(first))
                } else if let first = widgetHits.first {
                    router.push(.widgetItem(first.widgetURL, first.item))
                } else {
                    showToast((catLoading || widgetLoading || playResLoading) ? "正在加载资源…" : "暂无可用资源")
                }
            } label: {
                Text((playResources.isEmpty && catHits.isEmpty && widgetHits.isEmpty) ? ((catLoading || widgetLoading || playResLoading) ? "正在加载资源…" : "未加载到相关资源") : "立即播放")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 18)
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

            circleAction(symbol: "ellipsis") {
                showToast("更多操作")
            }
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

    // MARK: - 播放资源（猫源网盘 / 频道资源，对应猫源详情页的资源卡片交互）

    private var availablePlayPans: [CatSourcePanCategory] {
        panOrderStore.order.filter { p in playResources.contains { $0.panCategory == p } }
    }

    private var playResourceGroups: [CatSourceResourceGroup] {
        let list = playResources.filter { $0.panCategory == playResourcePan }
        var order: [String] = []
        var map: [String: [CatSourcePlayResource]] = [:]
        for item in list {
            let key = item.groupKey
            if map[key] == nil {
                map[key] = []
                order.append(key)
            }
            map[key]?.append(item)
        }
        return order.compactMap { key in
            guard let items = map[key], let first = items.first else { return nil }
            return CatSourceResourceGroup(
                id: key,
                sourceName: first.sourceName,
                groupName: first.groupName,
                panName: first.panName,
                quality: first.quality,
                resources: items
            )
        }
    }

    /// 当前选中清晰度下的全部分组
    private var currentQualityGroups: [CatSourceResourceGroup] {
        playResourceGroups
    }

    private var currentQualityResources: [CatSourcePlayResource] {
        playResources.filter { $0.panCategory == playResourcePan }
    }

    private var hasPlaySectionContent: Bool {
        playResLoading || !playResources.isEmpty || widgetLoading || !widgetHits.isEmpty
    }

    @ViewBuilder
    private var playResourcesSection: some View {
        if hasPlaySectionContent {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("播放资源")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    if playResourceTab == .catSource ? playResLoading : widgetLoading {
                        ProgressView().scaleEffect(0.7)
                    }
                    Spacer(minLength: 0)
                    playResourceTabSwitcher
                }

                if playResourceTab == .catSource {
                    catPlayResourceContent
                } else {
                    modulePreviewContent
                }
            }
            .padding(.top, 4)
        }
    }

    private var playResourceTabSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(PlayResourceTab.allCases) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { playResourceTab = tab }
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 12.5, weight: playResourceTab == tab ? .bold : .medium))
                        .foregroundColor(playResourceTab == tab ? RexTheme.textPrimary : RexTheme.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(
                            Group {
                                if playResourceTab == tab {
                                    Capsule().fill(Color.white.opacity(0.55))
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

    @ViewBuilder
    private var catPlayResourceContent: some View {
        if playResources.isEmpty {
            Text(playResLoading ? "正在搜索猫源网盘 / 频道资源…" : "暂无猫源资源")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else {
            playPanTabs
            let groups = currentQualityGroups
            if let first = currentQualityResources.first {
                Button {
                    detailSheet = .resourceGroups(groups)
                } label: {
                    playResourceCard(first, totalCount: currentQualityResources.count, groupCount: groups.count)
                }
                .buttonStyle(RexPressStyle())
                if groups.isEmpty {
                    Text("该网盘下暂无资源，可切换上方网盘标签")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                } else if playResLoading {
                    Text("仍在继续搜索其他猫源…")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            } else {
                Text("该网盘下暂无资源，可切换上方网盘标签")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var modulePreviewContent: some View {
        if widgetHits.isEmpty {
            Text(widgetLoading ? "正在搜索模块资源…" : "暂无模块资源")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        } else if let first = widgetHits.first {
            Button {
                detailSheet = .moduleHits(widgetHits)
            } label: {
                modulePreviewCard(first, totalCount: widgetHits.count)
            }
            .buttonStyle(RexPressStyle())
        }
    }

    private var playPanTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(availablePlayPans) { pan in
                    let count = playResources.filter { $0.panCategory == pan }.count
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { playResourcePan = pan }
                    } label: {
                        HStack(spacing: 4) {
                            Text(pan.rawValue)
                                .font(.system(size: 13, weight: playResourcePan == pan ? .bold : .medium))
                            Text("\(count)")
                                .font(.system(size: 11, weight: .semibold))
                                .opacity(0.7)
                        }
                        .foregroundColor(playResourcePan == pan ? RexTheme.textPrimary : RexTheme.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(
                            Capsule().fill(playResourcePan == pan ? Color.white.opacity(0.55) : Color.white.opacity(0.26))
                        )
                    }
                    .buttonStyle(.plain)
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

    /// 折叠后的单个预览卡片：只展示第一条资源，点击弹出当前清晰度的全部资源
    private func playResourceCard(_ first: CatSourcePlayResource, totalCount: Int, groupCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(first.badgeTitle)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        if !first.panName.isEmpty {
                            Text(first.panName)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.75))
                                .padding(.horizontal, 7)
                                .frame(height: 20)
                                .background(Capsule().fill(Color.white.opacity(0.34)))
                        }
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
                    HStack(spacing: 3) {
                        Text("全部 \(totalCount)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    if groupCount > 1 {
                        Text("\(groupCount) 个来源")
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

    /// 模块 tab 折叠后的预览卡片：只展示第一个模块结果，点击弹出全部模块资源
    private func modulePreviewCard(_ first: RexWidgetSearchHit, totalCount: Int) -> some View {
        HStack(spacing: 12) {
            RexRemoteImage(urlString: first.item.imageURL)
                .frame(width: 52, height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text(first.item.displayTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(first.widgetTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                Text("点击查看全部")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text("全部 \(totalCount)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
        .padding(12)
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

    @ViewBuilder
    private var catSourceSection: some View {
        if !catHits.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("相关资源")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                ForEach(catHits.prefix(6)) { hit in
                    Button {
                        router.push(.catDetail(hit))
                    } label: {
                        CatSourceRow(hit: hit)
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
    }

    @ViewBuilder
    private var moduleSourceSection: some View {
        if !widgetHits.isEmpty || widgetLoading {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("模块资源")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    if widgetLoading {
                        ProgressView().scaleEffect(0.7)
                    }
                    Spacer()
                }
                if widgetHits.isEmpty && widgetLoading {
                    Text("正在搜索模块资源…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                if !widgetHits.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(Array(widgetHits.prefix(15))) { hit in
                                Button {
                                    router.push(.widgetItem(hit.widgetURL, hit.item))
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        RexRemoteImage(urlString: hit.item.imageURL)
                                            .frame(width: 112, height: 160)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        Text(hit.item.displayTitle)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                            .frame(width: 112, alignment: .leading)
                                        Text(hit.widgetTitle)
                                            .font(.system(size: 10.5, weight: .regular))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                            .frame(width: 112, alignment: .leading)
                                    }
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }
                }
            }
        }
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
