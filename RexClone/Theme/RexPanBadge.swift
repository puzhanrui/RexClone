import SwiftUI

extension CatSourcePanCategory {
    /// 网盘色块上的单字 / 缩写
    var badgeText: String {
        switch self {
        case .pan115: return "115"
        case .quark: return "夸"
        case .uc: return "UC"
        case .baidu: return "百"
        case .ali: return "阿"
        case .xunlei: return "迅"
        case .yidong: return "移"
        case .tianyi: return "天"
        case .guangya: return "鸭"
        case .pan123: return "123"
        case .other: return "盘"
        }
    }

    /// 网盘色块主色
    var badgeColor: Color {
        switch self {
        case .pan115: return Color(hex: 0x7A5CF0)
        case .quark: return Color(hex: 0x3B7BFF)
        case .uc: return Color(hex: 0xF07A3C)
        case .baidu: return Color(hex: 0x2D5BFF)
        case .ali: return Color(hex: 0xFF7A45)
        case .xunlei: return Color(hex: 0x2E8BFF)
        case .yidong: return Color(hex: 0x2E9E78)
        case .tianyi: return Color(hex: 0xE05C5C)
        case .guangya: return Color(hex: 0xD9A02A)
        case .pan123: return Color(hex: 0x4A90E2)
        case .other: return Color(hex: 0x8B87A0)
        }
    }
}

/// 网盘类型色块：详情页资源行、来源卡片、来源页、筛选页共用
struct RexPanBadge: View {
    let category: CatSourcePanCategory
    var size: CGFloat = 26

    var body: some View {
        let text = category.badgeText
        let fontSize: CGFloat = text.count >= 2 ? size * 0.36 : size * 0.46
        Text(text)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [category.badgeColor.opacity(0.92), category.badgeColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
    }
}
