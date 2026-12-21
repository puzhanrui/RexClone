import SwiftUI

struct AddResourceView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared

    @State private var selectedKind: RexResourceKind?
    @State private var name = ""
    @State private var address = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    addHeader

                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(RexResourceCategory.allCases) { category in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(category.rawValue)
                                    .font(.rex(13, .semibold))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .padding(.horizontal, 4)

                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 14) {
                                    ForEach(category.kinds) { kind in
                                        Button {
                                            selectedKind = kind
                                            address = kind.placeholder
                                            name = ""
                                        } label: {
                                            VStack(spacing: 7) {
                                                Image(systemName: kind.symbol)
                                                    .font(.system(size: 27, weight: .medium))
                                                    .foregroundColor(RexTheme.textPrimary)
                                                    .frame(height: 34)
                                                Text(kind.rawValue)
                                                    .font(.rex(11, .medium))
                                                    .foregroundColor(RexTheme.textSecondary)
                                                    .lineLimit(2)
                                                    .multilineTextAlignment(.center)
                                                    .minimumScaleFactor(0.75)
                                                    .frame(height: 28, alignment: .top)
                                            }
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(RexPressStyle())
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.82))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)

                    sourceList

                    Spacer(minLength: 80)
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
        .sheet(item: $selectedKind) { kind in
            addForm(for: kind)
        }
    }

    /// 顶部标题区：左侧圆形 Logo，右侧标题与说明（对齐 Rex 添加资源库弹层的样式）。
    private var addHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(RexTheme.textPrimary)
                Image(systemName: "sparkles")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.pageBg)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text("添加资源库")
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("Rex 可以自动匹配各个文件来源。")
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    private func addForm(for kind: RexResourceKind) -> some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("添加\(kind.rawValue)")
                        .font(.rex(20, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 18)

                    field(title: "名称", placeholder: "例如：家庭 NAS", text: $name)
                    field(title: "地址", placeholder: kind.placeholder, text: $address)

                    if kind == .catSource {
                        catSourcePresets
                    }

                    HStack(spacing: 12) {
                        Button {
                            selectedKind = nil
                            name = ""
                            address = ""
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
                            add(kind: kind)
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

    private var catSourcePresets: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("预置猫源")
                .font(.rex(12.5, .medium))
                .foregroundColor(RexTheme.textSecondary)

            ForEach(CatSourceResolver.presets) { preset in
                Button {
                    name = preset.name
                    address = preset.url
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "cat")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color(hex: 0xE8875A))
                        Text(preset.name)
                            .font(.rex(14.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        Spacer(minLength: 0)
                        Text(preset.url.contains("@") ? "带账号" : "直链")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.75))
                    )
                }
                .buttonStyle(RexPressStyle())
            }

            Text("点选预置地址后点「添加」，会自动读取 .js.md5 并校验 JS 文件。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
    }

    private func field(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.rex(12.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
            TextField(placeholder, text: text)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(RexTheme.stroke, lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private var sourceList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("已添加的资源库")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.leading, 4)

            if store.resources.isEmpty {
                RexEmptyState(symbol: "tray", title: "还没有资源库", message: "添加一个资源库后，这里会列出它的名称与地址")
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
            } else {
                VStack(spacing: 0) {
                    ForEach(store.resources) { resource in
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(RexTheme.field)
                                Image(systemName: resource.kind.symbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(Color(hex: resource.kind.tintHex))
                            }
                            .frame(width: 38, height: 38)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(resource.name)
                                    .font(.rex(14.5, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                Text("\(resource.kind.rawValue) · \(resource.address)")
                                    .font(.rex(11, .regular))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                store.remove(resource)
                                showToast("已删除 \(resource.name)")
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color(hex: 0xE8687A))
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 10)

                        if resource.id != store.resources.last?.id {
                            RexDivider()
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.82))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
            }
        }
    }

    private func add(kind: RexResourceKind) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            showToast("请填写资源名称")
            return
        }
        guard !trimmedAddress.isEmpty else {
            showToast("请填写资源地址")
            return
        }
        if kind == .catSource {
            guard let resource = store.add(name: trimmedName, kind: kind, address: trimmedAddress, catStatus: .unchecked) else { return }
            showToast("已添加猫源：\(trimmedName)，正在校验")
            name = ""
            address = ""
            selectedKind = nil
            Task { @MainActor in
                let result = await CatSourceResolver.resolve(trimmedAddress)
                store.updateCatCheck(for: resource.id, result: result)
                switch result.status {
                case .verified:
                    showToast("猫源校验通过：\(trimmedName)")
                case .mismatch:
                    showToast("猫源校验失败：\(trimmedName)")
                case .unreachable:
                    showToast("猫源无法访问：\(trimmedName)")
                case .unchecked:
                    break
                }
            }
            return
        }
        store.add(name: trimmedName, kind: kind, address: trimmedAddress)
        showToast("已添加资源库：\(trimmedName)")
        name = ""
        address = ""
        selectedKind = nil
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}


