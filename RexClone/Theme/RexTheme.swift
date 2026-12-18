import SwiftUI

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

// MARK: - Theme tokens

enum RexTheme {
    // Surfaces
    static let bgTop = Color(hex: 0xF7F5FC)
    static let bgBottom = Color(hex: 0xEAE6F5)
    static let card = Color.white.opacity(0.72)
    static let cardSolid = Color.white.opacity(0.92)
    static let stroke = Color.white.opacity(0.55)

    // Text
    static let textPrimary = Color(hex: 0x15141B)
    static let textSecondary = Color(hex: 0x8B8798)
    static let textTertiary = Color(hex: 0xB4B0C2)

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
                Capsule().fill(filled ? AnyShapeStyle(RexTheme.accentGradient) : AnyShapeStyle(Color.white.opacity(0.6)))
            )
            .overlay(
                Capsule().stroke(Color.white.opacity(filled ? 0 : 0.5), lineWidth: 1)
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
