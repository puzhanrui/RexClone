import SwiftUI

// MARK: - Library groups

struct LibraryGroupsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared
    @ObservedObject private var subStore = RexSubscriptionStore.shared
    @State private var expandedGroups: Set<String> = []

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
            case .cat: symbol = "pawprint.fill"
            case .device: symbol = "folder.fill"
            }
            result.append(LibraryGroupEntry(
                key: category.rawValue,
                title: category.rawValue,
                symbol: symbol,
                count: items.count,
                names: items.map { $0.name },
                items: items.map {
                    LibraryGroupItem(
                        key: $0.id.uuidString,
                        title: $0.name,
                        subtitle: $0.kind == .catSource ? ($0.catStatus == .verified ? "MD5 已校验" : "猫源") : $0.displayAddress,
                        initial: $0.kind == .catSource ? ($0.name.first.map { String($0) } ?? "猫") : nil,
                        palette: $0.kind == .catSource ? LibraryGroupItem.catPalette($0.address) : nil,
                        symbol: $0.kind == .catSource ? nil : "square.grid.2x2.fill"
                    )
                }
            ))
        }
        let enabledWidgets = subStore.allWidgets
            .map { $0.widget }
            .filter { subStore.isEnabled($0) }
        if !enabledWidgets.isEmpty {
            let ordered = subStore.orderedWidgets(enabledWidgets)
            result.append(LibraryGroupEntry(
                key: "模块",
                title: "模块",
                symbol: "square.grid.2x2.fill",
                count: ordered.count,
                names: [],
                items: ordered.map {
                    LibraryGroupItem(
                        key: $0.url,
                        title: $0.title,
                        subtitle: $0.summary,
                        initial: nil,
                        palette: nil,
                        symbol: "square.grid.2x2.fill"
                    )
                }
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

                    Text("点分组可展开单独开关每个猫源 / 模块 / 资源；整组开关可一次隐藏该分组。已关闭的条目不会出现在资源库，数据仍保留。")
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
        let expanded = expandedGroups.contains(group.key)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if expanded { expandedGroups.remove(group.key) }
                        else { expandedGroups.insert(group.key) }
                    }
                } label: {
                    HStack(spacing: 10) {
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

                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                }
                .buttonStyle(.plain)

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

            if expanded {
                Divider()
                    .background(RexTheme.separator)
                    .padding(.horizontal, 14)
                VStack(spacing: 0) {
                    ForEach(Array(group.items.enumerated()), id: \.element.key) { index, item in
                        itemRow(item, isLast: index == group.items.count - 1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func itemRow(_ item: LibraryGroupItem, isLast: Bool) -> some View {
        let visible = store.isItemVisible(item.key)
        let iconSize: CGFloat = 30
        return HStack(spacing: 10) {
            if let initial = item.initial, let palette = item.palette {
                ZStack {
                    RoundedRectangle(cornerRadius: iconSize * 0.31, style: .continuous)
                        .fill(LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text(initial)
                        .font(.rex(iconSize * 0.42, .bold))
                        .foregroundColor(.white)
                }
                .frame(width: iconSize, height: iconSize)
                .opacity(visible ? 1 : 0.55)
            } else if let symbol = item.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: iconSize, height: iconSize)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(RexTheme.accent.opacity(0.14)))
                    .opacity(visible ? 1 : 0.55)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.rex(13.5, .medium))
                    .foregroundColor(visible ? RexTheme.textPrimary : RexTheme.textTertiary)
                    .lineLimit(1)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            Toggle(isOn: Binding(
                get: { visible },
                set: { newValue in
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.setItemVisible(item.key, visible: newValue)
                    }
                }
            )) { EmptyView() }
            .labelsHidden()
            .tint(Color(hex: 0x34C759))
        }
        .padding(.vertical, 10)
        .padding(.leading, 4)
        .overlay(alignment: .bottom) {
            if !isLast {
                Divider()
                    .background(RexTheme.separator)
                    .padding(.leading, 44)
                    .padding(.trailing, 2)
            }
        }
    }
}

private struct LibraryGroupEntry: Identifiable {
    let key: String
    let title: String
    let symbol: String
    let count: Int
    let names: [String]
    var items: [LibraryGroupItem] = []
    var id: String { key }
}

private struct LibraryGroupItem: Identifiable {
    let key: String
    let title: String
    let subtitle: String?
    let initial: String?
    let palette: [Color]?
    let symbol: String?
    var id: String { key }

    /// 按地址稳定哈希选一套渐变色板，与资源库猫源卡片保持一致。
    static func catPalette(_ address: String) -> [Color] {
        let palettes: [[Color]] = [
            [Color(hex: 0x8B6CFF), Color(hex: 0x7A5CF0), Color(hex: 0xFF5CA8)],
            [Color(hex: 0x2C8CFF), Color(hex: 0x5C6BF5), Color(hex: 0x8B5CF0)],
            [Color(hex: 0x2EC4A6), Color(hex: 0x2E9BE0), Color(hex: 0x4E7BF0)],
            [Color(hex: 0xFF8A5B), Color(hex: 0xE86A7A), Color(hex: 0xC85CF0)],
            [Color(hex: 0x5BC98A), Color(hex: 0x29B58C), Color(hex: 0x2E9FB8)]
        ]
        var hash: UInt64 = 5381
        for byte in address.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palettes[Int(hash % UInt64(palettes.count))]
    }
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
