import SwiftUI

/// 弹幕接口管理（设置 → 播放 → 弹幕 → 弹幕接口）
/// 独立于猫源配置：App 自带默认接口，也可以添加自己的 danmu_api / 弹弹play 兼容服务。
struct DanmakuSourcesSettingsView: View {
    @EnvironmentObject private var router: RexRouter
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

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "弹幕接口", trailing: "测试全部") { testAll() }

                    Text("已启用 \(enabledCount) / \(sources.count) 个接口 · 不依赖猫源配置")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.leading, 6)

                    if sources.isEmpty {
                        RexSettingsGroup {
                            RexEmptyState(symbol: "text.bubble",
                                          title: "还没有弹幕接口",
                                          message: "点击下方「添加接口」填入 danmu_api 或弹弹play 兼容服务地址，或点「恢复内置接口」。")
                        }
                    } else {
                        RexSettingsGroup {
                            ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                                sourceRow(source)
                                if index < sources.count - 1 { RexDivider() }
                            }
                        }
                    }

                    RexSettingsNote(text: "支持 danmu_api / 弹弹play 兼容接口：先搜索剧集，再按剧集 ID 拉取弹幕。弹幕可以同时请求所有启用的接口，取最快返回且带弹幕的结果。接口地址要带上完整路径（如 https://example.com/your-token）；地址后附带 appId、appSecret 参数时会自动按官方规则签名。")

                    Button {
                        showAdd = true
                    } label: {
                        Text("添加接口")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())

                    Button {
                        resetBuiltins()
                    } label: {
                        Text("恢复内置接口")
                            .font(.rex(15, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.8)))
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
        .sheet(isPresented: $showAdd) { addSheet }
    }

    // MARK: - 单条接口

    private func sourceRow(_ source: RexDanmakuSource) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(source.displayName)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(source.trimmedAddress)
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: sourceBinding(source))
                    .labelsHidden()
                    .tint(RexTheme.accent)
            }
            HStack(spacing: 10) {
                testLabel(source)
                Spacer()
                Button {
                    remove(source)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                        .frame(width: 30, height: 26)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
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
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
            case .ok(let count):
                Text(count > 0 ? "可用 · 搜索到 \(count) 条" : "连接正常")
                    .font(.rex(11.5, .medium))
                    .foregroundColor(Color(hex: 0x3BA578))
            case .failed(let message):
                Text("失败：\(message)")
                    .font(.rex(11.5, .medium))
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

    // MARK: - 添加

    private var addSheet: some View {
        ZStack {
            RexPageBackground()
            VStack(alignment: .leading, spacing: 14) {
                Text("添加弹幕接口")
                    .font(.rex(20, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 18)

                TextField("名称（可选，例如：我的弹幕服务）", text: $draftName)
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .disableAutocorrection(true)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                TextField("接口地址，例如 https://example.com/token", text: $draftAddress)
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                HStack(spacing: 12) {
                    Button {
                        showAdd = false
                        draftName = ""
                        draftAddress = ""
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
                        addSource()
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
        showAdd = false
        showToast("已添加弹幕接口")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
