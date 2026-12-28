import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shared settings components

struct RexSettingsGroup<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }
}

struct RexSettingsPickerRow: View {
    let title: String
    let options: [String]
    @Binding var selection: Int

    var body: some View {
        HStack {
            Text(title)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            Picker(title, selection: $selection) {
                ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                    Text(opt).tag(idx)
                }
            }
            .pickerStyle(.menu)
            .accentColor(RexTheme.accent)
        }
        .padding(.vertical, 10)
    }
}

/// 设置页数值步进行：左侧标题，右侧「当前值 + −/+ 步进器」，与播放页弹幕抽屉一致。
struct RexSettingsStepperRow: View {
    let title: String
    let valueText: String
    let canMinus: Bool
    let canPlus: Bool
    let onMinus: () -> Void
    let onPlus: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
            Spacer(minLength: 8)
            Text(valueText)
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundColor(RexTheme.textSecondary)
            HStack(spacing: 0) {
                stepperButton("minus", enabled: canMinus, action: onMinus)
                Rectangle()
                    .fill(RexTheme.textTertiary.opacity(0.25))
                    .frame(width: 1, height: 15)
                stepperButton("plus", enabled: canPlus, action: onPlus)
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(RexTheme.textTertiary.opacity(0.14), lineWidth: 0.8)
            )
        }
        .padding(.vertical, 10)
    }

    private func stepperButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary.opacity(enabled ? 1 : 0.28))
                .frame(width: 34, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct RexRadioRow: View {
    let title: String
    let subtitle: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(selected ? RexTheme.accent : RexTheme.textTertiary)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RexSettingsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.rex(11.5, .regular))
            .foregroundColor(RexTheme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}

struct RexSettingsSectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.rex(13, .semibold))
            .foregroundColor(RexTheme.textSecondary)
            .padding(.leading, 6)
    }
}

// MARK: - Playback settings

