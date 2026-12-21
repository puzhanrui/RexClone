import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var resourceStore = RexResourceStore.shared
    @State private var isEditing = false
    @AppStorage("rex.library.resources.collapsed.v1") private var resourcesCollapsed = false

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if resourceStore.resources.isEmpty {
                        emptyCard
                    } else {
                        resourcesSection
                    }

                    RexLibraryModulesSection()

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }
        }
    }

    /// 资源（猫源 / 网盘等）分区：标题旁带折叠按钮，折叠后收拢为一行横向小卡片。
    private var resourcesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text("资源")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { resourcesCollapsed.toggle() }
                } label: {
                    Image(systemName: resourcesCollapsed ? "rectangle.expand.vertical" : "rectangle.compress.vertical")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(resourcesCollapsed ? "展开资源" : "折叠资源")
                Spacer(minLength: 6)
                if resourcesCollapsed {
                    Text("\(resourceStore.resources.count) 个资源")
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .padding(.top, 4)

            if resourcesCollapsed {
                // 收拢：横向滚动小卡片（与搜索页收起效果一致）
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(resourceStore.resources) { resource in
                            if resource.kind == .catSource && !isEditing {
                                Button {
                                    router.push(.catSourceDetail(resource))
                                } label: {
                                    compactResourceChip(resource)
                                }
                                .buttonStyle(RexPressStyle())
                            } else {
                                compactResourceChip(resource)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 2)
                }
                .padding(.horizontal, -18)
            } else {
                if isEditing {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("编辑模式：点击左侧 − 可删除资源库")
                            .font(.rex(11.5, .medium))
                        Spacer()
                    }
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
                }
                VStack(spacing: 12) {
                    ForEach(resourceStore.resources) { resource in
                        if resource.kind == .catSource && !isEditing {
                            Button {
                                router.push(.catSourceDetail(resource))
                            } label: {
                                resourceRow(resource)
                            }
                            .buttonStyle(RexPressStyle())
                        } else {
                            resourceRow(resource)
                        }
                    }
                }
            }
        }
    }

    /// 收拢状态下的资源小卡片（图标 + 名称）。
    private func compactResourceChip(_ resource: RexResource) -> some View {
        HStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(hex: resource.kind.tintHex).opacity(0.16))
                Image(systemName: resource.kind.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: resource.kind.tintHex))
            }
            .frame(width: 24, height: 24)
            Text(resource.name)
                .font(.rex(12.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 6)
        .padding(.trailing, 11)
        .frame(height: 36)
        .background(Capsule().fill(RexTheme.surfaceStyle(0.88)))
        .overlay(Capsule().stroke(RexTheme.hairline(0.45), lineWidth: 0.8))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("资源库")
                .font(.rex(34, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            Button(isEditing ? "完成" : "编辑") {
                withAnimation {
                    isEditing.toggle()
                    if isEditing { resourcesCollapsed = false }
                }
            }
            .font(.rex(14.5, .semibold))
            .foregroundColor(RexTheme.accent)
            .buttonStyle(.plain)
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(RexTheme.surfaceStyle(0.7))
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .frame(width: 58, height: 58)
            Text("还没有资源库")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("点击右下角按钮添加资源库")
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.78)))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
        )
    }

    private func resourceRow(_ resource: RexResource) -> some View {
        HStack(spacing: 12) {
            if isEditing {
                Button {
                    withAnimation { resourceStore.remove(resource) }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundColor(Color(hex: 0xE8687A))
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(hex: resource.kind.tintHex).opacity(0.14))
                Image(systemName: resource.kind.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: resource.kind.tintHex))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(resource.name)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    if resource.kind == .catSource, let status = resource.catStatus {
                        Text(status.rawValue)
                            .font(.rex(10.5, .semibold))
                            .foregroundColor(statusColor(status))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(statusColor(status).opacity(0.12)))
                    }
                }
                Text("\(resource.kind.rawValue) · \(resource.displayAddress)")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                if resource.kind == .catSource, let md5 = resource.md5 {
                    Text("MD5 \(md5)")
                        .font(.rex(10, .regular))
                        .foregroundColor(RexTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if resource.kind == .catSource && !isEditing {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.9))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
        )
    }

    private func statusColor(_ status: CatSourceStatus) -> Color {
        switch status {
        case .verified: return Color(hex: 0x3BA66B)
        case .mismatch: return Color(hex: 0xE8687A)
        case .unreachable: return Color(hex: 0xE8875A)
        case .unchecked: return RexTheme.textSecondary
        }
    }
}

