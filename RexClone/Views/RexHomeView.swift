import SwiftUI
import UIKit

// MARK: - 发现首页（对照 Rex 录屏一比一复刻）

struct RexHomeView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var configStore = RexHomeConfigStore.shared
    @ObservedObject private var homeStore = RexHomeStore.shared
    @ObservedObject private var historyStore = RexWatchHistoryStore.shared
    @ObservedObject private var personalStore = RexPersonalStore.shared

    @State private var editing = false
    @State private var immersivePreview = false
    @State private var showAddSheet = false
    @State private var showQuickSort = false
    @State private var showTemplateSheet = false
    @State private var showBannerSheet = false
    @State private var copyModule: RexHomeModuleConfig?
    @State private var toast: String?
    @State private var resuming = false
    @State private var screenHeight: CGFloat = UIScreen.main.bounds.height

    private var modules: [RexHomeModuleConfig] {
        configStore.visibleModules
    }

    private var hiddenModules: [RexHomeModuleConfig] {
        configStore.modules.filter { $0.hidden }
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .bottom) {
                RexPageBackground()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        ForEach(Array(modules.enumerated()), id: \.element.id) { index, module in
                            moduleBlock(module, index: index, screenHeight: height)
                        }

                        if editing {
                            hiddenSection
                            Color.clear.frame(height: 90)
                        } else {
                            editLayoutButton
                            Color.clear.frame(height: 112)
                        }
                    }
                    .padding(.top, 0)
                }
                .refreshable {
                    await homeStore.reloadAll(configStore.modules, force: true)
                }

                if editing {
                    VStack(spacing: 0) {
                        editTopBar
                            .padding(.top, safeTop)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    editBottomBar
                }

                if let toast = toast {
                    VStack {
                        Spacer()
                        RexToast(text: toast)
                            .padding(.bottom, editing ? 130 : 100)
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .task(id: configSignature) {
            await homeStore.reloadAll(configStore.modules)
        }
        .onAppear {
            screenHeight = UIScreen.main.bounds.height
            Task { await homeStore.reloadAll(configStore.modules) }
        }
        .sheet(isPresented: $showAddSheet) {
            RexHomeAddSheet { config in
                configStore.add(config)
                showToast("已添加「\(config.title)」")
            } onTemplate: {
                showAddSheet = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showTemplateSheet = true
                }
            }
        }
        .sheet(isPresented: $showQuickSort) {
            RexHomeQuickSortSheet()
        }
        .sheet(isPresented: $showTemplateSheet) {
            RexHomeTemplateSheet { template in
                configStore.reset(to: template)
                showToast("已应用「\(template.name)」")
            }
        }
        .sheet(isPresented: $showBannerSheet) {
            RexHomeBannerSheet()
        }
        .sheet(item: $copyModule) { module in
            RexHomeCopySheet(module: module) {
                var copy = module
                copy.id = "\(module.source)-copy-\(UUID().uuidString.prefix(5))"
                configStore.add(copy)
                showToast("已复制到当前首页")
            }
        }
    }

    private var configSignature: String {
        configStore.modules.map { "\($0.id)|\($0.hidden)|\($0.bannerEnabled)|\($0.params.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ","))" }.joined(separator: ";")
    }

    // MARK: - 模块渲染

    @ViewBuilder
    private func moduleBlock(_ module: RexHomeModuleConfig, index: Int, screenHeight: CGFloat) -> some View {
        if module.kind == .banner && !module.bannerEnabled {
            if editing {
                VStack(spacing: 6) {
                    VStack(spacing: 8) {
                        Image(systemName: "rectangle.slash")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text("轮播图已关闭")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    if !immersivePreview { editBar(module, index: index) }
                }
                .padding(.horizontal, 16)
            }
        } else if module.kind == .continueWatching && continueRecords.isEmpty && !editing {
            EmptyView()
        } else {
            VStack(spacing: 8) {
                sectionContent(module, index: index, screenHeight: screenHeight)
                if editing && !immersivePreview {
                    editBar(module, index: index)
                        .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private func sectionContent(_ module: RexHomeModuleConfig, index: Int, screenHeight: CGFloat) -> some View {
        switch module.kind {
        case .banner:
            RexHomeBannerView(
                height: min(screenHeight * 0.45, 400),
                editing: editing,
                onSettings: { showBannerSheet = true }
            )
        case .continueWatching:
            continueSection(module)
        case .posterRow:
            posterRowSection(module)
        case .wideRow:
            wideRowSection(module)
        case .immersive:
            immersiveSection(module)
        case .largeGroup:
            largeGroupSection(module)
        case .people:
            peopleSection(module)
        case .networks, .companies:
            brandSection(module)
        case .categories:
            categoriesSection(module)
        case .posterWall:
            posterWallSection(module)
        }
    }

    // MARK: - 继续观看（横向宽卡）

    private var continueRecords: [RexWatchRecord] {
        Array(historyStore.records.filter { !$0.isLive }.prefix(8))
    }

    @ViewBuilder
    private func continueSection(_ module: RexHomeModuleConfig) -> some View {
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: "继续观看", showsChevron: true) {
                router.push(.homeContinue)
            }
            if continueRecords.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "play.circle")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(RexTheme.textTertiary)
                    Text("没有内容")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.55)))
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(continueRecords) { rec in
                            continueCard(rec)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private func continueCard(_ rec: RexWatchRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                resume(rec)
            } label: {
                ZStack(alignment: .bottomLeading) {
                    WatchCardArtwork(artName: continueCover(rec) == nil ? rec.displayArtName : nil, coverURL: continueCover(rec))
                        .frame(width: 232, height: 130)
                        .clipped()
                    LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.72)], startPoint: .center, endPoint: .bottom)
                        .frame(width: 232, height: 130)
                    Text(rec.progressText)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.leading, 10)
                        .padding(.bottom, 9)
                }
                .frame(width: 232, height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(RexPressStyle())
            .modifier(RexHomeContextPreview(menu: continueMenu(rec)) {
                VStack(spacing: 8) {
                    RexHomeContinueCard(record: rec)
                    Text(rec.episodeBadge.isEmpty ? rec.title : "\(rec.title) · \(rec.episodeBadge)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                }
                .padding(14)
                .frame(width: 330)
                .background(Color.white)
            })

            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.title)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text(RexHomeContinueFormat.relativeTime(rec.updatedAt))
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .frame(width: 196, alignment: .leading)

                Menu {
                    continueMenu(rec)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
            }
        }
        .frame(width: 232)
    }

    private func continueCover(_ rec: RexWatchRecord) -> String? {
        if let id = rec.mediaID {
            if let poster = RexMediaPosterStore.shared.url(for: id) { return poster }
            if let cover = RexCoverOverrideStore.shared.url(for: id) { return cover }
        }
        return rec.displayCoverURL
    }

    @ViewBuilder
    private func continueMenu(_ rec: RexWatchRecord) -> some View {
        Section("观看记录") {
            Button {
                resume(rec)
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
                showToast(added ? "已收藏" : "已取消收藏")
            } label: {
                Label(personalStore.isFavorite(rec.mediaID ?? rec.id) ? "取消收藏" : "收藏", systemImage: "star")
            }
            Button {
                historyStore.markWatched(rec.id)
                showToast("已标记为观看")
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
                    showToast("续播地址已失效，可从头重新搜索播放")
                }
            }
        }
    }

    // MARK: - 海报横滑（正在热映 / 正在播出 / 今日动漫 …）

    @ViewBuilder
    private func posterRowSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            if homeStore.isLoading(module.id) && result.items.isEmpty {
                posterRowPlaceholder
            } else if result.items.isEmpty {
                RexHomeEmptyRow()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(result.items.prefix(12).enumerated()), id: \.element.id) { idx, item in
                            Button {
                                openItem(item)
                            } label: {
                                RexHomePosterCard(item: item, subtitle: item.listSubtitle, width: 108)
                            }
                            .buttonStyle(RexPressStyle())
                            .onAppear {
                                if idx == 9 {
                                    Task { await homeStore.loadMore(module) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private var posterRowPlaceholder: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.65))
                            .frame(width: 108, height: 162)
                        RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.5)).frame(width: 64, height: 11)
                        RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.4)).frame(width: 34, height: 9)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - 本周趋势（横版宽卡）

    @ViewBuilder
    private func wideRowSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            if homeStore.isLoading(module.id) && result.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.65))
                                .frame(width: 170, height: 96)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else if result.items.isEmpty {
                RexHomeEmptyRow()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(result.items.prefix(12).enumerated()), id: \.element.id) { idx, item in
                            Button {
                                openItem(item)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xE7E4F0))
                                        RexHomeArt(url: item.backdropURL ?? item.posterURL, artName: item.localArt, maxPixel: 600)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    }
                                    .frame(width: 170, height: 96)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                    Text(item.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(item.wideSubtitle)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(width: 170, alignment: .leading)
                            }
                            .buttonStyle(RexPressStyle())
                            .onAppear {
                                if idx == 9 { Task { await homeStore.loadMore(module) } }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: - 沉浸探索（超大竖版海报）

    @ViewBuilder
    private func immersiveSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            if homeStore.isLoading(module.id) && result.items.isEmpty {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.65))
                    .frame(width: 204, height: 306)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(result.items.prefix(10).enumerated()), id: \.element.id) { _, item in
                            Button {
                                openItem(item)
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0xE7E4F0))
                                    RexHomeArt(url: item.posterURL ?? item.backdropURL, artName: item.localArt, maxPixel: 800)
                                        .frame(width: 204, height: 306)
                                    LinearGradient(colors: [Color.clear, Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                                        .frame(width: 204, height: 110)
                                        .frame(maxHeight: .infinity, alignment: .bottom)
                                    Text(item.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                        .padding(12)
                                }
                                .frame(width: 204, height: 306)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: - 大卡片组（近一月 · 热门综艺 / 备受欢迎 · 电影 …）

    @ViewBuilder
    private func largeGroupSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        if homeStore.isLoading(module.id) && result.items.isEmpty {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.55))
                .frame(height: 250)
                .padding(.horizontal, 16)
        } else if !result.items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(result.items.prefix(8).enumerated()), id: \.element.id) { _, item in
                        largeGroupCard(module: module, item: item, result: result)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func largeGroupCard(module: RexHomeModuleConfig, item: RexHomeItem, result: RexHomeFeedResult) -> some View {
        let siblings = Array(result.items.prefix(8).filter { $0.key != item.key }.prefix(6))
        return VStack(spacing: 10) {
            Button {
                router.push(.homeList(module))
            } label: {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xD8D5E2))
                    RexHomeArt(url: item.backdropURL ?? item.posterURL, artName: item.localArt, maxPixel: 900)
                        .frame(width: 278, height: 156)
                    LinearGradient(colors: [Color.clear, Color.black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                        .frame(width: 278, height: 156)
                    VStack(spacing: 3) {
                        HStack(spacing: 8) {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.7))
                                .rotationEffect(.degrees(-28))
                            Text(module.title)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.7))
                                .rotationEffect(.degrees(28))
                        }
                        Text("查看全部")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.72))
                    }
                    .padding(.bottom, 12)
                }
                .frame(width: 278, height: 156)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(RexPressStyle())

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(siblings) { sub in
                        Button {
                            openItem(sub)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xD8D5E2))
                                    RexHomeArt(url: sub.backdropURL ?? sub.posterURL, artName: sub.localArt, maxPixel: 500)
                                        .frame(width: 122, height: 70)
                                }
                                .frame(width: 122, height: 70)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(sub.title)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                    .lineLimit(1)
                                Text(sub.wideSubtitle)
                                    .font(.system(size: 10.5, weight: .regular))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 122, alignment: .leading)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(width: 278)
        }
        .padding(12)
        .frame(width: 302)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(hex: 0xE9E6F0).opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.55), lineWidth: 1)
        )
    }

    // MARK: - 热门人物

    @ViewBuilder
    private func peopleSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            if homeStore.isLoading(module.id) && result.people.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(0..<4, id: \.self) { _ in
                            VStack(spacing: 7) {
                                Circle().fill(Color.white.opacity(0.65)).frame(width: 78, height: 78)
                                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.5)).frame(width: 54, height: 10)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else if result.people.isEmpty {
                RexHomeEmptyRow()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(result.people.prefix(12)) { person in
                            Button {
                                router.push(.homePerson(person))
                            } label: {
                                VStack(spacing: 6) {
                                    RexHomePersonAvatar(person: person, size: 78)
                                    Text(person.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                        .lineLimit(1)
                                        .frame(width: 82)
                                    Text(person.roleText)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: - 播出平台 / 电影公司

    @ViewBuilder
    private func brandSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        let brands = module.kind == .companies ? RexHomeBrands.companies : RexHomeBrands.networks
        VStack(spacing: 10) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(brands) { brand in
                        Button {
                            var cfg = module
                            cfg.title = brand.name
                            cfg.source = module.kind == .companies ? "companies" : "networks"
                            cfg.params = module.kind == .companies
                                ? ["with_companies": brand.companyID, "sort_by": "popularity.desc"]
                                : ["with_networks": brand.networkID, "type": "tv", "sort_by": "popularity.desc"]
                            cfg.id = "brand-\(brand.id)"
                            router.push(.homeList(cfg))
                        } label: {
                            RexHomeBrandCard(brand: brand, backdrops: result.brandBackdrops[brand.id] ?? [], compact: true)
                                .frame(width: 176)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
            // 分页点（对照录屏的两颗圆点）
            HStack(spacing: 5) {
                Circle().fill(RexTheme.textPrimary.opacity(0.55)).frame(width: 5, height: 5)
                Circle().fill(RexTheme.textPrimary.opacity(0.16)).frame(width: 5, height: 5)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - 分类浏览

    private let browseCategories: [(id: String, title: String, posterIndex: Int)] = [
        ("10751", "合家欢", 0),
        ("16", "动画", 1),
        ("35", "喜剧", 2),
        ("9648", "悬疑", 3)
    ]

    @ViewBuilder
    private func categoriesSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        let selected = module.genreParam
        VStack(spacing: 12) {
            RexHomeSectionHeader(title: module.title, showsChevron: true) {
                router.push(.homeList(module))
            }
            // 2 列分类按钮
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(browseCategories, id: \.id) { cat in
                    Button {
                        Task {
                            await toggleCategory(module, genre: cat.id)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            categoryThumb(index: cat.posterIndex, selected: selected == cat.id)
                            Text(cat.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 10)
                        .frame(height: 58)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(selected == cat.id ? Color.white.opacity(0.92) : Color.white.opacity(0.55))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(selected == cat.id ? Color.white : Color.clear, lineWidth: 1.4)
                        )
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
            .padding(.horizontal, 16)

            // 当前分类海报横滑（无文字，仅海报）
            if homeStore.isLoading(module.id) && result.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(0..<5, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.65))
                                .frame(width: 68, height: 102)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else if !result.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(result.items.prefix(10).enumerated()), id: \.element.id) { _, item in
                            Button {
                                openItem(item)
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xE7E4F0))
                                    RexHomeArt(url: item.posterURL, artName: item.localArt, maxPixel: 400)
                                        .frame(width: 68, height: 102)
                                }
                                .frame(width: 68, height: 102)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(RexPressStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func categoryThumb(index: Int, selected: Bool) -> some View {
        let names = RexCatalog.all.prefix(6).map { $0.poster.isEmpty ? $0.art : $0.poster }
        let name = names.isEmpty ? "" : names[(index * 2) % names.count]
        return ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(hex: 0xD9D6E2))
                .frame(width: 34, height: 44)
                .rotationEffect(.degrees(-8))
                .offset(x: -5, y: 1)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(hex: 0xC9C5D6))
                .frame(width: 34, height: 44)
                .rotationEffect(.degrees(4))
                .offset(x: 4, y: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0xE7E4F0))
                if !name.isEmpty {
                    RexArt(name: name, contentMode: .fill)
                        .frame(width: 34, height: 44)
                }
            }
            .frame(width: 34, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .offset(x: 1, y: 0)
        }
        .frame(width: 46, height: 48)
    }

    private func toggleCategory(_ module: RexHomeModuleConfig, genre: String) async {
        configStore.updateParams(module.id) { params in
            params["with_genres"] = genre
            if ["28", "53"].contains(genre) { params["type"] = "movie" }
            if ["10762", "10764", "10766"].contains(genre) { params["type"] = "tv" }
        }
        guard let updated = configStore.modules.first(where: { $0.id == module.id }) else { return }
        await homeStore.reloadAfterParamChange(updated)
    }

    // MARK: - 高分剧集（白色卡片海报墙）

    @ViewBuilder
    private func posterWallSection(_ module: RexHomeModuleConfig) -> some View {
        let result = homeStore.result(for: module.id)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)
        VStack(spacing: 0) {
            if homeStore.isLoading(module.id) && result.items.isEmpty {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(0..<15, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0xEFEDF5))
                            .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
            } else if result.items.isEmpty {
                RexHomeEmptyRow()
            } else {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Array(result.items.prefix(15).enumerated()), id: \.element.id) { idx, item in
                        Button {
                            openItem(item)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0xEFEDF5))
                                RexHomeArt(url: item.posterURL, artName: item.localArt, maxPixel: 360)
                                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                            }
                            .aspectRatio(2.0 / 3.0, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(RexPressStyle())
                        .onAppear {
                            if idx == 12 { Task { await homeStore.loadMore(module) } }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
            }

            Button {
                router.push(.homeList(module))
            } label: {
                Text(module.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.top, 12)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.9))
        )
        .padding(.horizontal, 16)
    }

    // MARK: - 编辑布局入口

    private var editLayoutButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { editing = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                Text("编辑布局")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(RexTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 编辑模式

    private var safeTop: CGFloat {
        let inset = UIApplication.shared.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.top ?? 0
        return max(inset, 20)
    }

    private var editTopBar: some View {
        HStack(spacing: 16) {
            Spacer(minLength: 0)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { immersivePreview.toggle() }
            } label: {
                Text("沉浸模式")
                    .font(.system(size: 15, weight: immersivePreview ? .bold : .medium))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .buttonStyle(.plain)

            Button {
                showQuickSort = true
            } label: {
                Text("快速排序")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .buttonStyle(.plain)

            Button {
                let text = "RexClone 首页配置：\(configStore.modules.count) 个模块"
                UIPasteboard.general.string = text
                showToast("分享口令已复制")
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { editing = false }
            } label: {
                Text("完成")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xF7F5FC).opacity(0.96), Color(hex: 0xF7F5FC).opacity(0.72), Color(hex: 0xF7F5FC).opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var editBottomBar: some View {
        HStack {
            Spacer()
            Button {
                showAddSheet = true
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 56, height: 56)
                        .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 5)
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }

    private func editBar(_ module: RexHomeModuleConfig, index: Int) -> some View {
        HStack(spacing: 18) {
            editBarButton(icon: "eye.slash", title: "隐藏") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    configStore.setHidden(module.id, hidden: true)
                }
                showToast("已隐藏「\(module.title)」")
            }
            editBarButton(icon: "arrow.up", title: "上移", disabled: index == 0) {
                withAnimation(.easeInOut(duration: 0.2)) { configStore.move(module.id, offset: -1) }
            }
            editBarButton(icon: "arrow.down", title: "下移", disabled: index >= configStore.visibleModules.count - 1) {
                withAnimation(.easeInOut(duration: 0.2)) { configStore.move(module.id, offset: 1) }
            }
            if module.kind == .banner {
                editBarButton(icon: "gearshape", title: "设置") {
                    showBannerSheet = true
                }
            } else {
                editBarButton(icon: "doc.on.doc", title: "复制到") {
                    copyModule = module
                }
            }
            editBarButton(icon: "trash", title: "删除", destructive: true) {
                withAnimation(.easeInOut(duration: 0.2)) { configStore.delete(module.id) }
                showToast("已删除「\(module.title)」")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 34)
    }

    private func editBarButton(icon: String, title: String, destructive: Bool = false, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(destructive ? Color(hex: 0xE5484D) : RexTheme.textSecondary)
            .opacity(disabled ? 0.35 : 1)
            .frame(height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private var hiddenSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !hiddenModules.isEmpty {
                Text("已隐藏的模块")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                    .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(hiddenModules) { module in
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    configStore.setHidden(module.id, hidden: false)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "eye")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(module.title)
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundColor(RexTheme.textPrimary)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(Color.white.opacity(0.85)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: - 工具

    private func openItem(_ item: RexHomeItem) {
        if item.tmdbID != nil {
            router.push(.detailSeed(item.detailSeed))
        } else if item.key.hasPrefix("local:") {
            router.push(.detail(String(item.key.dropFirst("local:".count))))
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.18)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeIn(duration: 0.18)) {
                if toast == text { toast = nil }
            }
        }
    }
}

// MARK: - 分区标题

struct RexHomeSectionHeader: View {
    let title: String
    var showsChevron: Bool = true
    var onTap: (() -> Void)? = nil

    var body: some View {
        Button {
            onTap?()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer(minLength: 0)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary.opacity(0.8))
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onTap == nil)
    }
}

struct RexHomeEmptyRow: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "questionmark.square.dashed")
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text("没有内容")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.5)))
        .padding(.horizontal, 16)
    }
}

