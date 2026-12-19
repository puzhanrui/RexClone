import SwiftUI
import AVKit

// MARK: - 猫源资源详情

struct CatDetailView: View {
    let hit: CatSourceHit
    @EnvironmentObject private var router: RexRouter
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
        guard !didLoad else { return }
        didLoad = true
        guard current.isCatVodJS, current.episodes.isEmpty else { return }
        if let loaded = await CatSourceService.shared.loadDetail(hit: hit) {
            await MainActor.run { detail = loaded }
        }
    }

    private func play(_ ep: CatSourceEpisode) {
        let title = "\(current.title) \(ep.name)"
        if ep.url.hasPrefix("catvod|") {
            guard !isResolving else { return }
            isResolving = true
            Task {
                let url = await CatSourceService.shared.resolvePlay(hit: current, episode: ep)
                await MainActor.run {
                    isResolving = false
                    if let url = url {
                        router.push(.player(url: url, title: title))
                    }
                }
            }
        } else {
            router.push(.player(url: ep.url, title: title))
        }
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

// MARK: - 播放器

struct PlayerView: View {
    let urlString: String
    let title: String
    var headers: [String: String] = [:]
    @EnvironmentObject private var router: RexRouter
    @State private var player: AVPlayer?
    @State private var loadFailed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 28))
                        .foregroundColor(.white.opacity(0.7))
                    Text(loadFailed ? "无法播放该地址" : "正在加载…")
                        .font(.rex(14, .medium))
                        .foregroundColor(.white.opacity(0.85))
                }
            }

            VStack {
                HStack(spacing: 10) {
                    Button {
                        router.pop()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Color.black.opacity(0.45)))
                    }
                    .buttonStyle(.plain)
                    Text(title)
                        .font(.rex(15, .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 44)
                Spacer()
            }
        }
        .onAppear { setup() }
        .onDisappear { player?.pause() }
    }

    private func setup() {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            loadFailed = true
            RexLog.warn(.app, "播放地址无效: \(trimmed.prefix(80))")
            return
        }
        var options: [String: Any] = [:]
        if !headers.isEmpty {
            // 部分 CDN 校验 Referer / User-Agent，带上网盘与站点要求的请求头
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options.isEmpty ? nil : options)
        let item = AVPlayerItem(asset: asset)
        let p = AVPlayer(playerItem: item)
        player = p
        p.play()
        RexLog.info(.app, "开始播放 \(title) · \(url.host ?? "") \(headers.isEmpty ? "" : "带请求头")")
    }
}
