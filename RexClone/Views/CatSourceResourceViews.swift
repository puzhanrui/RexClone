import SwiftUI
import WebKit
import UniformTypeIdentifiers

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
                    .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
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
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.34)))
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
                                .background(Capsule().fill(RexTheme.surfaceStyle(0.3)))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 1)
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
                                Capsule().fill(RexTheme.surfaceStyle(0.55))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(RexTheme.track))
    }
}

// MARK: - 资源剧集列表（点击网盘分享后弹出，列出分享内的剧集 / 文件）

struct CatSourceEpisodeSheet: View {
    let resource: CatSourcePlayResource
    let episodes: [CatSourceResourceEpisode]
    let resolvingID: String?
    let onPick: (CatSourceResourceEpisode) -> Void
    /// 勾选要下载的集数后回调；返回 (新加入, 已在下载列表) 数量，用于面板内反馈
    let onDownload: (([CatSourceResourceEpisode]) -> (added: Int, skipped: Int))?

    @Environment(\.presentationMode) private var presentationMode
    @State private var mediaKind: MediaKind = .video
    @State private var isSelecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var toast: String?

    enum MediaKind: String, CaseIterable, Identifiable {
        case video = "视频"
        case audio = "音频"

        var id: String { rawValue }
        var symbol: String { self == .video ? "film" : "music.note" }
        var emptyText: String { self == .video ? "该分享暂无视频文件" : "该分享暂无音频文件" }
    }

    private static let sizeSuffixRegex = try? NSRegularExpression(
        pattern: "\\s*[\\[【(（]\\s*\\d+(?:\\.\\d+)?\\s*[KMGT]?B\\s*[\\]】)）]\\s*$",
        options: [.caseInsensitive]
    )

    private var videoEpisodes: [CatSourceResourceEpisode] { episodes.filter { !$0.isAudio } }
    private var audioEpisodes: [CatSourceResourceEpisode] { episodes.filter { $0.isAudio } }
    private var visibleEpisodes: [CatSourceResourceEpisode] {
        mediaKind == .video ? videoEpisodes : audioEpisodes
    }

    private var selectedEpisodes: [CatSourceResourceEpisode] {
        visibleEpisodes.filter { selectedIDs.contains($0.id) }
    }

    private var allSelected: Bool {
        !visibleEpisodes.isEmpty && visibleEpisodes.allSatisfy { selectedIDs.contains($0.id) }
    }

    private var canDownload: Bool {
        onDownload != nil && !visibleEpisodes.isEmpty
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
                    .padding(.top, 16)
                    .padding(.bottom, 10)

                if isSelecting && canDownload {
                    selectionHint
                        .padding(.horizontal, 18)
                        .padding(.bottom, 8)
                        .transition(.opacity)
                }

                if visibleEpisodes.isEmpty {
                    emptyView
                } else {
                    episodeList
                }

                if !videoEpisodes.isEmpty && !audioEpisodes.isEmpty {
                    mediaSwitcher
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, isSelecting ? 10 : 16)
                }

