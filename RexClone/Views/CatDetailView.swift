import SwiftUI
import AVKit

// MARK: - 猫源资源详情

struct CatDetailView: View {
    let hit: CatSourceHit
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @State private var detail: CatSourceHit?
    @State private var didLoad = false
    @State private var isResolving = false

    private var current: CatSourceHit { detail ?? hit }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: current.title)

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
                            Text("来源：\(current.sourceName)")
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
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    if !current.episodes.isEmpty {
                        episodeGrid
                    } else if current.isCatVodJS && !didLoad {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 10)
                    } else {
                        Text("该资源暂无播放地址")
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 10)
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
        }
        .task {
            await loadDetailIfNeeded()
        }
    }

    private func loadDetailIfNeeded() async {
        await MainActor.run { absorbCover() }
        guard !didLoad else { return }
        didLoad = true
        guard current.isCatVodJS, current.episodes.isEmpty else { return }
        if let loaded = await CatSourceService.shared.loadDetail(hit: hit) {
            await MainActor.run {
                detail = loaded
                absorbCover()
            }
        }
    }

    private func absorbCover() {
        guard let id = matchedMediaID else { return }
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
            pushPlayer(url: rec.streamURL, title: title, index: index, ep: ep, startPosition: rec.position)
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
                    }
                }
            }
        } else {
            pushPlayer(url: ep.url, title: title, index: index, ep: ep, startPosition: 0)
        }
    }

    private func pushPlayer(url: String, title: String, index: Int?, ep: CatSourceEpisode, startPosition: Double) {
        let spec = RexPlayerSpec(
            url: url,
            title: title,
            mediaTitle: current.title,
            headers: [:],
            historyKey: historyKey,
            mediaID: matchedMediaID,
            coverURL: current.pic.isEmpty ? (matchedMediaID.flatMap { coverStore.url(for: $0) } ?? "") : current.pic,
            episodeName: ep.name,
            episodeIndex: index,
            sourceName: current.sourceName,
            startPosition: startPosition,
            isLive: false,
            hit: current,
            episodes: current.episodes
        )
        router.push(.playerSpec(spec))
    }

    private var episodeGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(current.episodes.count > 1 ? "选集" : "播放")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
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
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.62)))
                    }
                    .buttonStyle(RexPressStyle())
                }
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
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.stroke, lineWidth: 1))
    }
}

// MARK: - 猫源资源行（详情页）

struct CatSourceRow: View {
    let hit: CatSourceHit

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "cat")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(RexTheme.accent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.white.opacity(0.7)))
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
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.55)))
    }

    private var rowDetail: String {
        var parts: [String] = []
        if !hit.remarks.isEmpty { parts.append(hit.remarks) }
        if hit.episodeCount > 0 { parts.append("\(hit.episodeCount) 个播放地址") }
        return parts.isEmpty ? "点击查看播放地址" : parts.joined(separator: " · ")
    }
}
