import SwiftUI
import UIKit
import WebKit

/// 猫源自带配置页（不改写源内容）：
/// 通过内嵌 Node 运行源脚本，由源自己提供 /homepage（选项页）与 /website（通用配置）等页面，
/// 这里直接用 WKWebView 打开源自己的页面，页面里的按钮 / 表单 / 扫码登录全部走源自己的逻辑。
struct CatSourceNodePageView: View {
    let resource: RexResource
    let bundle: CatSourceBundle
    let site: CatSourceSite
    let sourceKey: String

    @Environment(\.presentationMode) private var presentationMode
    @State private var phase: Phase = .loading
    @State private var pageURL: URL?
    @State private var reloadToken = UUID()
    @State private var showFallback = false

    private enum Phase {
        case loading
        case ready
        case failed(String)
    }

    var body: some View {
        ZStack {
            RexPageBackground()

            VStack(spacing: 0) {
                CatSourceSheetHeader(title: site.name, trailing: "完成") {
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 8)

                switch phase {
                case .loading:
                    loadingView
                case .ready:
                    if let url = pageURL {
                        CatSourceNodeWebView(url: url)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .padding(.horizontal, 12)
                            .padding(.bottom, 12)
                    }
                case .failed(let message):
                    failedView(message)
                }
            }
        }
        .task(id: reloadToken) {
            await startNode()
        }
        .sheet(isPresented: $showFallback) {
            CatSourceConfigCenterView(resource: resource, bundle: bundle, site: site, sourceKey: sourceKey)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView()
            Text("正在启动猫源自带页面…")
                .font(.rex(15, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text("页面与配置项均来自猫源自身（/homepage、/website），首次启动需要加载源脚本，请稍候")
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 36)
            Spacer()
        }
    }

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(RexTheme.textTertiary)
            Text("猫源自带页面启动失败")
                .font(.rex(15.5, .semibold))
                .foregroundColor(RexTheme.textPrimary)
            Text(message)
                .font(.rex(12, .regular))
                .foregroundColor(RexTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
            HStack(spacing: 10) {
                Button {
                    reloadToken = UUID()
                } label: {
                    Text("重试")
                        .font(.rex(14, .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .frame(height: 40)
                        .background(Capsule().fill(RexTheme.accent))
                }
                .buttonStyle(RexPressStyle())

                Button {
                    showFallback = true
                } label: {
                    Text("内置配置（备用）")
                        .font(.rex(14, .semibold))
                        .foregroundColor(RexTheme.accent)
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(Capsule().fill(Color.white.opacity(0.85)))
                }
                .buttonStyle(RexPressStyle())
            }
            .padding(.top, 4)
            Spacer()
        }
    }

    private func startNode() async {
        await MainActor.run { phase = .loading }
        guard !bundle.sourceScript.isEmpty else {
            await MainActor.run { phase = .failed("猫源脚本为空") }
            return
        }
        do {
            let url = try await CatSourceNodeRuntime.shared.pageURL(sourceKey: sourceKey, script: bundle.sourceScript)
            await MainActor.run {
                pageURL = url
                phase = .ready
            }
        } catch {
            await MainActor.run {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

// MARK: - WKWebView（打开猫源自己监听的 127.0.0.1 页面）

private struct CatSourceNodeWebView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let userScript = WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        config.userContentController.addUserScript(userScript)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.load(URLRequest(url: url))
        context.coordinator.currentURL = url
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.currentURL != url {
            context.coordinator.currentURL = url
            uiView.load(URLRequest(url: url))
        }
    }

    /// 源首页（/homepage）的按钮通过 POST /homepage/open 请求宿主打开对应页面，
    /// 源会返回 { success, url }；这里把返回的 url 直接在 WebView 里打开，
    /// 效果等同于在猫源 App 里点击「通用配置 / 弹幕服务 / Apple Music」。
    private static let bridgeScript = #"""
    (function () {
      try {
        if (window.__rexNodeBridge) { return; }
        window.__rexNodeBridge = true;
        var origFetch = window.fetch;
        if (origFetch) {
          window.fetch = function (input, init) {
            return origFetch.apply(this, arguments).then(function (res) {
              try {
                var target = typeof input === 'string' ? input : ((input && input.url) || '');
                if (target.indexOf('/homepage/open') !== -1) {
                  res.clone().json().then(function (data) {
                    if (data && data.success && data.url) {
                      window.location.href = data.url;
                    }
                  }).catch(function () {});
                }
              } catch (e) {}
              return res;
            });
          };
        }
        window.open = function (url) {
          if (url) { window.location.href = url; }
          return null;
        };
      } catch (e) {}
    })();
    """#

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var currentURL: URL?

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url,
               let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
            topViewController()?.present(alert, animated: true)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
            topViewController()?.present(alert, animated: true)
        }

        private func topViewController() -> UIViewController? {
            let keyWindow = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }
            var top = keyWindow?.rootViewController
            while let presented = top?.presentedViewController { top = presented }
            return top
        }
    }
}
