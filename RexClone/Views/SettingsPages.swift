import SwiftUI
import UIKit

// MARK: - PRO

struct ProView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var plan: String = "yearly"
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    RexNavHeader(title: "Rex PRO")

                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(.white)
                        Text("让影片发现、观看记录和媒体资源，在 Rex 相遇。")
                            .font(.rex(20, .bold))
                            .foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("解锁多环境同步、无限模块与更懂你的推荐。")
                            .font(.rex(13, .regular))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0x6E56E8), Color(hex: 0xB05CE0)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )

                    planCard(
                        id: "monthly",
                        title: "月度计划",
                        price: "¥18",
                        unit: "/ 月",
                        note: "按月自动续订，随时取消"
                    )
                    planCard(
                        id: "yearly",
                        title: "年度计划",
                        price: "¥128",
                        unit: "/ 年",
                        note: "折合 ¥10.7 / 月，最受欢迎"
                    )

                    Button {
                        toast = "演示版本：未接入真实支付"
                    } label: {
                        Text("查看 PRO 计划")
                            .font(.rex(16, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Color(hex: 0x14141A)))
                    }
                    .buttonStyle(RexPressStyle())

                    VStack(alignment: .leading, spacing: 10) {
                        Text("包含内容")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        RexInfoRow(symbol: "icloud", title: "iCloud 同步全部环境")
                        RexDivider()
                        RexInfoRow(symbol: "square.grid.2x2", title: "无限模块数量")
                        RexDivider()
                        RexInfoRow(symbol: "wand.and.stars", title: "更懂你的影片推荐")
                        RexDivider()
                        RexInfoRow(symbol: "captions.bubble", title: "AI 字幕增强")
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
    }

    private func planCard(id: String, title: String, price: String, unit: String, note: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { plan = id }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(note)
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(price)
                        .font(.rexRounded(22, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(unit)
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Image(systemName: plan == id ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(plan == id ? RexTheme.accent : RexTheme.textTertiary)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(plan == id ? 0.86 : 0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(plan == id ? RexTheme.accent.opacity(0.5) : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Playback settings

struct PlaybackSettingsView: View {
    @State private var autoPlay = true
    @State private var hardwareDecode = true
    @State private var gestureSeek = true
    @State private var autoSubtitle = false
    @State private var subtitleLanguage = 0

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "播放体验")

                    group {
                        RexToggleRow(title: "自动连播", subtitle: "当前集结束后自动播放下一集", isOn: $autoPlay)
                        RexDivider()
                        RexToggleRow(title: "硬件解码", subtitle: "优先使用系统硬解，降低耗电", isOn: $hardwareDecode)
                    }

                    group {
                        RexToggleRow(title: "手势快进", subtitle: "左右滑动调整播放进度", isOn: $gestureSeek)
                        RexDivider()
                        RexToggleRow(title: "自动加载字幕", subtitle: "优先加载同语言字幕", isOn: $autoSubtitle)
                    }

                    group {
                        HStack {
                            Text("首选字幕语言")
                                .font(.rex(15, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $subtitleLanguage) {
                                Text("简体中文").tag(0)
                                Text("English").tag(1)
                                Text("不加载").tag(2)
                            }
                            .pickerStyle(.menu)
                            .accentColor(RexTheme.accent)
                        }
                        .padding(.vertical, 10)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}

// MARK: - Appearance

struct AppearanceView: View {
    @State private var theme = 0
    @State private var posterLanguage = 0
    @State private var logoLanguage = 0
    @State private var metadataLanguage = 0
    @State private var reduceMotion = false

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "外观与交互")

                    VStack(alignment: .leading, spacing: 10) {
                        Text("主题")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        HStack(spacing: 10) {
                            themeTile(title: "浅色", selected: theme == 0) { theme = 0 }
                            themeTile(title: "深色", selected: theme == 1) { theme = 1 }
                            themeTile(title: "跟随系统", selected: theme == 2) { theme = 2 }
                        }
                    }

                    group {
                        pickerRow(title: "海报语言", selection: $posterLanguage, options: ["跟随元数据语言", "影片原语言", "简体中文", "English"])
                        RexDivider()
                        pickerRow(title: "Logo 语言", selection: $logoLanguage, options: ["跟随元数据语言", "影片原语言", "简体中文"])
                        RexDivider()
                        pickerRow(title: "元数据语言偏好", selection: $metadataLanguage, options: ["跟随系统", "简体中文", "English"])
                    }

                    group {
                        RexToggleRow(title: "减弱动态效果", subtitle: "关闭页面与卡片动画", isOn: $reduceMotion)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private func themeTile(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(title == "深色" ? Color(hex: 0x1B1B22) : Color(hex: 0xF7F5FC))
                    .frame(height: 64)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selected ? RexTheme.accent : Color.black.opacity(0.06), lineWidth: selected ? 2 : 1)
                    )
                Text(title)
                    .font(.rex(12, .medium))
                    .foregroundColor(selected ? RexTheme.textPrimary : RexTheme.textSecondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(selected ? 0.85 : 0.5)))
        }
        .buttonStyle(.plain)
    }

    private func pickerRow(title: String, selection: Binding<Int>, options: [String]) -> some View {
        HStack {
            Text(title)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            Picker(title, selection: selection) {
                ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                    Text(opt).tag(idx)
                }
            }
            .pickerStyle(.menu)
            .accentColor(RexTheme.accent)
        }
        .padding(.vertical, 10)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}

// MARK: - Data & resources

struct DataResourcesView: View {
    @State private var autoClean = true
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "数据与资源")

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("空间占用")
                                .font(.rex(17, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            Text("12.9 MB")
                                .font(.rex(13, .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        storageRow(title: "视频", value: "3.9 MB", progress: 0.30, color: Color(hex: 0x5B8DFF))
                        storageRow(title: "图片", value: "2.5 MB", progress: 0.19, color: Color(hex: 0x6ED3B0))
                        storageRow(title: "资源库", value: "3.1 MB", progress: 0.24, color: Color(hex: 0xF2B36B))
                        storageRow(title: "下载", value: "1.9 MB", progress: 0.15, color: Color(hex: 0xE88C9B))
                        storageRow(title: "其他", value: "1.5 MB", progress: 0.12, color: Color(hex: 0xB59BF0))
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(spacing: 0) {
                        RexToggleRow(title: "自动清理缓存", subtitle: "缓存超过 200 MB 时自动清理", isOn: $autoClean)
                        RexDivider()
                        Button {
                            toast = "缓存已清理"
                        } label: {
                            RexInfoRow(symbol: "trash", title: "清理缓存", detail: "2.1 MB", tint: Color(hex: 0xE8687A))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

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

    private func storageRow(title: String, value: String, progress: Double, color: Color) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                    .font(.rex(13, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text(value)
                    .font(.rex(11.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.05))
                    Capsule().fill(color).frame(width: max(6, geo.size.width * progress))
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - Modules settings

struct ModulesSettingsView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var enabled: Set<String> = Set(RexCatalog.modules.map { $0.id })

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "模块")

                    VStack(spacing: 0) {
                        ForEach(RexCatalog.modules) { module in
                            Button {
                                router.push(.module(module.id))
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(hex: 0xF0F0F4))
                                        Image(systemName: module.symbol)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(Color(hex: module.tintHex))
                                    }
                                    .frame(width: 34, height: 34)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(module.name)
                                            .font(.rex(14.5, .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                        Text("\(module.version) · \(module.subtitle)")
                                            .font(.rex(11, .regular))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        if enabled.contains(module.id) {
                                            enabled.remove(module.id)
                                        } else {
                                            enabled.insert(module.id)
                                        }
                                    } label: {
                                        Image(systemName: enabled.contains(module.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(enabled.contains(module.id) ? RexTheme.accent : RexTheme.textTertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)

                            if module.id != RexCatalog.modules.last?.id {
                                RexDivider().padding(.leading, 46)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Notifications

struct NotificationsView: View {
    @State private var newEpisode = true
    @State private var airingReminder = true
    @State private var watchlistUpdate = false
    @State private var quietHours = true

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "剧集提醒")

                    VStack(spacing: 0) {
                        RexToggleRow(title: "新剧集更新", subtitle: "追剧中的剧集更新时提醒", isOn: $newEpisode)
                        RexDivider()
                        RexToggleRow(title: "播出时间提醒", subtitle: "开播前 15 分钟提醒", isOn: $airingReminder)
                        RexDivider()
                        RexToggleRow(title: "待看变动", subtitle: "待看列表中的内容有更新时提醒", isOn: $watchlistUpdate)
                        RexDivider()
                        RexToggleRow(title: "勿扰时段", subtitle: "23:00 - 08:00 不发送提醒", isOn: $quietHours)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Proxy

struct ProxyView: View {
    @State private var useProxy = false
    @State private var host = ""
    @State private var port = ""

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "反向代理")

                    VStack(spacing: 0) {
                        RexToggleRow(title: "启用反向代理", subtitle: "媒体请求通过自定义代理转发", isOn: $useProxy)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("代理地址")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("例如 https://proxy.example.com", text: $host)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))

                        Text("端口")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("8080", text: $port)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .keyboardType(.numberPad)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))
                    .opacity(useProxy ? 1 : 0.5)

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - About

struct AboutView: View {
    @EnvironmentObject private var router: RexRouter

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "关于 Rex")

                    VStack(spacing: 12) {
                        ZStack {
                            Circle().fill(Color(hex: 0x2F6BFF))
                            RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 64)
                        }
                        .frame(width: 84, height: 84)

                        Text("Rex")
                            .font(.rex(24, .bold))
                            .foregroundColor(RexTheme.textPrimary)

                        Text("版本 1.0.0 (1)")
                            .font(.rex(12.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)

                        Text("播放、发现与记录，都在这一个地方。")
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                    VStack(spacing: 0) {
                        Button {
                            router.push(.feedback)
                        } label: {
                            RexInfoRow(symbol: "bubble.left.and.bubble.right", title: "反馈与改进")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        RexInfoRow(symbol: "doc.text", title: "隐私协议")
                        RexDivider()
                        RexInfoRow(symbol: "doc.text", title: "使用条款")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Feedback

struct FeedbackView: View {
    @State private var text = ""
    @State private var contact = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "反馈与改进")

                    VStack(alignment: .leading, spacing: 10) {
                        Text("你的想法")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextEditor(text: $text)
                            .font(.rex(14, .regular))
                            .foregroundColor(RexTheme.textPrimary)
                            .frame(height: 140)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))

                        Text("联系方式（选填）")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("邮箱 / 微信", text: $contact)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    Button {
                        toast = text.isEmpty ? "请先写下你的想法" : "感谢反馈，我们会认真阅读"
                    } label: {
                        Text("提交反馈")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Color(hex: 0x14141A)))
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

// MARK: - Gift

struct GiftView: View {
    @State private var toast: String?
    private let giftCodes = ["REX-2026-WELCOME", "REX-FRIENDS-7DAYS", "REX-ANNUAL-30OFF"]

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "礼物")

                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(RexTheme.accent)
                        Text("兑换礼物码")
                            .font(.rex(18, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("输入朋友分享的礼物码，领取 PRO 体验或优惠。")
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("可用礼物码")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        ForEach(giftCodes, id: \.self) { code in
                            Button {
                                UIPasteboard.general.string = code
                                toast = "已复制 \(code)"
                            } label: {
                                HStack {
                                    Text(code)
                                        .font(.rex(13.5, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Spacer()
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.72)))
                            }
                            .buttonStyle(.plain)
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

// MARK: - Stats

struct StatsView: View {
    @EnvironmentObject private var router: RexRouter

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "观看统计")

                    RexSectionHeader(title: "本月", subtitle: "2026 年 12 月")

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("0.0")
                                .font(.rexRounded(34, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("小时")
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        Text("观看时长")
                            .font(.rex(12, .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        HStack(spacing: 18) {
                            statItem("0", "部电影")
                            statItem("0", "集剧集")
                            statItem("0", "部动画")
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("近 7 天")
                            .font(.rex(15, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        HeatWeek()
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

    private func statItem(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.rex(16, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text(label)
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
    }
}

struct HeatWeek: View {
    private let labels = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(labels.enumerated()), id: \.offset) { idx, day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(hex: 0xE8E8EE))
                        .frame(height: 44)
                    Text(day)
                        .font(.rex(10.5, .medium))
                        .foregroundColor(RexTheme.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
