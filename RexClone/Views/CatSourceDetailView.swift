import SwiftUI
import UIKit

// MARK: - 猫源详情（设置 / 账号 Cookie / 站源设置 / 直播站点）

private enum CatSourceSheet: Identifiable {
    case credential(CatSourceProviderSpec)
    case sites
    case playback
    case liveToVod
    case panOrder
    case emby
    case backup
    case site(CatSourceSite)

    var id: String {
        switch self {
        case .credential(let spec): return "credential-\(spec.id)"
        case .sites: return "sites"
        case .playback: return "playback"
        case .liveToVod: return "livetovod"
        case .panOrder: return "panOrder"
        case .emby: return "emby"
        case .backup: return "backup"
        case .site(let site): return "site-\(site.id)"
        }
    }
}

struct CatSourceDetailView: View {
    let resource: RexResource
    @EnvironmentObject private var router: RexRouter
    @State private var bundle: CatSourceBundle?
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var toast: String?
    @State private var sheet: CatSourceSheet?
    @State private var config = CatSourceConfig()

    private var sourceKey: String {
        CatSourceConfigStore.key(forAddress: resource.address)
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: resource.name)

                    overviewCard

                    if isLoading {
                        loadingCard
                    } else if let bundle = bundle {
                        settingsSection(bundle)
                        if !bundle.liveSites.isEmpty {
                            liveSection(bundle)
                        }
                        if !bundle.sites.isEmpty {
                            sitesSection(bundle)
                        }
                    } else {
                        errorCard
                    }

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
        .task(id: resource.address) {
            await load()
        }
        .onAppear {
            reloadConfig()
        }
        .onReceive(NotificationCenter.default.publisher(for: .catSourceConfigDidChange)) { _ in
            reloadConfig()
        }
        .sheet(item: $sheet, onDismiss: { reloadConfig() }) { item in
            sheetContent(item)
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: CatSourceSheet) -> some View {
        switch item {
        case .credential(let spec):
            CatSourceCredentialEditorView(sourceKey: sourceKey, provider: spec)
        case .sites:
            CatSourceSitesSettingsView(
                sourceKey: sourceKey,
                sourceName: resource.name,
                sites: orderedSites()
            )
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
        case .site(let site):
            CatSourceSiteEditorView(sourceKey: sourceKey, site: site)
        }
    }

