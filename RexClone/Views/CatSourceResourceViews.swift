import SwiftUI
import WebKit

// MARK: - 播放资源分组列表（半屏弹出，对应猫源详情里的「Drivemby (5) / 115 网盘」资源列表）

struct CatSourceResourceSheet: View {
    let group: CatSourceResourceGroup
    let resolvingID: String?
    let onPick: (CatSourcePlayResource) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var mediaKind: MediaKind = .video

    enum MediaKind: String, CaseIterable, Identifiable {
        case video = "视频"
        case audio = "音频"

        var id: String { rawValue }
    }

    private var items: [CatSourcePlayResource] {
        mediaKind == .video ? group.videoResources : group.audioResources
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                if items.isEmpty {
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
                        VStack(spacing: 12) {
                            ForEach(items) { res in
                                Button {
                                    onPick(res)
                                } label: {
                                    resourceCard(res)
                                }
                                .buttonStyle(RexPressStyle())
                                .disabled(resolvingID != nil)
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
            if group.videoResources.isEmpty && !group.audioResources.isEmpty {
                mediaKind = .audio
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(group.displayTitle)
                    .font(.rex(19, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(group.sourceName) · \(group.quality.rawValue) · 共 \(group.resources.count) 条")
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
                    .background(Circle().fill(Color.white.opacity(0.72)))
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
                        .background(Capsule().fill(Color.black.opacity(0.06)))
                }
                Spacer(minLength: 0)
                if resolvingID == res.id {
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
                                .background(Capsule().fill(Color.black.opacity(0.05)))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.66))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.72), lineWidth: 1)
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
                let count = kind == .video ? group.videoResources.count : group.audioResources.count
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
                                Capsule().fill(Color.white.opacity(0.95))
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.5)))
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