struct PlaybackSettingsView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var kernel = 0
    @ObservedObject private var playerSettings = RexPlayerSettings.shared
    @State private var startDirection = 0
    @State private var fitMode = 0
    @State private var adjustBrightness = false
    @State private var hdrDynamic = 0
    @State private var hdrEnhance = 0
    @State private var audioLanguage = 0
    @State private var sdrToHdr = false
    @State private var hdrToSdr = false
    @State private var prebufferLocal = false
    @State private var wifiBuffer = 0
    @State private var cellularBuffer = 0
    @State private var clearOnClose = false
    @State private var nextPreload = 0
    @State private var detailPreload = false
    @State private var playFromStart = false
    @State private var preciseSeek = false
    @State private var seekStep = 1
    @State private var showRemaining = 0
    @State private var showSourceInfo = false
    @State private var progressPreview = false
    @State private var serverPreprocess = false
    @State private var skipMethod = 0
    @State private var skipReminder = 1
    @State private var keepSkipButton = false
    @State private var filterEmbyChapters = false
    @State private var screenKeywords = false
    @State private var backgroundAudio = false
    @State private var autoResume = false
    @State private var autoPiP = false
    @State private var subtitleLanguage = 0
    @State private var subtitleHdr = false
    @State private var ignoreAssStyle = false

    private func bind<T>(_ keyPath: ReferenceWritableKeyPath<RexPlayerSettings, T>) -> Binding<T> {
        Binding(get: { playerSettings[keyPath: keyPath] }, set: { playerSettings[keyPath: keyPath] = $0 })
    }

    private var enabledDanmakuCount: Int {
        playerSettings.danmakuSources.filter { $0.isEnabled && !$0.trimmedAddress.isEmpty }.count
    }

    private var totalDanmakuCount: Int {
        playerSettings.danmakuSources.count
    }

    private let kernels: [(String, String)] = [
        ("内核 1.0", "使用 App 自带播放内核，支持音轨 AI 识别字幕，字幕、弹幕、画质增强和播放控制更完整，推荐默认使用。"),
        ("内核 2.0", "新一代直通引擎：原生 HDR 与多声道音频、更快的拖动响应；异常时自动回退 App 内核。"),
        ("实验内核 Beta", "仅在需要天空声道时优先尝试；不支持音轨 AI 识别字幕，异常时回退到上次选择的 App 或系统内核。")
    ]

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "设置")

                    RexSettingsSectionTitle(text: "内核")

                    RexSettingsGroup {
                        ForEach(Array(kernels.enumerated()), id: \.offset) { idx, item in
                            RexRadioRow(title: item.0, subtitle: item.1, selected: kernel == idx) {
                                kernel = idx
                            }
                            if idx < kernels.count - 1 { RexDivider() }
                        }
                    }

                    RexSettingsNote(text: "不同播放内核对起播速度、格式兼容性和字幕能力的表现不同，切换后重新进入播放器生效。ISO/BDMV 原盘会自动使用 App 内核，以保证原盘结构和多版本播放正常。")

                    RexSettingsSectionTitle(text: "画面")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "视频起播方向", options: ["自适应", "跟随系统"], selection: $startDirection)
                        RexDivider()
                        RexSettingsPickerRow(title: "画面适配方式", options: ["适应屏幕", "填充屏幕", "拉伸"], selection: bind(\.fitMode))
                        RexDivider()
                        RexToggleRow(title: "单独调整播放亮度", isOn: bind(\.adjustBrightness))
                        RexDivider()
                        RexSettingsPickerRow(title: "HDR 动态映射", options: ["自动", "开启", "关闭"], selection: $hdrDynamic)
                        RexDivider()
                        RexSettingsPickerRow(title: "HDR 增强层", options: ["自动", "开启", "关闭"], selection: $hdrEnhance)
                    }

                    RexSettingsNote(text: "自动：设备过热、开启低电量模式或屏幕不支持 HDR 时播放兼容画面。开启：优先以 HDR 方式播放。关闭：始终播放兼容画面。")

                    RexSettingsSectionTitle(text: "音频")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "音频首选语言", options: ["媒体默认", "简体中文", "English", "日本語"], selection: $audioLanguage)
                    }

                    RexSettingsSectionTitle(text: "画质增强")

                    RexSettingsGroup {
                        RexToggleRow(title: "SDR 转 HDR", isOn: $sdrToHdr)
                        RexDivider()
                        RexToggleRow(title: "HDR 转 SDR", isOn: $hdrToSdr)
                    }

                    RexSettingsNote(text: "仅 HDR 屏幕的 iPhone / iPad 生效。转换可能增加耗电。")

                    RexSettingsSectionTitle(text: "播放")

                    RexSettingsGroup {
                        RexToggleRow(title: "预缓冲到本地文件", subtitle: "Beta", isOn: $prebufferLocal)
                        RexDivider()
                        RexSettingsPickerRow(title: "Wi-Fi 缓冲上限", options: ["1 GB", "2 GB", "4 GB"], selection: $wifiBuffer)
                        RexDivider()
                        RexSettingsPickerRow(title: "蜂窝网络缓冲上限", options: ["512 MB", "1 GB", "2 GB"], selection: $cellularBuffer)
                        RexDivider()
                        RexToggleRow(title: "关闭播放器时清空视频缓存", isOn: $clearOnClose)
                    }

                    RexSettingsNote(text: "上限是播放时预先缓冲的数据量，不是视频缓存的总大小。已播放的内容会保留，便于回看，存储空间不足时自动清理；也可开启“关闭播放器时清空视频缓存”。高码率影片频繁卡顿时，可适当提高上限。")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "下一集预加载", options: ["提前准备下一集", "始终开启"], selection: $nextPreload)
                        RexDivider()
                        RexToggleRow(title: "进入详情后预加载", isOn: $detailPreload)
                    }

                    RexSettingsNote(text: "本集缓冲完成后，提前加载下一集的部分内容，减少切换时的等待。在详情页选定资源后，先加载少量视频数据，减少起播等待。需要服务器支持。")

                    RexSettingsSectionTitle(text: "播放习惯")

                    RexSettingsGroup {
                        RexToggleRow(title: "自动播放下一集", isOn: bind(\.autoNextEpisode))
                        RexDivider()
                        RexToggleRow(title: "每次从头播放", isOn: bind(\.playFromStart))
                        RexDivider()
                        RexToggleRow(title: "精确定位进度", subtitle: "更准确地跳转到指定位置，跳转时可能需要多等片刻。", isOn: bind(\.preciseSeek))
                        RexDivider()
                        RexSettingsPickerRow(title: "显示剩余时长", options: ["关闭", "动态"], selection: bind(\.showRemaining))
                        RexDivider()
                        RexToggleRow(title: "起播时显示片源规格", subtitle: "开始播放后在左上角显示分辨率、范围、编码与音频。", isOn: bind(\.showSourceInfo))
                        RexDivider()
                        RexToggleRow(title: "进度预览", subtitle: "拖动时预览画面。", isOn: bind(\.progressPreview))
                    }

                    RexSettingsGroup {
                        RexToggleRow(title: "服务器预处理", subtitle: "开启后，会优先使用服务器预先处理好的缩略图进行展示。", isOn: $serverPreprocess)
                    }

                    RexSettingsSectionTitle(text: "弹幕")

                    RexSettingsGroup {
                        RexToggleRow(title: "启用弹幕", subtitle: "自动匹配并显示当前影片的弹幕，接口在下方「弹幕接口」里管理。", isOn: bind(\.danmakuEnabled))
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "显示区域",
                            valueText: "\(playerSettings.danmakuAreaPercent)%",
                            canMinus: playerSettings.danmakuAreaPercent > 20,
                            canPlus: playerSettings.danmakuAreaPercent < 100,
                            onMinus: { playerSettings.danmakuAreaPercent -= 10 },
                            onPlus: { playerSettings.danmakuAreaPercent += 10 }
                        )
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "弹幕密度",
                            valueText: "\(playerSettings.danmakuDensityPercent)%",
                            canMinus: playerSettings.danmakuDensityPercent > 20,
                            canPlus: playerSettings.danmakuDensityPercent < 100,
                            onMinus: { playerSettings.danmakuDensityPercent -= 10 },
                            onPlus: { playerSettings.danmakuDensityPercent += 10 }
                        )
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "不透明度",
                            valueText: "\(playerSettings.danmakuOpacityPercent)%",
                            canMinus: playerSettings.danmakuOpacityPercent > 40,
                            canPlus: playerSettings.danmakuOpacityPercent < 100,
                            onMinus: { playerSettings.danmakuOpacityPercent -= 10 },
                            onPlus: { playerSettings.danmakuOpacityPercent += 10 }
                        )
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "字体大小",
                            valueText: "\(playerSettings.danmakuFontPercent)%",
                            canMinus: playerSettings.danmakuFontPercent > 70,
                            canPlus: playerSettings.danmakuFontPercent < 150,
                            onMinus: { playerSettings.danmakuFontPercent -= 10 },
                            onPlus: { playerSettings.danmakuFontPercent += 10 }
                        )
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "弹幕延迟",
                            valueText: playerSettings.danmakuDelayText,
                            canMinus: playerSettings.danmakuDelay > RexPlayerSettings.danmakuDelayMin + 0.01,
                            canPlus: playerSettings.danmakuDelay < RexPlayerSettings.danmakuDelayMax - 0.01,
                            onMinus: { playerSettings.danmakuDelay -= 0.5 },
                            onPlus: { playerSettings.danmakuDelay += 0.5 }
                        )
                        RexDivider()
                        RexSettingsStepperRow(
                            title: "弹幕速度",
                            valueText: playerSettings.danmakuSpeedText,
                            canMinus: playerSettings.danmakuSpeedQuarter > 2,
                            canPlus: playerSettings.danmakuSpeedQuarter < 8,
                            onMinus: { playerSettings.danmakuSpeedQuarter -= 1 },
                            onPlus: { playerSettings.danmakuSpeedQuarter += 1 }
                        )
                        RexDivider()
                        Button {
                            router.push(.danmakuSources)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("弹幕接口")
                                        .font(.rex(15, .medium))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Text("已启用 \(enabledDanmakuCount)/\(totalDanmakuCount) 个 · 不依赖猫源")
                                        .font(.rex(11.5, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    RexSettingsNote(text: "App 默认内置 5 个弹弹play 兼容弹幕接口（danmu_api 服务），无需配置即可使用；可在「弹幕接口」里添加、删除或单独关闭。接口地址后附带 appId、appSecret 参数时会自动按官方规则签名。播放时点顶部「弹」按钮可打开弹幕设置面板（横屏从右侧滑出，列表可上下滑动）。")

                    RexSettingsSectionTitle(text: "来源")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "默认跳过方式", options: ["自动", "询问", "手动"], selection: $skipMethod)
                        RexDivider()
                        RexSettingsPickerRow(title: "跳过提醒", options: ["关闭", "10 秒前", "5 秒前"], selection: $skipReminder)
                        RexDivider()
                        RexToggleRow(title: "取消自动跳过后保留跳过按钮", isOn: $keepSkipButton)
                        RexDivider()
                        RexToggleRow(title: "智能过滤 Emby 章节", isOn: $filterEmbyChapters)
                        RexDivider()
                        RexToggleRow(title: "画面关键词智能识别", subtitle: "将在画面上检测设定的关键词，并跳过对应时间段。", isOn: $screenKeywords)
                    }

                    RexSettingsNote(text: "自动跳过片段时，按所选时间显示提醒。")

                    RexSettingsSectionTitle(text: "后台播放")

                    RexSettingsGroup {
                        RexToggleRow(title: "后台继续播放音频", isOn: bind(\.backgroundAudio))
                        RexDivider()
                        RexToggleRow(title: "后台恢复时自动播放", isOn: bind(\.autoResume))
                        RexDivider()
                        RexToggleRow(title: "自动开启画中画", isOn: bind(\.autoPiP))
                    }

                    RexSettingsNote(text: "系统设置中开启自动画中画后，向上轻扫返回桌面将以画中画模式继续。")

                    RexSettingsSectionTitle(text: "字幕")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "字幕首选语言", options: ["跟随系统", "简体中文", "English", "日本語"], selection: $subtitleLanguage)
                        RexDivider()
                        RexToggleRow(title: "启用字幕 HDR 效果", isOn: $subtitleHdr)
                        RexDivider()
                        RexToggleRow(title: "忽略特效字幕样式", isOn: $ignoreAssStyle)
                    }

                    RexSettingsNote(text: "普通字幕默认使用 App 样式，ASS 特效字幕默认保留原始效果。打开后特效字幕也会使用 App 样式。")

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Appearance

