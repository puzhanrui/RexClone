import SwiftUI
import WebKit

// MARK: - 配置中心首页（点击站点后进入的选项页）
//
// 结构完全跟随猫源自身：
// - 豆儿：站点「设」配置 → 选项页（通用配置 / 弹幕服务 / 自定义网页，如 Apple Music）→ 点击进入对应设置
// - 唐三：站点「配置|中心」→ 选项页（扫码配置）→ 点击进入配置中心（网盘登录 / 站源设置 / 综合设置 / 备份数据）

private enum CatCenterSheet: Identifiable {
    case general
    case danmu
    case webPage(CatSourceWebPage)
    case tangsan
    case editPages
    case site(CatSourceSite)

    var id: String {
        switch self {
        case .general: return "general"
        case .danmu: return "danmu"
        case .webPage(let page): return "web-\(page.id)"
        case .tangsan: return "tangsan"
        case .editPages: return "edit-pages"
        case .site(let site): return "site-\(site.id)"
        }
    }
}

struct CatSourceConfigCenterView: View {
    let resource: RexResource
    let bundle: CatSourceBundle
    let site: CatSourceSite
    let sourceKey: String

    @Environment(\.presentationMode) private var presentationMode
    @State private var config = CatSourceConfig()
    @State private var sheet: CatCenterSheet?

    private var mode: CatSourceConfigMode { bundle.configMode ?? .webPages }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    CatSourceSheetHeader(title: site.name, trailing: "完成") {
                        presentationMode.wrappedValue.dismiss()
                    }

                    if mode == .htmlCenter {
                        htmlCenterHome
                    } else {
                        webPagesHome
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }
        }
        .onAppear { reloadConfig() }
        .onReceive(NotificationCenter.default.publisher(for: .catSourceConfigDidChange)) { _ in
            reloadConfig()
        }
        .sheet(item: $sheet, onDismiss: { reloadConfig() }) { item in
            sheetContent(item)
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: CatCenterSheet) -> some View {
        switch item {
        case .general:
            CatSourceSettingsPanelView(resource: resource, bundle: bundle, sourceKey: sourceKey, title: "通用配置")
        case .danmu:
            CatSourceDanmuServiceView(sourceKey: sourceKey)
        case .webPage(let page):
            CatSourceWebPageView(page: page)
        case .tangsan:
            CatSourceTangSanCenterView(resource: resource, bundle: bundle, sourceKey: sourceKey)
        case .editPages:
            CatSourceSiteEditorView(sourceKey: sourceKey, site: site)
        case .site(let s):
            CatSourceSiteEditorView(sourceKey: sourceKey, site: s)
        }
    }

    // MARK: - 豆儿：网页入口卡片

    private var webPagesHome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("配置入口")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.leading, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                entryCard(title: "通用配置", subtitle: "登录 · 设置 · 同步 · 备份", symbol: "slider.horizontal.3", tint: 0xE8875A) {
                    sheet = .general
                }
                if bundle.hasDanmuService || bundle.configMode == .webPages {
                    entryCard(title: "弹幕服务", subtitle: "弹幕 API 与自动推送", symbol: "text.bubble.fill", tint: 0x4E9BF0) {
                        sheet = .danmu
                    }
                }
                ForEach(webPages) { page in
                    entryCard(title: page.name, subtitle: page.url, symbol: "globe", tint: 0x7A5CF0) {
                        sheet = .webPage(page)
                    }
                }
            }

            Button {
                sheet = .editPages
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 14, weight: .semibold))
                    Text("管理网页入口")
                        .font(.rex(14, .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(RexTheme.accent)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
            }
            .buttonStyle(.plain)

            Text("通用配置与弹幕服务由猫源自带；其余入口（例如 Apple Music）来自猫源的网页列表。")
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - 唐三：扫码配置

    private var htmlCenterHome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("配置入口")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.leading, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                entryCard(title: "扫码配置", subtitle: "点击打开配置中心", symbol: "qrcode", tint: 0xE8875A) {
                    sheet = .tangsan
                }
            }

            Text("「扫码配置」由猫源自带，点进去就是猫源的配置中心：网盘登录、站源设置、综合设置与备份数据。")
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func entryCard(title: String, subtitle: String, symbol: String, tint: UInt32, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: tint).opacity(0.14))
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(Color(hex: tint))
                }
                .frame(width: 58, height: 58)

                Text(title)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)

                Text(subtitle)
                    .font(.rex(9.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 158)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.82)))
        }
        .buttonStyle(RexPressStyle())
    }

    private var webPages: [CatSourceWebPage] {
        let saved = config.options.webPages
        if !saved.isEmpty { return saved }
        return config.options.webPagesSeeded ? [] : bundle.defaultWebPages
    }

    private func reloadConfig() {
        let store = CatSourceConfigStore.shared
        var current = store.config(forKey: sourceKey)
        // 首次进入时把猫源自带的网页入口（豆儿默认带 Apple Music）写入本地配置，方便后续管理
        if mode == .webPages, !current.options.webPagesSeeded, !bundle.defaultWebPages.isEmpty {
            current.options.webPages = bundle.defaultWebPages
            current.options.webPagesSeeded = true
            store.setOptions(current.options, forKey: sourceKey)
            RexLog.info(.cat, "配置中心：写入源自带网页入口 \(bundle.defaultWebPages.count) 个")
            current = store.config(forKey: sourceKey)
        }
        config = current
    }
}

