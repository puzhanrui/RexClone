import SwiftUI

// MARK: - 继续观看：时间与进度文案

enum RexHomeContinueFormat {
    static func relativeTime(_ date: Date) -> String {
        let seconds = max(0, Date().timeIntervalSince(date))
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "刚刚" }
        if minutes < 60 { return "\(minutes) 分钟前" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) 小时前" }
        let days = hours / 24
        if days < 30 { return "\(days) 天前" }
        let months = days / 30
        if months < 12 { return "\(months) 个月前" }
        return "\(months / 12) 年前"
    }

    static func percent(_ record: RexWatchRecord) -> String {
        let p = max(0, min(1, record.progress))
        return String(format: "%.1f%%", p * 100)
    }

    static func totalDuration(_ record: RexWatchRecord) -> String {
        RexWatchRecord.formatTime(record.duration)
    }
}

// MARK: - 继续观看：全宽卡片（列表页 / 长按预览共用）

struct RexHomeContinueCard: View {
    let record: RexWatchRecord
    @ObservedObject private var posterStore = RexMediaPosterStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared

    private var coverURL: String? {
        if let id = record.mediaID {
            if let poster = posterStore.url(for: id) { return poster }
            if let cover = coverStore.url(for: id) { return cover }
        }
        return record.displayCoverURL
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .bottomLeading) {
                    WatchCardArtwork(artName: coverURL == nil ? record.displayArtName : nil, coverURL: coverURL)
                        .frame(width: 132, height: 76)
                        .clipped()
                    LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                        .frame(width: 132, height: 76)
                    VStack(alignment: .leading, spacing: 3) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Circle().fill(Color.black.opacity(0.5)))
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.4))
                                Capsule().fill(Color.white)
                                    .frame(width: max(3, geo.size.width * CGFloat(record.progress)))
                            }
                        }
                        .frame(height: 2.5)
                    }
                    .padding(7)
                }
                .frame(width: 132, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Text(RexHomeContinueFormat.percent(record))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.leading, 2)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(record.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(RexHomeContinueFormat.relativeTime(record.updatedAt))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(RexTheme.textSecondary)
                Text(RexHomeContinueFormat.totalDuration(record))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(.top, 4)

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 4) {
                    Text(String(record.sourceName.prefix(1)))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color(hex: 0x1F1F24)))
                    Text(record.sourceName.isEmpty ? "Rex" : record.sourceName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                }
                if !record.episodeBadge.isEmpty {
                    Text(record.episodeBadge)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(.top, 4)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RexTheme.surface(0.94))
                .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 4)
        )
        .task(id: record.mediaID) {
            guard let id = record.mediaID, let item = record.catalogItem else { return }
            await posterStore.resolve(id: id, title: item.title, originalTitle: item.originalTitle)
        }
    }
}

// MARK: - 继续观看操作菜单

struct RexHomeContinueActions {
    @MainActor
    static func resume(_ record: RexWatchRecord, router: RexRouter, onFail: @escaping (String) -> Void) {
        Task {
            let spec = await RexPlaybackLauncher.resumeSpec(for: record)
            await MainActor.run {
                if let spec = spec {
                    router.push(.playerSpec(spec))
                } else {
                    onFail("续播地址已失效，可从头重新搜索播放")
                }
            }
        }
    }

    @MainActor
    static func openDetail(_ record: RexWatchRecord, router: RexRouter) {
        if let id = record.mediaID, RexCatalog.all.contains(where: { $0.id == id }) {
            router.push(.detail(id))
            return
        }
        let seed = RexDetailSeed(
            id: "history:\(record.id)",
            title: record.title,
            year: "",
            overview: "",
            posterURL: record.displayCoverURL ?? "",
            mediaType: record.episodeIndex != nil || !record.episodeBadge.isEmpty ? "tv" : "movie"
        )
        router.push(.detailSeed(seed))
    }
}

// MARK: - 继续观看全部页