struct AppearanceView: View {
    @AppStorage(RexAppearance.storageKey) private var themeRaw = RexAppearance.light.rawValue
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
                            themeTile(title: "浅色", preview: Color(hex: 0xF7F5FC), selected: themeRaw == 0) { themeRaw = 0 }
                            themeTile(title: "深色", preview: Color(hex: 0x1B1B22), selected: themeRaw == 1) { themeRaw = 1 }
                            themeTile(title: "跟随系统", preview: Color(hex: 0x8E8A99), selected: themeRaw == 2) { themeRaw = 2 }
                        }
                        RexSettingsNote(text: "浅色与深色会立即切换「我的 / 资源库 / 搜索 / 设置」等页面的外观；发现首页与发现 Feed 为深色影院风格，始终保持深色。")
                    }

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "海报语言", options: ["跟随元数据语言", "影片原语言", "简体中文", "English"], selection: $posterLanguage)
                        RexDivider()
                        RexSettingsPickerRow(title: "Logo 语言", options: ["跟随元数据语言", "影片原语言", "简体中文"], selection: $logoLanguage)
                        RexDivider()
                        RexSettingsPickerRow(title: "元数据语言偏好", options: ["跟随系统", "简体中文", "English"], selection: $metadataLanguage)
                    }

                    RexSettingsGroup {
                        RexToggleRow(title: "减弱动态效果", subtitle: "关闭页面与卡片动画", isOn: $reduceMotion)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }

    private func themeTile(title: String, preview: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(preview)
                    .frame(height: 64)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selected ? RexTheme.accent : RexTheme.separator, lineWidth: selected ? 2 : 1)
                    )
                Text(title)
                    .font(.rex(12, .medium))
                    .foregroundColor(selected ? RexTheme.textPrimary : RexTheme.textSecondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(selected ? 0.85 : 0.5)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Data & resources

struct DataResourcesView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var showUnfinished = true
    @State private var metadataLanguage = 0
    @State private var logoLanguage = 0
    @State private var posterLanguage = 0
    @State private var aggregateLibraries = true
    @State private var keepAggregated = true
    @State private var preferCurrent = false
    @State private var colorRange = 0
    @State private var resolution = 0
    @State private var fileSize = 0
    @State private var bitRate = 0
    @State private var sortRule = 0
    @State private var toast: String?
    @State private var showSourcePicker = false
    @State private var tmdbConfigured = RexTMDBConfig.isConfigured
    @State private var tmdbImageProxy = RexTMDBConfig.imageProxyEnabled

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "数据与资源")

                    RexSettingsGroup {
                        RexToggleRow(title: "展示未更新的剧集", isOn: $showUnfinished)
                    }

                    RexSettingsNote(text: "看完当前有资源的最后一集后，仍在「继续观看」中保留这部剧和观看进度，方便随时找回，等待后续更新。")

                    RexSettingsSectionTitle(text: "语言")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "元数据语言偏好", options: ["系统默认", "简体中文", "English"], selection: $metadataLanguage)
                        RexDivider()
                        RexSettingsPickerRow(title: "Logo 语言", options: ["跟随元数据语言", "影片原语言", "简体中文", "English"], selection: $logoLanguage)
                        RexDivider()
                        RexSettingsPickerRow(title: "海报语言", options: ["跟随元数据语言", "影片原语言", "简体中文", "English"], selection: $posterLanguage)
                    }

                    RexSettingsSectionTitle(text: "资源聚合")

                    RexSettingsGroup {
                        RexToggleRow(title: "聚合有效资源库", isOn: $aggregateLibraries)
                        RexDivider()
                        RexToggleRow(title: "打开资源库后保持聚合", isOn: $keepAggregated)
                        RexDivider()
                        RexToggleRow(title: "浏览资源库时优先当前库", isOn: $preferCurrent)
                    }

                    RexSettingsNote(text: "聚合会把多个资源库的同一部影片合并展示；优先当前库会让当前资源库的条目排在前面。")

                    RexSettingsSectionTitle(text: "数据来源")

                    RexSettingsGroup {
                        Button {
                            router.push(.addResource)
                        } label: {
                            RexInfoRow(symbol: "square.stack.3d.up", title: "资源聚合（详情）", detail: "0/0")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showSourcePicker = true
                        } label: {
                            RexInfoRow(symbol: "magnifyingglass", title: "搜索来源", detail: "8/8")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("观看记录来源（演示）")
                        } label: {
                            RexInfoRow(symbol: "clock.arrow.circlepath", title: "观看记录来源", detail: "1/1")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("影片信息来源（演示）")
                        } label: {
                            RexInfoRow(symbol: "film", title: "影片信息来源", detail: "1/1")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("片段标记来源（演示）")
                        } label: {
                            RexInfoRow(symbol: "scissors", title: "片段标记来源", detail: "6/6")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("收藏数据来源（演示）")
                        } label: {
                            RexInfoRow(symbol: "star", title: "收藏数据来源", detail: "1/1")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            router.push(.stats)
                        } label: {
                            RexInfoRow(symbol: "chart.bar", title: "观影统计", detail: "1/1")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("待看来源（演示）")
                        } label: {
                            RexInfoRow(symbol: "bookmark", title: "待看来源", detail: "1/1")
                        }
                        .buttonStyle(.plain)
                    }

                    RexSettingsNote(text: "来源开关仅用于当前环境：默认环境")

                    RexSettingsSectionTitle(text: "内容加载")

                    RexSettingsGroup {
                        Button {
                            router.push(.tmdbSettings)
                        } label: {
                            RexInfoRow(symbol: "key", title: "自定义 TMDB API", detail: tmdbConfigured ? "已配置" : "未设置")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            let next = !tmdbImageProxy
                            tmdbImageProxy = next
                            RexTMDBConfig.setImageProxy(next)
                            showToast(next ? "TMDB 图片已改为通过代理加载" : "TMDB 图片已恢复直连")
                        } label: {
                            RexInfoRow(symbol: "photo", title: "图片加载修复", detail: tmdbImageProxy ? "已开启" : "自动")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("LRCLIB App ID（演示）")
                        } label: {
                            RexInfoRow(symbol: "textformat", title: "LRCLIB App ID", detail: "使用 Rex 默认值")
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            showToast("注册 LRCLIB App ID（演示）")
                        } label: {
                            RexInfoRow(symbol: "link", title: "注册 LRCLIB App ID", detail: nil)
                        }
                        .buttonStyle(.plain)
                    }

                    RexSettingsNote(text: "LRCLIB 是歌词查询服务，注册 App ID 后可提高歌词查询的稳定性与配额。")

                    RexSettingsSectionTitle(text: "选片资源排序")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "色彩范围", options: ["从大到小", "从小到大"], selection: $colorRange)
                        RexDivider()
                        RexSettingsPickerRow(title: "分辨率", options: ["从大到小", "从小到大"], selection: $resolution)
                        RexDivider()
                        RexSettingsPickerRow(title: "文件大小", options: ["从小到大", "从大到小"], selection: $fileSize)
                        RexDivider()
                        RexSettingsPickerRow(title: "视频码率", options: ["从大到小", "从小到大"], selection: $bitRate)
                        RexDivider()
                        RexSettingsPickerRow(title: "当前排序规则", options: ["自定义", "按分辨率优先", "按文件大小优先"], selection: $sortRule)
                    }

                    RexSettingsNote(text: "按所选优先级匹配资源，用于自动选片与播放地址选择。")

                    RexSettingsSectionTitle(text: "数据修复")

                    RexSettingsGroup {
                        Button {
                            showToast("待看封面已修复")
                        } label: {
                            RexInfoRow(symbol: "wrench.and.screwdriver", title: "修复待看封面", detail: nil)
                        }
                        .buttonStyle(.plain)
                    }

                    RexSettingsNote(text: "用于资源库变动后，待看封面错图或缺失的情况。修复仅在点击后运行，可随时取消。")

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .sheet(isPresented: $showSourcePicker) {
            SearchSourcePickerView()
        }
        .onAppear {
            tmdbConfigured = RexTMDBConfig.isConfigured
            tmdbImageProxy = RexTMDBConfig.imageProxyEnabled
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Modules settings

/// 用 UIKit 的 UIPanGestureRecognizer 接管行内横滑。
/// SwiftUI 的 DragGesture 挂在 ScrollView 里时，滚动视图的 pan 先识别就会把它取消，
/// 表现就是“有时滑得动、有时没反应”；UIKit 手势可以在识别前用 delegate 精确判定方向。
private struct RowPanGesture: UIViewRepresentable {
    let canBegin: (_ velocity: CGPoint, _ location: CGPoint) -> Bool
    let onBegan: () -> Void
    let onChanged: (_ translationX: CGFloat) -> Void
    let onEnded: (_ translationX: CGFloat, _ velocityX: CGFloat) -> Void
    let onCancelled: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handle(_:)))
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        context.coordinator.pan = pan
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: RowPanGesture
        weak var pan: UIPanGestureRecognizer?

        init(_ parent: RowPanGesture) {
            self.parent = parent
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let view = pan.view else { return false }
            return parent.canBegin(pan.velocity(in: view), pan.location(in: view))
        }

        /// 只允许与 ScrollView 的 pan 同时识别，横向拖动不会被纵向滚动取消；
        /// 页面右滑返回等其他手势仍按默认互斥，由各自的 shouldBegin 决定归属。
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            guard otherGestureRecognizer is UIPanGestureRecognizer else { return false }
            return otherGestureRecognizer.view is UIScrollView
        }

        @objc func handle(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let tx = gesture.translation(in: view).x
            let vx = gesture.velocity(in: view).x
            switch gesture.state {
            case .began:
                parent.onBegan()
            case .changed:
                parent.onChanged(tx)
            case .ended:
                parent.onEnded(tx, vx)
            case .cancelled, .failed:
                parent.onCancelled()
            default:
                break
            }
        }
    }
}

