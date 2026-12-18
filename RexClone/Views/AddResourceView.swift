import SwiftUI

struct AddResourceView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared

    @State private var name = ""
    @State private var kind: RexResourceKind = .webdav
    @State private var address = ""
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "添加资源")

                    formCard
                    sourceList

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear {
            if address.isEmpty { address = kind.placeholder }
        }
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("资源类型")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RexResourceKind.allCases) { option in
                        Button {
                            kind = option
                            address = option.placeholder
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: option.symbol)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(option.rawValue)
                                    .font(.rex(13, .medium))
                            }
                            .foregroundColor(kind == option ? .white : RexTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(Capsule().fill(kind == option ? RexTheme.accent : Color.white.opacity(0.7)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            field(title: "名称", placeholder: "例如：家庭 NAS", text: $name)
            field(title: "地址", placeholder: kind.placeholder, text: $address)

            Button {
                add()
            } label: {
                Text("添加资源")
                    .font(.rex(16, .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(RexTheme.accent)
                    )
            }
            .buttonStyle(RexPressStyle())

            Text("支持 \(RexResourceKind.allCases.map { $0.rawValue }.joined(separator: " / "))。添加后会出现在资源库、我的环境和数据与资源中。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.7))
        )
    }

    private func field(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.rex(12.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
            TextField(placeholder, text: text)
                .font(.rex(15, .medium))
                .foregroundColor(RexTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(RexTheme.stroke, lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private var sourceList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("已添加的资源")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)

            if store.resources.isEmpty {
                RexEmptyState(symbol: "tray", title: "还没有资源", message: "添加一个媒体资源库后，这里会列出它的名称与地址")
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.white.opacity(0.55))
                    )
            } else {
                VStack(spacing: 0) {
                    ForEach(store.resources) { resource in
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(hex: 0xF0F0F4))
                                Image(systemName: resource.kind.symbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(Color(hex: resource.kind.tintHex))
                            }
                            .frame(width: 38, height: 38)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(resource.name)
                                    .font(.rex(14.5, .semibold))
                                    .foregroundColor(RexTheme.textPrimary)
                                Text("\(resource.kind.rawValue) · \(resource.address)")
                                    .font(.rex(11, .regular))
                                    .foregroundColor(RexTheme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                store.remove(resource)
                                showToast("已删除 \(resource.name)")
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color(hex: 0xE8687A))
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 10)

                        if resource.id != store.resources.last?.id {
                            RexDivider()
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                )
            }
        }
    }

    private func add() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            showToast("请填写资源名称")
            return
        }
        guard !trimmedAddress.isEmpty else {
            showToast("请填写资源地址")
            return
        }
        store.add(name: trimmedName, kind: kind, address: trimmedAddress)
        showToast("已添加资源：\(trimmedName)")
        name = ""
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Environment page

struct EnvironmentView: View {
    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var store = RexResourceStore.shared

    @State private var iCloudEnabled = true
    @State private var deviceType = 0
    @State private var environments: [String] = ["默认环境"]
    @State private var currentIndex = 0
    @State private var toast: String?

    private let devices: [(String, String)] = [
        ("iPhone", "iphone"),
        ("iPad", "ipad"),
        ("Apple TV", "appletv"),
        ("Mac", "desktopcomputer")
    ]

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "我的环境", trailing: "添加") {
                        addEnvironment()
                    }

                    group {
                        RexToggleRow(title: "iCloud 同步", subtitle: "开启后环境会同步到 iCloud", isOn: $iCloudEnabled)
                    }

                    deviceCard
                    discoverCard
                    resourceCard
                    environmentCard

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("显示设备类型")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("关闭的设备类型不显示此环境，也无法切换到它。环境数据仍储存在 iCloud 中。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(Array(devices.enumerated()), id: \.offset) { idx, dev in
                    Button {
                        deviceType = idx
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: dev.1)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(deviceType == idx ? RexTheme.accent : RexTheme.textSecondary)
                            Text(dev.0)
                                .font(.rex(11, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(deviceType == idx ? 0.9 : 0.5))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(deviceType == idx ? RexTheme.accent : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.6))
        )
    }

    private var discoverCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("发现")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Color(hex: 0x2F6BFF))
                    RexDinoBadge(asset: "RexDinoIcon-blue-medium-light.png", size: 30)
                }
                .frame(width: 36, height: 36)
                Text(environments.indices.contains(currentIndex) ? environments[currentIndex] : "默认环境")
                    .font(.rex(15, .semibold))
                    .foregroundColor(RexTheme.textPrimary)
                Spacer()
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
        }
    }

    private var resourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("资源库")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)

            if store.resources.isEmpty {
                VStack(spacing: 10) {
                    Text("尚未添加内容")
                        .font(.rex(14, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                    Button {
                        router.push(.addResource)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                            Text("添加资源")
                        }
                        .font(.rex(14, .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(Capsule().fill(RexTheme.accent))
                    }
                    .buttonStyle(RexPressStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.62))
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(store.resources) { resource in
                        Button {
                            router.push(.addResource)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: resource.kind.symbol)
                                    .foregroundColor(Color(hex: resource.kind.tintHex))
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(resource.name)
                                        .font(.rex(14, .semibold))
                                        .foregroundColor(RexTheme.textPrimary)
                                    Text("\(resource.kind.rawValue) · \(resource.address)")
                                        .font(.rex(11, .regular))
                                        .foregroundColor(RexTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(RexTheme.textTertiary)
                            }
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        if resource.id != store.resources.last?.id {
                            RexDivider()
                        }
                    }
                    RexDivider()
                    Button {
                        router.push(.addResource)
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill").foregroundColor(RexTheme.accent)
                            Text("添加资源")
                                .font(.rex(14, .semibold))
                                .foregroundColor(RexTheme.accent)
                            Spacer()
                        }
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                )
            }
        }
    }

    private var environmentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("环境")
                .font(.rex(13, .semibold))
                .foregroundColor(RexTheme.textSecondary)
            VStack(spacing: 0) {
                ForEach(Array(environments.enumerated()), id: \.offset) { idx, env in
                    Button {
                        currentIndex = idx
                    } label: {
                        HStack {
                            Text(env)
                                .font(.rex(14.5, .medium))
                                .foregroundColor(RexTheme.textPrimary)
                            Spacer()
                            if currentIndex == idx {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(RexTheme.accent)
                            }
                        }
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    if idx < environments.count - 1 {
                        RexDivider()
                    }
                }
            }
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
        }
    }

    private func addEnvironment() {
        let next = "环境 \(environments.count + 1)"
        environments.append(next)
        currentIndex = environments.count - 1
        showToast("已添加 \(next)")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if toast == text { toast = nil } }
        }
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
    }
}
