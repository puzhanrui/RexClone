import SwiftUI
import UIKit

// MARK: - Art loader (loose bundle files: "art-01.jpg", "poster-dune.jpg")

struct RexArt: View {
    let name: String
    var contentMode: ContentMode = .fill

    var body: some View {
        Group {
            if let ui = RexArtLoader.image(named: name) {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "film")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white.opacity(0.35))
                }
            }
        }
    }
}

enum RexArtLoader {
    private static var cache: [String: UIImage] = [:]

    static func image(named name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var result: UIImage?
        if let url = Bundle.main.url(forResource: base, withExtension: ext) {
            result = UIImage(contentsOfFile: url.path)
        }
        if result == nil {
            result = UIImage(named: name) ?? UIImage(named: base)
        }
        if let r = result { cache[name] = r }
        return result
    }
}

// MARK: - Dim marker icons (dino asset loader)

struct RexDinoBadge: View {
    let asset: String
    var size: CGFloat = 58

    var body: some View {
        if let ui = RexArtLoader.image(named: asset) {
            Image(uiImage: ui)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(RexTheme.accentSoft.opacity(0.6))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Floating dock

enum RexTab: Int, CaseIterable, Identifiable {
    case discover = 0
    case me
    case library
    case settings

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .discover: return "发现"
        case .me: return "我的"
        case .library: return "资源库"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .discover: return "sparkles"
        case .me: return "person.crop.circle.fill"
        case .library: return "tray.full.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RexDockBar: View {
    @Binding var tab: RexTab
    var dark: Bool
    var accessorySymbol: String
    var onAccessory: () -> Void
    var onLongPressDiscover: () -> Void = {}
    @State private var pressingDiscover = false
    @State private var suppressDiscoverTap = false

    private var selectedFill: Color {
        dark ? Color.white.opacity(0.16) : Color(hex: 0xDEDDE4)
    }

    private var capsuleFill: Color {
        dark ? Color.white.opacity(0.10) : Color.white.opacity(0.86)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RexTab.allCases) { item in
                tabButton(item)
            }

            Button(action: onAccessory) {
                Image(systemName: accessorySymbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(dark ? .white : RexTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Capsule().fill(capsuleFill))
        .overlay(Capsule().stroke(Color.white.opacity(dark ? 0.12 : 0.7), lineWidth: 1))
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func tabButton(_ item: RexTab) -> some View {
        let label = VStack(spacing: 3) {
            if item == .discover {
                dinoAvatar
            } else {
                Image(systemName: item.symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(item == tab ? (dark ? .white : RexTheme.textPrimary) : (dark ? .white.opacity(0.75) : RexTheme.textSecondary))
                    .frame(height: 26)
            }
            Text(item.title)
                .font(.system(size: 10.5, weight: item == tab ? .semibold : .medium))
                .foregroundColor(item == tab ? (dark ? .white : RexTheme.textPrimary) : (dark ? .white.opacity(0.7) : RexTheme.textSecondary))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            Capsule()
                .fill(item == tab ? selectedFill : Color.clear)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
        )
        .contentShape(Rectangle())

        if item == .discover {
            label
                .scaleEffect(pressingDiscover ? 0.92 : 1)
                .onTapGesture {
                    if suppressDiscoverTap {
                        suppressDiscoverTap = false
                        return
                    }
                    selectTab(item)
                }
                .onLongPressGesture(minimumDuration: 0.45, maximumDistance: 24, pressing: { pressing in
                    withAnimation(.easeOut(duration: 0.15)) {
                        pressingDiscover = pressing
                    }
                }, perform: {
                    suppressDiscoverTap = true
                    pressingDiscover = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        suppressDiscoverTap = false
                    }
                    onLongPressDiscover()
                })
        } else {
            Button {
                selectTab(item)
            } label: {
                label
            }
            .buttonStyle(.plain)
        }
    }

    private func selectTab(_ item: RexTab) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            tab = item
        }
    }

    private var dinoAvatar: some View {
        Group {
            if let ui = RexArtLoader.image(named: "RexDinoTabAvatar.png") {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Circle().fill(Color(hex: 0x2F6BFF))
                    RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 28)
                }
            }
        }
        .frame(width: 28, height: 28)
        .clipShape(Circle())
    }
}

// MARK: - Small shared pieces

struct RexPill: View {
    let title: String
    var color: Color = RexTheme.accent
    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

struct RexTopBar: View {
    let title: String
    var trailingText: String? = nil
    var trailingSymbol: String? = nil
    var onTrailing: (() -> Void)? = nil
    var titleSize: CGFloat = 34

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            if let trailingText = trailingText {
                Button(action: { onTrailing?() }) {
                    Text(trailingText)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(RexTheme.textPrimary)
                }
                .buttonStyle(.plain)
            } else if let trailingSymbol = trailingSymbol {
                Button(action: { onTrailing?() }) {
                    Image(systemName: trailingSymbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.7)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct RexRatingBadge: View {
    let platform: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(platform)
                .font(.system(size: 9.5, weight: .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(platform == "TMDB" ? Color(hex: 0x01B4E4) : (platform == "IMDb" ? Color(hex: 0xF5C518) : Color(hex: 0x2F7A4A)))
                )
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - Page background

struct RexPageBackground: View {
    var body: some View {
        ZStack {
            Color(hex: 0xF6EEF6)
            LinearGradient(
                colors: [Color(hex: 0xF8ECF3), Color(hex: 0xEFE7F5), Color(hex: 0xE7E8F5)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(hex: 0xFFD9E8).opacity(0.55), Color.clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [Color(hex: 0xD9D6FF).opacity(0.55), Color.clear],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Toast

struct RexToast: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.78)))
    }
}

// MARK: - Row helper

struct RexInfoRow: View {
    let symbol: String
    let title: String
    var detail: String? = nil
    var tint: Color = RexTheme.accent

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(0.14))
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(tint)
            }
            .frame(width: 32, height: 32)

            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(RexTheme.textPrimary)

            Spacer()

            if let detail = detail {
                Text(detail)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct RexToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var tint: Color = RexTheme.accent

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(RexTheme.textPrimary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(RexTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: tint))
        }
        .padding(.vertical, 9)
    }
}

struct RexDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.black.opacity(0.06))
            .frame(height: 1)
    }
}

// MARK: - Poster card

struct PosterCard: View {
    let item: MediaItem
    var width: CGFloat = 108
    var showsTitle: Bool = true
    var onDark: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [Color(hex: 0x2E2A45), Color(hex: 0x14121F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RexArt(name: item.poster, contentMode: .fill)
            }
            .frame(width: width, height: width * 1.5)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: 4)

            if showsTitle {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(onDark ? .white : RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(item.year) · \(item.genreLine)")
                    .font(.system(size: 10.5))
                    .foregroundColor(onDark ? Color.white.opacity(0.65) : RexTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}
