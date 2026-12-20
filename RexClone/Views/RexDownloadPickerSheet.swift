import SwiftUI

// MARK: - 下载选集弹层模型

struct RexDownloadPickerItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let episodeName: String
    let episodeIndex: Int?
    let replay: RexReplayDescriptor

    func episodeKey(forGroup group: String) -> String {
        if let idx = episodeIndex { return "ep:\(idx)|\(episodeName)" }
        return episodeName
    }
}

struct RexDownloadPickerContext: Identifiable {
    let id = UUID()
    /// 影片名（下载任务标题）
    let mediaTitle: String
    let mediaID: String
    let mediaKey: String
    let coverURL: String
    let headerTitle: String
    let headerSubtitle: String
    let items: [RexDownloadPickerItem]
}

// MARK: - 下载选集弹层

/// 从详情页 / 资源列表发起下载：勾选要下载的集数后加入下载队列。
/// 下载器会各自在开始时重新解析地址，因此这里只保存可重放的来源描述。
struct RexDownloadPickerSheet: View {
    let context: RexDownloadPickerContext
    let onDone: (Int, Int) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject private var manager = RexDownloadManager.shared
    @State private var selected: Set<String> = []
    @State private var isSubmitting = false

    private var availableItems: [RexDownloadPickerItem] {
        context.items.filter { item in
            !manager.hasCompleted(forGroup: context.mediaKey, episodeKey: item.episodeKey(forGroup: context.mediaKey))
        }
    }

    private var completedCount: Int {
        context.items.count - availableItems.count
    }

    private var allSelected: Bool {
        !availableItems.isEmpty && availableItems.allSatisfy { selected.contains($0.id) }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                selectBar
                    .padding(.horizontal, 18)
                    .padding(.bottom, 8)

                if availableItems.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text(context.items.isEmpty ? "暂无可下载的剧集" : "本来源已全部下载完成")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(availableItems) { item in
                                Button {
                                    toggle(item)
                                } label: {
                                    row(item)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                            Spacer(minLength: 12)
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 2)
                    }
                }

                bottomBar
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }
        }
        .onAppear {
            if context.items.count == 1, let only = availableItems.first {
                selected = [only.id]
            }
        }
    }

    private func toggle(_ item: RexDownloadPickerItem) {
        if selected.contains(item.id) {
            selected.remove(item.id)
        } else {
            selected.insert(item.id)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(context.headerTitle)
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(context.headerSubtitle)
                    .font(.rex(12, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.42)))
            }
            .buttonStyle(.plain)
        }
    }

    private var selectBar: some View {
        HStack(spacing: 8) {
            Text("共 \(context.items.count) 集")
                .font(.rex(12, .medium))
                .foregroundColor(RexTheme.textSecondary)
            if completedCount > 0 {
                Text("· 已下载 \(completedCount)")
                    .font(.rex(12, .medium))
                    .foregroundColor(Color(hex: 0x3BA66B))
            }
            Spacer(minLength: 0)
            if !availableItems.isEmpty {
                Button {
                    if allSelected {
                        selected.removeAll()
                    } else {
                        selected = Set(availableItems.map { $0.id })
                    }
                } label: {
                    Text(allSelected ? "取消全选" : "全选")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func row(_ item: RexDownloadPickerItem) -> some View {
        let checked = selected.contains(item.id)
        return HStack(spacing: 10) {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(checked ? RexTheme.accent : RexTheme.textTertiary)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.rex(11.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(checked ? 0.62 : 0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(checked ? RexTheme.accent.opacity(0.55) : Color.white.opacity(0.45), lineWidth: 1)
        )
    }

    private var bottomBar: some View {
        Button {
            submit()
        } label: {
            Text(selected.isEmpty ? "请选择要下载的集数" : "开始下载（已选 \(selected.count) 集）")
                .font(.rex(14.5, .bold))
                .foregroundColor(selected.isEmpty ? RexTheme.textTertiary : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    Capsule().fill(selected.isEmpty ? Color.white.opacity(0.45) : RexTheme.accent)
                )
        }
        .buttonStyle(RexPressStyle())
        .disabled(selected.isEmpty || isSubmitting)
    }

    private func submit() {
        guard !isSubmitting else { return }
        isSubmitting = true
        let chosen = availableItems.filter { selected.contains($0.id) }
        var added = 0
        var skipped = 0
        for item in chosen {
            let ok = RexDownloadManager.shared.enqueue(
                title: context.mediaTitle,
                subtitle: item.episodeName,
                coverURL: context.coverURL,
                sourceURL: "",
                headers: [:],
                mediaID: context.mediaID,
                mediaKey: context.mediaKey,
                episodeIndex: item.episodeIndex,
                episodeName: item.episodeName,
                replay: item.replay
            )
            if ok { added += 1 } else { skipped += 1 }
        }
        isSubmitting = false
        presentationMode.wrappedValue.dismiss()
        onDone(added, skipped)
    }
}
