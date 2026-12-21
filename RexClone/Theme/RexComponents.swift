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

    private var selectedBlue: Color { Color(hex: 0x2F6BFF) }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(RexTab.allCases) { item in
                    tabButton(item)
                }
            }
            .padding(.horizontal, 5)
            .frame(height: 62)
            .background(
                RexGlassBackground(
                    dark: dark,
                    cornerRadius: 999,
                    tintOpacity: dark ? 0.11 : 0.14,
                    highlightOpacity: dark ? 0.26 : 0.84,
                    shadowOpacity: dark ? 0.42 : 0.16,
                    shadowRadius: 14,
                    shadowOffsetY: 8
                )
            )
            .overlay(Capsule().stroke(Color.white.opacity(dark ? 0.28 : 0.46), lineWidth: 1))

            Button(action: onAccessory) {
                Image(systemName: accessorySymbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(dark ? .white : RexTheme.textPrimary)
                    .frame(width: 62, height: 62)
                    .background(
                        RexGlassBackground(
                            dark: dark,
                            cornerRadius: 999,
                            tintOpacity: dark ? 0.11 : 0.14,
                            highlightOpacity: dark ? 0.26 : 0.84,
                            shadowOpacity: dark ? 0.42 : 0.16,
                            shadowRadius: 14,
                            shadowOffsetY: 8
                        )
                    )
                    .overlay(Circle().stroke(Color.white.opacity(dark ? 0.28 : 0.46), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func tabButton(_ item: RexTab) -> some View {
        let selected = item == tab
        let label = VStack(spacing: 2) {
            ZStack {
                if selected {
                    Circle()
                        .fill(selectedBlue)
                        .frame(width: 30, height: 30)
                }
                if item == .discover {
                    dinoAvatar(selected: selected)
                } else {
                    Image(systemName: item.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(dark ? .white : Color(hex: 0x15141B))
                        .frame(height: 30)
                }
            }
            .frame(height: 32)

            Text(item.title)
                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                .foregroundColor(selected ? selectedBlue : (dark ? .white.opacity(0.9) : Color(hex: 0x15141B).opacity(0.86)))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 58)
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

    private func dinoAvatar(selected: Bool) -> some View {
        Group {
            if let ui = RexArtLoader.image(named: "RexDinoTabAvatar.png") {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Circle().fill(selected ? Color.clear : selectedBlue)
                    RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 26)
                }
            }
        }
        .frame(width: 26, height: 26)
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
                        .background(Circle().fill(RexTheme.surfaceStyle(0.7)))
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
            RexTheme.pageBg
            LinearGradient(
                colors: [RexTheme.bgTop, RexTheme.bgMid, RexTheme.bgBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [RexTheme.glowPink.opacity(0.55), Color.clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [RexTheme.glowViolet.opacity(0.55), Color.clear],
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
            .fill(RexTheme.separator)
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


// MARK: - Dock bottom fade

/// 底部 Dock 后方的渐隐遮罩（方案 B）：Dock 保持 B++ 通透玻璃，
/// 只在页面底部把滚动内容淡出到页面底色，避免卡片和文字从玻璃后面透出来显得杂乱。
struct RexDockBottomFade: View {
    var dark: Bool

    private var base: Color {
        dark ? Color(hex: 0x0B0A10) : Color(hex: 0xEAE6F5)
    }

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: base, location: 0.0),
                .init(color: base, location: 0.50),
                .init(color: base.opacity(0.86), location: 0.62),
                .init(color: base.opacity(0.50), location: 0.76),
                .init(color: base.opacity(0.16), location: 0.90),
                .init(color: base.opacity(0.0), location: 1.0)
            ],
            startPoint: .bottom,
            endPoint: .top
        )
        .frame(height: 196)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }
}

// MARK: - Glass background (real backdrop blur)

/// 真毛玻璃背景：UIVisualEffectView 背景模糊 + 低浓度底色 + 顶部 1px 内高光
/// 用于底部 Dock 胶囊与长按菜单卡片；浅色 / 深色分别用 ultraThinMaterial 的亮 / 暗变体
struct RexGlassBackground: UIViewRepresentable {
    var dark: Bool
    var cornerRadius: CGFloat = 28
    var tintOpacity: Double
    var highlightOpacity: Double = 0.26
    var shadowOpacity: Double = 0
    var shadowRadius: CGFloat = 0
    var shadowOffsetY: CGFloat = 0

    func makeUIView(context: Context) -> RexGlassUIView {
        let view = RexGlassUIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: RexGlassUIView, context: Context) {
        uiView.apply(
            dark: dark,
            cornerRadius: cornerRadius,
            tintOpacity: tintOpacity,
            highlightOpacity: highlightOpacity,
            shadowOpacity: shadowOpacity,
            shadowRadius: shadowRadius,
            shadowOffsetY: shadowOffsetY
        )
    }
}

final class RexGlassUIView: UIView {
    private let container = UIView()
    private let blurView = UIVisualEffectView(effect: nil)
    private let tintView = UIView()
    private let sheenView = UIView()
    private var appliedDark: Bool?
    private var appliedRadius: CGFloat = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        layer.shadowColor = UIColor.black.cgColor

        container.isUserInteractionEnabled = false
        container.clipsToBounds = true
        container.layer.cornerCurve = .continuous
        addSubview(container)

        blurView.isUserInteractionEnabled = false
        blurView.clipsToBounds = true
        container.addSubview(blurView)

        tintView.isUserInteractionEnabled = false
        tintView.clipsToBounds = true
        tintView.layer.cornerCurve = .continuous
        container.addSubview(tintView)

        sheenView.isUserInteractionEnabled = false
        container.addSubview(sheenView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func apply(
        dark: Bool,
        cornerRadius: CGFloat,
        tintOpacity: Double,
        highlightOpacity: Double,
        shadowOpacity: Double,
        shadowRadius: CGFloat,
        shadowOffsetY: CGFloat
    ) {
        if appliedDark != dark {
            appliedDark = dark
            blurView.effect = UIBlurEffect(style: dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
        }
        if appliedRadius != cornerRadius {
            appliedRadius = cornerRadius
            container.layer.cornerRadius = cornerRadius
            blurView.layer.cornerRadius = cornerRadius
            blurView.layer.cornerCurve = .continuous
            tintView.layer.cornerRadius = cornerRadius
        }
        tintView.backgroundColor = dark
            ? UIColor(red: 18.0 / 255.0, green: 16.0 / 255.0, blue: 26.0 / 255.0, alpha: CGFloat(tintOpacity))
            : UIColor.white.withAlphaComponent(CGFloat(tintOpacity))
        sheenView.backgroundColor = UIColor.white.withAlphaComponent(CGFloat(highlightOpacity))
        sheenView.isHidden = highlightOpacity <= 0.01

        layer.shadowOpacity = Float(shadowOpacity)
        layer.shadowRadius = shadowRadius
        layer.shadowOffset = CGSize(width: 0, height: shadowOffsetY)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.frame = bounds
        blurView.frame = container.bounds
        tintView.frame = container.bounds
        sheenView.frame = CGRect(x: 0, y: 0, width: container.bounds.width, height: 1)
        if layer.shadowOpacity > 0 {
            let radius = min(appliedRadius, min(bounds.width, bounds.height) / 2)
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: max(0, radius)).cgPath
        } else {
            layer.shadowPath = nil
        }
        CATransaction.commit()
    }
}