// MARK: - 唐三配置中心（网盘登录 / 站源设置 / 综合设置 / 备份数据）

private enum CatTangSanSheet: Identifiable {
    case credential(CatSourceProviderSpec)
    case sites
    case playback
    case liveToVod
    case panOrder
    case emby
    case backup

    var id: String {
        switch self {
        case .credential(let spec): return "cred-\(spec.id)"
        case .sites: return "sites"
        case .playback: return "playback"
        case .liveToVod: return "livetovod"
        case .panOrder: return "panOrder"
        case .emby: return "emby"
        case .backup: return "backup"
        }
    }
}

struct CatSourceTangSanCenterView: View {
    let resource: RexResource
    let bundle: CatSourceBundle
    let sourceKey: String

    @Environment(\.presentationMode) private var presentationMode
    @State private var activeTab: String = "pan"
    @State private var config = CatSourceConfig()
    @State private var sheet: CatTangSanSheet?

    private var tabs: [CatSourceConfigTab] {
        if bundle.configCardTabs.isEmpty {
            return [
                CatSourceConfigTab(id: "pan", title: "网盘登录", detail: "Cookie、TV Token 和短信登录状态"),
                CatSourceConfigTab(id: "sites", title: "站源设置", detail: "站源开关和排序"),
                CatSourceConfigTab(id: "settings", title: "综合设置", detail: "播放线路、网盘排序和运行状态"),
                CatSourceConfigTab(id: "data", title: "备份数据", detail: "导出、导入 wexfnwconfig.json")
            ]
        }
        return bundle.configCardTabs
    }

    private var currentTab: CatSourceConfigTab {
        tabs.first(where: { $0.id == activeTab }) ?? tabs[0]
    }

