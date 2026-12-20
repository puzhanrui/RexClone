import SwiftUI
import UIKit
import AVFoundation
import WebKit

/// 发现页轮播的静音预告片承载视图。
/// 优先用 AVPlayer 播放 IMDb 的 MP4 直链（静音、循环、铺满屏幕，不依赖 YouTube），
/// 直链不可用时再回退到内嵌 YouTube / Vimeo 播放器。
struct RexHeroTrailerView: View {
    let trailer: RexHeroTrailer
    let onReady: () -> Void
    let onFailure: () -> Void

    @State private var directFailed = false

    var body: some View {
        Group {
            if let mp4 = trailer.mp4URL, !directFailed {
                RexHeroDirectTrailerView(
                    url: mp4,
                    onReady: onReady,
                    onFailure: {
                        if trailer.hasEmbed {
                            withAnimation(.easeInOut(duration: 0.25)) { directFailed = true }
                        } else {
                            onFailure()
                        }
                    }
                )
            } else if trailer.hasEmbed {
                RexHeroEmbedTrailerView(trailer: trailer, onReady: onReady, onFailure: onFailure)
            } else {
                Color.clear.onAppear { onFailure() }
            }
        }
    }
}

// MARK: - 直链 MP4 播放（AVPlayerLayer）

private struct RexHeroDirectTrailerView: UIViewRepresentable {
    let url: URL
    let onReady: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onReady: onReady, onFailure: onFailure)
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .clear
        view.alpha = 0
        view.playerLayer.videoGravity = .resizeAspectFill

        let template = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        player.actionAtItemEnd = .advance
        player.preventsDisplaySleepDuringVideoPlayback = false
        let looper = AVPlayerLooper(player: player, templateItem: template)
        view.playerLayer.player = player
        context.coordinator.attach(player: player, template: template, looper: looper, view: view, url: url)
        player.play()
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: Coordinator) {
        coordinator.teardown()
        uiView.playerLayer.player = nil
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    final class Coordinator: NSObject {
        private let onReady: () -> Void
        private let onFailure: () -> Void
        private weak var view: PlayerView?
        private var player: AVQueuePlayer?
        private var looper: AVPlayerLooper?
        private var observations: [NSKeyValueObservation] = []
        private var failedObserver: NSObjectProtocol?
        private var didReady = false
        private var didFinish = false

        init(onReady: @escaping () -> Void, onFailure: @escaping () -> Void) {
            self.onReady = onReady
            self.onFailure = onFailure
        }

        func attach(player: AVQueuePlayer, template: AVPlayerItem, looper: AVPlayerLooper, view: PlayerView, url: URL) {
            self.player = player
            self.looper = looper
            self.view = view

            observations.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
                guard player.timeControlStatus == .playing else { return }
                DispatchQueue.main.async { self?.markReady() }
            })
            observations.append(template.observe(\.status, options: [.new]) { [weak self] item, _ in
                guard item.status == .failed else { return }
                DispatchQueue.main.async { self?.markFailure() }
            })
            failedObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemFailedToPlayToEndTime,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.markFailure()
            }
            detectAndCropLetterbox(url: url)
        }

        // MARK: 去除视频内置上下黑边

        /// 部分 IMDb 预告片在画面里烘焙了上下黑边（宽银幕影片放进 16:9 画幅）。
        /// 抽一帧分析上下黑行占比，按比例放大播放层把黑边裁掉，避免竖屏铺满时顶部出现黑条。
        private func detectAndCropLetterbox(url: URL) {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let asset = AVURLAsset(url: url)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 240, height: 240)
                generator.requestedTimeToleranceBefore = CMTime(seconds: 1, preferredTimescale: 600)
                generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
                var fractions: (top: CGFloat, bottom: CGFloat)?
                for seconds in [1.5, 4.0, 8.0] {
                    let time = CMTime(seconds: seconds, preferredTimescale: 600)
                    guard let image = try? generator.copyCGImage(at: time, actualTime: nil) else { continue }
                    if let detected = Self.letterboxFractions(from: image) {
                        fractions = detected
                        break
                    }
                }
                DispatchQueue.main.async { [weak self] in
                    self?.applyLetterbox(fractions)
                }
            }
        }

        private func applyLetterbox(_ fractions: (top: CGFloat, bottom: CGFloat)?) {
            guard !didFinish, let fractions = fractions, let view = view else { return }
            let visible = 1 - fractions.top - fractions.bottom
            guard visible > 0.4 else { return }
            let zoom = 1 / visible
            guard zoom > 1.03 else { return }
            let layer = view.playerLayer
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.25)
            layer.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
            CATransaction.commit()
        }

        /// 从单帧图片采样上下边缘的连续近黑行，返回上下黑边占画面高度的比例；不是对称黑边则返回 nil
        private static func letterboxFractions(from image: CGImage) -> (top: CGFloat, bottom: CGFloat)? {
            let sampleWidth = 48
            let ratio = CGFloat(image.height) / max(1, CGFloat(image.width))
            let sampleHeight = max(12, Int((CGFloat(sampleWidth) * ratio).rounded()))
            var pixels = [UInt8](repeating: 0, count: sampleWidth * sampleHeight * 4)
            guard let context = CGContext(
                data: &pixels,
                width: sampleWidth,
                height: sampleHeight,
                bitsPerComponent: 8,
                bytesPerRow: sampleWidth * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight))

            func rowStats(_ row: Int) -> (avg: Int, maxValue: Int) {
                var sum = 0
                var maxValue = 0
                let x0 = sampleWidth / 4
                let x1 = sampleWidth - x0
                for x in x0..<x1 {
                    let idx = (row * sampleWidth + x) * 4
                    let r = Int(pixels[idx])
                    let g = Int(pixels[idx + 1])
                    let b = Int(pixels[idx + 2])
                    sum += r + g + b
                    maxValue = max(maxValue, max(r, max(g, b)))
                }
                return (sum / max(1, (x1 - x0) * 3), maxValue)
            }
            func isBlack(_ row: Int) -> Bool {
                let stats = rowStats(row)
                return stats.avg < 12 && stats.maxValue < 34
            }

            var top = 0
            while top < sampleHeight && isBlack(top) { top += 1 }
            var bottom = 0
            while bottom < sampleHeight - top && isBlack(sampleHeight - 1 - bottom) { bottom += 1 }
            let topFraction = CGFloat(top) / CGFloat(sampleHeight)
            let bottomFraction = CGFloat(bottom) / CGFloat(sampleHeight)
            // 只处理上下都存在的宽银幕黑边，且两边大致对称、总占比合理
            guard top >= 2, bottom >= 2 else { return nil }
            guard abs(topFraction - bottomFraction) <= 0.04 else { return nil }
            guard topFraction + bottomFraction <= 0.56 else { return nil }
            // 黑边内侧第一行必须有实际画面内容，避免把暗场景误判成黑边
            if top + 1 < sampleHeight {
                let inside = rowStats(top + 1)
                guard inside.avg >= 16 || inside.maxValue >= 42 else { return nil }
            }
            return (topFraction, bottomFraction)
        }

        private func markReady() {
            guard !didFinish, !didReady else { return }
            didReady = true
            if let view = view {
                UIView.animate(withDuration: 0.6) { view.alpha = 1 }
            }
            onReady()
        }

        private func markFailure() {
            guard !didFinish, !didReady else { return }
            didFinish = true
            onFailure()
        }

        func teardown() {
            didFinish = true
            observations.forEach { $0.invalidate() }
            observations.removeAll()
            if let failedObserver = failedObserver {
                NotificationCenter.default.removeObserver(failedObserver)
            }
            failedObserver = nil
            player?.pause()
            looper?.disableLooping()
            looper = nil
            player = nil
            view = nil
        }
    }
}

// MARK: - 内嵌 YouTube / Vimeo（回退方案）

private struct RexHeroEmbedTrailerView: UIViewRepresentable {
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
