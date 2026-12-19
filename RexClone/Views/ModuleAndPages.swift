import SwiftUI
import UIKit

// MARK: - Module detail

struct ModuleDetailView: View {
    let module: LibraryModule
    @EnvironmentObject private var router: RexRouter
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: module.name)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(hex: 0xF0F0F4))
                                Image(systemName: module.symbol)
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundColor(Color(hex: module.tintHex))
                            }
                            .frame(width: 56, height: 56)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(module.name)
                                    .font(.rex(18, .bold))
                                    .foregroundColor(RexTheme.textPrimary)
                                Text("\(module.version) · \(module.badgeCount) 个条目")
                                    .font(.rex(12, .medium))
                                    .foregroundColor(RexTheme.textSecondary)
                            }
                            Spacer()
                        }

                        Text(module.detail)
                            .font(.rex(13.5, .regular))
                            .foregroundColor(RexTheme.textSecondary)
                            .lineSpacing(4)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(spacing: 0) {
                        Button {
                            toast = "目录缓存已刷新"
                        } label: {
                            RexInfoRow(symbol: "arrow.clockwise", title: "刷新目录缓存", tint: Color(hex: 0x5B8DFF))
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            toast = "已检查更新，当前为最新版本"
                        } label: {
                            RexInfoRow(symbol: "arrow.down.circle", title: "检查更新", tint: Color(hex: 0x6CB88A))
                        }
                        .buttonStyle(.plain)
                        RexDivider()
                        Button {
                            toast = "模块设置（演示）"
                        } label: {
                            RexInfoRow(symbol: "gearshape", title: "模块设置", tint: Color(hex: 0x8B7BE8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("模块内容")
                            .font(.rex(17, .bold))
                            .foregroundColor(RexTheme.textPrimary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], alignment: .leading, spacing: 16) {
                            ForEach(RexCatalog.trending.prefix(6)) { item in
                                Button {
                                    router.push(.detail(item.id))
                                } label: {
                                    PosterCard(item: item, width: 104)
                                }
                                .buttonStyle(RexPressStyle())
                            }
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack { Spacer(); RexToast(text: toast).padding(.bottom, 48) }
            }
        }
    }
}
