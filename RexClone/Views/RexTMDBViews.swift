import SwiftUI
import UIKit

// MARK: - TMDB 海报卡片（搜索分区 / 发现源 / 相似推荐共用）

struct RexTMDBCard: View {
    let item: RexTMDBItem
    var width: CGFloat = 106
    var height: CGFloat = 150
    var onDark: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                RexRemoteImage(urlString: item.posterURL)
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.55)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                if let score = item.scoreText {
                    Text(score)
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.5)))
                        .padding(6)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text(item.title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(onDark ? .white : RexTheme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: width, height: 32, alignment: .topLeading)

            Text(item.metaLine)
                .font(.system(size: 10.5))
                .foregroundColor(onDark ? Color.white.opacity(0.6) : RexTheme.textSecondary)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
        }
    }
}

// MARK: - TMDB 设置页

struct RexTMDBSettingsView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var heroStore = RexDiscoverHeroStore.shared
    @AppStorage("rex.discover.hero.trailerAutoplay.v1") private var trailerAutoplay: Bool = true
    @State private var host: String = RexTMDBConfig.host
    @State private var apiKey: String = RexTMDBConfig.apiKey
    @State private var imageProxy: Bool = RexTMDBConfig.imageProxyEnabled
    @State private var testing = false
    @State private var statusText: String?
    @State private var statusIsError = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "自定义 TMDB API")

                    if RexTMDBConfig.isConfigured {
                        RexSettingsGroup {
                            RexInfoRow(symbol: "checkmark.seal", title: "当前状态", detail: "已配置 · \(RexTMDBConfig.maskedKey)")
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("API 地址")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                        TextField("https://api.themoviedb.org", text: $host)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                        Text("API Key")
                            .font(.rex(13, .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.top, 2)
                        SecureField("请输入 API Key", text: $apiKey)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(RexTheme.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.85)))

                        Text("支持 v3 API Key，或 eyJ 开头的 v4 Read Access Token。保存后，搜索页的 TMDB 分区、发现页的 TMDB 数据源以及模块里的 TMDB 请求都会使用这里的配置。")
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))

                    RexSettingsGroup {
                        RexToggleRow(
                            title: "通过代理加载图片",
                            subtitle: "无法直接加载 TMDB 图片时可尝试开启，图片加载可能稍慢。",
                            isOn: $imageProxy
                        )
                    }

                    heroSourceCard

                    if let statusText = statusText {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(statusIsError ? Color(hex: 0xE8687A) : Color(hex: 0x2F9E6E))
                                .padding(.top, 1)
                            Text(statusText)
                                .font(.rex(12.5, .medium))
                                .foregroundColor(statusIsError ? Color(hex: 0xC24E61) : Color(hex: 0x2F7A55))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
                    }

                    Button {
                        testAndSave()
                    } label: {
                        HStack(spacing: 8) {
                            if testing {
                                ProgressView().tint(.white)
                            }
                            Text(testing ? "正在连接…" : "测试连接并保存")
                                .font(.rex(15, .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())
                    .disabled(testing)

                    if RexTMDBConfig.isConfigured {
                        Button {
                            clearConfig()
                        } label: {
                            Text("清除配置")
                                .font(.rex(15, .semibold))
                                .foregroundColor(Color(hex: 0xE8687A))
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                        }
                        .buttonStyle(RexPressStyle())
                    }

                    RexSettingsNote(text: "使用你填写的 API 地址和密钥获取影片信息。保存后，搜索页会出现 TMDB 分区；在发现页长按底部按钮，把发现源切换为「TMDB」即可浏览本周热门、热门电影和热门剧集。API Key 可在 themoviedb.org 的账户设置中申请；中国大陆网络直连 api.themoviedb.org 可能不通，可改填可访问的 API 地址，或开启「通过代理加载图片」。")

                    Spacer(minLength: 60)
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
        .onAppear {
            host = RexTMDBConfig.host
            apiKey = RexTMDBConfig.apiKey
            imageProxy = RexTMDBConfig.imageProxyEnabled
        }
    }

    private var heroSourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("发现页轮播")
                    .font(.rex(13, .semibold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                if heroStore.isLoading {
                    ProgressView().scaleEffect(0.7)
                }
                Text(heroStore.isUsingRemote ? "正在使用 TMDB 每日热榜" : "正在使用本地精选")
                    .font(.rex(11, .medium))
                    .foregroundColor(RexTheme.textTertiary)
            }
            HStack(spacing: 6) {
                ForEach(RexDiscoverHeroSource.allCases) { option in
                    let active = heroStore.source == option
                    Button {
                        heroStore.selectSource(option)
                    } label: {
                        Text(option.shortTitle)
                            .font(.rex(12.5, active ? .bold : .medium))
                            .foregroundColor(active ? RexTheme.textPrimary : RexTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(Capsule().fill(active ? RexTheme.surface(0.86) : RexTheme.surface(0.3)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(heroStore.source.detail)
                .font(.rex(11, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().background(RexTheme.separator)
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("自动播放预告片")
                        .font(.rex(13.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("轮播停留约 1.5 秒后静音循环播放预告片（优先 IMDb MP4 直链，失败回退 YouTube）；关闭后只显示静态大图。")
                        .font(.rex(11, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: $trailerAutoplay)
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: RexTheme.accent))
            }
            Button {
                Task { await heroStore.refresh() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                    Text("刷新轮播缓存")
                        .font(.rex(12.5, .semibold))
                }
                .foregroundColor(RexTheme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(RexTheme.surfaceStyle(0.62)))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func testAndSave() {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            statusIsError = true
            statusText = "请输入 API Key"
            return
        }
        let hostValue = RexTMDBConfig.normalizeHost(host)
        host = hostValue
        testing = true
        statusText = nil
        Task { @MainActor in
            do {
                try await RexTMDBService.testConnection(key: key, host: hostValue)
                RexTMDBConfig.save(key: key, host: hostValue, imageProxy: imageProxy)
                RexSearchStore.shared.invalidateTMDB()
                heroStore.selectSource(heroStore.source)
                testing = false
                statusIsError = false
                statusText = "配置已保存"
                showToast("配置已保存")
                RexLog.info(.app, "TMDB 配置已保存：\(hostValue)")
            } catch {
                testing = false
                statusIsError = true
                statusText = error.localizedDescription
                RexLog.warn(.app, "TMDB 连接测试失败：\(error.localizedDescription)")
            }
        }
    }

    private func clearConfig() {
        RexTMDBConfig.clear()
        Task { @MainActor in
            RexSearchStore.shared.invalidateTMDB()
            heroStore.selectSource(heroStore.source)
        }
        host = RexTMDBConfig.defaultHost
        apiKey = ""
        imageProxy = false
        statusIsError = false
        statusText = "已清除 TMDB 配置"
        showToast("已清除 TMDB 配置")
        RexLog.info(.app, "TMDB 配置已清除")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - TMDB 发现源

struct RexTMDBFeedView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var trending: [RexTMDBItem] = []
    @State private var popularMovies: [RexTMDBItem] = []
    @State private var popularTV: [RexTMDBItem] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var configured = RexTMDBConfig.isConfigured
    @State private var loadToken = 0
    @State private var lastRefresh: Date?
    @State private var toast: String?

    var body: some View {
        ZStack {
            Color(hex: 0x0D0C14).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if !configured {
                        notConfiguredCard
                    } else if loading && trending.isEmpty && popularMovies.isEmpty && popularTV.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text("正在加载 TMDB 热播…")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                    } else if let errorText = errorText, trending.isEmpty && popularMovies.isEmpty && popularTV.isEmpty {
                        errorCard(errorText)
                    } else {
                        if loading {
                            HStack(spacing: 6) {
                                ProgressView().tint(.white)
                                Text("正在刷新…")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.62))
                            }
                            .padding(.horizontal, 20)
                        }
                        if !trending.isEmpty {
                            row("本周热门", items: trending)
                        }
                        if !popularMovies.isEmpty {
                            row("热门电影", items: popularMovies)
                        }
                        if !popularTV.isEmpty {
                            row("热门剧集", items: popularTV)
                        }
                    }

                    Spacer(minLength: 140)
                }
                .padding(.top, 14)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 60)
                }
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            let now = RexTMDBConfig.isConfigured
            if now != configured {
                configured = now
                if now { load() }
            } else if now && trending.isEmpty && popularMovies.isEmpty && popularTV.isEmpty && !loading && errorText == nil {
                load()
            }
        }
        .onChange(of: toast) { newValue in
            guard newValue != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                toast = nil
            }
        }
    }

    private var refreshSuffix: String {
        guard let lastRefresh = lastRefresh else { return "" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return " · 更新于 \(f.string(from: lastRefresh))"
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("TMDB")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(configured ? "热门影视 · 数据来自 TMDB\(refreshSuffix)" : "尚未配置 TMDB API")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }
            Spacer()
            if configured {
                Button {
                    load(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                        .rotationEffect(.degrees(loading ? 360 : 0))
                        .animation(loading ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: loading)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }

    private var notConfiguredCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(hex: 0x01B4E4))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.1)))
                Text("尚未配置 TMDB API")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
            Text("在「设置 → 数据与资源 → 自定义 TMDB API」中填入 API Key 后，这里会显示 TMDB 的本周热门、热门电影与热门剧集；搜索结果也会补充 TMDB 条目。")
                .font(.system(size: 12.5))
                .foregroundColor(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                router.push(.tmdbSettings)
            } label: {
                Text("去配置")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x01B4E4)))
            }
            .buttonStyle(RexPressStyle())
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.08)))
        .padding(.horizontal, 20)
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TMDB 加载失败")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundColor(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    load(force: true)
                } label: {
                    Text("重试")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.16)))
                }
                .buttonStyle(RexPressStyle())
                Button {
                    router.push(.tmdbSettings)
                } label: {
                    Text("检查配置")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x01B4E4)))
                }
                .buttonStyle(RexPressStyle())
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.08)))
        .padding(.horizontal, 20)
    }

    private func row(_ title: String, items: [RexTMDBItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Array(items.prefix(20))) { item in
                        Button {
                            openTMDBItem(item)
                        } label: {
                            RexTMDBCard(item: item, width: 112, height: 168, onDark: true)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    /// 与搜索页 TMDB 分区保持一致：优先进入内置目录详情，否则用种子进入聚合详情页
    private func openTMDBItem(_ item: RexTMDBItem) {
        if let id = RexCatalog.matchID(title: item.title) {
            router.push(.detail(id))
        } else {
            router.push(.detailSeed(RexDetailSeed(tmdb: item)))
        }
    }

    private func load(force: Bool = false) {
        guard RexTMDBConfig.isConfigured else {
            configured = false
            return
        }
        if loading && !force { return }
        configured = true
        loadToken += 1
        let token = loadToken
        loading = true
        errorText = nil
        Task { @MainActor in
            do {
                async let t = RexTMDBService.trending()
                async let m = RexTMDBService.popularMovies()
                async let s = RexTMDBService.popularTV()
                let (tv, mv, sv) = try await (t, m, s)
                guard token == loadToken else { return }
                trending = tv
                popularMovies = mv
                popularTV = sv
                loading = false
                lastRefresh = Date()
                showToast("已刷新 TMDB 热门")
                RexLog.info(.app, "TMDB 发现页加载完成：本周热门 \(tv.count) · 电影 \(mv.count) · 剧集 \(sv.count)")
            } catch {
                guard token == loadToken else { return }
                loading = false
                errorText = error.localizedDescription
                showToast("刷新失败：\(error.localizedDescription)")
                RexLog.warn(.app, "TMDB 加载失败：\(error.localizedDescription)")
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
    }
}

// MARK: - TMDB 详情页

struct RexTMDBDetailView: View {
    let item: RexTMDBItem
    @EnvironmentObject private var router: RexRouter
    @State private var detail: RexTMDBDetail?
    @State private var loading = true
    @State private var errorText: String?
    @State private var catHits: [CatSourceHit] = []
    @State private var catLoading = true

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    RexNavHeader(title: item.isSeries ? "剧集" : "电影", trailing: "刷新", onTrailing: {
                        loadAll()
                    })

                    heroCard

                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载 TMDB 详情…")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .padding(.horizontal, 4)
                    } else if let errorText = errorText, detail == nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("TMDB 详情加载失败")
                                .font(.rex(14, .semibold))
                                .foregroundColor(RexTheme.textPrimary)
                            Text(errorText)
                                .font(.system(size: 12.5))
                                .foregroundColor(RexTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.66)))
                    }

                    if detail != nil, !overviewText.isEmpty {
                        sectionBlock(title: "剧情简介") {
                            Text(overviewText)
                                .font(.system(size: 13.5))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if let detail = detail {
                        if let cast = detail.credits?.cast, !cast.isEmpty {
                            castSection(Array(cast.prefix(12)))
                        }
                        if !detail.recommendationItems.isEmpty {
                            recommendSection(detail.recommendationItems)
                        }
                    }

                    catSourceSection

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
        }
        .task(id: item.id) {
            loadAll()
        }
    }

    // MARK: 头部信息

    private var titleText: String {
        detail?.displayTitle ?? item.title
    }

    private var originalText: String {
        if let detail = detail { return detail.originalNameText }
        return item.originalTitle == item.title ? "" : item.originalTitle
    }

    private var metaText: String {
        var parts: [String] = [item.isSeries ? "剧集" : "电影"]
        let year = (detail?.year).flatMap { $0.isEmpty ? nil : $0 } ?? item.year
        if !year.isEmpty { parts.append(year) }
        if let minutes = detail?.runtimeMinutes {
            parts.append(item.isSeries ? "单集约 \(minutes) 分钟" : "\(minutes) 分钟")
        }
        if item.isSeries, let seasons = detail?.numberOfSeasons, seasons > 0 {
            parts.append("共 \(seasons) 季")
        }
        return parts.joined(separator: " · ")
    }

    private var scoreText: String? {
        detail?.scoreText ?? item.scoreText
    }

    private var genreText: String {
        detail?.genreLine ?? ""
    }

    private var overviewText: String {
        (detail?.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RexRemoteImage(urlString: backdropURL, maxPixel: 2200)
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.78)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(titleText)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    if !originalText.isEmpty {
                        Text(originalText)
                            .font(.system(size: 12.5))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 176)
            .clipped()

            HStack(alignment: .top, spacing: 12) {
                RexRemoteImage(urlString: posterURL)
                    .frame(width: 92, height: 132)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(titleText)
                        .font(.rex(18, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(2)
                    Text(metaText)
                        .font(.rex(12.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let score = scoreText {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: 0xF5B301))
                            Text("TMDB \(score)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(Color(hex: 0xD99A00))
                        }
                    }
                    if !genreText.isEmpty {
                        Text(genreText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var backdropURL: String? {
        if let path = detail?.backdropPath, !path.isEmpty {
            return RexTMDBService.imageURL(path: path, size: "original")
        }
        return item.backdropLargeURL ?? item.backdropURL
    }

    private var posterURL: String? {
        if let path = detail?.posterPath, !path.isEmpty {
            return RexTMDBService.imageURL(path: path, size: "original")
        }
        return item.posterLargeURL ?? item.posterURL
    }

    // MARK: 区块

    private func sectionBlock<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func castSection(_ cast: [RexTMDBCast]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("主演")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(cast) { person in
                        VStack(spacing: 6) {
                            RexRemoteImage(urlString: person.profileURL)
                                .frame(width: 68, height: 68)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(RexTheme.hairline(0.85), lineWidth: 2))
                            Text(person.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                                .frame(width: 80)
                            if let character = person.character, !character.isEmpty {
                                Text(character)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                                    .frame(width: 80)
                            }
                        }
                    }
                }
            }
        }
    }

    private func recommendSection(_ items: [RexTMDBItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("相似推荐")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(items.prefix(12))) { rec in
                        Button {
                            if let id = RexCatalog.matchID(title: rec.title) {
                                router.push(.detail(id))
                            } else {
                                router.push(.detailSeed(RexDetailSeed(tmdb: rec)))
                            }
                        } label: {
                            RexTMDBCard(item: rec)
                        }
                        .buttonStyle(RexPressStyle())
                    }
                }
            }
        }
    }

    private var catSourceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("用猫源播放")
                .font(.rex(19, .bold))
                .foregroundColor(RexTheme.textPrimary)
            if catLoading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在匹配猫源资源…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            } else if catHits.isEmpty {
                Text("猫源暂未找到匹配资源，可返回搜索页用其他关键词试试。")
                    .font(.system(size: 13))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))
            } else {
                ForEach(catHits.prefix(6)) { hit in
                    Button {
                        router.push(.catDetail(hit))
                    } label: {
                        CatSourceRow(hit: hit)
                    }
                    .buttonStyle(RexPressStyle())
                }
            }
        }
    }

    // MARK: 加载

    private func loadAll() {
        loading = true
        errorText = nil
        Task { @MainActor in
            do {
                let value = try await RexTMDBService.detail(mediaType: item.mediaType, id: item.tmdbID)
                detail = value
                loading = false
                if let mediaID = RexCatalog.matchID(title: value.displayTitle) {
                    RexRecentOpenedStore.shared.record(mediaID)
                    if let path = value.posterPath, !path.isEmpty,
                       let poster = RexTMDBService.imageURL(path: path, size: "w500") {
                        RexMediaPosterStore.shared.set(poster, for: mediaID)
                    }
                } else {
                    RexRecentOpenedStore.shared.record(seed: RexDetailSeed(tmdb: item))
                }
                RexLog.info(.app, "TMDB 详情加载完成：\(value.displayTitle)")
            } catch {
                loading = false
                errorText = error.localizedDescription
                RexLog.warn(.app, "TMDB 详情加载失败：\(error.localizedDescription)")
            }
        }
        loadCatSources()
    }

    private func loadCatSources() {
        catLoading = true
        let names = [item.title, item.originalTitle]
        Task { @MainActor in
            var seen = Set<String>()
            var merged: [CatSourceHit] = []
            for name in names {
                let query = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !query.isEmpty else { continue }
                let hits = await CatSourceService.shared.hits(forTitle: query)
                for hit in hits where !seen.contains(hit.id) {
                    seen.insert(hit.id)
                    merged.append(hit)
                }
                if !merged.isEmpty { break }
            }
            catHits = merged
            catLoading = false
        }
    }
}
