import SwiftUI

// MARK: - Library groups

struct LibraryGroupsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared
    @ObservedObject private var subStore = RexSubscriptionStore.shared

    /// 只列出已添加资源对应的分组 + 已启用的模块，没有添加的不显示。
    private var groups: [LibraryGroupEntry] {
        var result: [LibraryGroupEntry] = []
        for category in RexResourceCategory.allCases {
            let items = store.resources.filter { $0.kind.category == category }
            guard !items.isEmpty else { continue }
            let symbol: String
            switch category {
            case .cloud: symbol = "cloud.fill"
            case .mediaServer: symbol = "play.tv.fill"
            case .music: symbol = "music.note"
            case .cat: symbol = "cat"
            case .device: symbol = "folder.fill"
            }
            result.append(LibraryGroupEntry(
                key: category.rawValue,
                title: category.rawValue,
                symbol: symbol,
                count: items.count,
                names: items.map { $0.name }
            ))
        }
        let enabledCount = subStore.allWidgets.filter { subStore.isEnabled($0.widget) }.count
        if enabledCount > 0 {
            result.append(LibraryGroupEntry(
                key: "模块",
                title: "模块",
                symbol: "square.grid.2x2.fill",
                count: enabledCount,
                names: []
            ))
        }
        return result
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "资源库分组", trailing: "完成") {
                        router.pop()
                    }

                    if groups.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 26, weight: .medium))
                                .foregroundColor(RexTheme.textTertiary)
                            Text("还没有可管理的分组")
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                            Text("点击右下角「+」添加资源库后，对应分组会出现在这里。")
                                .font(.rex(12, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(groups) { group in
                                groupRow(group)
                            }
                        }
                    }

                    Text("关闭的分组不会出现在资源库。通过右下角「+」添加的网盘、WebDAV、媒体服务器等，会自动生成对应分组。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private func groupRow(_ group: LibraryGroupEntry) -> some View {
        let visible = store.isGroupVisible(group.key)
        return HStack(spacing: 10) {
            Image(systemName: group.symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(RexTheme.accent)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.accent.opacity(0.14)))

            VStack(alignment: .leading, spacing: 3) {
                Text(group.title)
                    .font(.rex(15.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                if !group.names.isEmpty {
                    Text(group.names.joined(separator: " · "))
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(2)
                } else {
                    Text("\(group.count) 个")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }
            Spacer(minLength: 6)
            Toggle(isOn: Binding(
                get: { visible },
                set: { newValue in
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.setGroupVisible(group.key, visible: newValue)
                    }
                }
            )) { EmptyView() }
            .labelsHidden()
            .tint(Color(hex: 0x34C759))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }
}

private struct LibraryGroupEntry: Identifiable {
    let key: String
    let title: String
    let symbol: String
    let count: Int
    let names: [String]
    var id: String { key }
}

// MARK: - Self-hosted subscription

struct SelfHostedSubscriptionView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var subscriptions: [String] = []
    @State private var showAdd = false
    @State private var draft = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "自建服务订阅")

                    if subscriptions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("暂无订阅")
                                .font(.rex(16, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("添加自建服务的订阅地址后，Rex 会定时拉取更新。")
                                .font(.rex(12.5, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(subscriptions.enumerated()), id: \.offset) { idx, sub in
                                HStack(spacing: 12) {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                        .foregroundColor(RexTheme.accent)
                                    Text(sub)
                                        .font(.rex(14, .medium))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        subscriptions.remove(at: idx)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(Color(hex: 0xE8687A))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 10)
                                if idx < subscriptions.count - 1 { RexDivider() }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    }

                    Button {
                        showAdd = true
                    } label: {
                        Text("添加订阅")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .sheet(isPresented: $showAdd) {
            ZStack {
                RexPageBackground()
                VStack(alignment: .leading, spacing: 16) {
                    Text("添加订阅")
                        .font(.rex(20, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 18)
                    TextField("订阅地址", text: $draft)
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))
                    HStack(spacing: 12) {
                        Button {
                            showAdd = false
                            draft = ""
                        } label: {
                            Text("取消")
                                .font(.rex(15, .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.8)))
                        }
                        .buttonStyle(RexPressStyle())
                        Button {
                            let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            subscriptions.append(trimmed)
                            draft = ""
                            showAdd = false
                            showToast("已添加订阅")
                        } label: {
                            Text("添加")
                                .font(.rex(15, .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                        }
                        .buttonStyle(RexPressStyle())
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Text pages

struct TextPageView: View {
    let title: String
    let text: String

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: title)
                    Text(text)
                        .font(.rex(13, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

enum RexLegalText {
    static let privacy = """
    我们重视你的隐私。本应用为界面演示版本，所有数据（资源库、环境、设置）均保存在本机，不会上传到任何服务器。

    在后续版本中接入真实服务时，我们只会收集为提供服务所必需的信息，并遵守适用法律法规。
    """

    static let terms = """
    使用本应用即表示你同意：应用中的影片信息、海报与评分来自公开数据源，仅用于展示与学习；请通过合法渠道观看影视内容。

    本应用为界面演示版本，不提供任何影视资源下载或在线播放服务。
    """
}
