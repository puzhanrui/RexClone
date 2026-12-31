import SwiftUI
import UIKit
import QuartzCore

// MARK: - 我的（3D 舞台 + 胶囊分段）

enum MeSegment: String, CaseIterable, Identifiable {
    case watching = "在看"
    case calendar = "日历"
    case watchlist = "待看"
    case favorites = "收藏"
    case modules = "资源库"

    var id: String { rawValue }
}

struct MeView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var envStore = RexEnvironmentStore.shared
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @ObservedObject private var trakt = RexTraktService.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var posterStore = RexMediaPosterStore.shared

    @State private var segment: MeSegment = .watching
    @State private var pillExpanded = false
    @State private var segmentDirection: CGFloat = 1
    @State private var toast: String?
    @State private var resuming = false
    @State private var showEnvSheet = false
    @State private var showManageSheet = false

    var body: some View {
        ZStack {
            MeStageBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    MeStageView(items: stageItems, pause: pillExpanded)

                    // 胶囊位于屏幕约 45% 高度：舞台下方留白 + 胶囊 + 约 20pt 间距接列表
                    MePillBar(segment: $segment, expanded: $pillExpanded, direction: $segmentDirection)
                        .padding(.top, 12)

                    content
                        .padding(.horizontal, 16)
                        .id(segment)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: segmentDirection > 0 ? .trailing : .leading).combined(with: .opacity),
                                removal: .move(edge: segmentDirection > 0 ? .leading : .trailing).combined(with: .opacity)
                            )
                        )

                    footer
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                    Spacer(minLength: 120)
                }
                .padding(.top, -6)
            }

            if let toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 48)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            if trakt.isConnected {
                Task { await trakt.refreshAll() }
            }
        }
        .sheet(isPresented: $showEnvSheet) { RexEnvironmentSheet() }
        .sheet(isPresented: $showManageSheet) { RexMyManageSheet() }
    }

    @ViewBuilder
    private var content: some View {
        switch segment {
        case .watching:
            watchingSection
        case .calendar:
            MeCalendarSection()
        case .watchlist:
            mediaSection(
                items: personalStore.watchlistItems,
                symbol: "bookmark",
                emptyTitle: "待看是空的",
                emptyMessage: "在详情页点「待看」按钮，想看的会收在这里"
            )
        case .favorites:
            if personalStore.favoriteItems.isEmpty {
                favoritesEmpty
            } else {
                mediaSection(
                    items: personalStore.favoriteItems,
                    symbol: "heart",
                    emptyTitle: "还没有收藏",
                    emptyMessage: "在详情页点 ♡，喜欢的作品会收在这里"
                )
            }
        case .modules:
            MeModulesSection()
        }
    }

    // MARK: - 顶部舞台数据

    private var watchingRecords: [RexWatchRecord] {
        var seen = Set<String>()
        var out: [RexWatchRecord] = []
        for rec in historyStore.records.sorted(by: { $0.updatedAt > $1.updatedAt }) where !rec.isLive && !rec.isFinished {
            let key = rec.mediaID ?? RexTitleMatcher.normalize(rec.title)
            if seen.insert(key).inserted { out.append(rec) }
        }
        return out
    }

    private var stageItems: [MeStageItem] {
        var out: [MeStageItem] = []
        var seen = Set<String>()
        // 留一个舞台槽给「加入追剧日历」的影片，保证详情页添加后「我的」页立刻能看到
        for rec in watchingRecords.prefix(5) {
            let key = rec.mediaID ?? RexTitleMatcher.normalize(rec.title)
            guard seen.insert(key).inserted else { continue }
            var url: String?
            if let mid = rec.mediaID, let override = posterStore.url(for: mid) ?? coverStore.url(for: mid) {
                url = override
            } else if let direct = rec.displayCoverURL {
                url = direct
            }
            out.append(MeStageItem(
                id: "rec-\(rec.id)",
                url: url,
                artName: url == nil ? rec.displayArtName : nil,
                title: rec.title
            ))
        }
        if out.count < 6 {
            for saved in reminderStore.savedItems where out.count < 6 {
                let key = RexTitleMatcher.normalize(saved.title)
                guard seen.insert(key).inserted else { continue }
                out.append(MeStageItem(
                    id: "rem-\(saved.id)",
                    url: saved.poster.isEmpty ? nil : saved.poster,
                    artName: nil,
                    title: saved.title
                ))
            }
        }
        if out.count < 6 {
            for item in personalStore.watchlistItems + personalStore.favoriteItems where out.count < 6 {
                guard seen.insert(item.id).inserted else { continue }
                let url = posterStore.url(for: item.id)
                    ?? coverStore.url(for: item.id)
                    ?? (item.posterURL.isEmpty ? nil : item.posterURL)
                out.append(MeStageItem(id: "fav-\(item.id)", url: url, artName: url == nil ? item.poster : nil, title: item.title))
            }
        }
        if out.count < 6 {
            for item in RexCatalog.all where out.count < 6 && !item.poster.isEmpty {
                guard seen.insert(item.id).inserted else { continue }
                let url = posterStore.url(for: item.id) ?? coverStore.url(for: item.id)
                out.append(MeStageItem(id: "cat-\(item.id)", url: url, artName: url == nil ? item.poster : nil, title: item.title))
            }
        }
        return out
    }

    // MARK: - 在看

    @ViewBuilder
    private var watchingSection: some View {
        if watchingRecords.isEmpty {
            emptyCard(
                symbol: "play.circle",
                title: "还没有在看的作品",
                message: "去发现页挑一部开始看，这里会记住你的进度"
            )
        } else {
            VStack(spacing: 9) {
                ForEach(watchingRecords) { rec in
                    watchRow(rec)
                }
            }
        }
    }

    private func watchRow(_ rec: RexWatchRecord) -> some View {
        Button {
            resume(rec)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Color(hex: 0x2A2138)
                    recordArt(rec)
                }
                .frame(width: 104, height: 72)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                        .padding(5)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text(progressPercentText(rec))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.85), radius: 2)
                        .padding(5)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(rec.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(watchMetaLine(rec))
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.46))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(watchProgressLine(rec))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(Color(hex: 0xEDE4FF))
                                .frame(width: max(2, geo.size.width * CGFloat(min(1, max(0.02, rec.progress)))))
                        }
                    }
                    .frame(height: 2.5)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.065))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(RexPressStyle())
    }

    @ViewBuilder
    private func recordArt(_ rec: RexWatchRecord) -> some View {
        if let mid = rec.mediaID, let override = posterStore.url(for: mid) ?? coverStore.url(for: mid) {
            RexRemoteImage(urlString: override)
        } else if let art = rec.displayArtName {
            RexArt(name: art, contentMode: .fill)
        } else {
            RexRemoteImage(urlString: rec.displayCoverURL)
        }
    }

    private func progressPercentText(_ rec: RexWatchRecord) -> String {
        let pct = Int((min(1, max(0, rec.progress)) * 100).rounded())
        return pct <= 0 ? "0%" : "\(pct)%"
    }

    private func watchMetaLine(_ rec: RexWatchRecord) -> String {
        let src = rec.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(meAgoText(rec.updatedAt)) · \(src.isEmpty ? "播放记录" : src)"
    }

    private func watchProgressLine(_ rec: RexWatchRecord) -> String {
        let badge = rec.episodeBadge
        if badge.isEmpty { return rec.progressText }
        return "\(badge) · \(rec.progressText)"
    }

    private func meAgoText(_ date: Date) -> String {
        let seconds = max(0, Date().timeIntervalSince(date))
        if seconds < 3600 { return "刚刚" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) 小时前" }
        if seconds < 86400 * 30 { return "\(Int(seconds / 86400)) 天前" }
        if seconds < 86400 * 365 { return "\(Int(seconds / (86400 * 30))) 个月前" }
        return "\(Int(seconds / (86400 * 365))) 年前"
    }

    // MARK: - 待看 / 收藏

    @ViewBuilder
    private func mediaSection(items: [MediaItem], symbol: String, emptyTitle: String, emptyMessage: String) -> some View {
        if items.isEmpty {
            emptyCard(symbol: symbol, title: emptyTitle, message: emptyMessage)
        } else {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text(segment.rawValue)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("\(items.count) 部")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.42))
                    Spacer()
                }
                .padding(.horizontal, 2)

                ForEach(items) { item in
                    mediaCard(item)
                }
            }
        }
    }

    private func mediaCard(_ item: MediaItem) -> some View {
        Button {
            router.push(.detail(item.id))
        } label: {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    Color(hex: 0x2A2138)
                    RexMediaCover(item: item)
                }
                .frame(width: 86, height: 128)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(mediaMetaLine(item))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.52))
                        .lineLimit(1)
                    if !item.overview.isEmpty {
                        Text(item.overview)
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundColor(.white.opacity(0.58))
                            .lineLimit(3)
                            .lineSpacing(2)
                    }
                    Spacer(minLength: 2)
                    if !item.ratings.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(item.ratings.prefix(3)) { rating in
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(ratingTint(rating.source))
                                        .frame(width: 6, height: 6)
                                    Text(rating.value)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.72))
                                }
                                .padding(.horizontal, 6)
                                .frame(height: 20)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                    Image(systemName: segment == .watchlist ? "bookmark" : "heart")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.62))
                }
                .frame(width: 24, height: 24)
                .padding(9)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(RexPressStyle())
    }

    private func mediaMetaLine(_ item: MediaItem) -> String {
        var parts: [String] = []
        if item.year > 0 { parts.append("\(item.year)") }
        if !item.region.isEmpty { parts.append(item.region) }
        parts.append(item.isSeries ? "剧集" : "电影")
        if !item.genreLine.isEmpty { parts.append(item.genreLine) }
        return parts.joined(separator: " · ")
    }

    private func ratingTint(_ source: String) -> Color {
        let s = source.lowercased()
        if s.contains("imdb") { return Color(hex: 0xE6B84C) }
        if s.contains("tmdb") || s.contains("the movie") { return Color(hex: 0x5BD1A8) }
        if s.contains("豆瓣") || s.contains("douban") { return Color(hex: 0x4E9BE8) }
        if s.contains("烂番茄") || s.contains("popcorn") { return Color(hex: 0xE8664E) }
        return Color(hex: 0x9B8CF0)
    }

    // MARK: - 空态 / 底部入口

    /// 收藏空态与参考视频一致：居中大空心爱心 + 一行提示，不套卡片底
    private var favoritesEmpty: some View {
        VStack(spacing: 14) {
            Image(systemName: "heart")
                .font(.system(size: 56, weight: .thin))
                .foregroundColor(.white.opacity(0.22))
            Text("长按节目卡片，添加到收藏")
                .font(.system(size: 12, weight: .regular))
                .foregroundColor(.white.opacity(0.42))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private func emptyCard(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundColor(.white.opacity(0.34))
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.82))
            Text(message)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(.white.opacity(0.45))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                showEnvSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.7))
                    Text(envStore.active.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.82))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.4))
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(.plain)

            footerLink("下载") { router.push(.downloads) }
            footerLink("统计") { router.push(.stats) }

            Spacer(minLength: 0)

            Button {
                showManageSheet = true
            } label: {
                Text("模块管理")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.62))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
        }
    }

    private func footerLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.38))
                .padding(.horizontal, 3)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 续播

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
                    router.push(.history)
                }
            }
        }
    }
}

