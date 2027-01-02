import SwiftUI
import AVKit

// MARK: - 猫源资源详情

private enum CatDetailSheetItem: Identifiable {
    case panList([PlayResourceItem])
    case resourceEpisodes(CatSourcePlayResource, [CatSourceResourceEpisode])
    case web(title: String, url: URL)

    var id: String {
        switch self {
        case .panList(let items):
            return "pan-\(items.count)-\(items.first?.id ?? "")"
        case .resourceEpisodes(let res, let eps):
            return "ep-\(res.id)-\(eps.count)"
        case .web(let title, let url):
            return "web-\(title)-\(url.absoluteString)"
        }
    }
}

struct CatDetailView: View {
    let hit: CatSourceHit
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared

    @State private var sourceHits: [CatSourceHit] = []
    @State private var activeHit: CatSourceHit?
    @State private var detail: CatSourceHit?
    @State private var didLoad = false
    @State private var loadingDetail = false
    @State private var isResolving = false

    @State private var panResources: [CatSourcePlayResource] = []
    @State private var panLoading = false
    @State private var resolvingResourceID: String?

    @State private var sheet: CatDetailSheetItem?
    @State private var toast: String?

    private var current: CatSourceHit { detail ?? activeHit ?? hit }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: current.title)

                    headerCard

                    sourceSection

                    if !current.episodes.isEmpty {
                        episodeGrid
                    } else if loadingDetail || !didLoad {
                        VStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载播放地址…")
                                .font(.rex(12, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                    } else {
                        Text("该来源暂无播放地址，可切换上方其他来源")
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 6)
                    }

                    if !current.content.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("简介")
                                .font(.rex(19, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text(current.content)
                                .font(.rex(13.5, .regular))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 48)
                }
                .transition(.opacity)
            }
        }
        .task(id: hit.id) {
            await loadInitial()
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .panList(let items):
                PlayResourceListSheet(
                    items: items,
                    resolvingID: resolvingResourceID,
                    onPickCat: { res in
                        openResource(res)
                    },
                    onPickModule: { _ in }
                )
            case .resourceEpisodes(let res, let episodes):
                CatSourceEpisodeSheet(
                    resource: res,
                    episodes: episodes,
                    resolvingID: resolvingResourceID,
                    onPick: { ep in
                        playResourceEpisode(res, ep, allEpisodes: episodes)
                    },
                    onDownload: { chosen in
                        enqueueResourceDownloads(res: res, episodes: chosen)
                    }
                )
            case .web(let title, let url):
                ResourceLinkWebSheet(title: title, url: url)
            }
        }
    }

    // MARK: - 头部

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 14) {
            RexRemoteImage(urlString: current.pic)
                .frame(width: 110, height: 156)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(current.title)
                    .font(.rex(20, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                if !current.metaLine.isEmpty {
                    Text(current.metaLine)
                        .font(.rex(13, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(2)
                }
                Text("当前来源：\(current.sourceName)")
                    .font(.rex(12.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                if current.episodeCount > 0 {
                    Text("共 \(current.episodeCount) 个播放地址")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    // MARK: - 播放来源（猫源多来源 + 网盘资源）

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("播放来源")
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                if !sourceHits.isEmpty {
                    Text("猫源 \(sourceHits.count)")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                }
                if !panResources.isEmpty {
                    Text("网盘 \(panResources.count) 条")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                }
                if panLoading {
                    ProgressView().scaleEffect(0.7)
                }
                Spacer(minLength: 0)
            }

            if !sourceHits.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sourceHits) { h in
                            let active = h.id == current.id
                            Button {
                                selectSource(h)
                            } label: {
                                HStack(spacing: 5) {
                                    if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 11, weight: .bold))
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(h.sourceName)
                                            .font(.rex(13, active ? .bold : .medium))
                                            .lineLimit(1)
                                        Text(h.episodeCount > 0 ? "\(h.episodeCount) 个地址" : "点击加载")
                                            .font(.rex(10.5, .medium))
                                            .opacity(0.72)
                                    }
                                }
                                .foregroundColor(active ? RexTheme.accent : RexTheme.textPrimary)
                                .padding(.horizontal, 12)
                                .frame(height: 42)
                                .background(Capsule().fill(active ? RexTheme.surface(0.78) : RexTheme.surface(0.4)))
                                .overlay(Capsule().stroke(active ? RexTheme.accent.opacity(0.55) : Color.clear, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if panLoading && panResources.isEmpty {
                Text("正在搜索网盘资源…")
                    .font(.rex(12.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            } else if !panResources.isEmpty {
                panResourceCard
            }
        }
    }

    private var panResourceCard: some View {
        let first = panResources[0]
        let sourceCount = Set(panResources.map { $0.sourceName }).count
        return Button {
            sheet = .panList(panResources.map { PlayResourceItem.cat($0) })
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("网盘资源")
                            .font(.rex(14.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        if sourceCount > 0 {
                            Text("\(sourceCount) 个来源")
                                .font(.rex(11.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                    }
                    Text(first.title.isEmpty ? current.title : first.title)
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                    Text([first.panName, first.sourceName, first.sizeText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    Text("全部 \(panResources.count)")
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - 选集

    private var episodeGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(current.episodes.count > 1 ? "选集" : "播放")
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer(minLength: 0)
                Button {
                    toggleCalendar()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: inCalendar ? "calendar.circle.fill" : "calendar")
                            .font(.system(size: 12, weight: .bold))
                        Text(inCalendar ? "已追剧" : "追剧日历")
                            .font(.rex(12.5, .semibold))
                    }
                    .foregroundColor(inCalendar ? RexTheme.accent : RexTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Capsule().fill(RexTheme.surfaceStyle(0.6)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(inCalendar ? "移出追剧日历" : "加入追剧日历")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                ForEach(current.episodes) { ep in
                    Button {
                        play(ep)
                    } label: {
                        Text(ep.name)
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.62)))
                    }
                    .buttonStyle(RexPressStyle())
                    .disabled(isResolving)
                }
            }
        }
    }

    // MARK: - 来源加载

    private func loadInitial() async {
        await MainActor.run {
            if activeHit == nil { activeHit = hit }
            sourceHits = [hit]
            absorbCover()
        }
        // 详情补全与全量猫源搜索并行：点进来先用当前这一条立刻补剧集，不再等整轮搜索结束
        async let detailTask: Void = loadDetailIfNeeded()
        async let catTask = CatSourceService.shared.hits(forTitle: hit.title) { partial in
            Task { @MainActor in
                guard !Task.isCancelled else { return }
                var seen = Set<String>()
                var merged: [CatSourceHit] = []
                for h in [hit] + partial where seen.insert(h.id).inserted {
                    merged.append(h)
                }
                sourceHits = merged
            }
        }
        async let panTask: Void = loadPanResources(title: hit.title)
        let found = await catTask
        if !Task.isCancelled {
            await MainActor.run {
                var seen = Set<String>()
                var merged: [CatSourceHit] = []
                for h in [hit] + found where seen.insert(h.id).inserted {
                    merged.append(h)
                }
                sourceHits = merged
            }
        }
        await detailTask
        await panTask
        if Task.isCancelled { return }
    }

    private func loadPanResources(title: String) async {
        await MainActor.run { panLoading = true }
        let resources: [RexResource] = await MainActor.run {
            RexResourceStore.shared.searchableCatSources
        }
        guard !resources.isEmpty else {
            await MainActor.run { panLoading = false }
            return
        }
        let found = await CatSourceResourceService.shared.search(title: title, resources: resources) { partial in
            Task { @MainActor in
                if !Task.isCancelled, partial.count >= panResources.count {
                    panResources = partial
                }
            }
        }
        if Task.isCancelled { return }
        await MainActor.run {
            panResources = found
            panLoading = false
        }
    }

    private func selectSource(_ h: CatSourceHit) {
        guard h.id != current.id else { return }
        activeHit = h
        detail = nil
        didLoad = false
        isResolving = false
        Task { await loadDetailIfNeeded() }
    }

    private func loadDetailIfNeeded() async {
        let target = await MainActor.run { activeHit ?? hit }
        await MainActor.run { absorbCover() }
        // 搜索结果不带剧集时，不管来自 JS 猫源还是纯 MacCMS 采集接口，都补拉一次详情；
        // 之前只对 JS / Node 源补详情，MacCMS 空剧集直接落到「暂无播放地址」。
        let shouldStart = await MainActor.run { () -> Bool in
            guard target.episodes.isEmpty, !didLoad else { return false }
            didLoad = true
            loadingDetail = true
            return true
        }
        guard shouldStart else { return }
        if let loaded = await CatSourceService.shared.loadDetail(hit: target) {
            let stillActive = await MainActor.run { (activeHit ?? hit).id == target.id }
            if stillActive {
                await MainActor.run {
                    detail = loaded
                    loadingDetail = false
                    absorbCover()
                }
                return
            }
        }
        await MainActor.run { loadingDetail = false }
    }

    private func absorbCover() {
        guard let id = matchedMediaID else {
            // 未命中内置目录的猫源条目也记入「最近打开」，重开回到聚合详情页
            RexRecentOpenedStore.shared.record(seed: RexDetailSeed(cat: current))
            return
        }
        RexRecentOpenedStore.shared.record(id)
        Task { await RexMediaPosterStore.shared.resolve(id: id, title: current.title) }
        guard !current.pic.isEmpty else { return }
        coverStore.set(current.pic, for: id)
        historyStore.backfillCover(mediaID: id, title: current.title, coverURL: current.pic, overwrite: true)
    }

    private var historyKey: String {
        if let id = RexCatalog.matchID(title: current.title) { return "media:\(id)" }
        return "title:\(RexTitleMatcher.normalize(current.title))"
    }

    private var matchedMediaID: String? {
        RexCatalog.matchID(title: current.title)
    }

    // MARK: - 追剧日历

    private var calendarEntryID: String {
        if let id = matchedMediaID { return id }
        return "title:\(RexTitleMatcher.normalize(current.title))"
    }

    private var inCalendar: Bool { reminderStore.isReminded(calendarEntryID) }

    private func toggleCalendar() {
        let poster = current.pic.isEmpty ? (matchedMediaID.flatMap { coverStore.url(for: $0) } ?? "") : current.pic
        let on = reminderStore.toggleSaved(
            id: calendarEntryID,
            title: current.title,
            poster: poster,
            subtitle: current.sourceName.isEmpty ? "已加入追剧日历" : "猫源 · \(current.sourceName)",
            year: Int(current.year.prefix(4)) ?? 0
        )
        showToast(on ? "已加入追剧日历" : "已移出追剧日历")
    }

    // MARK: - 网盘来源播放 / 下载

    private func openResource(_ res: CatSourcePlayResource) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = res.id
        Task {
            let resources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.searchableCatSources
            }
            let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: res, catResources: resources)
            await MainActor.run {
                resolvingResourceID = nil
                if fetched.episodes.count > 1 {
                    showSheet(.resourceEpisodes(res, fetched.episodes))
                } else if let first = fetched.episodes.first {
                    playResourceEpisode(res, first, allEpisodes: fetched.episodes)
                } else if let web = fetched.fallbackWebURL, let url = URL(string: web) {
                    showSheet(.web(title: res.panName.isEmpty ? res.title : res.panName, url: url))
                } else {
                    sheet = nil
                    showToast(fetched.message ?? "该资源暂无法播放")
                }
            }
        }
    }

    private func showSheet(_ item: CatDetailSheetItem) {
        if sheet != nil {
            sheet = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                sheet = item
            }
        } else {
            sheet = item
        }
    }

    private func playResourceEpisode(_ res: CatSourcePlayResource, _ episode: CatSourceResourceEpisode, allEpisodes: [CatSourceResourceEpisode] = []) {
        guard resolvingResourceID == nil else { return }
        resolvingResourceID = episode.id
        Task {
            let resources: [RexResource] = await MainActor.run {
                RexResourceStore.shared.searchableCatSources
            }
            let result = await CatSourceResourceService.shared.playEpisode(resource: res, episode: episode, catResources: resources)
            await MainActor.run {
                resolvingResourceID = nil
                switch result {
                case .stream(let url, let headers):
                    let hadSheet = sheet != nil
                    sheet = nil
                    let epName = episode.episodeLabel
                    let suffix = epName.isEmpty || epName == "正片" ? "" : " \(epName)"
                    let title = "\(res.title.isEmpty ? current.title : res.title)\(suffix)"
                    var startPosition = 0.0
                    if let rec = historyStore.latest(mediaID: matchedMediaID, title: current.title),
                       !rec.isFinished,
                       rec.sourceName == res.sourceName,
                       rec.episodeName == epName {
                        startPosition = rec.position
                    }
                    let cover = !res.pic.isEmpty ? res.pic : current.pic
                    let spec = RexPlayerSpec(
                        url: url,
                        title: title,
                        mediaTitle: current.title,
                        headers: headers,
                        historyKey: historyKey,
                        mediaID: matchedMediaID,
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
                    if hadSheet {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            router.push(.playerSpec(spec))
                        }
                    } else {
                        router.push(.playerSpec(spec))
                    }
                case .web(let urlString):
                    guard let url = URL(string: urlString) else {
                        showToast("资源链接无效")
                        return
                    }
                    showSheet(.web(title: res.panName.isEmpty ? res.title : res.panName, url: url))
                case .failed(let message):
                    sheet = nil
                    showToast(message.isEmpty ? "解析失败，请稍后重试" : message)
                }
            }
        }
    }

    private func enqueueResourceDownloads(res: CatSourcePlayResource, episodes: [CatSourceResourceEpisode]) -> (added: Int, skipped: Int) {
        guard !episodes.isEmpty else { return (0, 0) }
        let cover = !res.pic.isEmpty ? res.pic : current.pic
        let mediaKey = matchedMediaID.map { "media:\($0)" } ?? historyKey
        var added = 0
        var skipped = 0
        for ep in episodes {
            let label = ep.episodeLabel.isEmpty ? ep.displayName : ep.episodeLabel
            let ok = RexDownloadManager.shared.enqueue(
                title: current.title,
                subtitle: label,
                coverURL: cover,
                sourceURL: "",
                headers: [:],
                mediaID: matchedMediaID,
                mediaKey: mediaKey,
                episodeIndex: ep.index,
                episodeName: label,
                replay: .resource(res, episode: ep)
            )
            if ok { added += 1 } else { skipped += 1 }
        }
        return (added, skipped)
    }

    // MARK: - 猫源播放

    private func play(_ ep: CatSourceEpisode) {
        let title = "\(current.title) \(ep.name)"
        let index = current.episodes.firstIndex(where: { $0.id == ep.id })
        let key = historyKey
        // 同一集且有历史进度：直接续播已解析的地址
        if let rec = historyStore.latest(mediaID: matchedMediaID, title: current.title),
           rec.id == key,
           !rec.isFinished,
           rec.episodeIndex == index,
           rec.streamURL.lowercased().hasPrefix("http") {
            pushPlayer(url: rec.streamURL, title: title, index: index, ep: ep, startPosition: rec.position, headers: rec.headers, replay: rec.replay)
            return
        }
        if ep.url.hasPrefix("catvod|") {
            guard !isResolving else { return }
            isResolving = true
            Task {
                let url = await CatSourceService.shared.resolvePlay(hit: current, episode: ep)
                await MainActor.run {
                    isResolving = false
                    if let url = url {
                        pushPlayer(url: url, title: title, index: index, ep: ep, startPosition: 0)
                    } else {
                        showToast("播放地址解析失败，请切换其他来源")
                    }
                }
            }
        } else {
            pushPlayer(url: ep.url, title: title, index: index, ep: ep, startPosition: 0)
        }
    }

    private func pushPlayer(url: String, title: String, index: Int?, ep: CatSourceEpisode, startPosition: Double, headers: [String: String] = [:], replay: RexReplayDescriptor? = nil) {
        let spec = RexPlayerSpec(
            url: url,
            title: title,
            mediaTitle: current.title,
            headers: headers,
            historyKey: historyKey,
            mediaID: matchedMediaID,
            coverURL: current.pic.isEmpty ? (matchedMediaID.flatMap { coverStore.url(for: $0) } ?? "") : current.pic,
            episodeName: ep.name,
            episodeIndex: index,
            sourceName: current.sourceName,
            startPosition: startPosition,
            isLive: false,
            hit: current,
            episodes: current.episodes,
            replay: replay ?? .vod(hit: current, episode: ep)
        )
        router.push(.playerSpec(spec))
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeIn(duration: 0.2)) {
                if toast == text { toast = nil }
            }
        }
    }
}

// MARK: - 猫源卡片（搜索结果）

struct CatSourceCard: View {
    let hit: CatSourceHit

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RexRemoteImage(urlString: hit.pic)
                .frame(width: 76, height: 108)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(hit.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("猫源 · \(hit.sourceName)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .lineLimit(1)
                if !hit.metaLine.isEmpty {
                    Text(hit.metaLine)
                        .font(.system(size: 11.5))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(2)
                }
                if hit.episodeCount > 0 {
                    Text("\(hit.episodeCount) 个播放地址")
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

// MARK: - 猫源资源行（详情页）

struct CatSourceRow: View {
    let hit: CatSourceHit

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(RexTheme.accent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.sourceName)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(rowDetail)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
    }

    private var rowDetail: String {
        var parts: [String] = []
        if !hit.remarks.isEmpty { parts.append(hit.remarks) }
        if hit.episodeCount > 0 { parts.append("\(hit.episodeCount) 个播放地址") }
        return parts.isEmpty ? "点击查看播放地址" : parts.joined(separator: " · ")
    }
}
