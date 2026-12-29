import SwiftUI
import UIKit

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
    @State private var toast: String?
    @State private var resuming = false
    @State private var showEnvSheet = false
    @State private var showManageSheet = false

    var body: some View {
        ZStack {
            MeStageBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    MeStageView(items: stageItems)

                    MePillBar(segment: $segment, expanded: $pillExpanded)
                        .padding(.top, -10)

                    content
                        .padding(.horizontal, 16)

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
            mediaSection(
                items: personalStore.favoriteItems,
                symbol: "heart",
                emptyTitle: "还没有收藏",
                emptyMessage: "在详情页点 ♡，喜欢的作品会收在这里"
            )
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
        for rec in watchingRecords.prefix(3) {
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
        if out.count < 3 {
            for item in personalStore.watchlistItems + personalStore.favoriteItems where out.count < 3 {
                guard seen.insert(item.id).inserted else { continue }
                let url = posterStore.url(for: item.id)
                    ?? coverStore.url(for: item.id)
                    ?? (item.posterURL.isEmpty ? nil : item.posterURL)
                out.append(MeStageItem(id: "fav-\(item.id)", url: url, artName: url == nil ? item.poster : nil, title: item.title))
            }
        }
        if out.count < 3 {
            for item in RexCatalog.all where out.count < 3 && !item.poster.isEmpty {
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
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text("在看")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("\(watchingRecords.count) 部")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.42))
                    Spacer()
                }
                .padding(.horizontal, 2)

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
                .frame(width: 104, height: 74)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                        .padding(6)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text(progressPercentText(rec))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.85), radius: 2)
                        .padding(6)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(rec.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(watchMetaLine(rec))
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.42))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(watchProgressLine(rec))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(Color(hex: 0xEDE4FF))
                                .frame(width: max(3, geo.size.width * CGFloat(min(1, max(0.02, rec.progress)))))
                        }
                    }
                    .frame(height: 3)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        VStack(spacing: 10) {
            HStack(spacing: 10) {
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

            HStack(spacing: 14) {
                footerLink("订阅") { router.push(.subscriptions) }
                footerLink("下载") { router.push(.downloads) }
                footerLink("统计") { router.push(.stats) }
                footerLink("设置") { router.push(.modulesSettings) }
            }
        }
    }

    private func footerLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.38))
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
                colors: [Color(hex: 0x2C1B3A), Color(hex: 0x261732), Color(hex: 0x1B1226)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(hex: 0x4C2E5E).opacity(0.95), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.1),
                startRadius: 12,
                endRadius: 380
            )
            RadialGradient(
                colors: [Color(hex: 0x7C487E).opacity(0.28), Color.clear],
                center: UnitPoint(x: 0.92, y: 0.03),
                startRadius: 10,
                endRadius: 300
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - 3D 悬浮海报舞台

struct MeStageItem: Identifiable {
    let id: String
    let url: String?
    let artName: String?
    let title: String
}

struct MeStageView: View {
    let items: [MeStageItem]
    @State private var floatUp = false

    var body: some View {
        ZStack {
            // 金色装饰斜线
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.clear, Color(hex: 0xE8C98A).opacity(0.7), Color(hex: 0xE8C98A).opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 1.4, height: 240)
                .rotationEffect(.degrees(17))
                .offset(x: -18, y: 8)
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFFE2A8).opacity(0.45), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 1.4, height: 210)
                .rotationEffect(.degrees(-21))
                .offset(x: 26, y: 14)

            if items.isEmpty {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .frame(width: 138, height: 200)
                    .overlay(
                        Image(systemName: "film")
                            .font(.system(size: 30, weight: .light))
                            .foregroundColor(.white.opacity(0.28))
                    )
            } else {
                ForEach(Array(items.prefix(3).enumerated()), id: \.element.id) { idx, item in
                    stageCard(item, index: idx)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 306)
        .clipped()
        .onAppear {
            withAnimation(.easeInOut(duration: 6.5).repeatForever(autoreverses: true)) {
                floatUp = true
            }
        }
    }

    @ViewBuilder
    private func stageCard(_ item: MeStageItem, index: Int) -> some View {
        let dy: CGFloat = floatUp ? (index == 1 ? -6 : 7) : (index == 1 ? 6 : -7)
        let baseY: CGFloat = index == 0 ? 16 : (index == 1 ? 34 : -4)
        let baseX: CGFloat = index == 0 ? -92 : (index == 1 ? -12 : 90)
        let angle: Double = index == 0 ? -16 : (index == 1 ? 8 : 15)
        let yaw: Double = index == 0 ? 20 : (index == 1 ? 8 : -18)

        ZStack {
            Color(hex: 0x241B33)
            if let url = item.url, !url.isEmpty {
                RexRemoteImage(urlString: url)
            } else if let art = item.artName, !art.isEmpty {
                RexArt(name: art, contentMode: .fill)
            } else {
                Image(systemName: "film")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(.white.opacity(0.25))
            }
        }
        .frame(width: 136, height: 202)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.13), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 16, x: 0, y: 14)
        .rotation3DEffect(.degrees(yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
        .rotationEffect(.degrees(angle))
        .scaleEffect(index == 1 ? 1.04 : 0.96)
        .offset(x: baseX, y: baseY + dy)
        .zIndex(index == 1 ? 5 : (index == 0 ? 3 : 2))
    }
}

