import SwiftUI

// MARK: - Audio & video settings

struct AudioVideoSettingsView: View {
    @State private var hdrDynamic = true
    @State private var hdrEnhance = false
    @State private var audioLanguage = 0
    @State private var sdrToHdr = false

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "设置")

                    RexSettingsSectionTitle(text: "音画")

                    RexSettingsGroup {
                        RexToggleRow(title: "HDR 动态映射", subtitle: "根据屏幕亮度动态调整 HDR 高光映射曲线", isOn: $hdrDynamic)
                        RexDivider()
                        RexToggleRow(title: "HDR 增强", subtitle: "提升 HDR 高光表现与对比度（部分设备不可用）", isOn: $hdrEnhance)
                    }

                    RexSettingsSectionTitle(text: "音频")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "音频首选语言", options: ["媒体默认", "简体中文", "English", "日本語"], selection: $audioLanguage)
                    }

                    RexSettingsSectionTitle(text: "画质增强")

                    RexSettingsGroup {
                        RexToggleRow(title: "SDR 转 HDR", subtitle: "实时将 SDR 内容转换为 HDR 输出，可能增加耗电", isOn: $sdrToHdr)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Playback controls

struct ControlsSettingsView: View {
    @State private var followDeviceRotation = false
    @State private var showRotateButton = true
    @State private var pipInApp = true
    @State private var nextEpisodeButton = true
    @State private var seekButtons = true
    @State private var screenshotButton = true
    @State private var forwardSeconds = 2
    @State private var backwardSeconds = 2
    @State private var doubleTapMiddle = 0
    @State private var doubleTapSides = 1
    @State private var swipeVolumeBrightness = true
    @State private var pinchZoom = true
    @State private var lockAllowLongPress = true
    @State private var defaultSpeed = 3
    @State private var longPressSpeed = true
    @State private var longPressRate = 3
    @State private var swipeSpeedWhileSeeking = true
    @State private var swipeUpLock = true
    @State private var releaseRestore = 0
    @ObservedObject private var playerSettings = RexPlayerSettings.shared

    private func bind<T>(_ keyPath: ReferenceWritableKeyPath<RexPlayerSettings, T>) -> Binding<T> {
        Binding(get: { playerSettings[keyPath: keyPath] }, set: { playerSettings[keyPath: keyPath] = $0 })
    }

    private let secondsOptions = ["5 秒", "10 秒", "15 秒", "30 秒"]
    private let speedOptions = ["0.5x", "0.75x", "1.0x", "1.25x", "1.5x", "2.0x", "3.0x"]

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "设置")

                    RexSettingsGroup {
                        RexToggleRow(title: "跟随设备旋转", subtitle: "关闭后以横屏方向播放", isOn: bind(\.followDeviceRotation))
                        RexDivider()
                        RexToggleRow(title: "显示转屏按钮", isOn: bind(\.showRotateButton))
                    }

                    RexSettingsSectionTitle(text: "播放器按钮")

                    RexSettingsGroup {
                        RexToggleRow(title: "App 内画中画", isOn: bind(\.pipButton))
                        RexDivider()
                        RexToggleRow(title: "下一集按钮", isOn: bind(\.nextEpisodeButton))
                        RexDivider()
                        RexToggleRow(title: "快进与快退按钮", isOn: bind(\.seekButtons))
                        RexDivider()
                        RexToggleRow(title: "截图按钮", isOn: bind(\.snapshotButton))
                        RexDivider()
                        RexSettingsPickerRow(title: "快进时长", options: secondsOptions, selection: bind(\.forwardIndex))
                        RexDivider()
                        RexSettingsPickerRow(title: "快退时长", options: secondsOptions, selection: bind(\.backwardIndex))
                    }

                    RexSettingsSectionTitle(text: "手势操作")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "双击中间触发", options: ["播放 / 暂停", "无操作"], selection: bind(\.doubleTapMiddle))
                        RexDivider()
                        RexSettingsPickerRow(title: "双击两侧触发", options: ["快进 / 快退", "无操作"], selection: bind(\.doubleTapSides))
                        RexDivider()
                        RexToggleRow(title: "全屏上下滑动调整音量和亮度", isOn: bind(\.swipeVolumeBrightness))
                        RexDivider()
                        RexToggleRow(title: "双指缩放画面", isOn: bind(\.pinchZoom))
                        RexDivider()
                        RexToggleRow(title: "锁定时允许长按和双击操作", isOn: bind(\.lockAllowLongPress))
                    }

                    RexSettingsSectionTitle(text: "倍速与快进")

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "默认播放速度", options: speedOptions, selection: bind(\.defaultSpeedIndex))
                        RexDivider()
                        RexToggleRow(title: "长按快进", isOn: bind(\.longPressSpeed))
                        RexDivider()
                        RexSettingsPickerRow(title: "默认长按倍速", options: ["1.5x", "2.0x", "3.0x"], selection: bind(\.longPressRateIndex))
                        RexDivider()
                        RexToggleRow(title: "快进时左右滑动调整速度", isOn: $swipeSpeedWhileSeeking)
                        RexDivider()
                        RexToggleRow(title: "快进时向上滑动锁定", isOn: $swipeUpLock)
                        RexDivider()
                        RexSettingsPickerRow(title: "长按松手时恢复至", options: ["长按前速度", "默认播放速度"], selection: $releaseRestore)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - AI subtitles

