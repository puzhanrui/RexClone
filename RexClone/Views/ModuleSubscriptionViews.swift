import SwiftUI

enum RexDateFormat {
    static let short: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()
}

// MARK: - 模块订阅列表

struct ModuleSubscriptionsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var showAdd = false
    @State private var showSortSheet = false
    @State private var urlText = ""
    @State private var busy = false
    @State private var toast: String?

    private var enabledWidgets: [RexSubscriptionWidget] {
        let enabled = store.allWidgets.map { $0.widget }.filter { store.isEnabled($0) }
        return store.orderedWidgets(enabled)
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "模块订阅", trailing: "添加") { showAdd = true }

                    if !enabledWidgets.isEmpty {
                        Button {
                            showSortSheet = true
                        } label: {
                            sortEntryCard
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    if store.subscriptions.isEmpty {
                        emptyCard
                    } else {
                        VStack(spacing: 12) {
                            ForEach(store.subscriptions) { sub in
                                Button {
                                    router.push(.subscriptionDetail(sub.url))
                                } label: {
                                    subscriptionCard(sub)
                                }
                                .buttonStyle(RexPressStyle())
                                .contextMenu {
                                    Button {
                                        Task { await refresh(sub) }
                                    } label: {
                                        Label("刷新订阅", systemImage: "arrow.clockwise")
                                    }
                                    Button(role: .destructive) {
                                        store.remove(sub)
                                        showToast("已删除订阅")
                                    } label: {
                                        Label("删除订阅", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    RexSettingsNote(text: "订阅源遵循 ForwardWidget 规范，提供一组可执行的模块脚本。添加订阅后，模块可在模块页、资源库与搜索中使用。")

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
        .sheet(isPresented: $showSortSheet) {
            ModuleSortSheet(widgets: enabledWidgets)
        }
    }

    /// 模块排序入口：资源库原来的排序按钮移到这里（管理页）。
    private var sortEntryCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(RexTheme.accent.opacity(0.12))
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("模块排序")
                    .font(.rex(14.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("调整资源库中模块的显示顺序")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
        )
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "shippingbox")
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text("暂无模块订阅")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("添加订阅源后即可使用其中的模块")
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
            Button {
                urlText = RexSubscriptionStore.defaultSubscriptionURL
                showAdd = true
            } label: {
                Text("添加订阅")
                    .font(.rex(14, .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 22)
                    .frame(height: 38)
                    .background(Capsule().fill(RexTheme.accent))
            }
            .buttonStyle(RexPressStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func subscriptionCard(_ sub: RexSubscription) -> some View {
        HStack(spacing: 12) {
            RexRemoteImage(urlString: sub.logo.isEmpty ? sub.icon : sub.logo)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(sub.name.isEmpty ? "未命名订阅" : sub.name)
                    .font(.rex(15.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                if !sub.summary.isEmpty {
                    Text(sub.summary)
                        .font(.rex(12, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(2)
                }
                Text("\(sub.widgets.count) 个模块 · 更新于 \(RexDateFormat.short.string(from: sub.updatedAt))")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private var addSheet: some View {
        ZStack {
            RexPageBackground()
            VStack(alignment: .leading, spacing: 16) {
                Text("添加订阅")
                    .font(.rex(20, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 18)

                Text("请输入订阅源地址。")
                    .font(.rex(13, .regular))
                    .foregroundColor(RexTheme.textSecondary)

                TextField("订阅源地址", text: $urlText)
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                Button {
                    urlText = RexSubscriptionStore.defaultSubscriptionURL
                } label: {
                    Text("使用默认订阅：宝宝巴士＋乐园")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)

                HStack(spacing: 12) {
                    Button {
                        showAdd = false
                        urlText = ""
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
                        Task { await add() }
                    } label: {
                        Text(busy ? "添加中…" : "添加")
                            .font(.rex(15, .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())
                    .disabled(busy)
                }

                Spacer()
            }
            .padding(.horizontal, 18)
        }
    }

    @MainActor
    private func add() async {
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("请输入订阅源地址")
            return
        }
        busy = true
        defer { busy = false }
        do {
            let sub = try await store.addSubscription(trimmed)
            urlText = ""
            showAdd = false
            showToast("已添加订阅：\(sub.name)")
        } catch {
            showToast("添加失败：\(error.localizedDescription)")
        }
    }

    @MainActor
    private func refresh(_ sub: RexSubscription) async {
        do {
            let fresh = try await store.refresh(sub)
            showToast("已刷新订阅：\(fresh.name)")
        } catch {
            showToast("刷新失败：\(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 订阅详情

struct ModuleSubscriptionDetailView: View {
    let subscriptionURL: String
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var toast: String?
    @State private var refreshing = false

    private var sub: RexSubscription? { store.subscription(forURL: subscriptionURL) }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: sub?.name ?? "订阅详情", trailing: "刷新") {
                        Task { await refresh() }
                    }

                    if let sub = sub {
                        headerCard(sub)

                        RexSettingsSectionTitle(text: "模块")

                        VStack(spacing: 10) {
                            ForEach(sub.widgets) { widget in
                                widgetRow(widget)
                            }
                        }

                        RexSettingsNote(text: "关闭开关后，该模块不会出现在搜索与资源库中。")
                    } else {
                        RexEmptyState(symbol: "tray", title: "订阅不存在", message: "该订阅已被删除")
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
    }

    private func headerCard(_ sub: RexSubscription) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                RexRemoteImage(urlString: sub.logo.isEmpty ? sub.icon : sub.logo)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(sub.name.isEmpty ? "未命名订阅" : sub.name)
                        .font(.rex(18, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("\(sub.widgets.count) 个模块")
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if !sub.summary.isEmpty {
                Text(sub.summary)
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("来源：\(sub.url)")
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func widgetRow(_ widget: RexSubscriptionWidget) -> some View {
        HStack(spacing: 10) {
            Button {
                let title = widget.title.isEmpty ? widget.id : widget.title
                if let resource = CatSourceResolver.catSourceResource(forURL: widget.url, title: title) {
                    router.push(.catSourceDetail(resource))
                } else {
                    router.push(.widgetDetail(widget.url))
                }
            } label: {
                HStack(spacing: 12) {
                    RexWidgetIcon(widget: widget)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(widget.title.isEmpty ? widget.id : widget.title)
                            .font(.rex(14.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        if !widget.summary.isEmpty {
                            Text(widget.summary)
                                .font(.rex(11.5, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Text(versionLine(widget))
                            .font(.rex(10.5, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { store.isEnabled(widget) },
                set: { _ in store.toggle(widget) }
            ))
            .labelsHidden()
            .tint(RexTheme.accent)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
    }

    private func versionLine(_ widget: RexSubscriptionWidget) -> String {
        var parts: [String] = []
        if !widget.version.isEmpty { parts.append("v\(widget.version)") }
        if !widget.author.isEmpty { parts.append(widget.author) }
        if !widget.requiredVersion.isEmpty { parts.append("需 Rex \(widget.requiredVersion)") }
        return parts.joined(separator: " · ")
    }

    @MainActor
    private func refresh() async {
        guard let sub = sub, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let fresh = try await store.refresh(sub)
            showToast("已刷新：\(fresh.widgets.count) 个模块")
        } catch {
            showToast("刷新失败：\(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 模块详情

struct ModuleWidgetDetailView: View {
    let widgetURL: String
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var meta: RexWidgetMetadata?
    @State private var loading = true
    @State private var errorText: String?
    @State private var toast: String?

    private var widget: RexSubscriptionWidget? { store.widget(forURL: widgetURL) }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: widget?.title ?? "模块详情", trailing: "刷新") {
                        Task { await reload(force: true) }
                    }

                    if loading && meta == nil {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else if let meta = meta {
                        headerCard(meta, widget: widget)

                        if !meta.globalParams.isEmpty {
                            RexSettingsSectionTitle(text: "全局参数")
                            VStack(spacing: 8) {
                                ForEach(meta.globalParams) { param in
                                    RexWidgetParamRow(
                                        param: param,
                                        value: widget.map { store.globalParamValue(param, widget: $0) } ?? param.value,
                                        onChange: { value in
                                            if let w = widget { store.setGlobalParam(param.name, value: value, widget: w) }
                                        }
                                    )
                                }
                            }
                        }

                        RexSettingsSectionTitle(text: "模块（\(meta.modules.count)）")

                        if meta.modules.isEmpty {
                            Text("该模块没有可用的功能")
                                .font(.rex(13, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                                .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(meta.modules) { m in
                                    moduleRow(m)
                                }
                            }
                        }

                        Button {
                            Task { await deleteWidget() }
                        } label: {
                            Text("删除模块")
                                .font(.rex(14, .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                        }
                        .buttonStyle(RexPressStyle())
                        .padding(.top, 6)
                    } else {
                        errorCard
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .task { await reload(force: false) }
    }

    private func headerCard(_ meta: RexWidgetMetadata, widget: RexSubscriptionWidget?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                RexRemoteImage(urlString: meta.displayIconURL.isEmpty ? (widget?.icon ?? "") : meta.displayIconURL)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(meta.title.isEmpty ? (widget?.title ?? "模块") : meta.title)
                        .font(.rex(18, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(metaVersionLine(meta))
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if !meta.summary.isEmpty {
                Text(meta.summary)
                    .font(.rex(12.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !meta.site.isEmpty {
                Text("站点：\(meta.site)")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func metaVersionLine(_ meta: RexWidgetMetadata) -> String {
        var parts: [String] = []
        if !meta.version.isEmpty { parts.append("v\(meta.version)") }
        if !meta.author.isEmpty { parts.append(meta.author) }
        if !meta.requiredVersion.isEmpty { parts.append("需 Rex \(meta.requiredVersion)") }
        return parts.joined(separator: " · ")
    }

    private func moduleRow(_ m: RexWidgetModule) -> some View {
        Button {
            router.push(.widgetRun(widgetURL, m.id))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: m.isStream ? "play.rectangle" : "square.grid.2x2")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(RexTheme.accent.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title.isEmpty ? m.functionName : m.title)
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    if !m.summary.isEmpty {
                        Text(m.summary)
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Text("\(m.isStream ? "播放源" : "内容") · \(m.functionName)\(m.params.isEmpty ? "" : " · \(m.params.count) 个参数")")
                        .font(.rex(10.5, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
        }
        .buttonStyle(RexPressStyle())
    }

    private var errorCard: some View {
        VStack(spacing: 10) {
            Text(errorText ?? "模块加载失败")
                .font(.rex(13.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await reload(force: true) }
            } label: {
                Text("重试")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 18)
                    .frame(height: 34)
                    .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)

            if let widget = widget, CatSourceResolver.looksLikeCatSourceURL(widget.url) {
                Button {
                    let title = widget.title.isEmpty ? widget.id : widget.title
                    if let resource = CatSourceResolver.catSourceResource(forURL: widget.url, title: title) {
                        router.push(.catSourceDetail(resource))
                    }
                } label: {
                    Text("进入猫源详情")
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 34)
                        .background(Capsule().fill(RexTheme.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    @MainActor
    private func reload(force: Bool) async {
        guard let widget = widget else {
            loading = false
            errorText = "模块不存在"
            return
        }
        loading = true
        errorText = nil
        do {
            if force {
                meta = try await store.refreshMetadata(for: widget)
            } else {
                meta = try await store.metadata(for: widget)
            }
        } catch {
            if meta == nil { errorText = "模块加载失败：\(error.localizedDescription)" }
            if force { showToast("刷新失败：\(error.localizedDescription)") }
        }
        loading = false
    }

    @MainActor
    private func deleteWidget() async {
        guard let widget = widget, let sub = store.subscriptions.first(where: { $0.widgets.contains { $0.url == widget.url } }) else { return }
        store.removeWidget(widget, from: sub)
        showToast("已删除模块")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            router.pop()
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 参数行

struct RexWidgetParamRow: View {
    let param: RexWidgetParam
    let value: String
    let onChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(param.displayTitle)
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            if !param.summary.isEmpty {
                Text(param.summary)
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if param.type == "enumeration" && !param.enumOptions.isEmpty {
                Menu {
                    ForEach(param.enumOptions, id: \.value) { opt in
                        Button(opt.title.isEmpty ? opt.value : opt.title) {
                            onChange(opt.value)
                        }
                    }
                } label: {
                    HStack {
                        Text(optionTitle)
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
                }
            } else {
                TextField(param.displayTitle, text: Binding(
                    get: { value },
                    set: { onChange($0) }
                ))
                .font(.rex(13.5, .medium))
                .foregroundColor(RexTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.9)))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
    }

    private var optionTitle: String {
        if let opt = param.enumOptions.first(where: { $0.value == value }) {
            return opt.title.isEmpty ? opt.value : opt.title
        }
        if !value.isEmpty { return value }
        let first = param.enumOptions.first
        return first.map { $0.title.isEmpty ? $0.value : $0.title } ?? "请选择"
    }
}

// MARK: - 模块运行页

struct ModuleWidgetRunView: View {
    let widgetURL: String
    let moduleID: String
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var meta: RexWidgetMetadata?
    @State private var items: [RexWidgetItem] = []
    @State private var resources: [RexWidgetResource] = []
    @State private var loading = true
    @State private var running = false
    @State private var errorText: String?
    @State private var paramValues: [String: String] = [:]

    private var widget: RexSubscriptionWidget? { store.widget(forURL: widgetURL) }
    private var module: RexWidgetModule? {
        meta?.modules.first(where: { $0.id == moduleID }) ?? meta?.modules.first(where: { $0.functionName == moduleID })
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: module?.title ?? "模块", trailing: "刷新") {
                        Task { await load(force: true) }
                    }

                    if loading && meta == nil {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else if let module = module {
                        if !module.params.isEmpty {
                            RexSettingsSectionTitle(text: "参数")
                            VStack(spacing: 8) {
                                ForEach(module.params) { param in
                                    RexWidgetParamRow(
                                        param: param,
                                        value: paramValues[param.name] ?? defaultValue(param),
                                        onChange: { paramValues[param.name] = $0 }
                                    )
                                }
                            }
                            Button {
                                Task { await run() }
                            } label: {
                                Text(running ? "加载中…" : "获取内容")
                                    .font(.rex(15, .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                            }
                            .buttonStyle(RexPressStyle())
                            .disabled(running)
                        }

                        if let errorText = errorText {
                            Text(errorText)
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 20)
                        }

                        if running && items.isEmpty && resources.isEmpty {
                            VStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载内容…")
                                    .font(.rex(13, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                        }

                        if !resources.isEmpty {
                            RexSettingsSectionTitle(text: "播放源")
                            VStack(spacing: 8) {
                                ForEach(resources) { res in
                                    resourceRow(res)
                                }
                            }
                        }

                        if !items.isEmpty {
                            if !module.isStream {
                                RexSettingsSectionTitle(text: "内容（\(items.count)）")
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 16) {
                                    ForEach(items) { item in
                                        Button {
                                            router.push(.widgetItem(widgetURL, item))
                                        } label: {
                                            RexWidgetItemCard(item: item)
                                        }
                                        .buttonStyle(RexPressStyle())
                                    }
                                }
                            }
                        }

                        if !running && errorText == nil && items.isEmpty && resources.isEmpty {
                            Text("没有内容")
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 30)
                        }
                    } else {
                        RexEmptyState(symbol: "puzzlepiece", title: "模块不存在", message: "请返回重试")
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
        .task { await load(force: false) }
    }

    private func resourceRow(_ res: RexWidgetResource) -> some View {
        Button {
            router.push(.playerWithHeaders(url: res.url, title: res.name, headers: res.customHeaders))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(res.name)
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    if !res.summary.isEmpty {
                        Text(res.summary)
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
        }
        .buttonStyle(RexPressStyle())
    }

    private func defaultValue(_ param: RexWidgetParam) -> String {
        if let w = widget { return store.paramValue(param, widget: w) }
        if !param.value.isEmpty { return param.value }
        return param.enumOptions.first?.value ?? ""
    }

    @MainActor
    private func load(force: Bool) async {
        guard let widget = widget else {
            loading = false
            errorText = "模块不存在"
            return
        }
        loading = true
        errorText = nil
        do {
            if force {
                meta = try await store.refreshMetadata(for: widget)
            } else {
                meta = try await store.metadata(for: widget)
            }
            if let module = module {
                for param in module.params where paramValues[param.name] == nil {
                    paramValues[param.name] = defaultValue(param)
                }
                loading = false
                await run()
                return
            }
        } catch {
            errorText = "模块加载失败：\(error.localizedDescription)"
        }
        loading = false
    }

    @MainActor
    private func run() async {
        guard let widget = widget, let module = module, !running else { return }
        running = true
        errorText = nil
        defer { running = false }
        do {
            let src = try await store.source(for: widget)
            var params: [String: Any] = store.paramDictionary(for: module.params, widget: widget, meta: meta)
            for (k, v) in paramValues { params[k] = v }
            if module.isStream {
                resources = try await RexModuleEngine.shared.runResources(source: src, functionName: module.functionName, params: params)
                items = []
                if resources.isEmpty { errorText = "没有可用的播放源" }
            } else {
                items = try await RexModuleEngine.shared.runItems(source: src, functionName: module.functionName, params: params)
                resources = []
                if items.isEmpty { errorText = "没有获取到内容" }
            }
        } catch {
            errorText = "加载失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 条目详情

struct ModuleWidgetItemView: View {
    let widgetURL: String
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var item: RexWidgetItem
    @State private var meta: RexWidgetMetadata?
    @State private var loading = true
    @State private var resources: [RexWidgetResource] = []
    @State private var loadingResources = false
    @State private var loadingEpisodeID: String?
    @State private var errorText: String?
    @State private var toast: String?

    init(widgetURL: String, item: RexWidgetItem) {
        self.widgetURL = widgetURL
        _item = State(initialValue: item)
    }

    private var widget: RexSubscriptionWidget? { store.widget(forURL: widgetURL) }
    /// 只认剧集 / 子条目；相关推荐不是选集，不能当成可播剧集
    private var episodes: [RexWidgetItem] {
        if !item.episodeItems.isEmpty { return item.episodeItems }
        return item.childItems
    }

    private var matchedMediaID: String? { RexCatalog.matchID(title: item.displayTitle) }

    private var historyKey: String {
        if let id = matchedMediaID { return "media:\(id)" }
        return "title:\(RexTitleMatcher.normalize(item.displayTitle))"
    }

    private var historyEpisodes: [CatSourceEpisode] {
        episodes.enumerated().map { idx, ep in
            CatSourceEpisode(id: episodeKey(ep), name: episodeTitle(ep, index: idx), url: ep.videoUrl)
        }
    }

    private func resumeStart(episodeIndex: Int?, episodeName: String) -> Double {
        guard let rec = RexWatchHistoryStore.shared.latest(mediaID: matchedMediaID, title: item.displayTitle),
              !rec.isFinished,
              rec.episodeIndex == episodeIndex,
              rec.episodeName == episodeName else { return 0 }
        return rec.position
    }

    private func pushPlayer(url: String, displayTitle: String, headers: [String: String], episodeName: String?, episodeIndex: Int?, startPosition: Double = 0) {
        let spec = RexPlayerSpec(
            url: url,
            title: displayTitle,
            mediaTitle: item.displayTitle,
            headers: headers,
            historyKey: historyKey,
            mediaID: matchedMediaID,
            coverURL: item.imageURL,
            episodeName: episodeName,
            episodeIndex: episodeIndex,
            sourceName: widget?.title ?? "",
            startPosition: startPosition,
            isLive: false,
            episodes: historyEpisodes
        )
        router.push(.playerSpec(spec))
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: item.displayTitle)

                    headerCard

                    if !item.summary.isEmpty {
                        Text(item.summary)
                            .font(.rex(12.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !item.videoUrl.isEmpty {
                        Button {
                            pushPlayer(url: item.videoUrl, displayTitle: item.displayTitle, headers: [:], episodeName: nil, episodeIndex: nil)
                        } label: {
                            Text("立即播放")
                                .font(.rex(15, .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.accent))
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    if !episodes.isEmpty {
                        RexSettingsSectionTitle(text: "选集（\(episodes.count)）")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                            ForEach(Array(episodes.enumerated()), id: \.offset) { idx, ep in
                                Button {
                                    Task { await play(episode: ep, index: idx) }
                                } label: {
                                    Group {
                                        if loadingEpisodeID == episodeKey(ep) {
                                            ProgressView()
                                                .scaleEffect(0.7)
                                        } else {
                                            Text(episodeTitle(ep, index: idx))
                                                .font(.rex(12.5, .medium))
                                                .foregroundColor(RexTheme.textPrimary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.8)))
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载详情…")
                                .font(.rex(12.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }

                    if let errorText = errorText {
                        Text(errorText)
                            .font(.rex(12.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 10)
                    }

                    if !resources.isEmpty {
                        RexSettingsSectionTitle(text: "播放源")
                        VStack(spacing: 8) {
                            ForEach(resources) { res in
                                Button {
                                    pushPlayer(url: res.url, displayTitle: "\(item.displayTitle) · \(res.name)", headers: res.customHeaders, episodeName: nil, episodeIndex: nil)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(RexTheme.accent)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(res.name)
                                                .font(.rex(14, .semibold))
                                                .foregroundColor(RexTheme.textPrimary)
                                                .lineLimit(1)
                                            if !res.summary.isEmpty {
                                                Text(res.summary)
                                                    .font(.rex(11.5, .regular))
                                                    .foregroundColor(RexTheme.textSecondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.75)))
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    if loadingResources {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在获取播放源…")
                                .font(.rex(12.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
        .task { await loadDetail() }
    }

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 14) {
            RexRemoteImage(urlString: item.imageURL)
                .frame(width: 112, height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(item.displayTitle)
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(3)
                if !item.metaLine.isEmpty {
                    Text(item.metaLine)
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
                if !item.rating.isEmpty {
                    Text("评分 \(item.rating)")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.accent)
                }
                if let widget = widget {
                    Text(widget.title.isEmpty ? widget.id : widget.title)
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func episodeTitle(_ ep: RexWidgetItem, index: Int) -> String {
        if !ep.title.isEmpty { return ep.title }
        if !ep.episode.isEmpty { return ep.episode }
        return "第 \(index + 1) 集"
    }

    @MainActor
    private func loadDetail() async {
        loading = true
        errorText = nil
        defer { loading = false }
        guard let widget = widget else {
            errorText = "模块不存在"
            return
        }
        do {
            meta = try await store.metadata(for: widget)
            let src = try await store.source(for: widget)
            let detailLink = item.link.isEmpty ? item.id : item.link
            if episodes.isEmpty && item.videoUrl.isEmpty, !detailLink.isEmpty {
                if let detail = try await RexModuleEngine.shared.runDetail(source: src, link: detailLink) {
                    item = detail
                }
            }
            if episodes.isEmpty && item.videoUrl.isEmpty {
                errorText = "该来源暂无播放地址，请切换其他来源"
            }
        } catch {
            errorText = "详情加载失败：\(error.localizedDescription)"
        }
    }

    private func episodeKey(_ ep: RexWidgetItem) -> String {
        ep.id.isEmpty ? ep.link : ep.id
    }

    @MainActor
    private func play(episode ep: RexWidgetItem, index: Int) async {
        let title = episodeTitle(ep, index: index)
        if !ep.videoUrl.isEmpty {
            pushPlayer(url: ep.videoUrl, displayTitle: "\(item.displayTitle) · \(title)", headers: [:], episodeName: title, episodeIndex: index, startPosition: resumeStart(episodeIndex: index, episodeName: title))
            return
        }
        // 同一集已有历史进度：直接用上次解析出的播放地址续播，不必重新解析
        if let rec = RexWatchHistoryStore.shared.latest(mediaID: matchedMediaID, title: item.displayTitle),
           !rec.isFinished,
           rec.episodeIndex == index,
           rec.episodeName == title,
           rec.streamURL.lowercased().hasPrefix("http") {
            pushPlayer(url: rec.streamURL, displayTitle: "\(item.displayTitle) · \(title)", headers: rec.headers, episodeName: title, episodeIndex: index, startPosition: rec.position)
            return
        }
        guard let widget = widget else {
            showToast("模块不存在")
            return
        }
        guard let meta = meta else {
            showToast("详情还在加载，请稍候")
            return
        }
        guard let streamModule = meta.modules.first(where: { $0.isStream }) else {
            showToast("没有可用的播放源模块")
            return
        }
        if loadingEpisodeID != nil { return }
        loadingEpisodeID = episodeKey(ep)
        loadingResources = true
        resources = []
        defer {
            loadingEpisodeID = nil
            loadingResources = false
        }
        let rawLink = ep.link.isEmpty ? ep.id : ep.link
        guard !rawLink.isEmpty else {
            showToast("该集缺少播放地址")
            return
        }
        do {
            let src = try await store.source(for: widget)
            var params: [String: Any] = store.paramDictionary(for: streamModule.params, widget: widget, meta: meta)
            params["link"] = rawLink
            params["id"] = ep.id.isEmpty ? rawLink : ep.id
            params["item"] = ["link": rawLink, "id": ep.id]
            RexLog.info(.module, "获取播放源 \(widget.title) · \(title)")
            let list = try await RexModuleEngine.shared.runResources(
                source: src, functionName: streamModule.functionName, params: params, timeout: 20
            )
            resources = list
            if let first = list.first, !first.url.isEmpty {
                RexLog.info(.module, "播放源就绪 \(widget.title) · \(title): \(list.count) 个 · \(first.url.prefix(70))")
                // 选集后直接起播首个线路，其余线路在页面下方「播放源」里切换
                pushPlayer(
                    url: first.url,
                    displayTitle: "\(item.displayTitle) · \(title)",
                    headers: first.customHeaders,
                    episodeName: title,
                    episodeIndex: index,
                    startPosition: resumeStart(episodeIndex: index, episodeName: title)
                )
            } else {
                RexLog.warn(.module, "没有获取到播放地址 \(widget.title) · \(title)")
                showToast("没有获取到播放地址")
            }
        } catch {
            RexLog.warn(.module, "获取播放源失败 \(widget.title) · \(title): \(error.localizedDescription)")
            showToast("获取播放源失败：\(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - 卡片

struct RexWidgetItemCard: View {
    let item: RexWidgetItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RexRemoteImage(urlString: item.imageURL)
                .frame(width: 104, height: 148)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(item.displayTitle)
                .font(.rex(12.5, .medium))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: 104, alignment: .leading)
            if !item.metaLine.isEmpty {
                Text(item.metaLine)
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                    .frame(width: 104, alignment: .leading)
            }
        }
    }
}
