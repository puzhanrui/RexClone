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

    /// 是否点在配置中心入口站点（豆儿「设置」/ 唐三「配置中心」）：
    /// 这类站点直接打开源默认入口页（豆儿 /homepage 选项页、唐三 /website 配置中心）。
    private var isConfigEntry: Bool {
        site.id == bundle.configCenterSiteID
    }

    /// 其他站点：在源自己的 /website 站点管理页里用 key 定位到该站点并点开源自带的设置弹窗。
    /// 源的站点 key 统一带 `nodejs_` 前缀，而解析出的站点 id 可能带/不带，这里都作为候选。
    private var autoOpenKeys: [String] {
        guard !isConfigEntry else { return [] }
        let raw = site.id.hasPrefix("nodejs_") ? String(site.id.dropFirst("nodejs_".count)) : site.id
        var keys: [String] = []
        for candidate in [site.id, "nodejs_\(raw)", raw] where !candidate.isEmpty && !keys.contains(candidate) {
            keys.append(candidate)
        }
        return keys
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
                        CatSourceNodeWebView(url: url, autoOpenKeys: autoOpenKeys)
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
                        .background(Capsule().fill(RexTheme.surfaceStyle(0.85)))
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
            let targetPath: String? = isConfigEntry ? nil : "/website"
            let url = try await CatSourceNodeRuntime.shared.pageURL(
                sourceKey: sourceKey,
                script: bundle.sourceScript,
                page: targetPath
            )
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
    let autoOpenKeys: [String]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let userScript = WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        config.userContentController.addUserScript(userScript)

        context.coordinator.autoOpenKeys = autoOpenKeys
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
        context.coordinator.autoOpenKeys = autoOpenKeys
        if context.coordinator.currentURL != url {
            context.coordinator.currentURL = url
            context.coordinator.didAutoOpen = false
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
        var autoOpenKeys: [String] = []
        var didAutoOpen = false

        /// 站点设置页加载完成后，自动切到源自己的「设置」标签并点开对应站点的编辑弹窗，
        /// 弹窗里的字段、保存逻辑、扫码登录全部仍是源自己的实现。
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !didAutoOpen, !autoOpenKeys.isEmpty else { return }
            guard let path = webView.url?.path, path == "/website" || path.hasPrefix("/website/") else { return }
            didAutoOpen = true
            let data = (try? JSONSerialization.data(withJSONObject: autoOpenKeys)) ?? Data("[]".utf8)
            let keysJSON = String(data: data, encoding: .utf8) ?? "[]"
            webView.evaluateJavaScript(Self.autoOpenScript(keysJSON: keysJSON), completionHandler: nil)
        }

        private static func autoOpenScript(keysJSON: String) -> String {
            #"""
            (function () {
              if (window.__rexAutoSiteDone) { return; }
              var keys = __REX_KEYS__;
              var started = Date.now();
              function findRow() {
                for (var i = 0; i < keys.length; i++) {
                  var row = document.querySelector('tr[data-row-key="' + keys[i] + '"]');
                  if (row) { return row; }
                }
                return null;
              }
              function tick() {
                if (window.__rexAutoSiteDone) { return; }
                if (Date.now() - started > 30000) { return; }
                var wraps = document.querySelectorAll('.ant-modal-wrap');
                for (var w = 0; w < wraps.length; w++) {
                  if (wraps[w].offsetParent !== null) { return; }
                }
                var row = findRow();
                if (!row) {
                  var tabs = document.querySelectorAll('button');
                  for (var i = 0; i < tabs.length; i++) {
                    var label = (tabs[i].innerText || '').trim();
                    var cls = String(tabs[i].className || '');
                    if (label === '设置' && cls.indexOf('active') === -1) { tabs[i].click(); break; }
                  }
                  setTimeout(tick, 350);
                  return;
                }
                var edit = row.querySelector('button[aria-label^="编辑"]');
                if (!edit) {
                  var buttons = row.querySelectorAll('button');
                  for (var j = 0; j < buttons.length; j++) {
                    var aria = buttons[j].getAttribute('aria-label') || '';
                    if (aria.indexOf('编辑') !== -1 || aria.indexOf('设置') !== -1) { edit = buttons[j]; break; }
                  }
                }
                if (!edit) { edit = row; }
                window.__rexAutoSiteDone = true;
                try { edit.click(); } catch (e) {}
              }
              setTimeout(tick, 400);
            })();
            """#.replacingOccurrences(of: "__REX_KEYS__", with: keysJSON)
        }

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
            var top = keyWindow?.rexTopViewController
            while let presented = top?.presentedViewController { top = presented }
            return top
        }
    }
}
