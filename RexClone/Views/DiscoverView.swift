import SwiftUI
import UIKit

struct DiscoverView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var discoverStore = RexDiscoverStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var heroStore = RexDiscoverHeroStore.shared
    @AppStorage("rex.discover.hero.trailerAutoplay.v1") private var trailerAutoplay: Bool = true
    @State private var heroIndex: Int = 0
    @State private var dragOffset: CGFloat = 0
    @State private var toast: String?
    @State private var resuming = false
    @State private var activeTrailer: RexHeroTrailer?
    @State private var trailerReady = false

    private var heroes: [RexHeroSlide] {
        heroStore.slides.isEmpty ? RexHeroSlide.localFallback : heroStore.slides
    }
    private let treending = RexCatalog.trending

    var body: some View {
        Group {
            switch discoverStore.selected {
            case .home:
                homeBody
            case .avdb:
                AVDBFeedView()
            case .rex:
                RexHomeFeedView()
            case .tmdb:
                RexTMDBFeedView()
            }
        }
    }

    private var homeBody: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                // Full-bleed hero art with scrim
                ZStack(alignment: .top) {
                    Color(hex: 0x0D0C14)
                    RexHeroSlideBackdrop(slide: currentHero)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .id(currentHero.id)
                        .transition(.opacity)
                    if let trailer = activeTrailer {
                        RexHeroTrailerView(
                            trailer: trailer,
                            onReady: { trailerReady = true },
                            onFailure: { dismissTrailer(trailer) }
                        )
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .id(trailer.id)
                        .transition(.opacity)
                    }
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.35),
                            Color.black.opacity(0.1),
                            Color.black.opacity(0.62),
                            Color(hex: 0x0F1614).opacity(0.98)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    RadialGradient(
                        colors: [Color(hex: 0x35553F).opacity(0.55), Color.clear],
                        center: .bottom,
                        startRadius: 40,
                        endRadius: size.height * 0.7
                    )
                }
                .frame(width: size.width, height: size.height)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: size.height * 0.36)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                openHero(currentHero)
                            }

                        heroInfo
                            .padding(.horizontal, 22)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                openHero(currentHero)
                            }

                        pageDots
                            .padding(.top, 18)

                        continueSection
                            .padding(.top, 26)

                        trendingSection
                            .padding(.top, 26)

                        Spacer().frame(height: 120)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            let count = heroes.count
                            guard count > 1 else { return }
                            withAnimation(.easeInOut(duration: 0.35)) {
                                if value.translation.width < -50 {
                                    heroIndex = (min(max(heroIndex, 0), count - 1) + 1) % count
                                } else if value.translation.width > 50 {
                                    heroIndex = (min(max(heroIndex, 0), count - 1) - 1 + count) % count
                                }
                            }
                        }
                )

                if let toast = toast {
                    RexToast(text: toast)
                        .padding(.top, 58)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .task {
            await heroStore.load()
        }
        .task(id: rotationTaskKey) {
            let count = heroes.count
            guard count > 1 else { return }
            while !Task.isCancelled {
                let interval: UInt64
                if activeTrailer != nil {
                    interval = 14_000_000_000
                } else {
                    interval = trailerAutoplay ? 8_000_000_000 : 6_000_000_000
                }
                try? await Task.sleep(nanoseconds: interval)
                if Task.isCancelled { break }
                await MainActor.run {
                    let currentCount = heroes.count
                    guard currentCount > 1 else { return }
                    withAnimation(.easeInOut(duration: 0.5)) {
                        heroIndex = (min(max(heroIndex, 0), currentCount - 1) + 1) % currentCount
                    }
                }
            }
        }
        .task(id: trailerTaskKey) {
            await loadTrailerForCurrentSlide()
        }
        .onChange(of: heroes.count) { newCount in
            if newCount > 0 && heroIndex >= newCount {
                heroIndex = 0
            }
        }
    }

    private var currentHero: RexHeroSlide {
        let list = heroes
        guard !list.isEmpty else { return RexHeroSlide.localFallback[0] }
        return list[min(max(heroIndex, 0), list.count - 1)]
    }

    private var rotationTaskKey: String {
        "\(heroes.count)|\(trailerAutoplay)|\(activeTrailer?.id ?? "none")"
    }

    private var trailerTaskKey: String {
        "\(currentHero.id)|\(trailerAutoplay)"
    }

    /// 当前轮播图停留约 1.5 秒后拉取预告片（IMDb MP4 直链，失败回退 YouTube）并静音循环播放；切图 / 关闭开关时自动取消
    @MainActor
    private func loadTrailerForCurrentSlide() async {
        withAnimation(.easeInOut(duration: 0.35)) {
            activeTrailer = nil
            trailerReady = false
        }
        guard trailerAutoplay else { return }
        guard let item = currentHero.tmdbItem else { return }
        let slideID = currentHero.id
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if Task.isCancelled { return }
        guard let trailer = await RexTMDBService.bestTrailer(mediaType: item.mediaType, id: item.tmdbID) else {
            RexLog.warn(.app, "发现页预告片：\(item.title) 未取得可用预告片")
            return
        }
        if Task.isCancelled { return }
        guard currentHero.id == slideID, trailerAutoplay else { return }
        let sourceText = trailer.mp4URL != nil
            ? "IMDb MP4 直链\(trailer.quality.map { " \($0)" } ?? "")"
            : "内嵌 \(trailer.site)"
        RexLog.info(.app, "发现页预告片：\(item.title) \(sourceText)")
        withAnimation(.easeInOut(duration: 0.55)) {
            trailerReady = false
            activeTrailer = trailer
        }
        // 兜底：12 秒内没有真正开始播放就撤掉，避免网络不通时挡住背景图
        try? await Task.sleep(nanoseconds: 12_000_000_000)
        if Task.isCancelled { return }
        if activeTrailer?.id == trailer.id && !trailerReady {
            RexLog.warn(.app, "发现页预告片：\(item.title) 超时未开始播放，已回退静态大图")
            withAnimation(.easeInOut(duration: 0.4)) { activeTrailer = nil }
        }
    }

    private func dismissTrailer(_ trailer: RexHeroTrailer) {
        guard activeTrailer?.id == trailer.id else { return }
        RexLog.warn(.app, "发现页预告片：\(trailer.title ?? trailer.id) 播放失败，已回退静态大图")
        withAnimation(.easeInOut(duration: 0.35)) {
            activeTrailer = nil
        }
    }

    /// TMDB 轮播：本地目录能匹配到就进聚合详情页（可选猫源/网盘来源），否则进 TMDB 详情页
    private func openHero(_ slide: RexHeroSlide) {
        if let id = slide.localMediaID {
            router.push(.detail(id))
        } else if let item = slide.tmdbItem {
            router.push(.tmdbDetail(item))
        }
    }

    // MARK: - Hero text block

    private var heroInfo: some View {
        VStack(spacing: 14) {
            Text(currentHero.title)
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: Color(hex: 0x8FE3B0).opacity(0.55), radius: 14, x: 0, y: 0)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)

            Text(currentHero.metaLine)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))

            Text(currentHero.overview)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundColor(.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .lineLimit(3)
                .padding(.horizontal, 4)

            HStack(spacing: 12) {
                ForEach(currentHero.ratings) { r in
                    HStack(spacing: 4) {
                        Text(r.source)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(sourceColor(r.source))
                            )
                        Text(r.value)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    private func sourceColor(_ source: String) -> Color {
        switch source {
        case "TMDB": return Color(hex: 0x01B4E4)
        case "IMDb": return Color(hex: 0xF5C518)
        case "豆瓣": return Color(hex: 0x2F7A4A)
        case "Bangumi": return Color(hex: 0xE8557A)
        default: return Color(hex: 0x6B6B76)
        }
    }

    private var pageDots: some View {
        HStack(spacing: 7) {
            ForEach(0..<min(heroes.count, 10), id: \.self) { idx in
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) { heroIndex = idx }
                } label: {
                    Circle()
                        .fill(idx == heroIndex ? Color.white : Color.white.opacity(0.38))
                        .frame(width: 7, height: 7)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Continue watching

    private var continueRecords: [RexWatchRecord] {
        Array(historyStore.records.filter { !$0.isLive && !$0.streamURL.isEmpty }.prefix(6))
    }

    private var continueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("继续观看")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.white)
                if !continueRecords.isEmpty {
                    Text("\(continueRecords.count)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                Spacer()
                if !continueRecords.isEmpty {
                    Button {
                        router.push(.history)
                    } label: {
                        HStack(spacing: 4) {
                            Text("全部")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 22)

            if continueRecords.isEmpty {
                Button {
                    router.push(.search)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("还没有观看记录")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundColor(.white)
                            Text("去搜索一部想看的影片，播放后会自动记录进度")
                                .font(.system(size: 11.5, weight: .regular))
                                .foregroundColor(.white.opacity(0.65))
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                    )
                    .padding(.horizontal, 22)
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(continueRecords) { rec in
                            Button {
                                resume(rec)
                            } label: {
                                WatchProgressCard(record: rec)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 22)
                }
            }
        }
    }

    private func resume(_ rec: RexWatchRecord) {
        guard !resuming else { return }
        resuming = true
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec)
            await MainActor.run {
                resuming = false
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    showToast("续播地址已失效，可从头重新搜索播放")
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeIn(duration: 0.2)) {
                if toast == text { toast = nil }
            }
        }
    }

    // MARK: - Trending

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("正在热映")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    router.push(.explore)
                } label: {
                    Text("探索")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(treending) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            PosterCard(item: item, width: 106, onDark: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 22)
            }
        }
    }

}

