import SwiftUI
import UIKit

/// 运行日志页：查看 / 过滤 / 搜索 / 复制 / 导出 / 清空。
/// 设置 → 应用 → 运行日志。
struct LogsView: View {
    @EnvironmentObject private var router: RexRouter
    @AppStorage(RexLog.enabledKey) private var loggingEnabled = true
    @AppStorage(RexLog.levelKey) private var levelRaw = RexLogLevel.info.rawValue

    @State private var entries: [RexLogEntry] = []
    @State private var selectedCategory: RexLogCategory? = nil
    @State private var query = ""
    @State private var toast: String?
    @State private var shareItem: ShareItem?
    @State private var showClearConfirm = false
    @State private var diskBytes: UInt64 = 0

    private struct ShareItem: Identifiable {
        let id = UUID()
        let url: URL
    }

    private var levelBinding: Binding<Int> {
        Binding(
            get: { min(max(levelRaw, 0), RexLogLevel.allCases.count - 1) },
            set: { levelRaw = $0 }
        )
    }

    private var filtered: [RexLogEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.reversed().filter { entry in
            if let cat = selectedCategory, entry.category != cat { return false }
            if !q.isEmpty {
                return entry.message.lowercased().contains(q)
                    || entry.category.title.lowercased().contains(q)
                    || entry.level.title.lowercased().contains(q)
            }
            return true
        }
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                RexNavHeader(title: "运行日志", trailing: "导出") { exportLogs() }
                    .padding(.horizontal, RexTheme.pagePadding)
                    .padding(.top, 8)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        controlsCard
                        categoryChips
                        searchField
                        summaryRow

                        if filtered.isEmpty {
                            emptyState
                        } else {
                            LazyVStack(spacing: 8) {
                                ForEach(filtered) { entry in
                                    logRow(entry)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, RexTheme.pagePadding)
                    .padding(.top, 12)
                    .padding(.bottom, 110)
                }

                bottomBar
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 104)
                }
            }
        }
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: RexLog.didChangeNotification)) { _ in
            reload()
        }
        .sheet(item: $shareItem) { item in
            RexShareSheet(items: [item.url])
        }
        .alert("清空日志？", isPresented: $showClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                RexLog.shared.clear()
                entries = []
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { reload() }
                showToast("日志已清空")
            }
        } message: {
            Text("将删除内存与磁盘上的全部日志，无法恢复。")
        }
    }

    // MARK: - 控制区

    private var controlsCard: some View {
        VStack(spacing: 0) {
            RexToggleRow(
                title: "启用日志",
                subtitle: "关闭后不再记录新日志，已有日志保留",
                isOn: $loggingEnabled
            )
            RexDivider()
            RexSettingsPickerRow(
                title: "记录级别",
                options: RexLogLevel.allCases.map { $0.title },
                selection: levelBinding
            )
            RexDivider()
            Text("仅保存不低于所选级别的日志。默认「信息」；排查问题时切到「调试」可看到网络请求与 JS 控制台输出。日志保留 7 天，单文件超过 4 MB 自动滚动。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("全部", selected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(RexLogCategory.allCases, id: \.self) { cat in
                    chip(cat.title, selected: selectedCategory == cat) {
                        selectedCategory = (selectedCategory == cat) ? nil : cat
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RexChip(text: title, filled: selected)
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(RexTheme.textTertiary)
            TextField("搜索日志内容", text: $query)
                .font(.rex(14, .regular))
                .foregroundColor(RexTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(RexTheme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.75)))
    }

    private var summaryRow: some View {
        HStack {
            Text("共 \(entries.count) 条 · 显示 \(filtered.count) 条")
            Spacer()
            Text("磁盘 \(formattedBytes(diskBytes))")
        }
        .font(.rex(11.5, .medium))
        .foregroundColor(RexTheme.textSecondary)
        .padding(.horizontal, 4)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text(entries.isEmpty ? "暂无日志" : "没有符合条件的日志")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text(entries.isEmpty ? "使用过程中产生的网络请求、模块执行和搜索记录会显示在这里。" : "试试切换分类或清空搜索关键词。")
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    // MARK: - 日志行

    private func logRow(_ entry: RexLogEntry) -> some View {
        let color = levelColor(entry.level)
        return HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(color)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.level.tag)
                        .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                        .foregroundColor(color)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(color.opacity(0.12))
                        )
                    Text(entry.category.title)
                        .font(.rex(10.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer(minLength: 0)
                    Text(entry.timeText)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(RexTheme.textTertiary)
                }
                Text(entry.message)
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundColor(RexTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.72))
        )
    }

    private func levelColor(_ level: RexLogLevel) -> Color {
        switch level {
        case .debug: return Color(hex: 0x8B8798)
        case .info: return Color(hex: 0x5B8DFF)
        case .warn: return Color(hex: 0xE8A33D)
        case .error: return Color(hex: 0xE8687A)
        }
    }

    // MARK: - 底部工具条

    private var bottomBar: some View {
        HStack(spacing: 10) {
            barButton("复制当前", symbol: "doc.on.doc", tint: RexTheme.accent) {
                copyVisible()
            }
            barButton("清空", symbol: "trash", tint: Color(hex: 0xE8687A)) {
                guard !entries.isEmpty else {
                    showToast("暂无日志")
                    return
                }
                showClearConfirm = true
            }
        }
        .padding(.horizontal, RexTheme.pagePadding)
        .padding(.top, 10)
        .padding(.bottom, 28)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xF2EFF9, alpha: 0.0), Color(hex: 0xF2EFF9, alpha: 0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func barButton(_ title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.rex(14, .semibold))
            }
            .foregroundColor(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.8))
            )
        }
        .buttonStyle(RexPressStyle())
    }

    // MARK: - 动作

    private func reload() {
        entries = RexLog.shared.snapshot()
        DispatchQueue.global(qos: .utility).async {
            let bytes = RexLog.shared.diskUsage().bytes
            DispatchQueue.main.async { diskBytes = bytes }
        }
    }

    private func copyVisible() {
        let list = filtered
        guard !list.isEmpty else {
            showToast("暂无可复制的日志")
            return
        }
        // 复制时按时间正序，方便直接粘贴阅读
        let text = list.reversed().map { $0.line }.joined(separator: "\n")
        UIPasteboard.general.string = text
        showToast("已复制 \(list.count) 条日志")
    }

    private func exportLogs() {
        guard let url = RexLog.shared.exportFile() else {
            showToast("暂无可导出的日志")
            return
        }
        shareItem = ShareItem(url: url)
    }

    private func formattedBytes(_ bytes: UInt64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        return String(format: "%.2f MB", kb / 1024)
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

/// 系统分享面板，用于导出日志 txt。
struct RexShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