private struct SwipeToDeleteCard<Content: View>: View {
    let rowID: String
    @Binding var openRowID: String?
    let onDelete: () -> Void
    let onTap: () -> Void
    private let content: Content
    @State private var offset: CGFloat = 0
    @State private var startOffset: CGFloat = 0
    @State private var isDragging = false
    private let revealWidth: CGFloat = 84

    init(rowID: String,
         openRowID: Binding<String?>,
         onDelete: @escaping () -> Void,
         onTap: @escaping () -> Void = {},
         @ViewBuilder content: () -> Content) {
        self.rowID = rowID
        self._openRowID = openRowID
        self.onDelete = onDelete
        self.onTap = onTap
        self.content = content()
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { offset = 0 }
        startOffset = 0
    }

    /// 松手后按速度与当前位移决定吸附到展开还是收回。
    private func settle(velocityX: CGFloat) {
        isDragging = false
        let target: CGFloat
        if velocityX > 260 {
            target = 0
        } else if velocityX < -260 {
            target = -revealWidth
        } else {
            target = offset < -revealWidth * 0.5 ? -revealWidth : 0
        }
        withAnimation(.easeOut(duration: 0.2)) { offset = target }
        startOffset = target
        if target != 0 {
            if openRowID != rowID { openRowID = rowID }
        } else if openRowID == rowID {
            openRowID = nil
        }
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(role: .destructive) {
                close()
                if openRowID == rowID { openRowID = nil }
                onDelete()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .semibold))
                    Text("删除")
                        .font(.rex(11, .semibold))
                }
                .foregroundColor(.white)
                .frame(width: revealWidth - 8)
                .frame(maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(hex: 0xE8687A))
                )
            }
            .buttonStyle(.plain)
            .padding(.trailing, 4)
            .opacity(offset < -4 ? 1 : 0)
            .allowsHitTesting(offset < -4)

            content
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .offset(x: offset)
                .overlay(
                    RowPanGesture(
                        canBegin: { velocity, location in
                            let vx = velocity.x
                            let vy = velocity.y
                            guard abs(vx) > abs(vy) * 1.1, abs(vx) > 40 else { return false }
                            if vx > 0 {
                                // 关闭状态不接右滑；左边缘右滑交给页面返回手势
                                if offset == 0 { return false }
                                if location.x <= 60 { return false }
                            }
                            return true
                        },
                        onBegan: {
                            startOffset = offset
                            isDragging = true
                        },
                        onChanged: { tx in
                            offset = min(0, max(-revealWidth - 14, startOffset + tx))
                        },
                        onEnded: { _, vx in
                            guard isDragging else { return }
                            settle(velocityX: vx)
                        },
                        onCancelled: {
                            guard isDragging else { return }
                            isDragging = false
                            withAnimation(.easeOut(duration: 0.2)) { offset = startOffset }
                        }
                    )
                )
                .onTapGesture {
                    if offset < 0 {
                        close()
                        if openRowID == rowID { openRowID = nil }
                    } else if let open = openRowID, open != rowID {
                        openRowID = nil
                    } else {
                        onTap()
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onChange(of: openRowID) { newValue in
            // 别的行展开时，本行自动收回；拖动中的行不被打断
            if newValue != rowID, offset != 0, !isDragging {
                close()
            }
        }
    }
}

