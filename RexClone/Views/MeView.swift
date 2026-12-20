import SwiftUI

struct MeView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared
    @ObservedObject private var posterStore = RexMediaPosterStore.shared
    @State private var selectedDay: Int = 0
    @State private var resuming = false
    @State private var calendar: [CalendarDay] = CalendarDay.week(offset: 0)

    private let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    profileHeader
                    weekStrip
                    scheduleEmptyCard
                    scheduleCard
                    historyCard
                    watchlistRow

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
        .onAppear {
            calendar = CalendarDay.week(offset: 0)
            if let idx = calendar.firstIndex(where: { $0.isToday }) {
                selectedDay = idx
            } else {
                selectedDay = 0
            }
        }
    }

    // MARK: - Profile header

    private var profileHeader: some View {
        HStack(spacing: 10) {
            Button {
                router.push(.environment)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: 0x2F6BFF))
                        RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 36)
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text("默认环境")
                                .font(.rex(16, .bold))
                                .foregroundColor(RexTheme.textPrimary)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                router.push(.environment)
            } label: {
                Text("编辑")
                    .font(.rex(14, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Week strip

    private var weekStrip: some View {
        HStack(spacing: 8) {
            ForEach(Array(calendar.enumerated()), id: \.element.id) { idx, day in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedDay = idx
                    }
                } label: {
                    VStack(spacing: 4) {
                        Text(weekdayLabel(day.weekday))
                            .font(.rex(11, .medium))
                            .foregroundColor(idx == selectedDay ? Color(hex: 0xE85C6A) : RexTheme.textSecondary)
                        Text("\(day.dayNumber)")
                            .font(.rex(15, .bold))
                            .foregroundColor(idx == selectedDay ? Color(hex: 0xE85C6A) : RexTheme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(idx == selectedDay ? RexTheme.surface(0.92) : RexTheme.surface(0.34))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(idx == selectedDay ? Color.white : Color.clear, lineWidth: 1.2)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func weekdayLabel(_ weekday: Int) -> String {
        weekdays[(weekday - 1 + 7) % 7]
    }

    // MARK: - Empty schedule

    private var scheduleEmptyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("这天没有播出的剧")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Button {
                    router.push(.calendar)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.6)))
                }
                .buttonStyle(.plain)
            }
            Text("换一天看看，或者去日历里添加追剧")
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.5))
        )
    }

    // MARK: - Schedule card

    private var dayStats: (hoursText: String, movies: Int, episodes: Int) {
        let selected = calendar.indices.contains(selectedDay) ? calendar[selectedDay] : CalendarDay.today
        let seconds = historyStore.watchedSeconds(on: selected.date)
        let counts = historyStore.watchedCount(on: selected.date)
        return (String(format: "%.1f", seconds / 3600), counts.movies, counts.episodes)
    }

    private var scheduleCard: some View {
        let selected = calendar.indices.contains(selectedDay) ? calendar[selectedDay] : CalendarDay.today
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(selectedDateTitle(selected))
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                if selected.isToday {
                    Text("今天")
                        .font(.rex(10.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
                }
                Spacer()
                Button {
                    router.push(.calendar)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.6)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 0) {
                statColumn(value: dayStats.hoursText, unit: "小时", caption: "观看时长")
                divider
                statColumn(value: "\(dayStats.movies)", unit: "部", caption: "电影")
                divider
                statColumn(value: "\(dayStats.episodes)", unit: "集", caption: "剧集")
            }

            TimelineBar()
                .padding(.top, 4)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(RexTheme.hairline(0.7), lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(RexTheme.separator)
            .frame(width: 1, height: 30)
            .padding(.horizontal, 14)
    }

    private func statColumn(value: String, unit: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.rexRounded(22, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text(unit)
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            Text(caption)
                .font(.rex(10.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectedDateTitle(_ day: CalendarDay) -> String {
        day.fullDateText
    }

    // MARK: - History card

    private var recentRecords: [RexWatchRecord] {
        Array(historyStore.records.filter { !$0.isLive }.prefix(9))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text("历史播放")
                    .font(.rex(18, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                if !recentRecords.isEmpty {
                    Text("\(historyStore.records.filter { !$0.isLive }.count)")
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
                }
                Spacer()
                Button {
                    router.push(.history)
                } label: {
                    HStack(spacing: 3) {
                        Text("全部")
                            .font(.rex(12, .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(RexTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if recentRecords.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "play.rectangle.on.rectangle")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(RexTheme.textTertiary)
                    Text("暂无观看记录")
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("播放的影片会自动记录观看进度，方便下次继续")
                        .font(.rex(12, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button {
                        router.push(.search)
                    } label: {
                        Text("去搜索影片")
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 34)
                            .background(Capsule().fill(RexTheme.accent))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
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
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.58))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(RexTheme.hairline(0.7), lineWidth: 1)
        )
    }

    private func historyTile(_ rec: RexWatchRecord) -> some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let override = rec.mediaID.flatMap({ posterStore.url(for: $0) ?? coverStore.url(for: $0) }) {
                    RexRemoteImage(urlString: override)
                } else if let art = rec.displayArtName {
                    RexArt(name: art, contentMode: .fill)
                } else {
                    RexRemoteImage(urlString: rec.displayCoverURL)
                }
            }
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

    // MARK: - Watchlist row

    private var watchlistRow: some View {
        HStack {
            Button {
                router.push(.watchlist)
            } label: {
                HStack(spacing: 8) {
                    Text("待看")
                        .font(.rex(18, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("\(personalStore.watchlistItems.count)")
                        .font(.rex(12, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.7)))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                router.push(.calendar)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Supporting models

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
