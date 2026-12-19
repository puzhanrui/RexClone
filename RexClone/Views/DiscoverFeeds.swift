import SwiftUI

// MARK: - 发现源：AVDB

private enum AVDBFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case movie = "电影"
    case series = "剧集"

    var id: String { rawValue }
}

struct AVDBFeedView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var filter: AVDBFilter = .all

    private var sorted: [MediaItem] {
        RexCatalog.all.sorted { bestScore($0) > bestScore($1) }
    }

    private var items: [MediaItem] {
        switch filter {
        case .all: return sorted
        case .movie: return sorted.filter { !$0.isSeries }
        case .series: return sorted.filter { $0.isSeries }
        }
    }

    private func bestScore(_ item: MediaItem) -> Double {
        item.ratings.compactMap { Double($0.value) }.max() ?? 0
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0D0C14).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    filterBar

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 16
                    ) {
                        ForEach(items) { item in
                            Button {
                                router.push(.detail(item.id))
                            } label: {
                                DiscoverPosterTile(item: item)
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 20)

                    Spacer().frame(height: 130)
                }
                .padding(.top, 14)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("AVDB")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("高分影视聚合 · 共 \(items.count) 部")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }
            Spacer()
            Button {
                router.push(.search)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(AVDBFilter.allCases) { f in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { filter = f }
                } label: {
                    Text(f.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(filter == f ? Color(hex: 0x15141B) : Color.white.opacity(0.85))
                        .padding(.horizontal, 15)
                        .frame(height: 32)
                        .background(Capsule().fill(filter == f ? Color.white : Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - 发现源：Rex 首页

struct RexHomeFeedView: View {
    @EnvironmentObject private var router: RexRouter

    private var series: [MediaItem] {
        RexCatalog.all.filter { $0.isSeries }.sorted { bestScore($0) > bestScore($1) }
    }

    private var movies: [MediaItem] {
        RexCatalog.all.filter { !$0.isSeries }.sorted { bestScore($0) > bestScore($1) }
    }

    private var fresh: [MediaItem] {
        RexCatalog.all.sorted { $0.year > $1.year }
    }

    private var featured: MediaItem {
        RexCatalog.heroItems.first ?? RexCatalog.all[0]
    }

    private func bestScore(_ item: MediaItem) -> Double {
        item.ratings.compactMap { Double($0.value) }.max() ?? 0
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0D0C14).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    featuredCard
                    posterRow("今日推荐", items: Array(RexCatalog.heroItems.prefix(6)))
                    posterRow("高分剧集", items: Array(series.prefix(10)))
                    posterRow("热门电影", items: Array(movies.prefix(10)))
                    posterRow("新片速递", items: Array(fresh.prefix(10)))

                    Spacer().frame(height: 130)
                }
                .padding(.top, 14)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Rex 首页")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("官方精选 · 每天发现好片")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }
            Spacer()
            Button {
                router.push(.search)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
    }

    private var featuredCard: some View {
        Button {
            router.push(.detail(featured.id))
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color(hex: 0x1A1826)
                RexArt(name: featured.art, contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 196)
                    .clipped()
                LinearGradient(
                    colors: [Color.black.opacity(0.05), Color.black.opacity(0.72)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text("今日精选")
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.22)))
                    Text(featured.title)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(featured.metaLine)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                        .lineLimit(1)
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.35), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(RexPressStyle())
        .padding(.horizontal, 20)
    }

    private func posterRow(_ title: String, items: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            PosterCard(item: item, width: 104, onDark: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

// MARK: - 发现源共用海报格

struct DiscoverPosterTile: View {
    let item: MediaItem

    private var bestScore: String? {
        item.ratings.compactMap { Double($0.value) }.max().map { String(format: "%.1f", $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    RexArt(name: item.poster, contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.55)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    if let score = bestScore {
                        Text(score)
                            .font(.system(size: 10.5, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                            .padding(6)
                    }
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(item.title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Text("\(item.year) · \(item.genreLine)")
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)
        }
    }
}
