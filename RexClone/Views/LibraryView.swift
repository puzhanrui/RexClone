import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var resourceStore = RexResourceStore.shared
    @AppStorage("rex.library.resources.collapsed.v1") private var resourcesCollapsed = false
    @State private var draggingResource: RexResource?

    /// 分组页里没有被关闭的分组、且没有被单独关闭的资源，才出现在资源库
    private var visibleResources: [RexResource] {
        resourceStore.resources.filter {
            resourceStore.isGroupVisible($0.kind.category.rawValue) &&
            resourceStore.isItemVisible($0.id.uuidString)
        }
    }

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

    /// 猫源分区：标题旁带折叠按钮，折叠后收拢为一行横向小卡片；展开态支持长按拖动换位。
    private var resourcesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text("猫源")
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
                .accessibilityLabel(resourcesCollapsed ? "展开猫源" : "折叠猫源")
                Spacer(minLength: 6)
                if resourcesCollapsed {
                    Text("\(visibleResources.count) 个资源")
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textTertiary)
                }
                Button {
                    router.push(.libraryGroups)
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

            if resourcesCollapsed {
                // 收拢：横向滚动小卡片（折叠样式保持不变）
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(visibleResources) { resource in
                            if resource.kind == .catSource {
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
            } else if visibleResources.isEmpty {
                Text("当前分组已全部关闭，可在「管理」中重新打开")
                    .font(.rex(12, .regular))
                    .foregroundColor(RexTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 12) {
                    // 猫源：与模块同规格的两列方块卡（方案 B），保留长按拖动换位
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(visibleResources.filter { $0.kind == .catSource }) { resource in
                            Button {
                                router.push(.catSourceDetail(resource))
                            } label: {
                                catSourceCard(resource)
                            }
                            .buttonStyle(RexPressStyle())
                            .onDrag {
                                draggingResource = resource
                                return NSItemProvider(object: resource.id.uuidString as NSString)
                            }
                            .onDrop(of: [UTType.text], delegate: ResourceReorderDropDelegate(
                                item: resource,
                                dragging: $draggingResource
                            ) { source, target in
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    resourceStore.move(source, to: target)
                                }
                            })
                        }
                    }

                    // 其余已添加资源（网盘 / 媒体服务器等）：保持横条不变
                    ForEach(visibleResources.filter { $0.kind != .catSource }) { resource in
                        resourceRow(resource)
                            .onDrag {
                                draggingResource = resource
                                return NSItemProvider(object: resource.id.uuidString as NSString)
                            }
                            .onDrop(of: [UTType.text], delegate: ResourceReorderDropDelegate(
                                item: resource,
                                dragging: $draggingResource
                            ) { source, target in
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    resourceStore.move(source, to: target)
                                }
                            })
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
            if resource.kind == .catSource {
                // 猫源用「唐 / 豆」首字渐变徽标，替代加载不出的图标空块
                catSourceAvatar(resource.name, address: resource.address, size: 46)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color(hex: resource.kind.tintHex).opacity(0.14))
                    Image(systemName: resource.kind.symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color(hex: resource.kind.tintHex))
                }
                .frame(width: 46, height: 46)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(resource.name)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    if resource.kind == .catSource, let status = resource.catStatus {
                        Circle()
                            .fill(statusColor(status))
                            .frame(width: 6, height: 6)
                        Text(status.rawValue)
                            .font(.rex(11.5, .medium))
                            .foregroundColor(statusColor(status))
                    }
                }
                if resource.kind == .catSource {
                    // 只显示域名，不再把完整 URL 截断；MD5 收进详情页，这里只留校验提示
                    HStack(spacing: 4) {
                        Text(hostOf(resource.address))
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                        if let md5 = resource.md5, !md5.isEmpty {
                            Text("· MD5 已校验")
                                .font(.rex(10.5, .regular))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                    }
                } else {
                    Text("\(resource.kind.rawValue) · \(resource.displayAddress)")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if resource.kind == .catSource {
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

    /// 猫源方块卡：与模块卡完全同规格（同高同圆角同内边距），
    /// 首字渐变徽标 + 名称/状态 + 域名 + MD5 提示，整卡点击进入详情。
    private func catSourceCard(_ resource: RexResource) -> some View {
        let palette = catSourcePalette(resource.address)
        let glow: Color = palette[0]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                catSourceAvatar(resource.name, address: resource.address, size: 40)
                Spacer(minLength: 4)
                Text("···")
                    .font(.rex(13, .bold))
                    .foregroundColor(RexTheme.textTertiary)
                    .padding(.top, 2)
            }
            Spacer(minLength: 10)
            HStack(spacing: 5) {
                Text(resource.name)
                    .font(.rex(14.5, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if let status = resource.catStatus {
                    Circle()
                        .fill(statusColor(status))
                        .frame(width: 5.5, height: 5.5)
                    Text(status.rawValue)
                        .font(.rex(9.5, .semibold))
                        .foregroundColor(statusColor(status))
                }
            }
            Text(hostOf(resource.address))
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(1)
                .padding(.top, 3)
            Text({
                if let md5 = resource.md5, !md5.isEmpty { return "MD5 已校验" }
                return " "
            }())
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .lineLimit(1)
                .padding(.top, 2)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.95))
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(RadialGradient(
                        colors: [glow.opacity(0.20), glow.opacity(0)],
                        center: .topTrailing,
                        startRadius: 4,
                        endRadius: 110
                    ))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(glow.opacity(0.22), lineWidth: 0.9)
        )
    }

    /// 猫源首字渐变徽标：取名称首字，配色按地址稳定哈希从色板选取，与具体名字/域名无关。
    private func catSourceAvatar(_ name: String, address: String, size: CGFloat) -> some View {
        let initial = name.first.map { String($0) } ?? "猫"
        let colors = catSourcePalette(address)
        return ZStack {
            RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                .fill(LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            Text(initial)
                .font(.rex(size * 0.41, .bold))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }

    /// 按地址稳定哈希选一套渐变色板，保证同一猫源颜色固定、不同猫源可区分。
    private func catSourcePalette(_ address: String) -> [Color] {
        let palettes: [[Color]] = [
            [Color(hex: 0x8B6CFF), Color(hex: 0x7A5CF0), Color(hex: 0xFF5CA8)],
            [Color(hex: 0x2C8CFF), Color(hex: 0x5C6BF5), Color(hex: 0x8B5CF0)],
            [Color(hex: 0x2EC4A6), Color(hex: 0x2E9BE0), Color(hex: 0x4E7BF0)],
            [Color(hex: 0xFF8A5B), Color(hex: 0xE86A7A), Color(hex: 0xC85CF0)],
            [Color(hex: 0x5BC98A), Color(hex: 0x29B58C), Color(hex: 0x2E9FB8)]
        ]
        var hash: UInt64 = 5381
        for byte in address.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palettes[Int(hash % UInt64(palettes.count))]
    }

    /// 从地址里提取域名（去掉协议、路径与账号密码），用于列表简洁展示。
    private func hostOf(_ address: String) -> String {
        for candidate in [address, "https://" + address] {
            if let comps = URLComponents(string: candidate), let host = comps.host, !host.isEmpty {
                return host
            }
        }
        return address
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
/// 标题旁的折叠按钮收起后只保留第一行的完整大卡片（其余淡出隐藏），与 Rex 视频里的收拢效果一致；
/// 展开态支持长按拖动换位，管理入口已移到「猫源」分区那一行。
private struct RexLibraryModulesSection: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexSubscriptionStore.shared
    @ObservedObject private var resourceStore = RexResourceStore.shared
    @AppStorage("rex.library.modules.collapsed.v1") private var collapsed = false
    @State private var draggingWidget: RexSubscriptionWidget?

    private var enabledWidgets: [RexSubscriptionWidget] {
        guard resourceStore.isGroupVisible("模块") else { return [] }
        let enabled = store.allWidgets.map { $0.widget }
            .filter { store.isEnabled($0) && resourceStore.isItemVisible($0.url) }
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
                }
                .padding(.top, 4)

                // 收拢时只保留第一行的完整大卡片（两列即前 2 个），其余卡片淡出隐藏；
                // 展开时显示全部并支持长按拖动换位。折叠样式与 Rex 视频里的收拢效果一致。
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Array(widgets.enumerated()), id: \.element.id) { index, widget in
                        if !collapsed || index < 2 {
                            Button {
                                openModuleEntry(widget)
                            } label: {
                                moduleCard(widget, index: index)
                            }
                            .buttonStyle(RexPressStyle())
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            .onDrag {
                                draggingWidget = widget
                                return NSItemProvider(object: widget.url as NSString)
                            }
                            .onDrop(of: [UTType.text], delegate: ModuleGridReorderDropDelegate(
                                item: widget,
                                widgets: widgets,
                                dragging: $draggingWidget
                            ) { order in
                                store.saveWidgetOrder(order)
                            })
                        }
                    }
                }
            }
        }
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
                Text(widgetCategoryTag(widget))
                    .font(.rex(10, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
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

    /// 模块卡右上角的分类标签（网盘 / 影视 / 音乐 / 猫源），替代无意义的序号角标。
    private func widgetCategoryTag(_ widget: RexSubscriptionWidget) -> String {
        if CatSourceResolver.looksLikeCatSourceURL(widget.url) { return "猫源" }
        let text = (widget.title.isEmpty ? widget.id : widget.title) + " " + widget.summary
        if text.contains("网盘") || text.contains("云盘") || text.contains("TG") || text.contains("115") || text.contains("提取") {
            return "网盘"
        }
        if text.contains("影视") || text.contains("剧") || text.contains("片") || text.contains("视频") || text.contains("搜索") {
            return "影视"
        }
        if text.contains("音乐") || text.contains("听书") || text.contains("播客") || text.contains("有声") {
            return "音乐"
        }
        return "模块"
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

// MARK: - 资源库内长按拖动换位

private struct ResourceReorderDropDelegate: DropDelegate {
    let item: RexResource
    @Binding var dragging: RexResource?
    let onReorder: (RexResource, RexResource) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging = dragging, dragging.id != item.id else { return }
        onReorder(dragging, item)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

private struct ModuleGridReorderDropDelegate: DropDelegate {
    let item: RexSubscriptionWidget
    let widgets: [RexSubscriptionWidget]
    @Binding var dragging: RexSubscriptionWidget?
    let onReorder: ([String]) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging = dragging, dragging.url != item.url,
              let from = widgets.firstIndex(where: { $0.url == dragging.url }),
              let to = widgets.firstIndex(where: { $0.url == item.url }),
              from != to else { return }
        var order = widgets.map { $0.url }
        order.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        withAnimation(.easeInOut(duration: 0.18)) {
            onReorder(order)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