// MARK: - 背景

struct MeStageBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x34213B), Color(hex: 0x2B1B33), Color(hex: 0x1E142B)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(hex: 0x5A355A).opacity(0.75), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.12),
                startRadius: 10,
                endRadius: 360
            )
            RadialGradient(
                colors: [Color(hex: 0x8A4F68).opacity(0.22), Color.clear],
                center: UnitPoint(x: 0.88, y: 0.04),
                startRadius: 8,
                endRadius: 280
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - 3D 旋转海报舞台

struct MeStageItem: Identifiable {
    let id: String
    let url: String?
    let artName: String?
    let title: String
}

/// 舞台转动驱动：开场（或轻点舞台）先播放一次「烟花炸开 → 悬停 → 聚拢」，聚拢后回到现在这样绕 Y 轴慢速旋转；
/// 手指左右拖动时圆环跟手旋转、整组海报跟手位移，松手位移弹性回位并带惯性衰减，随后回到慢速自动旋转；
/// 切走 tab、被详情页覆盖、展开胶囊时完全停帧，不占用主线程与 GPU。
@MainActor
final class MeStageMotion: NSObject, ObservableObject {
    @Published private(set) var angle: Double = 0
    /// 拖动时整组海报跟手横向位移，松手弹性回位
    @Published private(set) var shiftX: CGFloat = 0
    /// 0 = 聚拢成 3D 圆环，1 = 烟花完全炸开
    @Published private(set) var burst: Double = 0
    /// 起爆 / 聚拢瞬间的中心闪光强度（0~1）
    @Published private(set) var burstFlash: Double = 0
    /// 烟花进度 0~1，用于驱动火花轨迹
    @Published private(set) var burstProgress: Double = 0
    /// 每次重放更新的种子，保证粒子方向确定且可复现
    @Published private(set) var burstSeed: Int = 0
    /// 起爆时的圆环角度，炸开后用手拖动时整个炸开阵型跟着一起转
    @Published private(set) var burstAnchorAngle: Double = 0
    var isDragging: Bool { dragging }
    var isBursting: Bool { burstElapsed >= 0 }

    private var link: CADisplayLink?
    private var lastStamp: CFTimeInterval = 0
    private var velocity: Double = 0
    private var dragging = false
    private var active = false
    private var lastSlot = 0
    private var burstElapsed: TimeInterval = -1
    private var burstSettled = false
    private let slotFeedback = UISelectionFeedbackGenerator()
    private var feedbackPrepared = false

    private let autoSpeed: Double = 16
    private let maxDragSpeed: Double = 360
    /// 起爆 0.48s → 炸开悬停 1.50s → 聚拢 0.80s → 余辉 0.22s
    private let tBurstEnd: TimeInterval = 0.48
    private let tHoldEnd: TimeInterval = 1.98
    private let tGatherEnd: TimeInterval = 2.78
    private let burstDuration: TimeInterval = 3.00

    deinit {
        link?.invalidate()
    }

    /// 拖动/惯性/烟花用 60fps 保持跟手，慢速自动转回落到 24fps 省电
    private func setFrameRate(_ fps: Int) {
        guard let link, link.preferredFramesPerSecond != fps else { return }
        link.preferredFramesPerSecond = fps
    }

    func setActive(_ value: Bool) {
        guard active != value else { return }
        active = value
        if active {
            let displayLink = CADisplayLink(target: self, selector: #selector(tick(_:)))
            displayLink.preferredFramesPerSecond = 24
            displayLink.add(to: .main, forMode: .common)
            link = displayLink
            lastStamp = 0
            slotFeedback.prepare()
            feedbackPrepared = true
        } else {
            link?.invalidate()
            link = nil
            lastStamp = 0
            velocity = 0
            dragging = false
            shiftX = 0
            burstElapsed = -1
            burstSettled = false
            burst = 0
            burstFlash = 0
            burstProgress = 0
            feedbackPrepared = false
        }
    }

    /// 触发一次烟花炸开；结束后自动聚拢回当前 3D 圆环继续旋转
    func triggerBurst() {
        guard active else { return }
        setFrameRate(60)
        burstSeed += 1
        burstAnchorAngle = angle
        burstElapsed = 0
        burstSettled = false
        burst = 0
        burstFlash = 0.35
        burstProgress = 0
        dragging = false
        velocity = 0
        shiftX = 0
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func beginDrag() {
        // 烟花炸开后同样允许按住旋转：炸开阵型会跟着角度一起转，松手后继续聚拢
        setFrameRate(60)
        dragging = true
        velocity = 0
        lastSlot = Int((angle / 60).rounded())
        if !feedbackPrepared {
            slotFeedback.prepare()
            feedbackPrepared = true
        }
    }

    /// 手指每横移 1pt 对应转动的度数；同时整组海报轻微跟手位移，每转过一个槽位给一次轻震
    func drag(by points: CGFloat) {
        guard dragging else { return }
        angle += Double(points) * 0.45
        shiftX = min(max(shiftX + points * 0.12, -24), 24)
        let slot = Int((angle / 60).rounded())
        if slot != lastSlot {
            lastSlot = slot
            slotFeedback.selectionChanged()
        }
    }

    func endDrag(predictedPoints: CGFloat) {
        guard dragging else { return }
        dragging = false
        setFrameRate(60)
        // 限制预测惯性，避免松手甩得太猛带来回摆感
        let v = Double(predictedPoints) * 0.45 * 1.8
        velocity = min(max(v, -maxDragSpeed), maxDragSpeed)
        // 无过冲回位，避免整组海报左右晃
        withAnimation(.easeOut(duration: 0.22)) {
            shiftX = 0
        }
    }

    @MainActor @objc private func tick(_ displayLink: CADisplayLink) {
        let now = displayLink.timestamp
        guard lastStamp > 0 else {
            lastStamp = now
            return
        }
        let dt = min(0.05, now - lastStamp)
        lastStamp = now
        guard !dragging else { return }

        if burstElapsed >= 0 {
            burstElapsed += dt
            let t = burstElapsed
            // 火花时钟与阶段对齐：起爆段跑完放射火花，悬停段安静停留，聚拢段跑收束火花
            if t <= tBurstEnd {
                burstProgress = 0.36 * (t / tBurstEnd)
            } else if t <= tHoldEnd {
                burstProgress = 0.36
            } else if t <= tGatherEnd {
                burstProgress = 0.36 + 0.64 * ((t - tHoldEnd) / (tGatherEnd - tHoldEnd))
            } else {
                burstProgress = 1
            }
            if t <= tBurstEnd {
                // 起爆：海报从圆环向外爆散，中心闪光快速亮起再淡去
                let p = min(1, t / tBurstEnd)
                burst = 1 - pow(1 - p, 3)
                burstFlash = p < 0.18 ? (0.25 + p / 0.18 * 0.75) : max(0, 1 - (p - 0.18) / 0.55)
            } else if t <= tHoldEnd {
                // 炸开悬停：六张海报保持在炸开阵型，留足时间看清与手滑旋转
                burst = 1
                burstFlash = 0
            } else if t <= tGatherEnd {
                // 聚拢：平滑回吸到 3D 圆环，收拢瞬间再亮一次
                let p = min(1, (t - tHoldEnd) / (tGatherEnd - tHoldEnd))
                burst = 1 - (p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2)
                burstFlash = p > 0.84 ? (p - 0.84) / 0.16 * 0.85 : 0
            } else if t <= burstDuration {
                // 聚拢到位：轻震一次，余辉平滑淡出
                if !burstSettled {
                    burstSettled = true
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                burst = 0
                burstFlash = 0.85 * (1 - (t - tGatherEnd) / (burstDuration - tGatherEnd))
            } else {
                burst = 0
                burstFlash = 0
                burstProgress = 1
                burstElapsed = -1
                velocity = 0
            }
            // 炸开后手滑的惯性同样生效，聚拢回圆环时无缝衔接
            if abs(velocity) > 1 {
                angle += velocity * dt
                velocity *= pow(0.06, dt)
            } else {
                velocity = 0
                angle += (t <= tHoldEnd ? 8 : autoSpeed) * dt
            }
            return
        }

        if abs(velocity) > 1 {
            angle += velocity * dt
            velocity *= pow(0.06, dt)
            setFrameRate(60)
        } else {
            velocity = 0
            angle += autoSpeed * dt
            setFrameRate(24)
        }
    }
}

/// 参考视频的顶部舞台：开场像烟花一样把海报炸开，再聚拢为同一个 3D 圆环，绕垂直 Y 轴旋转
///（近大远小、侧向透视压缩、深度遮挡，并支持手指左右滑动）；炸开后再次按住也能整组跟手旋转，轻点舞台可重放烟花。
/// 性能：仅显示时 24fps、拖动跟手、后台/被 push 页覆盖/展开胶囊时暂停；
/// 海报提前解码成 UIImage，每帧只做几何变换，不使用实时 blur 阴影。
struct MeStageView: View {
    let items: [MeStageItem]
    var pause: Bool = false

    @Environment(\.rexTabActive) private var tabActive
    @EnvironmentObject private var router: RexRouter
    @StateObject private var motion = MeStageMotion()
    @State private var images: [String: UIImage] = [:]
    @State private var lastDragX: CGFloat = 0

    private static var introPlayed = false

    private let slotCount = 6

    private var animating: Bool {
        tabActive && router.route == nil && !pause
    }

    private var imageKey: String {
        items.map { "\($0.url ?? "")|\($0.artName ?? "")" }.joined(separator: "#")
    }

    var body: some View {
        ZStack {
            stageContent(angle: motion.angle, ring: ringItems)
            if motion.isBursting {
                MeFireworkSparks(
                    progress: motion.burstProgress,
                    seed: motion.burstSeed,
                    spin: motion.angle - motion.burstAnchorAngle
                )
            }
        }
        .offset(x: motion.shiftX)
        .frame(maxWidth: .infinity)
        .frame(height: 340)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !motion.isDragging {
                        // 横向起手才接管圆环，竖向手势留给外层 ScrollView 滚动
                        guard abs(dx) > abs(dy) + 4, abs(dx) > 6 else { return }
                        motion.beginDrag()
                        lastDragX = dx
                        return
                    }
                    motion.drag(by: dx - lastDragX)
                    lastDragX = dx
                }
                .onEnded { value in
                    guard motion.isDragging else { return }
                    let predicted = value.predictedEndLocation.x - value.location.x
                    motion.endDrag(predictedPoints: predicted)
                    lastDragX = 0
                }
        )
        .onTapGesture {
            motion.triggerBurst()
        }
        .onAppear {
            motion.setActive(animating)
            playIntroIfNeeded()
        }
        .onChange(of: animating) { newValue in
            motion.setActive(newValue)
            if newValue { playIntroIfNeeded() }
        }
        .task(id: imageKey) {
            await preloadImages()
        }
    }

    private func playIntroIfNeeded() {
        guard !Self.introPlayed, animating else { return }
        Self.introPlayed = true
        motion.triggerBurst()
    }

    private func preloadImages() async {
        var loaded: [String: UIImage] = [:]
        var missing: [String] = []
        // 先同步命中内存缓存，首帧立刻有图；没命中的再逐个异步补齐
        for item in items {
            guard let raw = item.url?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { continue }
            if let cached = RexRemoteImageCache.shared.image(for: raw, maxPixel: 360) {
                loaded[raw] = composeCard(cached)
            } else {
                missing.append(raw)
            }
        }
        if !loaded.isEmpty { images = loaded }
        for raw in missing {
            if let img = await RexRemoteImageCache.shared.load(raw, maxPixel: 360) {
                loaded[raw] = composeCard(img)
                images = loaded
            }
        }
    }

    /// 把圆角、暗影、描边一次性画进位图，拖动时每帧只做 3D 变换，不再触发 clipShape 离屏合成
    private func composeCard(_ source: UIImage) -> UIImage {
        let cardSize = CGSize(width: 112, height: 168)
        let shadowOffset: CGFloat = 7
        let total = CGSize(width: cardSize.width, height: cardSize.height + shadowOffset)
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: total, format: format)
        let radius: CGFloat = 11
        return renderer.image { _ in
            let shadowRect = CGRect(x: 0, y: shadowOffset, width: cardSize.width, height: cardSize.height)
            UIColor.black.withAlphaComponent(0.34).setFill()
            UIBezierPath(roundedRect: shadowRect, cornerRadius: radius).fill()

            let cardRect = CGRect(origin: .zero, size: cardSize)
            UIBezierPath(roundedRect: cardRect, cornerRadius: radius).addClip()
            if source.size.width > 0, source.size.height > 0 {
                let scale = max(cardSize.width / source.size.width, cardSize.height / source.size.height)
                let drawSize = CGSize(width: source.size.width * scale, height: source.size.height * scale)
                let drawRect = CGRect(
                    x: (cardSize.width - drawSize.width) / 2,
                    y: (cardSize.height - drawSize.height) / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )
                source.draw(in: drawRect)
            } else {
                UIColor(red: 0x24 / 255, green: 0x1B / 255, blue: 0x33 / 255, alpha: 1).setFill()
                UIRectFill(cardRect)
            }
            UIColor.white.withAlphaComponent(0.14).setStroke()
            let border = UIBezierPath(
                roundedRect: cardRect.insetBy(dx: 0.4, dy: 0.4),
                cornerRadius: radius - 0.4
            )
            border.lineWidth = 0.8
            border.stroke()
        }
    }

    private var ringItems: [MeStageItem] {
        if items.isEmpty {
            return (0..<slotCount).map { i in
                MeStageItem(id: "placeholder-\(i)", url: nil, artName: nil, title: "")
            }
        }
        return (0..<slotCount).map { i in
            let base = items[i % items.count]
            // 同一张海报复用时给稳定唯一身份，避免 SwiftUI 视图身份冲突
            if i < items.count { return base }
            return MeStageItem(id: "\(base.id)-ring\(i)", url: base.url, artName: base.artName, title: base.title)
        }
    }

    @ViewBuilder
    private func stageContent(angle: Double, ring: [MeStageItem]) -> some View {
        let b = motion.burst
        let flash = motion.burstFlash
        return ZStack {
            // 静态暖光 + 起爆/聚拢瞬间的中心闪光
            RadialGradient(
                colors: [Color(hex: 0xFFC882).opacity(0.13 + flash * 0.5), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.42),
                startRadius: 4,
                endRadius: 150 + flash * 90
            )
            if flash > 0.01 {
                RadialGradient(
                    colors: [Color(hex: 0xFFF0C8).opacity(flash * 0.7), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.48),
                    startRadius: 2,
                    endRadius: 56 + flash * 44
                )
                .blendMode(.screen)
            }

            ForEach(Array(ring.enumerated()), id: \.element.id) { index, item in
                rotatingCard(item, index: index, angle: angle, burst: b)
            }
        }
    }

    private func rotatingCard(_ item: MeStageItem, index: Int, angle: Double, burst: Double) -> some View {
        let theta = angle + Double(index) * (360.0 / Double(slotCount))
        let rad = theta * .pi / 180
        let depth = cos(rad)                  // 1 = 离观察者最近，-1 = 最远
        let side = sin(rad)
        let ringX = side * 112
        let ringY = depth * 8 + 10
        let ringYaw = -side * 34              // 左右位置变化时卡片自身绕 Y 轴转向
        let ringScale = 0.76 + 0.28 * (depth + 1) / 2
        let frontness = (depth + 1) / 2
        // 转到背面时连续平滑淡出，消除阈值处透明度跳变造成的「晃一下」
        let backT = min(max((depth + 0.58) / 0.66, 0), 1)
        let backFade = backT * backT * (3 - 2 * backT)
        let ringOpacity = (0.62 + 0.38 * frontness) * backFade

        // 烟花炸开目标：六张参与旋转的海报左右对称放射弹开，带轻微上抛与翻滚；
        // 叠加起爆后的角度增量，炸开状态下再次按住也能整组跟手旋转
        let burstSpin = angle - motion.burstAnchorAngle
        let burstTheta = Double(index) * (360.0 / Double(slotCount)) + 30 + sin(Double(index) * 2.1) * 6 + burstSpin
        let bRad = burstTheta * .pi / 180
        let reach = CGFloat(112 + (index % 3) * 16)
        let arcLift = -26 * CGFloat(sin(burst * .pi))
        let burstX = cos(bRad) * reach
        let burstY = sin(bRad) * reach * 0.55 - 10 + arcLift
        let burstYaw = -sin(bRad) * 58 + (index % 2 == 0 ? 16 : -16)
        let burstRoll = (index % 2 == 0 ? 1 : -1) * (24 + Double(index) * 5)
        let burstScale = 0.66 + 0.12 * Double(index % 3) / 2

        let x = ringX + (burstX - ringX) * burst
        let y = ringY + (burstY - ringY) * burst
        let yaw = ringYaw + (burstYaw - ringYaw) * burst
        let roll = -17 + burstRoll * burst
        let scale = ringScale + (burstScale - ringScale) * burst
        // 炸开时不再继承圆环背面的淡出，六张海报全部可见，左右两侧都铺满
        let opacity = ringOpacity + (0.94 - ringOpacity) * burst
        // 连续深度排序，避免分档跳变时 ZStack 层级翻转闪烁
        let z = 2 + Double(depth)
        let url = item.url?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return MeStageCardView(image: images[url], artName: item.artName)
            .frame(width: 112, height: 168)
            .rotation3DEffect(.degrees(yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.42)
            .rotationEffect(.degrees(roll))
            .scaleEffect(scale)
            .offset(x: x, y: y)
            .opacity(opacity)
            .zIndex(z)
    }

}

/// 烟花火花：起爆时由中心向外放射，聚拢时由外向内收束；纯 Path 线段，24fps 下开销极低
private struct MeFireworkSparks: View {
    let progress: Double
    let seed: Int
    var spin: Double = 0

    private struct Spark: Identifiable {
        let id: Int
        let angle: Double
        let radius: CGFloat
        let delay: Double
        let span: Double
        let length: CGFloat
        let color: Color
        let inward: Bool
    }

    private var sparks: [Spark] {
        let palette = [
            Color(hex: 0xFFD98F),
            Color(hex: 0xFFB4C8),
            Color(hex: 0xC9B8FF),
            Color(hex: 0xFFF1D4)
        ]
        var out: [Spark] = []
        // 起爆火花：中心向外飞射
        for i in 0..<26 {
            let a = Double(i) * (360.0 / 26.0) + (Self.rand(seed, i, 1) - 0.5) * 16 + spin
            out.append(Spark(
                id: i,
                angle: a,
                radius: 96 + CGFloat(Self.rand(seed, i, 2)) * 84,
                delay: Self.rand(seed, i, 3) * 0.035,
                span: 0.21 + Self.rand(seed, i, 4) * 0.10,
                length: 11 + CGFloat(Self.rand(seed, i, 5)) * 15,
                color: palette[i % palette.count],
                inward: false
            ))
        }
        // 聚拢火花：随海报回吸向中心收束
        for i in 0..<14 {
            let a = Double(i) * (360.0 / 14.0) + (Self.rand(seed, i, 6) - 0.5) * 22 + 12 + spin
            out.append(Spark(
                id: 100 + i,
                angle: a,
                radius: 110 + CGFloat(Self.rand(seed, i, 7)) * 70,
                delay: 0.41 + Self.rand(seed, i, 8) * 0.08,
                span: 0.34 + Self.rand(seed, i, 9) * 0.09,
                length: 8 + CGFloat(Self.rand(seed, i, 10)) * 10,
                color: palette[(i + 1) % palette.count],
                inward: true
            ))
        }
        return out
    }

    var body: some View {
        ZStack {
            ForEach(sparks) { s in
                let p = (progress - s.delay) / s.span
                if p > 0, p < 1 {
                    sparkLayer(s, p: p)
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func sparkLayer(_ s: Spark, p: Double) -> some View {
        let rad = s.angle * .pi / 180
        let dx = CGFloat(cos(rad))
        let dy = CGFloat(sin(rad)) * 0.72
        let travel: CGFloat = s.inward
            ? s.radius * (1 - CGFloat(p))
            : s.radius * (1 - pow(1 - p, 2.4))
        let tail: CGFloat = s.length * (1 - CGFloat(p) * 0.65)
        let head = CGPoint(x: dx * travel, y: dy * travel - 4)
        let back = CGPoint(
            x: dx * (s.inward ? travel + tail : max(0, travel - tail)),
            y: dy * (s.inward ? travel + tail : max(0, travel - tail)) - 4
        )
        let alpha = (1 - p) * (p < 0.12 ? p / 0.12 : 1)
        ZStack {
            Path { path in
                path.move(to: back)
                path.addLine(to: head)
            }
            .stroke(s.color.opacity(alpha * 0.9), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            Circle()
                .fill(Color(hex: 0xFFF8E8).opacity(alpha))
                .frame(width: 3, height: 3)
                .offset(x: head.x, y: head.y)
        }
    }

    private static func rand(_ seed: Int, _ index: Int, _ salt: Int) -> Double {
        var x = UInt64(bitPattern: Int64(seed) * 131 + Int64(index) * 977 + Int64(salt) * 7919)
        x ^= x >> 33
        x = x &* 0xff51afd7ed558ccd
        x ^= x >> 33
        x = x &* 0xc4ceb9fe1a85ec53
        x ^= x >> 33
        return Double(x % 10000) / 10000.0
    }
}

/// 舞台中的单张海报卡：image 已预合成圆角/暗影/描边，拖动时每帧零离屏合成
private struct MeStageCardView: View {
    let image: UIImage?
    let artName: String?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 112, height: 175)
                    .offset(y: -3.5)
            } else if let art = artName, !art.isEmpty {
                RexArt(name: art, contentMode: .fill)
                    .frame(width: 112, height: 168)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else {
                Image(systemName: "film")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(.white.opacity(0.28))
                    .frame(width: 112, height: 168)
                    .background(Color(hex: 0x241B33))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
    }
}

// MARK: - 胶囊分段（默认折叠 / 长按展开全部 / 左右滑动切换）

struct MePillBar: View {
    @Binding var segment: MeSegment
    @Binding var expanded: Bool
    @Binding var direction: CGFloat

    @State private var drag: CGFloat = 0
    /// 长按-按住-滑动-松手 全程用一个手势跟踪，避免展开瞬间手势视图被替换而中断
    @State private var pressStart: Date?
    @State private var longPressHeld = false
    @State private var hoverIndex: Int?
    /// 长按开始时的分段索引：滑动位移始终相对它计算，避免预览切换后基准漂移
    @State private var baseIndex: Int = 0

    private var currentIndex: Int {
        MeSegment.allCases.firstIndex(of: segment) ?? 0
    }

    private var activeIndex: Int {
        hoverIndex ?? currentIndex
    }

    private var prevSegment: MeSegment? {
        let i = currentIndex - 1
        return MeSegment.allCases.indices.contains(i) ? MeSegment.allCases[i] : nil
    }

    private var nextSegment: MeSegment? {
        let i = currentIndex + 1
        return MeSegment.allCases.indices.contains(i) ? MeSegment.allCases[i] : nil
    }

    var body: some View {
        ZStack {
            if expanded {
                expandedBar
            } else {
                collapsedBar
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: expanded)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let now = Date()
                    if pressStart == nil {
                        pressStart = now
                        longPressHeld = false
                        hoverIndex = nil
                        baseIndex = currentIndex
                    }
                    let elapsed = now.timeIntervalSince(pressStart ?? now)
                    let dx = value.translation.width
                    let dy = value.translation.height

                    // 按住约 0.32s 且几乎没移动 → 弹出全部选项，手指不松继续接管后续滑动
                    if !longPressHeld, !expanded, elapsed >= 0.32, hypot(dx, dy) < 16 {
                        longPressHeld = true
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            drag = 0
                            expanded = true
                            hoverIndex = currentIndex
                        }
                        return
                    }

                    if longPressHeld {
                        // 按住不松左右滑：高亮项随手指移动，下方内容实时跟着切换，松手才最终确认
                        let step: CGFloat = 44
                        let offset = Int((dx / step).rounded())
                        let idx = min(max(baseIndex + offset, 0), MeSegment.allCases.count - 1)
                        if idx != hoverIndex {
                            hoverIndex = idx
                            UISelectionFeedbackGenerator().selectionChanged()
                            let target = MeSegment.allCases[idx]
                            if target != segment {
                                direction = idx >= baseIndex ? 1 : -1
                                // 滑动预览直接切换，不加侧滑过渡，避免快速滑过时堆积动画
                                segment = target
                            }
                        }
                    } else if !expanded, abs(dx) > abs(dy), abs(dx) > 4 {
                        drag = dx
                    }
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let held = longPressHeld
                    let targetIdx = hoverIndex ?? currentIndex
                    pressStart = nil
                    longPressHeld = false
                    hoverIndex = nil

                    if held {
                        // 松手：选中手指停下的选项，并缩回小胶囊
                        let target = MeSegment.allCases[targetIdx]
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            expanded = false
                            drag = 0
                        }
                        if target != segment {
                            UISelectionFeedbackGenerator().selectionChanged()
                            setDirection(to: target)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                segment = target
                            }
                        }
                    } else if abs(dx) > 26, abs(dx) > abs(dy) {
                        handleDragEnd(dx)
                    } else if abs(dx) < 10, abs(dy) < 10 {
                        // 轻点：切到下一页（循环）
                        withAnimation(.easeOut(duration: 0.15)) { drag = 0 }
                        tapNext()
                    } else {
                        withAnimation(.easeOut(duration: 0.15)) { drag = 0 }
                    }
                }
        )
    }

    private var pillBackground: some View {
        Capsule()
            .fill(Color(hex: 0x160F22).opacity(0.74))
            .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    /// 折叠态：只显示当前分段文字，没有右侧图标按钮
    private var collapsedBar: some View {
        HStack(spacing: 5) {
            if let prev = prevSegment {
                Text(prev.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.32))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: min(24, abs(drag) * 0.55), alignment: .trailing)
                    .clipped()
                    .opacity(drag > 4 ? 1 : 0)
            }

            Text(segment.rawValue)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize()

            if let next = nextSegment {
                Text(next.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.32))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: min(24, abs(drag) * 0.55), alignment: .leading)
                    .clipped()
                    .opacity(drag < -4 ? 1 : 0)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 14)
        .background(pillBackground)
    }

    /// 展开态：五个选项一行排开，高亮跟随按住的手指位置
    private var expandedBar: some View {
        HStack(spacing: 0) {
            ForEach(Array(MeSegment.allCases.enumerated()), id: \.element) { idx, item in
                Text(item.rawValue)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(idx == activeIndex ? .white : .white.opacity(0.48))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(
                        Capsule()
                            .fill(idx == activeIndex ? Color.white.opacity(0.14) : Color.clear)
                    )
            }
        }
        .padding(3)
        .background(pillBackground)
    }

    private func tapNext() {
        let all = MeSegment.allCases
        let next = all[(currentIndex + 1) % all.count]
        pick(next)
    }

    private func setDirection(to target: MeSegment) {
        let from = currentIndex
        let to = MeSegment.allCases.firstIndex(of: target) ?? from
        direction = to >= from ? 1 : -1
    }

    private func pick(_ item: MeSegment) {
        UISelectionFeedbackGenerator().selectionChanged()
        setDirection(to: item)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            drag = 0
            segment = item
            expanded = false
        }
    }

    private func handleDragEnd(_ tx: CGFloat) {
        let target = dragOffsetTarget(tx)
        withAnimation(.easeOut(duration: 0.18)) {
            drag = 0
        }
        guard let target, target != segment else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        setDirection(to: target)
        withAnimation(.easeInOut(duration: 0.22)) {
            segment = target
            expanded = false
        }
    }

    private func dragOffsetTarget(_ tx: CGFloat) -> MeSegment? {
        guard abs(tx) > 26 else { return nil }
        let dir = tx < 0 ? 1 : -1
        let next = currentIndex + dir
        guard MeSegment.allCases.indices.contains(next) else { return nil }
        return MeSegment.allCases[next]
    }
}