// MARK: - Environment page（环境设置，按 Rex 复刻）

struct EnvironmentView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var envStore = RexEnvironmentStore.shared
    @ObservedObject private var resourceStore = RexResourceStore.shared
    @ObservedObject private var homeStore = RexHomeConfigStore.shared
    @ObservedObject private var subscriptionStore = RexSubscriptionStore.shared

    @AppStorage("rex.env.explainHidden") private var explainHidden = false
    @AppStorage("rex.env.enterByDefault") private var enterByDefault = true
    @AppStorage("rex.env.returnAfter") private var returnAfter = "从不"
    @AppStorage("rex.env.verifyToUnlock") private var verifyToUnlock = false
    @AppStorage("rex.env.pinCode") private var pinCode = ""
    @AppStorage("rex.env.deviceMask") private var deviceMask = 1

    @State private var showAddMenu = false
    @State private var showNewSheet = false
    @State private var showAddPageSheet = false
    @State private var showPinSheet = false
    @State private var showDeleteConfirm = false
    @State private var selecting = false
    @State private var selectedModules: Set<String> = []
    @State private var toast: String?

    /// 当前环境下的模块来源（订阅源）+ 官方模块 + 未归属环境的模块
    private var envModules: [(name: String, note: String?)] {
        var items: [(name: String, note: String?)] = subscriptionStore.subscriptions.map { sub in
            let name = sub.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let count = sub.widgets.count
            return (name.isEmpty ? sub.url : name, count > 0 ? "\(count) 个模块" : nil)
        }
        items.append(("Rex 官方模块", nil))
        items.append(("未归属环境的模块", "不展示在环境内，但在所有环境中都可用，可在这里移除"))
        return items
    }

    private let devices: [(name: String, symbol: String)] = [
        ("iPhone", "iphone"),
        ("iPad", "ipad"),
        ("Apple TV", "appletv"),
        ("Mac", "desktopcomputer")
    ]

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                navBar

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        avatarHeader

                        if !explainHidden {
                            explainCard
                        }

                        sectionTitle("进入与锁定")
                        enterLockCard

                        sectionTitle("iCloud 同步")
                        deviceCard

                        sectionTitle("发现")
                        discoverCard

                        sectionTitle("资源库")
                        resourceCard

                        moduleSection

                        if envStore.canDelete(envStore.activeID) {
                            Button {
                                showDeleteConfirm = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("删除当前环境")
                                        .font(.rex(14, .semibold))
                                }
                                .foregroundColor(Color(hex: 0xFF453A))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(RexTheme.surfaceStyle(0.55))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }

                        Spacer(minLength: 120)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }
            }

            // 右上角添加菜单
            if showAddMenu {
                addMenuOverlay
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 96)
                }
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showNewSheet) {
            RexNewEnvironmentSheet { name in
                if let env = envStore.add(name: name) {
                    envStore.activate(env.id)
                    showToast("已创建「\(env.name)」")
                }
            }
        }
        .sheet(isPresented: $showAddPageSheet) {
            RexHomeAddPageSheet { name, modules, copyFrom, templateID in
                let page = homeStore.addPage(name: name, modules: modules, templateID: templateID, copyFrom: copyFrom)
                showToast("已添加「\(page.displayName)」")
            }
        }
        .sheet(isPresented: $showPinSheet) {
            RexPinSheet { newPin in
                pinCode = newPin
                showToast(newPin.isEmpty ? "已清除 PIN 码" : "已设置 PIN 码")
            }
        }
        .overlay(alignment: .bottom) {
            if selecting {
                selectToolbar
            } else {
                envTabCapsule
                    .padding(.bottom, 14)
            }
        }
        .alert("删除「\(envStore.active.name)」？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                let name = envStore.active.name
                let id = envStore.activeID
                envStore.remove(id)
                showToast("已删除「\(name)」")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    router.pop()
                }
            }
        } message: {
            Text("会清空该环境的发现页、观看记录、待看、收藏、资源库、模块订阅、播出提醒和下载记录，删除后无法恢复。")
        }
    }

    // MARK: 导航栏

    private var navBar: some View {
        ZStack {
            Text("环境设置")
                .font(.rex(16, .bold))
                .foregroundColor(RexTheme.textPrimary)

            HStack(spacing: 14) {
                Button {
                    router.pop()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                        Text("我的")
                            .font(.rex(14.5, .medium))
                    }
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(height: 36)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    if envStore.environments.count > 1 {
                        showToast("长按环境标签可拖动排序")
                    }
                } label: {
                    Text("排序")
                        .font(.rex(14, .medium))
                        .foregroundColor(envStore.environments.count > 1 ? RexTheme.textPrimary : RexTheme.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(envStore.environments.count <= 1)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { showAddMenu = true }
                } label: {
                    Text("添加")
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: 头像区

    private var avatarHeader: some View {
        VStack(spacing: 10) {
            RexEnvironmentAvatar(seed: envStore.active.colorSeed, size: 86)
            Text(envStore.active.name)
                .font(.rex(16, .bold))
                .foregroundColor(RexTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: 说明卡

    private var explainCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Text("什么是观影环境?")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Button {
                    withAnimation { explainHidden = true }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
            }

            Text("观影环境是多个发现页、资源库和模块的组合。你可以按个人喜好或使用场景创建多个环境，选择默认进入哪个环境，也可以为环境加锁。")
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Text("切换正在使用的环境，发现页和可浏览的内容也会随之切换。在本页切换标签，只是查看和编辑不同环境的设置。")
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
        )
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.rex(12.5, .medium))
            .foregroundColor(RexTheme.textSecondary)
            .padding(.leading, 4)
            .padding(.top, 4)
    }

    // MARK: 进入与锁定

    private var enterLockCard: some View {
        VStack(spacing: 0) {
            RexToggleRow(
                title: "默认进入此环境",
                subtitle: "设为默认后，每次重新启动 Rex 都会先进入此环境。只能有一个默认进入的环境；未设置时，会进入上次使用的环境。",
                isOn: Binding(get: { enterByDefault }, set: { newValue in
                    enterByDefault = newValue
                    if newValue { envStore.setDefault(envStore.active.id) }
                }),
                tint: Color(hex: 0x34C759)
            )
            .padding(.vertical, 4)

            RexDivider()

            Menu {
                ForEach(["从不", "5 分钟", "30 分钟", "1 小时"], id: \.self) { option in
                    Button(option) { returnAfter = option }
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("返回默认环境")
                            .font(.rex(15, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("正在使用其他环境时，Rex 进入后台超过设定时间后，再次打开 App 时会切换回默认环境。选择“从不”代表关闭该自动返回。")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Text(returnAfter)
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .padding(.top, 2)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            RexDivider()

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("验证身份以解锁环境")
                        .font(.rex(15, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("开启后，切换到此环境需先验证身份（面容 ID / 触控 ID / 设备密码）。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: $verifyToUnlock)
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))
            }
            .padding(.vertical, 9)

            RexDivider()

            Button {
                showPinSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("PIN 码")
                            .font(.rex(15, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Spacer()
                        HStack(spacing: 4) {
                            Text(pinCode.isEmpty ? "未设置" : "已设置")
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                    }
                    Text("未设置密码时，此设备或 Apple TV 可输入 PIN 码解锁此环境。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
        )
    }

    // MARK: iCloud 同步 / 设备类型

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("显示设备类型")
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
            Text("关闭的设备类型不显示此环境，也无法切换到它。环境数据仍储存在 iCloud 中。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                ForEach(Array(devices.enumerated()), id: \.offset) { idx, dev in
                    let on = (deviceMask & (1 << idx)) != 0
                    Button {
                        if on {
                            deviceMask &= ~(1 << idx)
                        } else {
                            deviceMask |= (1 << idx)
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: dev.symbol)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Text(dev.name)
                                .font(.rex(10, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(on ? RexTheme.accent : RexTheme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
        )
    }

    // MARK: 发现 / 资源库

    private var discoverCard: some View {
        let pages = homeStore.pages(in: envStore.activeID)
        return VStack(spacing: 0) {
            if pages.isEmpty {
                Button {
                    showAddPageSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text("添加发现页，安排这个环境的内容入口")
                            .font(.rex(13, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                ForEach(Array(pages.enumerated()), id: \.element.id) { idx, page in
                    Button {
                        homeStore.activatePage(page.id)
                        router.popToRoot()
                        router.tab = .discover
                    } label: {
                        HStack(spacing: 12) {
                            RexHomePageAvatar(avatar: page.avatar, size: 34)
                            Text(page.displayName)
                                .font(.rex(15, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            if page.id == homeStore.activePageID {
                                Text("使用中")
                                    .font(.rex(10.5, .semibold))
                                    .foregroundColor(Color(hex: 0x2E9E5B))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color(hex: 0x2E9E5B).opacity(0.14)))
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    RexDivider().padding(.leading, 62)
                }

                Button {
                    showAddPageSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text("添加发现页")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
        )
    }

    private var resourceCard: some View {
        Group {
            if resourceStore.resources.isEmpty {
                HStack {
                    Text("尚未添加内容")
                        .font(.rex(12.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                    Button {
                        router.push(.addResource)
                    } label: {
                        Text("添加")
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.accentText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.4))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.5), lineWidth: 0.8)
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(resourceStore.resources.enumerated()), id: \.element.id) { idx, res in
                        Button {
                            router.push(.addResource)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: res.kind.symbol)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(Color(hex: res.kind.tintHex))
                                    .frame(width: 24)
                                Text(res.name)
                                    .font(.rex(14, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if idx < resourceStore.resources.count - 1 {
                            RexDivider().padding(.leading, 50)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                )
            }
        }
    }

    // MARK: 模块

    private var moduleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("模块")
                    .font(.rex(12.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selecting.toggle()
                        if !selecting { selectedModules.removeAll() }
                    }
                } label: {
                    Text(selecting ? "取消" : "选择")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.accentText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(envModules.enumerated()), id: \.offset) { idx, item in
                    Button {
                        guard selecting else { return }
                        if selectedModules.contains(item.name) {
                            selectedModules.remove(item.name)
                        } else {
                            selectedModules.insert(item.name)
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.rex(14.5, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                if let note = item.note {
                                    Text(note)
                                        .font(.rex(11, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            Spacer()
                            if selecting {
                                Image(systemName: selectedModules.contains(item.name) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundColor(selectedModules.contains(item.name) ? RexTheme.accent : RexTheme.textTertiary)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if idx < envModules.count - 1 {
                        RexDivider().padding(.leading, 16)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
            )
        }
    }

    private var selectToolbar: some View {
        HStack(spacing: 0) {
            Button {
                selectedModules.removeAll()
            } label: {
                Text("全不选")
                    .font(.rex(13, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)

            Button {
                if selectedModules.isEmpty {
                    showToast("请先选择模块")
                } else {
                    showToast("已移动至「\(envStore.active.name)」")
                    selectedModules.removeAll()
                }
            } label: {
                Text("移动至")
                    .font(.rex(13, .medium))
                    .foregroundColor(selectedModules.isEmpty ? RexTheme.textTertiary : RexTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    selecting = false
                    selectedModules.removeAll()
                }
            } label: {
                Text("完成")
                    .font(.rex(13, .semibold))
                    .foregroundColor(RexTheme.accentText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RexTheme.surface(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(RexTheme.hairline(0.6), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 12, x: 0, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: 底部环境标签胶囊

    private var envTabCapsule: some View {
        Menu {
            ForEach(envStore.environments) { env in
                Button {
                    envStore.activate(env.id)
                } label: {
                    if env.id == envStore.activeID {
                        Label(env.name, systemImage: "checkmark")
                    } else {
                        Text(env.name)
                    }
                }
            }
        } label: {
            Text(envStore.active.name)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 18)
                .frame(height: 36)
                .background(Capsule().fill(RexTheme.surface(0.94)))
                .overlay(Capsule().stroke(RexTheme.hairline(0.7), lineWidth: 0.8))
                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
        }
    }

    // MARK: 添加菜单

    private var addMenuOverlay: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.15)) { showAddMenu = false }
                }

            VStack(spacing: 0) {
                Button {
                    withAnimation { showAddMenu = false }
                    copyCurrentEnvironment()
                } label: {
                    HStack {
                        Text("从当前环境复制")
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                RexDivider().padding(.leading, 14)

                Button {
                    withAnimation { showAddMenu = false }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showNewSheet = true
                    }
                } label: {
                    HStack {
                        Text("新建环境")
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Spacer()
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(width: 224)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(RexTheme.surface(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(RexTheme.hairline(0.6), lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 6)
            .padding(.top, 54)
            .padding(.trailing, 14)
        }
        .transition(.opacity)
    }

    // MARK: 复制当前环境（PRO 已解锁，直接可用）

    private func copyCurrentEnvironment() {
        let sourceID = envStore.activeID
        let sourceName = envStore.active.name
        guard let env = envStore.add(name: "\(sourceName) 副本", copying: true) else { return }
        homeStore.copyPages(from: sourceID, to: env.id)
        resourceStore.copyResources(from: sourceID, to: env.id)
        envStore.activate(env.id)
        showToast("已复制为「\(env.name)」")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}


// MARK: - 新建观影环境 Sheet

struct RexNewEnvironmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreate: (String) -> Void
    @State private var name: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 18) {
                ZStack {
                    Text("新建观影环境")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            onCreate(name)
                            dismiss()
                        } label: {
                            Text("创建环境")
                                .font(.rex(14, .semibold))
                                .foregroundColor(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? RexTheme.textTertiary : Color(hex: 0x2F6BFF))
                        }
                        .buttonStyle(.plain)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)

                HStack(spacing: 8) {
                    TextField("环境名称", text: $name)
                        .font(.rex(15, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .focused($focused)
                    if !name.isEmpty {
                        Button {
                            name = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.7))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(RexTheme.hairline(0.7), lineWidth: 0.8)
                )
                .padding(.horizontal, 16)

                Spacer(minLength: 0)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                focused = true
            }
        }
    }
}

// MARK: - 设置 / 清除 PIN 码 Sheet

struct RexPinSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String) -> Void
    @State private var pin: String = ""

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 16) {
                ZStack {
                    Text("PIN 码")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            onSave(pin)
                            dismiss()
                        } label: {
                            Text("保存")
                                .font(.rex(14, .semibold))
                                .foregroundColor(Color(hex: 0x2F6BFF))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)

                TextField("输入 4 位数字 PIN（留空则清除）", text: $pin)
                    .keyboardType(.numberPad)
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.7))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(RexTheme.hairline(0.7), lineWidth: 0.8)
                    )
                    .padding(.horizontal, 16)

                Spacer(minLength: 0)
            }
        }
    }
}
