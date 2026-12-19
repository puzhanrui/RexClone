import SwiftUI

// MARK: - 猫源设置面板（点击「设置」弹出）

private enum CatSourcePanelTab: String, CaseIterable, Identifiable {
    case providers = "网盘账号"
    case sites = "站源"
    case general = "综合"

    var id: String { rawValue }
}

private enum CatSourcePanelSheet: Identifiable {
    case credential(CatSourceProviderSpec)
    case site(CatSourceSite)
    case sites
    case playback
    case liveToVod
    case panOrder
    case emby
    case backup

    var id: String {
        switch self {
        case .credential(let spec): return "credential-\(spec.id)"
        case .site(let site): return "site-\(site.id)"
        case .sites: return "sites"
        case .playback: return "playback"
        case .liveToVod: return "livetovod"
        case .panOrder: return "panOrder"
        case .emby: return "emby"
        case .backup: return "backup"
        }
    }
}

struct CatSourceSettingsPanelView: View {
    let resource: RexResource
    let bundle: CatSourceBundle
    let sourceKey: String

    @Environment(\.presentationMode) private var presentationMode
    @State private var tab: CatSourcePanelTab = .providers
    @State private var config = CatSourceConfig()
    @State private var siteQuery = ""
    @State private var subSheet: CatSourcePanelSheet?
    @State private var toast: String?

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

    private var orderedSites: [CatSourceSite] {
        CatSourceConfigStore.shared.orderedSites(bundle.sites, forKey: sourceKey)
    }

