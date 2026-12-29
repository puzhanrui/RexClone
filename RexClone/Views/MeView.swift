import SwiftUI
import UniformTypeIdentifiers

// 新版「我的」页已迁移到 MeStagePage.swift（3D 舞台 + 胶囊分段）


// MARK: - 管理模块 Sheet

struct RexMyManageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var configStore = RexMyConfigStore.shared

    @State private var working: [RexMyModuleConfig] = []
    @State private var draggingID: String?
    @State private var loaded = false

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(working) { item in
                            row(item)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                }

                Text("关闭的模块不在「我的」页显示。在看、订阅与下载没有内容时也不显示。")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
            }
        }
        .onAppear {
            working = configStore.modules
            loaded = true
        }
        .onDisappear {
            commit()
        }
    }

    /// 只在关闭面板时一次性写回，避免拨动开关、拖动排序时反复重绘整页导致卡顿
    private func commit() {
        guard loaded else { return }
        configStore.replace(working)
    }

    private var header: some View {
        ZStack {
            Text("管理模块")
                .font(.rex(16, .bold))
                .foregroundColor(RexTheme.textPrimary)

            HStack {
                Button {
                    commit()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private func row(_ item: RexMyModuleConfig) -> some View {
        let idx = working.firstIndex(where: { $0.id == item.id }) ?? 0
        return HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)
                .frame(width: 24)

            Text(item.title)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)

            Spacer()

            Toggle("", isOn: Binding(
                get: { !item.hidden },
                set: { newValue in
                    if let i = working.firstIndex(where: { $0.id == item.id }) {
                        working[i].hidden = !newValue
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(RexTheme.textTertiary.opacity(0.7))
                .frame(width: 24)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(RexTheme.surfaceStyle(0.55))
        .overlay(alignment: .top) {
            if idx > 0 {
                RexDivider().padding(.leading, 50)
            }
        }
        .opacity(draggingID == item.id ? 0.45 : 1)
        .onDrag {
            draggingID = item.id
            return NSItemProvider(object: item.id as NSString)
        }
        .onDrop(
            of: [UTType.text],
            delegate: RexMyModuleDropDelegate(item: item, items: $working, draggingID: $draggingID)
        )
    }
}

struct RexMyModuleDropDelegate: DropDelegate {
    let item: RexMyModuleConfig
    @Binding var items: [RexMyModuleConfig]
    @Binding var draggingID: String?

    func dropEntered(info: DropInfo) {
        guard let dragging = draggingID,
              dragging != item.id,
              let from = items.firstIndex(where: { $0.id == dragging }),
              let to = items.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

// MARK: - 观影环境 Sheet（点击顶栏环境名弹出）

struct RexEnvironmentSheet: View {
    @EnvironmentObject private var router: RexRouter
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var envStore = RexEnvironmentStore.shared
    @ObservedObject private var homeStore = RexHomeConfigStore.shared

    @State private var showNewSheet = false
    @State private var showAddDialog = false
    @State private var pendingDelete: RexEnvironment?
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 16) {
                ZStack {
                    Text("观影环境")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Spacer()
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                router.push(.environment)
                            }
                        } label: {
                            Text("编辑")
                                .font(.rex(14, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .padding(.horizontal, 8)
                                .frame(height: 34)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(envStore.environments) { env in
                            Button {
                                envStore.activate(env.id)
                            } label: {
                                VStack(spacing: 8) {
                                    ZStack {
                                        RexEnvironmentAvatar(seed: env.colorSeed, size: 74)
                                        if env.id == envStore.activeID {
                                            Circle()
                                                .stroke(RexTheme.accent, lineWidth: 2)
                                                .frame(width: 80, height: 80)
                                        }
                                    }
                                    .frame(width: 82, height: 82)

                                    Text(env.name)
                                        .font(.rex(13.5, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)

                                    if env.id == envStore.activeID {
                                        Text("使用中")
                                            .font(.rex(10.5, .semibold))
                                            .foregroundColor(Color(hex: 0x2E9E5B))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2.5)
                                            .background(Capsule().fill(Color(hex: 0x2E9E5B).opacity(0.14)))
                                    } else {
                                        Color.clear.frame(height: 18)
                                    }
                                }
                                .frame(width: 96)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if envStore.canDelete(env.id) {
                                    Button(role: .destructive) {
                                        // 等长按菜单完全收起后再弹确认框，避免确认框被菜单动画吞掉
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                            pendingDelete = env
                                        }
                                    } label: {
                                        Label("删除环境", systemImage: "trash")
                                    }
                                }
                            }
                        }

                        // 新建 / 复制环境
                        Button {
                            showAddDialog = true
                        } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(RexTheme.surface(0.10))
                                    Circle()
                                        .strokeBorder(RexTheme.hairline(0.9), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                    Image(systemName: "plus")
                                        .font(.system(size: 22, weight: .medium))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                                .frame(width: 74, height: 74)

                                Text("新建环境")
                                    .font(.rex(13.5, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)

                                Color.clear.frame(height: 18)
                            }
                            .frame(width: 96)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.top, 4)

                Spacer(minLength: 0)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 60)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog("新建观影环境", isPresented: $showAddDialog, titleVisibility: .visible) {
            Button("从当前环境复制") { copyCurrentEnvironment() }
            Button("新建环境") { showNewSheet = true }
            Button("取消", role: .cancel) {}
        } message: {
            Text("复制会带走发现页与资源库配置，观影记录保持独立")
        }
        .sheet(isPresented: $showNewSheet) {
            RexNewEnvironmentSheet { name in
                if let env = envStore.add(name: name) {
                    envStore.activate(env.id)
                    withAnimation { toast = "已创建「\(env.name)」" }
                }
            }
        }
        .alert(
            "删除观影环境？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { env in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) {
                envStore.remove(env.id)
                pendingDelete = nil
                withAnimation { toast = "已删除「\(env.name)」" }
            }
        } message: { env in
            Text("会清空「\(env.name)」的发现页、观看记录、待看、收藏、资源库、模块订阅、播出提醒和下载记录，删除后无法恢复。")
        }
    }

    private func copyCurrentEnvironment() {
        let sourceID = envStore.activeID
        let sourceName = envStore.active.name
        guard let env = envStore.add(name: "\(sourceName) 副本", copying: true) else { return }
        homeStore.copyPages(from: sourceID, to: env.id)
        RexResourceStore.shared.copyResources(from: sourceID, to: env.id)
        envStore.activate(env.id)
        withAnimation { toast = "已复制为「\(env.name)」" }
    }
}

// MARK: - Supporting models（沿用原有定义）

struct CalendarDay: Identifiable {
    let id: String
    let date: Date
    let weekday: Int
    let dayNumber: Int
    let isToday: Bool
    let isTomorrow: Bool

    var weekdayText: String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[(weekday - 1 + 7) % 7]
    }

    var fullDateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: date)
    }

    static var today: CalendarDay {
        make(date: Date(), today: Date())
    }

    static func make(date: Date, today: Date) -> CalendarDay {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: date)
        let day = cal.component(.day, from: date)
        let sameDay = cal.isDate(date, inSameDayAs: today)
        let tomorrow = cal.isDateInTomorrow(date)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return CalendarDay(
            id: f.string(from: date),
            date: date,
            weekday: wd,
            dayNumber: day,
            isToday: sameDay,
            isTomorrow: tomorrow
        )
    }

    /// 以周一为一周起点，offset = 0 表示本周
    static func week(offset: Int) -> [CalendarDay] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let shifted = cal.date(byAdding: .day, value: offset * 7, to: today) ?? today
        let weekday = cal.component(.weekday, from: shifted) // 1 = 周日
        let daysFromMonday = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -daysFromMonday, to: shifted) ?? shifted
        return (0..<7).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: monday) else { return nil }
            return make(date: d, today: today)
        }
    }
}

struct DayStats {
    var hours: Double
    var movies: Int
    var episodes: Int

    static let empty = DayStats(hours: 0, movies: 0, episodes: 0)
}

// MARK: - Timeline

struct TimelineBar: View {
    private let hotspots = [0.02, 0.06, 0.14, 0.22, 0.36, 0.5, 0.71, 0.86, 0.94]

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(RexTheme.track)
                        .frame(height: 4)
                    ForEach(Array(hotspots.enumerated()), id: \.offset) { _, pos in
                        Circle()
                            .fill(RexTheme.accent.opacity(0.4))
                            .frame(width: 5, height: 5)
                            .offset(x: geo.size.width * pos)
                    }
                }
                .frame(height: 8)
            }
            .frame(height: 8)

            HStack {
                Text("00:00")
                Spacer()
                Text("12:00")
                Spacer()
                Text("24:00")
            }
            .font(.rex(10, .medium))
            .foregroundColor(RexTheme.textTertiary)
        }
    }
}