// MARK: - 顶部轮播（保留现有轮播视觉与预告片逻辑，仅嵌入浅色首页顶部）

struct RexHomeBannerView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var heroStore = RexDiscoverHeroStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var heroIndex: Int = 0
    @State private var logoURL: String?

    let height: CGFloat
    var editing: Bool = false
    var onSettings: (() -> Void)? = nil

    private var heroes: [RexHeroSlide] {
        heroStore.slides.isEmpty ? RexHeroSlide.localFallback : heroStore.slides
    }

    private var currentHero: RexHeroSlide {
        let list = heroes
        guard !list.isEmpty else { return RexHeroSlide.localFallback[0] }
        return list[min(max(heroIndex, 0), list.count - 1)]
    }

    var body: some View {
        ZStack(alignment: .top) {
            backdrop
            content
            if editing, let onSettings = onSettings {
                HStack {
                    Spacer()
                    Button(action: onSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.black.opacity(0.45)))
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 16)
                    .padding(.top, 54)
                }
            }
        }
        .frame(height: height)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            if !editing { openHero(currentHero) }
        }
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    guard !editing else { return }
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    let count = heroes.count
                    guard count > 1 else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        if value.translation.width < -50 {
                            heroIndex = (min(max(heroIndex, 0), count - 1) + 1) % count
                        } else if value.translation.width > 50 {
                            heroIndex = (min(max(heroIndex, 0), count - 1) - 1 + count) % count
                        }
                    }
                }
        )
        .task {
            await heroStore.load()
        }
        .task(id: currentHero.id) {
            await loadLogo()
        }
        .task(id: heroes.count) {
            await rotate()
        }
        .onChange(of: heroes.count) { newCount in
            if newCount > 0 && heroIndex >= newCount { heroIndex = 0 }
        }
    }

    // MARK: 背景（全宽大图 + 压暗 + 下缘渐隐到页面背景）

    private var backdrop: some View {
        let imageHeight = height * 0.78
        return ZStack(alignment: .top) {
            RexHeroSlideBackdrop(slide: currentHero)
                .frame(maxWidth: .infinity)
                .frame(height: imageHeight)
                .clipped()
                .id(currentHero.id)
                .transition(.opacity)
            // 压暗层：浅色外观下压得更重，保证白色文字在亮色大图上也能读清
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(colorScheme == .dark ? 0.08 : 0.14), location: 0),
                    .init(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.34), location: 0.5),
                    .init(color: Color.black.opacity(colorScheme == .dark ? 0.46 : 0.52), location: 0.82),
                    .init(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.36), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: imageHeight)
        }
        .frame(maxWidth: .infinity)
        .frame(height: imageHeight, alignment: .top)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.68),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .allowsHitTesting(false)
    }

    // MARK: 信息区（居中：标题 Logo → 类型/日期 → 简介 → 评分 → 圆点）

    private var content: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: height * 0.45)
            titleView
                .frame(height: 58)
            Text(metaText)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.95))
                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 1)
                .lineLimit(1)
                .padding(.top, 6)
            Text(currentHero.overview)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundColor(.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 1)
                .padding(.horizontal, 28)
                .padding(.top, 8)
            ratingsRow
                .padding(.top, 10)
            pageDots
                .padding(.top, 14)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var titleView: some View {
        if let url = logoURL, !url.isEmpty {
            RexHomeLogoImage(urlString: url)
                .padding(.horizontal, 30)
        } else {
            Text(currentHero.title)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 2)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .padding(.horizontal, 26)
        }
    }

    private var metaText: String {
        if let item = currentHero.tmdbItem {
            let genres = item.genreNames.prefix(2).joined(separator: " ")
            let date = item.dateText.isEmpty ? item.year : item.dateText
            let line = [genres, date].filter { !$0.isEmpty }.joined(separator: " ")
            if !line.isEmpty { return line }
        }
        return currentHero.metaLine
            .replacingOccurrences(of: " · ", with: " ")
            .replacingOccurrences(of: " / ", with: " ")
    }

    private var ratingsRow: some View {
        HStack(spacing: 12) {
            ForEach(currentHero.ratings) { r in
                HStack(spacing: 4) {
                    Text(r.source)
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(sourceColor(r.source)))
                    Text(r.value)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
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
                        .fill(idx == heroIndex ? RexTheme.textPrimary.opacity(0.9) : RexTheme.textSecondary.opacity(0.4))
                        .frame(width: 6.5, height: 6.5)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @MainActor
    private func loadLogo() async {
        logoURL = nil
        guard let item = currentHero.tmdbItem, RexTMDBConfig.isConfigured else { return }
        let slideID = currentHero.id
        let url = await RexTMDBService.logoURL(mediaType: item.mediaType, id: item.tmdbID)
        guard !Task.isCancelled, currentHero.id == slideID else { return }
        logoURL = url
    }

    private func rotate() async {
        let count = heroes.count
        guard count > 1 else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if Task.isCancelled { break }
            await MainActor.run {
                let currentCount = heroes.count
                guard currentCount > 1 else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    heroIndex = (min(max(heroIndex, 0), currentCount - 1) + 1) % currentCount
                }
            }
        }
    }

    private func openHero(_ slide: RexHeroSlide) {
        if let id = slide.localMediaID {
            router.push(.detail(id))
        } else if let item = slide.tmdbItem {
            router.push(.tmdbDetail(item))
        }
    }
}

