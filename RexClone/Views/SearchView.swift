import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var router: RexRouter

    @State private var query = ""
    @State private var typeFilter = "不限"
    @State private var genreFilter = "不限"
    @State private var yearFilter = "不限"
    @State private var recentIDs: [String] = ["fanren", "doupo", "avengers5", "dune2", "interstellar"]
    @FocusState private var searchFocused: Bool

    private let typeOptions = ["不限", "电影", "剧集"]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var allGenres: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in RexCatalog.all {
            for genre in item.genres where !seen.contains(genre) {
                seen.insert(genre)
                out.append(genre)
            }
        }
        return out
    }

    private var allYears: [String] {
        var seen = Set<Int>()
        var out: [String] = []
        for item in RexCatalog.all where !seen.contains(item.year) {
            seen.insert(item.year)
            out.append(String(item.year))
        }
        return out.sorted(by: >)
    }

    private func matchesQuery(_ item: MediaItem) -> Bool {
        let q = trimmedQuery
        if q.isEmpty { return true }
        if item.title.localizedCaseInsensitiveContains(q) { return true }
        if item.originalTitle.localizedCaseInsensitiveContains(q) { return true }
        if q.localizedCaseInsensitiveContains(item.title) { return true }
        if item.genres.contains(where: { $0.localizedCaseInsensitiveContains(q) }) { return true }
        if item.cast.contains(where: { $0.localizedCaseInsensitiveContains(q) }) { return true }
        if item.director.localizedCaseInsensitiveContains(q) { return true }
        return false
    }

    private func matchesFilters(_ item: MediaItem) -> Bool {
        if typeFilter == "电影" && item.episodeCount > 1 { return false }
        if typeFilter == "剧集" && item.episodeCount <= 1 { return false }
        if genreFilter != "不限" && !item.genres.contains(genreFilter) { return false }
        if yearFilter != "不限" && String(item.year) != yearFilter { return false }
        return true
    }

    private var movies: [MediaItem] {
        RexCatalog.all.filter { $0.episodeCount <= 1 && matchesFilters($0) && matchesQuery($0) }
    }

    private var series: [MediaItem] {
        RexCatalog.all.filter { $0.episodeCount > 1 && matchesFilters($0) && matchesQuery($0) }
    }

    private var matchedPeople: [CastCredit] {
        let q = trimmedQuery
        if q.isEmpty { return Array(RexCatalog.people.prefix(8)) }
        return RexCatalog.people.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var recentItems: [MediaItem] {
        recentIDs.compactMap { id in RexCatalog.all.first(where: { $0.id == id }) }
    }

    private var showsRecent: Bool {
        trimmedQuery.isEmpty && typeFilter == "不限" && genreFilter == "不限" && yearFilter == "不限"
    }

    private var showsPeopleSkeleton: Bool {
        !trimmedQuery.isEmpty && matchedPeople.isEmpty
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                filterRow

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        peopleSection
                        movieSection
                        tvSection
                        if showsRecent {
                            recentSection
                        }
                        if !trimmedQuery.isEmpty && movies.isEmpty && series.isEmpty && matchedPeople.isEmpty {
                            VStack(spacing: 14) {
                                Text("没有搜索到相关内容")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                Text("试试这些")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                                    .frame(maxWidth: .infinity)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(["凡人修仙传", "斗破苍穹", "复仇者联盟", "沙丘"], id: \.self) { word in
                                            Button {
                                                query = word
                                            } label: {
                                                Text(word)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .foregroundColor(RexTheme.textPrimary)
                                                    .padding(.horizontal, 14)
                                                    .frame(height: 34)
                                                    .background(Capsule().fill(Color.white.opacity(0.6)))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 18)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                        }
                        Spacer(minLength: 120)
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 110)
                }
            }

            VStack {
                Spacer()
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    // MARK: - Filters

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                filterMenu(title: "类型", value: $typeFilter, options: typeOptions)
                filterMenu(title: "分类", value: $genreFilter, options: ["不限"] + allGenres)
                filterMenu(title: "年份", value: $yearFilter, options: ["不限"] + allYears)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func filterMenu(title: String, value: Binding<String>, options: [String]) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(option) {
                    value.wrappedValue = option
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("\(title)：\(value.wrappedValue)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(Capsule().fill(Color.white.opacity(0.55)))
        }
    }

    // MARK: - People

    private var peopleSection: some View {
        let people = matchedPeople
        return VStack(alignment: .leading, spacing: 12) {
            Text("人物")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 18)

            if showsPeopleSkeleton {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(0..<3, id: \.self) { _ in
                        VStack(spacing: 8) {
                            Circle()
                                .fill(Color.white.opacity(0.55))
                                .frame(width: 72, height: 72)
                            Capsule()
                                .fill(Color.white.opacity(0.5))
                                .frame(width: 48, height: 8)
                            Capsule()
                                .fill(Color.white.opacity(0.4))
                                .frame(width: 36, height: 7)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(people) { person in
                            personCell(person)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    private func personCell(_ person: CastCredit) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(Color.white.opacity(0.72))
                Text(String(person.name.prefix(1)))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(width: 72, height: 72)
            .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 2))

            Text(person.name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 84)
            Text(person.role)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
    }

    // MARK: - Result sections

    @ViewBuilder
    private var movieSection: some View {
        if !movies.isEmpty {
            mediaSection(title: "电影", items: movies)
        }
    }

    @ViewBuilder
    private var tvSection: some View {
        if !series.isEmpty {
            mediaSection(title: "电视剧", items: series)
        }
    }

    private func mediaSection(title: String, items: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(items) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            SearchResultCard(item: item)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("最近打开")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                if !recentIDs.isEmpty {
                    Button {
                        recentIDs.removeAll()
                    } label: {
                        Text("清空")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)

            if recentItems.isEmpty {
                Text("暂无记录")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(recentItems) { item in
                            Button {
                                router.push(.detail(item.id))
                            } label: {
                                SearchResultCard(item: item)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    // MARK: - Bottom search bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Button {
                router.pop()
            } label: {
                Image(systemName: "safari")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Color.white.opacity(0.82)))
            }
            .buttonStyle(RexPressStyle())

            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                TextField("搜索", text: $query)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .focused($searchFocused)
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(Color.white.opacity(0.86)))
            .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))

            if !query.isEmpty {
                Button {
                    query = ""
                    searchFocused = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(Color.white.opacity(0.86)))
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }
}

// MARK: - Result card

struct SearchResultCard: View {
    let item: MediaItem

    private var starCount: Int {
        guard let raw = item.ratings.first?.value, let v = Double(raw) else { return 0 }
        return min(5, max(0, Int((v / 2.0).rounded())))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            LinearGradient(
                colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay(RexArt(name: item.poster, contentMode: .fill))
            .frame(width: 76, height: 108)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(item.isSeries ? "剧集" : "电影") · \(item.year) · 暂无分类")
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
                ratingLine
                Text(item.overview)
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(width: 292, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.stroke, lineWidth: 1))
    }

    private var ratingLine: some View {
        HStack(spacing: 4) {
            if let rating = item.ratings.first {
                HStack(spacing: 1) {
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < starCount ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: 0xF5B301))
                    }
                }
                Text(rating.value)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: 0xF5B301))
            } else {
                Text("暂无评分")
                    .font(.system(size: 11.5))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
    }
}
