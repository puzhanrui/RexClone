import SwiftUI
import UIKit

// MARK: - 长按底部按钮弹出的菜单

struct RexDockMenuOverlay: View {
    @Binding var isPresented: Bool
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var discoverStore = RexDiscoverStore.shared
    @ObservedObject private var menuStore = RexDockMenuStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var downloadManager = RexDownloadManager.shared
    @ObservedObject private var reminderStore = RexCalendarReminderStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var showManage = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            menuCard
                .padding(.leading, 14)
                .padding(.bottom, 78)
        }
    }

    // MARK: - 菜单卡片

    private var menuCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            environmentHeader

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.6)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)

            if !menuStore.visibleOpenEntries.isEmpty {
                sectionLabel("打开")
                ForEach(menuStore.visibleOpenEntries) { entry in
                    menuRow(icon: entry.symbol, title: entry.title, badge: openEntryBadge(entry)) {
                        open(entry)
                    }
                }
            }

            if !discoverStore.visible.isEmpty {
                sectionLabel("发现")
                ForEach(discoverStore.visible) { source in
                    discoverRow(source)
                }
            }

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.6)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 2)

            menuRow(icon: "list.bullet", title: "管理列表") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showManage = true
            }
        }
        .frame(width: 268, alignment: .leading)
        .padding(.vertical, 8)
        .background(
            RexGlassBackground(
                dark: colorScheme == .dark,
                cornerRadius: 28,
                tintOpacity: colorScheme == .dark ? 0.15 : 0.14,
                highlightOpacity: colorScheme == .dark ? 0.26 : 0.86,
                shadowOpacity: 0.30,
                shadowRadius: 30,
                shadowOffsetY: 14
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.26 : 0.46), lineWidth: 1)
        )
        .sheet(isPresented: $showManage) {
            RexDockMenuManageSheet()
        }
    }

    private var environmentHeader: some View {
        Button {
            openEnvironment()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Color(hex: 0x2F6BFF))
                    RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 24)
                }
                .frame(width: 28, height: 28)

                Text("默认环境")
                    .font(.rex(15.5, .semibold))
                    .foregroundColor(.primary)

                Spacer(minLength: 0)

                Image(systemName: "rectangle.2.swap")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.75))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.rex(11.5, .semibold))
            .foregroundColor(.primary.opacity(0.5))
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func openEntryBadge(_ entry: RexDockOpenEntry) -> String? {
        let count: Int
        switch entry {
        case .watching:
            count = historyStore.records.filter { !$0.isLive }.count
        case .watchlist:
            count = personalStore.watchlistItems.count
        case .favorites:
            count = personalStore.favoriteItems.count
        case .downloads:
            count = downloadManager.visibleTasks.count
        case .calendar:
            count = reminderStore.totalCount
        }
        return count > 0 ? "\(count)" : nil
    }

    private func menuRow(icon: String, title: String, badge: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.9))
                    .frame(width: 22)
                Text(title)
                    .font(.rex(15.5, .medium))
                    .foregroundColor(.primary)
                Spacer(minLength: 0)
                if let badge = badge {
                    Text(badge)
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(.primary.opacity(0.7))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func discoverRow(_ source: RexDiscoverSourceID) -> some View {
        let selected = discoverStore.selected == source
        return HStack(spacing: 0) {
            Button {
                select(source)
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color(hex: source.tintHex))
                        Image(systemName: source.symbol)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(source.title)
                            .font(.rex(15.5, selected ? .semibold : .medium))
                            .foregroundColor(.primary)
                        if selected {
                            Text("当前选择")
                                .font(.rex(10.5, .regular))
                                .foregroundColor(.primary.opacity(0.55))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .padding(.vertical, selected ? 7 : 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if selected {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showManage = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary.opacity(0.8))
                        .frame(width: 40, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.10) : Color.clear)
        )
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
    }

    // MARK: - 动作

    private func dismiss() {
        isPresented = false
    }

    private func open(_ entry: RexDockOpenEntry) {
        UISelectionFeedbackGenerator().selectionChanged()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            switch entry {
            case .watching: router.push(.history)
            case .watchlist: router.push(.watchlist)
            case .favorites: router.push(.favorites)
            case .downloads: router.push(.downloads)
            case .calendar: router.push(.calendar)
            }
        }
    }

    private func openEnvironment() {
        UISelectionFeedbackGenerator().selectionChanged()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            router.push(.environment)
        }
    }

    private func select(_ source: RexDiscoverSourceID) {
        UISelectionFeedbackGenerator().selectionChanged()
        discoverStore.select(source)
        router.tab = .discover
        dismiss()
    }
}

