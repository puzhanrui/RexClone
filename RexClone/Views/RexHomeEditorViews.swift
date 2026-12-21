import SwiftUI
import UIKit

// MARK: - 发现页头像

enum RexHomeAvatarStore {
    static let directory: URL = {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RexAvatars", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }()

    static func save(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.86) else { return nil }
        let name = "avatar-\(UUID().uuidString.prefix(8)).jpg"
        let url = directory.appendingPathComponent(name)
        do {
            try data.write(to: url)
            return name
        } catch {
            return nil
        }
    }

    static func load(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
    }
}

enum RexHomeAvatarPresets {
    /// 16 个预设头像（对照 Rex 选择头像面板）
    static let all: [(emoji: String, seed: Int)] = [
        ("🦖", 0), ("🐱", 1), ("🐼", 2), ("🐸", 3),
        ("🦊", 4), ("🐻", 5), ("🐨", 6), ("🐯", 7),
        ("🦁", 8), ("🐰", 9), ("🐙", 10), ("🦄", 11),
        ("🐧", 12), ("🐳", 13), ("🐝", 14), ("🍿", 15)
    ]

    static func avatarString(emoji: String, seed: Int) -> String {
        "emoji:\(emoji):\(seed)"
    }
}

struct RexHomePageAvatar: View {
    let avatar: String
    var size: CGFloat = 40

    private static let palettes: [(Color, Color)] = [
        (Color(hex: 0x8E6BFF), Color(hex: 0xFF9AD5)),
        (Color(hex: 0x4FA8FF), Color(hex: 0x8E6BFF)),
        (Color(hex: 0xFF8A65), Color(hex: 0xFFC46B)),
        (Color(hex: 0x49D3B4), Color(hex: 0x4FA8FF)),
        (Color(hex: 0xFF6FA5), Color(hex: 0xFFB36B)),
        (Color(hex: 0x7BD389), Color(hex: 0x49D3B4)),
        (Color(hex: 0xFFB74D), Color(hex: 0xFF7A65)),
        (Color(hex: 0x6FA8FF), Color(hex: 0x9B7BFF))
    ]

    var body: some View {
        ZStack {
            if avatar.hasPrefix("photo:") {
                let name = String(avatar.dropFirst("photo:".count))
                if let ui = RexHomeAvatarStore.load(name) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                } else {
                    Circle().fill(Color(hex: 0x2F6BFF))
                    Image(systemName: "person.fill")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundColor(.white)
                }
            } else if avatar.hasPrefix("emoji:") {
                let parts = avatar.split(separator: ":").map(String.init)
                let emoji = parts.count > 1 ? parts[1] : "🦖"
                let seed = parts.count > 2 ? (Int(parts[2]) ?? 0) : 0
                let pair = Self.palettes[abs(seed) % Self.palettes.count]
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [pair.0, pair.1],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text(emoji)
                    .font(.system(size: size * 0.5))
            } else {
                let seed = Int(avatar.split(separator: ":").last.map(String.init) ?? "0") ?? 0
                RexEnvironmentAvatar(seed: seed, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - 选择头像面板（相册 + 16 个预设）

struct RexHomeAvatarSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selected: String
    let onSelect: (String) -> Void

    @State private var showPicker = false
    @State private var photoFailed = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 4)

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                ZStack {
                    Text("选择头像")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button("取消") { dismiss() }
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(height: 36)
                        Spacer()
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 52)

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 18) {
                        // 相册
                        Button {
                            showPicker = true
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: 0x8E8E93))
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                            .frame(width: 66, height: 66)
                            .overlay(
                                Circle().stroke(selected.hasPrefix("photo:") ? RexTheme.accent : Color.clear, lineWidth: 2.5)
                            )
                        }
                        .buttonStyle(.plain)

                        ForEach(RexHomeAvatarPresets.all, id: \.seed) { preset in
                            let value = RexHomeAvatarPresets.avatarString(emoji: preset.emoji, seed: preset.seed)
                            Button {
                                onSelect(value)
                                dismiss()
                            } label: {
                                RexHomePageAvatar(avatar: value, size: 66)
                                    .overlay(
                                        Circle().stroke(selected == value ? RexTheme.accent : Color.clear, lineWidth: 2.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 30)
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            RexImagePicker { image in
                if let name = RexHomeAvatarStore.save(image) {
                    onSelect("photo:\(name)")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
                } else {
                    photoFailed = true
                }
            }
        }
        .alert("无法读取这张图片", isPresented: $photoFailed) {
            Button("好", role: .cancel) {}
        }
    }
}

// MARK: - 系统相册选择器（iOS 15 兼容）

struct RexImagePicker: UIViewControllerRepresentable {
    let onPicked: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: RexImagePicker

