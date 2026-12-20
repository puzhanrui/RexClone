import SwiftUI

struct ExploreView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var toast: String?

    private let companies = ["漫威影业", "DC", "华纳兄弟", "20世纪影业", "迪士尼", "环球影业", "索尼"]
    private let featuredActorNames = [
        "小罗伯特·唐尼", "克里斯·埃文斯", "佩德罗·帕斯卡", "提莫西·查拉梅",
        "赞达亚", "丽贝卡·弗格森", "郭富城", "梁家辉"
    ]

    private var actors: [CastCredit] {
        let matched = RexCatalog.people.filter { featuredActorNames.contains($0.name) }
        if !matched.isEmpty { return Array(matched.prefix(10)) }
        return Array(RexCatalog.people.prefix(10))
    }

    private var topSeries: [MediaItem] {
        RexCatalog.all
            .filter { $0.isSeries }
            .sorted { bestScore($0) > bestScore($1) }
    }

    private var topMovies: [MediaItem] {
        RexCatalog.all
            .filter { !$0.isSeries }
            .sorted { bestScore($0) > bestScore($1) }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    RexNavHeader(title: "资源探索", trailing: "编辑布局") {
                        showToast("编辑布局")
                    }

                    actorSection
                    seriesSection
                    companySection
                    trendSection

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
    }

    private func bestScore(_ item: MediaItem) -> Double {
        item.ratings.compactMap { Double($0.value) }.max() ?? 0
    }

    private var actorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("演员")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(actors) { person in
                        VStack(spacing: 6) {
                            ZStack {
                                Circle().fill(RexTheme.surfaceStyle(0.72))
                                Text(String(person.name.prefix(1)))
                                    .font(.rex(24, .bold))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            .frame(width: 72, height: 72)
                            .overlay(Circle().stroke(RexTheme.hairline(0.85), lineWidth: 2))

                            Text(person.name)
                                .font(.rex(12.5, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                                .frame(width: 84)
                            Text(person.role)
                                .font(.rex(11, .regular))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private var seriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("高分剧集")
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(topSeries) { item in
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

    private var companySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("电影公司")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(companies, id: \.self) { company in
                        Button {
                            showToast("\(company)（演示）")
                        } label: {
                            Text(company)
                                .font(.rex(13, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(Capsule().fill(RexTheme.surfaceStyle(0.65)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("本周趋势")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(topMovies) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            PosterCard(item: item, width: 116)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