// MARK: - 管理列表

struct RexDockMenuManageSheet: View {
    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject private var menuStore = RexDockMenuStore.shared
    @ObservedObject private var discoverStore = RexDiscoverStore.shared

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                CatSourceSheetHeader(title: "管理列表") {
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 4)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("长按底部按钮弹出菜单。这里可以开关、调整菜单里的快捷入口与发现源，设置会立即生效并保存。")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textTertiary)
                            .padding(.horizontal, 4)

                        openSection
                        discoverSection

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                menuStore.reset()
                                discoverStore.reset()
                            }
                        } label: {
                            Text("恢复默认顺序")
                                .font(.rex(14, .semibold))
                                .foregroundColor(RexTheme.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(RexTheme.surfaceStyle(0.7))
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 60)
                }
            }
        }
    }

    private var openSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("打开")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 4)

            VStack(spacing: 8) {
                ForEach(Array(menuStore.order.enumerated()), id: \.element.id) { idx, entry in
                    manageRow(
                        symbol: entry.symbol,
                        title: entry.title,
                        tintHex: 0x6B6B76,
                        isOn: !menuStore.isHidden(entry),
                        canMoveUp: idx > 0,
                        canMoveDown: idx < menuStore.order.count - 1,
                        onToggle: { on in
                            menuStore.setHidden(!on, for: entry)
                        },
                        onUp: { withAnimation(.easeInOut(duration: 0.18)) { menuStore.move(entry, offset: -1) } },
                        onDown: { withAnimation(.easeInOut(duration: 0.18)) { menuStore.move(entry, offset: 1) } }
                    )
                }
            }
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("发现")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 4)

            VStack(spacing: 8) {
                ForEach(Array(discoverStore.order.enumerated()), id: \.element.id) { idx, source in
                    manageRow(
                        symbol: source.symbol,
                        title: source.title,
                        tintHex: source.tintHex,
                        isOn: !discoverStore.isHidden(source),
                        canMoveUp: idx > 0,
                        canMoveDown: idx < discoverStore.order.count - 1,
                        onToggle: { on in
                            discoverStore.setHidden(!on, for: source)
                        },
                        onUp: { withAnimation(.easeInOut(duration: 0.18)) { discoverStore.move(source, offset: -1) } },
                        onDown: { withAnimation(.easeInOut(duration: 0.18)) { discoverStore.move(source, offset: 1) } }
                    )
                }
            }
        }
    }

    private func manageRow(
        symbol: String,
        title: String,
        tintHex: UInt32,
        isOn: Bool,
        canMoveUp: Bool,
        canMoveDown: Bool,
        onToggle: @escaping (Bool) -> Void,
        onUp: @escaping () -> Void,
        onDown: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(hex: tintHex).opacity(0.16))
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(hex: tintHex))
            }
            .frame(width: 32, height: 32)

            Text(title)
                .font(.rex(14.5, .semibold))
                .foregroundColor(isOn ? RexTheme.textPrimary : RexTheme.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button(action: onUp) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(canMoveUp ? RexTheme.textSecondary : RexTheme.textTertiary.opacity(0.4))
                    .frame(width: 26, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canMoveUp)

            Button(action: onDown) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(canMoveDown ? RexTheme.textSecondary : RexTheme.textTertiary.opacity(0.4))
                    .frame(width: 26, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canMoveDown)

            Toggle("", isOn: Binding(get: { isOn }, set: { onToggle($0) }))
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: RexTheme.accent))
                .scaleEffect(0.85)
                .frame(width: 42)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RexTheme.surfaceStyle(isOn ? 0.78 : 0.5))
        )
    }
}
