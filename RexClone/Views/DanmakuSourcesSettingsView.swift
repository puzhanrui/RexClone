import SwiftUI

/// 弹幕接口管理（设置 → 播放 → 弹幕 → 弹幕接口）
/// 独立于猫源配置：App 自带默认接口，也可以添加自己的 danmu_api / 弹弹play 兼容服务。
struct DanmakuSourcesSettingsView: View {
    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                DanmakuSourcesPanel(embedded: false)
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 60)
            }
        }
    }
}

/// 弹幕接口列表 + 添加表单。
/// `embedded == true` 时用于播放页右侧抽屉内嵌，不占满屏幕，带返回按钮。
struct DanmakuSourcesPanel: View {
    var embedded: Bool = false
    var showsHeader: Bool = true
    var onBack: (() -> Void)? = nil

    @ObservedObject private var settings = RexPlayerSettings.shared

    @State private var showAdd = false
    @State private var draftName = ""
    @State private var draftAddress = ""
    @State private var toast: String?
    @State private var testStates: [String: TestState] = [:]

    private enum TestState: Equatable {
        case testing
        case ok(Int)
        case failed(String)
    }

    private var sources: [RexDanmakuSource] { settings.danmakuSources }

    private var enabledCount: Int {
        sources.filter { $0.isEnabled && !$0.trimmedAddress.isEmpty }.count
    }

