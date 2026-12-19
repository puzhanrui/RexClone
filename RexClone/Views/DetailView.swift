import SwiftUI

struct DetailView: View {
    let item: MediaItem
    @EnvironmentObject private var router: RexRouter

    @State private var selectedSeasonIndex = 0
    @State private var episodePage = 0
    @State private var liked = false
    @State private var inWatchlist = false
    @State private var toast: String?
    @State private var catHits: [CatSourceHit] = []
    @State private var catLoading = false
    @State private var widgetHits: [RexWidgetSearchHit] = []
    @State private var widgetLoading = false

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
    }

    @MainActor
    private func loadCatResources() async {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        catLoading = true
        widgetLoading = true
        catHits = []
        widgetHits = []
        // 猫源与模块同时搜索：模块每完成一个就刷新一次，不必等最慢的模块
        async let catTask = CatSourceService.shared.hits(forTitle: title)
        async let modTask = RexSubscriptionStore.shared.search(title, timeout: 10, totalLimit: 18) { partial in
            Task { @MainActor in
                if !Task.isCancelled { widgetHits = partial }
            }
        }
        let hits = await catTask
        if Task.isCancelled { return }
        catHits = hits
        catLoading = false
        let mods = await modTask
        if Task.isCancelled { return }
        widgetHits = mods
        widgetLoading = false
        RexLog.info(.module, "详情页模块搜索 \"\(title)\": \(mods.count) 条")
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
                if let first = catHits.first {
                    router.push(.catDetail(first))
                } else if let first = widgetHits.first {
                    router.push(.widgetItem(first.widgetURL, first.item))
                } else {
                    showToast((catLoading || widgetLoading) ? "正在加载资源…" : "暂无可用资源")
                }
            } label: {
                Text((catHits.isEmpty && widgetHits.isEmpty) ? ((catLoading || widgetLoading) ? "正在加载资源…" : "未加载到相关资源") : "立即播放")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 18)
                    .frame(height: 52)
                    .frame(maxWidth: .infinity)
                    .background(Capsule().fill(Color.white.opacity(0.55)))
            }
            .buttonStyle(RexPressStyle())

            circleAction(symbol: inWatchlist ? "rectangle.stack.fill" : "rectangle.stack.badge.plus") {
                inWatchlist.toggle()
                showToast(inWatchlist ? "已添加到待看" : "已从待看移除")
            }

            circleAction(symbol: liked ? "heart.fill" : "heart") {
                liked.toggle()
                showToast(liked ? "已喜欢" : "已取消喜欢")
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
                inWatchlist = true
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
