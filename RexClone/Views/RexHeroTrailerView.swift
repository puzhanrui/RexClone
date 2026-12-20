import SwiftUI
import WebKit

/// 发现页轮播的静音预告片承载视图：内嵌 YouTube / Vimeo 播放器，自动播放、静音、循环、无控制条。
/// 只有真正开始播放后才淡入；加载/播放失败会回调 onFailure，由上层撤掉遮罩回退到静态大图。
struct RexHeroTrailerView: UIViewRepresentable {
    let trailer: RexHeroTrailer
    let onReady: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(trailer: trailer, onReady: onReady, onFailure: onFailure)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator, name: "rexTrailer")

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.alpha = 0
        context.coordinator.webView = web

        guard let embedURL = trailer.embedURL else {
            DispatchQueue.main.async { onFailure() }
            return web
        }
        let isYouTube = trailer.site.lowercased() == "youtube"
        let html = isYouTube
            ? Self.youtubeHTML(videoID: trailer.key)
            : Self.iframeHTML(embedURL: embedURL.absoluteString)
        web.loadHTMLString(html, baseURL: URL(string: "https://www.youtube.com"))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "rexTrailer")
        uiView.loadHTMLString("", baseURL: nil)
    }

    private static func youtubeHTML(videoID: String) -> String {
        let safeID = videoID.replacingOccurrences(of: "'", with: "")
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>
        html, body { margin:0; padding:0; width:100%; height:100%; background:transparent; overflow:hidden; }
        #player { position:absolute; top:0; left:0; width:100%; height:100%; }
        #player iframe { width:100% !important; height:100% !important; border:0; }
        </style>
        </head>
        <body>
        <div id="player"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        function rexNotify(value) {
          try {
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.rexTrailer) {
              window.webkit.messageHandlers.rexTrailer.postMessage(value);
            }
          } catch (e) {}
        }
        var rexPlayer = null;
        function onYouTubeIframeAPIReady() {
          rexPlayer = new YT.Player('player', {
            width: '100%',
            height: '100%',
            videoId: '\(safeID)',
            playerVars: {
              autoplay: 1,
              mute: 1,
              controls: 0,
              loop: 1,
              playlist: '\(safeID)',
              playsinline: 1,
              modestbranding: 1,
              rel: 0,
              iv_load_policy: 3,
              disablekb: 1,
              fs: 0,
              enablejsapi: 1
            },
            events: {
              onReady: function(e) {
                try { e.target.mute(); e.target.setVolume(0); e.target.playVideo(); } catch (err) {}
              },
              onStateChange: function(e) {
                if (e.data === 1) { rexNotify('ready'); }
              },
              onError: function(e) { rexNotify('error'); }
            }
          });
        }
        window.onerror = function() { rexNotify('error'); };
        </script>
        </body>
        </html>
        """
    }

    private static func iframeHTML(embedURL: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>
        html, body { margin:0; padding:0; width:100%; height:100%; background:transparent; overflow:hidden; }
        iframe { position:absolute; top:0; left:0; width:100%; height:100%; border:0; pointer-events:none; }
        </style>
        </head>
        <body>
        <iframe src="\(embedURL)" allow="autoplay; encrypted-media; picture-in-picture" allowfullscreen playsinline></iframe>
        </body>
        </html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let trailer: RexHeroTrailer
        let onReady: () -> Void
        let onFailure: () -> Void
        weak var webView: WKWebView?
        private var finished = false

        init(trailer: RexHeroTrailer, onReady: @escaping () -> Void, onFailure: @escaping () -> Void) {
            self.trailer = trailer
            self.onReady = onReady
            self.onFailure = onFailure
        }

        private var expectsPlayerCallback: Bool {
            trailer.site.lowercased() == "youtube"
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "rexTrailer" else { return }
            let value = (message.body as? String) ?? ""
            if value == "ready" {
                markReady()
            } else if value == "error" {
                markFailure()
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // YouTube 等 IFrame API 回调真正开始播放后再淡入；Vimeo 等直接在页面加载完淡入
            if !expectsPlayerCallback { markReady() }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            markFailure()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            markFailure()
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            markFailure()
        }

        private func markReady() {
            guard !finished else { return }
            finished = true
            DispatchQueue.main.async {
                guard let webView = self.webView else { return }
                UIView.animate(withDuration: 0.65) { webView.alpha = 1 }
                self.onReady()
            }
        }

        private func markFailure() {
            guard !finished else { return }
            finished = true
            DispatchQueue.main.async { self.onFailure() }
        }
    }
}
