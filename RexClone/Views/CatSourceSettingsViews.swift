import SwiftUI
import UIKit

// MARK: - 猫源设置页共用头部

struct CatSourceSheetHeader: View {
    let title: String
    var trailing: String? = "完成"
    var onTrailing: (() -> Void)? = nil
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        HStack(spacing: 10) {
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
            }
            .buttonStyle(.plain)

            Text(title)
                .font(.rex(20, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if let trailing = trailing {
                Button {
                    onTrailing?()
                } label: {
                    Text(trailing)
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct CatSourceFieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.rex(12.5, .semibold))
            .foregroundColor(RexTheme.textSecondary)
    }
}

// MARK: - 网盘账号 / Cookie 编辑

struct CatSourceCredentialEditorView: View {
    let sourceKey: String
    let provider: CatSourceProviderSpec
    @Environment(\.presentationMode) private var presentationMode
    @State private var values: [String: String] = [:]
    @State private var loaded = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: provider.title, trailing: "保存") {
                        save()
                    }

                    headerCard

                    ForEach(provider.fields) { field in
                        fieldBlock(field)
                    }

                    Text(provider.hint)
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)

                    HStack(spacing: 12) {
                        Button {
                            clearAll()
                        } label: {
                            Text("清除")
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
                .padding(.top, 10)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear(perform: load)
    }

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: provider.tintHex).opacity(0.14))
                Image(systemName: provider.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: provider.tintHex))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(provider.title)
                    .font(.rex(16, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(configured ? "已配置 · 可随时修改或清除" : "未配置 · 填写后仅保存在本机")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(configured ? Color(hex: 0x3BA66B) : RexTheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
    }

    private var configured: Bool {
        CatSourceConfigStore.shared.isProviderConfigured(provider.id, forKey: sourceKey)
    }

    @ViewBuilder
    private func fieldBlock(_ field: CatSourceCredentialField) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CatSourceFieldLabel(text: field.label)

            if field.multiline {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: binding(for: field.key))
                        .font(.rex(13.5, .regular))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(minHeight: field.key == "cookie" ? 150 : 110)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))

                    if (values[field.key] ?? "").isEmpty {
                        Text(field.placeholder)
                            .font(.rex(13.5, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }
                }
            } else if field.secret {
                SecureField(field.placeholder, text: binding(for: field.key))
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
            } else {
                TextField(field.placeholder, text: binding(for: field.key))
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { values[key] ?? "" },
            set: { values[key] = $0 }
        )
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let store = CatSourceConfigStore.shared
        var next: [String: String] = [:]
        for field in provider.fields {
            next[field.key] = store.credential(provider: provider.id, field: field.key, forKey: sourceKey)
        }
        values = next
    }

    private func save() {
        let store = CatSourceConfigStore.shared
        var fields: [String: String] = [:]
        for field in provider.fields {
            let value = values[field.key] ?? ""
            store.setCredential(
                provider: provider.id,
                field: field.key,
                value: value,
                forKey: sourceKey
            )
            fields[field.key] = value
        }
        let key = sourceKey
        let providerID = provider.id
        Task {
            await CatSourceConfigBridge.shared.pushCredential(sourceKey: key, provider: providerID, fields: fields)
        }
        presentationMode.wrappedValue.dismiss()
    }

    private func clearAll() {
        CatSourceConfigStore.shared.clearProvider(provider.id, forKey: sourceKey)
        var fields: [String: String] = [:]
        for field in provider.fields { fields[field.key] = "" }
        let key = sourceKey
        let providerID = provider.id
        Task {
            await CatSourceConfigBridge.shared.pushCredential(sourceKey: key, provider: providerID, fields: fields)
        }
        values = [:]
        withAnimation { toast = "已清除 \(provider.title) 的配置" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            presentationMode.wrappedValue.dismiss()
        }
    }
}

// MARK: - 站源设置列表

struct CatSourceSitesSettingsView: View {
    let sourceKey: String
    let sourceName: String
    let sites: [CatSourceSite]
    @Environment(\.presentationMode) private var presentationMode
    @State private var settings: [String: CatSourceSiteSetting] = [:]
    @State private var editingSite: CatSourceSite?
    @State private var query = ""
    @State private var toast: String?