        init(_ parent: RexImagePicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            picker.dismiss(animated: true) {
                if let image {
                    self.parent.onPicked(image)
                }
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

// MARK: - 系统分享面板

struct RexActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - 选择轮播数据

struct RexHomeCarouselSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let enabled: Bool
    let source: String
    let onApply: (Bool, String) -> Void

    private let options: [(id: String, title: String, note: String, symbol: String)] = [
        ("recommended", "Rex 推荐", "使用 Rex 推荐的轮播内容", "sparkles"),
        ("continue", "继续观看", "从观看记录生成轮播", "play.circle"),
        ("favorites", "收藏", "从收藏列表生成轮播", "heart"),
        ("watchlist", "待看", "从待看列表生成轮播", "rectangle.stack")
    ]

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                ZStack {
                    Text("选择轮播数据")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button("取消") { dismiss() }
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(height: 36)
                        Spacer()
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 52)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("开启轮播图")
                                        .font(.rex(15, .medium))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Text("关闭后首页直接从模块开始展示")
                                        .font(.rex(11.5, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { enabled },
                                    set: { onApply($0, source) }
                                ))
                                .labelsHidden()
                                .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x34C759)))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surface(0.55)))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.hairline(0.55), lineWidth: 0.8))

                        VStack(spacing: 0) {
                            ForEach(Array(options.enumerated()), id: \.element.id) { idx, item in
                                Button {
                                    onApply(enabled, item.id)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(RexTheme.surface(0.14))
                                            Image(systemName: item.symbol)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(RexTheme.textPrimary)
                                        }
                                        .frame(width: 36, height: 36)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.rex(15, .medium))
                                                .foregroundColor(RexTheme.textPrimary)
                                            Text(item.note)
                                                .font(.rex(11.5, .regular))
                                                .foregroundColor(RexTheme.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: source == item.id ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 19, weight: .medium))
                                            .foregroundColor(source == item.id ? RexTheme.accent : RexTheme.textTertiary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if idx < options.count - 1 {
                                    RexDivider().padding(.leading, 64)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surface(0.55)))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.hairline(0.55), lineWidth: 0.8))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 30)
                }
            }
        }
    }
}

// MARK: - 发现页列表（切换 / 排序 / 删除 / 添加）