private struct RexHeroSlideBackdrop: View {
    let slide: RexHeroSlide

    var body: some View {
        ZStack {
            RexArt(name: slide.localArt, contentMode: .fill)
            if let raw = slide.backdropURL, !raw.isEmpty {
                // 全屏竖屏裁切需要较高像素，避免 3x 屏幕发虚
                RexRemoteImage(urlString: raw, maxPixel: 4096)
            }
        }
    }
}

// MARK: - Watch progress card

struct WatchProgressCard: View {
    let record: RexWatchRecord
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var posterStore = RexMediaPosterStore.shared

    /// TMDB 海报 > 详情页猫源真实海报 > 历史记录里的 coverURL
    private var overrideCover: String? {
        if let id = record.mediaID {
            if let poster = posterStore.url(for: id) { return poster }
            if let cover = coverStore.url(for: id) { return cover }
        }
        return nil
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            WatchCardArtwork(artName: overrideCover == nil ? record.displayArtName : nil,
                             coverURL: overrideCover ?? record.displayCoverURL)
                .frame(width: 236, height: 132)
                .clipped()

            LinearGradient(
                colors: [Color.black.opacity(0), Color.black.opacity(0.82)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 5) {
                Spacer()
                Text(record.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Image(systemName: record.isFinished ? "checkmark.circle.fill" : "play.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                    Text(record.progressText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                    if !record.episodeBadge.isEmpty {
                        Text(record.episodeBadge)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.88))
                            .padding(.horizontal, 5)
                            .frame(height: 16)
                            .background(Capsule().fill(Color.white.opacity(0.2)))
                            .lineLimit(1)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.28))
                        Capsule().fill(Color.white)
                            .frame(width: max(5, geo.size.width * CGFloat(record.progress)))
                    }
                }
                .frame(height: 3)
            }
            .padding(10)
        }
        .frame(width: 236, height: 132)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 5)
        .task(id: record.mediaID) {
            guard let id = record.mediaID, let item = record.catalogItem else { return }
            await posterStore.resolve(id: id, title: item.title, originalTitle: item.originalTitle)
        }
    }
}