// MARK: - 资源库模块分区

/// 资源库「模块」分区：单独观察订阅 store，模块元数据批量加载时不会重绘整个资源库页面；
/// 标题旁的折叠按钮与搜索页一致，收起后收拢为一行横向滚动小卡片（模块排序入口已移到「管理」页）。
private struct RexLibraryModulesSection: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @AppStorage("rex.library.modules.collapsed.v1") private var collapsed = false

    private var enabledWidgets: [RexSubscriptionWidget] {
        let enabled = store.allWidgets.map { $0.widget }.filter { store.isEnabled($0) }
        return store.orderedWidgets(enabled)
    }

    var body: some View {
        content(widgets: enabledWidgets)
    }

    @ViewBuilder
    private func content(widgets: [RexSubscriptionWidget]) -> some View {
        if !widgets.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 4) {
                    Text("模块")
                        .font(.rex(17, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { collapsed.toggle() }
                    } label: {
                        Image(systemName: collapsed ? "rectangle.expand.vertical" : "rectangle.compress.vertical")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(collapsed ? "展开模块" : "折叠模块")
                    Spacer(minLength: 6)
                    if collapsed {
                        Text("\(widgets.count) 个模块")
                            .font(.rex(12, .medium))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    Button {
                        router.push(.subscriptions)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11, weight: .semibold))
                            Text("管理")
                                .font(.rex(12.5, .semibold))
                        }
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)

                if collapsed {
                    // 收拢：横向滚动小卡片（与搜索页收起效果一致）
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(widgets) { widget in
                                Button {
                                    openModuleEntry(widget)
                                } label: {
                                    compactModuleChip(widget)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 2)
                    }
                    .padding(.horizontal, -18)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Array(widgets.enumerated()), id: \.element.id) { index, widget in
                            Button {
                                openModuleEntry(widget)
                            } label: {
                                moduleCard(widget, index: index)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                }
            }
        }
    }

    /// 收拢状态下的模块小卡片（图标 + 名称）。
    private func compactModuleChip(_ widget: RexSubscriptionWidget) -> some View {
        HStack(spacing: 7) {
            RexWidgetIcon(widget: widget)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(widget.title.isEmpty ? widget.id : widget.title)
                .font(.rex(12.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 6)
        .padding(.trailing, 11)
        .frame(height: 36)
        .background(Capsule().fill(RexTheme.surfaceStyle(0.88)))
        .overlay(Capsule().stroke(RexTheme.hairline(0.45), lineWidth: 0.8))
    }

    /// 模块卡片：按 Rex 资源库的纵向卡片样式（左上图标、右上角标、标题、副标题、版本号）。
    /// 滚动列表内不使用 shadow，避免离屏渲染导致滑动掉帧。
    private func moduleCard(_ widget: RexSubscriptionWidget, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                RexWidgetIcon(widget: widget)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                Spacer(minLength: 4)
                Text("\(index + 1)")
                    .font(.rex(11, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(RexTheme.surface(0.38))
                    )
            }
            Spacer(minLength: 10)
            Text(widget.title.isEmpty ? widget.id : widget.title)
                .font(.rex(14.5, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .multilineTextAlignment(.leading)
            Text(widgetSummaryLine(widget))
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
                .padding(.top, 3)
            Text(widgetVersionLine(widget))
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .lineLimit(1)
                .padding(.top, 2)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.9))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 0.8)
        )
    }

    private func widgetSummaryLine(_ widget: RexSubscriptionWidget) -> String {
        if CatSourceResolver.looksLikeCatSourceURL(widget.url) { return "猫源 · 点击进入设置" }
        if !widget.summary.isEmpty { return widget.summary }
        if !widget.author.isEmpty { return widget.author }
        return "模块"
    }

    /// 第三行固定占位，保证同排卡片等高。
    private func widgetVersionLine(_ widget: RexSubscriptionWidget) -> String {
        if !widget.version.isEmpty { return "v\(widget.version)" }
        if !widget.author.isEmpty { return widget.author }
        return " "
    }

    /// 模块卡片：猫源条目（唐三 / 豆儿）直接进入猫源详情页，其余进入模块详情页。
    private func openModuleEntry(_ widget: RexSubscriptionWidget) {
        let title = widget.title.isEmpty ? widget.id : widget.title
        if let resource = CatSourceResolver.catSourceResource(forURL: widget.url, title: title) {
            router.push(.catSourceDetail(resource))
        } else {
            router.push(.widgetDetail(widget.url))
        }
    }
}

