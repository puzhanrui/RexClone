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
                    RexNavHeader(title: "音画")

                    group {
                        RexToggleRow(title: "HDR 动态映射", subtitle: "根据屏幕亮度动态调整 HDR 高光映射曲线", isOn: $hdrDynamic)
                        RexDivider()
                        RexToggleRow(title: "HDR 增强", subtitle: "提升 HDR 高光表现与对比度（部分设备不可用）", isOn: $hdrEnhance)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("音频")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.leading, 6)
                        group {
                            pickerRow(title: "音频首选语言", selection: $audioLanguage, options: ["媒体默认", "简体中文", "English", "日本語"])
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("画质增强")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.leading, 6)
                        group {
                            RexToggleRow(title: "SDR 转 HDR", subtitle: "实时将 SDR 内容转换为 HDR 输出，可能增加耗电", isOn: $sdrToHdr)
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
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

// MARK: - Gesture controls

struct ControlsSettingsView: View {
    @State private var fullscreenSwipe = true
    @State private var pinchZoom = true
    @State private var longPressLock = true
    @State private var longPressSpeed = true
    @State private var defaultSpeed = 1
    @State private var seekSwipeSpeed = true
    @State private var seekSlideLock = true
    @State private var releaseRestore = 0

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "操控")

                    group {
                        RexToggleRow(title: "全屏上下滑动调节音量和亮度", isOn: $fullscreenSwipe)
                        RexDivider()
                        RexToggleRow(title: "双指缩放画面", isOn: $pinchZoom)
                        RexDivider()
                        RexToggleRow(title: "锁定时间允许长按和双击操作", isOn: $longPressLock)
                        RexDivider()
                        RexToggleRow(title: "长按快进", isOn: $longPressSpeed)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("倍速与快进")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.leading, 6)
                        group {
                            pickerRow(title: "默认长按倍速", selection: $defaultSpeed, options: ["1.0x", "1.5x", "2.0x", "3.0x"])
                            RexDivider()
                            RexToggleRow(title: "快进时左右滑动调节速度", isOn: $seekSwipeSpeed)
                            RexDivider()
                            RexToggleRow(title: "快进时向上滑动锁定", isOn: $seekSlideLock)
                            RexDivider()
                            pickerRow(title: "长按松手时恢复至", selection: $releaseRestore, options: ["原倍速", "默认倍速"])
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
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
                    RexNavHeader(title: "AI 字幕")

                    group {
                        RexToggleRow(title: "自动生成字幕", subtitle: "对缺少字幕的视频使用本地 AI 生成", isOn: $autoGenerate)
                        RexDivider()
                        RexToggleRow(title: "翻译为简体中文", subtitle: "识别出的外语字幕自动翻译", isOn: $translateChinese)
                    }

                    group {
                        HStack {
                            Text("字幕来源")
                                .font(.rex(15, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            Picker("字幕来源", selection: $source) {
                                Text("自动识别").tag(0)
                                Text("本地模型").tag(1)
                                Text("仅使用已有字幕").tag(2)
                            }
                            .pickerStyle(.menu)
                            .accentColor(RexTheme.accent)
                        }
                        .padding(.vertical, 10)
                    }

                    Text("AI 字幕在设备本地处理，不会上传视频内容。首次使用需要下载模型文件。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)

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
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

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
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.8)))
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