/// 继续观看卡片封面：真实远程封面按竖版海报完整展示，两侧用同一张图模糊填充；
/// 没有远程封面时回退到目录本地图。
struct WatchCardArtwork: View {
    let artName: String?
    let coverURL: String?
    @State private var image: UIImage?

    private var localImage: UIImage? {
        guard let name = artName, !name.isEmpty else { return nil }
        return RexArtLoader.image(named: name)
    }

    init(artName: String?, coverURL: String?) {
        self.artName = artName
        self.coverURL = coverURL
        if let raw = coverURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
           let cached = RexRemoteImageCache.shared.image(for: raw) {
            _image = State(initialValue: cached)
        } else {
            _image = State(initialValue: nil)
        }
    }

    var body: some View {
        ZStack {
            if let ui = localImage {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 14)
                    .overlay(Color.black.opacity(0.3))
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFit()
            } else if let image = image {
                Color(hex: 0x14121F)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 14)
                    .overlay(Color.black.opacity(0.3))
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color(hex: 0x2E2A45)
            }
        }
        .task(id: coverURL) {
            guard artName == nil,
                  let raw = coverURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { return }
            if let cached = RexRemoteImageCache.shared.image(for: raw) {
                image = cached
                return
            }
            if let loaded = await RexRemoteImageCache.shared.load(raw), !Task.isCancelled {
                image = loaded
            }
        }
    }
}