// MARK: - 日历分段（本地目录 + Trakt 融合）

struct MeCalendarSection: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var trakt = RexTraktService.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @State private var showOverview = false
    @State private var editingSchedule: RexCalendarSavedItem? = nil
    @State private var bindingItem: RexCalendarSavedItem? = nil

    private struct AgendaItem: Identifiable {
        let id: String
        let local: MediaItem?
        let trakt: RexTraktCalendarEntry?
        var saved: RexCalendarSavedItem? = nil
    }

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let monthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    private static let slashDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("追剧日历")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Button {
                    showOverview = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                        Text("总览")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(Color(hex: 0xE6DCFF))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(Color(hex: 0xC9B8FF).opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            if !reminderStore.savedItems.isEmpty {
                savedRemindersSection
            }

            todayRow

            let upcoming = groupedAgenda(fromOffset: 1, toOffset: 7)
            let past = groupedAgenda(fromOffset: -7, toOffset: -1)

            if upcoming.isEmpty && past.isEmpty && todayItems.isEmpty {
                emptyCard
            } else {
                if !upcoming.isEmpty {
                    sectionDivider("下周播出")
                    ForEach(upcoming, id: \.key) { group in
                        ForEach(group.items) { entry in
                            agendaCard(entry, date: group.date, tag: dayTag(group.offset), past: false)
                        }
                    }
                }
                if !past.isEmpty {
                    sectionDivider("过去一周")
                    ForEach(past, id: \.key) { group in
                        ForEach(group.items) { entry in
                            agendaCard(entry, date: group.date, tag: "已播", past: true)
                        }
                    }
                    Text("已完结，长按查看剧集详情")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(.white.opacity(0.34))
                        .padding(.horizontal, 4)
                }
            }
        }
        .sheet(isPresented: $showOverview) {
            MeCalendarOverviewSheet()
        }
        .sheet(item: $editingSchedule) { item in
            MeScheduleEditorSheet(item: item) { weekday, time in
                reminderStore.updateSchedule(id: item.id, weekday: weekday, time: time)
            }
        }
        .sheet(item: $bindingItem) { item in
            MeTraktSearchSheet(item: item) { show in
                reminderStore.bindTrakt(id: item.id, show: show)
            }
        }
        .onAppear {
            // 即使 Trakt 暂未连接，也用本地缓存的 Watchlist 原名与排播把任意影片对齐
            reminderStore.applyTraktSync(
                entries: trakt.entries,
                watching: trakt.watching,
                watchlist: trakt.watchlist,
                connected: trakt.isConnected
            )
            reminderStore.syncUnsyncedToTrakt()
        }
    }

    /// 全部已加入追剧日历的影片（本地目录 / 猫源 / 搜索统一记录），不依赖排播日期
    private var savedRemindersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("我加入的追剧")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.88))
                Text("\(reminderStore.savedItems.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(hex: 0xE6DCFF).opacity(0.85))
                Spacer()
            }
            ForEach(reminderStore.savedItems) { saved in
                HStack(spacing: 10) {
                    ZStack {
                        Color(hex: 0x2A2138)
                        if !saved.poster.isEmpty {
                            RexRemoteImage(urlString: saved.poster)
                        } else {
                            Image(systemName: "calendar")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(Color(hex: 0xE6DCFF).opacity(0.7))
                        }
                    }
                    .frame(width: 48, height: 72)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(saved.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(saved.scheduleLine + (trakt.isConnected && !saved.traktSynced ? " · 待同步 Trakt" : ""))
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer()
                    if trakt.isConnected {
                        Button {
                            bindingItem = saved
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.65))
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        editingSchedule = saved
                    } label: {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    Button {
                        reminderStore.remove(saved.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.45))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x241B33)))
            }
        }
    }

    private var todayItems: [AgendaItem] {
        items(on: Date())
    }

    /// 参考视频：左列「周二 / 12/29 / 今天」，右侧「今日无剧更新」，下方细分隔线
    private var todayRow: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                dateColumn(Date(), tag: "今天")
                if todayItems.isEmpty {
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("今日无剧更新")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                        if trakt.isConnected {
                            Button {
                                Task { await trakt.refreshAll() }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text("Trakt 已同步")
                                        .font(.system(size: 9.5, weight: .medium))
                                }
                                .foregroundColor(Color(hex: 0x7CE0A8).opacity(0.75))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                router.push(.traktSettings)
                            } label: {
                                Text("连接 Trakt 同步排播")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(Color(hex: 0xC9B8FF).opacity(0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                } else {
                    VStack(spacing: 8) {
                        ForEach(todayItems) { entry in
                            agendaCard(entry, date: Date(), tag: "今天", past: false)
                        }
                    }
                }
            }
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 1)
        }
        .padding(.horizontal, 2)
    }

    private func dateColumn(_ date: Date, tag: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Self.weekdayFormatter.string(from: date))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            Text(Self.slashDateFormatter.string(from: date))
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(.white.opacity(0.48))
            Text(tag)
                .font(.system(size: 10, weight: .regular))
                .foregroundColor(.white.opacity(0.4))
        }
        .frame(width: 46, alignment: .leading)
    }

    private func dayTag(_ offset: Int) -> String {
        if offset == 1 { return "明天" }
        if offset <= 7 { return "下周" }
        return "\(offset / 7)周后"
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(.white.opacity(0.34))
            Text("暂无排播数据")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
            Text("在影片详情页加入追剧日历，或连接 Trakt 同步")
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private func sectionDivider(_ text: String) -> some View {
        HStack(spacing: 10) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.45))
                .fixedSize()
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
        }
        .padding(.vertical, 2)
    }

    private func agendaCard(_ entry: AgendaItem, date: Date, tag: String, past: Bool) -> some View {
        let progress = historyProgress(entry)
        return Button {
            open(entry)
        } label: {
            HStack(alignment: .center, spacing: 9) {
                dateColumn(date, tag: tag)

                ZStack {
                    Color(hex: 0x2A2138)
                    agendaArt(entry)
                }
                .frame(width: 56, height: 84)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title(of: entry))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(subMeta(entry))
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1)
                    Text(episodeLine(entry))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Color(hex: 0xE6DCFF))
                        .lineLimit(1)
                    if progress > 0.001 {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule()
                                    .fill(Color.white.opacity(0.9))
                                    .frame(width: max(2, geo.size.width * CGFloat(min(1, progress))))
                            }
                        }
                        .frame(height: 2.5)
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 1)
                    HStack(spacing: 4) {
                        Spacer(minLength: 0)
                        if let air = entry.trakt?.airDate {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.55))
                            Text(RexTraktTimeFormat.hm.string(from: air))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(RexPressStyle())
        // maximumDistance 限制手指移动范围，避免无限距离长按吞掉外层 ScrollView 的纵向滚动
        .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 10) {
            if past || entry.local != nil || entry.saved != nil { open(entry) }
        }
    }

    @ViewBuilder
    private func agendaArt(_ entry: AgendaItem) -> some View {
        if let local = entry.local {
            RexMediaCover(item: local)
        } else if let saved = entry.saved, !saved.poster.isEmpty {
            RexRemoteImage(urlString: saved.poster)
        } else if let t = entry.trakt,
                  let local = RexTraktLocalMatch.item(for: t.showTitle, tmdbID: t.tmdbID) {
            RexMediaCover(item: local)
        } else {
            ZStack {
                Color(hex: 0x8B6CF5).opacity(0.14)
                Image(systemName: "tv")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: 0xC9B8FF))
            }
        }
    }

    private func historyProgress(_ entry: AgendaItem) -> Double {
        let target = entry.local ?? entry.trakt.flatMap({ RexTraktLocalMatch.item(for: $0.showTitle, tmdbID: $0.tmdbID) })
        guard let target else { return 0 }
        let matched = historyStore.records.first { rec in
            if let mid = rec.mediaID, mid == target.id { return true }
            return RexTitleMatcher.normalize(rec.title) == RexTitleMatcher.normalize(target.title)
        }
        return matched?.progress ?? 0
    }

    private func title(of entry: AgendaItem) -> String {
        if let local = entry.local { return local.title }
        if let saved = entry.saved { return saved.title }
        if let t = entry.trakt {
            return RexTraktLocalMatch.displayTitle(for: t.showTitle, tmdbID: t.tmdbID)
        }
        return ""
    }

    private func subMeta(_ entry: AgendaItem) -> String {
        if let local = entry.local {
            let line = local.genreLine
            if !line.isEmpty { return line }
            return local.isSeries ? "剧集" : "电影"
        }
        if let saved = entry.saved {
            return saved.year > 0 ? "剧集 · \(saved.year)" : "追剧日历"
        }
        if let year = entry.trakt?.showYear, year > 0 { return "剧集 · \(year)" }
        return "剧集"
    }

    private func episodeLine(_ entry: AgendaItem) -> String {
        if let t = entry.trakt {
            let epTitle = t.episodeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let placeholder = epTitle.isEmpty || epTitle.lowercased().hasPrefix("episode ")
            let local = entry.local ?? RexTraktLocalMatch.item(for: t.showTitle, tmdbID: t.tmdbID)
            if let local, t.season == 1, t.number > 0, local.isSeries {
                return placeholder ? "第 \(t.number) 集" : "第 \(t.number) 集 · \(epTitle)"
            }
            return placeholder ? String(format: "S%02dE%02d", t.season, t.number) : t.episodeLine
        }
        if let saved = entry.saved {
            return saved.nextEpisodeLine.isEmpty ? "已加入追剧日历" : saved.nextEpisodeLine
        }
        if let local = entry.local {
            return local.isSeries ? "共 \(local.episodeCount) 集" : "正片"
        }
        return ""
    }

    private func open(_ entry: AgendaItem) {
        if let local = entry.local {
            router.push(.detail(local.id))
        } else if let saved = entry.saved {
            router.push(.detailSeed(RexDetailSeed(
                id: saved.id,
                title: saved.title,
                year: saved.year > 0 ? "\(saved.year)" : "",
                posterURL: saved.poster
            )))
        } else if let t = entry.trakt {
            if let local = RexTraktLocalMatch.item(for: t.showTitle, tmdbID: t.tmdbID) {
                router.push(.detail(local.id))
            } else {
                router.push(.detailSeed(RexDetailSeed(
                    id: "trakt:\(RexTraktLocalMatch.normalize(t.showTitle))",
                    title: RexTraktLocalMatch.displayTitle(for: t.showTitle, tmdbID: t.tmdbID),
                    posterURL: reminderStore.savedItems.first {
                        $0.title == RexTraktLocalMatch.displayTitle(for: t.showTitle, tmdbID: t.tmdbID)
                    }?.poster ?? ""
                )))
            }
        }
    }

    // MARK: 数据融合

    private func items(on date: Date) -> [AgendaItem] {
        let key = Self.dayKeyFormatter.string(from: date)
        let weekday = Calendar.current.component(.weekday, from: date)
        let trakts = trakt.entries(on: date)
        var out: [AgendaItem] = []
        var seen = Set<String>()
        // 任意已加入影片：本地排播 / Trakt 排播 / 手动周更新都归到同一条记录，显示中文名与真实海报
        for saved in reminderStore.savedItems {
            let local = RexCatalog.all.first { $0.id == saved.id }
            let localAir = local?.dateLine == key
            let manualAir = saved.nextAirDate == key || saved.weekday == weekday
            let hit = trakts.first { e in
                (saved.tmdbID > 0 && e.tmdbID == saved.tmdbID) ||
                (!saved.traktTitle.isEmpty && RexTraktLocalMatch.isSameShow(e.showTitle, saved.traktTitle, tmdbL: e.tmdbID ?? 0, tmdbR: saved.tmdbID)) ||
                RexTraktLocalMatch.isSameShow(e.showTitle, saved.title, tmdbL: e.tmdbID ?? 0, tmdbR: saved.tmdbID)
            }
            guard localAir || manualAir || hit != nil, seen.insert(saved.id).inserted else { continue }
            out.append(AgendaItem(id: "s-\(saved.id)", local: local, trakt: hit, saved: saved))
        }
        return out
    }

    private struct AgendaGroup {
        let key: String
        let date: Date
        let offset: Int
        let items: [AgendaItem]
    }

    private func groupedAgenda(fromOffset: Int, toOffset: Int) -> [AgendaGroup] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var groups: [AgendaGroup] = []
        for offset in fromOffset...toOffset {
            guard let date = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let list = items(on: date)
            if !list.isEmpty {
                groups.append(AgendaGroup(key: Self.dayKeyFormatter.string(from: date), date: date, offset: offset, items: list))
            }
        }
        // 过去一周按时间倒序更自然，下周播出保持正序
        return fromOffset < 0 ? Array(groups.reversed()) : groups
    }
}