/// 模块图标：优先用模块脚本元数据（WidgetMetadata）里的 logo/icon，
/// 没取到或为空时再回退到订阅清单里的 widget.icon。
/// 不订阅整个订阅 store，避免元数据批量加载时所有图标一起重绘；图标按 240px 下采样解码。
struct RexWidgetIcon: View {
    let widget: RexSubscriptionWidget
    @State private var loadedURL: String?

    var body: some View {
        RexRemoteImage(urlString: displayURL, maxPixel: 240)
            .task(id: widget.url) {
                let store = RexSubscriptionStore.shared
                if let cached = store.metadataCache[widget.url] {
                    let url = cached.displayIconURL
                    if !url.isEmpty {
                        loadedURL = url
                        return
                    }
                }
                if let meta = try? await store.metadata(for: widget) {
                    let url = meta.displayIconURL
                    if !url.isEmpty { loadedURL = url }
                }
            }
    }

    private var displayURL: String {
        if let loadedURL = loadedURL, !loadedURL.isEmpty { return loadedURL }
        if let cached = RexSubscriptionStore.shared.metadataCache[widget.url] {
            let url = cached.displayIconURL
            if !url.isEmpty { return url }
        }
        return widget.icon
    }
}


// MARK: - 模块排序面板

struct ModuleSortSheet: View {
    let widgets: [RexSubscriptionWidget]
    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject private var store = RexSubscriptionStore.shared
    @State private var items: [RexSubscriptionWidget] = []
    @State private var dragging: RexSubscriptionWidget?
    @State private var didReorder = false
    @State private var loaded = false

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                CatSourceSheetHeader(title: "模块排序", trailing: "完成") {
                    store.saveWidgetOrder(items.map { $0.url })
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 4)

                Text("长按拖动调整模块顺序，保存后资源库会按新顺序显示")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)

                if items.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text("还没有已启用的模块")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(items) { widget in
                                sortRow(widget)
                                    .onDrag {
                                        dragging = widget
                                        return NSItemProvider(object: widget.url as NSString)
                                    }
                                    .onDrop(of: [UTType.text], delegate: ModuleSortDropDelegate(
                                        item: widget,
                                        items: $items,
                                        dragging: $dragging,
                                        didReorder: $didReorder
                                    ))
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 60)
                    }
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            items = widgets
        }
        .onChange(of: didReorder) { changed in
            guard changed else { return }
            didReorder = false
            store.saveWidgetOrder(items.map { $0.url })
        }
    }

    private func sortRow(_ widget: RexSubscriptionWidget) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
                .frame(width: 22)

            RexWidgetIcon(widget: widget)
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(widget.title.isEmpty ? widget.id : widget.title)
                    .font(.rex(14, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(widgetSubtitle(widget))
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(RexTheme.surfaceStyle(dragging?.url == widget.url ? 0.95 : 0.72))
        )
        .scaleEffect(dragging?.url == widget.url ? 1.02 : 1)
        .shadow(color: Color.black.opacity(dragging?.url == widget.url ? 0.10 : 0), radius: 10, y: 4)
    }

    private func widgetSubtitle(_ widget: RexSubscriptionWidget) -> String {
        if CatSourceResolver.looksLikeCatSourceURL(widget.url) { return "猫源 · 点击进入设置" }
        if !widget.summary.isEmpty { return widget.summary }
        if !widget.version.isEmpty { return "v\(widget.version)" }
        return widget.author
    }
}

private struct ModuleSortDropDelegate: DropDelegate {
    let item: RexSubscriptionWidget
    @Binding var items: [RexSubscriptionWidget]
    @Binding var dragging: RexSubscriptionWidget?
    @Binding var didReorder: Bool

    func dropEntered(info: DropInfo) {
        guard let dragging = dragging, dragging.url != item.url,
              let from = items.firstIndex(where: { $0.url == dragging.url }),
              let to = items.firstIndex(where: { $0.url == item.url }) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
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