    private var filteredSites: [CatSourceSite] {
        let q = siteQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return orderedSites }
        return orderedSites.filter {
            $0.name.lowercased().contains(q) || $0.id.lowercased().contains(q) || $0.category.rawValue.contains(q)
        }
    }

    private var generalEntries: [CatSourceSettingEntry] {
        bundle.settingEntries.filter { entry in
            if entry.id == "sites" || entry.title.contains("站源") { return false }
            if entry.id == "general" || entry.id == "website" { return false }
            return true
        }
    }

    private var configuredCount: Int {
        providers.filter { isConfigured($0.id) }.count
    }

    private var enabledSiteCount: Int {
        bundle.sites.filter { siteEnabled($0) }.count
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    CatSourceSheetHeader(title: "设置", trailing: "完成") {
                        presentationMode.wrappedValue.dismiss()
                    }

                    overviewCard

                    tabBar
                        .padding(.bottom, 2)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        switch tab {
                        case .providers:
                            providersTab
                        case .sites:
                            sitesTab
                        case .general:
                            generalTab
                        }
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                }
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .catSourceConfigDidChange)) { _ in
            reload()
        }
        .sheet(item: $subSheet, onDismiss: { reload() }) { item in
            sheetContent(item)
        }
    }

    // MARK: - 顶部

    private var overviewCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(hex: 0xE8875A).opacity(0.14))
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE8875A))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(resource.name)
                    .font(.rex(16, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("账号已配置 \(configuredCount) / \(providers.count) · 站源已启用 \(enabledSiteCount) / \(bundle.sites.count)")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.72)))
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(CatSourcePanelTab.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { tab = item }
                } label: {
                    Text(item.rawValue)
                        .font(.rex(13.5, tab == item ? .semibold : .medium))
                        .foregroundColor(tab == item ? .white : RexTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(tab == item ? RexTheme.accent : Color.white.opacity(0.75))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 网盘账号

    private var providersTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("点击对应网盘填写 Cookie / Token，已配置的账号可用于网盘搜索与播放。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .padding(.horizontal, 4)

            RexSettingsGroup {
                ForEach(Array(providers.enumerated()), id: \.element.id) { index, spec in
                    Button {
                        subSheet = .credential(spec)
                    } label: {
                        providerRow(spec)
                    }
                    .buttonStyle(.plain)
                    if index != providers.count - 1 {
                        RexDivider()
                    }
                }
            }
        }
    }

    private func providerRow(_ spec: CatSourceProviderSpec) -> some View {
        let configured = isConfigured(spec.id)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: spec.tintHex).opacity(0.14))
                Image(systemName: spec.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: spec.tintHex))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(spec.title)
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(configured ? "已配置 · 点击修改" : "未配置 · 点击填写 Cookie")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(configured ? Color(hex: 0x3BA66B) : RexTheme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if configured {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: 0x3BA66B))
            }
            Image(systemName: "pencil")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(RexTheme.accent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(RexTheme.accent.opacity(0.10)))
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // MARK: - 站源

    private var sitesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                subSheet = .sites
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color(hex: 0x3BA66B).opacity(0.14))
                        Image(systemName: "list.bullet")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: 0x3BA66B))
                    }
                    .frame(width: 32, height: 32)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("站源设置")
                            .font(.rex(15, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("已启用 \(enabledSiteCount) / \(bundle.sites.count) 个站源 · 排序、批量启停")
                            .font(.rex(10.5, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.72)))

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
                TextField("搜索站源名称 / 标识", text: $siteQuery)
                    .font(.rex(13.5, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.85)))

            if filteredSites.isEmpty {
                Text("没有匹配的站源")
                    .font(.rex(13, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredSites.enumerated()), id: \.element.id) { index, site in
                        siteRow(site)
                        if index != filteredSites.count - 1 {
                            RexDivider()
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.72)))
            }
        }
    }

    private func siteRow(_ site: CatSourceSite) -> some View {
        let configured = config.sites[site.id]?.hasContent ?? false
        let enabled = siteEnabled(site)
        return HStack(spacing: 8) {
            Button {
                subSheet = .site(site)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(hex: site.category.tintHex).opacity(0.14))
                        Image(systemName: site.category.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color(hex: site.category.tintHex))
                    }
                    .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(site.name)
                            .font(.rex(14, .medium))
                            .foregroundColor(enabled ? RexTheme.textPrimary : RexTheme.textTertiary)
                            .lineLimit(1)
                        Text(siteSubtitle(site, configured: configured))
                            .font(.rex(10.5, .regular))
                            .foregroundColor(configured ? Color(hex: 0x3BA66B) : RexTheme.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                subSheet = .site(site)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(RexTheme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { siteEnabled(site) },
                set: { newValue in
                    CatSourceConfigStore.shared.setSiteEnabled(newValue, siteKey: site.id, forKey: sourceKey)
                    reload()
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x3BA66B)))
        }
        .padding(.vertical, 8)
    }

    private func siteSubtitle(_ site: CatSourceSite, configured: Bool) -> String {
        var parts: [String] = [site.category.rawValue]
        if let type = site.configType, !type.isEmpty {
            parts.append(type)
        }
        if configured { parts.append("已填写") }
        return parts.joined(separator: " · ")
    }

    // MARK: - 综合

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            RexSettingsGroup {
                generalRow(icon: "slider.horizontal.3", tint: 0x6C8DE8, title: "播放选项", subtitle: "极速线路、自动弹幕、代理模式") {
                    subSheet = .playback
                }
                RexDivider()
                generalRow(icon: "antenna.radiowaves.left.and.right", tint: 0xE8875A, title: "直播 DIY", subtitle: "自定义直播订阅 / 节目单") {
                    subSheet = .liveToVod
                }
                RexDivider()
                generalRow(icon: "arrow.up.arrow.down", tint: 0x3BA66B, title: "网盘排序", subtitle: "调整搜索结果中网盘的优先顺序") {
                    subSheet = .panOrder
                }
                RexDivider()
                generalRow(icon: "server.rack", tint: 0x8B6CF5, title: "Emby 服务器", subtitle: "添加并管理 Emby 媒体服务器") {
                    subSheet = .emby
                }
                RexDivider()
                generalRow(icon: "archivebox", tint: 0x4E8FB5, title: "配置备份", subtitle: "复制、导入或重置本猫源配置") {
                    subSheet = .backup
                }
            }

            let others = generalEntries.filter { entry in
                let id = entry.id.lowercased()
                return !(id == "settings" || entry.title.contains("播放") || id == "danmu" || entry.title.contains("弹幕")
                    || id == "livetovod" || entry.title.contains("直播") || id == "order" || entry.title.contains("排序")
                    || id == "emby" || id.lowercased().contains("emby") || id == "backup" || entry.title.contains("备份"))
            }
            if !others.isEmpty {
                RexSettingsGroup {
                    ForEach(Array(others.enumerated()), id: \.element.id) { index, entry in
                        Button {
                            showToast("「\(entry.title)」请在猫源客户端中配置")
                        } label: {
                            generalRowLabel(icon: "gearshape", tint: 0x8B8798, title: entry.title, subtitle: entry.detail)
                        }
                        .buttonStyle(.plain)
                        if index != others.count - 1 {
                            RexDivider()
                        }
                    }
                }
            }
        }
    }

    private func generalRow(icon: String, tint: UInt32, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            generalRowLabel(icon: icon, tint: tint, title: title, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }

    private func generalRowLabel(icon: String, tint: UInt32, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: tint).opacity(0.14))
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: tint))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                Text(subtitle)
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // MARK: - 子页面

    @ViewBuilder
    private func sheetContent(_ item: CatSourcePanelSheet) -> some View {
        switch item {
        case .credential(let spec):
            CatSourceCredentialEditorView(sourceKey: sourceKey, provider: spec)
        case .site(let site):
            CatSourceSiteEditorView(sourceKey: sourceKey, site: site)
        case .sites:
            CatSourceSitesSettingsView(sourceKey: sourceKey, sourceName: resource.name, sites: orderedSites)
        case .playback:
            CatSourcePlaybackOptionsView(sourceKey: sourceKey)
        case .liveToVod:
            CatSourceLiveToVodView(sourceKey: sourceKey)
        case .panOrder:
            CatSourcePanOrderView(sourceKey: sourceKey, providers: providers)
        case .emby:
            CatSourceEmbyEditorView(sourceKey: sourceKey)
        case .backup:
            CatSourceBackupView(sourceKey: sourceKey)
        }
    }

    // MARK: - 状态

    private func reload() {
        config = CatSourceConfigStore.shared.config(forKey: sourceKey)
    }

    private func isConfigured(_ providerID: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(providerID)
        guard let bucket = config.credentials[id] else { return false }
        return bucket.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func siteEnabled(_ site: CatSourceSite) -> Bool {
        config.sites[site.id]?.enabled ?? true
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