// MARK: - 追剧日历整月总览

/// 整月日历总览：有排播的日期标绿点，下方汇总所有加入追剧日历的剧
struct MeCalendarOverviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @ObservedObject private var trakt = RexTraktService.shared

    @State private var monthOffset = 0
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var editingSchedule: RexCalendarSavedItem? = nil
    @State private var bindingItem: RexCalendarSavedItem? = nil

    private struct MonthCell: Identifiable {
        let id: Int
        let date: Date
        let inMonth: Bool
    }

    private struct JoinedShow: Identifiable {
        let id: String
        let title: String
        let poster: String
        let subtitle: String
        let isLocal: Bool
    }

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MMMM yyyy"
        return f
    }()

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let weekdaySymbols = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    private var monthDate: Date {
        Calendar.current.date(byAdding: .month, value: monthOffset, to: Date()) ?? Date()
    }

    private var cells: [MonthCell] {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: monthDate)
        guard let first = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: first) else { return [] }
        let leading = (cal.component(.weekday, from: first) + 5) % 7
        let count = Int(ceil(Double(leading + range.count) / 7.0)) * 7
        let start = cal.date(byAdding: .day, value: -leading, to: first) ?? first
        return (0..<count).map { i in
            let date = cal.date(byAdding: .day, value: i, to: start) ?? start
            return MonthCell(id: i, date: date, inMonth: cal.isDate(date, equalTo: first, toGranularity: .month))
        }
    }

    /// 已加入追剧日历的全部影片，任意来源统一从 savedItems 读取，不再漏掉本地目录或外部影片
    private var joinedShows: [JoinedShow] {
        reminderStore.savedItems.map { saved in
            let local = RexCatalog.all.first { $0.id == saved.id }
            let unsynced = trakt.isConnected && !saved.traktSynced ? " · 待同步 Trakt" : ""
            return JoinedShow(
                id: saved.id,
                title: local?.title ?? saved.title,
                poster: saved.poster.isEmpty ? (local?.posterURL ?? "") : saved.poster,
                subtitle: saved.scheduleLine + unsynced,
                isLocal: local != nil
            )
        }
    }

    /// 绿点只对应「已加入追剧日历」的更新日与匹配到的 Trakt 排播
    private func hasUpdate(on date: Date) -> Bool {
        !reminderStore.scheduledIDs(on: date, traktEntries: trakt.entries).isEmpty
    }

    private var selectedDayShows: [JoinedShow] {
        let key = Self.dayKeyFormatter.string(from: selectedDay)
        let trakts = trakt.entries(on: selectedDay)
        let activeIDs = reminderStore.scheduledIDs(on: selectedDay, traktEntries: trakt.entries)
        return reminderStore.savedItems.compactMap { saved in
            let local = RexCatalog.all.first { $0.id == saved.id }
            guard activeIDs.contains(saved.id) || local?.dateLine == key else { return nil }
            let hit = trakts.first { e in
                (saved.tmdbID > 0 && e.tmdbID == saved.tmdbID) ||
                (!saved.traktTitle.isEmpty && RexTraktLocalMatch.isSameShow(e.showTitle, saved.traktTitle, tmdbL: e.tmdbID ?? 0, tmdbR: saved.tmdbID)) ||
                RexTraktLocalMatch.isSameShow(e.showTitle, saved.title, tmdbL: e.tmdbID ?? 0, tmdbR: saved.tmdbID)
            }
            return JoinedShow(
                id: saved.id,
                title: local?.title ?? saved.title,
                poster: saved.poster.isEmpty ? (local?.posterURL ?? "") : saved.poster,
                subtitle: hit?.episodeLine ?? saved.scheduleLine,
                isLocal: local != nil
            )
        }
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    monthCard
                    if !selectedDayShows.isEmpty {
                        dayDetailSection
                    }
                    joinedSection
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 18)
            .padding(.top, 16)
        }
        .sheet(item: $editingSchedule) { item in
            MeScheduleEditorSheet(item: item) { weekday, time in
                reminderStore.updateSchedule(id: item.id, weekday: weekday, time: time)
            }
        }
        .sheet(item: $bindingItem) { item in
            MeTraktSearchSheet(item: item) { show in
                reminderStore.bindTrakt(id: item.id, show: show)
            }
        }
        .onAppear {
            reminderStore.applyTraktSync(
                entries: trakt.entries,
                watching: trakt.watching,
                watchlist: trakt.watchlist,
                connected: trakt.isConnected
            )
            reminderStore.syncUnsyncedToTrakt()
        }
    }

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(Self.monthFormatter.string(from: monthDate))
                    .font(.system(size: 25, weight: .bold))
                    .foregroundColor(.white)
                Spacer(minLength: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { monthOffset -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                if monthOffset != 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { monthOffset = 0 }
                    } label: {
                        Text("本月")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(hex: 0xE6DCFF))
                            .padding(.horizontal, 8)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { monthOffset += 1 }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 36)

            HStack(spacing: 0) {
                ForEach(Self.weekdaySymbols, id: \.self) { w in
                    Text(w)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                }
            }

            let grid = cells
            ForEach(0..<(grid.count / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { col in
                        cellView(grid[row * 7 + col])
                    }
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x1C1726)))
    }

    private func cellView(_ cell: MonthCell) -> some View {
        let day = Calendar.current.component(.day, from: cell.date)
        let today = Calendar.current.isDateInToday(cell.date)
        let selected = Calendar.current.isDate(cell.date, inSameDayAs: selectedDay)
        let dot = hasUpdate(on: cell.date)
        return Button {
            selectedDay = cell.date
            if !cell.inMonth {
                let diff = Calendar.current.dateComponents([.month], from: monthDate, to: cell.date).month ?? 0
                withAnimation(.easeInOut(duration: 0.18)) { monthOffset += diff }
            }
        } label: {
            VStack(spacing: 2) {
                Text("\(day)")
                    .font(.system(size: 17, weight: today || selected ? .bold : .medium))
                    .foregroundColor(today ? Color(hex: 0xFF5A6E) : (cell.inMonth ? .white : .white.opacity(0.28)))
                    .frame(width: 38, height: 38)
                    .background(
                        Circle().fill(
                            selected ? Color(hex: 0x7A5CF0).opacity(0.42)
                            : (today ? Color.white.opacity(0.14) : Color.clear)
                        )
                    )
                    .overlay(
                        Circle().strokeBorder(
                            selected ? Color(hex: 0xC9B8FF).opacity(0.6) : Color.clear,
                            lineWidth: 1.2
                        )
                    )
                Circle()
                    .fill(dot ? Color(hex: 0x49D3B4) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
        }
        .buttonStyle(.plain)
    }

    private var dayDetailSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("当日播出")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.88))
                Text(Self.dayKeyFormatter.string(from: selectedDay))
                    .font(.system(size: 11, weight: .regular))
                    .foregroundColor(.white.opacity(0.45))
            }
            ForEach(selectedDayShows) { show in
                overviewRow(show, showRemove: false)
            }
        }
    }

    private var joinedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("已加入追剧日历")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text("\(joinedShows.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE6DCFF).opacity(0.85))
                Spacer()
                Button {
                    if trakt.isConnected {
                        Task { await trakt.refreshAll() }
                        reminderStore.syncUnsyncedToTrakt()
                    } else {
                        dismiss()
                        router.push(.traktSettings)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9, weight: .semibold))
                        Text(trakt.isConnected ? "同步 Trakt" : "连接 Trakt")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundColor(Color(hex: 0xC9B8FF).opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            Text("绿点 = 已加入剧的更新日与 Trakt 同步排播；点时钟可补每周更新时间")
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(.white.opacity(0.36))
            if joinedShows.isEmpty {
                Text("还没有加入追剧日历的剧，在影片详情页点日历图标即可加入")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.vertical, 12)
            } else {
                ForEach(joinedShows) { show in
                    overviewRow(show, showRemove: true)
                }
            }
        }
    }

    private func overviewRow(_ show: JoinedShow, showRemove: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                openShow(show)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Color(hex: 0x2A2138)
                        if !show.poster.isEmpty {
                            RexRemoteImage(urlString: show.poster)
                        } else {
                            Image(systemName: "calendar")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(Color(hex: 0xE6DCFF).opacity(0.7))
                        }
                    }
                    .frame(width: 48, height: 72)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(show.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(show.subtitle)
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundColor(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            if showRemove {
                if trakt.isConnected {
                    Button {
                        if let saved = reminderStore.savedItems.first(where: { $0.id == show.id }) {
                            bindingItem = saved
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.65))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    if let saved = reminderStore.savedItems.first(where: { $0.id == show.id }) {
                        editingSchedule = saved
                    }
                } label: {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            if showRemove {
                Button {
                    reminderStore.remove(show.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.45))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x241B33)))
    }

    private func openShow(_ show: JoinedShow) {
        if show.isLocal {
            router.push(.detail(show.id))
        } else {
            router.push(.detailSeed(RexDetailSeed(
                id: show.id,
                title: show.title,
                posterURL: show.poster
            )))
        }
        dismiss()
    }
}

