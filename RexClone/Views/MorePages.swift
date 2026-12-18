import SwiftUI

// MARK: - Library groups

struct LibraryGroupsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared
    @State private var toast: String?
    @State private var customGroups: [String] = []

    private let moduleGroupCount = RexCatalog.modules.count

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "资源库分组")

                    groupCard(title: "网盘", symbol: "cloud.fill", count: store.resources.filter { $0.kind.category == .cloud }.count, names: store.resources.filter { $0.kind.category == .cloud }.map { $0.name })
                    groupCard(title: "媒体服务器", symbol: "play.tv.fill", count: store.resources.filter { $0.kind.category == .mediaServer }.count, names: store.resources.filter { $0.kind.category == .mediaServer }.map { $0.name })
                    groupCard(title: "音乐", symbol: "music.note", count: store.resources.filter { $0.kind.category == .music }.count, names: store.resources.filter { $0.kind.category == .music }.map { $0.name })
                    groupCard(title: "模块", symbol: "square.grid.2x2.fill", count: moduleGroupCount, names: [])

                    ForEach(Array(customGroups.enumerated()), id: \.offset) { idx, name in
                        HStack(spacing: 12) {
                            Image(systemName: "folder")
                                .foregroundColor(RexTheme.accent)
                            Text(name)
                                .font(.rex(15, .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            Button {
                                customGroups.remove(at: idx)
                                showToast("已删除 \(name)")
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Color(hex: 0xE8687A))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.7)))
                    }

                    Text("拖动排序；隐藏的分组不会出现在资源库。自定义分组删除后，内容会回到默认分组。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)

                    Button {
                        let next = "新分组 \(customGroups.count + 1)"
                        customGroups.append(next)
                        showToast("已添加 \(next)")
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus")
                            Text("新分组")
                        }
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.7)))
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
    }

    private func groupCard(title: String, symbol: String, count: Int, names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.accent.opacity(0.14)))
                Text(title)
                    .font(.rex(15.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text("\(count)")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            if !names.isEmpty {
                Text(names.joined(separator: " · "))
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.7)))
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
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
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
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
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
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
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))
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
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.8)))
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

// MARK: - PRO plan

struct ProPlanView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var toast: String?

    private let benefits: [(String, String)] = [
        ("sparkles", "高级播放内核"),
        ("wand.and.stars", "HDR 与画质增强"),
        ("icloud", "多设备环境同步"),
        ("bell.badge", "剧集入库推送"),
        ("square.stack.3d.up", "无限资源库与模块")
    ]

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "认识 Rex PRO")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("让影片发现、观看记录和媒体资源，在 Rex 相遇。")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("开通 PRO，解锁完整播放内核与跨设备体验。")
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(spacing: 0) {
                        ForEach(Array(benefits.enumerated()), id: \.offset) { idx, item in
                            HStack(spacing: 12) {
                                Image(systemName: item.0)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(RexTheme.accent)
                                    .frame(width: 30, height: 30)
                                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(RexTheme.accent.opacity(0.12)))
                                Text(item.1)
                                    .font(.rex(14.5, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                Spacer()
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(RexTheme.accent)
                            }
                            .padding(.vertical, 10)
                            if idx < benefits.count - 1 { RexDivider() }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    Button {
                        showToast("PRO 计划（演示）")
                    } label: {
                        Text("查看 PRO 计划")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.accent))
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
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Gift

struct GiftView: View {
    @State private var code = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "礼物")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("礼物")
                            .font(.rex(22, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("收到朋友赠送的兑换码？在这里输入即可兑换。")
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    TextField("输入兑换码", text: $code)
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))

                    Button {
                        toast = code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "请输入兑换码" : "兑换成功（演示）"
                    } label: {
                        Text("兑换")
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
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))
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