struct RexHomeContinuePage: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var personalStore = RexPersonalStore.shared
    @State private var menuOpen = false
    @State private var toast: String?

    private var records: [RexWatchRecord] {
        historyStore.records.filter { !$0.isLive }
    }

    var body: some View {
        ZStack(alignment: .top) {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if records.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "play.circle")
                                .font(.system(size: 34, weight: .medium))
                                .foregroundColor(RexTheme.textTertiary)
                            Text("还没有观看记录")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .padding(.top, 140)
                    } else {
                        ForEach(records) { rec in
                            Button {
                                RexHomeContinueActions.resume(rec, router: router) { toast = $0 }
                            } label: {
                                RexHomeContinueCard(record: rec)
                            }
                            .buttonStyle(RexPressStyle())
                            .modifier(RexHomeContextPreview(menu: continueMenu(rec)) {
                                VStack(spacing: 10) {
                                    RexHomeContinueCard(record: rec)
                                    Text(rec.episodeBadge.isEmpty ? rec.title : "\(rec.title) · \(rec.episodeBadge)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                }
                                .padding(14)
                                .frame(width: 330)
                                .background(RexTheme.surface(0.94))
                            })
                        }
                    }
                    Spacer(minLength: 100)
                }
                .padding(.horizontal, 16)
                .padding(.top, 54)
            }

            RexHomeNavBar(title: "继续观看", showsMenu: false, menuOpen: $menuOpen)
                .padding(.horizontal, 12)
                .padding(.top, 2)

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 80)
                }
            }
        }
    }

    @ViewBuilder
    private func continueMenu(_ rec: RexWatchRecord) -> some View {
        Section("观看记录") {
            Button {
                RexHomeContinueActions.resume(rec, router: router) { toast = $0 }
            } label: {
                Label("\(rec.title) · \(RexHomeContinueFormat.relativeTime(rec.updatedAt))", systemImage: "clock.arrow.circlepath")
            }
        }
        Section("操作") {
            Button(role: .destructive) {
                historyStore.remove(rec.id)
            } label: {
                Label("移除", systemImage: "trash")
            }
            Button {
                let key = rec.mediaID ?? rec.id
                let added = personalStore.toggleFavorite(key)
                toast = added ? "已收藏" : "已取消收藏"
            } label: {
                Label(personalStore.isFavorite(rec.mediaID ?? rec.id) ? "取消收藏" : "收藏", systemImage: "star")
            }
            Button {
                historyStore.markWatched(rec.id)
                toast = "已标记为观看"
            } label: {
                Label("标记已观看", systemImage: "rectangle.stack.badge.play")
            }
            Button {
                RexHomeContinueActions.openDetail(rec, router: router)
            } label: {
                Label("查看详情", systemImage: "info.circle")
            }
        }
    }
}

// MARK: - 平台 / 公司卡片

struct RexHomeBrandCard: View {
    let brand: RexHomeBrand
    var backdrops: [String] = []
    var compact: Bool = true
    @State private var localImages: [UIImage] = []

    private var cardHeight: CGFloat { compact ? 96 : 110 }