// MARK: - 手动补充每周更新时间

/// Trakt 对部分国产动画没有排播数据时，可手动指定每周更新日与时间，日历会自动每周打点
struct MeScheduleEditorSheet: View {
    let item: RexCalendarSavedItem
    let onSave: (Int, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weekday: Int
    @State private var time: Date

    private static let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    init(item: RexCalendarSavedItem, onSave: @escaping (Int, String) -> Void) {
        self.item = item
        self.onSave = onSave
        let parts = item.updateTime.split(separator: ":").compactMap { Int($0) }
        var comps = DateComponents()
        comps.hour = parts.count >= 2 ? parts[0] : 12
        comps.minute = parts.count >= 2 ? parts[1] : 0
        let fallback = Calendar.current.date(from: comps) ?? Date()
        _weekday = State(initialValue: item.weekday)
        _time = State(initialValue: fallback)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("设置更新时间")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
            }

            Text(item.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))

            Text("Trakt 暂无这部剧的排播时间，可手动设置每周更新，日历会按周自动标出。")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(.white.opacity(0.45))

            HStack(spacing: 5) {
                ForEach(1...7, id: \.self) { w in
                    Button {
                        weekday = w
                    } label: {
                        Text(Self.weekdayNames[w % 7])
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(weekday == w ? .white : .white.opacity(0.55))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(weekday == w ? Color(hex: 0x7A5CF0) : Color.white.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            DatePicker("更新时间", selection: $time, displayedComponents: .hourAndMinute)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white)
                .colorScheme(.dark)
                .labelsHidden()

            HStack(spacing: 10) {
                if item.weekday > 0 {
                    Button {
                        onSave(0, "")
                        dismiss()
                    } label: {
                        Text("清除设置")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                            .frame(height: 38)
                            .padding(.horizontal, 14)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    let cal = Calendar.current
                    let text = String(format: "%02d:%02d", cal.component(.hour, from: time), cal.component(.minute, from: time))
                    onSave(weekday, text)
                    dismiss()
                } label: {
                    Text("保存")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(height: 38)
                        .padding(.horizontal, 22)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x7A5CF0)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(RexPageBackground())
    }
}

// MARK: - 手动搜索并绑定 Trakt 剧集

/// 对应参考视频里的「在 Trakt 里手动搜索」：自动匹配不到时自己挑一部 Trakt 剧集绑定并同步
struct MeTraktSearchSheet: View {
    let item: RexCalendarSavedItem
    let onSelect: (RexTraktWatchlistShow) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var trakt = RexTraktService.shared
    @State private var query: String
    @State private var results: [RexTraktWatchlistShow] = []
    @State private var searching = false

    init(item: RexCalendarSavedItem, onSelect: @escaping (RexTraktWatchlistShow) -> Void) {
        self.item = item
        self.onSelect = onSelect
        _query = State(initialValue: item.traktTitle.isEmpty ? item.title : item.traktTitle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("在 Trakt 里搜索")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))
                TextField("输入 Trakt 剧名", text: $query)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .onSubmit { Task { await search() } }
                Button {
                    Task { await search() }
                } label: {
                    Text("搜索")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x7A5CF0)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.07)))

            Text("为「\(item.title)」选择对应的 Trakt 剧集，选定后立即同步到 Watchlist 并回填排播")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(.white.opacity(0.45))

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    if searching {
                        Text("正在搜索 Trakt…")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(.vertical, 20)
                    } else if results.isEmpty {
                        Text("没有找到匹配的剧集，换个关键词试试")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(.vertical, 20)
                    } else {
                        ForEach(results) { show in
                            Button {
                                onSelect(show)
                                dismiss()
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(show.title)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(show.year.map { "剧集 · \($0)" } ?? "剧集")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(.white.opacity(0.45))
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.35))
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x241B33)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(RexPageBackground())
        .task { await search() }
    }

    @MainActor
    private func search() async {
        searching = true
        results = await trakt.searchShows(query: query)
        searching = false
    }
}

// MARK: - 资源库分段

struct MeModulesSection: View {
    var body: some View {
        RexLibraryModulesSection()
    }
}
