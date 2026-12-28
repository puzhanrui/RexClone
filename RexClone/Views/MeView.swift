import SwiftUI
import UniformTypeIdentifiers

struct MeView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var configStore = RexMyConfigStore.shared
    @ObservedObject private var envStore = RexEnvironmentStore.shared
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var subscriptionStore = RexSubscriptionStore.shared
    @ObservedObject private var downloadManager = RexDownloadManager.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var posterStore = RexMediaPosterStore.shared

    @State private var selectedDay: Int = 0
    @State private var calendar: [CalendarDay] = []
    @State private var resuming = false
    @State private var editing = false
    @State private var editMenuModule: RexMyModuleConfig?
    @State private var showManageSheet = false
    @State private var showEnvSheet = false

    private let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                topBar

                ScrollView(showsIndicators: false) {
                    let visible = configStore.visibleModules
                    VStack(spacing: 12) {
                        identityCard

                        ForEach(Array(visible.enumerated()), id: \.element.id) { index, module in
                            v1Block(module, visible: visible, index: index)
                        }

                        manageModulesButton
                        Spacer(minLength: 112)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                }
            }

            if let module = editMenuModule {
                editMenuOverlay(module)
            }
        }
        .onAppear {
            buildCalendar()
        }
        .sheet(isPresented: $showManageSheet) {
            RexMyManageSheet()
        }
        .sheet(isPresented: $showEnvSheet) {
            RexEnvironmentSheet()
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 10) {
            Text("我的")
                .font(.rex(22, .bold))
                .foregroundColor(RexTheme.textPrimary)

            Spacer(minLength: 0)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    editing.toggle()
                    if !editing { editMenuModule = nil }
                }
            } label: {
                Text(editing ? "完成" : "编辑")
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(editing ? RexTheme.accentText : RexTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(RexTheme.surfaceStyle(0.85)))
                    .overlay(Capsule().stroke(RexTheme.hairline(0.7), lineWidth: 0.8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: - 身份总览卡

    private var identityDateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        let wd = Calendar.current.component(.weekday, from: Date())
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return "\(f.string(from: Date())) · \(names[max(0, min(6, wd - 1))])"
    }

    private var identityCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                RexEnvironmentAvatar(seed: envStore.active.colorSeed, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(envStore.active.name)
                        .font(.rex(16.5, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text(identityDateText)
                        .font(.rex(10.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
                Spacer(minLength: 0)
                Button {
                    showEnvSheet = true
                } label: {
                    Text("切换环境")
                        .font(.rex(10.5, .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 13)
            .padding(.top, 11)
            .padding(.bottom, 10)

            RexDivider()

            HStack(spacing: 0) {
                identityStat(value: dayStats.hoursText, unit: "h", title: "今日观看", showDivider: false) {
                    router.push(.stats)
                }
                identityStat(value: "\(watchingRecords.count)", unit: nil, title: "在看", showDivider: true) {
                    router.push(.history)
                }
                identityStat(value: "\(favoriteItems.count)", unit: nil, title: "收藏", showDivider: true) {
                    router.push(.favorites)
                }
                identityStat(value: "\(watchlistItems.count)", unit: nil, title: "待看", showDivider: true) {
                    router.push(.watchlist)
                }
            }
            .padding(.vertical, 10)
        }
        .background(myCardBackground(0.78))
        .overlay(myCardStroke(0.92))
    }

    private func identityStat(value: String, unit: String?, title: String, showDivider: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(value)
                        .font(.rexRounded(18, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    if let unit = unit {
                        Text(unit)
                            .font(.rex(10.5, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                }
                Text(title)
                    .font(.rex(10, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .overlay(
                Group {
                    if showDivider {
                        Rectangle()
                            .fill(RexTheme.separator)
                            .frame(width: 1)
                            .padding(.vertical, 6)
                    }
                },
                alignment: .leading
            )
        }
        .buttonStyle(.plain)
    }

    private func myCardBackground(_ alpha: Double = 0.76) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(RexTheme.surfaceStyle(alpha))
    }

    private func myCardStroke(_ alpha: Double = 0.92) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(RexTheme.hairline(alpha), lineWidth: 0.8)
    }

    /// 收藏（方块）与在看（方块）并排成一行
    private func isPairedWithWatching(_ module: RexMyModuleConfig, at index: Int, in visible: [RexMyModuleConfig]) -> Bool {
        guard module.kind == .favorites, module.style != "poster" else { return false }
        guard index + 1 < visible.count else { return false }
        let next = visible[index + 1]
        guard next.kind == .watching, next.style != "poster" else { return false }
        return !watchingRecords.isEmpty || editing
    }

    private func shouldSkipInPair(_ module: RexMyModuleConfig, at index: Int, in visible: [RexMyModuleConfig]) -> Bool {
        guard module.kind == .watching, module.style != "poster", index > 0 else { return false }
        let prev = visible[index - 1]
        return prev.kind == .favorites && prev.style != "poster"
    }

    // MARK: - 模块包装（编辑态显示 ... 按钮）

    @ViewBuilder
    private func moduleBlock(_ module: RexMyModuleConfig, visibleIndex: Int) -> some View {
        if module.kind == .watching && watchingRecords.isEmpty && !editing {
            EmptyView()
        } else if isEmptyForHiddenRule(module.kind) && !editing {
            EmptyView()
        } else {
            ZStack(alignment: .topTrailing) {
                moduleContent(module, visibleIndex: visibleIndex)

                if editing {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            editMenuModule = module
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(RexTheme.surfaceStyle(0.92)))
                            .overlay(Circle().stroke(RexTheme.hairline(0.7), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .padding(.trailing, 4)
                }
            }
        }
    }

    private func isEmptyForHiddenRule(_ kind: RexMyModuleKind) -> Bool {
        switch kind {
        case .subscriptions: return subscriptionStore.subscriptions.isEmpty
        case .downloads: return downloadManager.visibleTasks.isEmpty
        case .watching: return watchingRecords.isEmpty
        default: return false
        }
    }

    // MARK: - v1 版式分发（保留模块开关与顺序）

    private let quickKinds: [RexMyModuleKind] = [.watchlist, .favorites, .history, .subscriptions, .downloads, .watching]
    private let reportKinds: [RexMyModuleKind] = [.monthly, .genre, .trend1, .trend2]

    @ViewBuilder
    private func v1Block(_ module: RexMyModuleConfig, visible: [RexMyModuleConfig], index: Int) -> some View {
        switch module.kind {
        case .calendar:
            v1EditWrap(module) { myCalendarCard }
        case .overview:
            EmptyView()
        case .history:
            v1EditWrap(module) { myResumeCard }
        case .watchlist, .favorites, .watching, .subscriptions, .downloads:
            if visible.firstIndex(where: { quickKinds.contains($0.kind) }) == index {
                v1EditWrap(module) { myQuickGrid(visible) }
            } else {
                EmptyView()
            }
        case .monthly, .genre, .trend1, .trend2:
            if visible.firstIndex(where: { reportKinds.contains($0.kind) }) == index {
                v1EditWrap(module) { myReportCard }
            } else {
                EmptyView()
            }
        }
    }

    private func v1EditWrap<Content: View>(_ module: RexMyModuleConfig, @ViewBuilder content: () -> Content) -> some View {
        ZStack(alignment: .topTrailing) {
            content()
            if editing {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        editMenuModule = module
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.92)))
                        .overlay(Circle().stroke(RexTheme.hairline(0.7), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                .padding(.trailing, 4)
            }
        }
    }

    // MARK: - v1 追剧日历卡

    private var myCalendarCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("追剧日历")
                    .font(.rex(14.5, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Button {
                    router.push(.calendar)
                } label: {
                    HStack(spacing: 2) {
                        Text("完整日历")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 4) {
                ForEach(Array(calendar.enumerated()), id: \.element.id) { idx, day in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { selectedDay = idx }
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(day.dayNumber)")
                                .font(.rex(14, .bold))
                            Text(day.weekdayText)
                                .font(.rex(9.5, .medium))
                        }
                        .foregroundColor(idx == selectedDay ? .white : RexTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(idx == selectedDay ? Color(hex: 0x7A5CF0) : RexTheme.surface(0.0))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            RexDivider()

            Button {
                router.push(.calendar)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(RexTheme.accent.opacity(0.12)))
                    Text("这天没有排播的剧")
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer(minLength: 0)
                    Text("去添加")
                        .font(.rex(11, .semibold))
                        .foregroundColor(RexTheme.accentText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(myCardBackground(0.76))
        .overlay(myCardStroke())
    }

    // MARK: - v1 继续观看

    private var myResumeCard: some View {
        Group {
            if let rec = recentRecords.first {
                Button {
                    resume(rec)
                } label: {
                    HStack(spacing: 10) {
                        ZStack(alignment: .bottomLeading) {
                            recordArt(rec)
                                .frame(width: 52, height: 70)
                                .clipped()
                            LinearGradient(
                                colors: [Color.black.opacity(0.0), Color.black.opacity(0.55)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            Text(rec.isFinished ? "已看完" : rec.progressText)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(5)
                        }
                        .frame(width: 52, height: 70)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(rec.title)
                                .font(.rex(13.5, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                            Text(rec.isFinished ? "已看完" : rec.progressText)
                                .font(.rex(10.5, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                                .lineLimit(1)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(RexTheme.track)
                                    Capsule().fill(RexTheme.accent)
                                        .frame(width: max(3, geo.size.width * CGFloat(rec.progress)))
                                }
                            }
                            .frame(height: 3)
                        }

                        Spacer(minLength: 0)

                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(RexTheme.accent))
                    }
                    .padding(10)
                    .background(myCardBackground(0.78))
                    .overlay(myCardStroke())
                }
                .buttonStyle(RexPressStyle())
            } else {
                Button {
                    router.tab = .discover
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.circle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(RexTheme.accentText)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(RexTheme.accent.opacity(0.12)))
                        Text("还没有观看记录，先去发现找部片吧")
                            .font(.rex(11.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text("去发现")
                            .font(.rex(11, .semibold))
                            .foregroundColor(RexTheme.accentText)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.58))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(RexTheme.hairline(0.8), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - v1 我的片单宫格

    private func quickTiles(_ visible: [RexMyModuleConfig]) -> [(symbol: String, tint: Color, title: String, count: Int?, destination: RexRoute)] {
        var tiles: [(symbol: String, tint: Color, title: String, count: Int?, destination: RexRoute)] = []
        let has: (RexMyModuleKind) -> Bool = { kind in visible.contains { $0.kind == kind } }
        if has(.watchlist) {
            tiles.append(("rectangle.stack", RexTheme.accent, "待看", watchlistItems.count, .watchlist))
        }
        if has(.favorites) {
            tiles.append(("heart.fill", RexTheme.pink, "收藏", favoriteItems.count, .favorites))
        }
        if has(.history) {
            tiles.append(("clock.arrow.circlepath", RexTheme.warningFill, "历史", nil, .history))
        }
        if has(.subscriptions) {
            tiles.append(("bell.fill", Color(hex: 0x4D7BFF), "订阅", subscriptionStore.subscriptions.count, .subscriptions))
        }
        if has(.downloads) {
            tiles.append(("arrow.down.circle.fill", RexTheme.mint, "下载", downloadManager.visibleTasks.count, .downloads))
        }
        if has(.watching) {
            tiles.append(("play.circle.fill", Color(hex: 0x8B93B0), "在看", watchingRecords.count, .history))
        }
        return tiles
    }

    private func myQuickGrid(_ visible: [RexMyModuleConfig]) -> some View {
        let tiles = quickTiles(visible)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("我的片单")
                    .font(.rex(14.5, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Button {
                    showManageSheet = true
                } label: {
                    Text("管理模块")
                        .font(.rex(11, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                    Button {
                        router.push(tile.destination)
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Image(systemName: tile.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(tile.tint)
                                )
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(tile.title)
                                    .font(.rex(11.5, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                if let count = tile.count {
                                    Text("\(count)")
                                        .font(.rex(10.5, .bold))
                                        .foregroundColor(RexTheme.accentText)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(RexTheme.accent.opacity(0.055))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(RexTheme.hairline(0.6), lineWidth: 0.6)
                        )
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
        .padding(12)
        .background(myCardBackground(0.76))
        .overlay(myCardStroke())
    }

    // MARK: - v1 观影小结

    private func weekdayShortLabel(_ date: Date) -> String {
        let wd = Calendar.current.component(.weekday, from: date)
        return ["日", "一", "二", "三", "四", "五", "六"][max(0, min(6, wd - 1))]
    }

    private var myReportCard: some View {
        let values = last7Seconds()
        let totalSeconds = values.reduce(0, +)
        let maxV = max(values.max() ?? 1, 1)
        let days = last7Days()
        let stats = Array(genreStats.prefix(4))
        let totalGenre = max(1, stats.reduce(0) { $0 + $1.count })

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("观影小结")
                    .font(.rex(14.5, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Text("最近 7 天")
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(values.enumerated()), id: \.offset) { idx, v in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(totalSeconds < 1
                                  ? RexTheme.accent.opacity(0.12)
                                  : (v >= maxV * 0.85 ? RexTheme.accent : RexTheme.accent.opacity(0.35)))
                            .frame(height: totalSeconds < 1 ? 5 : max(5, 40 * CGFloat(v / maxV)))
                        Text(weekdayShortLabel(days[idx]))
                            .font(.rex(9, .medium))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 54, alignment: .bottom)

            if totalSeconds < 1 {
                Text("看了一部片子后，这里会出现你的时长与类型分布")
                    .font(.rex(10.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            } else if !stats.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { _, s in
                        Text("\(s.name) \(Int(Double(s.count) / Double(totalGenre) * 100))%")
                            .font(.rex(9.5, .semibold))
                            .foregroundColor(RexTheme.accentText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(RexTheme.accent.opacity(0.10)))
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(12)
        .background(myCardBackground(0.76))
        .overlay(myCardStroke())
    }

    // MARK: - 日历模块

    private func buildCalendar() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 = 周日
        let start = cal.date(byAdding: .day, value: -(weekday - 1), to: today) ?? today
        var days: [CalendarDay] = []
        for i in 0..<7 {
            if let d = cal.date(byAdding: .day, value: i, to: start) {
                days.append(CalendarDay.make(date: d, today: today))
            }
        }
        calendar = days
        if let idx = days.firstIndex(where: { $0.isToday }) {
            selectedDay = idx
        } else {
            selectedDay = 0
        }
    }

    private var selectedCalendarDay: CalendarDay {
        if calendar.indices.contains(selectedDay) { return calendar[selectedDay] }
        return CalendarDay.today
    }

    private var calendarModule: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(calendar.enumerated()), id: \.element.id) { idx, day in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { selectedDay = idx }
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(day.dayNumber)")
                                .font(.rex(15, .bold))
                            Text(day.weekdayText)
                                .font(.rex(10, .medium))
                        }
                        .foregroundColor(idx == selectedDay ? Color(hex: 0xE85C6A) : RexTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(RexTheme.surface(idx == selectedDay ? 0.92 : 0.0))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(idx == selectedDay ? RexTheme.hairline(0.75) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    router.push(.calendar)
                } label: {
                    Image(systemName: "calendar")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(RexTheme.surfaceStyle(0.72))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(RexTheme.hairline(0.6), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
            }

            Button {
                router.push(.calendar)
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "tv")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Text("这天没有播出的剧")
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("换一天看看，或者去日历里添加追剧")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 观看概览模块

    private var dayStats: (hoursText: String, movies: Int, episodes: Int) {
        let seconds = historyStore.watchedSeconds(on: selectedCalendarDay.date)
        let counts = historyStore.watchedCount(on: selectedCalendarDay.date)
        return (String(format: "%.1f", seconds / 3600), counts.movies, counts.episodes)
    }

    private func overviewDateText(_ day: CalendarDay) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: day.date)
    }

    private var overviewModule: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(selectedCalendarDay.isToday ? "今天" : selectedCalendarDay.weekdayText)
                        .font(.rex(13, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Text(overviewDateText(selectedCalendarDay))
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        overviewStatLine(value: dayStats.hoursText, unit: "小时")
                        overviewStatLine(value: "\(dayStats.movies)", unit: "部电影")
                        overviewStatLine(value: "\(dayStats.episodes)", unit: "集剧集")
                    }
                    TimelineBar()
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.58))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(RexTheme.hairline(0.6), lineWidth: 0.8)
            )

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { idx in
                    Circle()
                        .fill(idx == 1 ? RexTheme.textPrimary.opacity(0.85) : RexTheme.textTertiary.opacity(0.45))
                        .frame(width: 6, height: 6)
                }
            }
        }
    }

    private func overviewStatLine(value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.rexRounded(22, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text(unit)
                .font(.rex(10.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
        }
    }

    // MARK: - 历史观看模块

    private var recentRecords: [RexWatchRecord] {
        let limit = Date().addingTimeInterval(-7 * 24 * 3600)
        return Array(historyStore.records.filter { !$0.isLive && $0.updatedAt >= limit }.prefix(9))
    }

    private var allHistoryRecords: [RexWatchRecord] {
        historyStore.records.filter { !$0.isLive }
    }

    private func historyModule(_ module: RexMyModuleConfig) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                router.push(.history)
            } label: {
                HStack(spacing: 6) {
                    Text("历史观看")
                        .font(.rex(15, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("最近7天")
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if allHistoryRecords.isEmpty {
                Button {
                    router.push(.history)
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "square.grid.3x3")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text("暂无观看记录")
                            .font(.rex(12.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.5))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
            } else if module.style == "poster" {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(recentRecords) { rec in
                            Button {
                                resume(rec)
                            } label: {
                                posterHistoryCard(rec)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                    ForEach(recentRecords) { rec in
                        Button {
                            resume(rec)
                        } label: {
                            historyTile(rec)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
            }
        }
    }

    private func historyTile(_ rec: RexWatchRecord) -> some View {
        ZStack(alignment: .bottomLeading) {
            recordArt(rec)
                .frame(height: 84)
                .frame(maxWidth: .infinity)
                .clipped()
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(rec.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(rec.isFinished ? "已看完" : rec.progressText)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.82))
                    .lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.3))
                        Capsule().fill(Color.white)
                            .frame(width: max(3, geo.size.width * CGFloat(rec.progress)))
                    }
                }
                .frame(height: 2.5)
            }
            .padding(7)
        }
        .frame(height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func posterHistoryCard(_ rec: RexWatchRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                recordArt(rec)
                    .frame(width: 108, height: 162)
                    .clipped()
                LinearGradient(
                    colors: [Color.black.opacity(0.0), Color.black.opacity(0.72)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(width: 108, height: 162)
                Text(rec.isFinished ? "已看完" : rec.progressText)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .padding(6)
            }
            .frame(width: 108, height: 162)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(rec.title)
                .font(.rex(11.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 108, alignment: .leading)
        }
    }

    @ViewBuilder
    private func recordArt(_ rec: RexWatchRecord) -> some View {
        if let override = rec.mediaID.flatMap({ posterStore.url(for: $0) ?? coverStore.url(for: $0) }) {
            RexRemoteImage(urlString: override)
        } else if let art = rec.displayArtName {
            RexArt(name: art, contentMode: .fill)
        } else {
            RexRemoteImage(urlString: rec.displayCoverURL)
        }
    }

    // MARK: - 待看模块

    private var watchlistItems: [MediaItem] { personalStore.watchlistItems }

    private func watchlistModule(_ module: RexMyModuleConfig) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    router.push(.watchlist)
                } label: {
                    HStack(spacing: 4) {
                        Text("待看")
                            .font(.rex(15, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("\(watchlistItems.count)")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    router.push(.watchlist)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if watchlistItems.isEmpty {
                Button {
                    router.push(.watchlist)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "ticket")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Text("还没有待看的影片")
                            .font(.rex(13.5, .semibold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("在详情页加入待看，票根会出现在这里")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
            } else if module.style == "poster" {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(watchlistItems.prefix(10)) { item in
                            Button {
                                router.push(.detail(item.id))
                            } label: {
                                mediaPosterCard(item)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(watchlistItems.prefix(4)) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            mediaTicketCard(item)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
            }
        }
    }

    private func mediaPosterCard(_ item: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RexArt(name: item.poster, contentMode: .fill)
                .frame(width: 108, height: 162)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(item.title)
                .font(.rex(11.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 108, alignment: .leading)
        }
    }

    private func mediaTicketCard(_ item: MediaItem) -> some View {
        HStack(spacing: 8) {
            RexArt(name: item.poster, contentMode: .fill)
                .frame(width: 44, height: 62)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.rex(12, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                Text(item.isSeries ? "剧集" : "电影")
                    .font(.rex(10, .regular))
                    .foregroundColor(RexTheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.55))
        )
    }

    // MARK: - 收藏 / 在看 方块卡

    private var favoriteItems: [MediaItem] { personalStore.favoriteItems }

    private var watchingRecords: [RexWatchRecord] {
        historyStore.records.filter { !$0.isLive && !$0.isFinished && $0.progress > 0.02 }
    }

    private func favoritesModule(_ module: RexMyModuleConfig) -> some View {
        Group {
            if module.style == "poster" && !favoriteItems.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        router.push(.favorites)
                    } label: {
                        HStack(spacing: 6) {
                            Text("收藏")
                                .font(.rex(15, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("\(favoriteItems.count)")
                                .font(.rex(13, .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(favoriteItems.prefix(10)) { item in
                                Button {
                                    router.push(.detail(item.id))
                                } label: {
                                    mediaPosterCard(item)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }
                }
            } else {
                squareStatCard(
                    count: favoriteItems.count,
                    title: "收藏",
                    art: favoriteItems.first?.poster,
                    action: { router.push(.favorites) }
                )
            }
        }
    }

    private func watchingModule(_ module: RexMyModuleConfig) -> some View {
        Group {
            if module.style == "poster" && !watchingRecords.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        router.push(.history)
                    } label: {
                        HStack(spacing: 6) {
                            Text("在看")
                                .font(.rex(15, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text("\(watchingRecords.count)")
                                .font(.rex(13, .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(watchingRecords.prefix(10)) { rec in
                                Button {
                                    resume(rec)
                                } label: {
                                    posterHistoryCard(rec)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }
                }
            } else {
                squareStatCard(
                    count: watchingRecords.count,
                    title: "在看",
                    art: watchingRecords.first?.displayArtName,
                    action: { router.push(.history) }
                )
            }
        }
    }

    private func squareStatCard(count: Int, title: String, art: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.55))
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count)")
                        .font(.rexRounded(26, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(title)
                        .font(.rex(11.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .padding(14)

                if let art = art, !art.isEmpty {
                    HStack {
                        Spacer()
                        VStack {
                            Spacer()
                            RexArt(name: art, contentMode: .fill)
                                .frame(width: 46, height: 64)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .rotationEffect(.degrees(8))
                                .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 3)
                                .padding(.trailing, 12)
                                .padding(.bottom, 10)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 订阅 / 下载模块

    private var subscriptionsModule: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                router.push(.subscriptions)
            } label: {
                HStack(spacing: 6) {
                    Text("订阅")
                        .font(.rex(15, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("\(subscriptionStore.subscriptions.count)")
                        .font(.rex(13, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .buttonStyle(.plain)

            if subscriptionStore.subscriptions.isEmpty {
                simpleEmptyCard(symbol: "bell", title: "还没有订阅", message: "在模块订阅里添加订阅源，更新会出现在这里", action: { router.push(.subscriptions) })
            } else {
                Button {
                    router.push(.subscriptions)
                } label: {
                    VStack(spacing: 0) {
                        ForEach(Array(subscriptionStore.subscriptions.prefix(3).enumerated()), id: \.element.id) { idx, sub in
                            HStack(spacing: 10) {
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(RexTheme.accentText)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sub.name)
                                        .font(.rex(13.5, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                    if !sub.summary.isEmpty {
                                        Text(sub.summary)
                                            .font(.rex(11, .regular))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                            }
                            .padding(.vertical, 9)
                            if idx < min(3, subscriptionStore.subscriptions.count) - 1 {
                                RexDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var downloadsModule: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                router.push(.downloads)
            } label: {
                HStack(spacing: 6) {
                    Text("下载")
                        .font(.rex(15, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("\(downloadManager.visibleTasks.count)")
                        .font(.rex(13, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .buttonStyle(.plain)

            if downloadManager.visibleTasks.isEmpty {
                simpleEmptyCard(symbol: "arrow.down.circle", title: "暂无下载任务", message: "在播放器右上角下载当前集，离线也能观看", action: { router.push(.downloads) })
            } else {
                Button {
                    router.push(.downloads)
                } label: {
                    VStack(spacing: 0) {
                        ForEach(Array(downloadManager.visibleTasks.prefix(3).enumerated()), id: \.element.id) { idx, task in
                            HStack(spacing: 10) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(RexTheme.accentText)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title)
                                        .font(.rex(13.5, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(task.subtitle)
                                        .font(.rex(11, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                            }
                            .padding(.vertical, 9)
                            if idx < min(3, downloadManager.visibleTasks.count) - 1 {
                                RexDivider()
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func simpleEmptyCard(symbol: String, title: String, message: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                Text(title)
                    .font(.rex(13.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(message)
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RexTheme.surfaceStyle(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 本月观看模块（最近 7 天柱状图）

    private func last7Days() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    private func last7Seconds() -> [Double] {
        last7Days().map { historyStore.watchedSeconds(on: $0) }
    }

    private var monthText: String {
        let m = Calendar.current.component(.month, from: Date())
        let names = ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]
        return names[max(0, min(11, m - 1))]
    }

    private var monthlyModule: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("本月观看")
                    .font(.rex(15, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("最近7天")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                Text(monthText)
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }

            let values = last7Seconds()
            if values.reduce(0, +) < 1 {
                VStack(spacing: 8) {
                    Image(systemName: "chart.bar")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Text("本月暂无观看记录")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 64)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.5))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                )
            } else {
                barChart(values: values)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
            }
        }
    }

    private func barChart(values: [Double]) -> some View {
        let maxV = max(values.max() ?? 1, 1)
        let days = last7Days()
        return VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(values.enumerated()), id: \.offset) { idx, v in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(RexTheme.accent.opacity(0.75))
                            .frame(height: max(4, 90 * CGFloat(v / maxV)))
                        Text(shortDayLabel(days[idx]))
                            .font(.rex(9.5, .medium))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 112, alignment: .bottom)
        }
    }

    private func shortDayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "d"
        return f.string(from: date)
    }

    // MARK: - 类型分布模块

    private var genreStats: [(name: String, count: Int)] {
        let limit = Date().addingTimeInterval(-7 * 24 * 3600)
        let records = historyStore.records.filter { !$0.isLive && $0.updatedAt >= limit }
        var counter: [String: Int] = [:]
        for rec in records {
            guard let id = rec.mediaID, let item = RexCatalog.all.first(where: { $0.id == id }) else { continue }
            for g in item.genres.prefix(2) {
                counter[g, default: 0] += 1
            }
        }
        return counter.map { (name: $0.key, count: $0.value) }.sorted { $0.count > $1.count }
    }

    private var genreModule: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("类型分布")
                    .font(.rex(15, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("最近7天")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }

            let stats = genreStats
            if stats.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.pie")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Text("暂无观看类型数据")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 44)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.5))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                )
            } else {
                let total = max(1, stats.reduce(0) { $0 + $1.count })
                let colors: [Color] = [RexTheme.accent, Color(hex: 0xFF8FB4), Color(hex: 0x5CC8FF), Color(hex: 0xFFB35C), Color(hex: 0x49D3B4)]
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        ForEach(Array(stats.prefix(5).enumerated()), id: \.offset) { idx, s in
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(colors[idx % colors.count])
                                    .frame(height: max(6, 90 * CGFloat(s.count) / CGFloat(total)))
                                Text(s.name)
                                    .font(.rex(10, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 112, alignment: .bottom)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.55))
                )
            }
        }
    }

    // MARK: - 分类走势模块

    private func trendModule(_ module: RexMyModuleConfig) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(module.title)
                    .font(.rex(15, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("最近7天")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
            }

            let values = last7Seconds()
            if values.reduce(0, +) < 1 {
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Text("暂无观看走势数据")
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 44)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RexTheme.surfaceStyle(0.5))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(RexTheme.hairline(0.55), lineWidth: 0.8)
                )
            } else {
                barChart(values: values)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.55))
                    )
            }
        }
    }

    // MARK: - 管理模块按钮

    private var manageModulesButton: some View {
        Button {
            showManageSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))
                Text("管理模块 · 排序与显示")
                    .font(.rex(11.5, .semibold))
            }
            .foregroundColor(RexTheme.textSecondary)
            .padding(.horizontal, 15)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(RexTheme.surfaceStyle(0.70))
            )
            .overlay(
                Capsule()
                    .stroke(RexTheme.hairline(0.9), lineWidth: 0.8)
            )
        }
        .buttonStyle(RexPressStyle())
        .padding(.top, 10)
    }

    // MARK: - 编辑菜单（样式 / 位置 / 隐藏）

    private func editMenuOverlay(_ module: RexMyModuleConfig) -> some View {
        ZStack {
            Color.black.opacity(0.16)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.15)) { editMenuModule = nil }
                }

            VStack(alignment: .leading, spacing: 0) {
                Text("样式")
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 4)

                editMenuRow(title: "海报", icon: "rectangle.portrait", selected: module.style == "poster") {
                    configStore.setStyle(module.id, "poster")
                    closeEditMenu(updated: module.id)
                }
                editMenuRow(title: "方块", icon: "square.grid.2x2", selected: module.style == "square") {
                    configStore.setStyle(module.id, "square")
                    closeEditMenu(updated: module.id)
                }

                RexDivider().padding(.vertical, 6)

                Text("位置")
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)

                editMenuRow(title: "上移", icon: "arrow.up", disabled: !configStore.canMove(module.id, offset: -1)) {
                    withAnimation { configStore.move(module.id, offset: -1) }
                    withAnimation(.easeInOut(duration: 0.15)) { editMenuModule = nil }
                }
                editMenuRow(title: "下移", icon: "arrow.down", disabled: !configStore.canMove(module.id, offset: 1)) {
                    withAnimation { configStore.move(module.id, offset: 1) }
                    withAnimation(.easeInOut(duration: 0.15)) { editMenuModule = nil }
                }

                RexDivider().padding(.vertical, 6)

                editMenuRow(title: "隐藏", icon: "eye.slash", selected: false) {
                    withAnimation {
                        configStore.setHidden(module.id, true)
                        editMenuModule = nil
                    }
                }
            }
            .padding(.bottom, 8)
            .frame(width: 226)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(RexTheme.surface(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(RexTheme.hairline(0.6), lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.16), radius: 18, x: 0, y: 8)
            .offset(y: -30)
        }
        .transition(.opacity)
    }

    private func closeEditMenu(updated id: String) {
        withAnimation(.easeInOut(duration: 0.15)) {
            editMenuModule = configStore.config(for: id)
        }
    }

    private func editMenuRow(title: String, icon: String, selected: Bool = false, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 14)
                } else {
                    Color.clear.frame(width: 14, height: 1)
                }
                Text(title)
                    .font(.rex(15, .medium))
                    .foregroundColor(disabled ? RexTheme.textTertiary : RexTheme.textPrimary)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(disabled ? RexTheme.textTertiary : RexTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - 继续播放

    private func resume(_ rec: RexWatchRecord) {
        guard !resuming else { return }
        resuming = true
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: rec)
            await MainActor.run {
                resuming = false
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    router.push(.history)
                }
            }
        }
    }
}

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