/// 标题 Logo（透明 PNG），加载完成后按比例居中展示
struct RexHomeLogoImage: View {
    let urlString: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .task(id: urlString) {
            let loaded = await RexRemoteImageCache.shared.load(urlString, maxPixel: 800)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }
}

// MARK: - 添加模块

struct RexHomeAddSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (RexHomeModuleConfig) -> Void
    var onTemplate: () -> Void

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack {
                    Text("添加模块")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button("选择模板") { onTemplate() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.accentText)
                    Button("关闭") { dismiss() }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .padding(.leading, 14)
                }
                .padding(.horizontal, 18)
                .frame(height: 52)

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(RexHomeModuleFactory.addableModules) { module in
                            Button {
                                onAdd(module)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.white.opacity(0.85))
                                        Image(systemName: symbol(for: module.kind))
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                    }
                                    .frame(width: 38, height: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(module.title)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                        Text(module.kind.title)
                                            .font(.system(size: 11.5, weight: .regular))
                                            .foregroundColor(RexTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(RexTheme.accent)
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 58)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.62)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 30)
                }
            }
        }
    }

    private func symbol(for kind: RexHomeKind) -> String {
        switch kind {
        case .posterRow: return "rectangle.grid.1x2"
        case .wideRow: return "rectangle.grid.1x2.fill"
        case .largeGroup: return "square.stack.3d.up"
        case .people: return "person.2.fill"
        case .networks: return "tv"
        case .companies: return "building.2.fill"
        case .categories: return "square.grid.2x2"
        case .posterWall: return "rectangle.grid.3x2.fill"
        case .immersive: return "photo.fill"
        case .banner: return "photo.on.rectangle"
        case .continueWatching: return "play.circle.fill"
        }
    }
}

