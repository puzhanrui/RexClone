import SwiftUI
import UIKit

// MARK: - 猫源详情（设置 / 账号 Cookie / 站源设置 / 直播站点）

private enum CatSourceSheet: Identifiable {
    case configCenter(CatSourceSite)
    case sourcePage(CatSourceSite)
    case site(CatSourceSite)

    var id: String {
        switch self {
        case .configCenter(let site): return "center-\(site.id)"
        case .sourcePage(let site): return "source-\(site.id)"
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
    @State private var sourceConfiguredCount: Int?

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
        .sheet(item: $sheet, onDismiss: {
            reloadConfig()
            Task { await refreshSourceConfig() }
        }) { item in
            sheetContent(item)
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: CatSourceSheet) -> some View {
        switch item {
        case .configCenter(let site):
            if let bundle = bundle {
                CatSourceConfigCenterView(resource: resource, bundle: bundle, site: site, sourceKey: sourceKey)
            } else {
                EmptyView()
            }
        case .sourcePage(let site):
            if let bundle = bundle {
                CatSourceNodePageView(resource: resource, bundle: bundle, site: site, sourceKey: sourceKey)
            } else {
                EmptyView()
            }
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
                    Image(systemName: "pawprint.fill")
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
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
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
        .background(Capsule().fill(RexTheme.surfaceStyle(0.8)))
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
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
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
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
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

    // MARK: - 直播站点

    private func liveSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("直播站点", subtitle: "共 \(bundle.liveSites.count) 个")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(bundle.liveSites) { site in
                    Button {
                        openSite(site)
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
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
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
            sectionHeader("全部站源", subtitle: "共 \(bundle.sites.count) 个 · 点击站点进入配置")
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
                                    openSite(site)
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
                                            .fill(RexTheme.surfaceStyle(siteEnabled(site) ? 0.62 : 0.32))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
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
        if let sourceCount = sourceConfiguredCount { return sourceCount }
        return providerSpecs().filter { isConfigured($0.id) }.count
    }

    /// 读取源自己配置中心里的网盘账号状态（用户可能是在源页面 /website 里添加的 Cookie）
    @MainActor
    private func refreshSourceConfig() async {
        let count = await CatSourceConfigBridge.shared.syncFromSource(resource: resource)
        if let count = count {
            sourceConfiguredCount = count
            reloadConfig()
        }
    }

    private func orderedSites() -> [CatSourceSite] {
        guard let bundle = bundle else { return [] }
        return CatSourceConfigStore.shared.orderedSites(bundle.sites, forKey: sourceKey)
    }

    private func openSite(_ site: CatSourceSite) {
        guard let bundle = bundle else {
            sheet = .site(site)
            return
        }
        if site.id == bundle.configCenterSiteID {
            // 配置中心入口站点：直接展示源自己的入口页（豆儿 /homepage 选项页、唐三 /website 配置中心）
            if !bundle.sourceScript.isEmpty {
                sheet = .sourcePage(site)
            } else {
                sheet = .configCenter(site)
            }
            return
        }
        // 豆儿这类源在 /website 里自带每个站点的设置弹窗：同样直接打开源页面并定位到该站点，
        // 不再用 App 自绘的表单去改写源里的设置项。
        if bundle.configMode == .webPages, !bundle.sourceScript.isEmpty {
            sheet = .sourcePage(site)
            return
        }
        sheet = .site(site)
    }

    private func groupedSites(_ sites: [CatSourceSite]) -> [CatSourceSiteGroup] {
        let order: [CatSourceSiteCategory] = [.config, .live, .sports, .video, .pan, .search, .anime, .shortDrama, .audio, .other]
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
        var nodeSites: [CatSourceSite] = []
        if let result, result.sites.isEmpty {
            // CatVod Node 源（如 youtube.js）没有静态 meta 站点表，站点要走内嵌 Node 的 /config 读取
            nodeSites = await CatSourceService.shared.nodeSpiderSites(for: resource)
        }
        await MainActor.run {
            isLoading = false
            if let result = result {
                bundle = nodeSites.isEmpty ? result : result.withSites(nodeSites)
                loadFailed = false
            } else {
                loadFailed = true
            }
        }
        if bundle != nil {
            await refreshSourceConfig()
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
