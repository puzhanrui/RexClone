import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var router: RexRouter
    @State private var editing = false
    @State private var modulesCollapsed = false
    @State private var toast: String?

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

                    if editing {
                        addResourceCard
                        libraryGroupsRow
                    }

                    modulesHeader
                    if !modulesCollapsed {
                        moduleGrid
                    }

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast)
                        .padding(.bottom, 110)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("资源库")
                .font(.rex(34, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { editing.toggle() }
            } label: {
                Text(editing ? "完成" : "编辑")
                    .font(.rex(15, .medium))
                    .foregroundColor(RexTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.7)))
            }
            .buttonStyle(.plain)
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
                    if editing {
                        showToast("编辑模式：长按拖拽调整模块顺序")
                    } else {
                        router.push(.module(module.id))
                    }
                } label: {
                    ModuleCard(module: module, editing: editing)
                }
                .buttonStyle(RexPressStyle())
            }
        }
    }

    private var addResourceCard: some View {
        Button {
            router.push(.addResource)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RexTheme.accent.opacity(0.14))
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(RexTheme.accent)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text("添加资源库")
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("WebDAV、SMB、Emby、Jellyfin 或本地媒体")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.75), lineWidth: 1)
            )
        }
        .buttonStyle(RexPressStyle())
    }

    private var libraryGroupsRow: some View {
        Button {
            router.push(.libraryGroups)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(RexTheme.accent)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent.opacity(0.14)))
                Text("资源库分组")
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.72))
            )
        }
        .buttonStyle(RexPressStyle())
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

struct ModuleCard: View {
    let module: LibraryModule
    let editing: Bool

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

                if editing {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                        .frame(width: 26, height: 26)
                } else {
                    Text("\(module.badgeCount)")
                        .font(.rex(11, .bold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(minWidth: 22, minHeight: 22)
                        .padding(.horizontal, 5)
                        .background(Capsule().fill(Color(hex: 0xECECF1)))
                }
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
