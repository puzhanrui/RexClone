import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var modulesCollapsed = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    modulesHeader
                    if !modulesCollapsed {
                        moduleGrid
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

    private var modulesHeader: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { modulesCollapsed.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text("模块")
                    .font(.rex(16, .bold))
                    .foregroundColor(RexTheme.textPrimary)
                Text("÷")
                    .font(.rex(18, .bold))
                    .foregroundColor(RexTheme.textSecondary)
                Spacer()
                Image(systemName: modulesCollapsed ? "chevron.down" : "chevron.up")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private var moduleGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(RexCatalog.modules) { module in
                Button {
                    router.push(.module(module.id))
                } label: {
                    ModuleCard(module: module)
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }
}

struct ModuleCard: View {
    let module: LibraryModule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(hex: 0xF0F0F4))
                    Image(systemName: module.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(hex: module.tintHex))
                }
                .frame(width: 46, height: 46)

                Spacer()

                Text("\(module.badgeCount)")
                    .font(.rex(11, .bold))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(minWidth: 22, minHeight: 22)
                    .padding(.horizontal, 5)
                    .background(Capsule().fill(Color(hex: 0xECECF1)))
            }

            Text(module.name)
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
                .lineLimit(1)

            Text(module.subtitle)
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(module.version)
                .font(.rex(10.5, .medium))
                .foregroundColor(RexTheme.textTertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 156, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.75), lineWidth: 1)
        )
    }
}
