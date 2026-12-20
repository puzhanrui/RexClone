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

        private var videoOutput: AVPlayerItemVideoOutput?
        private var detectionTimer: Timer?
        private var detectionStartedAt: CFTimeInterval = 0
        private var outputAttachedItem: AVPlayerItem?
        private weak var playerView: PlayerView?
        private var didDetectLetterbox = false
        private var sampledFrameCount = 0

        init(onReady: @escaping () -> Void, onFailure: @escaping () -> Void) {
            self.onReady = onReady
            self.onFailure = onFailure
        }

        func attach(player: AVQueuePlayer, template: AVPlayerItem, looper: AVPlayerLooper, view: PlayerView, url: URL) {
            self.player = player
            self.looper = looper
            self.view = view
            self.playerView = view

            observations.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
                guard player.timeControlStatus == .playing else { return }
                DispatchQueue.main.async {
                    self?.markReady()
                    self?.beginLetterboxDetection()
                }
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
        }

        // MARK: 去除视频内置上下黑边

        /// IMDb 预告片普遍把宽银幕画面烘焙进 16:9 画幅，上下各带约 10%~12% 黑边。
        /// 直接从正在播放的 AVPlayerItem 解码帧里取像素缓冲（不依赖二次网络抽帧），
        /// 分析黑边占比后放大播放层把黑边裁掉；解码拿不到帧时用常见比例兜底。
        private func beginLetterboxDetection() {
            guard !didFinish, !didDetectLetterbox, detectionTimer == nil else { return }
            let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            videoOutput = output
            detectionStartedAt = CACurrentMediaTime()

            let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
                self?.pollLetterboxFrame()
            }
            RunLoop.main.add(timer, forMode: .common)
            detectionTimer = timer

            // 兜底：3 秒仍没有可用解码帧（或始终没识别出黑边）时按常见宽银幕比例裁切
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                self?.finishDetectionWithFallbackIfNeeded()
            }
        }

        private func pollLetterboxFrame() {
            guard !didFinish, !didDetectLetterbox, let output = videoOutput, let player = player else { return }
            let elapsed = CACurrentMediaTime() - detectionStartedAt
            if elapsed > 6.0 {
                finishDetection(nil)
                return
            }
            guard let item = player.currentItem else { return }
            if outputAttachedItem !== item {
                if let old = outputAttachedItem { old.remove(output) }
                item.add(output)
                outputAttachedItem = item
                return
            }
            // 跳过片头可能存在的黑场淡入
            guard elapsed >= 0.55 else { return }
            let itemTime = output.itemTime(forHostTime: CACurrentMediaTime())
            guard output.hasNewPixelBuffer(forItemTime: itemTime),
                  let buffer = output.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) else { return }
            sampledFrameCount += 1
            if let fractions = Self.letterboxFractions(from: buffer) {
                finishDetection(fractions)
            }
        }

        private func finishDetectionWithFallbackIfNeeded() {
            guard !didFinish, !didDetectLetterbox else { return }
            // 解码帧已成功取到但一直没识别出对称黑边时继续等待到超时；完全拿不到帧则按常见比例兜底
            if sampledFrameCount == 0 {
                RexLog.warn(.app, "预告片黑边检测：3 秒内未取到解码帧，按 12% 兜底裁切")
                finishDetection((0.12, 0.12))
            }
        }

        private func finishDetection(_ fractions: (top: CGFloat, bottom: CGFloat)?) {
            guard !didDetectLetterbox else { return }
            didDetectLetterbox = true
            detectionTimer?.invalidate()
            detectionTimer = nil
            if let output = videoOutput, let item = outputAttachedItem {
                item.remove(output)
            }
            videoOutput = nil
            outputAttachedItem = nil
            if let fractions = fractions {
                RexLog.info(.app, "预告片黑边检测：上 \(Int((fractions.top * 100).rounded()))% 下 \(Int((fractions.bottom * 100).rounded()))%，放大裁切")
                applyLetterbox(fractions)
            } else {
                RexLog.info(.app, "预告片黑边检测：未检测到对称黑边，保持原比例")
            }
        }

        private func applyLetterbox(_ fractions: (top: CGFloat, bottom: CGFloat)) {
            guard !didFinish, let view = playerView else { return }
            let visible = 1 - fractions.top - fractions.bottom
            guard visible > 0.35 else { return }
            let zoom = 1 / visible
            guard zoom > 1.03 else { return }
            let layer = view.playerLayer
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.25)
            layer.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
            CATransaction.commit()
        }

        /// 直接从 32BGRA 像素缓冲逐行采样，返回上下黑边占画面高度的比例；不是对称黑边则返回 nil
        private static func letterboxFractions(from pixelBuffer: CVPixelBuffer) -> (top: CGFloat, bottom: CGFloat)? {
            guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA else { return nil }
            CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            let width = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)
            let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
            guard width > 32, height > 32, let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
            let basePtr = base.assumingMemoryBound(to: UInt8.self)

            let sampleRows = min(108, max(24, height / 4))
            var rowAvg = [Int](repeating: 0, count: sampleRows)
            var rowMax = [Int](repeating: 0, count: sampleRows)
            let x0 = width / 4
            let x1 = width - x0
            let stepX = max(1, (x1 - x0) / 48)
            for i in 0..<sampleRows {
                let y = min(height - 1, Int((Double(i) * Double(height - 1) / Double(sampleRows - 1)).rounded()))
                let rowPtr = basePtr + y * bytesPerRow
                var sum = 0
                var mx = 0
                var count = 0
                var x = x0
                while x < x1 {
                    let p = rowPtr + x * 4
                    let b = Int(p[0])
                    let g = Int(p[1])
                    let r = Int(p[2])
                    sum += b + g + r
                    mx = max(mx, max(b, max(g, r)))
                    count += 3
                    x += stepX
                }
                rowAvg[i] = sum / max(1, count)
                rowMax[i] = mx
            }
            func isBlack(_ i: Int) -> Bool {
                rowAvg[i] < 14 && rowMax[i] < 40
            }

            var top = 0
            while top < sampleRows && isBlack(top) { top += 1 }
            var bottom = 0
            while bottom < sampleRows - top && isBlack(sampleRows - 1 - bottom) { bottom += 1 }
            let topFraction = CGFloat(top) / CGFloat(sampleRows)
            let bottomFraction = CGFloat(bottom) / CGFloat(sampleRows)
            guard top >= 2, bottom >= 2 else { return nil }
            guard abs(topFraction - bottomFraction) <= 0.05 else { return nil }
            guard topFraction + bottomFraction <= 0.7 else { return nil }
            if top + 1 < sampleRows {
                guard rowAvg[top + 1] >= 16 || rowMax[top + 1] >= 42 else { return nil }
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
            detectionTimer?.invalidate()
            detectionTimer = nil
            if let output = videoOutput, let item = outputAttachedItem {
                item.remove(output)
            }
            videoOutput = nil
            outputAttachedItem = nil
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
            playerView = nil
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