struct RexHomePagesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var configStore = RexHomeConfigStore.shared
    @ObservedObject private var envStore = RexEnvironmentStore.shared

    @State private var editing = false
    @State private var showAddPage = false
    @State private var toast: String?

    private var pages: [RexHomePage] {
        configStore.pages(in: envStore.activeID)
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                ZStack {
                    Text("发现页")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button("关闭") { dismiss() }
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(height: 36)
                        Spacer()
                        Button(editing ? "完成" : "编辑") {
                            withAnimation(.easeInOut(duration: 0.18)) { editing.toggle() }
                        }
                        .font(.rex(14.5, .semibold))
                        .foregroundColor(editing ? RexTheme.accentText : RexTheme.textPrimary)
                        .frame(height: 36)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 52)

                Text("轻点切换发现页；进入编辑模式可调整顺序。")
                    .font(.rex(12, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)

                List {
                    ForEach(pages) { page in
                        Button {
                            guard !editing else { return }
                            configStore.activatePage(page.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                RexHomePageAvatar(avatar: page.avatar, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(page.displayName)
                                            .font(.rex(15, .semibold))
                                            .foregroundColor(RexTheme.textPrimary)
                                        if page.id == configStore.activePageID {
                                            Text("使用中")
                                                .font(.rex(10, .semibold))
                                                .foregroundColor(Color(hex: 0x2E9E5B))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(Color(hex: 0x2E9E5B).opacity(0.14)))
                                        }
                                    }
                                    Text("\(page.modules.count) 个模块 · \(page.carouselEnabled ? "轮播开启" : "轮播关闭")")
                                        .font(.rex(11.5, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                }
                                Spacer()
                                if !editing && page.id == configStore.activePageID {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(RexTheme.accent)
                                }
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(RexTheme.surface(0.08))
                    }
                    .onMove { from, to in
                        configStore.movePages(from: from, to: to, in: envStore.activeID)
                    }
                    .onDelete { offsets in
                        let list = pages
                        for idx in offsets {
                            guard idx < list.count else { continue }
                            let ok = configStore.deletePage(list[idx].id)
                            if !ok {
                                withAnimation { toast = "至少需要保留一个发现页" }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, .constant(editing ? .active : .inactive))

                Button {
                    showAddPage = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                        Text("添加发现页")
                            .font(.rex(14.5, .semibold))
                    }
                    .foregroundColor(RexTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(RexTheme.surface(0.55)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(RexTheme.hairline(0.55), lineWidth: 0.8))
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 12)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 80)
                }
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showAddPage) {
            RexHomeAddPageSheet { name, modules, copyFrom, templateID in
                let page = configStore.addPage(name: name, modules: modules, templateID: templateID, copyFrom: copyFrom)
                withAnimation { toast = "已添加「\(page.displayName)」" }
            }
        }
    }
}

// MARK: - 添加发现页（空白 / 默认 / 复制 / 导入）

struct RexHomeAddPageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var configStore = RexHomeConfigStore.shared
    let onCreate: (String, [RexHomeModuleConfig]?, RexHomePage?, String) -> Void

    @State private var showImport = false
    @State private var importText = ""
    @State private var showNamePrompt = false
    @State private var pendingModules: [RexHomeModuleConfig]?
    @State private var pendingCopyFrom: RexHomePage?
    @State private var pendingTemplateID: String = "default"
    @State private var nameText = "首页"
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                ZStack {
                    Text("添加发现页")
                        .font(.rex(16, .bold))
                        .foregroundColor(RexTheme.textPrimary)
                    HStack {
                        Button("取消") { dismiss() }
                            .font(.rex(14.5, .medium))
                            .foregroundColor(RexTheme.textSecondary)
                            .frame(height: 36)
                        Spacer()
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 52)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        optionRow(icon: "square.dashed", title: "空白模板", note: "仅保留轮播，随后自行添加模块") {
                            pendingModules = []
                            pendingCopyFrom = nil
                            pendingTemplateID = "blank"
                            nameText = "首页"
                            showNamePrompt = true
                        }
                        optionRow(icon: "sparkles", title: "Rex 默认发现页", note: "使用 Rex 内置的完整发现页模块") {
                            pendingModules = RexHomeModuleFactory.defaultModules
                            pendingCopyFrom = nil
                            pendingTemplateID = "default"
                            nameText = "首页"
                            showNamePrompt = true
                        }
                        optionRow(icon: "doc.on.doc", title: "从当前发现页复制", note: "复制当前发现页的模块与设置") {
                            pendingModules = nil
                            pendingCopyFrom = configStore.activePage
                            pendingTemplateID = configStore.activePage.templateID
                            nameText = "\(configStore.activePage.displayName) 副本"
                            showNamePrompt = true
                        }
                        optionRow(icon: "square.and.arrow.down", title: "导入发现页配置", note: "粘贴 REXHOME 口令或 .rex 配置文本") {
                            importText = ""
                            showImport = true
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 80)
                }
                .allowsHitTesting(false)
            }
        }
        .alert("导入发现页配置", isPresented: $showImport) {
            TextField("粘贴口令或配置文本", text: $importText)
            Button("取消", role: .cancel) {}
            Button("导入") {
                guard let page = RexHomeShareCodec.decode(importText) else {
                    withAnimation { toast = "无法识别这份配置" }
                    return
                }
                let pageName = page.displayName
                onCreate(pageName, page.modules, page, page.templateID)
                dismiss()
            }
        } message: {
            Text("支持从 RexClone 分享的 REXHOME 口令")
        }
        .alert("发现页名称", isPresented: $showNamePrompt) {
            TextField("请输入标题（可以留空）", text: $nameText)
            Button("取消", role: .cancel) {}
            Button("创建") {
                onCreate(nameText, pendingModules, pendingCopyFrom, pendingTemplateID)
                dismiss()
            }
        }
    }

    private func optionRow(icon: String, title: String, note: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(RexTheme.surface(0.14))
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(note)
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(RexTheme.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surface(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.hairline(0.55), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}