    // MARK: - 概览

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: 0xE8875A).opacity(0.14))
                    Image(systemName: "cat")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE8875A))
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(resource.name)
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        if let status = resource.catStatus {
                            Text(status.rawValue)
                                .font(.rex(10.5, .semibold))
                                .foregroundColor(statusColor(status))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(statusColor(status).opacity(0.12)))
                        }
                    }
                    Text(resource.displayAddress)
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if let bundle = bundle {
                HStack(spacing: 8) {
                    statPill("\(bundle.sites.count)", "站源")
                    statPill("\(bundle.liveSites.count)", "直播")
                    statPill("\(configuredProviderCount(bundle))", "已配置账号")
                    Spacer(minLength: 0)
                }
            }

            if let md5 = resource.md5, !md5.isEmpty {
                Text("MD5 \(md5)")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
            if let version = bundle?.version, !version.isEmpty {
                Text("猫源版本 \(version)")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))
    }

    private func statPill(_ value: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.rex(12.5, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text(label)
                .font(.rex(10.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.8)))
    }

    private var loadingCard: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在读取猫源内容…")
                .font(.rex(13, .medium))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.66)))
    }

    private var errorCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text("读取猫源内容失败")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("请检查猫源地址或网络后重试")
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
            Button {
                Task { await load() }
            } label: {
                Text("重新读取")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(RexTheme.accent))
            }
            .buttonStyle(RexPressStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.66)))
    }

    private func sectionHeader(_ title: String, subtitle: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
            if let subtitle = subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(.rex(12.5, .semibold))
            .foregroundColor(RexTheme.textSecondary)
            .padding(.leading, 4)
            .padding(.top, 2)
    }

    // MARK: - 设置

    private func settingsSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("设置", subtitle: bundle.hasConfigCenter ? "点击站点填写 Cookie / 配置" : "点击填写 Cookie / 配置")

            // 账号与 Cookie
            if !providerSpecs().isEmpty {
                groupTitle("网盘账号与 Cookie")
                RexSettingsGroup {
                    ForEach(providerSpecs()) { spec in
                        Button {
                            sheet = .credential(spec)
                        } label: {
                            providerRow(spec)
                        }
                        .buttonStyle(.plain)
                        if spec.id != providerSpecs().last?.id {
                            RexDivider()
                        }
                    }
                }
            }

            // 站源设置
            if !bundle.sites.isEmpty {
                groupTitle("站源")
                RexSettingsGroup {
                    Button {
                        sheet = .sites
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
                                Text("已启用 \(enabledSiteCount(bundle)) / \(bundle.sites.count) 个站源 · 开关、排序、填写 Cookie")
                                    .font(.rex(10.5, .regular))
                                    .foregroundColor(RexTheme.textTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "pencil")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(RexTheme.accent)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(RexTheme.accent.opacity(0.10)))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            // 其他设置项
            if !otherSettingEntries(bundle).isEmpty {
                groupTitle("综合设置")
                RexSettingsGroup {
                    ForEach(otherSettingEntries(bundle)) { entry in
                        Button {
                            openSettingEntry(entry)
                        } label: {
                            settingRow(entry)
                        }
                        .buttonStyle(.plain)
                        if entry.id != otherSettingEntries(bundle).last?.id {
                            RexDivider()
                        }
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

    private func settingRow(_ entry: CatSourceSettingEntry) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x8B8798).opacity(0.14))
                Image(systemName: settingSymbol(entry.id))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: 0x6E6A7C))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                Text(entry.detail)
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

    private func settingSymbol(_ id: String) -> String {
        switch id {
        case "sites": return "list.bullet"
        case "emby": return "server.rack"
        case "livetovod": return "antenna.radiowaves.left.and.right"
        case "settings": return "slider.horizontal.3"
        case "order": return "arrow.up.arrow.down"
        case "quarkLog": return "doc.text"
        case "backup": return "archivebox"
        case "danmu": return "text.bubble"
        default: return "gearshape"
        }
    }

    private func otherSettingEntries(_ bundle: CatSourceBundle) -> [CatSourceSettingEntry] {
        bundle.settingEntries.filter { entry in
            if entry.id == "sites" || entry.title.contains("站源") { return false }
            if entry.id == "general" || entry.id == "website" { return false }
            return true
        }
    }

    private func openSettingEntry(_ entry: CatSourceSettingEntry) {
        let id = entry.id.lowercased()
        let title = entry.title
        if id == "settings" || title.contains("播放") || id == "danmu" || title.contains("弹幕") {
            sheet = .playback
        } else if id == "livetovod" || title.contains("直播") {
            sheet = .liveToVod
        } else if id == "order" || title.contains("排序") {
            sheet = .panOrder
        } else if id == "emby" || title.lowercased().contains("emby") {
            sheet = .emby
        } else if id == "backup" || title.contains("备份") {
            sheet = .backup
        } else {
            showToast("「\(title)」请在猫源客户端中配置")
        }
    }

    // MARK: - 直播站点

    private func liveSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("直播站点", subtitle: "共 \(bundle.liveSites.count) 个")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(bundle.liveSites) { site in
                    Button {
                        sheet = .site(site)
                    } label: {
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(hex: site.category.tintHex).opacity(0.14))
                                Image(systemName: site.category.symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Color(hex: site.category.tintHex))
                            }
                            .frame(width: 30, height: 30)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(site.name)
                                    .font(.rex(13.5, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text(site.category.rawValue)
                                    .font(.rex(10.5, .regular))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.7)))
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
    }

    // MARK: - 全部站源

    private func sitesSection(_ bundle: CatSourceBundle) -> some View {
        let ordered = orderedSites()
        return VStack(alignment: .leading, spacing: 8) {
            sectionHeader("全部站源", subtitle: "共 \(bundle.sites.count) 个 · 点击站点设置 Cookie")
            VStack(alignment: .leading, spacing: 14) {
                ForEach(groupedSites(ordered)) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: group.category.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Color(hex: group.category.tintHex))
                            Text(group.category.rawValue)
                                .font(.rex(13, .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("\(group.sites.count)")
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textTertiary)
                            Spacer(minLength: 0)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                            ForEach(group.sites) { site in
                                Button {
                                    sheet = .site(site)
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(site.name)
                                            .font(.rex(12, .medium))
                                            .foregroundColor(siteEnabled(site) ? RexTheme.textPrimary : RexTheme.textTertiary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                        if siteConfigured(site) {
                                            Image(systemName: "pencil.circle.fill")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(RexTheme.accent)
                                        }
                                    }
                                    .padding(.horizontal, 6)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.white.opacity(siteEnabled(site) ? 0.62 : 0.32))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.55)))
        }
    }

    // MARK: - 配置读取辅助

    private func reloadConfig() {
        config = CatSourceConfigStore.shared.config(forKey: sourceKey)
    }

    private func providerSpecs() -> [CatSourceProviderSpec] {
        var result: [CatSourceProviderSpec] = []
        var seen = Set<String>()
        if let bundle = bundle {
            for entry in bundle.panEntries {
                let spec = CatSourceProviderSpec.spec(for: entry.id, fallbackTitle: entry.title)
                if seen.insert(spec.id).inserted { result.append(spec) }
            }
        }
        if result.isEmpty {
            for spec in CatSourceProviderSpec.all where seen.insert(spec.id).inserted {
                result.append(spec)
            }
        }
        return result
    }

    private func isConfigured(_ providerID: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(providerID)
        guard let bucket = config.credentials[id] else { return false }
        return bucket.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func configuredProviderCount(_ bundle: CatSourceBundle) -> Int {
        providerSpecs().filter { isConfigured($0.id) }.count
    }

    private func orderedSites() -> [CatSourceSite] {
        guard let bundle = bundle else { return [] }
        return CatSourceConfigStore.shared.orderedSites(bundle.sites, forKey: sourceKey)
    }

    private func groupedSites(_ sites: [CatSourceSite]) -> [CatSourceSiteGroup] {
        let order: [CatSourceSiteCategory] = [.live, .sports, .video, .pan, .search, .anime, .shortDrama, .audio, .config, .other]
        return order.compactMap { category in
            let list = sites.filter { $0.category == category }
            return list.isEmpty ? nil : CatSourceSiteGroup(category: category, sites: list)
        }
    }

    private func enabledSiteCount(_ bundle: CatSourceBundle) -> Int {
        bundle.sites.filter { siteEnabled($0) }.count
    }

    private func siteEnabled(_ site: CatSourceSite) -> Bool {
        config.sites[site.id]?.enabled ?? true
    }

    private func siteConfigured(_ site: CatSourceSite) -> Bool {
        config.sites[site.id]?.hasContent ?? false
    }

    // MARK: - 逻辑

    private func load() async {
        await MainActor.run {
            isLoading = true
            loadFailed = false
        }
        reloadConfig()
        let result = await CatSourceService.shared.bundle(for: resource)
        await MainActor.run {
            isLoading = false
            if let result = result {
                bundle = result
                loadFailed = false
            } else {
                loadFailed = true
            }
        }
    }

    private func statusColor(_ status: CatSourceStatus) -> Color {
        switch status {
        case .verified: return Color(hex: 0x3BA66B)
        case .mismatch: return Color(hex: 0xE8687A)
        case .unreachable: return Color(hex: 0xE8875A)
        case .unchecked: return RexTheme.textSecondary
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
