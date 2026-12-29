import SwiftUI
import UIKit

// MARK: - 共用小工具

private enum WatchHistoryFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case unfinished = "未看完"
    case finished = "已看完"
    var id: String { rawValue }
}

private enum FavoriteFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case movie = "电影"
    case series = "剧集"
    var id: String { rawValue }
}

private func rexRelativeTimeText(_ date: Date) -> String {
    let cal = Calendar.current
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    if cal.isDateInToday(date) { return "今天 \(f.string(from: date))" }
    if cal.isDateInYesterday(date) { return "昨天 \(f.string(from: date))" }
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: Date())).day ?? 0
    if days < 7 { return "\(max(days, 1)) 天前" }
    f.dateFormat = "M月d日"
    return f.string(from: date)
}

private func rexHistoryDayTitle(_ date: Date) -> String {
    let cal = Calendar.current
    if cal.isDateInToday(date) { return "今天" }
    if cal.isDateInYesterday(date) { return "昨天" }
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: Date())).day ?? 0
    if days < 7 { return "近 7 天" }
    return "更早"
}

private func rexParseDateLine(_ value: String) -> Date? {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f.date(from: value)
}

private struct RexTinyProgressBar: View {
    let progress: Double
    var tint: Color = RexTheme.accent
    var track: Color = RexTheme.track

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(tint)
                    .frame(width: max(geo.size.width * CGFloat(max(0, min(1, progress))), progress > 0 ? 4 : 0))
            }
        }
        .frame(height: 4)
    }
}

private struct RexRecordCover: View {
    let record: RexWatchRecord
    var width: CGFloat = 62
    var height: CGFloat = 88
    var radius: CGFloat = 10
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var posterStore = RexMediaPosterStore.shared

    var body: some View {
        ZStack {
            Color(hex: 0x2E2A45)
            if let override = record.mediaID.flatMap({ posterStore.url(for: $0) ?? coverStore.url(for: $0) }) {
                RexRemoteImage(urlString: override)
            } else if let art = record.displayArtName {
                RexArt(name: art, contentMode: .fill)
            } else if let url = record.displayCoverURL {
                RexRemoteImage(urlString: url)
            } else {
                Image(systemName: "film")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.4))
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct RexActionEmptyCard: View {
    let symbol: String
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text(title)
                .font(.rex(15.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text(message)
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            Button(action: action) {
                Text(actionTitle)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 38)
                    .background(Capsule().fill(RexTheme.accent))
            }
            .buttonStyle(RexPressStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.58))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(RexTheme.hairline(0.7), lineWidth: 1)
        )
    }
}

private func rexPill(_ text: String, tint: Color = RexTheme.textSecondary) -> some View {
    Text(text)
        .font(.rex(10, .semibold))
        .foregroundColor(tint)
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(Capsule().fill(tint.opacity(0.12)))
        .lineLimit(1)
}

// MARK: - 在看（观看记录）