    var body: some View {
        ZStack {
            brandBackground
            HStack(spacing: 8) {
                brandLogo
                    .padding(.leading, 12)
                Spacer(minLength: 0)
                backdropCollage
            }
        }
        .frame(height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.55), lineWidth: 1)
        )
        .task(id: backdrops.joined(separator: "|")) {
            guard localImages.isEmpty, backdrops.allSatisfy({ $0.hasPrefix("art-") || $0.hasPrefix("poster-") }) else { return }
            var out: [UIImage] = []
            for name in backdrops.prefix(3) {
                if let img = RexArtLoader.image(named: name) { out.append(img) }
            }
            localImages = out
        }
    }

    private var brandBackground: some View {
        Group {
            switch brand.style {
            case "netflix":
                LinearGradient(colors: [Color(hex: 0xF5F5F7), Color(hex: 0xE9E9EE)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "disney":
                LinearGradient(colors: [Color(hex: 0xEAF2FF), Color(hex: 0xD7E6FF)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "apple":
                LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEDEDF2)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "hbo":
                LinearGradient(colors: [Color(hex: 0x1B1035), Color(hex: 0x3A1D78)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "hulu":
                LinearGradient(colors: [Color(hex: 0xF4FFF8), Color(hex: 0xDDF8E8)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "prime":
                LinearGradient(colors: [Color(hex: 0xEAF8FF), Color(hex: 0xD5EFFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "paramount":
                LinearGradient(colors: [Color(hex: 0x0A2A66), Color(hex: 0x1B4DA8)], startPoint: .topLeading, endPoint: .bottomTrailing)
            default:
                LinearGradient(colors: [Color.white.opacity(0.92), Color(hex: 0xEFEDF5)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    @ViewBuilder
    private var brandLogo: some View {
        switch brand.style {
        case "netflix":
            Text("NETFLIX")
                .font(.system(size: 16, weight: .black))
                .foregroundColor(Color(hex: 0xE50914))
                .tracking(-0.5)
        case "disney":
            Text("Disney+")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundColor(Color(hex: 0x0B3D91))
        case "apple":
            HStack(spacing: 2) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 15, weight: .semibold))
                Text("tv+")
                    .font(.system(size: 17, weight: .bold))
            }
            .foregroundColor(Color(hex: 0x111111))
        case "hbo":
            Text("HBO max")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
        case "hulu":
            Text("hulu")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundColor(Color(hex: 0x1CE783))
        case "prime":
            Text("prime video")
                .font(.system(size: 12, weight: .heavy))
                .foregroundColor(Color(hex: 0x00A8E1))
        case "paramount":
            HStack(spacing: 2) {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 13, weight: .bold))
                Text("Paramount+")
                    .font(.system(size: 11, weight: .heavy))
            }
            .foregroundColor(.white)
        default:
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(hex: brand.tintHex))
                    Image(systemName: brand.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 28, height: 28)
                Text(brand.name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var backdropCollage: some View {
        ZStack {
            if localImages.count >= 3 {
                collageImage(localImages[0], angle: -12, offset: CGSize(width: 34, height: -4))
                collageImage(localImages[1], angle: 4, offset: CGSize(width: 16, height: 6))
                collageImage(localImages[2], angle: 14, offset: CGSize(width: -2, height: -6))
            } else if backdrops.count >= 3 {
                collageRemote(backdrops[0], angle: -12, offset: CGSize(width: 34, height: -4))
                collageRemote(backdrops[1], angle: 4, offset: CGSize(width: 16, height: 6))
                collageRemote(backdrops[2], angle: 14, offset: CGSize(width: -2, height: -6))
            } else {
                // 占位拼贴
                collageBlock(Color.white.opacity(0.5), angle: -12, offset: CGSize(width: 30, height: -4))
                collageBlock(Color.white.opacity(0.62), angle: 4, offset: CGSize(width: 14, height: 6))
                collageBlock(Color.white.opacity(0.75), angle: 14, offset: CGSize(width: -2, height: -6))
            }
        }
        .frame(width: 108, height: cardHeight)
        .clipped()
    }

    private func collageImage(_ image: UIImage, angle: Double, offset: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 66, height: 86)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .rotationEffect(.degrees(angle))
            .offset(offset)
            .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)
    }

    private func collageRemote(_ url: String, angle: Double, offset: CGSize) -> some View {
        RexRemoteImage(urlString: url, maxPixel: 400)
            .frame(width: 66, height: 86)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .rotationEffect(.degrees(angle))
            .offset(offset)
            .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)
    }

    private func collageBlock(_ color: Color, angle: Double, offset: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(color)
            .frame(width: 66, height: 86)
            .rotationEffect(.degrees(angle))
            .offset(offset)
    }
}

// MARK: - 人物详情页

struct RexHomePersonPage: View {
    @EnvironmentObject private var router: RexRouter
    let person: RexHomePerson
    @State private var credits: [RexHomeItem] = []
    @State private var bio: String = ""
    @State private var birthday: String = ""
    @State private var place: String = ""
    @State private var isLoading = true
    @State private var menuOpen = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ZStack(alignment: .top) {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    header
                    if !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                    if isLoading {
                        ProgressView().padding(.top, 30)
                    } else if credits.isEmpty {
                        Text("暂无参演作品")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.top, 30)
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(credits) { item in
                                Button {
                                    router.push(.detailSeed(item.detailSeed))
                                } label: {
                                    RexHomePosterCard(item: item, subtitle: item.listSubtitle)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }
                    Spacer(minLength: 100)
                }
                .padding(.horizontal, 16)
                .padding(.top, 54)
            }

            RexHomeNavBar(title: person.name, showsMenu: false, menuOpen: $menuOpen)
                .padding(.horizontal, 12)
                .padding(.top, 2)
        }
        .task {
            async let creditsTask = RexTMDBService.personCredits(id: person.id)
            async let detailTask = RexTMDBService.personDetail(id: person.id)
            let list = (try? await creditsTask) ?? []
            let detail = await detailTask
            await MainActor.run {
                // 按热度/评分排序并去重
                var seen = Set<String>()
                var out: [RexHomeItem] = []
                for item in list.sorted(by: { ($0.voteAverage) > ($1.voteAverage) }) {
                    let mapped = RexHomeItem(tmdb: item)
                    if seen.insert(mapped.key).inserted { out.append(mapped) }
                }
                credits = Array(out.prefix(30))
                bio = detail["bio"] ?? ""
                birthday = detail["birthday"] ?? ""
                place = detail["place"] ?? ""
                isLoading = false
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            RexHomePersonAvatar(person: person, size: 96)
            Text(person.name)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
            HStack(spacing: 8) {
                Text(person.roleText)
                if !birthday.isEmpty { Text("· \(birthday)") }
                if !place.isEmpty { Text("· \(place)") }
            }
            .font(.system(size: 12, weight: .regular))
            .foregroundColor(RexTheme.textSecondary)
        }
        .padding(.top, 6)
    }
}

// MARK: - 长按菜单 + 预览（iOS 16+ 才有 preview，iOS 15 回退为普通长按菜单）

struct RexHomeContextPreview<Menu: View, Preview: View>: ViewModifier {
    let menu: Menu
    let preview: Preview

    init(menu: Menu, @ViewBuilder preview: () -> Preview) {
        self.menu = menu
        self.preview = preview()
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.contextMenu { menu } preview: { preview }
        } else {
            content.contextMenu { menu }
        }
    }
}