struct AISubtitlesView: View {
    @State private var autoGenerate = true
    @State private var translateChinese = true
    @State private var source = 0

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "设置")

                    RexSettingsSectionTitle(text: "AI 字幕")

                    RexSettingsGroup {
                        RexToggleRow(title: "自动生成字幕", subtitle: "对缺少字幕的视频使用本地 AI 生成", isOn: $autoGenerate)
                        RexDivider()
                        RexToggleRow(title: "翻译为简体中文", subtitle: "识别出的外语字幕自动翻译", isOn: $translateChinese)
                    }

                    RexSettingsGroup {
                        RexSettingsPickerRow(title: "字幕来源", options: ["自动识别", "本地模型", "仅使用已有字幕"], selection: $source)
                    }

                    RexSettingsNote(text: "AI 字幕在设备本地处理，不会上传视频内容。首次使用需要下载模型文件。")

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - Search source picker

struct SearchSourcePickerView: View {
    @Environment(\.presentationMode) private var presentationMode

    @State private var selected: Set<String> = [
        "玩偶 Rex", "至臻 Rex", "muou4K", "花卷 Rex"
    ]

    private let sources = [
        ("玩偶 Rex", "网盘资源聚合"),
        ("至臻 Rex", "高帧片源"),
        ("muou4K", "4K 片源"),
        ("花卷 Rex", "多线路高清片源"),
        ("AI 搜索", "智能语义搜索")
    ]

    var body: some View {
        NavigationView {
            ZStack {
                RexPageBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("选择搜索源")
                            .font(.rex(20, .bold))
                            .foregroundColor(RexTheme.textPrimary)

                        VStack(spacing: 0) {
                            ForEach(Array(sources.enumerated()), id: \.offset) { idx, source in
                                Button {
                                    toggle(source.0)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: selected.contains(source.0) ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundColor(selected.contains(source.0) ? RexTheme.accent : RexTheme.textTertiary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(source.0)
                                                .font(.rex(15, .medium))
                                                .foregroundColor(RexTheme.textPrimary)
                                            Text(source.1)
                                                .font(.rex(11.5))
                                                .foregroundColor(RexTheme.textSecondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 12)
                                }
                                .buttonStyle(.plain)
                                if idx < sources.count - 1 {
                                    RexDivider()
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

                        HStack(spacing: 12) {
                            Button {
                                selected = Set(sources.map { $0.0 })
                            } label: {
                                Text("全选")
                                    .font(.rex(15, .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                            }
                            .buttonStyle(RexPressStyle())

                            Button {
                                selected.removeAll()
                            } label: {
                                Text("取消全选")
                                    .font(.rex(15, .semibold))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.8)))
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }

    private func toggle(_ name: String) {
        if selected.contains(name) {
            selected.remove(name)
        } else {
            selected.insert(name)
        }
    }
}
