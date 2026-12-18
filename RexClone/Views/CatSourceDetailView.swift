import SwiftUI
import UIKit

// MARK: - 猫源详情（站源 / 网盘登录 / 设置 / 直播站点）

struct CatSourceDetailView: View {
    let resource: RexResource
    @EnvironmentObject private var router: RexRouter
    @State private var bundle: CatSourceBundle?
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var toast: String?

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
                        if !bundle.panEntries.isEmpty {
                            panSection(bundle)
                        }
                        if !bundle.settingEntries.isEmpty || !bundle.configTabs.isEmpty {
                            settingsSection(bundle)
                        }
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
                    statPill("\(bundle.liveSites.count)", "直播站点")
                    statPill("\(bundle.panEntries.count)", "网盘登录")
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

    // MARK: - 网盘登录

    private func panSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("网盘登录", subtitle: "来自猫源配置中心 · 点击打开登录页")
            RexSettingsGroup {
                ForEach(bundle.panEntries) { entry in
                    Button {
                        openPan(entry)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color(hex: 0x4E9BF0).opacity(0.14))
                                Image(systemName: "cloud.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color(hex: 0x4E9BF0))
                            }
                            .frame(width: 32, height: 32)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.rex(15, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                Text(panDetail(entry))
                                    .font(.rex(10.5, .regular))
                                    .foregroundColor(RexTheme.textTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Text(entry.loginURL == nil ? "未提供" : "登录")
                                .font(.rex(12.5, .semibold))
                                .foregroundColor(entry.loginURL == nil ? RexTheme.textTertiary : RexTheme.accent)
                            Image(systemName: entry.loginURL == nil ? "minus" : "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if entry.id != bundle.panEntries.last?.id {
                        RexDivider()
                    }
                }
            }
        }
    }

    private func panDetail(_ entry: CatSourcePanEntry) -> String {
        guard let link = entry.loginURL, !link.isEmpty else { return "需在猫源配置中心登录" }
        return link
    }

    private func openPan(_ entry: CatSourcePanEntry) {
        guard let link = entry.loginURL, let url = URL(string: link) else {
            showToast("该网盘需在猫源配置中心登录")
            return
        }
        UIApplication.shared.open(url)
    }

    // MARK: - 设置

    private func settingsSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("设置", subtitle: bundle.hasConfigCenter ? "来自猫源配置中心" : nil)
            RexSettingsGroup {
                if !bundle.configTabs.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(bundle.configTabs) { tab in
                                HStack(spacing: 5) {
                                    Image(systemName: "slider.horizontal.3")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(RexTheme.accent)
                                    Text(tab.title)
                                        .font(.rex(12, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(RexTheme.accent.opacity(0.10)))
                            }
                        }
                        .padding(.vertical, 10)
                    }
                    if !bundle.settingEntries.isEmpty {
                        RexDivider()
                    }
                }
                ForEach(bundle.settingEntries) { entry in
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
                    }
                    .padding(.vertical, 10)
                    if entry.id != bundle.settingEntries.last?.id {
                        RexDivider()
                    }
                }
            }
        }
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

    // MARK: - 直播站点

    private func liveSection(_ bundle: CatSourceBundle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("直播站点", subtitle: "共 \(bundle.liveSites.count) 个")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(bundle.liveSites) { site in
                    Button {
                        showToast("\(site.name) · 猫源站源")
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
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("全部站源", subtitle: "共 \(bundle.sites.count) 个")
            VStack(alignment: .leading, spacing: 14) {
                ForEach(bundle.groupedSites) { group in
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
                                Text(site.name)
                                    .font(.rex(12, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .padding(.horizontal, 6)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.62)))
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.55)))
        }
    }

    // MARK: - 逻辑

    private func load() async {
        await MainActor.run {
            isLoading = true
            loadFailed = false
        }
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
