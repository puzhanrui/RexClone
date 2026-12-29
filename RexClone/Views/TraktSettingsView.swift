import SwiftUI
import AuthenticationServices
import UIKit

private final class TraktAuthPresentation: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = TraktAuthPresentation()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
        let windowScene = scenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        let window = windowScene?.windows.first { $0.isKeyWindow }
        return window ?? ASPresentationAnchor()
    }
}

struct TraktSettingsView: View {
    @ObservedObject private var trakt = RexTraktService.shared
    @State private var clientID: String = ""
    @State private var clientSecret: String = ""
    @State private var showSecret = false
    @State private var authSession: ASWebAuthenticationSession?
    @State private var authState: String?
    @State private var authorizing = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var toast: String?

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "Trakt")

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
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color(hex: 0x8B6CF5).opacity(0.14))
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: 0x8B6CF5))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("连接状态")
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                    Text(trakt.isConnected ? "已连接 · \(trakt.username ?? "Trakt")" : "未连接")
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
                .padding(.top, 4)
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

            Text("在 trakt.tv/oauth/applications 创建应用，Redirect URI 填写 \(RexTraktService.redirectURI)，然后填入 Client ID 和 Client Secret。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

            HStack(spacing: 6) {
                Text(RexTraktService.redirectURI)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(RexTheme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = RexTraktService.redirectURI
                    showToast("回调地址已复制")
                } label: {
                    Text("复制")
                        .font(.rex(11, .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(RexTheme.accent.opacity(0.16)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.55)))

            field(label: "Client ID", text: $clientID, secure: false)
            HStack(spacing: 8) {
                field(label: "Client Secret", text: $clientSecret, secure: !showSecret)
                Button {
                    showSecret.toggle()
                } label: {
                    Image(systemName: showSecret ? "eye.slash" : "eye")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(RexTheme.textSecondary)
                        .frame(width: 36, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))
                }
                .buttonStyle(.plain)
            }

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
            Text("连接 Trakt")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)
            Text("点击下方登录，在网页输入 Trakt 账号与邮箱验证码完成授权后会自动跳回本 App，在追剧集的排播随即同步到「追剧日历」。")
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
                    Text(authorizing ? "正在打开 Trakt 登录页…" : "登录 Trakt 并授权")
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
        guard !id.isEmpty && !secret.isEmpty else {
            errorMessage = RexTraktService.TraktError.missingCredentials.localizedDescription
            return
        }
        trakt.clientID = id
        trakt.clientSecret = secret
        errorMessage = nil
        let state = UUID().uuidString
        authState = state
        guard let url = trakt.authorizeURL(state: state) else {
            errorMessage = RexTraktService.TraktError.missingCredentials.localizedDescription
            return
        }

        authorizing = true
        statusMessage = "正在等待网页登录与授权…"
        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: RexTraktService.callbackScheme
        ) { [weak self] callbackURL, error in
            Task { @MainActor in
                self?.handleAuthCallback(callbackURL, error)
            }
        }
        session.presentationContextProvider = TraktAuthPresentation.shared
        session.prefersEphemeralWebBrowserSession = false
        authSession = session
        if !session.start() {
            authorizing = false
            statusMessage = nil
            errorMessage = "无法打开 Trakt 登录页，请稍后重试"
        }
    }

    private func handleAuthCallback(_ callbackURL: URL?, _ error: Error?) {
        authorizing = false
        authSession = nil
        if let error {
            statusMessage = nil
            if let authError = error as? ASWebAuthenticationSessionError,
               authError.code == .canceledLogin {
                return
            }
            errorMessage = error.localizedDescription
            return
        }
        guard let url = callbackURL else {
            statusMessage = nil
            errorMessage = RexTraktService.TraktError.invalidResponse.localizedDescription
            return
        }
        let returnedState = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "state" }?.value
        if let expected = authState, let returnedState, returnedState != expected {
            statusMessage = nil
            errorMessage = "授权状态校验失败，请重新登录"
            return
        }
        statusMessage = "授权成功，正在同步追剧排播…"
        Task {
            do {
                try await trakt.handleCallbackURL(url)
                statusMessage = nil
                showToast("Trakt 已连接")
            } catch {
                errorMessage = error.localizedDescription
                statusMessage = nil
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
