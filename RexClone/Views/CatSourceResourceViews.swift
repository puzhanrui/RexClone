import SwiftUI
import WebKit

// MARK: - 播放资源列表（半屏弹出，列出当前清晰度下全部来源/网盘的资源）

struct CatSourceResourceSheet: View {
    let groups: [CatSourceResourceGroup]
    let resolvingID: String?
    let onPick: (CatSourcePlayResource) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var mediaKind: MediaKind = .video

    enum MediaKind: String, CaseIterable, Identifiable {
        case video = "视频"
        case audio = "音频"

        var id: String { rawValue }
    }

    private var allResources: [CatSourcePlayResource] {
        groups.flatMap { $0.resources }
    }

    private var videoCount: Int { allResources.filter { !$0.isAudio }.count }
    private var audioCount: Int { allResources.filter { $0.isAudio }.count }

    private var visibleGroups: [(group: CatSourceResourceGroup, items: [CatSourcePlayResource])] {
        groups.compactMap { group in
            let items = mediaKind == .video ? group.videoResources : group.audioResources
            return items.isEmpty ? nil : (group, items)
        }
    }

    private var titleText: String {
        if groups.count == 1, let first = groups.first { return first.displayTitle }
        return "全部资源"
    }

    private var subtitleText: String {
        let source = groups.first?.sourceName ?? ""
        let pan = groups.first?.panName ?? ""
        var parts: [String] = []
        if !source.isEmpty { parts.append(source) }
        if !pan.isEmpty { parts.append(pan) }
        parts.append("共 \(allResources.count) 条")
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                if visibleGroups.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: mediaKind == .video ? "film" : "music.note")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text(mediaKind == .video ? "该来源暂无视频资源" : "该来源暂无音频资源")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 12, pinnedViews: []) {
                            ForEach(visibleGroups, id: \.group.id) { entry in
                                if groups.count > 1 {
                                    HStack(spacing: 6) {
                                        Text(entry.group.displayTitle)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                        Text("\(entry.items.count) 条")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(RexTheme.textTertiary)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.top, 2)
                                }
                                ForEach(entry.items) { res in
                                    Button {
                                        onPick(res)
                                    } label: {
                                        resourceCard(res)
                                    }
                                    .buttonStyle(RexPressStyle())
                                    .disabled(resolvingID != nil)
                                }
                            }
                            Spacer(minLength: 12)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                    }
                }

                mediaSwitcher
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }
        }
        .onAppear {
            if videoCount == 0 && audioCount > 0 {
                mediaKind = .audio
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(titleText)
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(.rex(12, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.42)))
            }
            .buttonStyle(.plain)
        }
    }

    private func resourceCard(_ res: CatSourcePlayResource) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 8) {
                Text(res.badgeTitle)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                if !res.panName.isEmpty {
                    Text(res.panName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary.opacity(0.75))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Capsule().fill(Color.white.opacity(0.34)))
                }
                Spacer(minLength: 0)
                if let rid = resolvingID, rid == res.id || rid.hasPrefix(res.id + "|") {
                    ProgressView().scaleEffect(0.7)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
            }

            Text(res.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                if !res.sizeText.isEmpty {
                    metaItem(symbol: "internaldrive", text: res.sizeText)
                }
                if !res.bitrateText.isEmpty {
                    metaItem(symbol: "waveform", text: res.bitrateText)
                }
                if res.sizeText.isEmpty && res.bitrateText.isEmpty {
                    metaItem(symbol: "link", text: res.siteName)
                }
            }

            if !res.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(res.tags.prefix(5), id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(RexTheme.textPrimary.opacity(0.78))
                                .padding(.horizontal, 8)
                                .frame(height: 22)
                                .background(Capsule().fill(Color.white.opacity(0.3)))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.45), lineWidth: 1)
        )
    }

    private func metaItem(symbol: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
        }
        .foregroundColor(RexTheme.textSecondary)
    }

    private var mediaSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(MediaKind.allCases) { kind in
                let count = kind == .video ? videoCount : audioCount
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { mediaKind = kind }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: kind == .video ? "play.rectangle" : "music.note")
                            .font(.system(size: 12, weight: .semibold))
                        Text(kind.rawValue)
                            .font(.rex(13.5, mediaKind == kind ? .bold : .medium))
                        if count > 0 {
                            Text("\(count)")
                                .font(.system(size: 11, weight: .semibold))
                                .opacity(0.75)
                        }
                    }
                    .foregroundColor(mediaKind == kind ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(
                        Group {
                            if mediaKind == kind {
                                Capsule().fill(Color.white.opacity(0.55))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.28)))
    }
}

// MARK: - 资源剧集列表（点击网盘分享后弹出，列出分享内的剧集 / 文件）

struct CatSourceEpisodeSheet: View {
    let resource: CatSourcePlayResource
    let episodes: [CatSourceResourceEpisode]
    let resolvingID: String?
    let onPick: (CatSourceResourceEpisode) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var mediaKind: MediaKind = .video

    enum MediaKind: String, CaseIterable, Identifiable {
        case video = "视频"
        case audio = "音频"

        var id: String { rawValue }
    }

    private var videoEpisodes: [CatSourceResourceEpisode] { episodes.filter { !$0.isAudio } }
    private var audioEpisodes: [CatSourceResourceEpisode] { episodes.filter { $0.isAudio } }
    private var visibleEpisodes: [CatSourceResourceEpisode] {
        mediaKind == .video ? videoEpisodes : audioEpisodes
    }

