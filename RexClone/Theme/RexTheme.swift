import SwiftUI
import UIKit

// MARK: - Color helpers

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// MARK: - Appearance

/// 全局外观模式：浅色 / 深色 / 跟随系统，存于 UserDefaults，RootView 统一应用。
enum RexAppearance: Int, CaseIterable, Identifiable {
    case light = 0
    case dark = 1
    case system = 2

    static let storageKey = "rex.appearance.theme.v1"

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .light: return "浅色"
        case .dark: return "深色"
        case .system: return "跟随系统"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

// MARK: - Theme tokens

enum RexTheme {
    // MARK: Adaptive helpers

    /// 随界面深浅色自动切换的颜色
    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1
            )
        })
    }

    private static func whiteAlpha(light: Double, dark: Double) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(white: 1, alpha: CGFloat(traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    /// 卡片/胶囊等浅色半透明表面：浅色下是半透明白，深色下自动转成深色半透明表面
    static func surface(_ lightAlpha: Double) -> Color {
        let darkAlpha = min(0.24, 0.035 + lightAlpha * 0.13)
        return whiteAlpha(light: lightAlpha, dark: darkAlpha)
    }

    /// 白色描边：浅色下为白边，深色下压暗成低对比细边
    static func hairline(_ lightAlpha: Double) -> Color {
        whiteAlpha(light: lightAlpha, dark: min(0.3, lightAlpha * 0.22))
    }

    // Surfaces
    static let bgTop = adaptive(light: 0xF7F5FC, dark: 0x15141D)
    static let bgMid = adaptive(light: 0xEFE7F5, dark: 0x100F17)
    static let bgBottom = adaptive(light: 0xEAE6F5, dark: 0x0B0A10)
    static let pageBg = adaptive(light: 0xF6EEF6, dark: 0x0E0D14)
    static let glowPink = adaptive(light: 0xFFD9E8, dark: 0x3E2040)
    static let glowViolet = adaptive(light: 0xD9D6FF, dark: 0x28234E)
    static let card = whiteAlpha(light: 0.72, dark: 0.09)
    static let cardSolid = whiteAlpha(light: 0.92, dark: 0.13)
    static let stroke = whiteAlpha(light: 0.55, dark: 0.14)
    /// 输入框 / 分段控件底色
    static let field = adaptive(light: 0xF1F0F5, dark: 0x23212E)
    /// 分割线
    static let separator = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0, alpha: 0.06)
    })
    /// 进度条 / 分段轨道
    static let track = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(white: 0, alpha: 0.08)
    })

    // Text
    static let textPrimary = adaptive(light: 0x15141B, dark: 0xF5F3FA)
    static let textSecondary = adaptive(light: 0x8B8798, dark: 0xA6A1B6)
    static let textTertiary = adaptive(light: 0xB4B0C2, dark: 0x716C82)

    // Accents
    static let accent = Color(hex: 0x7A5CF0)
    static let accentDeep = Color(hex: 0x5B3FE0)
    static let accentSoft = Color(hex: 0xC9BEFF)
    static let orange = Color(hex: 0xFF9A5A)
    static let pink = Color(hex: 0xFF5CA8)
    static let mint = Color(hex: 0x49D3B4)

    // Gradients
    static var background: LinearGradient {
        LinearGradient(
            colors: [bgTop, bgBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, pink],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var heatGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0xFFB36B), Color(hex: 0xFF5CA8), Color(hex: 0x8B5CF6)],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    static var heroScrim: LinearGradient {
        LinearGradient(
            colors: [
                Color.black.opacity(0.0),
                Color.black.opacity(0.25),
                Color.black.opacity(0.72),
                Color.black.opacity(0.92)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // Radii
    static let rSmall: CGFloat = 10
    static let rMedium: CGFloat = 16
    static let rLarge: CGFloat = 22
    static let rHuge: CGFloat = 28

    // Layout
    static let pagePadding: CGFloat = 18
    static let dockHeight: CGFloat = 64
}

// MARK: - Typography

extension Font {
    static func rex(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func rexRounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - Reusable card surface

struct RexCard<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = RexTheme.rLarge
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(RexTheme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(RexTheme.stroke, lineWidth: 1)
            )
    }
}

// MARK: - Section header

struct RexSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var onTrailingTap: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.rex(20, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.rex(12, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }
            Spacer()
            if let trailing = trailing {
                Button(action: { onTrailingTap?() }) {
                    HStack(spacing: 2) {
                        Text(trailing)
                            .font(.rex(13, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Tag chip

struct RexChip: View {
    let text: String
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.rex(12, .medium))
            .foregroundColor(filled ? .white : RexTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(filled ? AnyShapeStyle(RexTheme.accentGradient) : AnyShapeStyle(RexTheme.surface(0.6)))
            )
            .overlay(
                Capsule().stroke(RexTheme.hairline(filled ? 0 : 0.5), lineWidth: 1)
            )
    }
}

// MARK: - Press scale button style

struct RexPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