// MARK: - 胶囊分段（默认折叠 / 长按展开全部 / 左右滑动切换）

struct MePillBar: View {
    @Binding var segment: MeSegment
    @Binding var expanded: Bool

    @State private var drag: CGFloat = 0

    private var currentIndex: Int {
        MeSegment.allCases.firstIndex(of: segment) ?? 0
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
        Group {
            if expanded {
                expandedBar
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else {
                collapsedBar
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: expanded)
    }

    private var pillBackground: some View {
        Capsule()
            .fill(Color(hex: 0x160F22).opacity(0.74))
            .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 6)
    }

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
                .font(.system(size: 13.5, weight: .semibold))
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

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                    expanded = true
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.48))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 13)
        .background(pillBackground)
        .contentShape(Capsule())
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    if abs(value.translation.width) > abs(value.translation.height) {
                        drag = value.translation.width
                    }
                }
                .onEnded { value in
                    if abs(value.translation.width) > abs(value.translation.height) {
                        handleDragEnd(value.translation.width)
                    } else {
                        withAnimation(.easeOut(duration: 0.15)) { drag = 0 }
                    }
                }
        )
        .onLongPressGesture(minimumDuration: 0.32) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                expanded = true
            }
        }
    }

    private var expandedBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(MeSegment.allCases) { item in
                    Button {
                        pick(item)
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(item == segment ? .white : .white.opacity(0.5))
                            .lineLimit(1)
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(
                                Capsule()
                                    .fill(item == segment ? Color.white.opacity(0.16) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .frame(width: 322)
        .background(pillBackground)
    }

    private func pick(_ item: MeSegment) {
        UISelectionFeedbackGenerator().selectionChanged()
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
        withAnimation(.easeInOut(duration: 0.18)) {
            segment = target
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

    private struct AgendaItem: Identifiable {
        let id: String
        let local: MediaItem?
        let trakt: RexTraktCalendarEntry?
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

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            todayCard

            let upcoming = groupedAgenda(fromOffset: 1, toOffset: 7)
            let past = groupedAgenda(fromOffset: -7, toOffset: -1)

            if upcoming.isEmpty && past.isEmpty && todayItems.isEmpty {
                emptyCard
            } else {
                if !upcoming.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        sectionTitle("下周播出")
                        ForEach(upcoming, id: \.key) { group in
                            dayHeader(group.date, tag: nil)
                            ForEach(group.items) { entry in
                                agendaCard(entry)
                            }
                        }
                    }
                }
                if !past.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        sectionTitle("过去一周")
                        ForEach(past, id: \.key) { group in
                            dayHeader(group.date, tag: "已播")
                            ForEach(group.items) { entry in
                                agendaCard(entry)
                            }
                        }
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("日历")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
            if trakt.isConnected {
                Text("Trakt 已连接")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(hex: 0x7CE0A8))
                    .padding(.horizontal, 7)
                    .frame(height: 20)
                    .background(Capsule().fill(Color(hex: 0x7CE0A8).opacity(0.12)))
            }
            Spacer()
            if trakt.isLoading {
                ProgressView().scaleEffect(0.7)
            } else {
                Button {
                    if trakt.isConnected {
                        Task { await trakt.refreshAll() }
                    } else {
                        router.push(.traktSettings)
                    }
                } label: {
                    Text(trakt.isConnected ? "同步" : "连接 Trakt")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0xC9B8FF))
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(Color(hex: 0x8B6CF5).opacity(0.16)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 2)
    }

    private var todayItems: [AgendaItem] {
        items(on: Date())
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            dayHeader(Date(), tag: "今天")
            if todayItems.isEmpty {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color(hex: 0x8B6CF5).opacity(0.14))
                        Image(systemName: "calendar")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: 0xC9B8FF))
                    }
                    .frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("今日无更新")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.86))
                        Text(trakt.isConnected ? "Trakt 与本地排播均已同步" : "连接 Trakt 后自动同步追剧排播")
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundColor(.white.opacity(0.42))
                    }
                    Spacer(minLength: 0)
                    if trakt.isConnected {
                        Text("已同步")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0x7CE0A8))
                            .padding(.horizontal, 7)
                            .frame(height: 20)
                            .background(Capsule().fill(Color(hex: 0x7CE0A8).opacity(0.1)))
                    }
                }
                .padding(9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                )
            } else {
                ForEach(todayItems) { entry in
                    agendaCard(entry)
                }
            }
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(.white.opacity(0.34))
            Text("暂无排播数据")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
            Text("连接 Trakt 或等待本地目录更新")
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14.5, weight: .bold))
            .foregroundColor(.white.opacity(0.86))
            .padding(.horizontal, 2)
    }

    private func dayHeader(_ date: Date, tag: String?) -> some View {
        HStack(spacing: 6) {
            Text("\(Self.monthDayFormatter.string(from: date)) \(Self.weekdayFormatter.string(from: date))")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.5))
            if let tag, !tag.isEmpty {
                Text(tag)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.46))
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private func agendaCard(_ entry: AgendaItem) -> some View {
        Button {
            open(entry)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Color(hex: 0x2A2138)
                    agendaArt(entry)
                }
                .frame(width: 56, height: 84)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title(of: entry))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(subMeta(entry))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                        if entry.trakt != nil {
                            Text("Trakt")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(Color(hex: 0xC9B8FF))
                                .padding(.horizontal, 5)
                                .frame(height: 16)
                                .background(Capsule().fill(Color(hex: 0x8B6CF5).opacity(0.2)))
                        }
                    }
                    Text(episodeLine(entry))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0xC9B8FF))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(timeLine(entry))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(RexPressStyle())
    }

    @ViewBuilder
    private func agendaArt(_ entry: AgendaItem) -> some View {
        if let local = entry.local {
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

    private func title(of entry: AgendaItem) -> String {
        if let local = entry.local { return local.title }
        return entry.trakt?.showTitle ?? ""
    }

    private func subMeta(_ entry: AgendaItem) -> String {
        if let local = entry.local {
            let line = local.genreLine
            if !line.isEmpty { return line }
            return local.isSeries ? "剧集" : "电影"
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
        if let local = entry.local {
            return local.isSeries ? "共 \(local.episodeCount) 集" : "正片"
        }
        return ""
    }

    private func timeLine(_ entry: AgendaItem) -> String {
        if let t = entry.trakt {
            return "\(Self.monthDayFormatter.string(from: t.airDate)) \(RexTraktTimeFormat.hm.string(from: t.airDate)) 播出"
        }
        return "\(Self.monthDayFormatter.string(from: Date())) 起可看"
    }

    private func open(_ entry: AgendaItem) {
        if let local = entry.local {
            router.push(.detail(local.id))
        }
    }

    // MARK: 数据融合

    private func items(on date: Date) -> [AgendaItem] {
        let key = Self.dayKeyFormatter.string(from: date)
        let locals = RexCatalog.all.filter { $0.dateLine == key }
        let trakts = trakt.entries(on: date)
        var out: [AgendaItem] = []
        var matched = Set<String>()
        for local in locals {
            if let hit = trakts.first(where: { RexTraktLocalMatch.item(for: $0.showTitle, tmdbID: $0.tmdbID)?.id == local.id }) {
                matched.insert(hit.id)
                out.append(AgendaItem(id: "l-\(local.id)", local: local, trakt: hit))
            } else {
                out.append(AgendaItem(id: "l-\(local.id)", local: local, trakt: nil))
            }
        }
        for t in trakts where !matched.contains(t.id) {
            out.append(AgendaItem(id: "t-\(t.id)", local: RexTraktLocalMatch.item(for: t.showTitle, tmdbID: t.tmdbID), trakt: t))
        }
        return out
    }

    private struct AgendaGroup {
        let key: String
        let date: Date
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
                groups.append(AgendaGroup(key: Self.dayKeyFormatter.string(from: date), date: date, items: list))
            }
        }
        // 过去一周按时间倒序更自然，下周播出保持正序
        return fromOffset < 0 ? Array(groups.reversed()) : groups
    }
}

// MARK: - 资源库分段

struct MeModulesSection: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var resourceStore = RexResourceStore.shared
    @ObservedObject private var subscriptionStore = RexSubscriptionStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RexLibraryModulesSection()

            VStack(spacing: 8) {
                entryRow(symbol: "square.grid.2x2", title: "管理资源库分组", subtitle: "猫源与模块的显示、排序") {
                    router.push(.libraryGroups)
                }
                entryRow(symbol: "plus.circle", title: "添加资源", subtitle: "网盘 / 猫源 / 媒体服务器") {
                    router.push(.addResource)
                }
            }
        }
    }

    private func entryRow(symbol: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.42))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.3))
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
