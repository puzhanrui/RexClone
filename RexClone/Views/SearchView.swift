import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var query: String = ""
    @State private var filter: SearchFilter = .all
    @State private var history: [String] = ["星际穿越", "奥本海默", "权力的游戏"]

    enum SearchFilter: String, CaseIterable, Identifiable {
        case all = "不限"
        case movie = "电影"
        case series = "剧集"
        case person = "人物"

        var id: String { rawValue }
    }

    private var results: [MediaItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let textMatched = RexCatalog.all.filter { item in
            item.title.localizedCaseInsensitiveContains(q) ||
            item.originalTitle.localizedCaseInsensitiveContains(q) ||
            item.genres.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
        switch filter {
        case .all:
            return textMatched
        case .movie:
            return textMatched.filter { $0.episodeCount == 1 }
        case .series:
            return textMatched.filter { $0.episodeCount > 1 }
        case .person:
            return RexCatalog.all.filter { item in
                item.director.localizedCaseInsensitiveContains(q) ||
                item.cast.contains(where: { $0.localizedCaseInsensitiveContains(q) })
            }
        }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                searchBar
                    .padding(.horizontal, 18)
                    .padding(.top, 8)

                filterRow
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        if query.isEmpty {
                            historySection
                            discoverSection
                        } else if results.isEmpty {
                            RexEmptyState(
                                symbol: "magnifyingglass",
                                title: "没有搜索到相关内容",
                                message: "换个关键词试试，或调整筛选条件"
                            )
                            .padding(.top, 40)
                        } else {
                            resultGrid
                        }
                        Spacer(minLength: 120)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Button {
                router.pop()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
                TextField("搜索影片、剧集、人物", text: $query)
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Capsule().fill(Color.white.opacity(0.8)))
            .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchFilter.allCases) { f in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { filter = f }
                    } label: {
                        Text(f.rawValue)
                            .font(.rex(12.5, .semibold))
                            .foregroundColor(filter == f ? .white : RexTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(filter == f ? Color(hex: 0x15141B) : Color.white.opacity(0.7))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近打开")
                    .font(.rex(17, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
            }
            if history.isEmpty {
                RexEmptyState(symbol: "clock", title: "暂无记录", message: "搜索过的关键词会出现在这里")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(history, id: \.self) { term in
                        Button {
                            query = term
                        } label: {
                            Text(term)
                                .font(.rex(12.5, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(Capsule().fill(Color.white.opacity(0.66)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("大家都在搜")
                .font(.rex(17, .bold))
                .foregroundColor(RexTheme.textPrimary)

            let suggestions = Array(RexCatalog.all.prefix(6))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                ForEach(suggestions) { item in
                    Button {
                        router.push(.detail(item.id))
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                Color(hex: 0x2E2A45)
                                RexArt(name: item.poster, contentMode: .fill)
                            }
                            .frame(width: 44, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.rex(13, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                Text("\(item.year) · \(item.genreLine)")
                                    .font(.rex(10.5, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.68)))
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
    }

    private var resultGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("找到 \(results.count) 个结果")
                .font(.rex(13, .medium))
                .foregroundColor(RexTheme.textSecondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], alignment: .leading, spacing: 16) {
                ForEach(results) { item in
                    Button {
                        router.push(.detail(item.id))
                    } label: {
                        PosterCard(item: item, width: 104)
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
    }
}