/// 设置 → 模块：只保留「模块订阅」与「猫源」两栏。
/// 顶部一个添加入口，粘贴链接后自动识别类型：猫源写入资源库，其余按订阅 JSON / 单模块解析。
struct ModulesSettingsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var subscriptionStore = RexSubscriptionStore.shared
    @ObservedObject private var resourceStore = RexResourceStore.shared

    @State private var moduleURL = ""
    @State private var moduleName = ""
    @State private var adding = false
    @State private var toast: String?
    @State private var openRowID: String?

    private var catResources: [RexResource] {
        resourceStore.resources.filter { $0.kind == .catSource }
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    navBar
                    addCard
                    subscriptionSection
                    catSection
                    Text("左滑可删除订阅或猫源 · 点按进入对应详情")
                        .font(.rex(10.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)
                        .padding(.top, 10)
                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .contentShape(Rectangle())
                .onTapGesture {
                    // 点击空白处收起已展开的删除按钮
                    if openRowID != nil { openRowID = nil }
                }
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
    }

    private var navBar: some View {
        HStack(spacing: 10) {
            Button {
                router.pop()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
            }
            .buttonStyle(.plain)

            Text("模块")
                .font(.rex(22, .bold))
                .foregroundColor(RexTheme.textPrimary)

            Spacer(minLength: 8)

            Text("\(subscriptionStore.subscriptions.count) 个订阅 · \(catResources.count) 个猫源")
                .font(.rex(12, .medium))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - 合并添加

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(RexTheme.accent.opacity(0.12))
                    Image(systemName: "link")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(RexTheme.accent)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("添加订阅 / 猫源")
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("一个入口，粘贴链接自动识别类型")
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            addField(
                symbol: "link",
                placeholder: "粘贴订阅地址或猫源链接",
                text: $moduleURL,
                trailing: nil
            )

            addField(
                symbol: "textformat",
                placeholder: "名称（猫源可填，留空自动识别）",
                text: $moduleName,
                trailing: AnyView(
                    Button {
                        addEntry()
                    } label: {
                        HStack(spacing: 4) {
                            if adding {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.65)
                                    .frame(width: 12, height: 12)
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text("添加")
                                .font(.rex(12.5, .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 13)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(adding)
                )
            )

            Text("支持订阅 JSON · /raw 单模块 · 猫源 index.js.md5")
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.top, 1)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.6), lineWidth: 1)
        )
        .shadow(color: Color(hex: 0x462878).opacity(0.06), radius: 14, y: 6)
        .padding(.top, 16)
    }

    private func addField(symbol: String, placeholder: String, text: Binding<String>, trailing: AnyView?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
                .frame(width: 16)

            ZStack(alignment: .leading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.rex(12.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
                TextField("", text: text)
                    .font(.rex(13, .regular))
                    .foregroundColor(RexTheme.textPrimary)
                    .tint(RexTheme.accent)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(symbol == "link" ? .URL : .default)
            }

            if let trailing = trailing {
                trailing
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, trailing == nil ? 12 : 5)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private func addEntry() {
        let raw = moduleURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let customName = moduleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !adding else { return }

        if CatSourceResolver.looksLikeCatSourceURL(raw) {
            let norm = CatSourceResolver.normalizedAddress(raw)
            if let existing = resourceStore.resources.first(where: {
                $0.kind == .catSource && CatSourceResolver.normalizedAddress($0.address) == norm
            }) {
                if !customName.isEmpty {
                    resourceStore.rename(existing, to: customName)
                }
                moduleURL = ""
                moduleName = ""
                showToast("该猫源已在列表中")
                return
            }
            let last = URL(string: raw)?.lastPathComponent ?? ""
            let presetName = CatSourceResolver.presets.first(where: { $0.url == raw })?.name
            let fallback = presetName ?? (last.isEmpty ? "猫源" : "猫源 \(last)")
            let name = customName.isEmpty ? fallback : customName
            guard let resource = resourceStore.add(name: name, kind: .catSource, address: raw, catStatus: .unchecked) else {
                showToast("猫源地址无效")
                return
            }
            moduleURL = ""
            moduleName = ""
            showToast("已添加猫源：\(name)，正在校验")
            Task { @MainActor in
                let result = await CatSourceResolver.resolve(raw)
                resourceStore.updateCatCheck(for: resource.id, result: result)
                switch result.status {
                case .verified: showToast("猫源校验通过：\(name)")
                case .mismatch: showToast("猫源校验失败：\(name)")
                case .unreachable: showToast("猫源无法访问：\(name)")
                case .unchecked: showToast("已添加猫源：\(name)（未校验）")
                }
            }
            return
        }

        adding = true
        Task { @MainActor in
            defer { adding = false }
            do {
                let sub = try await subscriptionStore.addSubscription(raw, name: customName)
                moduleURL = ""
                moduleName = ""
                showToast("已添加订阅：\(sub.name)")
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                showToast("添加失败：\(message)")
            }
        }
    }

    // MARK: - 模块订阅

    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(title: "模块订阅", detail: "\(subscriptionStore.subscriptions.count) 个")

            if subscriptionStore.subscriptions.isEmpty {
                emptyCard(
                    symbol: "plus",
                    title: "还没有添加任何订阅",
                    subtitle: "在上方粘贴订阅地址或 /raw 模块链接，即可开始使用"
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(subscriptionStore.subscriptions) { sub in
                        SwipeToDeleteCard(rowID: sub.url, openRowID: $openRowID, onDelete: {
                            subscriptionStore.remove(sub)
                            showToast("已删除订阅")
                        }, onTap: {
                            router.push(.subscriptionDetail(sub.url))
                        }) {
                            subscriptionRow(sub)
                        }
                    }
                }
            }
        }
    }

    private func subscriptionRow(_ sub: RexSubscription) -> some View {
        let enabled = sub.widgets.filter { !subscriptionStore.disabledWidgetIDs.contains($0.url) }.count
        let allOff = !sub.widgets.isEmpty && enabled == 0
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(RexTheme.accent.opacity(0.13))
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(sub.name.isEmpty ? sub.url : sub.name)
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(sub.widgets.count) 个模块 · 已启用 \(enabled)")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)

            badge(text: allOff ? "已停用" : "已启用", color: allOff ? Color(hex: 0x8B8798) : Color(hex: 0x12A87A))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 猫源

    private var catSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(title: "猫源", detail: catResources.isEmpty ? "0 个" : "\(catResources.count) 个 · 与资源库同步")

            if catResources.isEmpty {
                emptyCard(
                    symbol: "pawprint.fill",
                    title: "还没有猫源",
                    subtitle: "粘贴 index.js.md5 或 index.js 地址，自动归类为猫源"
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(catResources) { resource in
                        SwipeToDeleteCard(rowID: resource.id.uuidString, openRowID: $openRowID, onDelete: {
                            resourceStore.remove(resource)
                            showToast("已删除猫源")
                        }, onTap: {
                            router.push(.catSourceDetail(resource))
                        }) {
                            catRow(resource)
                        }
                    }
                }
            }
        }
    }

    private func catRow(_ resource: RexResource) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(catTileColor(resource.address).opacity(0.14))
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(catTileColor(resource.address))
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(resource.name)
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("猫源 · \(shortAddress(resource.address))")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)

            catStatusBadge(resource.catStatus)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func catStatusBadge(_ status: CatSourceStatus?) -> some View {
        switch status {
        case .verified:
            badge(text: "已验证", color: Color(hex: 0x12A87A))
        case .mismatch:
            badge(text: "校验失败", color: Color(hex: 0xE8687A))
        case .unreachable:
            badge(text: "无法访问", color: Color(hex: 0xE8687A))
        case .unchecked, .none:
            badge(text: "未验证", color: Color(hex: 0xD8871A))
        }
    }

    private func catTileColor(_ address: String) -> Color {
        let palette: [Color] = [Color(hex: 0xE8687A), Color(hex: 0x2F7BEE), Color(hex: 0x7A5CF0), Color(hex: 0x12A87A)]
        let sum = address.utf8.reduce(0) { ($0 + Int($1)) % 4 }
        return palette[sum]
    }

    // MARK: - 通用

    private func sectionHeader(title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
            Spacer(minLength: 8)
            Text(detail)
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.horizontal, 6)
        .padding(.top, 20)
        .padding(.bottom, 9)
    }

    private func emptyCard(symbol: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(RexTheme.accent.opacity(0.11))
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
            }
            .frame(width: 48, height: 48)
            .padding(.bottom, 2)

            Text(title)
                .font(.rex(14.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text(subtitle)
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.72))
        )
    }

    private func badge(text: String, color: Color) -> some View {
        Text(text)
            .font(.rex(10, .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.13)))
            .fixedSize()
    }

    /// 只展示域名 + 路径，避免把地址里的账号密码露出来。
    private func shortAddress(_ raw: String) -> String {
        guard let comps = URLComponents(string: raw), let host = comps.host, !host.isEmpty else {
            return raw
        }
        let path = comps.path
        return path.isEmpty || path == "/" ? host : host + path
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Notifications

struct NotificationsView: View {
    @State private var defaultTime = 2
    @State private var notifyOnLibraryAdd = true
    @State private var pushCode = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "剧集提醒")

                    RexSettingsSectionTitle(text: "默认提醒时间")

                    RexSettingsGroup {
                        RexSettingsPickerRow(
                            title: "默认提醒时间",
                            options: ["准时", "提前 5 分钟", "提前 15 分钟", "提前 30 分钟", "提前 1 小时", "延后 15 分钟"],
                            selection: $defaultTime
                        )
                    }

                    RexSettingsNote(text: "按播出时间提前或延后，也可指定固定的提醒时间。修改后，使用默认时间的提醒会随之更新。单独设置过时间的提醒不受影响。")

                    RexSettingsSectionTitle(text: "入库通知")

                    RexSettingsGroup {
                        RexToggleRow(title: "入库通知", subtitle: "新剧入库时推送通知", isOn: $notifyOnLibraryAdd)
                        RexDivider()
                        HStack {
                            TextField("输入推送口令", text: $pushCode)
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                            Button {
                                showToast(pushCode.isEmpty ? "请先输入推送口令" : "推送口令已绑定")
                            } label: {
                                Text("绑定")
                                    .font(.rex(13, .semibold))
                                    .foregroundColor(RexTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 10)
                    }

                    RexSettingsNote(text: "新剧入库时推送通知。可绑定多个推送口令；口令通过 Telegram 机器人 @rexpushbot 注册你自己的媒体服务器 webhook 获取，需先允许系统通知权限。")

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

// MARK: - Proxy

struct ProxyView: View {
    @State private var proxies: [String] = []
    @State private var showAdd = false
    @State private var draft = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "反向代理")

                    if proxies.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("暂无反向代理")
                                .font(.rex(16, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("每条线路可指定一个代理，Rex 会据此生成访问地址。")
                                .font(.rex(12.5, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(proxies.enumerated()), id: \.offset) { idx, proxy in
                                HStack(spacing: 12) {
                                    Image(systemName: "arrow.triangle.swap")
                                        .foregroundColor(RexTheme.accent)
                                    Text(proxy)
                                        .font(.rex(14, .medium))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        proxies.remove(at: idx)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(Color(hex: 0xE8687A))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 10)
                                if idx < proxies.count - 1 { RexDivider() }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    }

                    Button {
                        showAdd = true
                    } label: {
                        Text("添加")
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
                    Text("添加反向代理")
                        .font(.rex(20, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 18)

                    TextField("填写代理的完整地址", text: $draft)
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
                            guard !trimmed.isEmpty else {
                                showToast("请填写代理的完整地址")
                                return
                            }
                            proxies.append(trimmed)
                            draft = ""
                            showAdd = false
                            showToast("已添加反向代理")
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

// MARK: - About (重新认识 Rex)

struct AboutView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var toast: String?

    /// 从 Info.plist 读取真实版本，避免硬编码与打包版本不一致
    private var appVersionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "设置")

                    Text("重新认识 Rex")
                        .font(.rex(30, .heavy))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)

                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(Color(hex: 0x2F6BFF))
                            RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 64)
                        }
                        .frame(width: 84, height: 84)

                        Text("版本：\(appVersionText)")
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)

                        Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)

                    HStack(spacing: 12) {
                        Button {
                            router.push(.privacy)
                        } label: {
                            Text("隐私协议")
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                        }
                        .buttonStyle(RexPressStyle())

                        Button {
                            router.push(.terms)
                        } label: {
                            Text("使用条款")
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    Button {
                        showToast("遇见你的 Rex（演示）")
                    } label: {
                        HStack {
                            Text("遇见你的 Rex")
                                .font(.rex(17, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    }
                    .buttonStyle(RexPressStyle())

                    VStack(alignment: .leading, spacing: 12) {
                        Text("这台设备共有 3 次孵蛋机会，全部孵出后选择…")
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            showToast("还剩 3/3 次孵蛋机会")
                        } label: {
                            Text("还剩 3/3 次孵蛋机会")
                                .font(.rex(15, .semibold))
                                .foregroundColor(RexTheme.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.8)))
                        }
                        .buttonStyle(RexPressStyle())
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 110) }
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
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                        Text("联系方式（选填）")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("邮箱 / 微信", text: $contact)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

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
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("近 7 天")
                            .font(.rex(15, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        HeatWeek()
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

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
                        .fill(RexTheme.track)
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
