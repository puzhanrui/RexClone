import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var discoverStore = RexDiscoverStore.shared
    @State private var heroIndex: Int = 0
    @State private var dragOffset: CGFloat = 0
    @State private var toast: String?
    @State private var didStartRotate = false

    private let heroes = RexCatalog.heroItems
    private let treending = RexCatalog.trending

    var body: some View {
        Group {
            switch discoverStore.selected {
            case .home:
                homeBody
            case .avdb:
                AVDBFeedView()
            case .rex:
                RexHomeFeedView()
            }
        }
    }

    private var homeBody: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                // Full-bleed hero art with scrim
                ZStack(alignment: .top) {
                    Color(hex: 0x0D0C14)
                    RexArt(name: currentHero.art, contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .id(currentHero.id)
                        .transition(.opacity)
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.35),
                            Color.black.opacity(0.1),
                            Color.black.opacity(0.62),
                            Color(hex: 0x0F1614).opacity(0.98)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    RadialGradient(
                        colors: [Color(hex: 0x35553F).opacity(0.55), Color.clear],
                        center: .bottom,
                        startRadius: 40,
                        endRadius: size.height * 0.7
                    )
                }
                .frame(width: size.width, height: size.height)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: size.height * 0.36)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                router.push(.detail(currentHero.id))
                            }

                        heroInfo
                            .padding(.horizontal, 22)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                router.push(.detail(currentHero.id))
                            }

                        pageDots
                            .padding(.top, 18)

                        continueSection
                            .padding(.top, 26)

                        trendingSection
                            .padding(.top, 26)

                        Spacer().frame(height: 120)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            withAnimation(.easeInOut(duration: 0.35)) {
                                if value.translation.width < -50 {
                                    heroIndex = (heroIndex + 1) % heroes.count
                                } else if value.translation.width > 50 {
                                    heroIndex = (heroIndex - 1 + heroes.count) % heroes.count
                                }
                            }
                        }
                )

                if let toast = toast {
                    RexToast(text: toast)
                        .padding(.top, 58)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !didStartRotate else { return }
            didStartRotate = true
            startAutoRotate()
        }
    }

    private var currentHero: MediaItem {
        heroes[min(max(heroIndex, 0), heroes.count - 1)]
    }

    // MARK: - Hero text block

    private var heroInfo: some View {
        VStack(spacing: 14) {
            Text(currentHero.title)
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: Color(hex: 0x8FE3B0).opacity(0.55), radius: 14, x: 0, y: 0)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)

            Text(currentHero.metaLine)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))

            Text(currentHero.overview)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundColor(.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .lineLimit(3)
                .padding(.horizontal, 4)

            HStack(spacing: 12) {
                ForEach(currentHero.ratings) { r in
                    HStack(spacing: 4) {
                        Text(r.source)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(sourceColor(r.source))
                            )
                        Text(r.value)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    private func sourceColor(_ source: String) -> Color {
        switch source {
        case "TMDB": return Color(hex: 0x01B4E4)
        case "IMDb": return Color(hex: 0xF5C518)
        case "豆瓣": return Color(hex: 0x2F7A4A)
        case "Bangumi": return Color(hex: 0xE8557A)
        default: return Color(hex: 0x6B6B76)
        }
    }

    private var pageDots: some View {
        HStack(spacing: 7) {
            ForEach(0..<min(heroes.count, 10), id: \.self) { idx in
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) { heroIndex = idx }
                } label: {
                    Circle()
                        .fill(idx == heroIndex ? Color.white : Color.white.opacity(0.38))
                        .frame(width: 7, height: 7)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Continue watching

    private var continueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                router.push(.detail(firstWatching.item.id))
            } label: {
                HStack {
                    Text("继续观看")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 22)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(RexCatalog.continueWatching) { item in
                        Button {
                            router.push(.detail(item.item.id))
                        } label: {
                            WatchProgressCard(item: item)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 22)
            }
        }
    }

    private var firstWatching: WatchItem {
        RexCatalog.continueWatching.first ?? WatchItem(id: "cw", item: currentHero, progress: 0.3, progressText: "看到 06:18", episodeText: "第 1 集")
    }

    // MARK: - Trending

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("正在热映")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    router.push(.explore)
                } label: {
                    Text("探索")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(treending) { item in
                        Button {
                            router.push(.detail(item.id))
                        } label: {
                            PosterCard(item: item, width: 106, onDark: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 22)
            }
        }
    }

    // MARK: - Auto rotate

    private func startAutoRotate() {
        Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 0.5)) {
                    heroIndex = (heroIndex + 1) % heroes.count
                }
            }
        }
    }
}

// MARK: - Watch progress card

struct WatchProgressCard: View {
    let item: WatchItem

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RexArt(name: item.item.art, contentMode: .fill)
                .frame(width: 300, height: 170)
                .clipped()
            LinearGradient(
                colors: [Color.black.opacity(0), Color.black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(item.item.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(item.progressText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                    Text(item.episodeText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.28))
                        Capsule().fill(Color.white)
                            .frame(width: max(6, geo.size.width * item.progress))
                    }
                }
                .frame(height: 3.5)
            }
            .padding(14)
        }
        .frame(width: 300, height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
    }
}
