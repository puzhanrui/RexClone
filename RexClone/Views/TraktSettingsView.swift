import SwiftUI
import SafariServices

private struct TraktAuthBrowser: UIViewControllerRepresentable {
    let url: URL
    @Binding var isPresented: Bool

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented)
    }

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let isPresented: Binding<Bool>
        init(isPresented: Binding<Bool>) { self.isPresented = isPresented }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            isPresented.wrappedValue = false
        }
    }
}

struct TraktSettingsView: View {
    @ObservedObject private var trakt = RexTraktService.shared
    @State private var clientID: String = ""
    @State private var clientSecret: String = ""
    @State private var showAdvanced = false
    @State private var authPageURL: URL?
    @State private var showBrowser = false
    @State private var authorizing = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    RexNavHeader(title: "Trakt 追更")

                    if trakt.isConnected {
                        connectionCard
                    } else {
                        loginCard
                    }

                    if authorizing, let statusMessage {
                        HStack(spacing: 7) {
                            ProgressView().scaleEffect(0.75)
                            Text(statusMessage)
                                .font(.rex(11.5, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .padding(.horizontal, 4)
                    }

                    if let err = errorMessage ?? trakt.lastError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13))
                                .foregroundColor(Color(hex: 0xE86B6B))
                            Text(err)
                                .font(.rex(12, .medium))
                                .foregroundColor(RexTheme.textSecondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
                    }

                    advancedCard

                    Text("授权凭据仅保存在本机，排播数据来自你在 Trakt 的追剧日历。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)

                    Spacer(minLength: 80)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }

            if let toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 48)
                }
            }
        }
        .onAppear {
            clientID = trakt.clientID
            clientSecret = trakt.clientSecret
        }
        .sheet(isPresented: $showBrowser) {
            if let authPageURL {
                TraktAuthBrowser(url: authPageURL, isPresented: $showBrowser)
            }
        }
    }

    // MARK: - 未登录：点一下直接弹 Trakt 登录页

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                startAuthorization()
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: 0xE84B5B).opacity(0.14))
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color(hex: 0xE84B5B))
                    }
                    .frame(width: 34, height: 34)

                    Text(authorizing ? "等待网页授权…" : "登录到 Trakt")
                        .font(.rex(15, .semibold))
                        .foregroundColor(RexTheme.textPrimary)

                    Spacer(minLength: 0)

                    if authorizing {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(RexTheme.textTertiary)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.72)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.hairline(0.6), lineWidth: 0.8))
            }
            .buttonStyle(RexPressStyle())
            .disabled(authorizing)

            Text("会打开浏览器的 Trakt 授权页，登录或注册后点授权即可。已授权的应用可在 Trakt 网站「设置 > 已连接应用」里查看和撤销。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .lineSpacing(2)
                .padding(.horizontal, 2)
        }
    }

    // MARK: - 已登录

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color(hex: 0xE84B5B).opacity(0.14))
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE84B5B))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("连接状态")
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text("已登录 Trakt: \(trakt.username ?? "Trakt")")
                        .font(.rex(11.5, .medium))
                        .foregroundColor(Color(hex: 0x3BA578))
                }
                Spacer()
                Button {
                    Task { await trakt.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(RexTheme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(RexTheme.surfaceStyle(0.8)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                statMini(value: "\(trakt.entries.count)", title: "排播")
                statMini(value: "\(trakt.watching.count)", title: "在追")
                if let sync = trakt.lastSyncedAt {
                    statMini(value: RexTraktTimeFormat.hm.string(from: sync), title: "上次同步")
                }
            }
            .padding(.top, 4)

            Button("更新排播日历") {
                Task { await trakt.refreshAll() }
            }
            .font(.rex(13, .semibold))
            .foregroundColor(RexTheme.accentText)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent))
            .buttonStyle(RexPressStyle())

            Button {
                trakt.disconnect()
                showToast("已断开 Trakt")
            } label: {
                Text("断开连接")
                    .font(.rex(13, .semibold))
                    .foregroundColor(Color(hex: 0xE86B6B))
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xE86B6B).opacity(0.10)))
            }
            .buttonStyle(RexPressStyle())
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func statMini(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text(title)
                .font(.rex(10.5, .medium))
                .foregroundColor(RexTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 自定义 Trakt 应用（可选）

    private var advancedCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { showAdvanced.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    Text("自定义 Trakt 应用（可选）")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                    Spacer(minLength: 0)
                    Image(systemName: showAdvanced ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(RexTheme.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showAdvanced {
                Text(clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "当前使用 App 内置的 Trakt 应用，无需填写任何内容。只有想换用自己的另一个 Trakt 应用时，才需要填写下面的 Client ID。新应用只需 Client ID，Client Secret 与 Redirect URI 都可以不填。"
                     : "当前使用你填写的自定义 Client ID；清空并保存即可恢复内置应用。")
                    .font(.rex(11, .regular))
                    .foregroundColor(RexTheme.textSecondary)
                    .lineSpacing(2)

                field(label: "Client ID", text: $clientID, secure: false)
                field(label: "Client Secret（旧应用选填）", text: $clientSecret, secure: true)

                Button {
                    trakt.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
                    trakt.clientSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
                    errorMessage = nil
                    showToast(clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "已恢复内置 Trakt 应用" : "凭据已保存到本机")
                } label: {
                    Text(clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "恢复内置应用" : "保存凭据")
                        .font(.rex(13, .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RexTheme.surfaceStyle(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(RexTheme.hairline(0.5), lineWidth: 0.8))
    }

    private func field(label: String, text: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.rex(11, .semibold))
                .foregroundColor(RexTheme.textSecondary)
            Group {
                if secure {
                    SecureField("请输入 \(label)", text: text)
                } else {
                    TextField("请输入 \(label)", text: text)
                }
            }
            .font(.rex(13, .regular))
            .foregroundColor(RexTheme.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 11)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(RexTheme.hairline(0.6), lineWidth: 0.8))
        }
    }

    // MARK: - 授权流程

    private func startAuthorization() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !id.isEmpty { trakt.clientID = id }
        if !secret.isEmpty { trakt.clientSecret = secret }
        guard trakt.hasCredentials else {
            withAnimation(.easeInOut(duration: 0.18)) { showAdvanced = true }
            errorMessage = "请先在下方填写 Trakt Client ID"
            return
        }
        errorMessage = nil
        authorizing = true
        statusMessage = "正在打开 Trakt 授权页…"
        Task {
            do {
                let device = try await trakt.requestDeviceCode()
                if let url = trakt.authorizationPageURL(for: device) {
                    authPageURL = url
                    showBrowser = true
                }
                statusMessage = "在网页完成登录并点「授权」后会自动连接…"
                do {
                    try await trakt.pollForToken(device: device)
                    showBrowser = false
                    authorizing = false
                    statusMessage = nil
                    showToast("Trakt 已连接")
                } catch {
                    showBrowser = false
                    authorizing = false
                    statusMessage = nil
                    errorMessage = error.localizedDescription
                }
            } catch {
                authorizing = false
                statusMessage = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeIn(duration: 0.2)) { if toast == text { toast = nil } }
        }
    }
}