    private var visibleCards: [CatSourceConfigCard] {
        bundle.configCards.filter { $0.tab == currentTab.id }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                CatSourceSheetHeader(title: "配置中心", trailing: "完成") {
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 8)

                tabBar
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(currentTab.title)
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text(currentTab.detail)
                            .font(.rex(12, .regular))
                            .foregroundColor(RexTheme.textSecondary)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(visibleCards) { card in
                                cardView(card)
                            }
                        }
                        Spacer(minLength: 50)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                }
            }
        }
        .onAppear { reloadConfig() }
        .onReceive(NotificationCenter.default.publisher(for: .catSourceConfigDidChange)) { _ in
            reloadConfig()
        }
        .sheet(item: $sheet, onDismiss: { reloadConfig() }) { item in
            sheetContent(item)
        }
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tabs) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { activeTab = tab.id }
                    } label: {
                        Text(tab.title)
                            .font(.rex(13.5, activeTab == tab.id ? .semibold : .medium))
                            .foregroundColor(activeTab == tab.id ? RexTheme.textPrimary : RexTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(
                                Group {
                                    if activeTab == tab.id {
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(RexTheme.surfaceStyle(0.88))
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
            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(RexTheme.surfaceStyle(0.45)))
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: CatTangSanSheet) -> some View {
        switch item {
        case .credential(let spec):
            CatSourceCredentialEditorView(sourceKey: sourceKey, provider: spec)
        case .sites:
            CatSourceSitesSettingsView(sourceKey: sourceKey, sourceName: resource.name, sites: orderedSites())
        case .playback:
            CatSourcePlaybackOptionsView(sourceKey: sourceKey)
        case .liveToVod:
            CatSourceLiveToVodView(sourceKey: sourceKey)
        case .panOrder:
            CatSourcePanOrderView(sourceKey: sourceKey, providers: providerSpecs())
        case .emby:
            CatSourceEmbyEditorView(sourceKey: sourceKey)
        case .backup:
            CatSourceBackupView(sourceKey: sourceKey)
        }
    }

    private func cardView(_ card: CatSourceConfigCard) -> some View {
        let symbol = cardSymbol(card)
        let tint = cardTint(card)
        return Button {
            open(card)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(hex: tint).opacity(0.14))
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: tint))
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title)
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(cardSubtitle(card))
                        .font(.rex(10.5, .regular))
                        .foregroundColor(cardConfigured(card) ? Color(hex: 0x3BA66B) : RexTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.78)))
        }
        .buttonStyle(RexPressStyle())
    }

    private var isCredentialCard: (CatSourceConfigCard) -> Bool {
        { card in card.provider != nil && card.id != "emby" && card.id != "livetovod" }
    }

    private func cardSymbol(_ card: CatSourceConfigCard) -> String {
        if let provider = card.provider, isCredentialCard(card) {
            return CatSourceProviderSpec.spec(for: provider, fallbackTitle: card.title).symbol
        }
        switch card.id {
        case "sites": return "list.bullet"
        case "emby": return "server.rack"
        case "livetovod": return "antenna.radiowaves.left.and.right"
        case "settings": return "slider.horizontal.3"
        case "order": return "arrow.up.arrow.down"
        case "backup": return "archivebox"
        default: return "gearshape"
        }
    }

    private func cardTint(_ card: CatSourceConfigCard) -> UInt32 {
        if let provider = card.provider, isCredentialCard(card) {
            return CatSourceProviderSpec.spec(for: provider, fallbackTitle: card.title).tintHex
        }
        switch card.id {
        case "sites": return 0x7A5CF0
        case "emby": return 0x3BA66B
        case "livetovod": return 0xE8687A
        case "settings": return 0xE8875A
        case "order": return 0x4E9BF0
        case "backup": return 0x8B8798
        default: return 0x8B8798
        }
    }

    private func cardSubtitle(_ card: CatSourceConfigCard) -> String {
        if let provider = card.provider, isCredentialCard(card) {
            let spec = CatSourceProviderSpec.spec(for: provider, fallbackTitle: card.title)
            return isConfigured(spec.id) ? "已配置 · 点击修改" : "未配置 · 点击填写"
        }
        switch card.id {
        case "sites": return "已启用 \(enabledSiteCount) / \(bundle.sites.count) 个站源"
        case "emby": return config.embyServers.isEmpty ? "未添加服务器" : "\(config.embyServers.count) 台服务器"
        case "livetovod": return config.options.liveToVodURL.isEmpty ? "未配置直播源" : "已配置直播源"
        case "settings": return "极速线路 · 自动弹幕 · 代理模式"
        case "order": return "调整网盘优先顺序"
        case "backup": return "导出 / 导入 / 重置"
        default: return "点击配置"
        }
    }

    private func cardConfigured(_ card: CatSourceConfigCard) -> Bool {
        if let provider = card.provider, isCredentialCard(card) {
            return isConfigured(CatSourceProviderSpec.spec(for: provider, fallbackTitle: card.title).id)
        }
        switch card.id {
        case "emby": return !config.embyServers.isEmpty
        case "livetovod": return !config.options.liveToVodURL.isEmpty
        default: return false
        }
    }

    private func open(_ card: CatSourceConfigCard) {
        if let provider = card.provider, isCredentialCard(card) {
            let spec = CatSourceProviderSpec.spec(for: provider, fallbackTitle: card.title)
            sheet = .credential(spec)
            return
        }
        switch card.id {
        case "sites": sheet = .sites
        case "emby": sheet = .emby
        case "livetovod": sheet = .liveToVod
        case "settings": sheet = .playback
        case "order": sheet = .panOrder
        case "backup": sheet = .backup
        default: break
        }
    }

    private var enabledSiteCount: Int {
        bundle.sites.filter { config.sites[$0.id]?.enabled ?? true }.count
    }

    private func isConfigured(_ providerID: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(providerID)
        guard let bucket = config.credentials[id] else { return false }
        return bucket.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func orderedSites() -> [CatSourceSite] {
        CatSourceConfigStore.shared.orderedSites(bundle.sites, forKey: sourceKey)
    }

    private func providerSpecs() -> [CatSourceProviderSpec] {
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

    private func reloadConfig() {
        config = CatSourceConfigStore.shared.config(forKey: sourceKey)
    }
}

// MARK: - 弹幕服务（源自带：API 列表 / 自动推送 / 调试信息）

struct CatSourceDanmuServiceView: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var apis: [CatSourceDanmuAPI] = []
    @State private var autoPush = true
    @State private var debug = false
    @State private var loaded = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "弹幕服务", trailing: "保存") {
                        save()
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("API 列表")
                            .font(.rex(13.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("与猫源配置中心「弹幕设置」一致：地址 + 别名，可添加多个弹幕 API。")
                            .font(.rex(11, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)

                        if apis.isEmpty {
                            Text("还没有弹幕 API，点击下方按钮添加")
                                .font(.rex(12.5, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                        }

                        ForEach(Array(apis.enumerated()), id: \.element.id) { index, _ in
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    TextField("请输入API地址", text: Binding(
                                        get: { index < apis.count ? apis[index].address : "" },
                                        set: { if index < apis.count { apis[index].address = $0 } }
                                    ))
                                    .font(.rex(13.5, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                                    .keyboardType(.URL)
                                    .padding(.horizontal, 10)
                                    .frame(height: 40)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))

                                    if apis.count > 1 {
                                        Button {
                                            if index < apis.count { apis.remove(at: index) }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundColor(Color(hex: 0xE8687A))
                                                .frame(width: 30, height: 30)
                                                .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                TextField("别名", text: Binding(
                                    get: { index < apis.count ? apis[index].name : "" },
                                    set: { if index < apis.count { apis[index].name = $0 } }
                                ))
                                .font(.rex(13, .regular))
                                .foregroundColor(RexTheme.textPrimary)
                                .padding(.horizontal, 10)
                                .frame(height: 38)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
                        }

                        Button {
                            apis.append(CatSourceDanmuAPI())
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text("添加 API")
                                    .font(.rex(13.5, .semibold))
                            }
                            .foregroundColor(RexTheme.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(RexTheme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

                    VStack(spacing: 0) {
                        RexToggleRow(title: "自动推送", subtitle: "进入播放时自动推送匹配的弹幕", isOn: $autoPush, tint: Color(hex: 0x3BA66B))
                        RexDivider()
                        RexToggleRow(title: "调试信息", subtitle: "在日志中显示详细的弹幕匹配调试信息", isOn: $debug)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

                    HStack(spacing: 12) {
                        Button {
                            CatSourceConfigStore.shared.resetDanmu(forKey: sourceKey)
                            load()
                            showToast("已重置弹幕服务")
                        } label: {
                            Text("重置")
                                .font(.rex(15, .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))
                        }
                        .buttonStyle(RexPressStyle())

                        Button {
                            save()
                        } label: {
                            Text("保存")
                                .font(.rex(15, .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(Capsule().fill(RexTheme.accent))
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            load()
        }
    }

    private func load() {
        let options = CatSourceConfigStore.shared.config(forKey: sourceKey).options
        apis = options.danmuURLs.isEmpty ? [CatSourceDanmuAPI()] : options.danmuURLs
        autoPush = options.danmuAutoPush
        debug = options.danmuDebug
    }

    private func save() {
        let store = CatSourceConfigStore.shared
        var options = store.config(forKey: sourceKey).options
        options.danmuURLs = apis.filter { !$0.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        options.danmuAutoPush = autoPush
        options.danmuDebug = debug
        store.setOptions(options, forKey: sourceKey)
        RexLog.info(.cat, "弹幕服务：保存 \(options.danmuURLs.count) 个 API")
        presentationMode.wrappedValue.dismiss()
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 自定义网页入口（例如 Apple Music）

struct CatSourceWebPageView: View {
    let page: CatSourceWebPage
    @Environment(\.presentationMode) private var presentationMode

    private var url: URL? {
        let raw = page.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: raw), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return u
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                CatSourceSheetHeader(title: page.name, trailing: "完成") {
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 8)

                if let url = url {
                    RexWebView(url: url)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "link.badge.plus")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text("网页地址无效")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text(page.url)
                            .font(.rex(12, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}

private struct RexWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