    private var subtitleText: String {
        var parts: [String] = []
        if !resource.panName.isEmpty { parts.append(resource.panName) }
        if !resource.sourceName.isEmpty { parts.append(resource.sourceName) }
        if mediaKind == .video {
            parts.append(videoEpisodes.count == 1 ? "共 1 个文件" : "共 \(videoEpisodes.count) 集")
        } else {
            parts.append("共 \(audioEpisodes.count) 个音频")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                if visibleEpisodes.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: mediaKind == .video ? "film" : "music.note")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text(mediaKind == .video ? "该分享暂无视频文件" : "该分享暂无音频文件")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                            ForEach(visibleEpisodes) { ep in
                                Button {
                                    onPick(ep)
                                } label: {
                                    episodeRow(ep)
                                }
                                .buttonStyle(RexPressStyle())
                                .disabled(resolvingID != nil)
                            }
                            Spacer(minLength: 12)
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 2)
                    }
                }

                if !videoEpisodes.isEmpty && !audioEpisodes.isEmpty {
                    mediaSwitcher
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                } else {
                    Color.clear.frame(height: 12)
                }
            }
        }
        .onAppear {
            if videoEpisodes.isEmpty && !audioEpisodes.isEmpty {
                mediaKind = .audio
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(resource.title)
                    .font(.rex(18, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                Text(subtitleText)
                    .font(.rex(12, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.42)))
            }
            .buttonStyle(.plain)
        }
    }

    private func episodeRow(_ ep: CatSourceResourceEpisode) -> some View {
        HStack(spacing: 12) {
            Text(ep.episodeLabel)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)
                .frame(minWidth: 62, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(ep.displayName)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary.opacity(0.86))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !ep.sizeText.isEmpty {
                    Text(ep.sizeText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }
            Spacer(minLength: 0)
            if resolvingID == ep.id {
                ProgressView().scaleEffect(0.7)
            } else {
                Image(systemName: "play.circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.45), lineWidth: 1)
        )
    }

    private var mediaSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(MediaKind.allCases) { kind in
                let count = kind == .video ? videoEpisodes.count : audioEpisodes.count
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { mediaKind = kind }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: kind == .video ? "play.rectangle" : "music.note")
                            .font(.system(size: 12, weight: .semibold))
                        Text(kind.rawValue)
                            .font(.rex(13.5, mediaKind == kind ? .bold : .medium))
                        Text("\(count)")
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.75)
                    }
                    .foregroundColor(mediaKind == kind ? RexTheme.textPrimary : RexTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(
                        Group {
                            if mediaKind == kind {
                                Capsule().fill(Color.white.opacity(0.55))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.28)))
    }
}

// MARK: - 播放资源网盘标签排序（上移 / 下移，自动保存）

struct PanOrderSheet: View {
    @ObservedObject private var store = CatSourcePanOrderStore.shared
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("资源标签排序")
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("调整详情页播放资源的网盘标签顺序，自动保存")
                            .font(.rex(12, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button {
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.white.opacity(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(Array(store.order.enumerated()), id: \.element) { index, category in
                            orderRow(index: index, category: category)
                        }
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) { store.reset() }
                        } label: {
                            Text("恢复默认顺序")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Capsule().fill(Color.white.opacity(0.28)))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                        Spacer(minLength: 12)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                }
            }
        }
    }

    private func orderRow(index: Int, category: CatSourcePanCategory) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
                .frame(width: 20, alignment: .leading)
            Text(category.rawValue)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer(minLength: 0)
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { store.moveUp(category) }
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(index == 0 ? RexTheme.textTertiary.opacity(0.4) : RexTheme.textPrimary.opacity(0.8))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.34)))
            }
            .buttonStyle(.plain)
            .disabled(index == 0)
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { store.moveDown(category) }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(index == store.order.count - 1 ? RexTheme.textTertiary.opacity(0.4) : RexTheme.textPrimary.opacity(0.8))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.34)))
            }
            .buttonStyle(.plain)
            .disabled(index == store.order.count - 1)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.42), lineWidth: 1)
        )
    }
}

// MARK: - 模块资源列表（半屏弹出，列出所有模块搜索结果）

struct ModuleResourceSheet: View {
    let hits: [RexWidgetSearchHit]
    let onPick: (RexWidgetSearchHit) -> Void

    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("全部模块资源")
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("共 \(hits.count) 条")
                            .font(.rex(12, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.white.opacity(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(hits) { hit in
                            Button {
                                onPick(hit)
                            } label: {
                                HStack(spacing: 12) {
                                    RexRemoteImage(urlString: hit.item.imageURL)
                                        .frame(width: 56, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(hit.item.displayTitle)
                                            .font(.system(size: 14.5, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Text(hit.widgetTitle)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundColor(RexTheme.textSecondary)
                                            .lineLimit(1)
                                        let meta = [hit.item.releaseDate, hit.item.rating.isEmpty ? "" : "评分 \(hit.item.rating)", hit.item.episode].filter { !$0.isEmpty }.joined(separator: " · ")
                                        if !meta.isEmpty {
                                            Text(meta)
                                                .font(.system(size: 11, weight: .regular))
                                                .foregroundColor(RexTheme.textTertiary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(RexTheme.textTertiary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(Color.white.opacity(0.34))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.white.opacity(0.45), lineWidth: 1)
                                )
                            }
                            .buttonStyle(RexPressStyle())
                        }
                        Spacer(minLength: 12)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 16)
                }
            }
        }
    }
}

// MARK: - 资源分享页（无法直接解析直链时打开源/网盘分享页）

struct ResourceLinkWebSheet: View {
    let title: String
    let url: URL

    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title.isEmpty ? "资源页面" : title)
                            .font(.rex(18, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text(url.host ?? url.absoluteString)
                            .font(.rex(11.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button {
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Text("完成")
                            .font(.rex(15, .semibold))
                            .foregroundColor(RexTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ResourceLinkWebView(url: url)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
    }
}

private struct ResourceLinkWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
