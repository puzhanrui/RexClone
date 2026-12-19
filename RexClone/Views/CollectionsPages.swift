import SwiftUI
import UIKit

// MARK: - 收藏

struct FavoritesView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexPersonalStore.shared
    @State private var isEditing = false

    private var items: [MediaItem] { store.favoriteItems }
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
                        trailing: items.isEmpty ? nil : (isEditing ? "完成" : "编辑")
                    ) {
                        withAnimation { isEditing.toggle() }
                    }

                    if items.isEmpty {
                        RexEmptyState(
                            symbol: "heart",
                            title: "还没有收藏",
                            message: "在影片详情页点击 ♥ 收藏想看的影片"
                        )
                        .padding(.top, 40)
                    } else {
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)
                            ],
                            spacing: 16
                        ) {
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
                                            withAnimation { store.removeFavorite(item.id) }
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

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - 下载

struct DownloadsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexDownloadStore.shared

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(
                        title: "下载",
                        trailing: store.items.isEmpty ? nil : "清空"
                    ) {
                        withAnimation { store.clear() }
                    }

                    if store.items.isEmpty {
                        RexEmptyState(
                            symbol: "arrow.down.circle",
                            title: "暂无下载",
                            message: "离线缓存的影片会显示在这里，支持无网络观看"
                        )
                        .padding(.top, 40)
                    } else {
                        VStack(spacing: 12) {
                            ForEach(store.items) { record in
                                downloadRow(record)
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

    private func downloadRow(_ record: RexDownloadRecord) -> some View {
        let item = RexCatalog.all.first(where: { $0.id == record.mediaID })
        return HStack(spacing: 12) {
            Button {
                if let item = item {
                    router.push(.detail(item.id))
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Color(hex: 0x2E2A45)
                        RexArt(name: item?.poster ?? "", contentMode: .fill)
                    }
                    .frame(width: 46, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.title)
                            .font(.rex(14.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(record.quality) · \(record.sizeText)")
                            .font(.rex(11.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text(record.progress >= 1 ? "已完成" : "已下载 \(Int(record.progress * 100))%")
                            .font(.rex(11, .medium))
                            .foregroundColor(record.progress >= 1 ? Color(hex: 0x3BA66B) : RexTheme.accent)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            Button {
                withAnimation { store.remove(record.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.7)))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}