struct HistoryView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @State private var filter: WatchHistoryFilter = .all
    @State private var isEditing = false
    @State private var resumingID: String?
    @State private var showClearAlert = false
    @State private var toast: String?

    private var allRecords: [RexWatchRecord] {
        historyStore.records.filter { !$0.isLive }
    }

    private var filteredRecords: [RexWatchRecord] {
        switch filter {
        case .all: return allRecords
        case .unfinished: return allRecords.filter { !$0.isFinished }
        case .finished: return allRecords.filter { $0.isFinished }
        }
    }

    private struct HistorySection: Identifiable {
        let id: String
        let title: String
        let records: [RexWatchRecord]
    }

    private var sections: [HistorySection] {
        var order: [String] = []
        var map: [String: [RexWatchRecord]] = [:]
        for rec in filteredRecords {
            let key = rexHistoryDayTitle(rec.updatedAt)
            if map[key] == nil {
                order.append(key)
                map[key] = []
            }
            map[key]?.append(rec)
        }
        return order.map { HistorySection(id: $0, title: $0, records: map[$0] ?? []) }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(
                        title: "在看",
                        trailing: allRecords.isEmpty ? nil : (isEditing ? "完成" : "编辑")
                    ) {
                        withAnimation { isEditing.toggle() }
                    }

                    if allRecords.isEmpty {
                        RexActionEmptyCard(
                            symbol: "clock.arrow.circlepath",
                            title: "暂无观看记录",
                            message: "播放影片后会自动记录观看进度，\n下次点「继续播放」就能接着上次看",
                            actionTitle: "去搜索影片"
                        ) {
                            router.push(.search)
                        }
                        .padding(.top, 24)
                    } else {
                        filterRow
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Text(section.title)
                                        .font(.rex(15, .bold))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Text("\(section.records.count)")
                                        .font(.rex(11.5, .semibold))
                                        .foregroundColor(RexTheme.textSecondary)
                                    Spacer()
                                }
                                .padding(.horizontal, 4)
                                ForEach(section.records) { rec in
                                    historyRow(rec)
                                }
                            }
                        }

                        Button {
                            showClearAlert = true
                        } label: {
                            Text("清空观看记录")
                                .font(.rex(13.5, .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 46)
                }
            }
        }
        .alert("清空观看记录？", isPresented: $showClearAlert) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                withAnimation { historyStore.clearAll() }
            }
        } message: {
            Text("清空后所有观看进度将无法恢复")
        }
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            ForEach(WatchHistoryFilter.allCases) { f in
                let count: Int = {
                    switch f {
                    case .all: return allRecords.count
                    case .unfinished: return allRecords.filter { !$0.isFinished }.count
                    case .finished: return allRecords.filter { $0.isFinished }.count
                    }
                }()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { filter = f }
                } label: {
                    HStack(spacing: 4) {
                        Text(f.rawValue)
                            .font(.rex(13, filter == f ? .bold : .medium))
                        Text("\(count)")
                            .font(.rex(11, .semibold))
                            .opacity(0.7)
                    }
                    .foregroundColor(filter == f ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .padding(.horizontal, 13)
                    .frame(height: 34)
                    .background(Capsule().fill(filter == f ? RexTheme.surface(0.9) : RexTheme.surface(0.4)))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func historyProgressLine(_ rec: RexWatchRecord) -> String {
        if rec.isFinished { return "已看完" }
        if rec.duration > 1 {
            return "看到 \(RexWatchRecord.formatTime(rec.position)) / \(RexWatchRecord.formatTime(rec.duration))"
        }
        return rec.progressText
    }

    private func historyRow(_ rec: RexWatchRecord) -> some View {
        HStack(spacing: 10) {
            Button {
                resume(rec)
            } label: {
                HStack(spacing: 12) {
                    RexRecordCover(record: rec, width: 64, height: 92)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(rec.title)
                            .font(.rex(15, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            if !rec.episodeBadge.isEmpty { rexPill(rec.episodeBadge, tint: RexTheme.accent) }
                            if !rec.sourceName.isEmpty { rexPill(rec.sourceName) }
                            Text(rexRelativeTimeText(rec.updatedAt))
                                .font(.rex(11, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                                .lineLimit(1)
                        }
                        RexTinyProgressBar(progress: rec.isFinished ? 1 : rec.progress)
                            .frame(height: 4)
                        HStack(spacing: 4) {
                            Image(systemName: rec.isFinished ? "checkmark.circle.fill" : "play.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(RexTheme.accent)
                            Text(historyProgressLine(rec))
                                .font(.rex(11.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .lineLimit(1)
                            if resumingID == rec.id {
                                ProgressView().scaleEffect(0.55)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    if !isEditing {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isEditing)

            if isEditing {
                Button {
                    withAnimation { historyStore.remove(rec.id) }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Color(hex: 0xE8687A))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.62)))
    }

    private func resume(_ rec: RexWatchRecord) {
        guard resumingID == nil else { return }
        resumingID = rec.id
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec)
            await MainActor.run {
                resumingID = nil
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    showToast("续播地址已失效，请重新选择资源播放")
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
}

// MARK: - 待看

struct WatchlistView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @State private var isEditing = false
    @State private var resumingID: String?

    private var items: [MediaItem] { store.watchlistItems }
    private var cardWidth: CGFloat {
        max(120, (UIScreen.main.bounds.width - 36 - 12) / 2)
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(
                        title: "待看",
                        trailing: items.isEmpty ? nil : (isEditing ? "完成" : "编辑")
                    ) {
                        withAnimation { isEditing.toggle() }
                    }

                    if items.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "rectangle.stack")
                                .font(.system(size: 28, weight: .medium))
                                .foregroundColor(RexTheme.textSecondary)
                            Text("长按节目卡片，添加到待看列表")
                                .font(.rex(12.5, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 180)
                    } else {
                        Text("共 \(items.count) 部 · 已看 \(items.filter { historyStore.record(forMediaID: $0.id) != nil }.count) 部")
                            .font(.rex(12, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.horizontal, 4)

                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                            spacing: 16
                        ) {
                            ForEach(items) { item in
                                watchlistCard(item)
                            }
                        }
                    }

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private func watchlistCard(_ item: MediaItem) -> some View {
        let rec = historyStore.latest(mediaID: item.id, title: item.title)
        return VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topTrailing) {
                Button {
                    router.push(.detail(item.id))
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        Color(hex: 0x2E2A45)
                        if let coverURL = coverStore.url(for: item.id) ?? rec?.displayCoverURL {
                            RexRemoteImage(urlString: coverURL)
                                .frame(width: cardWidth, height: cardWidth * 1.42)
                                .clipped()
                        } else {
                            RexArt(name: item.poster, contentMode: .fill)
                                .frame(width: cardWidth, height: cardWidth * 1.42)
                                .clipped()
                        }
                        if let rec = rec {
                            LinearGradient(colors: [.clear, Color.black.opacity(0.72)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rec.isFinished ? "已看完" : rec.progressText)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                RexTinyProgressBar(progress: rec.isFinished ? 1 : rec.progress, tint: .white, track: Color.white.opacity(0.3))
                                    .frame(height: 3)
                            }
                            .padding(8)
                        }
                    }
                    .frame(width: cardWidth, height: cardWidth * 1.42)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(RexPressStyle())
                .disabled(isEditing)

                if isEditing {
                    Button {
                        withAnimation { store.removeWatchlist(item.id) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(Color(hex: 0xE8687A))
                            .background(Circle().fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                }
            }

            Text(item.title)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
            Text("\(item.year) · \(item.genreLine)")
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)

            if let rec = rec, !isEditing {
                Button {
                    resume(rec)
                } label: {
                    HStack(spacing: 4) {
                        if resumingID == item.id {
                            ProgressView().scaleEffect(0.55)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9, weight: .bold))
                        }
                        Text(rec.episodeBadge.isEmpty ? "继续播放" : "继续播放 · \(rec.episodeBadge)")
                            .lineLimit(1)
                    }
                    .font(.rex(11.5, .semibold))
                    .foregroundColor(RexTheme.accent)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func resume(_ rec: RexWatchRecord) {
        guard resumingID == nil else { return }
        resumingID = rec.mediaID ?? rec.id
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec)
            await MainActor.run {
                resumingID = nil
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    if let id = rec.mediaID { router.push(.detail(id)) }
                }
            }
        }
    }
}

// MARK: - 收藏

struct FavoritesView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @State private var isEditing = false
    @State private var filter: FavoriteFilter = .all

    private var allItems: [MediaItem] { store.favoriteItems }
    private var items: [MediaItem] {
        switch filter {
        case .all: return allItems
        case .movie: return allItems.filter { !$0.isSeries }
        case .series: return allItems.filter { $0.isSeries }
        }
    }
    private var cardWidth: CGFloat {
        max(120, (UIScreen.main.bounds.width - 36 - 12) / 2)
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(
                        title: "收藏",
                        trailing: allItems.isEmpty ? nil : (isEditing ? "完成" : "编辑")
                    ) {
                        withAnimation { isEditing.toggle() }
                    }

                    if allItems.isEmpty {
                        RexActionEmptyCard(
                            symbol: "heart",
                            title: "还没有收藏",
                            message: "在影片详情页点击 ♥ 收藏想看的影片，\n收藏后可以在这里快速找到",
                            actionTitle: "去搜索影片"
                        ) {
                            router.push(.search)
                        }
                        .padding(.top, 24)
                    } else {
                        filterRow
                        if items.isEmpty {
                            Text("该分类下暂无收藏")
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 30)
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                                spacing: 16
                            ) {
                                ForEach(items) { item in
                                    favoriteCard(item)
                                }
                            }
                        }
                    }

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            ForEach(FavoriteFilter.allCases) { f in
                let count: Int = {
                    switch f {
                    case .all: return allItems.count
                    case .movie: return allItems.filter { !$0.isSeries }.count
                    case .series: return allItems.filter { $0.isSeries }.count
                    }
                }()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { filter = f }
                } label: {
                    HStack(spacing: 4) {
                        Text(f.rawValue)
                            .font(.rex(13, filter == f ? .bold : .medium))
                        Text("\(count)")
                            .font(.rex(11, .semibold))
                            .opacity(0.7)
                    }
                    .foregroundColor(filter == f ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .padding(.horizontal, 13)
                    .frame(height: 34)
                    .background(Capsule().fill(filter == f ? RexTheme.surface(0.9) : RexTheme.surface(0.4)))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func favoriteCard(_ item: MediaItem) -> some View {
        let rec = historyStore.latest(mediaID: item.id, title: item.title)
        return VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Button {
                    router.push(.detail(item.id))
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        Color(hex: 0x2E2A45)
                        if let coverURL = coverStore.url(for: item.id) ?? rec?.displayCoverURL {
                            RexRemoteImage(urlString: coverURL)
                                .frame(width: cardWidth, height: cardWidth * 1.42)
                                .clipped()
                        } else {
                            RexArt(name: item.poster, contentMode: .fill)
                                .frame(width: cardWidth, height: cardWidth * 1.42)
                                .clipped()
                        }
                        if let rec = rec {
                            LinearGradient(colors: [.clear, Color.black.opacity(0.72)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rec.isFinished ? "已看完" : rec.progressText)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                RexTinyProgressBar(progress: rec.isFinished ? 1 : rec.progress, tint: .white, track: Color.white.opacity(0.3))
                                    .frame(height: 3)
                            }
                            .padding(8)
                        }
                    }
                    .frame(width: cardWidth, height: cardWidth * 1.42)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(RexPressStyle())
                .disabled(isEditing)

                if isEditing {
                    Button {
                        withAnimation { store.removeFavorite(item.id) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(Color(hex: 0xE8687A))
                            .background(Circle().fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                }
            }

            Text(item.title)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
            Text("\(item.isSeries ? "剧集" : "电影") · \(item.year) · \(item.genreLine)")
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
    }
}

// MARK: - 下载

struct DownloadsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var manager = RexDownloadManager.shared

    private var activeTasks: [RexDownloadTask] {
        manager.visibleTasks.filter { $0.state == .downloading || $0.state == .queued }
    }
    private var pausedTasks: [RexDownloadTask] {
        manager.visibleTasks.filter { $0.state == .paused || $0.state == .failed }
    }
    private var completedTasks: [RexDownloadTask] {
        manager.visibleTasks.filter { $0.state == .completed }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "下载")

                    if manager.visibleTasks.isEmpty {
                        RexActionEmptyCard(
                            symbol: "arrow.down.circle",
                            title: "暂无下载任务",
                            message: "在影片里点开一个来源，进入选集后勾选要下载的集数，\n或在播放器右上角下载当前集，离线观看",
                            actionTitle: "去发现影片"
                        ) {
                            jumpToDiscover()
                        }
                        .padding(.top, 24)
                    } else {
                        summaryCard

                        if !activeTasks.isEmpty {
                            sectionView("正在下载", tasks: activeTasks)
                        }
                        if !pausedTasks.isEmpty {
                            sectionView("已暂停 / 失败", tasks: pausedTasks)
                        }
                        if !completedTasks.isEmpty {
                            sectionView("已完成", tasks: completedTasks)
                        }
                    }

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                summaryColumn(value: "\(activeTasks.count)", caption: "下载中")
                summaryDivider
                summaryColumn(value: "\(completedTasks.count)", caption: "已完成")
                summaryDivider
                summaryColumn(value: manager.totalBytesText, caption: "占用空间")
            }
            HStack(spacing: 10) {
                if manager.activeCount > 0 {
                    Button {
                        manager.pauseAll()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "pause.fill").font(.system(size: 11, weight: .bold))
                            Text("全部暂停").font(.rex(12.5, .semibold))
                        }
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.85)))
                    }
                    .buttonStyle(.plain)
                } else if !pausedTasks.isEmpty {
                    Button {
                        manager.resumeAll()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                            Text("全部继续").font(.rex(12.5, .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Capsule().fill(RexTheme.accent))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if !completedTasks.isEmpty {
                    Button {
                        withAnimation { manager.clearCompleted() }
                    } label: {
                        Text("清理已完成")
                            .font(.rex(12.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.6))
        )
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(RexTheme.separator)
            .frame(width: 1, height: 28)
            .padding(.horizontal, 12)
    }

    private func summaryColumn(value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.rexRounded(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct DownloadGroup {
        let key: String
        let title: String
        let tasks: [RexDownloadTask]
    }

    private func groupedTasks(_ tasks: [RexDownloadTask]) -> [DownloadGroup] {
        let sorted = tasks.sorted { a, b in
            if a.title != b.title { return a.title.localizedCompare(b.title) == .orderedAscending }
            let ai = a.episodeIndex ?? Int.max
            let bi = b.episodeIndex ?? Int.max
            if ai != bi { return ai < bi }
            return a.createdAt < b.createdAt
        }
        var order: [String] = []
        var buckets: [String: [RexDownloadTask]] = [:]
        for t in sorted {
            let key = t.groupKey
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(t)
        }
        return order.compactMap { key in
            guard let list = buckets[key], let first = list.first else { return nil }
            return DownloadGroup(key: key, title: first.title, tasks: list)
        }
    }

    private func sectionView(_ title: String, tasks: [RexDownloadTask]) -> some View {
        let groups = groupedTasks(tasks)
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(title) · \(tasks.count)")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 4)
            ForEach(groups, id: \.key) { group in
                if groups.count > 1 || group.tasks.count > 1 {
                    HStack(spacing: 6) {
                        Text(group.title)
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                        if group.tasks.count > 1 {
                            Text("共 \(group.tasks.count) 集")
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
                ForEach(group.tasks) { task in
                    downloadRow(task)
                }
            }
        }
    }

    private func stateColor(_ state: RexDownloadState) -> Color {
        switch state {
        case .completed: return Color(hex: 0x3BA66B)
        case .failed: return Color(hex: 0xE8687A)
        case .paused: return RexTheme.orange
        case .downloading, .queued: return RexTheme.accent
        }
    }

    private func downloadRow(_ task: RexDownloadTask) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Color(hex: 0x2E2A45)
                if task.coverURL.isEmpty {
                    Image(systemName: task.isHLS ? "film.stack" : "film")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.45))
                } else {
                    RexRemoteImage(urlString: task.coverURL)
                }
            }
            .frame(width: 54, height: 78)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(task.title)
                    .font(.rex(14.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                let epText = (task.episodeName ?? task.subtitle).trimmingCharacters(in: .whitespacesAndNewlines)
                if !epText.isEmpty && epText != task.title {
                    Text(epText)
                        .font(.rex(11.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
                Text(task.stateText)
                    .font(.rex(11, .medium))
                    .foregroundColor(stateColor(task.state))
                    .lineLimit(2)
                if task.state != .completed {
                    let ratio: Double = task.totalBytes > 0 ? min(1, Double(task.receivedBytes) / Double(task.totalBytes)) : task.progress
                    RexTinyProgressBar(progress: ratio)
                }
                HStack(spacing: 8) {
                    rowActionButton(task)
                    if task.isHLS {
                        rexPill("HLS", tint: RexTheme.textSecondary)
                    }
                }
            }
            Spacer(minLength: 0)
            Button {
                withAnimation { manager.remove(task.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.62)))
    }

    @ViewBuilder
    private func rowActionButton(_ task: RexDownloadTask) -> some View {
        switch task.state {
        case .completed:
            Button {
                playOffline(task)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill").font(.system(size: 10, weight: .bold))
                    Text("离线播放").font(.rex(11.5, .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(RexTheme.accent))
            }
            .buttonStyle(.plain)
        case .downloading, .queued:
            Button {
                manager.pause(task.id)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "pause.fill").font(.system(size: 10, weight: .bold))
                    Text("暂停").font(.rex(11.5, .semibold))
                }
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(RexTheme.surfaceStyle(0.85)))
            }
            .buttonStyle(.plain)
        case .paused, .failed:
            Button {
                if task.state == .failed { manager.retry(task.id) } else { manager.resume(task.id) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: task.state == .failed ? "arrow.clockwise" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(task.state == .failed ? "重试" : "继续").font(.rex(11.5, .semibold))
                }
                .foregroundColor(RexTheme.accent)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
    }

    private func playOffline(_ task: RexDownloadTask) {
        guard let url = manager.localURL(for: task), FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        let key = task.mediaID.map { "media:\($0)" } ?? "download:\(task.id)"
        let displayTitle = task.subtitle.isEmpty ? task.title : "\(task.title) \(task.subtitle)"
        let spec = RexPlayerSpec(
            url: url.absoluteString,
            title: displayTitle,
            mediaTitle: task.title,
            headers: [:],
            historyKey: key,
            mediaID: task.mediaID,
            coverURL: task.coverURL,
            episodeName: task.episodeName ?? task.subtitle,
            episodeIndex: task.episodeIndex,
            sourceName: "离线下载",
            startPosition: 0,
            isLive: false,
            isLocal: true,
            hit: nil,
            episodes: []
        )
        router.push(.playerSpec(spec))
    }

    private func jumpToDiscover() {
        router.pop()
        router.tab = .discover
    }
}

// MARK: - 追剧日历

struct CalendarView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @ObservedObject private var trakt = RexTraktService.shared

    @State private var weekOffset = 0
    @State private var selectedDay = 0
    @State private var toast: String?
    @State private var resumingID: String?
    @State private var traktSyncedWeek: String?

    private var days: [CalendarDay] { CalendarDay.week(offset: weekOffset) }

    private var traktDayEntries: [RexTraktCalendarEntry] {
        trakt.entries(on: selected.date)
    }

    private var traktWeekKey: String {
        guard let first = days.first else { return "" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: first.date)
    }

    private var selected: CalendarDay {
        days.indices.contains(selectedDay) ? days[selectedDay] : CalendarDay.today
    }

    private var weekRangeText: String {
        guard let first = days.first, let last = days.last else { return "" }
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        return "\(f.string(from: first.date)) - \(f.string(from: last.date))"
    }

    private var followedItems: [MediaItem] {
        var seen = Set<String>()
        var out: [MediaItem] = []
        for item in personalStore.watchlistItems + personalStore.favoriteItems where seen.insert(item.id).inserted {
            out.append(item)
        }
        for rec in historyStore.records where !rec.isLive {
            if let id = rec.mediaID, let item = RexCatalog.all.first(where: { $0.id == id }), seen.insert(id).inserted {
                out.append(item)
            }
        }
        return out
    }

    private var selectedDayItems: [MediaItem] {
        localItems(on: selected.date)
    }

    private func localItems(on date: Date) -> [MediaItem] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let key = f.string(from: date)
        return RexCatalog.all.filter { $0.dateLine == key }
    }

    /// 本地排播与 Trakt 排播融合后的条目：同一部剧同一天只保留本地行
    private struct MergedBroadcast: Identifiable {
        let id: String
        let local: MediaItem?
        let trakt: RexTraktCalendarEntry?
    }

    private func mergeBroadcasts(local: [MediaItem], trakt: [RexTraktCalendarEntry]) -> [MergedBroadcast] {
        var out: [MergedBroadcast] = []
        var matched = Set<String>()
        for item in local {
            let hit = trakt.first { entry in
                RexTraktLocalMatch.item(for: entry.showTitle, tmdbID: entry.tmdbID)?.id == item.id
            }
            if let hit { matched.insert(hit.id) }
            out.append(MergedBroadcast(id: "local-\(item.id)", local: item, trakt: hit))
        }
        for entry in trakt where !matched.contains(entry.id) {
            out.append(MergedBroadcast(id: "trakt-\(entry.id)", local: nil, trakt: entry))
        }
        return out
    }

    private var mergedDayBroadcasts: [MergedBroadcast] {
        mergeBroadcasts(local: selectedDayItems, trakt: traktDayEntries)
    }

    private var mergedUpcomingBroadcasts: [MergedBroadcast] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let traktList = trakt.upcomingEntries(days: 14).filter { !Calendar.current.isDateInToday($0.airDate) }
        var byDay: [String: [RexTraktCalendarEntry]] = [:]
        for entry in traktList {
            let key = f.string(from: entry.airDate)
            byDay[key, default: []].append(entry)
        }
        var out: [MergedBroadcast] = []
        var matched = Set<String>()
        for item in upcomingItems.prefix(8) {
            let sameDay = byDay[item.dateLine] ?? []
            let hit = sameDay.first {
                RexTraktLocalMatch.item(for: $0.showTitle, tmdbID: $0.tmdbID)?.id == item.id
            }
            if let hit { matched.insert(hit.id) }
            out.append(MergedBroadcast(id: "local-up-\(item.id)", local: item, trakt: hit))
        }
        for entry in traktList where !matched.contains(entry.id) {
            out.append(MergedBroadcast(id: "trakt-up-\(entry.id)", local: nil, trakt: entry))
        }
        return Array(out.prefix(10))
    }

    private func hasBroadcast(on date: Date) -> Bool {
        !localItems(on: date).isEmpty || !trakt.entries(on: date).isEmpty
    }

    /// 本地追剧与 Trakt 在追去重后合并：同一部剧只保留本地行，避免中英文重复
    private struct MergedFollowed: Identifiable {
        let id: String
        let local: MediaItem?
        let trakt: RexTraktWatchingShow?
    }

    private var mergedFollowed: [MergedFollowed] {
        var out: [MergedFollowed] = []
        var matched = Set<Int>()
        for item in followedItems {
            let idx = trakt.watching.firstIndex { show in
                RexTraktLocalMatch.item(for: show.title, tmdbID: show.tmdbID)?.id == item.id
            }
            if let idx { matched.insert(idx) }
            out.append(MergedFollowed(id: "local-\(item.id)", local: item, trakt: idx.map { trakt.watching[$0] }))
        }
        for (idx, show) in trakt.watching.enumerated() where !matched.contains(idx) {
            out.append(MergedFollowed(id: "trakt-\(show.id)", local: nil, trakt: show))
        }
        return out
    }

    private func traktEpisodeLine(_ entry: RexTraktCalendarEntry) -> String {
        let local = RexTraktLocalMatch.item(for: entry.showTitle, tmdbID: entry.tmdbID)
        let title = entry.episodeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholder = title.isEmpty || title.lowercased().hasPrefix("episode ")
        if let local, entry.season == 1, entry.number > 0, local.isSeries {
            return placeholder ? "第 \(entry.number) 集" : "第 \(entry.number) 集 · \(title)"
        }
        return placeholder ? String(format: "S%02dE%02d", entry.season, entry.number) : entry.episodeLine
    }

    private var upcomingItems: [MediaItem] {
        let today = Calendar.current.startOfDay(for: Date())
        return RexCatalog.all.compactMap { item -> (MediaItem, Date)? in
            guard let d = rexParseDateLine(item.dateLine), d >= today else { return nil }
            return (item, d)
        }
        .sorted { $0.1 < $1.1 }
        .map { $0.0 }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            if followedItems.isEmpty && !trakt.isConnected && trakt.entries.isEmpty {
                calendarEmptyState
            } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "追剧日历", trailing: trakt.isConnected ? "同步 Trakt" : nil) {
                        Task { await trakt.refreshAll() }
                    }

                    if trakt.isConnected {
                        traktStatusBanner
                    }

                    weekNavigation
                    weekStrip

                    if !followedItems.isEmpty || !trakt.watching.isEmpty {
                        followedSection
                    }

                    airingCard
                    upcomingCard

                    if !reminderStore.items.isEmpty || !reminderStore.savedItems.isEmpty {
                        reminderCard
                    }

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 48)
                }
            }
        }
        .onAppear {
            syncSelectedDay()
            if trakt.isConnected {
                Task { await trakt.refreshAll() }
            }
        }
        .onChange(of: weekOffset) { _ in syncSelectedDay() }
    }

    private var calendarEmptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                router.pop()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                    Text("我的")
                        .font(.rex(14.5, .medium))
                }
                .foregroundColor(RexTheme.textPrimary)
                .frame(height: 36)
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
            .buttonStyle(.plain)

            Text("日历")
                .font(.rex(30, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 18)
                .padding(.top, 10)

            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Text("有在看或待看的剧集后可以看到追剧日历")
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)

            Spacer()
            Spacer()
        }
    }

    private func syncSelectedDay() {
        if let idx = days.firstIndex(where: { $0.isToday }) {
            selectedDay = idx
        } else if !days.indices.contains(selectedDay) {
            selectedDay = 0
        }
        if trakt.isConnected {
            if let synced = traktSyncedWeek, synced != traktWeekKey, let first = days.first {
                traktSyncedWeek = traktWeekKey
                Task { await trakt.refreshCalendar(weekStart: first.date) }
            } else if traktSyncedWeek == nil {
                traktSyncedWeek = traktWeekKey
            }
        }
    }

    private var traktStatusBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color(hex: 0x8B6CF5))
            Text("Trakt 已连接 · \(trakt.entries.count) 条排播")
                .font(.rex(12, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            if trakt.isLoading {
                ProgressView().scaleEffect(0.7)
            } else if let sync = trakt.lastSyncedAt {
                Text("同步 \(RexTraktTimeFormat.hm.string(from: sync))")
                    .font(.rex(10.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
    }

    private var weekNavigation: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { weekOffset -= 1 }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)

            Text(weekRangeText)
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .frame(maxWidth: .infinity)

            if weekOffset != 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { weekOffset = 0 }
                } label: {
                    Text("本周")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.18)) { weekOffset += 1 }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)
        }
    }

    private var weekStrip: some View {
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.element.id) { idx, day in
                Button {
                    selectedDay = idx
                } label: {
                    VStack(spacing: 4) {
                        Text(day.weekdayText)
                            .font(.rex(10.5, .medium))
                            .foregroundColor(day.isToday ? Color(hex: 0xE85C6A) : RexTheme.textSecondary)
                        Text("\(day.dayNumber)")
                            .font(.rex(15, .bold))
                            .foregroundColor(day.isToday ? Color(hex: 0xE85C6A) : RexTheme.textPrimary)
                        Circle()
                            .fill(hasBroadcast(on: day.date) ? Color(hex: 0x8B6CF5) : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(idx == selectedDay ? RexTheme.surface(0.92) : RexTheme.surface(0.4))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(idx == selectedDay ? RexTheme.accent.opacity(0.5) : Color.clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var followedSection: some View {
        let merged = mergedFollowed
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("我的追剧")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("\(merged.count)")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 2)

            VStack(spacing: 8) {
                ForEach(merged.prefix(12)) { entry in
                    if let item = entry.local {
                        followedRow(item, trakt: entry.trakt)
                    } else if let show = entry.trakt {
                        traktWatchingRow(show)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
    }

    private func followedRow(_ item: MediaItem, trakt: RexTraktWatchingShow? = nil) -> some View {
        let rec = historyStore.latest(mediaID: item.id, title: item.title)
        let reminded = reminderStore.isReminded(item.id)
        let traktLine = trakt.flatMap { show -> String? in
            guard let s = show.nextSeason, let n = show.nextNumber, n > 0 else { return nil }
            let title = show.nextEpisodeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let placeholder = title.isEmpty || title.lowercased().hasPrefix("episode ")
            let ep = "第 \(n) 集"
            return placeholder ? ep : "\(ep) · \(title)"
        }
        return HStack(spacing: 10) {
            Button {
                if let rec = rec, !rec.isFinished {
                    resume(rec)
                } else {
                    router.push(.detail(item.id))
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Color(hex: 0x2E2A45)
                        RexArt(name: item.poster, contentMode: .fill)
                    }
                    .frame(width: 42, height: 60)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.rex(13.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        if let rec = rec {
                            Text(rec.isFinished ? "已看完 · 点击查看详情" : "\(rec.episodeBadge.isEmpty ? "" : rec.episodeBadge + " · ")\(rec.progressText)")
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.accent)
                                .lineLimit(1)
                        } else if let traktLine {
                            HStack(spacing: 5) {
                                Text(traktLine)
                                    .font(.rex(11, .medium))
                                    .foregroundColor(RexTheme.accent)
                                    .lineLimit(1)
                                traktBadge
                            }
                        } else if personalStore.isWatchlisted(item.id) {
                            Text("待看 · \(item.isSeries ? "共 \(item.episodeCount) 集" : "电影")")
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .lineLimit(1)
                        } else {
                            Text("已收藏 · \(item.isSeries ? "共 \(item.episodeCount) 集" : "电影")")
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                let on = reminderStore.toggle(item.id)
                showToast(on ? "已设置「\(item.title)」开播提醒" : "已取消提醒")
            } label: {
                Image(systemName: reminded ? "bell.fill" : "bell")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(reminded ? RexTheme.accent : RexTheme.textTertiary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
    }

    private var airingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("\(selected.isToday ? "今日" : "当日")播出")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(RexCalendarDateFormat.monthDay.string(from: selected.date))
                    .font(.rex(11.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }

            if mergedDayBroadcasts.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(RexTheme.textTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("当天没有开播的新片")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text(trakt.isConnected && trakt.isLoading ? "正在从 Trakt 同步排播…" : "可以左右切换日期，或看下方「即将播出」提前设置提醒")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
            } else {
                ForEach(mergedDayBroadcasts) { row in
                    if let item = row.local {
                        airingRow(item)
                    } else if let entry = row.trakt {
                        traktAiringRow(entry)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
    }

    private func airingRow(_ item: MediaItem) -> some View {
        Button {
            router.push(.detail(item.id))
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Color(hex: 0x2E2A45)
                    RexArt(name: item.poster, contentMode: .fill)
                }
                .frame(width: 42, height: 60)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text("\(item.isSeries ? "剧集" : "电影") · \(item.genreLine)")
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(.plain)
    }

    private var traktBadge: some View {
        Text("Trakt")
            .font(.rex(9.5, .bold))
            .foregroundColor(Color(hex: 0x8B6CF5))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color(hex: 0x8B6CF5).opacity(0.14)))
    }

    private func traktArt(_ local: MediaItem?, symbol: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(hex: 0x8B6CF5).opacity(0.14))
            if let poster = local?.poster, !poster.isEmpty {
                RexArt(name: poster, contentMode: .fill)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: 0x8B6CF5))
            }
        }
        .frame(width: 42, height: 56)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func traktAiringRow(_ entry: RexTraktCalendarEntry) -> some View {
        let local = RexTraktLocalMatch.item(for: entry.showTitle, tmdbID: entry.tmdbID)
        return Button {
            if let local { router.push(.detail(local.id)) }
        } label: {
            HStack(spacing: 10) {
                traktArt(local, symbol: "tv")
                VStack(alignment: .leading, spacing: 3) {
                    Text(local?.title ?? entry.showTitle)
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text(traktEpisodeLine(entry))
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                    Text(RexTraktTimeFormat.hm.string(from: entry.airDate))
                        .font(.rex(10.5, .medium))
                        .foregroundColor(RexTheme.textTertiary)
                }
                Spacer(minLength: 0)
                traktBadge
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(.plain)
    }

    private func traktUpcomingRow(_ entry: RexTraktCalendarEntry) -> some View {
        let local = RexTraktLocalMatch.item(for: entry.showTitle, tmdbID: entry.tmdbID)
        let dateText = RexCalendarDateFormat.monthDay.string(from: entry.airDate)
        let countdown = countdownText(dateText)
        return Button {
            if let local { router.push(.detail(local.id)) }
        } label: {
            HStack(spacing: 10) {
                traktArt(local, symbol: "calendar.badge.clock")
                VStack(alignment: .leading, spacing: 3) {
                    Text(local?.title ?? entry.showTitle)
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("\(dateText) \(RexTraktTimeFormat.hm.string(from: entry.airDate))")
                            .font(.rex(11, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        if !countdown.isEmpty {
                            rexPill(countdown, tint: RexTheme.accent)
                        }
                    }
                    Text(traktEpisodeLine(entry))
                        .font(.rex(10.5, .medium))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                traktBadge
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(.plain)
    }

    private func traktWatchingRow(_ show: RexTraktWatchingShow) -> some View {
        let local = RexTraktLocalMatch.item(for: show.title, tmdbID: show.tmdbID)
        let title = local?.title ?? show.title
        let epTitle = show.nextEpisodeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholder = epTitle.isEmpty || epTitle.lowercased().hasPrefix("episode ")
        let nextLine: String = {
            guard let s = show.nextSeason, let n = show.nextNumber, n > 0 else {
                return placeholder ? "继续观看" : epTitle
            }
            let ep = s > 1 ? "S\(s) 第 \(n) 集" : "第 \(n) 集"
            return placeholder ? ep : "\(ep) · \(epTitle)"
        }()
        return Button {
            if let local { router.push(.detail(local.id)) }
        } label: {
            HStack(spacing: 10) {
                traktArt(local, symbol: "play.tv")
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text(nextLine)
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.accent)
                        .lineLimit(1)
                    Text(show.progress > 0.01 ? "已看 \(Int(show.progress * 100))%" : "Trakt 在追")
                        .font(.rex(10.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer(minLength: 0)
                traktBadge
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
        }
        .buttonStyle(.plain)
    }

    private var upcomingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("即将播出")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
            }

            if mergedUpcomingBroadcasts.isEmpty {
                Text("暂无即将播出的影片")
                    .font(.rex(12.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(mergedUpcomingBroadcasts) { row in
                    if let item = row.local {
                        upcomingRow(item)
                    } else if let entry = row.trakt {
                        traktUpcomingRow(entry)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
    }

    private func upcomingRow(_ item: MediaItem) -> some View {
        let reminded = reminderStore.isReminded(item.id)
        let countdown = countdownText(item.dateLine)
        return HStack(spacing: 10) {
            Button {
                router.push(.detail(item.id))
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Color(hex: 0x2E2A45)
                        RexArt(name: item.poster, contentMode: .fill)
                    }
                    .frame(width: 42, height: 60)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.rex(13.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(item.dateLine)
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                            if !countdown.isEmpty {
                                rexPill(countdown, tint: RexTheme.accent)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                let on = reminderStore.toggle(item.id)
                showToast(on ? "已设置「\(item.title)」开播提醒" : "已取消提醒")
            } label: {
                Image(systemName: reminded ? "bell.fill" : "bell")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(reminded ? RexTheme.accent : RexTheme.textTertiary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
    }

    private func reminderSavedRow(_ saved: RexCalendarSavedItem) -> some View {
        let subtitle = saved.subtitle.isEmpty ? "已加入追剧日历" : saved.subtitle
        return HStack(spacing: 10) {
            savedPoster(saved)
            VStack(alignment: .leading, spacing: 2) {
                Text(saved.title)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                withAnimation { reminderStore.remove(saved.id) }
                showToast("已移出追剧日历")
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
    }

    @ViewBuilder
    private func savedPoster(_ saved: RexCalendarSavedItem) -> some View {
        if !saved.poster.isEmpty {
            RexRemoteImage(urlString: saved.poster)
                .frame(width: 38, height: 52)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(RexTheme.accent)
                .frame(width: 38, height: 52)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
        }
    }

    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("已设置提醒")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("\(reminderStore.totalCount)")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }
            ForEach(reminderStore.savedItems) { saved in
                reminderSavedRow(saved)
            }
            ForEach(reminderStore.items) { item in
                HStack(spacing: 10) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.rex(13.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(item.dateLine) 开播 · \(item.isSeries ? "共 \(item.episodeCount) 集" : "电影")")
                            .font(.rex(11, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        withAnimation { reminderStore.remove(item.id) }
                        showToast("已取消提醒")
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(RexTheme.textTertiary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
    }

    private func countdownText(_ dateLine: String) -> String {
        guard let d = rexParseDateLine(dateLine) else { return "" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day ?? 0
        if days <= 0 { return "今天开播" }
        if days == 1 { return "明天开播" }
        return "\(days) 天后"
    }

    private func resume(_ rec: RexWatchRecord) {
        guard resumingID == nil else { return }
        resumingID = rec.id
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec)
            await MainActor.run {
                resumingID = nil
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else if let id = rec.mediaID {
                    router.push(.detail(id))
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
}

private enum RexCalendarDateFormat {
    static let monthDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()
}

enum RexTraktTimeFormat {
    static let hm: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f
    }()
}
