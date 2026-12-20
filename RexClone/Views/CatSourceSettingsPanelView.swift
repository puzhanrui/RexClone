import SwiftUI
import CoreImage
import UIKit
import UniformTypeIdentifiers

// MARK: - 猫源设置面板（点击「设置」弹出，对应猫源配置中心「通用配置」）

private enum CatSourcePanelTopTab: String, CaseIterable, Identifiable {
    case login = "登录"
    case settings = "设置"
    case sync = "同步"
    case backup = "备份"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .login: return "person"
        case .settings: return "gearshape"
        case .sync: return "arrow.triangle.2.circlepath"
        case .backup: return "archivebox"
        }
    }
}

private enum CatSourcePanelSheet: Identifiable {
    case site(CatSourceSite)
    case addSite

    var id: String {
        switch self {
        case .site(let site): return "site-\(site.id)"
        case .addSite: return "add-site"
        }
    }
}

private enum CatSourcePanelSubTab: String, CaseIterable, Identifiable {
    case sites = "站源列表"
    case pans = "网盘列表"
    case danmu = "弹幕设置"
    case convert = "订阅转换"
    case security = "面板安全"

    var id: String { rawValue }
}

struct CatSourceSettingsPanelView: View {
    let resource: RexResource
    let bundle: CatSourceBundle
    let sourceKey: String
    var title: String = "通用配置"

    @Environment(\.presentationMode) private var presentationMode
    @State private var topTab: CatSourcePanelTopTab = .login
    @State private var subTab: CatSourcePanelSubTab = .sites
    @State private var config = CatSourceConfig()
    @State private var orderedSites: [CatSourceSite] = []
    @State private var selectedProviderID: String = ""
    @State private var drafts: [String: [String: String]] = [:]
    @State private var qrUIImage: UIImage?
    @State private var draggingSite: CatSourceSite?
    @State private var didReorderSites = false
    @State private var panelSheet: CatSourcePanelSheet?
    @State private var backupJSON = ""
    @State private var showResetConfirm = false
    @State private var testingWebDAV = false
    @State private var toast: String?

    // MARK: - 数据

    private var providers: [CatSourceProviderSpec] {
        var result: [CatSourceProviderSpec] = []
        var seen = Set<String>()
        for entry in bundle.panEntries {
            let spec = CatSourceProviderSpec.spec(for: entry.id, fallbackTitle: entry.title)
            if seen.insert(spec.id).inserted { result.append(spec) }
        }
        if result.isEmpty {
            for spec in CatSourceProviderSpec.all where seen.insert(spec.id).inserted {
                result.append(spec)
            }
        }
        return result
    }

    private var selectedProvider: CatSourceProviderSpec {
        providers.first(where: { $0.id == selectedProviderID }) ?? providers.first ?? CatSourceProviderSpec.all[0]
    }

    private var allSites: [CatSourceSite] {
        let customs = config.customSites.map {
            CatSourceSite(id: $0.id, name: $0.name, type: 3, category: .other, configType: "custom")
        }
        return bundle.sites + customs
    }

    private func chipTitle(_ spec: CatSourceProviderSpec) -> String {
        switch spec.id {
        case "quark": return "夸克"
        case "baidu": return "百度"
        case "uc": return "UC"
        case "thunder": return "迅雷"
        case "pan123": return "123"
        case "pan115": return "115"
        case "guangya": return "光鸭"
        case "pan189": return "天翼"
        case "new139": return "移动"
        case "ali": return "阿里"
        case "bili": return "Bili"
        case "pan123ziyuan": return "123社区"
        case "woniu4k": return "蜗牛"
        default: return spec.title.replacingOccurrences(of: "网盘", with: "")
        }
    }

    private func loginURL(for spec: CatSourceProviderSpec) -> String? {
        if let entry = bundle.panEntries.first(where: { CatSourceProviderSpec.normalizeID($0.id) == spec.id }),
           let url = entry.loginURL, !url.isEmpty {
            return url
        }
        return nil
    }

