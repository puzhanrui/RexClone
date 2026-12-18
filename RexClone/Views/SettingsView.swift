import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var iCloudSyncing = true
    @State private var traktConnected = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("设置")
                        .font(.rex(34, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 12)

                    storageCard

                    HStack(spacing: 12) {
                        statusCard(
                            icon: "icloud.fill",
                            tint: Color(hex: 0x3AA0F0),
                            title: "iCloud 同步",
                            status: iCloudSyncing ? "正常" : "未开启"
                        ) {
                            iCloudSyncing.toggle()
                            showToast(iCloudSyncing ? "iCloud 同步已开启" : "iCloud 同步已关闭")
                        }

                        statusCard(
                            icon: "checkmark.seal.fill",
                            tint: Color(hex: 0x8B6CF5),
                            title: "Trakt",
                            status: traktConnected ? "已登录" : "未登录"
                        ) {
                            traktConnected.toggle()
                            showToast(traktConnected ? "Trakt 已连接（演示）" : "Trakt 已断开")
                        }
                    }

                    proCard

                    Text("让影片发现、观看记录和媒体资源，在 Rex 相遇。")
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)

                    Button {
                        router.push(.proPlan)
                    } label: {
                        Text("查看 PRO 计划")
                            .font(.rex(14.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(
                                Capsule().fill(Color.white.opacity(0.7))
                            )
                            .overlay(
                                Capsule().stroke(Color.black.opacity(0.05), lineWidth: 1)
                            )
                    }
                    .buttonStyle(RexPressStyle())

                    playbackCard

                    settingsGroup(title: "使用偏好", rows: [
                        SettingsRowModel(symbol: "internaldrive", title: "数据与资源", detail: "12.9 MB", route: .dataResources),
                        SettingsRowModel(symbol: "square.grid.2x2", title: "模块", detail: "8", route: .modulesSettings),
                        SettingsRowModel(symbol: "paintpalette", title: "外观与交互", detail: nil, route: .appearance)
                    ])

                    settingsGroup(title: "服务", rows: [
                        SettingsRowModel(symbol: "bell.badge", title: "剧集提醒", detail: "已开启", route: .notifications),
                        SettingsRowModel(symbol: "arrow.triangle.swap", title: "反向代理", detail: "未配置", route: .proxy),
                        SettingsRowModel(symbol: "server.rack", title: "自建服务订阅", detail: nil, route: .selfHosted)
                    ])

                    settingsGroup(title: "应用", rows: [
                        SettingsRowModel(symbol: "star.circle", title: "PRO 与授权", detail: nil, route: .proPlan),
                        SettingsRowModel(symbol: "gift", title: "礼物", detail: nil, route: .gift),
                        SettingsRowModel(symbol: "bubble.left.and.bubble.right", title: "反馈与改进", detail: nil, route: .feedback),
                        SettingsRowModel(symbol: "info.circle", title: "重新认识 Rex", detail: nil, route: .about)
                    ])

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 110)
                }
            }
        }
    }

    // MARK: - Storage

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("空间占用")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text("12.9 MB")
                    .font(.rex(14, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
            }

            GeometryReader { geo in
                HStack(spacing: 3) {
                    Capsule().fill(Color(hex: 0x5B8DFF)).frame(width: geo.size.width * 0.26)
                    Capsule().fill(Color(hex: 0x6ED3B0)).frame(width: geo.size.width * 0.17)
                    Capsule().fill(Color(hex: 0xF2B36B)).frame(width: geo.size.width * 0.20)
                    Capsule().fill(Color(hex: 0xE88C9B)).frame(width: geo.size.width * 0.13)
                    Capsule().fill(Color(hex: 0xB59BF0)).frame(width: geo.size.width * 0.10)
                    Capsule().fill(Color(hex: 0x8FD0E8)).frame(width: geo.size.width * 0.08)
                }
            }
            .frame(height: 12)

            HStack(spacing: 12) {
                legend(title: "视频", color: Color(hex: 0x5B8DFF))
                legend(title: "图片", color: Color(hex: 0x6ED3B0))
                legend(title: "资源库", color: Color(hex: 0xF2B36B))
                legend(title: "下载", color: Color(hex: 0xE88C9B))
                legend(title: "其他", color: Color(hex: 0xB59BF0))
                legend(title: "AI 模型", color: Color(hex: 0x8FD0E8))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.7))
        )
    }

    private func legend(title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.rex(10.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - Status cards

    private func statusCard(icon: String, tint: Color, title: String, status: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tint.opacity(0.14))
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(tint)
                    }
                    .frame(width: 34, height: 34)
                    Spacer()
                }
                Text(title)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(status)
                    .font(.rex(11.5, .medium))
                    .foregroundColor(status == "正常" || status == "已登录" ? Color(hex: 0x3BA578) : RexTheme.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - PRO card

    private var proCard: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(hex: 0x2F6BFF))
                RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 28)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("认识 Rex PRO")
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("解锁更多播放与发现能力")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            }

            Spacer()

            Button {
                router.push(.proPlan)
            } label: {
                Text("了解更多")
                    .font(.rex(13, .semibold))
                    .foregroundColor(RexTheme.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.7))
        )
    }

    // MARK: - Playback

    private var playbackCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("播放体验")
                .font(.rex(17, .bold))
                .foregroundColor(RexTheme.textPrimary)

            HStack(spacing: 10) {
                playbackTile(symbol: "play.rectangle.fill", title: "播放", tint: Color(hex: 0x5B8DFF), route: .playbackSettings)
                playbackTile(symbol: "waveform", title: "音画", tint: Color(hex: 0xE8889C), route: .audioVideo)
                playbackTile(symbol: "hand.tap.fill", title: "操控", tint: Color(hex: 0xE8A56B), route: .controls)
                playbackTile(symbol: "captions.bubble.fill", title: "AI 字幕", tint: Color(hex: 0x8B7BE8), route: .aiSubtitles)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.7))
        )
    }

    private func playbackTile(symbol: String, title: String, tint: Color, route: RexRoute) -> some View {
        Button {
            router.push(route)
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    Circle().fill(tint.opacity(0.15))
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 38, height: 38)
                Text(title)
                    .font(.rex(11.5, .medium))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - Grouped rows

    private func settingsGroup(title: String, rows: [SettingsRowModel]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.leading, 6)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                    Button {
                        router.push(row.route)
                    } label: {
                        RexInfoRow(symbol: row.symbol, title: row.title, detail: row.detail)
                    }
                    .buttonStyle(.plain)

                    if idx < rows.count - 1 {
                        RexDivider().padding(.leading, 44)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

struct SettingsRowModel: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String?
    let route: RexRoute
}