    private var titleColor: Color { embedded ? .white : RexTheme.textPrimary }
    private var secondaryColor: Color { embedded ? Color(hex: 0x9AA0B2) : RexTheme.textSecondary }
    private var tertiaryColor: Color { embedded ? Color(hex: 0x7C8294) : RexTheme.textTertiary }
    private var fieldBackground: AnyShapeStyle { embedded ? AnyShapeStyle(Color.white.opacity(0.075)) : RexTheme.surfaceStyle(0.85) }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: embedded ? 10 : 16) {
                if showsHeader {
                    header
                }

                if showAdd {
                    addForm
                } else {
                    listContent
                }
            }

            if let toast = toast {
                Text(toast)
                    .font(.rex(12, .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.black.opacity(0.72)))
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - 头部

    @ViewBuilder
    private var header: some View {
        if embedded {
            HStack(spacing: 8) {
                Button {
                    if showAdd {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showAdd = false
                            draftName = ""
                            draftAddress = ""
                        }
                    } else {
                        onBack?()
                    }
                } label: {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.09))
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.88))
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)

                Text(showAdd ? "添加接口" : "弹幕接口")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundColor(.white)

                Spacer(minLength: 4)

                if !showAdd {
                    Button {
                        testAll()
                    } label: {
                        Text("测试全部")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color(hex: 0xC7B6FF))
                            .padding(.horizontal, 9)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(RexTheme.accent.opacity(0.2))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 34)
        } else {
            RexNavHeader(title: showAdd ? "添加弹幕接口" : "弹幕接口",
                         trailing: showAdd ? nil : "测试全部") {
                testAll()
            }
        }
    }

    // MARK: - 列表

    private var listContent: some View {
        VStack(alignment: .leading, spacing: embedded ? 9 : 16) {
            HStack(spacing: 8) {
                Text("已启用 \(enabledCount) / \(sources.count) 个接口 · 不依赖猫源配置")
                    .font(.rex(embedded ? 11 : 12.5, .medium))
                    .foregroundColor(secondaryColor)
                    .padding(.leading, embedded ? 2 : 6)
                Spacer(minLength: 4)
                if embedded && !showsHeader {
                    Button {
                        testAll()
                    } label: {
                        Text("测试全部")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0xC7B6FF))
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(RexTheme.accent.opacity(0.2))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if sources.isEmpty {
                RexEmptyState(symbol: "text.bubble",
                              title: "还没有弹幕接口",
                              message: "点击下方「添加接口」填入 danmu_api 或弹弹play 兼容服务地址，或点「恢复内置接口」。")
                    .padding(.vertical, embedded ? 14 : 0)
            } else {
                if embedded {
                    VStack(spacing: 0) {
                        ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                            sourceRow(source)
                            if index < sources.count - 1 {
                                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.6)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.035))
                    )
                } else {
                    RexSettingsGroup {
                        ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                            sourceRow(source)
                            if index < sources.count - 1 { RexDivider() }
                        }
                    }
                }
            }

            Text("支持 danmu_api / 弹弹play 兼容接口：先搜索剧集，再按剧集 ID 拉取弹幕。弹幕会同时请求所有启用的接口，取最快返回且带弹幕的结果。地址要带完整路径（如 https://example.com/your-token），附带 appId、appSecret 时会自动按官方规则签名。")
                .font(.rex(embedded ? 10 : 11.5, .regular))
                .foregroundColor(tertiaryColor)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, embedded ? 2 : 6)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        draftName = ""
                        draftAddress = ""
                        showAdd = true
                    }
                } label: {
                    Text("添加接口")
                        .font(.rex(embedded ? 12.5 : 15, .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: embedded ? 34 : 46)
                        .background(RoundedRectangle(cornerRadius: embedded ? 9 : 14, style: .continuous).fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    resetBuiltins()
                } label: {
                    Text("恢复内置接口")
                        .font(.rex(embedded ? 12.5 : 15, .semibold))
                        .foregroundColor(titleColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: embedded ? 34 : 46)
                        .background(RoundedRectangle(cornerRadius: embedded ? 9 : 14, style: .continuous)
                            .fill(embedded ? AnyShapeStyle(Color.white.opacity(0.075)) : RexTheme.surfaceStyle(0.8)))
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    // MARK: - 单条接口

    private func sourceRow(_ source: RexDanmakuSource) -> some View {
        VStack(alignment: .leading, spacing: embedded ? 4 : 6) {
            HStack(alignment: .top, spacing: embedded ? 6 : 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.displayName)
                        .font(.rex(embedded ? 12.5 : 15, .semibold))
                        .foregroundColor(titleColor)
                        .lineLimit(1)
                    Text(source.trimmedAddress)
                        .font(.rex(embedded ? 10 : 11.5, .regular))
                        .foregroundColor(secondaryColor)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: sourceBinding(source))
                    .labelsHidden()
                    .tint(RexTheme.accent)
                    .scaleEffect(embedded ? 0.78 : 1, anchor: .trailing)
                    .frame(width: embedded ? 40 : nil, height: embedded ? 24 : nil)
            }
            HStack(spacing: 8) {
                testLabel(source)
                Spacer(minLength: 0)
                Button {
                    remove(source)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: embedded ? 11.5 : 13, weight: .semibold))
                        .foregroundColor(tertiaryColor)
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, embedded ? 10 : 14)
        .padding(.vertical, embedded ? 8 : 10)
    }

    @ViewBuilder
    private func testLabel(_ source: RexDanmakuSource) -> some View {
        if let state = testStates[source.id] {
            switch state {
            case .testing:
                HStack(spacing: 5) {
                    ProgressView()
                        .scaleEffect(0.55)
                        .frame(width: 12, height: 12)
                    Text("测试中…")
                        .font(.rex(11, .regular))
                        .foregroundColor(secondaryColor)
                }
            case .ok(let count):
                Text(count > 0 ? "可用 · 搜索到 \(count) 条" : "连接正常")
                    .font(.rex(11, .medium))
                    .foregroundColor(Color(hex: 0x3BA578))
                    .lineLimit(1)
            case .failed(let message):
                Text("失败：\(message)")
                    .font(.rex(11, .medium))
                    .foregroundColor(Color(hex: 0xE05B5B))
                    .lineLimit(2)
            }
        }
    }

    private func sourceBinding(_ source: RexDanmakuSource) -> Binding<Bool> {
        Binding(
            get: { settings.danmakuSources.first(where: { $0.id == source.id })?.isEnabled ?? source.isEnabled },
            set: { newValue in
                var list = settings.danmakuSources
                guard let idx = list.firstIndex(where: { $0.id == source.id }) else { return }
                list[idx].isEnabled = newValue
                settings.danmakuSources = list
            }
        )
    }

    private func remove(_ source: RexDanmakuSource) {
        var list = settings.danmakuSources
        list.removeAll { $0.id == source.id }
        settings.danmakuSources = list
        testStates.removeValue(forKey: source.id)
        showToast("已删除「\(source.displayName)」")
    }

    private func resetBuiltins() {
        settings.danmakuSources = RexDanmakuSource.builtins
        testStates.removeAll()
        showToast("已恢复内置接口")
    }

    // MARK: - 测试

    private func testAll() {
        let targets = settings.danmakuSources.filter { $0.isEnabled && !$0.trimmedAddress.isEmpty }
        guard !targets.isEmpty else {
            showToast("没有启用的弹幕接口")
            return
        }
        let targetIDs = Set(targets.map { $0.id })
        testStates = testStates.filter { targetIDs.contains($0.key) }
        for source in targets { testStates[source.id] = .testing }
        Task {
            await withTaskGroup(of: (String, Result<Int, RexDanmakuError>).self) { group in
                for source in targets {
                    group.addTask {
                        let result = await RexDanmakuService.testSource(source.trimmedAddress)
                        return (source.id, result)
                    }
                }
                for await (id, result) in group {
                    await MainActor.run {
                        switch result {
                        case .success(let count):
                            testStates[id] = .ok(count)
                        case .failure(let error):
                            testStates[id] = .failed(error.localizedDescription)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 添加（内嵌表单，不再整屏弹出）

    private var addForm: some View {
        VStack(alignment: .leading, spacing: embedded ? 10 : 14) {
            TextField("名称（可选，例如：我的弹幕服务）", text: $draftName)
                .font(.rex(embedded ? 12.5 : 14, .medium))
                .foregroundColor(titleColor)
                .disableAutocorrection(true)
                .padding(embedded ? 9 : 12)
                .background(RoundedRectangle(cornerRadius: embedded ? 9 : 12, style: .continuous).fill(fieldBackground))

            TextField("接口地址，例如 https://example.com/token", text: $draftAddress)
                .font(.rex(embedded ? 12.5 : 14, .medium))
                .foregroundColor(titleColor)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .keyboardType(.URL)
                .padding(embedded ? 9 : 12)
                .background(RoundedRectangle(cornerRadius: embedded ? 9 : 12, style: .continuous).fill(fieldBackground))

            Text("地址要带完整路径，末尾可附 ?appId=xxx&appSecret=xxx 自动签名。")
                .font(.rex(embedded ? 10 : 11.5, .regular))
                .foregroundColor(tertiaryColor)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAdd = false
                        draftName = ""
                        draftAddress = ""
                    }
                } label: {
                    Text("取消")
                        .font(.rex(embedded ? 12.5 : 15, .semibold))
                        .foregroundColor(secondaryColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: embedded ? 34 : 46)
                        .background(RoundedRectangle(cornerRadius: embedded ? 9 : 14, style: .continuous)
                            .fill(embedded ? AnyShapeStyle(Color.white.opacity(0.075)) : RexTheme.surfaceStyle(0.8)))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    addSource()
                } label: {
                    Text("添加")
                        .font(.rex(embedded ? 12.5 : 15, .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: embedded ? 34 : 46)
                        .background(RoundedRectangle(cornerRadius: embedded ? 9 : 14, style: .continuous).fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    private func addSource() {
        var address = draftAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            showToast("请填写接口地址")
            return
        }
        if !address.lowercased().hasPrefix("http") { address = "https://" + address }
        guard let url = URL(string: address), let host = url.host, !host.isEmpty else {
            showToast("接口地址格式不正确")
            return
        }
        var list = settings.danmakuSources
        if list.contains(where: { $0.trimmedAddress.lowercased() == address.lowercased() }) {
            showToast("该接口已在列表中")
            return
        }
        list.append(RexDanmakuSource(name: name, address: address, isEnabled: true))
        settings.danmakuSources = list
        draftName = ""
        draftAddress = ""
        withAnimation(.easeInOut(duration: 0.15)) { showAdd = false }
        showToast("已添加弹幕接口")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
