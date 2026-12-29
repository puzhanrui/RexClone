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
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "Trakt 追更")

                    connectionCard
                    credentialsCard
                    connectHintCard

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

                    Text("授权凭据仅保存在本机，排播数据来自你在 Trakt 的追剧日历。")
                        .font(.rex(11.5, .regular))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)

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
                    Text(trakt.isConnected ? "已登录 Trakt: \(trakt.username ?? "Trakt")" : "未登录")
                        .font(.rex(11.5, .medium))
                        .foregroundColor(trakt.isConnected ? Color(hex: 0x3BA578) : RexTheme.textSecondary)
                }
                Spacer()
                if trakt.isConnected {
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
            }

            if trakt.isConnected {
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

    private var credentialsCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Trakt 应用凭据")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)

            Text("在 trakt.tv/oauth/applications 创建应用，复制 Client ID 填入即可；新应用不需要 Client Secret，也不需要 Redirect URI。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

            field(label: "Client ID", text: $clientID, secure: false)
            field(label: "Client Secret（旧应用选填）", text: $clientSecret, secure: true)

            Button {
                trakt.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
                trakt.clientSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
                showToast("凭据已保存到本机")
            } label: {
                Text("保存凭据")
                    .font(.rex(13, .semibold))
                    .foregroundColor(RexTheme.accentText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent))
            }
            .buttonStyle(RexPressStyle())
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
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

    private var connectHintCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(trakt.isConnected ? "重新登录" : "登录到 Trakt")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text("会打开系统自带的 Trakt 授权页，登录成功后自动读取授权，已注册应用；在追剧集的排播会同步到「追剧日历」。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

            if let statusMessage {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.75)
                    Text(statusMessage)
                        .font(.rex(11.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }

            Button {
                startAuthorization()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 15, weight: .semibold))
                    Text(authorizing ? "等待网页授权…" : "登录到 Trakt")
                        .font(.rex(13.5, .semibold))
                }
                .foregroundColor(RexTheme.accentText)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RexTheme.accent))
                .opacity(authorizing ? 0.6 : 1)
            }
            .buttonStyle(RexPressStyle())
            .disabled(authorizing)
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func startAuthorization() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            errorMessage = RexTraktService.TraktError.missingCredentials.localizedDescription
            return
        }
        trakt.clientID = id
        trakt.clientSecret = secret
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
                statusMessage = "在网页完成登录并点「授权」（验证码 \(device.userCode)），自动连接…"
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