// MARK: - 快速排序

struct RexHomeQuickSortSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var configStore = RexHomeConfigStore.shared
    @State private var working: [RexHomeModuleConfig] = []
    @State private var editMode: EditMode = .active

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack {
                    Text("快速排序")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button("保存") {
                        configStore.setOrder(working.filter { !$0.hidden })
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.accentText)
                }
                .padding(.horizontal, 18)
                .frame(height: 52)

                List {
                    ForEach(working) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(RexTheme.textTertiary)
                            Text(item.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            if item.hidden {
                                Text("已隐藏")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.6))
                    }
                    .onMove { from, to in
                        working.move(fromOffsets: from, toOffset: to)
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
            }
        }
        .onAppear {
            working = configStore.modules
        }
    }
}

// MARK: - 选择模板

struct RexHomeTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onApply: (RexHomeTemplate) -> Void
    @State private var segment = 0
    @State private var toast: String?

    private var previewArts: [String] {
        RexCatalog.all.prefix(8).map { $0.poster.isEmpty ? $0.art : $0.poster }
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack {
                    Button("关闭") { dismiss() }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                    Text("选择模板")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button("导入") {
                        toast = "暂无可导入的模板文件"
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.accentText)
                }
                .padding(.horizontal, 18)
                .frame(height: 52)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        // 模板卡横滑
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(RexHomeTemplates.all) { template in
                                    Button {
                                        onApply(template)
                                        dismiss()
                                    } label: {
                                        VStack(spacing: 8) {
                                            ZStack(alignment: .bottomLeading) {
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .fill(Color(hex: 0xE7E4F0))
                                                if let art = previewArts.first {
                                                    RexArt(name: art, contentMode: .fill)
                                                        .frame(width: 112, height: 160)
                                                        .clipped()
                                                }
                                                LinearGradient(colors: [Color.clear, Color.black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                                                    .frame(width: 112, height: 160)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(template.previewTitle)
                                                        .font(.system(size: 13, weight: .bold))
                                                        .foregroundColor(.white)
                                                    Text(template.previewYear)
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundColor(.white.opacity(0.75))
                                                }
                                                .padding(8)
                                            }
                                            .frame(width: 112, height: 160)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .stroke(configStoreTemplate == template.id ? RexTheme.accent : Color.clear, lineWidth: 2)
                                            )
                                            Text(template.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(RexTheme.textPrimary)
                                        }
                                    }
                                    .buttonStyle(RexPressStyle())
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        // 列表预览 - 全宽
                        VStack(spacing: 8) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                ForEach(0..<8, id: \.self) { idx in
                                    templateThumb(idx: idx)
                                }
                            }
                            .padding(.horizontal, 16)
                            Text("列表预览 - 全宽")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                        }

                        // 海报墙 - 双排
                        VStack(spacing: 8) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                ForEach(0..<8, id: \.self) { idx in
                                    templateThumb(idx: idx + 2)
                                }
                            }
                            .padding(.horizontal, 16)
                            Text("海报墙 - 双排")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                        }

                        // 底部来源切换
                        HStack(spacing: 18) {
                            Button {
                                segment = 0
                            } label: {
                                Text("内置")
                                    .font(.system(size: 14, weight: segment == 0 ? .bold : .medium))
                                    .foregroundColor(segment == 0 ? RexTheme.textPrimary : RexTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            Button {
                                segment = 1
                                toast = "社区模板暂不可用"
                            } label: {
                                Text("社区")
                                    .font(.system(size: 14, weight: segment == 1 ? .bold : .medium))
                                    .foregroundColor(segment == 1 ? RexTheme.textPrimary : RexTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 30)
                    }
                    .padding(.top, 6)
                }
            }
            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 60)
                }
            }
        }
    }

    private var configStoreTemplate: String { RexHomeConfigStore.shared.templateID }

    private func templateThumb(idx: Int) -> some View {
        let names = previewArts
        let name = names.isEmpty ? "" : names[idx % names.count]
        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0xE7E4F0))
            if !name.isEmpty {
                RexArt(name: name, contentMode: .fill)
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

// MARK: - 轮播设置（选择轮播数据 / 关闭轮播图）

struct RexHomeBannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var heroStore = RexDiscoverHeroStore.shared
    @ObservedObject private var configStore = RexHomeConfigStore.shared
    @State private var showDataSource = false

    private var bannerModule: RexHomeModuleConfig? {
        configStore.modules.first { $0.kind == .banner }
    }

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack {
                    Button("关闭") { dismiss() }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer()
                    Text("轮播")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Color.clear.frame(width: 32, height: 1)
                }
                .padding(.horizontal, 18)
                .frame(height: 52)

                VStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Color(hex: 0x2F6BFF))
                        RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 46)
                    }
                    .frame(width: 64, height: 64)
                    Text("首页")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)

                    VStack(spacing: 0) {
                        Button {
                            showDataSource.toggle()
                        } label: {
                            HStack {
                                Text("选择轮播数据")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(RexTheme.textPrimary)
                                Spacer()
                                Text(heroStore.source.shortTitle)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                                Image(systemName: showDataSource ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showDataSource {
                            ForEach(RexDiscoverHeroSource.allCases) { source in
                                Button {
                                    heroStore.source = source
                                } label: {
                                    HStack {
                                        Text(source.title)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(RexTheme.textPrimary)
                                        Spacer()
                                        if heroStore.source == source {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(RexTheme.accent)
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                    .frame(height: 42)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.bottom, 6)
                        }

                        Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.6).padding(.horizontal, 14)

                        Button {
                            if let module = bannerModule {
                                configStore.toggleBanner(module.id)
                            }
                            dismiss()
                        } label: {
                            HStack {
                                Text("关闭轮播图")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Color(hex: 0xE5484D))
                                Spacer()
                                Image(systemName: "rectangle.slash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color(hex: 0xE5484D))
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.72)))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    Spacer()
                }
                .padding(.top, 18)
            }
        }
    }
}

// MARK: - 复制到

struct RexHomeCopySheet: View {
    @Environment(\.dismiss) private var dismiss
    let module: RexHomeModuleConfig
    let onCopy: () -> Void

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack {
                    Text("复制到")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    Spacer()
                    Button("关闭") { dismiss() }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .padding(.horizontal, 18)
                .frame(height: 52)

                VStack(spacing: 12) {
                    Text("将「\(module.title)」复制到当前首页末尾")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)

                    Button {
                        onCopy()
                        dismiss()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.on.doc.fill")
                                .font(.system(size: 15, weight: .semibold))
                            Text("复制到当前首页")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(RexTheme.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.72)))
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }
                .padding(.top, 8)
            }
        }
    }
}
