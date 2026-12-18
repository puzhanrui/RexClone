import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var resourceStore = RexResourceStore.shared

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if resourceStore.resources.isEmpty {
                        emptyCard
                    } else {
                        VStack(spacing: 12) {
                            ForEach(resourceStore.resources) { resource in
                                resourceRow(resource)
                            }
                        }
                    }

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("资源库")
                .font(.rex(34, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text("还没有资源库")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("点击右下角按钮添加资源库")
                .font(.rex(12.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.66)))
    }

    private func resourceRow(_ resource: RexResource) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: resource.kind.tintHex).opacity(0.14))
                Image(systemName: resource.kind.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: resource.kind.tintHex))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(resource.name)
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                    .lineLimit(1)
                Text("\(resource.kind.rawValue) · \(resource.address)")
                    .font(.rex(11.5, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}
