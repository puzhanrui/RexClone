import SwiftUI
import UIKit

// MARK: - Module detail

struct ModuleDetailView: View {
    let module: LibraryModule
    @EnvironmentObject private var router: RexRouter
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: module.name)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(hex: 0xF0F0F4))
                                Image(systemName: module.symbol)
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundColor(Color(hex: module.tintHex))
                            }
                            .frame(width: 56, height: 56)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(module.name)
                                    .font(.rex(18, .bold))
                                    .foregroundColor(RexTheme.textPrimary)
                                Text("\(module.version) · \(module.badgeCount) 个条目")
                                    .font(.rex(12, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            Spacer()
                        }

                        Text(module.detail)
                            .font(.rex(13.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineSpacing(4)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(spacing: 0) {
                        Button {
                            toast = "目录缓存已刷新"
                        } label: {
                            RexInfoRow(symbol: "arrow.clockwise", title: "刷新目录缓存", tint: Color(hex: 0x5B8DFF))
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            toast = "已检查更新，当前为最新版本"
                        } label: {
                            RexInfoRow(symbol: "arrow.down.circle", title: "检查更新", tint: Color(hex: 0x6CB88A))
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            toast = "模块设置（演示）"
                        } label: {
                            RexInfoRow(symbol: "gearshape", title: "模块设置", tint: Color(hex: 0x8B7BE8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("模块内容")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], alignment: .leading, spacing: 16) {
                            ForEach(RexCatalog.trending.prefix(6)) { item in
                                Button {
                                    router.push(.detail(item.id))
                                } label: {
                                    PosterCard(item: item, width: 104)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
    }
}

// MARK: - Calendar

struct CalendarView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var selectedDay: Int = 0
    private let days = CalendarDay.week(offset: 0)

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "追剧日历")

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
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(idx == selectedDay ? Color.white : Color.white.opacity(0.4))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(idx == selectedDay ? RexTheme.accent.opacity(0.5) : Color.clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("今日播出")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        RexEmptyState(
                            symbol: "calendar",
                            title: "这天没有播出的剧",
                            message: "换一天看看，或者去日历里添加追剧"
                        )
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("即将播出")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        ForEach(RexCatalog.heroItems.prefix(3)) { item in
                            Button {
                                router.push(.detail(item.id))
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Color(hex: 0x2E2A45)
                                        RexArt(name: item.poster, contentMode: .fill)
                                    }
                                    .frame(width: 46, height: 66)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                            .font(.rex(14, .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                        Text(item.dateLine)
                                            .font(.rex(11.5, .medium))
                                            .foregroundColor(RexTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "bell")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(RexTheme.textTertiary)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - History

struct HistoryView: View {
    @EnvironmentObject private var router: RexRouter
    private let items: [MediaItem] = Array(RexCatalog.all.prefix(8))

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "在看")

                    if items.isEmpty {
                        RexEmptyState(symbol: "clock.arrow.circlepath", title: "暂无观看记录", message: "看过的内容会出现在这里")
                    } else {
                        VStack(spacing: 12) {
                            ForEach(items) { item in
                                Button {
                                    router.push(.detail(item.id))
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            Color(hex: 0x2E2A45)
                                            RexArt(name: item.poster, contentMode: .fill)
                                        }
                                        .frame(width: 60, height: 86)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(item.title)
                                                .font(.rex(15, .semibold))
                                                .foregroundColor(RexTheme.textPrimary)
                                                .lineLimit(1)
                                            Text(item.metaLine)
                                                .font(.rex(11.5, .medium))
                                                .foregroundColor(RexTheme.textSecondary)
                                            Text(item.episodeCount > 1 ? "上次看到 第 1 集" : "已看完 30%")
                                                .font(.rex(11, .medium))
                                                .foregroundColor(RexTheme.textTertiary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(RexTheme.textTertiary)
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.7)))
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Watchlist

struct WatchlistView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexPersonalStore.shared
    @State private var isEditing = false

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
                        RexEmptyState(symbol: "bookmark", title: "待看列表为空", message: "看到想看的影片，点 + 添加到待看")
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 16) {
                            ForEach(items) { item in
                                ZStack(alignment: .topTrailing) {
                                    Button {
                                        router.push(.detail(item.id))
                                    } label: {
                                        PosterCard(item: item, width: cardWidth)
                                    }
                                    .buttonStyle(RexPressStyle())
                                    .disabled(isEditing)

                                    if isEditing {
                                        Button {
                                            withAnimation { store.removeWatchlist(item.id) }
                                        } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .font(.system(size: 22, weight: .regular))
                                                .foregroundColor(Color(hex: 0xE8687A))
                                                .background(Circle().fill(Color.white))
                                        }
                                        .buttonStyle(.plain)
                                        .padding(6)
                                    }
                                }
                            }
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}
