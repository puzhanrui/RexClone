import SwiftUI
import UIKit

struct TraktSettingsView: View {
    @ObservedObject private var trakt = RexTraktService.shared
    @State private var clientID: String = ""
    @State private var clientSecret: String = ""
    @State private var showSecret = false
    @State private var device: RexTraktService.DeviceCode?
    @State private var authorizing = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var toast: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            RexPageBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    RexNavHeader(title: "Trakt")

                    connectionCard
                    credentialsCard
                    if let device {
                        deviceAuthCard(device)
                    } else {
                        connectHintCard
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
                        let f = DateFormatter()
                        f.dateFormat = "HH:mm"
                        statMini(value: f.string(from: sync), title: "上次同步")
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

            Text("在 trakt.tv/oauth/applications 创建应用，获得 Client ID 和 Client Secret 后填入。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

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
            Text("通过设备码授权后，Trakt 中在追剧集的播出排播会自动出现在「追剧日历」里。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

            Button {
                startAuthorization()
            } label: {
                Text(authorizing ? "正在获取授权码…" : "获取授权码并连接")
                    .font(.rex(13.5, .semibold))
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

    private func deviceAuthCard(_ device: RexTraktService.DeviceCode) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("在浏览器完成 Trakt 授权")
                .font(.rex(15, .bold))
                .foregroundColor(RexTheme.textPrimary)

            Text("打开授权页面并登录 Trakt，输入下方邀请码，然后回到这里等待即可。")
                .font(.rex(11.5, .regular))
                .foregroundColor(RexTheme.textSecondary)

            VStack(spacing: 6) {
                Text(device.userCode)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .tracking(3)
                    .foregroundColor(RexTheme.textPrimary)
                Text("有效期 \(device.expiresIn / 60) 分钟")
                    .font(.rex(10.5, .medium))
                    .foregroundColor(RexTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RexTheme.surfaceStyle(0.6)))

            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.string = device.userCode
                    showToast("邀请码已复制")
                } label: {
                    Text("复制邀请码")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    if let url = URL(string: device.verificationURL) {
                        openURL(url)
                    }
                } label: {
                    Text("打开授权页")
                        .font(.rex(12.5, .semibold))
                        .foregroundColor(RexTheme.accentText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())
            }

            if let statusMessage {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.75)
                    Text(statusMessage)
                        .font(.rex(11.5, .medium))
                        .foregroundColor(RexTheme.textSecondary)
                }
            }

            Button("取消授权") {
                device = nil
                statusMessage = nil
                errorMessage = nil
            }
            .font(.rex(12, .medium))
            .foregroundColor(RexTheme.textSecondary)
            .frame(maxWidth: .infinity)
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RexTheme.surfaceStyle(0.7)))
    }

    private func startAuthorization() {
        // 输入即保存，避免用户忘记点「保存凭据」
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty && !secret.isEmpty else {
            errorMessage = RexTraktService.TraktError.missingCredentials.localizedDescription
            return
        }
        trakt.clientID = id
        trakt.clientSecret = secret
        errorMessage = nil
        authorizing = true
        Task {
            do {
                let code = try await trakt.requestDeviceCode()
                device = code
                statusMessage = "等待授权中，完成后会自动同步排播…"
                authorizing = false
                do {
                    try await trakt.pollForToken(device: code)
                    device = nil
                    statusMessage = nil
                    showToast("Trakt 已连接")
                } catch {
                    errorMessage = error.localizedDescription
                    statusMessage = nil
                }
            } catch {
                authorizing = false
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