                if isSelecting && canDownload {
                    downloadBar
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                        .transition(.opacity)
                }
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 92)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isSelecting)
        .onAppear {
            if videoEpisodes.isEmpty && !audioEpisodes.isEmpty {
                mediaKind = .audio
            }
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(resource.title)
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                Text(subtitleText)
                    .font(.rex(12, .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            headerActions
        }
    }

    @ViewBuilder
    private var headerActions: some View {
        if canDownload && isSelecting {
            selectAllButton
            cancelSelectButton
        } else if canDownload {
            downloadEntryButton
            closeButton
        } else {
            closeButton
        }
    }

    private var downloadEntryButton: some View {
        Button {
            enterSelection()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text("下载")
                    .font(.rex(12.5, .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(RexTheme.accent))
        }
        .buttonStyle(.plain)
        .disabled(resolvingID != nil)
        .accessibilityLabel("选择下载剧集")
    }

    private var selectAllButton: some View {
        Button {
            toggleSelectAll()
        } label: {
            Text(allSelected ? "取消全选" : "全选")
                .font(.rex(12, .semibold))
                .foregroundColor(RexTheme.accent)
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(Capsule().fill(RexTheme.accent.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private var cancelSelectButton: some View {
        Button {
            exitSelection()
        } label: {
            Text("取消")
                .font(.rex(12.5, .semibold))
                .foregroundColor(RexTheme.textSecondary)
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(Capsule().fill(RexTheme.surfaceStyle(0.5)))
        }
        .buttonStyle(.plain)
    }

    private var closeButton: some View {
        Button {
            presentationMode.wrappedValue.dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(RexTheme.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 列表

    private var episodeList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                ForEach(visibleEpisodes) { ep in
                    Button {
                        handleTap(ep)
                    } label: {
                        episodeRow(ep)
                    }
                    .buttonStyle(RexPressStyle())
                    .disabled(resolvingID != nil)
                }
                Spacer(minLength: 10)
            }
            .padding(.horizontal, 18)
            .padding(.top, 2)
        }
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: mediaKind.symbol)
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text(mediaKind.emptyText)
                .font(.rex(14, .medium))
                .foregroundColor(RexTheme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var selectionHint: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.accent)
            Text(selectedIDs.isEmpty ? "点击剧集勾选要下载的内容" : "已选 \(selectedEpisodes.count) / \(visibleEpisodes.count) 集")
                .font(.rex(12, .medium))
                .foregroundColor(selectedIDs.isEmpty ? RexTheme.textSecondary : RexTheme.accent)
            Spacer(minLength: 0)
            if !selectedIDs.isEmpty {
                Button {
                    selectedIDs.removeAll()
                } label: {
                    Text("清空")
                        .font(.rex(11.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.surfaceStyle(0.36)))
    }

    private func handleTap(_ ep: CatSourceResourceEpisode) {
        if isSelecting && onDownload != nil {
            toggleSelection(ep)
        } else {
            onPick(ep)
        }
    }

    private func episodeRow(_ ep: CatSourceResourceEpisode) -> some View {
        let checked = isSelecting && selectedIDs.contains(ep.id)
        return HStack(spacing: 11) {
            if isSelecting && onDownload != nil {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(checked ? RexTheme.accent : RexTheme.textTertiary.opacity(0.8))
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(primaryTitle(ep))
                    .font(.rex(14.5, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                secondaryLine(ep)
            }
            Spacer(minLength: 0)
            if resolvingID == ep.id {
                ProgressView().scaleEffect(0.75)
            } else if !isSelecting {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(RexTheme.accent.opacity(0.85))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(checked ? RexTheme.accent.opacity(0.10) : RexTheme.surface(0.42))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(checked ? RexTheme.accent.opacity(0.6) : RexTheme.hairline(0.5), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func secondaryLine(_ ep: CatSourceResourceEpisode) -> some View {
        let title = primaryTitle(ep)
        let label = ep.episodeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(spacing: 6) {
            if !label.isEmpty && label != title {
                Text(label)
                    .font(.rex(10.5, .semibold))
                    .foregroundColor(RexTheme.accent)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Capsule().fill(RexTheme.accent.opacity(0.12)))
            }
            if !ep.sizeText.isEmpty {
                Text(ep.sizeText)
                    .font(.rex(11.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
        }
    }

    private func primaryTitle(_ ep: CatSourceResourceEpisode) -> String {
        var text = ep.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            text = ep.rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !ep.sizeText.isEmpty {
            let tokens = [
                "[\(ep.sizeText)]", "【\(ep.sizeText)】",
                "(\(ep.sizeText))", "（\(ep.sizeText)）"
            ]
            for token in tokens {
                text = text.replacingOccurrences(of: token, with: "")
            }
        }
        if let regex = CatSourceEpisodeSheet.sizeSuffixRegex {
            let range = NSRange(location: 0, length: (text as NSString).length)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return ep.episodeLabel.isEmpty ? "未命名" : ep.episodeLabel
        }
        return text
    }

    // MARK: - 下载

    private var downloadBar: some View {
        let count = selectedEpisodes.count
        return Button {
            submitDownload()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text(count == 0 ? "请选择要下载的剧集" : "下载已选 \(count) 集")
                    .font(.rex(15, .bold))
            }
            .foregroundColor(count == 0 ? RexTheme.textTertiary : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Capsule().fill(count == 0 ? RexTheme.surface(0.5) : RexTheme.accent)
            )
            .shadow(color: count == 0 ? Color.clear : RexTheme.accent.opacity(0.26), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(RexPressStyle())
        .disabled(count == 0 || resolvingID != nil)
    }

    private func enterSelection() {
        guard canDownload else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedIDs.removeAll()
            isSelecting = true
        }
    }

    private func exitSelection() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
    }

    private func toggleSelection(_ ep: CatSourceResourceEpisode) {
        withAnimation(.easeInOut(duration: 0.14)) {
            if selectedIDs.contains(ep.id) {
                selectedIDs.remove(ep.id)
            } else {
                selectedIDs.insert(ep.id)
            }
        }
    }

    private func toggleSelectAll() {
        withAnimation(.easeInOut(duration: 0.14)) {
            if allSelected {
                selectedIDs.removeAll()
            } else {
                selectedIDs = Set(visibleEpisodes.map { $0.id })
            }
        }
    }

    private func submitDownload() {
        guard let onDownload = onDownload else { return }
        let chosen = selectedEpisodes
        guard !chosen.isEmpty else { return }
        let result = onDownload(chosen)
        withAnimation(.easeInOut(duration: 0.2)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
        if result.added > 0 && result.skipped > 0 {
            showToast("已加入下载 \(result.added) 集，\(result.skipped) 集已在列表中")
        } else if result.added > 0 {
            showToast("已加入下载 \(result.added) 集")
        } else if result.skipped > 0 {
            showToast("所选剧集已在下载列表中")
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeIn(duration: 0.2)) {
                if toast == text { toast = nil }
            }
        }
    }

    private var mediaSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(MediaKind.allCases) { kind in
                let count = kind == .video ? videoEpisodes.count : audioEpisodes.count
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        mediaKind = kind
                        selectedIDs.removeAll()
                    }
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
                                Capsule().fill(RexTheme.surfaceStyle(0.55))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(RexTheme.track))
    }
}

// MARK: - 播放资源网盘标签排序（上移 / 下移，自动保存）

struct PanOrderSheet: View {
    @ObservedObject private var store = CatSourcePanOrderStore.shared
    @Environment(\.presentationMode) private var presentationMode
    @State private var dragging: CatSourcePanCategory?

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
                        Text("拖动标签调整顺序，自动保存")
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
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
                                .background(Capsule().fill(RexTheme.track))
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
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
                .frame(width: 20)
            Text(category.rawValue)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer(minLength: 0)
            Text("\(index + 1)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(RexTheme.hairline(0.42), lineWidth: 1)
        )
        .opacity(dragging == category ? 0.45 : 1)
        .onDrag {
            dragging = category
            return NSItemProvider(object: category.rawValue as NSString)
        }
        .onDrop(of: [UTType.text], delegate: PanOrderDropDelegate(item: category, store: store, dragging: $dragging))
    }
}

private struct PanOrderDropDelegate: DropDelegate {
    let item: CatSourcePanCategory
    let store: CatSourcePanOrderStore
    @Binding var dragging: CatSourcePanCategory?

    func dropEntered(info: DropInfo) {
        guard let from = dragging, from != item,
              let fromIndex = store.order.firstIndex(of: from),
              let toIndex = store.order.firstIndex(of: item) else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            store.move(from: fromIndex, to: toIndex)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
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
                                        .fill(RexTheme.surfaceStyle(0.34))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(RexTheme.hairline(0.45), lineWidth: 1)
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

// MARK: - 新版播放资源：网盘合并列表（猫源网盘 + 模块结果）

struct PlayResourcePanGroup: Identifiable {
    let pan: CatSourcePanCategory
    let items: [PlayResourceItem]
    var id: String { pan.rawValue }
}

struct PlayResourceListSheet: View {
    let items: [PlayResourceItem]
    let resolvingID: String?
    let onPickCat: (CatSourcePlayResource) -> Void
    let onPickModule: (RexWidgetSearchHit) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var sourceFilter: PlayPanSourceFilter
    @State private var mediaKind: MediaKind = .video
    /// 默认全部网盘分组收起，先看到各网盘标题与条数，点折叠按钮再展开，不用从 600 多条里翻
    @State private var expandedPans: Set<String> = []
    @ObservedObject private var panOrderStore = CatSourcePanOrderStore.shared

    init(
        items: [PlayResourceItem],
        initialSourceFilter: PlayPanSourceFilter = .all,
        resolvingID: String?,
        onPickCat: @escaping (CatSourcePlayResource) -> Void,
        onPickModule: @escaping (RexWidgetSearchHit) -> Void
    ) {
        self.items = items
        self.resolvingID = resolvingID
        self.onPickCat = onPickCat
        self.onPickModule = onPickModule
        _sourceFilter = State(initialValue: initialSourceFilter)
    }

    enum MediaKind: String, CaseIterable, Identifiable {
        case video = "视频"
        case audio = "音频"
        var id: String { rawValue }
    }

    private var sourceCounts: (all: Int, cat: Int, module: Int) {
        let cat = items.filter { $0.kind == .catSource }.count
        return (items.count, cat, items.count - cat)
    }

    private var sourceFiltered: [PlayResourceItem] {
        switch sourceFilter {
        case .all: return items
        case .catSource: return items.filter { $0.kind == .catSource }
        case .module: return items.filter { $0.kind == .module }
        }
    }

    private var mediaFiltered: [PlayResourceItem] {
        sourceFiltered.filter { mediaKind == .video ? !$0.isAudio : $0.isAudio }
    }

    private var videoCount: Int { sourceFiltered.filter { !$0.isAudio }.count }
    private var audioCount: Int { sourceFiltered.filter { $0.isAudio }.count }

    private var grouped: [PlayResourcePanGroup] {
        panOrderStore.order.compactMap { pan in
            let list = mediaFiltered.filter { $0.panCategory == pan }
            return list.isEmpty ? nil : PlayResourcePanGroup(pan: pan, items: list)
        }
    }

    private var sourceBadgeCount: Int {
        Set(items.map { $0.sourceBadge }).count
    }

    private var subtitleText: String {
        "共 \(items.count) 条 · \(sourceBadgeCount) 个来源"
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                filterBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                if grouped.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: mediaKind == .video ? "film" : "music.note")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text(mediaKind == .video ? "该筛选下暂无视频资源" : "该筛选下暂无音频资源")
                            .font(.rex(14, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                            ForEach(grouped) { entry in
                                let isExpanded = expandedPans.contains(entry.pan.rawValue)
                                HStack(spacing: 6) {
                                    Image(systemName: "externaldrive.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(RexTheme.textSecondary)
                                    Text(entry.pan.rawValue)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Text("\(entry.items.count)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(RexTheme.textTertiary)
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            if isExpanded {
                                                expandedPans.remove(entry.pan.rawValue)
                                            } else {
                                                expandedPans.insert(entry.pan.rawValue)
                                            }
                                        }
                                    } label: {
                                        Image(systemName: isExpanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(RexTheme.textPrimary.opacity(0.82))
                                            .frame(width: 30, height: 30)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(isExpanded ? "收起\(entry.pan.rawValue)" : "展开\(entry.pan.rawValue)")
                                    Spacer(minLength: 0)
                                }
                                .padding(.top, 2)
                                .padding(.leading, 4)
                                if isExpanded {
                                    ForEach(entry.items) { res in
                                        Button {
                                            pick(res)
                                        } label: {
                                            resourceRow(res)
                                        }
                                        .buttonStyle(RexPressStyle())
                                        .disabled(resolvingID != nil)
                                    }
                                }
                            }
                            Spacer(minLength: 12)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                    }
                }
            }
        }
        .onAppear {
            if videoCount == 0 && audioCount > 0 { mediaKind = .audio }
        }
    }

    private func pick(_ item: PlayResourceItem) {
        switch item.kind {
        case .catSource:
            if let cat = item.catResource { onPickCat(cat) }
        case .module:
            if let hit = item.moduleHit { onPickModule(hit) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("网盘资源")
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
                    .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
            }
            .buttonStyle(.plain)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    sourceChip(.all, count: sourceCounts.all)
                    sourceChip(.catSource, count: sourceCounts.cat)
                    sourceChip(.module, count: sourceCounts.module)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(MediaKind.allCases) { kind in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { mediaKind = kind }
                    } label: {
                        Text(kind.rawValue)
                            .font(.system(size: 11.5, weight: mediaKind == kind ? .bold : .medium))
                            .foregroundColor(mediaKind == kind ? RexTheme.textPrimary : RexTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(
                                Group {
                                    if mediaKind == kind {
                                        Capsule().fill(RexTheme.surfaceStyle(0.62))
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(RexTheme.track))
        }
    }

    private func sourceChip(_ filter: PlayPanSourceFilter, count: Int) -> some View {
        let active = sourceFilter == filter
        let color: Color = filter == .catSource ? Color(hex: 0x7A5CF0) : (filter == .module ? Color(hex: 0x4E9BF0) : RexTheme.textPrimary)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { sourceFilter = filter }
        } label: {
            HStack(spacing: 3) {
                Text(filter.rawValue)
                Text("\(count)")
                    .opacity(0.7)
            }
            .font(.system(size: 11.5, weight: active ? .bold : .medium))
            .foregroundColor(active ? color : RexTheme.textSecondary)
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(Capsule().fill(active ? RexTheme.surface(0.6) : RexTheme.surface(0.22)))
        }
        .buttonStyle(.plain)
    }

    private func resourceRow(_ res: PlayResourceItem) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((res.kind == .module ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0)).opacity(0.14))
                Image(systemName: res.isAudio ? "music.note" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(res.kind == .module ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0))
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 4) {
                Text(res.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !res.metaLine.isEmpty {
                    Text(res.metaLine)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let rid = resolvingID, rid == res.catResource?.id || rid == res.moduleHit?.id || rid.hasPrefix((res.catResource?.id ?? "") + "|") {
                ProgressView().scaleEffect(0.7)
            } else {
                Text(res.sourceBadge)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(res.kind == .module ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(
                        Capsule().fill((res.kind == .module ? Color(hex: 0x4E9BF0) : Color(hex: 0x7A5CF0)).opacity(0.12))
                    )
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(RexTheme.textTertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(RexTheme.hairline(0.45), lineWidth: 1)
        )
    }
}

// MARK: - 新版播放资源：采集线路行 / 全部采集线路

struct CollectLineRow: View {
    let hit: CatSourceHit

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0x7A5CF0).opacity(0.14))
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(hex: 0x7A5CF0))
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(hit.playFrom.isEmpty ? hit.sourceName : hit.playFrom)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text("猫源 · \(hit.sourceName)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(hex: 0x7A5CF0))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(Capsule().fill(Color(hex: 0x7A5CF0).opacity(0.12)))
                }
                Text(metaText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("在线播放")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary.opacity(0.72))
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.vertical, 8)
    }

    private var metaText: String {
        var parts: [String] = []
        if !hit.remarks.isEmpty { parts.append(hit.remarks) }
        if hit.episodeCount > 0 {
            parts.append(hit.remarks.isEmpty ? "共 \(hit.episodeCount) 集" : "\(hit.episodeCount) 个播放地址")
        }
        if !hit.title.isEmpty { parts.append(hit.title) }
        parts.append("在线播放")
        return parts.joined(separator: " · ")
    }
}

struct CatSourceCollectSheet: View {
    let hits: [CatSourceHit]
    let onPick: (CatSourceHit) -> Void

    @Environment(\.presentationMode) private var presentationMode

    private var sourceCount: Int { Set(hits.map { $0.sourceName }).count }

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("采集线路")
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("共 \(hits.count) 条 · \(sourceCount) 个猫源")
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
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
                                CollectLineRow(hit: hit)
                                    .padding(.horizontal, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(RexTheme.surfaceStyle(0.34))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(RexTheme.hairline(0.45), lineWidth: 1)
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

// MARK: - 新版播放资源：直播频道行 / 直播站点频道列表 / 全部直播频道

struct LiveChannelRow: View {
    let channel: CatSourceLiveChannel
    var showsThumbnail: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            if showsThumbnail {
                RexRemoteImage(urlString: channel.pic)
                    .frame(width: 58, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(hex: 0xE8687A).opacity(0.14))
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE8687A))
                }
                .frame(width: 36, height: 36)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(channel.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .lineLimit(1)
                    Text("猫源 · \(channel.site.sourceName)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE8687A))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(Capsule().fill(Color(hex: 0xE8687A).opacity(0.12)))
                }
                Text(channel.subtitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("直播中")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xE8687A))
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(Capsule().fill(Color(hex: 0xE8687A).opacity(0.12)))
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.vertical, 7)
    }
}

struct CatSourceLiveChannelsSheet: View {
    let channels: [CatSourceLiveChannel]
    let onPick: (CatSourceLiveChannel) -> Void

    @Environment(\.presentationMode) private var presentationMode

    private var sourceCount: Int { Set(channels.map { $0.site.sourceName }).count }

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("直播频道")
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        Text("共 \(channels.count) 个 · \(sourceCount) 个猫源")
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(channels) { channel in
                            Button {
                                onPick(channel)
                            } label: {
                                LiveChannelRow(channel: channel, showsThumbnail: true)
                                    .padding(.horizontal, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(RexTheme.surfaceStyle(0.34))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(RexTheme.hairline(0.45), lineWidth: 1)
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

struct CatSourceLiveSiteSheet: View {
    let site: CatSourceLiveSite
    let onPick: (CatSourceLiveChannel) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var channels: [CatSourceLiveChannel] = []
    @State private var loading = true
    @State private var failedText: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(site.siteName)
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(site.category) · 猫源 · \(site.sourceName)" + (channels.isEmpty ? "" : " · 共 \(channels.count) 个频道"))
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                if loading {
                    VStack(spacing: 10) {
                        Spacer()
                        ProgressView()
                        Text("正在加载直播频道…")
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else if channels.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundColor(RexTheme.textTertiary)
                        Text(failedText ?? "该直播站点暂无频道")
                            .font(.rex(13.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                            ForEach(channels) { channel in
                                Button {
                                    onPick(channel)
                                } label: {
                                    LiveChannelRow(channel: channel, showsThumbnail: true)
                                        .padding(.horizontal, 12)
                                        .background(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .fill(RexTheme.surfaceStyle(0.34))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(RexTheme.hairline(0.45), lineWidth: 1)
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
        .task { await load() }
    }

    private func load() async {
        let resources: [RexResource] = await MainActor.run {
            RexResourceStore.shared.resources.filter { $0.kind == .catSource }
        }
        let list = await CatSourceLiveService.shared.hotChannels(site: site, catResources: resources)
        await MainActor.run {
            channels = list
            loading = false
            if list.isEmpty { failedText = "该直播站点暂无频道，可能需要在猫源配置里先配置直播源" }
        }
    }
}

// MARK: - 播放资源：筛选与排序面板（来源筛选 + 网盘类型顺序）

struct PlayFilterSheet: View {
    @Binding var sourceFilter: PlayPanSourceFilter
    let totalCount: Int
    let catCount: Int
    let moduleCount: Int
    let panCounts: [CatSourcePanCategory: Int]

    @ObservedObject private var store = CatSourcePanOrderStore.shared
    @Environment(\.presentationMode) private var presentationMode
    @State private var dragging: CatSourcePanCategory?

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("筛选与排序")
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("来源筛选立即生效，网盘顺序拖动调整")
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("来源")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(RexTheme.textSecondary)
                            .padding(.leading, 4)
                            .padding(.bottom, 9)
                        HStack(spacing: 8) {
                            sourceChip(.all, text: "全部来源", count: totalCount)
                            sourceChip(.catSource, text: "猫源", count: catCount)
                            sourceChip(.module, text: "模块", count: moduleCount)
                            Spacer(minLength: 0)
                        }

                        HStack(spacing: 6) {
                            Text("网盘类型顺序")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                            Text("按住拖动，排在前面的先显示")
                                .font(.system(size: 10.5, weight: .regular))
                                .foregroundColor(RexTheme.textTertiary)
                        }
                        .padding(.leading, 4)
                        .padding(.top, 20)
                        .padding(.bottom, 9)

                        VStack(spacing: 8) {
                            ForEach(store.order) { category in
                                orderRow(category)
                            }
                        }

                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) { store.reset() }
                        } label: {
                            Text("恢复默认顺序")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(RexTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Capsule().fill(RexTheme.track))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 10)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }

                Button {
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    Text("完成")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: 0x8266F4), Color(hex: 0x6244E6)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
    }

    private func sourceChip(_ filter: PlayPanSourceFilter, text: String, count: Int) -> some View {
        let active = sourceFilter == filter
        let disabled = filter == .module && count == 0
        let color: Color = filter == .catSource ? Color(hex: 0xB9A8FF) : (filter == .module ? Color(hex: 0x8FC2FF) : RexTheme.textPrimary)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { sourceFilter = filter }
        } label: {
            HStack(spacing: 4) {
                Text(text)
                Text("\(count)")
                    .opacity(0.68)
            }
            .font(.system(size: 12.5, weight: active ? .bold : .medium))
            .foregroundColor(disabled ? RexTheme.textTertiary : (active ? color : RexTheme.textSecondary))
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(
                Capsule().fill(active ? RexTheme.surface(0.6) : RexTheme.surface(0.22))
            )
            .overlay(
                Capsule()
                    .stroke(filter == .module ? Color(hex: 0x4E9BF0).opacity(active ? 0.5 : 0) : Color(hex: 0x7A5CF0).opacity(active ? 0.5 : 0), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled && !active)
    }

    private func orderRow(_ category: CatSourcePanCategory) -> some View {
        HStack(spacing: 10) {
            RexPanBadge(category: category, size: 24)
            Text(category.rawValue)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer(minLength: 0)
            if let n = panCounts[category], n > 0 {
                Text("\(n) 条")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
            }
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
                .frame(width: 22)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(RexTheme.surfaceStyle(0.34))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(RexTheme.hairline(0.42), lineWidth: 1)
        )
        .opacity(dragging == category ? 0.45 : 1)
        .onDrag {
            dragging = category
            return NSItemProvider(object: category.rawValue as NSString)
        }
        .onDrop(of: [UTType.text], delegate: PanOrderDropDelegate(item: category, store: store, dragging: $dragging))
    }
}

// MARK: - 播放资源：来源页（单个猫源 / 模块的全部网盘资源，可按网盘类型再筛）

struct PlaySourceListSheet: View {
    let title: String
    let items: [PlayResourceItem]
    let resolvingID: String?
    let onPickCat: (CatSourcePlayResource) -> Void
    let onPickModule: (RexWidgetSearchHit) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject private var panOrderStore = CatSourcePanOrderStore.shared
    @State private var panFilter: CatSourcePanCategory? = nil

    private var availablePans: [CatSourcePanCategory] {
        panOrderStore.order.filter { p in items.contains { $0.panCategory == p } }
    }

    private var filtered: [PlayResourceItem] {
        let base = panFilter == nil ? items : items.filter { $0.panCategory == panFilter }
        let order = panOrderStore.order
        return base.enumerated().sorted { a, b in
            let ia = order.firstIndex(of: a.element.panCategory) ?? order.count
            let ib = order.firstIndex(of: b.element.panCategory) ?? order.count
            if ia != ib { return ia < ib }
            return a.offset < b.offset
        }.map { $0.element }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.rex(19, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                            .lineLimit(1)
                        Text("共 \(items.count) 条网盘资源")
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
                            .background(Circle().fill(RexTheme.surfaceStyle(0.42)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        panChip(title: "全部", count: items.count, icon: nil, active: panFilter == nil) {
                            panFilter = nil
                        }
                        ForEach(availablePans) { pan in
                            let n = items.filter { $0.panCategory == pan }.count
                            panChip(title: pan.rawValue, count: n, icon: pan, active: panFilter == pan) {
                                panFilter = pan
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        let list = filtered
                        ForEach(Array(list.enumerated()), id: \.element.id) { idx, res in
                            Button {
                                pick(res)
                            } label: {
                                row(res)
                            }
                            .buttonStyle(.plain)
                            .disabled(resolvingID != nil)
                            if idx < list.count - 1 {
                                Rectangle()
                                    .fill(RexTheme.surfaceStyle(0.28))
                                    .frame(height: 1)
                                    .padding(.leading, 13)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(RexTheme.surfaceStyle(0.34))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(RexTheme.hairline(0.45), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
        }
    }

    private func panChip(title: String, count: Int, icon: CatSourcePanCategory?, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { action() }
        } label: {
            HStack(spacing: 5) {
                if let icon {
                    RexPanBadge(category: icon, size: 16)
                }
                Text(title)
                    .font(.system(size: 12, weight: active ? .bold : .medium))
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .opacity(0.66)
            }
            .foregroundColor(active ? RexTheme.textPrimary : RexTheme.textSecondary)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(
                Capsule().fill(active ? RexTheme.surface(0.58) : RexTheme.surface(0.22))
            )
        }
        .buttonStyle(.plain)
    }

    private func row(_ res: PlayResourceItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RexPanBadge(category: res.panCategory, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(res.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                let meta = rexPlayMetaText(res)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let rid = resolvingID, rid == res.catResource?.id || rid == res.moduleHit?.id || rid.hasPrefix((res.catResource?.id ?? "") + "|") {
                ProgressView().scaleEffect(0.7)
            } else if let size = res.catResource?.sizeText, !size.isEmpty {
                Text(size)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(RexTheme.textTertiary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private func pick(_ item: PlayResourceItem) {
        switch item.kind {
        case .catSource:
            if let cat = item.catResource { onPickCat(cat) }
        case .module:
            if let hit = item.moduleHit { onPickModule(hit) }
        }
    }
}

/// 资源行副标题：清晰度 + 标签（网盘类型由色块表达，不重复写网盘名）
private func rexPlayMetaText(_ res: PlayResourceItem) -> String {
    var parts: [String] = []
    let quality = res.badgeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    if !quality.isEmpty, quality != "其他" {
        parts.append(quality)
    }
    for tag in res.tags where !parts.contains(tag) {
        parts.append(tag)
    }
    return parts.prefix(3).joined(separator: " · ")
}