    private var filtered: [CatSourceSite] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return sites }
        return sites.filter {
            $0.name.lowercased().contains(q) || $0.id.lowercased().contains(q) || $0.category.rawValue.contains(q)
        }
    }

    private var enabledCount: Int {
        sites.filter { settings[$0.id]?.enabled ?? true }.count
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    CatSourceSheetHeader(title: "站源设置", trailing: "完成")

                    summaryCard

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        TextField("搜索站源名称 / 标识", text: $query)
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                    if filtered.isEmpty {
                        Text("没有匹配的站源")
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(filtered) { site in
                                siteRow(site)
                                if site.id != filtered.last?.id {
                                    RexDivider()
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
                    }

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear(perform: reload)
        .sheet(item: $editingSite, onDismiss: { reload() }) { site in
            CatSourceSiteEditorView(sourceKey: sourceKey, site: site)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(sourceName) · 已启用 \(enabledCount) / \(sites.count)")
                    .font(.rex(13, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button {
                    setAll(true)
                } label: {
                    Text("全部启用")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Button {
                    setAll(false)
                } label: {
                    Text("全部停用")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.9)))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            Text("点击站点右侧的铅笔可填写该站点的域名、Cookie 或账号密码。")
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
    }

    private func siteRow(_ site: CatSourceSite) -> some View {
        let setting = settings[site.id] ?? CatSourceSiteSetting()
        let configured = setting.hasContent
        return HStack(spacing: 10) {
            Button {
                editingSite = site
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
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text(subtitle(site, configured: configured))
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
                editingSite = site
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(RexTheme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { settings[site.id]?.enabled ?? true },
                set: { newValue in
                    var next = settings[site.id] ?? CatSourceSiteSetting()
                    next.enabled = newValue
                    settings[site.id] = next
                    CatSourceConfigStore.shared.setSiteEnabled(newValue, siteKey: site.id, forKey: sourceKey)
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x3BA66B)))
        }
        .padding(.vertical, 9)
    }

    private func subtitle(_ site: CatSourceSite, configured: Bool) -> String {
        var parts: [String] = [site.id]
        if let type = site.configType, !type.isEmpty {
            parts.append(configTypeTitle(type))
        }
        if configured { parts.append("已填写") }
        return parts.joined(separator: " · ")
    }

    private func configTypeTitle(_ type: String) -> String {
        switch type {
        case "cookie": return "Cookie"
        case "domain": return "域名"
        case "domain-cookie": return "域名 + Cookie"
        case "account": return "账号密码"
        case "tg": return "TG 配置"
        case "tgfilebot": return "TG 文件机器人"
        case "web-pages": return "网页入口"
        case "emby-spider": return "Emby 服务器"
        case "alist-video": return "Alist 服务器"
        case "fenxiang": return "分享资源"
        case "live2vod": return "直播点播"
        default: return "站点设置"
        }
    }

    private func reload() {
        let store = CatSourceConfigStore.shared
        var next: [String: CatSourceSiteSetting] = [:]
        for site in sites {
            next[site.id] = store.siteSetting(site.id, forKey: sourceKey)
        }
        settings = next
    }

    private func setAll(_ enabled: Bool) {
        let store = CatSourceConfigStore.shared
        store.setAllSites(sites.map { $0.id }, enabled: enabled, forKey: sourceKey)
        reload()
        withAnimation { toast = enabled ? "已全部启用" : "已全部停用" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation { if toast != nil { toast = nil } }
        }
    }
}

// MARK: - 单个站源编辑（按猫源自带类型适配：TG 频道 / 域名 / Cookie / 账号 / 网页入口 …）

struct CatSourceSiteEditorView: View {
    let sourceKey: String
    let site: CatSourceSite
    @Environment(\.presentationMode) private var presentationMode
    @State private var setting = CatSourceSiteSetting()
    @State private var options = CatSourceOptions()
    @State private var loaded = false
    @State private var toast: String?
    @State private var showEmbyEditor = false

    private var type: String { site.configType ?? "" }
    private var isTG: Bool { type == "tg" }
    private var isTGFile: Bool { type == "tgfilebot" }
    private var isTGChannel: Bool { site.id == "tgchannel" || site.id == "nodejs_tgchannel" }
    /// 豆儿 meta 里站点 key 不带 nodejs_ 前缀，唐三等带前缀；匹配源字段时统一去掉
    private var rawSiteKey: String {
        site.id.hasPrefix("nodejs_") ? String(site.id.dropFirst("nodejs_".count)) : site.id
    }
    private var isWebPages: Bool { type == "web-pages" }
    private var isDomain: Bool { type == "domain" }
    private var isDomainCookie: Bool { type == "domain-cookie" }
    private var isCookie: Bool { type == "cookie" }
    private var isAccount: Bool { type == "account" || type == "rrdyw" }
    private var isLive2Vod: Bool { type == "live2vod" }
    private var isFenxiang: Bool { type == "fenxiang" }
    private var isEmby: Bool { type == "emby-spider" }
    private var isAlist: Bool { type == "alist-video" }
    private var isKnownType: Bool {
        isTG || isTGFile || isWebPages || isDomain || isDomainCookie || isCookie
            || isAccount || isLive2Vod || isFenxiang || isEmby || isAlist
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: site.name, trailing: "保存") {
                        save()
                    }

                    headerCard

                    VStack(spacing: 0) {
                        RexToggleRow(title: "启用该站源", subtitle: "关闭后猫源会跳过这个站点", isOn: $setting.enabled, tint: Color(hex: 0x3BA66B))
                        if !isKnownType {
                            RexDivider()
                            RexToggleRow(title: "参与搜索", subtitle: "在猫源搜索结果中显示", isOn: $setting.searchable)
                            RexDivider()
                            RexToggleRow(title: "快捷搜索", subtitle: "首页快捷搜索时调用", isOn: $setting.quickSearch)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

                    if isTG || isTGFile {
                        tgFields
                    } else if isWebPages {
                        webPagesFields
                    } else if isLive2Vod {
                        live2VodFields
                    } else if isFenxiang {
                        fenxiangFields
                    } else if isEmby {
                        embyFields
                    } else if isAlist {
                        alistFields
                    } else if isDomain || isDomainCookie || isCookie || isAccount {
                        standardFields
                    } else {
                        unknownTypeNote
                    }

                    if !isEmby {
                        actionButtons
                    }

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear(perform: load)
        .sheet(isPresented: $showEmbyEditor) {
            CatSourceEmbyEditorView(sourceKey: sourceKey)
        }
    }

    // MARK: - 头部

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: site.category.tintHex).opacity(0.14))
                Image(systemName: site.category.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: site.category.tintHex))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(site.name)
                    .font(.rex(16, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("源自带配置 · \(typeTitle)")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
    }

    private var typeTitle: String {
        switch type {
        case "tg": return isTGChannel ? "TG 频道" : "TG 搜"
        case "tgfilebot": return "TG 文件机器人"
        case "web-pages": return "网页入口"
        case "domain": return "域名"
        case "domain-cookie": return "域名 + Cookie"
        case "cookie": return "Cookie"
        case "account": return "账号密码"
        case "rrdyw": return "人人账号"
        case "live2vod": return "直播点播"
        case "fenxiang": return "115 分享资源"
        case "emby-spider": return "Emby 服务器"
        case "alist-video": return "Alist 服务器"
        default: return "站点设置"
        }
    }

    // MARK: - TG 配置（tgsou / tgchannel / tgfilebot）

    private var tgFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            fieldCard(title: "基本设置") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "TG 域名")
                        textField("请输入 TG 域名", text: $setting.url, keyboard: .URL)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "单频道资源数量")
                        textField("留空表示不限制", text: $setting.count, keyboard: .numberPad)
                    }
                    if isTGFile {
                        VStack(alignment: .leading, spacing: 6) {
                            CatSourceFieldLabel(text: "访问密码")
                            secureField("TGFileBot password，可留空", text: $setting.password)
                        }
                    }
                    Toggle(isOn: $setting.showPic) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("显示图片")
                                .font(.rex(14.5, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("关闭后该站点结果不展示图片")
                                .font(.rex(10.5, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x3BA66B)))
                }
            }

            channelListCard
        }
    }

    private var channelListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("频道列表")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text("最多配置 50 个频道")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
            }

            if setting.channels.isEmpty {
                Text(isTGChannel ? "还没有频道，点击下方按钮添加" : "至少添加一个频道")
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .padding(.vertical, 6)
            }

            ForEach(Array(setting.channels.enumerated()), id: \.element.key) { index, channel in
                HStack(spacing: 8) {
                    TextField("名称", text: Binding(
                        get: { index < setting.channels.count ? setting.channels[index].name : "" },
                        set: { if index < setting.channels.count { setting.channels[index].name = $0 } }
                    ))
                    .font(.rex(13.5, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))

                    TextField("频道ID", text: Binding(
                        get: { index < setting.channels.count ? setting.channels[index].channelID : "" },
                        set: { if index < setting.channels.count { setting.channels[index].channelID = $0 } }
                    ))
                    .font(.rex(13.5, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))

                    if setting.channels.count > 1 || isTGChannel {
                        Button {
                            deleteChannel(at: index)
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
            }

            Button {
                guard setting.channels.count < 50 else {
                    showToast("最多配置 50 个频道")
                    return
                }
                setting.channels.append(CatSourceChannel())
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("添加频道")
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
    }

    // MARK: - 网页入口（豆儿 baseset 的 webPages）

    private var webPagesFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("网页入口")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text("通用配置 / 弹幕服务 为内置入口")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
            }
            ForEach(Array(options.webPages.enumerated()), id: \.element.id) { index, page in
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("名称，例如 Apple Music", text: Binding(
                            get: { index < options.webPages.count ? options.webPages[index].name : "" },
                            set: { if index < options.webPages.count { options.webPages[index].name = $0 } }
                        ))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))

                        Button {
                            if index < options.webPages.count { options.webPages.remove(at: index) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                        }
                        .buttonStyle(.plain)
                    }
                    TextField("https://example.com/", text: Binding(
                        get: { index < options.webPages.count ? options.webPages[index].url : "" },
                        set: { if index < options.webPages.count { options.webPages[index].url = $0 } }
                    ))
                    .font(.rex(13, .regular))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
            }
            Button {
                options.webPages.append(CatSourceWebPage())
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("添加网页")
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
    }

    // MARK: - 直播点播 / 分享资源

    private var live2VodFields: some View {
        sourceListCard(title: "直播源列表", addTitle: "添加直播源", namePlaceholder: "名称", urlPlaceholder: "直播源URL (m3u/txt)") {
            setting.sources.append(CatSourceSourceItem())
        }
    }

    private var fenxiangFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            fieldCard(title: "基本设置") {
                VStack(alignment: .leading, spacing: 6) {
                    CatSourceFieldLabel(text: "TG 域名")
                    textField("请输入TG域名", text: $setting.url, keyboard: .URL)
                }
            }
            sourceListCard(title: "115 资源列表", addTitle: "添加资源", namePlaceholder: "例如：国漫合集", urlPlaceholder: "https://115cdn.com/s/...") {
                setting.sources.append(CatSourceSourceItem())
            }
        }
    }

    private func sourceListCard(title: String, addTitle: String, namePlaceholder: String, urlPlaceholder: String, add: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.rex(13.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            if setting.sources.isEmpty {
                Text("还没有条目，点击下方按钮添加")
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
            }
            ForEach(Array(setting.sources.enumerated()), id: \.element.id) { index, _ in
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        TextField(namePlaceholder, text: Binding(
                            get: { index < setting.sources.count ? setting.sources[index].name : "" },
                            set: { if index < setting.sources.count { setting.sources[index].name = $0 } }
                        ))
                        .font(.rex(13.5, .medium))
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))

                        Button {
                            if index < setting.sources.count { setting.sources.remove(at: index) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                        }
                        .buttonStyle(.plain)
                    }
                    TextField(urlPlaceholder, text: Binding(
                        get: { index < setting.sources.count ? setting.sources[index].url : "" },
                        set: { if index < setting.sources.count { setting.sources[index].url = $0 } }
                    ))
                    .font(.rex(13, .regular))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
            }
            Button(action: add) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(addTitle)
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
    }

    // MARK: - Emby / Alist

    private var embyFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Emby 服务器")
                .font(.rex(13.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("Emby 服务器包含地址、账号、密码与 Logo，在「Emby 服务器」页面中维护。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showEmbyEditor = true
            } label: {
                Text("打开 Emby 服务器设置")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
    }

    private var alistFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            fieldCard(title: "Alist 服务器") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "服务器地址")
                        textField("例如：http://127.0.0.1:8080", text: $setting.url, keyboard: .URL)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "账号")
                        textField("请输入账号", text: $setting.username)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "密码")
                        secureField("可留空", text: $setting.password)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "Token（可选）")
                        textField("已有 Alist token 时可直接填写，优先于账号密码", text: $setting.cookie)
                    }
                }
            }
        }
    }

    // MARK: - 域名 / Cookie / 账号

    private var unknownTypeNote: some View {
        Text("该站源由猫源自带，没有额外的域名或 Cookie 配置；可在配置中心的「站源设置」中启用、停用与调整顺序。")
            .font(.rex(12.5, .regular))
            .foregroundColor(RexTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
    }

    private var standardFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isDomain || isDomainCookie {
                VStack(alignment: .leading, spacing: 6) {
                    CatSourceFieldLabel(text: "域名")
                    textField("请输入域名", text: $setting.url, keyboard: .URL)
                }
            }
            if isAccount {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: type == "rrdyw" ? "人人账号" : "账号")
                        textField(type == "rrdyw" ? "请输入人人账号" : "请输入站点账号", text: $setting.username)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        CatSourceFieldLabel(text: "密码")
                        secureField("请输入站点密码", text: $setting.password)
                    }
                }
                if type == "account" {
                    Text("可选账号，留空则使用默认配置")
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            if isCookie || isDomainCookie {
                VStack(alignment: .leading, spacing: 6) {
                    CatSourceFieldLabel(text: cookieLabel)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $setting.cookie)
                            .font(.rex(13.5, .regular))
                            .foregroundColor(RexTheme.textPrimary)
                            .frame(minHeight: 120)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                        if setting.cookie.isEmpty {
                            Text(cookiePlaceholder)
                                .font(.rex(13.5, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
            if isDomain {
                Text("留空表示使用猫源默认域名")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
    }

    private var cookieLabel: String {
        switch rawSiteKey {
        case "guanying": return "app_auth"
        case "123ypzysq": return "bbs_token"
        case "doubi": return "SESSDATA"
        default: return "Cookie"
        }
    }

    private var cookiePlaceholder: String {
        switch rawSiteKey {
        case "doubi": return "SESSDATA=...; bili_jct=..."
        default: return "粘贴该站点的 Cookie"
        }
    }

    // MARK: - 共用控件

    private func fieldCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.rex(13.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
    }

    private func textField(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        TextField(placeholder, text: text)
            .font(.rex(14, .medium))
            .foregroundColor(RexTheme.textPrimary)
            .autocapitalization(.none)
            .disableAutocorrection(true)
            .keyboardType(keyboard)
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
    }

    private func secureField(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField(placeholder, text: text)
            .font(.rex(14, .medium))
            .foregroundColor(RexTheme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                load()
                withAnimation { toast = "已恢复上次保存的内容" }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    withAnimation { if toast != nil { toast = nil } }
                }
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
    }

    // MARK: - 数据

    private func deleteChannel(at index: Int) {
        guard index < setting.channels.count else { return }
        setting.channels.remove(at: index)
    }

    private func load() {
        let store = CatSourceConfigStore.shared
        setting = store.siteSetting(site.id, forKey: sourceKey)
        options = store.config(forKey: sourceKey).options
        loaded = true
    }

    private func save() {
        if isTG || isTGFile {
            let filled = setting.channels.filter { !$0.channelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if !isTGChannel && filled.isEmpty {
                showToast("请至少添加一个频道")
                return
            }
            if filled.contains(where: { $0.channelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                showToast("请输入频道 ID")
                return
            }
            if filled.count > 50 {
                showToast("最多配置 50 个频道")
                return
            }
            setting.channels = filled
        }
        if isWebPages {
            let store = CatSourceConfigStore.shared
            var opts = store.config(forKey: sourceKey).options
            opts.webPages = options.webPages.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            store.setOptions(opts, forKey: sourceKey)
        }
        CatSourceConfigStore.shared.setSiteSetting(setting, siteKey: site.id, forKey: sourceKey)
        presentationMode.wrappedValue.dismiss()
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 播放选项

struct CatSourcePlaybackOptionsView: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var options = CatSourceOptions()
    @State private var loaded = false

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "播放选项", trailing: "保存") {
                        save()
                    }

                    VStack(spacing: 0) {
                        RexToggleRow(title: "显示极速线路", subtitle: "在播放线路中显示极速线路", isOn: $options.showTranscode)
                        RexDivider()
                        RexToggleRow(title: "自动推送弹幕", subtitle: "播放时自动加载弹幕", isOn: $options.autoDanmaku)
                        RexDivider()
                        RexSettingsPickerRow(
                            title: "网盘播放代理模式",
                            options: ["兼容模式", "优化模式"],
                            selection: Binding(
                                get: { options.proxyMode == "smart" ? 1 : 0 },
                                set: { options.proxyMode = $0 == 1 ? "smart" : "legacy" }
                            )
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

                    Text("以上选项对应猫源配置中心的「播放选项」，保存后仅保存在本机。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)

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

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            options = CatSourceConfigStore.shared.config(forKey: sourceKey).options
        }
    }

    private func save() {
        CatSourceConfigStore.shared.setOptions(options, forKey: sourceKey)
        RexLog.info(.cat, "猫源设置：保存播放选项")
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - 直播 DIY

struct CatSourceLiveToVodView: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var options = CatSourceOptions()
    @State private var loaded = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "直播 DIY", trailing: "保存") {
                        save()
                    }

                    CatSourceFieldLabel(text: "直播地址 / 本地路径 / 多源列表")
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: Binding(
                            get: { options.liveToVodURL },
                            set: { options.liveToVodURL = $0 }
                        ))
                        .font(.rex(13.5, .regular))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(minHeight: 140)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))

                        if options.liveToVodURL.isEmpty {
                            Text("粘贴直播源地址（支持 .txt 分组,#genre# 与 m3u/m3u8，多源可一行一个）")
                                .font(.rex(13.5, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }

                    Text("对应猫源配置中心的「直播 DIY」，保存后仅保存在本机。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)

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

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            options = CatSourceConfigStore.shared.config(forKey: sourceKey).options
        }
    }

    private func save() {
        CatSourceConfigStore.shared.setOptions(options, forKey: sourceKey)
        RexLog.info(.cat, "猫源设置：保存直播 DIY")
        withAnimation { toast = "直播地址已保存" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            presentationMode.wrappedValue.dismiss()
        }
    }
}

// MARK: - 网盘排序

struct CatSourcePanOrderView: View {
    let sourceKey: String
    let providers: [CatSourceProviderSpec]
    @Environment(\.presentationMode) private var presentationMode
    @State private var order: [String] = []
    @State private var loaded = false

    private var orderedProviders: [CatSourceProviderSpec] {
        var result: [CatSourceProviderSpec] = []
        for id in order {
            if let p = providers.first(where: { $0.id == id }), !result.contains(where: { $0.id == id }) {
                result.append(p)
            }
        }
        for p in providers where !result.contains(where: { $0.id == p.id }) {
            result.append(p)
        }
        return result
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "网盘排序", trailing: "保存") {
                        save()
                    }

                    Text("越靠前的网盘越优先用于解析播放，点击右侧按钮调整顺序。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .padding(.horizontal, 6)

                    VStack(spacing: 0) {
                        ForEach(Array(orderedProviders.enumerated()), id: \.element.id) { index, provider in
                            HStack(spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.rex(13, .bold))
                                    .foregroundColor(RexTheme.textTertiary)
                                    .frame(width: 22)
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(hex: provider.tintHex).opacity(0.14))
                                    Image(systemName: provider.symbol)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color(hex: provider.tintHex))
                                }
                                .frame(width: 30, height: 30)
                                Text(provider.title)
                                    .font(.rex(14.5, .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                Spacer(minLength: 0)
                                Button {
                                    move(index, -1)
                                } label: {
                                    Image(systemName: "arrow.up")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(index == 0 ? RexTheme.textTertiary.opacity(0.5) : RexTheme.accent)
                                        .frame(width: 30, height: 30)
                                        .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                                }
                                .buttonStyle(.plain)
                                .disabled(index == 0)

                                Button {
                                    move(index, 1)
                                } label: {
                                    Image(systemName: "arrow.down")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(index == orderedProviders.count - 1 ? RexTheme.textTertiary.opacity(0.5) : RexTheme.accent)
                                        .frame(width: 30, height: 30)
                                        .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                                }
                                .buttonStyle(.plain)
                                .disabled(index == orderedProviders.count - 1)
                            }
                            .padding(.vertical, 9)
                            if provider.id != orderedProviders.last?.id {
                                RexDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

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

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let saved = CatSourceConfigStore.shared.config(forKey: sourceKey).options.panPriority
            order = saved.isEmpty ? providers.map { $0.id } : saved
        }
    }

    private func move(_ index: Int, _ delta: Int) {
        var list = orderedProviders.map { $0.id }
        let target = index + delta
        guard target >= 0, target < list.count else { return }
        list.swapAt(index, target)
        order = list
    }

    private func save() {
        var options = CatSourceConfigStore.shared.config(forKey: sourceKey).options
        options.panPriority = orderedProviders.map { $0.id }
        CatSourceConfigStore.shared.setOptions(options, forKey: sourceKey)
        RexLog.info(.cat, "猫源设置：保存网盘排序")
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - Emby 服务器

struct CatSourceEmbyEditorView: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var servers: [CatSourceEmbyServer] = []
    @State private var name = ""
    @State private var host = ""
    @State private var username = ""
    @State private var password = ""
    @State private var loaded = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "Emby 服务器", trailing: "保存") {
                        save()
                    }

                    if servers.isEmpty {
                        Text("还没有添加 Emby 服务器")
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(Array(servers.enumerated()), id: \.element.id) { index, server in
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(RexTheme.accent.opacity(0.12))
                                        Image(systemName: "server.rack")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(RexTheme.accent)
                                    }
                                    .frame(width: 38, height: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(server.name.isEmpty ? "Emby \(index + 1)" : server.name)
                                            .font(.rex(14.5, .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(server.host.isEmpty ? "未填写地址" : server.host)
                                            .font(.rex(11.5, .regular))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    Button {
                                        servers.removeAll { $0.id == server.id }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(Color(hex: 0xE8687A))
                                            .frame(width: 32, height: 32)
                                            .background(Circle().fill(RexTheme.surfaceStyle(0.85)))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("添加服务器")
                            .font(.rex(14, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        CatSourceFieldLabel(text: "名称")
                        TextField("例如：家里 NAS", text: $name)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                        CatSourceFieldLabel(text: "服务器地址")
                        TextField("http://192.168.1.10:8096", text: $host)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.URL)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                        CatSourceFieldLabel(text: "用户名")
                        TextField("Emby 用户名", text: $username)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))
                        CatSourceFieldLabel(text: "密码")
                        SecureField("密码可为空", text: $password)
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))

                        Button {
                            addServer()
                        } label: {
                            Text("添加到列表")
                                .font(.rex(14, .semibold))
                                .foregroundColor(RexTheme.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))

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

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            servers = CatSourceConfigStore.shared.config(forKey: sourceKey).embyServers
        }
    }

    private func addServer() {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            withAnimation { toast = "请先填写服务器地址" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                withAnimation { if toast != nil { toast = nil } }
            }
            return
        }
        var server = CatSourceEmbyServer()
        server.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        server.host = trimmedHost
        server.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        server.password = password
        servers.append(server)
        name = ""
        host = ""
        username = ""
        password = ""
    }

    private func save() {
        CatSourceConfigStore.shared.setEmbyServers(servers, forKey: sourceKey)
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - 配置备份

struct CatSourceBackupView: View {
    let sourceKey: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var jsonText = ""
    @State private var toast: String?
    @State private var showResetConfirm = false

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    CatSourceSheetHeader(title: "配置备份", trailing: "完成")

                    Text("导出内容包含 Cookie、Token 等敏感信息，请勿分享给他人。")
                        .font(.rex(11.5, .medium))
                        .foregroundColor(Color(hex: 0xE8875A))
                        .padding(.horizontal, 6)

                    TextEditor(text: $jsonText)
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(minHeight: 260)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.88)))

                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = jsonText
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
                                jsonText = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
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

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .onAppear {
            jsonText = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
        }
        .alert("重置全部设置？", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) {
                CatSourceConfigStore.shared.reset(forKey: sourceKey)
                jsonText = CatSourceConfigStore.shared.exportJSON(forKey: sourceKey)
                showToast("已重置全部设置")
            }
        } message: {
            Text("将清除该猫源在本机保存的 Cookie、站源设置与综合设置，无法恢复。")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