    // MARK: - 主体

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack {
                    Text(title)
                        .font(.rex(20, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button {
                        saveOptions()
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Text("完成")
                            .font(.rex(15.5, .semibold))
                            .foregroundColor(Color(hex: 0x2F7CF6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 6)

                topTabBar
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        switch topTab {
                        case .login:
                            loginTab
                        case .settings:
                            settingsTab
                        case .sync:
                            syncTab
                        case .backup:
                            backupTab
                        }
                        Spacer(minLength: 50)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 2)
                }
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear(perform: onAppearLoad)
        .onDisappear { saveOptions() }
        .onReceive(NotificationCenter.default.publisher(for: .catSourceConfigDidChange)) { _ in
            reloadConfig()
        }
        .onChange(of: didReorderSites) { changed in
            guard changed else { return }
            didReorderSites = false
            saveSiteOrder()
        }
        .sheet(item: $panelSheet, onDismiss: { reloadConfig() }) { item in
            switch item {
            case .site(let site):
                CatSourceSiteEditorView(sourceKey: sourceKey, site: site)
            case .addSite:
                AddCustomSiteSheet(sourceKey: sourceKey)
            }
        }
        .alert("重置全部设置？", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) {
                CatSourceConfigStore.shared.reset(forKey: sourceKey)
                reloadConfig()
                reloadDrafts()
                backupJSON = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
                showToast("已重置全部设置")
            }
        } message: {
            Text("将清除该猫源在本机保存的 Cookie、站源设置与综合设置，无法恢复。")
        }
    }

    // MARK: - 顶部标签

    private var topTabBar: some View {
        HStack(spacing: 4) {
            ForEach(CatSourcePanelTopTab.allCases) { item in
                Button {
                    guard topTab != item else { return }
                    saveOptions()
                    withAnimation(.easeInOut(duration: 0.16)) { topTab = item }
                    if item == .backup {
                        backupJSON = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(item.rawValue)
                            .font(.rex(13, topTab == item ? .semibold : .medium))
                    }
                    .foregroundColor(topTab == item ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(
                        Group {
                            if topTab == item {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(RexTheme.surfaceStyle(0.9))
                                    .shadow(color: Color.black.opacity(0.07), radius: 5, y: 2)
                            } else {
                                Color.clear
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.62))
        )
    }

    // MARK: - 登录

    private var loginTab: some View {
        VStack(spacing: 12) {
            VStack(spacing: 14) {
                providerChipBar

                qrBlock

                credentialBox

                if selectedProvider.fields.count > 1 {
                    extraFields
                }

                HStack(spacing: 12) {
                    Button {
                        copyCredential()
                    } label: {
                        HStack(spacing: 6) {
                            Text("复制")
                                .font(.rex(15, .semibold))
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x1C1B22)))
                    }
                    .buttonStyle(RexPressStyle())

                    Button {
                        saveCredential()
                    } label: {
                        HStack(spacing: 6) {
                            Text("入库")
                                .font(.rex(15, .semibold))
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(RexTheme.surfaceStyle(0.9))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(RexTheme.separator, lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("免登录")
                        .font(.rex(15, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("网盘分享链接免登录直接解析")
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                }
                Spacer()
                Toggle("", isOn: localOption(\.panFreeLogin))
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.78)))
        }
    }

    private var providerChipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(providers) { spec in
                    let selected = spec.id == selectedProvider.id
                    Button {
                        switchProvider(to: spec)
                    } label: {
                        Text(chipTitle(spec))
                            .font(.rex(13.5, selected ? .semibold : .medium))
                            .foregroundColor(selected ? RexTheme.textPrimary : RexTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(
                                Group {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(RexTheme.surfaceStyle(0.9))
                                            .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
                                    } else {
                                        Color.clear
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(RexTheme.track))
    }

    private var qrBlock: some View {
        VStack(spacing: 0) {
            Button {
                openLoginURL()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white)
                    if let image = qrUIImage {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(12)
                    } else {
                        Image(systemName: selectedProvider.symbol)
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundColor(Color(hex: selectedProvider.tintHex))
                    }
                }
                .frame(width: 156, height: 156)
                .shadow(color: Color.black.opacity(0.06), radius: 12, y: 4)
            }
            .buttonStyle(.plain)

            HStack(spacing: 5) {
                Circle()
                    .fill(isProviderConfigured(selectedProvider.id) ? Color(hex: 0x34C759) : Color(hex: 0x2F7CF6))
                    .frame(width: 6, height: 6)
                Text(isProviderConfigured(selectedProvider.id) ? "已入库" : "READY")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(RexTheme.surfaceStyle(0.9)))
            .shadow(color: Color.black.opacity(0.06), radius: 4, y: 1)
            .offset(y: -12)

            if let url = loginURL(for: selectedProvider), !url.isEmpty {
                Text("点击二维码或复制登录链接，在 \(chipTitle(selectedProvider)) 完成登录后粘贴 Cookie")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                    .padding(.top, -6)
            } else {
                Text("粘贴 \(selectedProvider.title) 的 Cookie / Token 后点击「入库」")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                    .padding(.top, -6)
            }
        }
    }

    private var credentialBox: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: draftBinding(selectedProvider.fields.first?.key ?? "cookie"))
                .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                .foregroundColor(RexTheme.textPrimary)
                .frame(minHeight: 96, maxHeight: 120)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.field))

            if (drafts[selectedProvider.id]?[selectedProvider.fields.first?.key ?? "cookie"] ?? "").isEmpty {
                Text(selectedProvider.fields.first?.placeholder ?? "粘贴 Cookie")
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 14)
                    .allowsHitTesting(false)
            }
        }
    }

    private var extraFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(selectedProvider.fields.dropFirst()) { field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(field.label)
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    if field.secret {
                        SecureField(field.placeholder, text: draftBinding(field.key))
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(RexTheme.field))
                    } else {
                        TextField(field.placeholder, text: draftBinding(field.key))
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(RexTheme.field))
                    }
                }
            }
        }
    }

    // MARK: - 设置

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            subTabBar

            switch subTab {
            case .sites:
                sitesListSection
            case .pans:
                pansListSection
            case .danmu:
                danmuSection
            case .convert:
                convertSection
            case .security:
                securitySection
            }
        }
    }

    private var subTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(CatSourcePanelSubTab.allCases) { item in
                    let selected = subTab == item
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) { subTab = item }
                    } label: {
                        Text(item.rawValue)
                            .font(.rex(13, selected ? .semibold : .medium))
                            .foregroundColor(selected ? RexTheme.textPrimary : RexTheme.textSecondary)
                            .padding(.horizontal, 13)
                            .frame(height: 34)
                            .background(
                                Group {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(RexTheme.surfaceStyle(0.9))
                                            .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
                                    } else {
                                        Color.clear
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(RexTheme.track))
    }

    private var sitesListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("站源")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                Text("启用")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Button {
                    panelSheet = .addSite
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("添加")
                            .font(.rex(12.5, .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Color(hex: 0x1C1B22)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(orderedSites) { site in
                    siteRow(site)
                        .onDrag {
                            draggingSite = site
                            return NSItemProvider(object: site.id as NSString)
                        }
                        .onDrop(of: [UTType.text], delegate: SiteDropDelegate(
                            item: site,
                            sites: $orderedSites,
                            dragging: $draggingSite,
                            didReorder: $didReorderSites
                        ))
                    if site.id != orderedSites.last?.id {
                        RexDivider().padding(.leading, 38)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))

            Text("长按拖动调整站源顺序，点击铅笔填写域名 / Cookie")
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.horizontal, 6)
        }
    }

    private func siteRow(_ site: CatSourceSite) -> some View {
        let enabled = config.sites[site.id]?.enabled ?? true
        let configured = config.sites[site.id]?.hasContent ?? false
        return HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary.opacity(0.7))
                .frame(width: 20)

            Button {
                panelSheet = .site(site)
            } label: {
                HStack(spacing: 5) {
                    Text(site.name)
                        .font(.rex(14, .medium))
                        .foregroundColor(enabled ? RexTheme.textPrimary : RexTheme.textTertiary)
                        .lineLimit(1)
                    if configured {
                        Circle()
                            .fill(Color(hex: 0x34C759))
                            .frame(width: 6, height: 6)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { enabled },
                set: { newValue in
                    CatSourceConfigStore.shared.setSiteEnabled(newValue, siteKey: site.id, forKey: sourceKey)
                    reloadConfig()
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))
            .scaleEffect(0.86)

            Button {
                panelSheet = .site(site)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 28, height: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 7)
        .contextMenu {
            if site.id.hasPrefix("custom_") {
                Button(role: .destructive) {
                    CatSourceConfigStore.shared.removeCustomSite(id: site.id, forKey: sourceKey)
                    reloadConfig()
                    showToast("已删除自定义站源")
                } label: {
                    Label("删除自定义站源", systemImage: "trash")
                }
            }
        }
    }

    private var pansListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("网盘")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                Text("启用")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(providers) { spec in
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary.opacity(0.7))
                            .frame(width: 20)

                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: spec.tintHex).opacity(0.14))
                            Image(systemName: spec.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Color(hex: spec.tintHex))
                        }
                        .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(chipTitle(spec))
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Text(isProviderConfigured(spec.id) ? "已配置" : "未配置")
                                .font(.rex(10, .regular))
                                .foregroundColor(isProviderConfigured(spec.id) ? Color(hex: 0x34C759) : RexTheme.textTertiary)
                        }
                        Spacer(minLength: 0)

                        Toggle("", isOn: Binding(
                            get: { config.disabledProviders.contains(spec.id) == false },
                            set: { newValue in
                                CatSourceConfigStore.shared.setProviderEnabled(newValue, provider: spec.id, forKey: sourceKey)
                                reloadConfig()
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))
                        .scaleEffect(0.86)

                        Button {
                            saveOptions()
                            switchProvider(to: spec)
                            withAnimation(.easeInOut(duration: 0.16)) { topTab = .login }
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(width: 28, height: 30)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 7)
                    if spec.id != providers.last?.id {
                        RexDivider().padding(.leading, 38)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))
        }
    }

    private var danmuSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                RexToggleRow(title: "自动推送弹幕", subtitle: "播放时自动匹配并加载弹幕", isOn: localOption(\.autoDanmaku), tint: Color(hex: 0x34C759))
                RexDivider()
                RexToggleRow(title: "调试信息", subtitle: "在日志中输出详细的弹幕匹配过程", isOn: localOption(\.danmuDebug), tint: Color(hex: 0x34C759))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))

            VStack(alignment: .leading, spacing: 6) {
                Text("弹幕 API 地址")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                TextField("例如 https://api.example.com/danmu", text: localOption(\.danmuAPI))
                    .font(.rex(13.5, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
            }
            .padding(.horizontal, 4)

            saveButton("保存弹幕设置")
        }
    }

    private var convertSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("配置订阅账号与密码后，可在猫源客户端中使用账号密码访问订阅链接。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("订阅账号")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    TextField("请输入订阅账号", text: localOption(\.subAccount))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("订阅密码")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    SecureField("请输入订阅密码", text: localOption(\.subPassword))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

            VStack(alignment: .leading, spacing: 8) {
                Text("猫源地址")
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                HStack(spacing: 10) {
                    Text(resource.displayAddress)
                        .font(.rex(12, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button {
                        UIPasteboard.general.string = resource.address
                        showToast("已复制猫源地址")
                    } label: {
                        Text("复制")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(RexTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

            saveButton("保存订阅设置")
        }
    }

    private var securitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                RexToggleRow(title: "启用面板密码", subtitle: "打开配置面板时需要输入密码", isOn: localOption(\.panelPasswordEnabled), tint: Color(hex: 0x34C759))
                RexDivider()
                HStack(spacing: 10) {
                    Text("面板密码")
                        .font(.rex(15, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer(minLength: 0)
                    SecureField("请输入面板密码", text: localOption(\.panelPassword))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 180)
                }
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))

            Text("密码仅保存在本机，不会上传到任何服务器。")
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.horizontal, 6)

            saveButton("保存面板安全设置")
        }
    }

    // MARK: - 同步

    private var syncTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("通过 WebDAV 将配置、记录与源文件备份到云端，或从云端恢复。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 12) {
                syncField("WebDAV 地址", placeholder: "https://dav.example.com/dav", text: localOption(\.webdavURL), keyboard: .URL)
                syncField("用户名", placeholder: "请输入用户名", text: localOption(\.webdavUser))
                VStack(alignment: .leading, spacing: 6) {
                    Text("WebDAV 密码")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    SecureField("请输入 WebDAV 密码", text: localOption(\.webdavPassword))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
                syncField("备份目录", placeholder: "/wexfnw", text: localOption(\.webdavDir))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

            HStack(spacing: 12) {
                Button {
                    saveOptions()
                    showToast("WebDAV 配置已保存")
                } label: {
                    Text("保存")
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Capsule().fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    testWebDAV()
                } label: {
                    HStack(spacing: 6) {
                        if testingWebDAV {
                            ProgressView().scaleEffect(0.8)
                        }
                        Text(testingWebDAV ? "测试中…" : "测试连接")
                            .font(.rex(14.5, .semibold))
                    }
                    .foregroundColor(RexTheme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
                .buttonStyle(RexPressStyle())
                .disabled(testingWebDAV)
            }
        }
    }

    private func syncField(_ label: String, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.rex(12, .semibold))
                .foregroundColor(RexTheme.textSecondary)
            TextField(placeholder, text: text)
                .font(.rex(13.5, .medium))
                .foregroundColor(RexTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .keyboardType(keyboard)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
        }
    }

    // MARK: - 备份

    private var backupTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("导出内容包含 Cookie、Token 等敏感信息，请勿分享给他人。")
                .font(.rex(11.5, .medium))
                .foregroundColor(Color(hex: 0xE8875A))
                .padding(.horizontal, 6)

            TextEditor(text: $backupJSON)
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundColor(RexTheme.textPrimary)
                .frame(minHeight: 260)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))

            HStack(spacing: 12) {
                Button {
                    UIPasteboard.general.string = backupJSON
                    showToast("已复制到剪贴板")
                } label: {
                    Text("复制配置")
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    if let text = UIPasteboard.general.string,
                       CatSourceConfigStore.shared.importJSON(text, forKey: sourceKey) {
                        reloadConfig()
                        reloadDrafts()
                        backupJSON = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
                        showToast("已从剪贴板导入配置")
                    } else {
                        showToast("剪贴板中没有有效的猫源配置")
                    }
                } label: {
                    Text("粘贴导入")
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                }
                .buttonStyle(RexPressStyle())
            }

            Button {
                showResetConfirm = true
            } label: {
                Text("重置全部设置")
                    .font(.rex(14.5, .semibold))
                    .foregroundColor(Color(hex: 0xE8687A))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
            }
            .buttonStyle(RexPressStyle())
        }
    }

    private func saveButton(_ title: String) -> some View {
        Button {
            saveOptions()
            showToast("已保存")
        } label: {
            Text(title)
                .font(.rex(15, .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(Capsule().fill(RexTheme.accent))
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - 绑定

    private func localOption<T>(_ keyPath: WritableKeyPath<CatSourceOptions, T>) -> Binding<T> {
        Binding(
            get: { config.options[keyPath: keyPath] },
            set: { newValue in config.options[keyPath: keyPath] = newValue }
        )
    }

    private func draftBinding(_ key: String) -> Binding<String> {
        let providerID = selectedProvider.id
        return Binding(
            get: { drafts[providerID]?[key] ?? "" },
            set: { newValue in
                var bucket = drafts[providerID] ?? [:]
                bucket[key] = newValue
                drafts[providerID] = bucket
            }
        )
    }

    // MARK: - 动作

    private func onAppearLoad() {
        reloadConfig()
        reloadDrafts()
        if selectedProviderID.isEmpty {
            selectedProviderID = providers.first?.id ?? ""
        }
        refreshQR()
        backupJSON = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
    }

    private func reloadConfig() {
        config = CatSourceConfigStore.shared.config(forKey: sourceKey)
        orderedSites = CatSourceConfigStore.shared.orderedSites(allSites, forKey: sourceKey)
    }

    private func reloadDrafts() {
        var all: [String: [String: String]] = [:]
        for spec in providers {
            let bucket = config.credentials[spec.id] ?? [:]
            var d: [String: String] = [:]
            for f in spec.fields { d[f.key] = bucket[f.key] ?? "" }
            all[spec.id] = d
        }
        drafts = all
    }

    private func saveOptions() {
        CatSourceConfigStore.shared.setOptions(config.options, forKey: sourceKey)
    }

    private func switchProvider(to spec: CatSourceProviderSpec) {
        selectedProviderID = spec.id
        refreshQR()
    }

    private func refreshQR() {
        if let url = loginURL(for: selectedProvider), let image = makeQRImage(from: url) {
            qrUIImage = image
        } else {
            qrUIImage = nil
        }
    }

    private func isProviderConfigured(_ providerID: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(providerID)
        guard let bucket = config.credentials[id] else { return false }
        return bucket.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func copyCredential() {
        let spec = selectedProvider
        let primary = drafts[spec.id]?[spec.fields.first?.key ?? "cookie"] ?? ""
        if !primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            UIPasteboard.general.string = primary
            showToast("已复制到剪贴板")
        } else if let url = loginURL(for: spec) {
            UIPasteboard.general.string = url
            showToast("已复制登录链接")
        } else {
            showToast("没有可复制的内容")
        }
    }

    private func saveCredential() {
        let spec = selectedProvider
        let bucket = drafts[spec.id] ?? [:]
        for field in spec.fields {
            CatSourceConfigStore.shared.setCredential(
                provider: spec.id,
                field: field.key,
                value: bucket[field.key] ?? "",
                forKey: sourceKey
            )
        }
        reloadConfig()
        showToast("入库成功")
        var fields: [String: String] = [:]
        for field in spec.fields {
            fields[field.key] = bucket[field.key] ?? ""
        }
        let key = sourceKey
        let providerID = spec.id
        Task {
            await CatSourceConfigBridge.shared.pushCredential(sourceKey: key, provider: providerID, fields: fields)
        }
    }

    private func openLoginURL() {
        guard let urlString = loginURL(for: selectedProvider), let url = URL(string: urlString) else {
            showToast("该网盘无需跳转，直接粘贴 Cookie 即可")
            return
        }
        UIApplication.shared.open(url)
    }

    private func saveSiteOrder() {
        CatSourceConfigStore.shared.saveSiteOrder(orderedSites.map { $0.id }, forKey: sourceKey)
        RexLog.info(.cat, "猫源设置：保存站源顺序（\(orderedSites.count) 个）")
    }

    private func testWebDAV() {
        let raw = config.options.webdavURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            showToast("请填写正确的 WebDAV 地址")
            return
        }
        saveOptions()
        testingWebDAV = true
        var request = URLRequest(url: url)
        request.httpMethod = "PROPFIND"
        request.timeoutInterval = 12
        request.setValue("0", forHTTPHeaderField: "Depth")
        let user = config.options.webdavUser
        let pass = config.options.webdavPassword
        if !user.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        Task {
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                await MainActor.run {
                    testingWebDAV = false
                    switch code {
                    case 200...299: showToast("WebDAV 连接正常")
                    case 401, 403: showToast("账号或密码错误（HTTP \(code)）")
                    default: showToast("服务器返回 HTTP \(code)")
                    }
                }
            } catch {
                await MainActor.run {
                    testingWebDAV = false
                    showToast("连接失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func makeQRImage(from text: String) -> UIImage? {
        guard let data = text.data(using: .utf8), let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 站源拖拽排序

private struct SiteDropDelegate: DropDelegate {
    let item: CatSourceSite
    @Binding var sites: [CatSourceSite]
    @Binding var dragging: CatSourceSite?
    @Binding var didReorder: Bool

    func dropEntered(info: DropInfo) {
        guard let dragging = dragging, dragging.id != item.id,
              let from = sites.firstIndex(where: { $0.id == dragging.id }),
              let to = sites.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            sites.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
        didReorder = true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

// MARK: - 添加自定义站源

private struct AddCustomSiteSheet: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var url = ""
    @State private var cookie = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "添加站源", trailing: "保存") {
                        save()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("站源名称")
                            .font(.rex(12, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("例如：我的站源", text: $name)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("域名 / 接口地址")
                            .font(.rex(12, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("https://...", text: $url)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.URL)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Cookie（可选）")
                            .font(.rex(12, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $cookie)
                                .font(.rex(13.5, .regular))
                                .foregroundColor(RexTheme.textPrimary)
                                .frame(minHeight: 120)
                                .padding(6)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                            if cookie.isEmpty {
                                Text("粘贴该站点的 Cookie（可选）")
                                    .font(.rex(13.5, .regular))
                                    .foregroundColor(RexTheme.textTertiary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 14)
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    Text("自定义站源仅保存在本机配置中。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            withAnimation { toast = "请填写站源名称" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                withAnimation { if toast != nil { toast = nil } }
            }
            return
        }
        _ = CatSourceConfigStore.shared.addCustomSite(name: trimmedName, url: url, cookie: cookie, forKey: sourceKey)
        presentationMode.wrappedValue.dismiss()
    }
}
