import SwiftUI
import Combine
import AVFoundation
import AVKit
import UIKit
import Photos

// MARK: - AirPlay 投屏按钮

private struct AirPlayRouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = true
        view.tintColor = .white
        view.activeTintColor = .white
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - 画中画控制

final class PlayerSurfaceController: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    weak var playerLayer: AVPlayerLayer?
    private var pipController: AVPictureInPictureController?

    @Published var isPiPActive = false
    @Published var isPiPSupported = false

    func attach(layer: AVPlayerLayer) {
        if playerLayer === layer, pipController != nil { return }
        playerLayer = layer
        let supported = AVPictureInPictureController.isPictureInPictureSupported()
        if supported, pipController == nil {
            let controller = AVPictureInPictureController(playerLayer: layer)
            controller?.delegate = self
            pipController = controller
        }
        DispatchQueue.main.async {
            if self.isPiPSupported != supported {
                self.isPiPSupported = supported
            }
        }
    }

    func updateAutoStart(_ enabled: Bool) {
        pipController?.canStartPictureInPictureAutomaticallyFromInline = enabled
    }

    func toggle() {
        guard let controller = pipController else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        }
    }

    func stop() {
        guard let controller = pipController, controller.isPictureInPictureActive else { return }
        controller.stopPictureInPicture()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isPiPActive = true }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isPiPActive = false }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async { self.isPiPActive = false }
    }
}

// MARK: - 播放画面层

private final class PlayerSurfaceUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct PlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    let fitMode: Int
    let controller: PlayerSurfaceController

    private func gravity() -> AVLayerVideoGravity {
        switch fitMode {
        case 1: return .resizeAspectFill
        case 2: return .resize
        default: return .resizeAspect
        }
    }

    func makeUIView(context: Context) -> PlayerSurfaceUIView {
        let view = PlayerSurfaceUIView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = gravity()
        view.playerLayer.player = player
        controller.attach(layer: view.playerLayer)
        return view
    }

    func updateUIView(_ uiView: PlayerSurfaceUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = gravity()
    }
}

// MARK: - 手势层（UIKit 手势，避免 SwiftUI 手势互相抢）

private enum PlayerPanMode: Equatable {
    case none
    case seek
    case brightness
    case volume
}

private struct PlayerGestureOverlay: UIViewRepresentable {
    var onSingleTap: () -> Void
    var onDoubleTap: (CGPoint, CGSize) -> Void
    var onPanBegan: (CGPoint, CGSize) -> Void
    var onPanChanged: (CGPoint, CGPoint, CGSize) -> Void
    var onPanEnded: () -> Void
    var onPinch: () -> Void
    var onLongPress: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        let coordinator = context.coordinator

        let single = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleSingle(_:)))
        let double = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleDouble(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)

        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = coordinator

        let pinch = UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.handlePinch(_:)))
        let press = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        press.minimumPressDuration = 0.45
        press.delegate = coordinator

        [single, double, pan, pinch, press].forEach { view.addGestureRecognizer($0) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: PlayerGestureOverlay
        private var longPressActive = false

        init(_ parent: PlayerGestureOverlay) {
            self.parent = parent
        }

        @objc func handleSingle(_ gesture: UITapGestureRecognizer) {
            parent.onSingleTap()
        }

        @objc func handleDouble(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            parent.onDoubleTap(gesture.location(in: view), view.bounds.size)
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard !longPressActive, let view = gesture.view else { return }
            let translation = gesture.translation(in: view)
            let location = gesture.location(in: view)
            let size = view.bounds.size
            switch gesture.state {
            case .began:
                parent.onPanBegan(location, size)
            case .changed:
                parent.onPanChanged(translation, location, size)
            case .ended, .cancelled, .failed:
                parent.onPanEnded()
            default:
                break
            }
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .ended {
                parent.onPinch()
            }
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began:
                longPressActive = true
                parent.onLongPress(true)
            case .ended, .cancelled, .failed:
                if longPressActive {
                    longPressActive = false
                    parent.onLongPress(false)
                }
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
    }
}

// MARK: - 拖动进度预览

private final class RexPreviewLoader: ObservableObject {
    @Published var image: UIImage?
    private var work: DispatchWorkItem?
    private var token = 0

    func request(asset: AVAsset, time: Double) {
        work?.cancel()
        token += 1
        let current = token
        let item = DispatchWorkItem { [weak self] in
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 320, height: 180)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.6, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.6, preferredTimescale: 600)
            let cg = try? generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
            guard let cgImage = cg else { return }
            let image = UIImage(cgImage: cgImage)
            DispatchQueue.main.async {
                guard let self = self, self.token == current else { return }
                self.image = image
            }
        }
        work = item
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.07, execute: item)
    }

    func clear() {
        work?.cancel()
        work = nil
        token += 1
        image = nil
    }
}

// MARK: - 进度条

private struct PlayerProgressBar: View {
    let value: Double
    let duration: Double
    let buffered: Double
    let onEditingChanged: (Bool, Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let ratio = duration > 0 ? max(0, min(1, value / duration)) : 0
            let bufferRatio = duration > 0 ? max(0, min(1, buffered / duration)) : 0
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.24))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.white.opacity(0.46))
                    .frame(width: width * CGFloat(bufferRatio), height: 4)
                Capsule()
                    .fill(Color.white)
                    .frame(width: width * CGFloat(ratio), height: 4)
                Circle()
                    .fill(Color.white)
                    .frame(width: 13, height: 13)
                    .shadow(color: Color.black.opacity(0.45), radius: 3, x: 0, y: 1)
                    .offset(x: max(0, min(width - 13, width * CGFloat(ratio) - 6.5)))
            }
            .frame(width: width, height: 30)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratioX = max(0, min(1, Double(value.location.x / width)))
                        onEditingChanged(true, ratioX * max(duration, 0))
                    }
                    .onEnded { value in
                        let ratioX = max(0, min(1, Double(value.location.x / width)))
                        onEditingChanged(false, ratioX * max(duration, 0))
                    }
            )
        }
        .frame(height: 30)
    }
}

// MARK: - HUD

private enum PlayerHud {
    case seek(target: Double, delta: Double)
    case brightness(Double)
    case volume(Double)
    case rate(Float)
    case fit(String)
    case text(String)
}

// MARK: - 播放器

/// 监听 AVPlayerItem 状态：加载失败时主动上报，避免只看到转圈没有任何提示
private final class RexPlayerItemMonitor: ObservableObject {
    private var statusObservation: NSKeyValueObservation?
    private var onFailed: ((String, Error?) -> Void)?

    func observe(_ item: AVPlayerItem, onFailed: @escaping (String, Error?) -> Void) {
        statusObservation?.invalidate()
        self.onFailed = onFailed
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            let message = observed.error?.localizedDescription ?? "视频加载失败"
            let error = observed.error
            DispatchQueue.main.async { self?.onFailed?(message, error) }
        }
    }

    func clear() {
        statusObservation?.invalidate()
        statusObservation = nil
        onFailed = nil
    }
}

struct PlayerView: View {
    let spec: RexPlayerSpec

    @EnvironmentObject private var router: RexRouter
    @ObservedObject private var settings = RexPlayerSettings.shared
    @StateObject private var surface = PlayerSurfaceController()
    @StateObject private var previewLoader = RexPreviewLoader()

    init(spec: RexPlayerSpec) {
        self.spec = spec
    }

    init(urlString: String, title: String, headers: [String: String] = [:], hit: CatSourceHit? = nil, episodes: [CatSourceEpisode] = [], episodeIndex: Int? = nil) {
        var episodeName: String? = nil
        if let idx = episodeIndex, episodes.indices.contains(idx) {
            episodeName = episodes[idx].name
        }
        self.spec = RexPlayerSpec(
            url: urlString,
            title: title,
            mediaTitle: hit?.title,
            headers: headers,
            episodeName: episodeName,
            episodeIndex: episodeIndex,
            sourceName: hit?.sourceName,
            hit: hit,
            episodes: episodes
        )
    }

    private var urlString: String { spec.url }
    private var title: String { spec.title }
    private var headers: [String: String] { activeHeaders }
    private var hit: CatSourceHit? { spec.hit }
    private var episodes: [CatSourceEpisode] { episodeList.isEmpty ? spec.episodes : episodeList }
    private var episodeIndex: Int? { spec.episodeIndex }

    @State private var player: AVPlayer?
    @State private var currentIndex: Int?
    @State private var currentTitle: String = ""
    @State private var loadFailed = false
    @State private var failureMessage: String?
    @State private var activeHeaders: [String: String] = [:]
    @State private var activeReplay: RexReplayDescriptor?
    @State private var isResolvingStream = false
    @State private var loadToken = UUID()
    @State private var stallSince: Date?
    @State private var stallBufferedSnapshot: Double = 0
    @State private var autoRecoverAttempts = 0
    @StateObject private var itemMonitor = RexPlayerItemMonitor()
    @State private var isResolvingEpisode = false
    /// 播放页补全的剧集列表（猫源网盘/采集资源进来时可能为空，按 replay 自动补全）
    @State private var episodeList: [CatSourceEpisode] = []
    @State private var resourceEpisodes: [CatSourceResourceEpisode] = []
    @State private var isFetchingEpisodes = false

    @State private var controlsVisible = true
    @State private var lastInteraction = Date()
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var bufferedTime: Double = 0
    @State private var isPlaying = false
    @State private var isBuffering = false
    @State private var isSeeking = false
    @State private var rate: Float = 1.0
    @State private var showEpisodes = false
    @State private var showSpeed = false
    @State private var showSubtitles = false
    @State private var subtitleOptions: [AVMediaSelectionOption] = []
    @State private var subtitleGroup: AVMediaSelectionGroup?
    @State private var selectedSubtitleID: String?
    @State private var didLoadSubtitleOptions = false
    @State private var isLocked = false
    @State private var timeObserver: Any?
    @State private var didSetup = false
    @State private var currentStreamURL: String = ""
    @State private var lastSavedPosition: Double = -1
    @State private var notice: String?
    @State private var sourceInfoText: String?
    @State private var didShowSourceInfo = false
    @State private var didLogReady = false
    @State private var probeToken = UUID()

    // 弹幕
    @State private var danmakuComments: [RexDanmakuComment] = []
    @State private var danmakuVisibleComments: [RexDanmakuComment] = []
    @State private var danmakuLoading = false
    @State private var danmakuFailedMessage: String?
    @State private var danmakuAnchor = Date()
    @State private var danmakuTask: Task<Void, Never>?
    @State private var showDanmakuSettings = false
    @State private var showDanmakuSources = false
    @State private var danmakuSourceLabel = ""
    @State private var danmakuEpisodeTitle = ""

    @State private var hud: PlayerHud?
    @State private var hudToken = UUID()
    @State private var isScrubbing = false
    @State private var scrubTime: Double = 0
    @State private var isLongPressing = false
    @State private var panMode: PlayerPanMode = .none
    @State private var panStartTime: Double = 0
    @State private var panStartValue: Double = 0
    @State private var panTargetTime: Double = 0

    @State private var preloadedURL = ""
    @State private var preloadedAsset: AVURLAsset?
    @State private var brightnessBeforePlayer: CGFloat = 0.6
    @State private var wasPlayingBeforeBackground = false

    private let speedOptions: [Float] = RexPlayerSettings.speedValues

    private var hasEpisodes: Bool { episodes.count > 1 }
    private var hasNextEpisode: Bool {
        guard let index = currentIndex else { return false }
        return index + 1 < episodes.count
    }
    private var hasPreviousEpisode: Bool {
        guard let index = currentIndex else { return false }
        return index > 0
    }

    private var displayedTime: Double {
        isScrubbing ? scrubTime : currentTime
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let activePlayer = player {
                PlayerSurfaceView(player: activePlayer, fitMode: settings.fitMode, controller: surface)
                    .ignoresSafeArea()
            }

            if settings.danmakuEnabled, !danmakuVisibleComments.isEmpty, !isLocked, player != nil, !loadFailed {
                RexDanmakuOverlay(
                    comments: danmakuVisibleComments,
                    baseTime: displayedTime,
                    anchorDate: danmakuAnchor,
                    isPlaying: isPlaying && !isSeeking && !isScrubbing,
                    rate: Double(rate),
                    opacity: settings.danmakuOpacity,
                    fontSize: settings.danmakuFontSize,
                    areaFraction: settings.danmakuAreaFraction,
                    speedFactor: settings.danmakuSpeedFactor,
                    density: settings.danmakuDensityFraction,
                    delay: settings.danmakuDelay,
                    topInset: 36,
                    bottomInset: 58
                )
                .ignoresSafeArea()
            }

            if player != nil && !loadFailed {
                PlayerGestureOverlay(
                    onSingleTap: handleSingleTap,
                    onDoubleTap: handleDoubleTap,
                    onPanBegan: handlePanBegan,
                    onPanChanged: handlePanChanged,
                    onPanEnded: handlePanEnded,
                    onPinch: handlePinch,
                    onLongPress: handleLongPress
                )
                .ignoresSafeArea()
            }

            if loadFailed {
                failureOverlay
            } else if player == nil || isResolvingStream {
                loadingOverlay
            }

            if let info = sourceInfoText, !isLocked, !info.isEmpty {
                VStack {
                    HStack {
                        Text(info)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 58)
                    Spacer()
                }
                .transition(.opacity)
            }

            if let activeHud = hud {
                hudOverlay(activeHud)
            }

            if isLocked {
                lockedOverlay
            } else if controlsVisible && !showDanmakuSettings {
                controlsOverlay
                    .transition(.opacity)
            }

            if showEpisodes {
                episodePanel
            }
            if showSpeed {
                speedPanel
            }
            if showSubtitles {
                subtitlePanel
            }
            if showDanmakuSettings {
                let isLandscapePanel = UIScreen.main.bounds.width > UIScreen.main.bounds.height
                danmakuSettingsPanel
                    .transition((isLandscapePanel
                                 ? AnyTransition.move(edge: .trailing)
                                 : AnyTransition.move(edge: .bottom)).combined(with: .opacity))
                    .zIndex(30)
            }

            if let notice = notice {
                noticeOverlay(notice)
            }
        }
        .onAppear {
            RexHomeIndicatorState.shared.setPlayerActive(true)
            syncHomeIndicator()
            OrientationManager.shared.enterPlayer(followDevice: settings.followDeviceRotation)
            if !didSetup {
                didSetup = true
                setup()
            }
        }
        .onDisappear {
            RexHomeIndicatorState.shared.setPlayerActive(false)
            persistProgress(force: true)
            removeTimeObserver()
            danmakuTask?.cancel()
            player?.pause()
            surface.stop()
            if settings.adjustBrightness {
                UIScreen.main.brightness = brightnessBeforePlayer
            }
            OrientationManager.shared.exitPlayer()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            persistProgress(force: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            wasPlayingBeforeBackground = isPlaying
            if !settings.backgroundAudio && !settings.autoPiP && !surface.isPiPActive {
                player?.pause()
                isPlaying = false
                persistProgress(force: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if settings.autoResume && wasPlayingBeforeBackground {
                wasPlayingBeforeBackground = false
                if let p = player, p.timeControlStatus == .paused, !loadFailed {
                    p.playImmediately(atRate: rate)
                    isPlaying = true
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem,
                  item === player?.currentItem else { return }
            if settings.autoNextEpisode, let index = currentIndex, index + 1 < episodes.count {
                selectEpisode(index + 1)
            } else {
                if duration > 0.5 { currentTime = duration }
                persistProgress(force: true)
                isPlaying = false
                showControls()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem,
                  item === player?.currentItem else { return }
            showNotice("播放中断，请检查网络")
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            playbackWatchdogTick()
        }
        .onChange(of: settings.danmakuEnabled) { enabled in
            if enabled {
                if danmakuVisibleComments.isEmpty { reloadDanmaku(announce: true) }
            } else {
                danmakuTask?.cancel()
                danmakuLoading = false
            }
        }
        .onChange(of: settings.danmakuShowScroll) { _ in rebuildDanmakuLayout() }
        .onChange(of: settings.danmakuShowTop) { _ in rebuildDanmakuLayout() }
        .onChange(of: settings.danmakuShowBottom) { _ in rebuildDanmakuLayout() }
        .onChange(of: controlsVisible) { _ in syncHomeIndicator() }
        .onChange(of: showDanmakuSettings) { _ in syncHomeIndicator() }
        .task(id: lastInteraction) {
            guard controlsVisible, isPlaying else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            let panelOpen = showEpisodes || showSpeed || showSubtitles
            if isPlaying && !isSeeking && !isScrubbing && !isLongPressing && !panelOpen && hud == nil && !isLocked {
                withAnimation(.easeInOut(duration: 0.2)) {
                    controlsVisible = false
                }
            }
        }
    }

    // MARK: - 覆盖层

    private var failureOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28))
                .foregroundColor(.white.opacity(0.75))
            Text(failureMessage ?? "无法播放该地址")
                .font(.rex(14.5, .semibold))
                .foregroundColor(.white.opacity(0.92))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 30)
            if canReplayFromSource {
                Text("片源地址可能已失效，可点「重新解析」刷新地址")
                    .font(.rex(12, .regular))
                    .foregroundColor(.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            HStack(spacing: 10) {
                if canReplayFromSource {
                    Button {
                        retryFromReplay()
                    } label: {
                        Text("重新解析")
                            .font(.rex(14, .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 38)
                            .background(Capsule().fill(Color.white.opacity(0.26)))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    retryLoad()
                } label: {
                    Text("重试")
                        .font(.rex(14, .semibold))
                        .foregroundColor(.black.opacity(0.86))
                        .padding(.horizontal, 20)
                        .frame(height: 38)
                        .background(Capsule().fill(Color.white.opacity(0.82)))
                }
                .buttonStyle(.plain)
                Button {
                    router.pop()
                } label: {
                    Text("返回")
                        .font(.rex(14, .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var loadingOverlay: some View {
        VStack(spacing: 10) {
            ProgressView().tint(.white)
            Text(isResolvingStream ? "正在解析播放地址…" : "正在加载…")
                .font(.rex(13.5, .medium))
                .foregroundColor(.white.opacity(0.8))
        }
    }

    private var canReplayFromSource: Bool {
        guard !spec.isLive else { return false }
        if activeReplay != nil { return true }
        if let idx = currentIndex ?? spec.episodeIndex, episodes.indices.contains(idx), episodes[idx].url.hasPrefix("catvod|"), spec.hit != nil {
            return true
        }
        return false
    }

    private var lockedOverlay: some View {
        VStack {
            HStack {
                Button {
                    unlock()
                } label: {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("解锁")
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Spacer()
        }
    }

    private func noticeOverlay(_ text: String) -> some View {
        VStack {
            Text(text)
                .font(.rex(13, .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(Capsule().fill(Color.black.opacity(0.72)))
                .padding(.top, 64)
            Spacer()
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private func hudOverlay(_ value: PlayerHud) -> some View {
        VStack {
            Spacer()
            hudContent(value)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.68))
                )
                .padding(.bottom, 96)
            Spacer()
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    @ViewBuilder
    private func hudContent(_ value: PlayerHud) -> some View {
        switch value {
        case .seek(let target, let delta):
            VStack(spacing: 8) {
                if settings.progressPreview, let image = previewLoader.image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 180, maxHeight: 102)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                Text(seekHudTitle(target: target, delta: delta))
                    .font(.system(size: 22, weight: .bold).monospacedDigit())
                    .foregroundColor(.white)
                Text("\(formatTime(target)) / \(formatTime(duration))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
            }
        case .brightness(let v):
            hudSliderContent(symbol: "sun.max.fill", title: "亮度", value: v)
        case .volume(let v):
            hudSliderContent(symbol: "speaker.wave.2.fill", title: "音量", value: v)
        case .rate(let v):
            Text(String(format: "%.1fx 快进中", v))
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
        case .fit(let text):
            Text(text)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
        case .text(let text):
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
        }
    }

    private func hudSliderContent(symbol: String, title: String, value: Double) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25)).frame(width: 120, height: 5)
                Capsule().fill(Color.white).frame(width: 120 * CGFloat(max(0, min(1, value))), height: 5)
            }
            Text("\(Int((max(0, min(1, value)) * 100).rounded()))%")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 38, alignment: .trailing)
        }
    }

    private func seekHudTitle(target: Double, delta: Double) -> String {
        let sign = delta >= 0 ? "+" : "-"
        return "\(sign)\(Int(abs(delta).rounded()))秒"
    }

    // MARK: - 控制层

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            centerControl
            Spacer(minLength: 0)
            bottomBar
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                router.pop()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
            .buttonStyle(.plain)

            Text(currentTitle.isEmpty ? title : currentTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.trailing, 4)

            Spacer(minLength: 0)

            if isResolvingEpisode {
                ProgressView().tint(.white)
            }

            if settings.snapshotButton {
                topIconButton("camera", label: "截图") {
                    showControls()
                    captureSnapshot()
                }
            }

            if canDownloadCurrent {
                topIconButton("arrow.down.circle", label: "下载") {
                    showControls()
                    enqueueDownload()
                }
            }

            if settings.pipButton && surface.isPiPSupported {
                topIconButton(surface.isPiPActive ? "pip.exit" : "pip.enter", label: "画中画") {
                    showControls()
                    surface.toggle()
                }
            }

            if settings.showRotateButton {
                topIconButton("rotate.right", label: "旋转屏幕") {
                    showControls()
                    OrientationManager.shared.toggleOrientation()
                }
            }

            topDanmakuButton

            ZStack {
                Circle().fill(Color.black.opacity(0.35)).frame(width: 36, height: 36)
                AirPlayRouteButton()
                    .frame(width: 23, height: 23)
            }
            .accessibilityLabel("AirPlay 投屏")
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    /// 顶部弹幕入口：开启时高亮，点击打开弹幕设置面板
    private var topDanmakuButton: some View {
        let enabled = settings.danmakuEnabled
        return Button {
            showControls()
            withAnimation(.easeOut(duration: 0.2)) { showDanmakuSettings = true }
        } label: {
            Text("弹")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(enabled ? Color(hex: 0xD6CBFF) : .white.opacity(0.9))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.black.opacity(0.35)))
                .overlay(
                    Circle()
                        .strokeBorder(Color(hex: 0xC7B6FF).opacity(enabled ? 0.5 : 0), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("弹幕设置")
    }

    private func topIconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var centerControl: some View {
        if isBuffering && isPlaying {
            ProgressView()
                .scaleEffect(1.3)
                .tint(.white)
        } else if loadFailed || player == nil {
            EmptyView()
        } else {
            HStack(spacing: 34) {
                if settings.seekButtons {
                    centerSeekButton(symbol: "gobackward", seconds: settings.backwardSeconds, label: "快退") {
                        skip(by: -settings.backwardSeconds)
                    }
                }
                Button {
                    togglePlay()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.black.opacity(0.4)))
                }
                .buttonStyle(.plain)
                if settings.seekButtons {
                    centerSeekButton(symbol: "goforward", seconds: settings.forwardSeconds, label: "快进") {
                        skip(by: settings.forwardSeconds)
                    }
                }
            }
        }
    }

    private func centerSeekButton(symbol: String, seconds: Double, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                Text("\(Int(seconds))秒")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
            }
            .frame(width: 58, height: 58)
            .background(Circle().fill(Color.black.opacity(0.3)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label)\(Int(seconds))秒")
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(formatTime(displayedTime))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.92))
                    .frame(minWidth: 44, alignment: .leading)

                PlayerProgressBar(
                    value: displayedTime,
                    duration: duration,
                    buffered: bufferedTime,
                    onEditingChanged: handleProgressEditing
                )

                Text(trailingTimeText)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.92))
                    .frame(minWidth: 44, alignment: .trailing)
            }

            HStack(spacing: 18) {
                bottomIconButton(isLocked ? "lock.fill" : "lock.open") {
                    lockScreen()
                }
                .accessibilityLabel("锁定屏幕")

                bottomIconButton(isPlaying ? "pause.fill" : "play.fill") {
                    togglePlay()
                }

                if hasPreviousEpisode && settings.nextEpisodeButton {
                    bottomIconButton("backward.end.fill") {
                        showControls()
                        if let index = currentIndex { selectEpisode(index - 1) }
                    }
                    .accessibilityLabel("上一集")
                }

                if hasNextEpisode && settings.nextEpisodeButton {
                    bottomIconButton("forward.end.fill") {
                        showControls()
                        if let index = currentIndex { selectEpisode(index + 1) }
                    }
                    .accessibilityLabel("下一集")
                }

                Spacer(minLength: 0)

                if !subtitleOptions.isEmpty {
                    bottomTextButton("字幕", isActive: selectedSubtitleID != nil) {
                        showControls()
                        showSubtitles = true
                    }
                    .accessibilityLabel("字幕")
                }

                if hasEpisodes {
                    bottomTextButton("选集", isActive: false) {
                        showControls()
                        showEpisodes = true
                    }
                }

                bottomTextButton(rateLabel, isActive: abs(rate - 1.0) > 0.001) {
                    showControls()
                    showSpeed = true
                }

                bottomTextButton(fitShortTitle, isActive: settings.fitMode != 0) {
                    cycleFitMode()
                }
                .accessibilityLabel("画面比例")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private func bottomIconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
    }

    private func bottomTextButton(_ text: String, isActive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(isActive ? RexTheme.accentSoft : .white)
                .frame(height: 34)
                .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
    }

    private var trailingTimeText: String {
        if settings.showRemaining == 1, duration > 0 {
            return "-\(formatTime(max(0, duration - displayedTime)))"
        }
        return formatTime(duration)
    }

    private var rateLabel: String {
        if abs(rate - 1.0) < 0.001 { return "倍速" }
        return rateText(rate)
    }

    private var fitShortTitle: String {
        switch settings.fitMode {
        case 1: return "填充"
        case 2: return "拉伸"
        default: return "适应"
        }
    }

    private func rateText(_ value: Float) -> String {
        if value == value.rounded() { return String(format: "%.1fx", value) }
        return String(format: "%.2fx", value)
    }

    private func cycleFitMode() {
        let next = (settings.fitMode + 1) % 3
        settings.fitMode = next
        flashHUD(.fit(RexPlayerSettings.fitTitles[next]))
    }

    // MARK: - 选集 / 倍速 / 字幕 面板

    private var episodePanel: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { showEpisodes = false }

            VStack(spacing: 12) {
                HStack {
                    Text("选集")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                    Text("共 \(episodes.count) 集")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                    Spacer()
                    Button {
                        showEpisodes = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.white.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 10)], spacing: 10) {
                        ForEach(Array(episodes.enumerated()), id: \.element.id) { idx, ep in
                            Button {
                                selectEpisode(idx)
                            } label: {
                                Text(ep.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(currentIndex == idx ? .black : .white.opacity(0.9))
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(currentIndex == idx ? Color.white.opacity(0.92) : Color.white.opacity(0.14))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
            .padding(18)
            .frame(maxWidth: 520, maxHeight: 340)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(hex: 0x16161C).opacity(0.96))
            )
            .padding(.horizontal, 24)
        }
    }

    private var speedPanel: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { showSpeed = false }

            VStack(spacing: 4) {
                Text("播放速度")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 6)
                ForEach(speedOptions, id: \.self) { value in
                    Button {
                        setRate(value)
                        showSpeed = false
                    } label: {
                        HStack {
                            Text(rateTitle(value))
                                .font(.system(size: 14, weight: abs(rate - value) < 0.001 ? .bold : .medium))
                                .foregroundColor(abs(rate - value) < 0.001 ? RexTheme.accent : .white.opacity(0.88))
                            Spacer()
                            if abs(rate - value) < 0.001 {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(RexTheme.accent)
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 6)
            }
            .frame(width: 220, height: 360)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(hex: 0x16161C).opacity(0.96))
            )
        }
    }

    private var subtitlePanel: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { showSubtitles = false }

            VStack(spacing: 8) {
                HStack {
                    Text("字幕")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        showSubtitles = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        subtitleRow(title: "关闭", selected: selectedSubtitleID == nil) {
                            applySubtitle(nil)
                        }
                        ForEach(subtitleOptions, id: \.self) { option in
                            subtitleRow(title: subtitleTitle(option), selected: selectedSubtitleID == option.displayName) {
                                applySubtitle(option)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 440, maxHeight: 340)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(hex: 0x16161C).opacity(0.96))
            )
            .padding(.horizontal, 24)
        }
    }

    private func subtitleRow(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? RexTheme.accentSoft : .white.opacity(0.9))
                    .lineLimit(1)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(RexTheme.accentSoft)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func subtitleTitle(_ option: AVMediaSelectionOption) -> String {
        let name = option.displayName
        let locale = option.locale.flatMap { Locale.current.localizedString(forIdentifier: $0.identifier) }
        if let locale = locale, !locale.isEmpty, !name.contains(locale) {
            return "\(name)（\(locale)）"
        }
        return name
    }

    private func rateTitle(_ value: Float) -> String {
        if abs(value - 1.0) < 0.001 { return "1.0x 正常" }
        return rateText(value)
    }

    // MARK: - 手势处理

    private func handleSingleTap() {
        if isLocked {
            flashHUD(.text("屏幕已锁定"), duration: 0.8)
            return
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            controlsVisible.toggle()
            if controlsVisible { lastInteraction = Date() }
        }
    }

    private func handleDoubleTap(_ point: CGPoint, _ size: CGSize) {
        guard !isLocked, size.width > 0 else { return }
        showControls()
        let ratio = point.x / size.width
        if ratio < 0.33 {
            if settings.doubleTapSides == 0 { skip(by: -settings.backwardSeconds) }
        } else if ratio > 0.67 {
            if settings.doubleTapSides == 0 { skip(by: settings.forwardSeconds) }
        } else {
            if settings.doubleTapMiddle == 0 { togglePlay() }
        }
    }

    private func handlePanBegan(_ location: CGPoint, _ size: CGSize) {
        panMode = .none
        panStartTime = currentTime
        panTargetTime = currentTime
    }

    private func handlePanChanged(_ translation: CGPoint, _ location: CGPoint, _ size: CGSize) {
        guard !isLocked, size.width > 0, size.height > 0 else { return }
        if panMode == .none {
            let dx = abs(translation.x)
            let dy = abs(translation.y)
            guard max(dx, dy) > 10 else { return }
            if dx > dy {
                panMode = .seek
                isScrubbing = true
                isSeeking = true
                scrubTime = currentTime
                panTargetTime = currentTime
                showControls()
            } else if settings.swipeVolumeBrightness {
                if location.x < size.width / 2 {
                    panMode = .brightness
                    panStartValue = Double(UIScreen.main.brightness)
                } else {
                    panMode = .volume
                    panStartValue = Double(player?.volume ?? 1)
                }
            } else {
                return
            }
        }

        switch panMode {
        case .seek:
            var target = panStartTime + Double(translation.x) * 0.35
            if duration > 0 {
                target = max(0, min(duration, target))
            } else {
                target = max(0, target)
            }
            panTargetTime = target
            scrubTime = target
            withAnimation(.easeOut(duration: 0.1)) {
                hud = .seek(target: target, delta: target - panStartTime)
            }
            if settings.progressPreview, let asset = player?.currentItem?.asset {
                previewLoader.request(asset: asset, time: target)
            }
        case .brightness:
            let value = max(0.0, min(1.0, panStartValue - Double(translation.y) / (Double(size.height) * 0.55)))
            UIScreen.main.brightness = CGFloat(value)
            hud = .brightness(value)
        case .volume:
            let value = max(0.0, min(1.0, panStartValue - Double(translation.y) / (Double(size.height) * 0.55)))
            player?.volume = Float(value)
            hud = .volume(value)
        case .none:
            break
        }
    }

    private func handlePanEnded() {
        let mode = panMode
        panMode = .none
        switch mode {
        case .seek:
            if isScrubbing {
                let target = panTargetTime
                isScrubbing = false
                isSeeking = false
                previewLoader.clear()
                performSeek(to: target)
                persistProgress(force: true)
            }
        case .brightness, .volume:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .none:
            break
        }
        clearHUDAfter(0.5)
    }

    private func handlePinch() {
        guard !isLocked, settings.pinchZoom else { return }
        cycleFitMode()
    }

    private func handleLongPress(_ began: Bool) {
        if began {
            if isLocked && !settings.lockAllowLongPress { return }
            guard settings.longPressSpeed, let p = player, p.timeControlStatus != .paused else { return }
            isLongPressing = true
            let value = settings.longPressRate
            if p.rate != value { p.rate = value }
            withAnimation(.easeOut(duration: 0.1)) { hud = .rate(value) }
            if !isLocked { showControls() }
        } else {
            guard isLongPressing else { return }
            isLongPressing = false
            if let p = player, p.timeControlStatus != .paused {
                p.rate = rate
            }
            clearHUDAfter(0.2)
        }
    }

    private func skip(by delta: Double) {
        guard duration > 0 else { return }
        let before = currentTime
        let target = max(0, min(duration, before + delta))
        performSeek(to: target)
        flashHUD(.seek(target: target, delta: target - before), duration: 0.7)
    }

    private func lockScreen() {
        showControls()
        withAnimation(.easeInOut(duration: 0.2)) {
            isLocked = true
            controlsVisible = false
        }
    }

    private func unlock() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isLocked = false
            controlsVisible = true
            lastInteraction = Date()
        }
    }

    private func flashHUD(_ value: PlayerHud, duration: Double = 0.7) {
        withAnimation(.easeOut(duration: 0.12)) { hud = value }
        clearHUDAfter(duration)
    }

    private func clearHUDAfter(_ seconds: Double) {
        let token = UUID()
        hudToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if hudToken == token && panMode == .none && !isLongPressing && !isScrubbing {
                withAnimation(.easeIn(duration: 0.18)) { hud = nil }
            }
        }
    }

    // MARK: - 进度条回调

    private func handleProgressEditing(_ editing: Bool, _ time: Double) {
        if editing {
            if !isScrubbing {
                isScrubbing = true
                isSeeking = true
                scrubTime = time
                showControls()
            } else {
                scrubTime = time
            }
        } else {
            let target = time
            isScrubbing = false
            isSeeking = false
            performSeek(to: target)
            persistProgress(force: true)
        }
    }

    // MARK: - 播放控制

    private func setup() {
        episodeList = spec.episodes
        resourceEpisodes = spec.resourceEpisodes
        currentIndex = episodeIndex
        currentTitle = title
        currentStreamURL = urlString
        activeHeaders = spec.headers
        activeReplay = spec.replay
        autoRecoverAttempts = 0
        ensureEpisodesAvailable()
        rate = settings.defaultSpeed
        brightnessBeforePlayer = UIScreen.main.brightness
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let start = settings.playFromStart ? 0 : spec.startPosition
        surface.updateAutoStart(settings.autoPiP)
        // 猫源资源的 127.0.0.1 临时地址：起播前先重新解析，避免拿着失效端口一直转圈
        if RexStreamProbe.isLocalHost(urlString) {
            if let replay = activeReplay {
                isResolvingStream = true
                Task {
                    let fresh = await RexPlaybackResolver.resolve(replay)
                    await MainActor.run {
                        isResolvingStream = false
                        if let fresh = fresh {
                            activeHeaders = fresh.headers
                            load(urlString: fresh.url, title: title, startAt: start)
                        } else {
                            RexLog.warn(.app, "播放诊断(重解析失败) 本地代理地址重新解析为空 · \(currentStreamURL)")
                            failWith("播放地址已失效，无法重新解析\n请返回详情页重新选择片源")
                        }
                    }
                }
                return
            }
            // 旧版本保存的历史记录没有可重解析信息，直接给出明确提示而不是一直转圈
            failWith("临时播放地址已失效\n请返回详情页重新选择片源")
            return
        }
        load(urlString: urlString, title: title, startAt: start)
    }

    private func load(urlString raw: String, title: String, startAt: Double = 0) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" || (scheme == "file" && spec.isLocal) else {
            failWith("播放地址无效")
            RexLog.warn(.app, "播放地址无效: \(trimmed.prefix(80))")
            return
        }
        loadFailed = false
        failureMessage = nil
        stallSince = nil
        stallBufferedSnapshot = 0

        let asset: AVAsset
        if preloadedURL == trimmed, let cached = preloadedAsset {
            asset = cached
            preloadedAsset = nil
            preloadedURL = ""
        } else {
            var options: [String: Any] = [:]
            if !headers.isEmpty {
                // 部分 CDN 校验 Referer / User-Agent，带上网盘与站点要求的请求头
                options["AVURLAssetHTTPHeaderFieldsKey"] = headers
            }
            asset = AVURLAsset(url: url, options: options.isEmpty ? nil : options)
        }
        let item = AVPlayerItem(asset: asset)
        // 更积极 buffering：起播时只需少量缓冲即可开播，减少「转圈等待」，慢速源也不易堆积到卡死
        item.preferredForwardBufferDuration = 2
        let p: AVPlayer
        if let existing = player {
            p = existing
        } else {
            p = AVPlayer()
            p.allowsExternalPlayback = true
            p.usesExternalPlaybackWhileExternalScreenIsActive = true
            player = p
            attachTimeObserver(to: p)
        }
        p.automaticallyWaitsToMinimizeStalling = true
        p.replaceCurrentItem(with: item)
        itemMonitor.observe(item) { message, error in
            handlePlaybackFailure(message, rawError: error)
        }
        currentStreamURL = trimmed
        currentTime = max(0, startAt)
        duration = 0
        bufferedTime = 0
        sourceInfoText = nil
        didShowSourceInfo = false
        didLoadSubtitleOptions = false
        subtitleOptions = []
        subtitleGroup = nil
        selectedSubtitleID = nil
        previewLoader.clear()
        if startAt > 0.5 {
            let tolerance = settings.preciseSeek ? CMTime.zero : CMTime(seconds: 1, preferredTimescale: 600)
            p.seek(to: CMTime(seconds: startAt, preferredTimescale: 600), toleranceBefore: tolerance, toleranceAfter: tolerance)
        }
        p.playImmediately(atRate: rate)
        isPlaying = true
        showControls()
        // 记录当前播放的集数 / 起始进度，保证「在看」「继续播放」立刻能反映
        persistProgress(force: true)
        RexLog.info(.app, "开始播放 \(title) · \(url.host ?? "") \(headers.isEmpty ? "" : "带请求头")")
        RexLog.info(.app, "播放诊断(起播) \(RexPlaybackDiagnostics.startSummary(url: trimmed, headers: headers, title: title, isLive: spec.isLive, replay: activeReplay, episodeIndex: currentIndex ?? spec.episodeIndex))")
        didLogReady = false
        let probe = UUID()
        probeToken = probe
        Task {
            let summary = await RexPlaybackDiagnostics.probe(urlString: trimmed, headers: headers)
            await MainActor.run {
                guard probeToken == probe else { return }
                RexLog.info(.app, "播放诊断(地址探测) \(summary)")
            }
        }
        scheduleLoadTimeout(trimmed: trimmed, token: UUID())
        reloadDanmaku()
    }

    /// 18 秒内仍未进入可播放状态：判定为加载超时，显示错误面板而不是无限转圈
    private func scheduleLoadTimeout(trimmed: String, token: UUID) {
        loadToken = token
        Task {
            try? await Task.sleep(nanoseconds: 18_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard loadToken == token, !loadFailed else { return }
                guard let p = player, p.currentItem?.status != .readyToPlay else { return }
                RexLog.warn(.app, "播放诊断(超时) \(RexPlaybackDiagnostics.timeoutSummary(item: p.currentItem, url: trimmed))")
                handlePlaybackFailure(RexStreamProbe.isLocalHost(trimmed) ? "播放地址已失效，加载超时" : "加载超时，请检查网络或重新解析")
            }
        }
    }

    private func attachTimeObserver(to p: AVPlayer) {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = p.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            if !isSeeking && !isScrubbing, time.seconds.isFinite {
                let t = max(0, time.seconds)
                if abs(t - currentTime) > 0.01 {
                    currentTime = t
                    danmakuAnchor = Date()
                }
            }
            if let item = p.currentItem {
                let d = item.duration.seconds
                if d.isFinite, d > 0, abs(d - duration) > 0.2 {
                    duration = d
                }
                if let range = item.loadedTimeRanges.last?.timeRangeValue {
                    let end = range.start.seconds + range.duration.seconds
                    if end.isFinite {
                        let limit = duration > 0 ? duration : end
                        let clamped = max(0, min(limit, end))
                        if clamped > bufferedTime + 0.5 { bufferedTime = clamped }
                    }
                }
                if !didLoadSubtitleOptions, item.status == .readyToPlay {
                    loadSubtitleOptionsIfNeeded(item: item)
                }
                if !didShowSourceInfo, item.status == .readyToPlay, item.presentationSize.width > 0 {
                    didShowSourceInfo = true
                    showSourceInfoIfNeeded(item: item)
                }
                if !didLogReady, item.status == .readyToPlay {
                    didLogReady = true
                    RexLog.info(.app, "播放诊断(就绪) \(RexPlaybackDiagnostics.readySummary(item: item, url: currentStreamURL))")
                }
            }
            let playing = p.timeControlStatus != .paused
            if isPlaying != playing { isPlaying = playing }
            let buffering = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
            if isBuffering != buffering { isBuffering = buffering }
            if duration > 0.5 { persistProgress() }
            if duration > 30, currentTime > 1, currentTime > duration * 0.5 {
                preloadNextIfNeeded()
            }
        }
    }

    private func removeTimeObserver() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
    }

    private func loadSubtitleOptionsIfNeeded(item: AVPlayerItem) {
        didLoadSubtitleOptions = true
        guard let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .legible) else { return }
        subtitleGroup = group
        subtitleOptions = group.options
        if let current = item.currentMediaSelection.selectedMediaOption(in: group) {
            selectedSubtitleID = current.displayName
        }
    }

    private func applySubtitle(_ option: AVMediaSelectionOption?) {
        guard let item = player?.currentItem, let group = subtitleGroup else { return }
        item.select(option, in: group)
        selectedSubtitleID = option?.displayName
        showSubtitles = false
        showControls()
        flashHUD(.text(option == nil ? "字幕已关闭" : "已切换字幕"), duration: 0.8)
    }

    private func showSourceInfoIfNeeded(item: AVPlayerItem) {
        guard settings.showSourceInfo else {
            sourceInfoText = ""
            return
        }
        let size = item.presentationSize
        let width = Int(size.width)
        let height = Int(size.height)
        guard width > 0, height > 0 else { return }
        var parts: [String] = ["\(width)×\(height)"]
        if let track = item.asset.tracks(withMediaType: .video).first {
            let fps = track.nominalFrameRate
            if fps > 1 { parts.append(String(format: "%.0ffps", fps)) }
            if let desc = track.formatDescriptions.first {
                let format = desc as! CMFormatDescription
                let code = CMFormatDescriptionGetMediaSubType(format)
                let raw = fourCC(code)
                switch raw {
                case "avc1", "avc3": parts.append("H.264")
                case "hvc1", "hev1": parts.append("HEVC")
                case "vp09": parts.append("VP9")
                case "av01": parts.append("AV1")
                default: if !raw.isEmpty { parts.append(raw) }
                }
            }
        }
        if let url = URL(string: currentStreamURL), let host = url.host {
            parts.append(host)
        }
        let text = parts.joined(separator: " · ")
        sourceInfoText = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if sourceInfoText == text {
                withAnimation(.easeIn(duration: 0.25)) { sourceInfoText = nil }
            }
        }
    }

    private func fourCC(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }

    private func preloadNextIfNeeded() {
        guard preloadedAsset == nil, let idx = currentIndex, idx + 1 < episodes.count else { return }
        let next = episodes[idx + 1]
        let raw = next.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix("http"), let url = URL(string: raw) else { return }
        var options: [String: Any] = [:]
        if !headers.isEmpty {
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options.isEmpty ? nil : options)
        preloadedAsset = asset
        preloadedURL = raw
        asset.loadValuesAsynchronously(forKeys: ["playable", "duration"]) {}
    }

    private func togglePlay() {
        guard let p = player else { return }
        showControls()
        if p.timeControlStatus == .paused {
            if duration > 0 && currentTime >= duration - 0.3 {
                p.seek(to: .zero)
                currentTime = 0
            }
            danmakuAnchor = Date()
            p.playImmediately(atRate: rate)
            isPlaying = true
        } else {
            p.pause()
            isPlaying = false
            persistProgress(force: true)
        }
    }

    private func setRate(_ value: Float) {
        rate = value
        guard let p = player else { return }
        if p.timeControlStatus != .paused {
            p.rate = value
        }
        showControls()
    }

    private func performSeek(to seconds: Double) {
        let limit = duration > 0 ? duration : seconds
        let target = max(0, min(limit, seconds))
        currentTime = target
        scrubTime = target
        danmakuAnchor = Date()
        let time = CMTime(seconds: target, preferredTimescale: 600)
        let tolerance = settings.preciseSeek ? CMTime.zero : CMTime(seconds: 1, preferredTimescale: 600)
        player?.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance)
        showControls()
    }

    /// 猫源网盘/采集资源进来时 episodes 可能为空，按 replay 异步补全整季剧集，
    /// 让「选集」与「自动播放下一集」对所有入口都生效。
    private func ensureEpisodesAvailable() {
        // 入口已带完整剧集列表：本地直接映射，秒出选集与自动下一集，无需再次请求
        if !spec.resourceEpisodes.isEmpty {
            resourceEpisodes = spec.resourceEpisodes
            episodeList = spec.resourceEpisodes.map { ep in
                CatSourceEpisode(
                    id: ep.id,
                    name: ep.episodeLabel.isEmpty ? ep.displayName : ep.episodeLabel,
                    url: "catres|\(ep.index)"
                )
            }
            var matched = activeReplay?.resourceEpisode.flatMap { r in episodeList.firstIndex { $0.id == r.id } }
            if matched == nil, let idx = spec.episodeIndex, idx > 0, episodeList.indices.contains(idx - 1) {
                matched = idx - 1
            }
            if let matched = matched { currentIndex = matched }
            return
        }
        guard let replay = activeReplay else { return }
        let needsFetch: Bool
        switch replay.kind {
        case .catSourceVod:
            needsFetch = episodeList.isEmpty
        case .catSourceResource:
            needsFetch = resourceEpisodes.isEmpty
        }
        guard needsFetch, !isFetchingEpisodes else { return }
        isFetchingEpisodes = true
        Task {
            var list: [CatSourceEpisode] = []
            var resEps: [CatSourceResourceEpisode] = []
            switch replay.kind {
            case .catSourceVod:
                if let hit = replay.hit?.asHit {
                    list = hit.episodes
                }
            case .catSourceResource:
                guard let res = replay.resource else { break }
                let catResources = await MainActor.run {
                    RexResourceStore.shared.resources.filter { $0.kind == .catSource }
                }
                let fetched = await CatSourceResourceService.shared.fetchEpisodes(resource: res, catResources: catResources)
                if !fetched.episodes.isEmpty {
                    resEps = fetched.episodes
                    list = fetched.episodes.map { ep in
                        CatSourceEpisode(
                            id: ep.id,
                            name: ep.episodeLabel.isEmpty ? ep.displayName : ep.episodeLabel,
                            url: "catres|\(ep.index)"
                        )
                    }
                }
            }
            await MainActor.run {
                isFetchingEpisodes = false
                guard !list.isEmpty else { return }
                resourceEpisodes = resEps
                episodeList = list
                // 定位当前集：优先按 replay 记录的集 id / 集名，其次按传入的 1-based 序号
                var matched: Int?
                switch replay.kind {
                case .catSourceVod:
                    if let id = replay.vodEpisode?.id {
                        matched = list.firstIndex { $0.id == id }
                    }
                    if matched == nil, let name = replay.vodEpisode?.name {
                        matched = list.firstIndex { $0.name == name }
                    }
                case .catSourceResource:
                    if let id = replay.resourceEpisode?.id {
                        matched = list.firstIndex { $0.id == id }
                    }
                    if matched == nil, let name = replay.resourceEpisode?.episodeLabel {
                        matched = list.firstIndex { $0.name == name }
                    }
                }
                if matched == nil, let idx = spec.episodeIndex, idx > 0, list.indices.contains(idx - 1) {
                    matched = idx - 1
                }
                // 资源剧集列表的 index 是 1-based，而 currentIndex 是数组下标，统一按匹配结果校正
                if let matched = matched {
                    currentIndex = matched
                }
            }
        }
    }

    private func selectEpisode(_ index: Int) {
        guard episodes.indices.contains(index) else { return }
        autoRecoverAttempts = 0
        let ep = episodes[index]
        showEpisodes = false
        persistProgress(force: true)
        let nextTitle = [spec.resolvedMediaTitle, ep.name].filter { !$0.isEmpty }.joined(separator: " ")
        if ep.url.hasPrefix("catres|") {
            // 猫源网盘/采集资源剧集：按 replay 重新解析该集直链与请求头
            guard let res = activeReplay?.resource ?? spec.replay?.resource,
                  let epNumber = Int(String(ep.url.dropFirst("catres|".count))),
                  let resEp = resourceEpisodes.first(where: { $0.index == epNumber }),
                  !isResolvingEpisode else { return }
            isResolvingEpisode = true
            showControls()
            let catResources = RexResourceStore.shared.resources.filter { $0.kind == .catSource }
            Task {
                let result = await CatSourceResourceService.shared.playEpisode(resource: res, episode: resEp, catResources: catResources)
                await MainActor.run {
                    isResolvingEpisode = false
                    guard case .stream(let resolved, let headers) = result, !resolved.isEmpty else {
                        RexLog.warn(.app, "播放诊断(解析失败) 资源分集地址解析为空 · \(nextTitle) · 集=\(ep.name)")
                        showNotice("分集地址解析失败，请重试")
                        return
                    }
                    activeReplay = .resource(res, episode: resEp)
                    activeHeaders = headers
                    currentIndex = index
                    currentTitle = nextTitle
                    load(urlString: resolved, title: nextTitle)
                }
            }
        } else if ep.url.hasPrefix("catvod|") {
            guard let hit = hit, !isResolvingEpisode else { return }
            isResolvingEpisode = true
            Task {
                let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: ep)
                await MainActor.run {
                    isResolvingEpisode = false
                    guard let resolved = resolved else {
                        RexLog.warn(.app, "播放诊断(解析失败) 分集地址解析为空 · \(nextTitle) · 集=\(ep.name)")
                        showNotice("分集地址解析失败，请重试")
                        return
                    }
                    activeReplay = .vod(hit: hit, episode: ep)
                    currentIndex = index
                    currentTitle = nextTitle
                    load(urlString: resolved, title: nextTitle)
                }
            }
        } else {
            currentIndex = index
            currentTitle = nextTitle
            load(urlString: ep.url, title: nextTitle)
        }
    }

    // MARK: - 播放失败处理

    private func failWith(_ message: String) {
        loadFailed = true
        failureMessage = message
        isBuffering = false
        isPlaying = false
        showControls()
    }

    private func handlePlaybackFailure(_ message: String, rawError: Error? = nil) {
        guard !loadFailed else { return }
        let failedItem = player?.currentItem
        RexLog.warn(.app, "播放诊断(失败) \(RexPlaybackDiagnostics.failureSummary(error: rawError ?? failedItem?.error, item: failedItem, url: currentStreamURL))")
        if let failedItem = failedItem {
            // errorLog / accessLog 往往在失败瞬间还没填充，延迟一秒再取一次
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                let detail = RexPlaybackDiagnostics.errorLogSummary(item: failedItem)
                if !detail.isEmpty {
                    RexLog.warn(.app, "播放诊断(错误日志) \(detail)")
                }
            }
        }
        if spec.isLive {
            showNotice("播放中断：\(message)")
            return
        }
        let friendly = Self.friendlyFailureMessage(message)
        player?.pause()
        itemMonitor.clear()
        isBuffering = false
        stallSince = nil
        persistProgress(force: true)
        failWith(friendly)
        RexLog.warn(.app, "播放失败 \(currentTitle)：\(friendly) · \(currentStreamURL)")
    }

    private static func friendlyFailureMessage(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("timed out") || lower.contains("timeout") { return "加载超时，请检查网络或重新解析" }
        if lower.contains("offline") || lower.contains("internet") { return "网络不可用，请检查网络连接" }
        if lower.contains("cannot connect") || lower.contains("could not connect") || lower.contains("connection refused") { return "连接失败，播放地址可能已失效" }
        if lower.contains("not found") || lower.contains("404") { return "视频地址不存在（404），可能已失效" }
        if lower.contains("403") || lower.contains("forbidden") { return "视频地址被拒绝访问（403），可能已过期" }
        return raw.isEmpty ? "视频加载失败" : raw
    }

    private func playbackWatchdogTick() {
        guard !loadFailed, let p = player else { return }
        if let item = p.currentItem, item.status == .failed {
            let raw = item.error?.localizedDescription ?? "视频加载失败"
            handlePlaybackFailure(raw)
            return
        }
        let waiting = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if waiting && isPlaying {
            if let since = stallSince {
                // 缓冲仍在缓慢推进（只是网速慢）时重置计时，不误判为卡死
                if bufferedTime > stallBufferedSnapshot + 0.5 {
                    stallBufferedSnapshot = bufferedTime
                    stallSince = Date()
                    return
                }
                let stalled = Date().timeIntervalSince(since)
                // 连续 24 秒缓冲完全不动才处理，先自动恢复一次，仍不行才弹失败面板
                if stalled > 24 {
                    let access = p.currentItem.map { RexPlaybackDiagnostics.accessLogSummary(item: $0) } ?? ""
                    RexLog.warn(.app, "播放诊断(卡顿) 卡住\(Int(stalled))秒 · 进度=\(String(format: "%.1f", currentTime))s · 缓冲=\(String(format: "%.1f", bufferedTime))s\(access.isEmpty ? "" : " · \(access)")")
                    if autoRecoverAttempts == 0 {
                        autoRecoverAttempts = 1
                        stallSince = Date()
                        stallBufferedSnapshot = bufferedTime
                        recoverFromStall()
                    } else {
                        handlePlaybackFailure("播放卡住了，请重试或重新解析")
                    }
                }
            } else {
                stallSince = Date()
                stallBufferedSnapshot = bufferedTime
            }
        } else if !waiting {
            stallSince = nil
        }
    }

    /// 卡顿自动恢复：优先重新解析最新地址（网盘/代理直链常会过期或限速），否则从当前位置重新拉流
    private func recoverFromStall() {
        guard !isResolvingStream, !loadFailed else { return }
        RexLog.info(.app, "播放诊断(卡顿自动恢复) 第 1 次 · \(canReplayFromSource ? "重新解析地址" : "重新拉流")")
        if canReplayFromSource {
            retryFromReplay(auto: true)
        } else {
            let target = max(0, currentTime - 0.5)
            player?.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            player?.playImmediately(atRate: rate)
        }
    }

    private func retryLoad() {
        guard !isResolvingStream else { return }
        if RexStreamProbe.isLocalHost(currentStreamURL) {
            if canReplayFromSource {
                retryFromReplay()
            } else {
                failWith("临时播放地址已失效\n请返回详情页重新选择片源")
            }
            return
        }
        let start = currentTime > 1 ? currentTime : spec.startPosition
        let target = currentStreamURL.isEmpty ? urlString : currentStreamURL
        load(urlString: target, title: currentTitle.isEmpty ? title : currentTitle, startAt: start)
    }

    private var currentEpisodeURLIsCatVod: Bool {
        if let idx = currentIndex ?? spec.episodeIndex, episodes.indices.contains(idx) {
            return episodes[idx].url.hasPrefix("catvod|")
        }
        return false
    }

    private func retryFromReplay(auto: Bool = false) {
        guard !isResolvingStream else { return }
        guard canReplayFromSource else {
            retryLoad()
            return
        }
        isResolvingStream = true
        if !auto { loadFailed = false }
        failureMessage = nil
        stallSince = nil
        stallBufferedSnapshot = 0
        let resumeAt = currentTime > 1 ? currentTime : spec.startPosition
        let replay = activeReplay
        let hit = spec.hit
        let idx = currentIndex ?? spec.episodeIndex
        let catEp = idx.flatMap { episodes.indices.contains($0) ? episodes[$0] : nil }
        Task {
            var fresh: (url: String, headers: [String: String])?
            if let replay = replay {
                fresh = await RexPlaybackResolver.resolve(replay)
            } else if let hit = hit, let ep = catEp, ep.url.hasPrefix("catvod|"),
                      let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: ep) {
                fresh = (resolved, [:])
            }
            await MainActor.run {
                isResolvingStream = false
                if let fresh = fresh {
                    if replay == nil { activeHeaders = fresh.headers }
                    else { activeHeaders = activeHeaders.merging(fresh.headers) { _, new in new } }
                    load(urlString: fresh.url, title: currentTitle.isEmpty ? title : currentTitle, startAt: resumeAt)
                } else {
                    if auto {
                        // 自动恢复解析失败：不打断用户，交回看门狗继续判断
                        RexLog.warn(.app, "播放诊断(卡顿自动恢复) 重新解析失败，等待看门狗兜底")
                        stallSince = Date()
                        stallBufferedSnapshot = bufferedTime
                        autoRecoverAttempts = 1
                    } else {
                        failWith("重新解析失败，片源可能已不可用")
                    }
                }
            }
        }
    }

    // MARK: - 历史进度 / 下载 / 截图

    private var historyKey: String? {
        spec.resolvedHistoryKey
    }

    private var currentEpisodeName: String {
        if let idx = currentIndex, episodes.indices.contains(idx) { return episodes[idx].name }
        return spec.episodeName ?? ""
    }

    /// 把当前播放进度写入观看历史（节流：位置变化 ≥ 2 秒才写一次）
    private func persistProgress(force: Bool = false) {
        guard !spec.isLive, let key = historyKey else { return }
        let pos = max(0, currentTime)
        if !force {
            guard duration > 0.5 || pos > 0.5 else { return }
            guard abs(pos - lastSavedPosition) >= 2 else { return }
        }
        lastSavedPosition = pos
        // catres| 是资源剧集的占位地址，由 replay 在进播放页时重新解析，不写入历史
        let eps = episodes.contains(where: { $0.url.hasPrefix("catres|") })
            ? []
            : episodes.map { RexHistoryEpisode(id: $0.id, name: $0.name, url: $0.url) }
        let existingDuration = RexWatchHistoryStore.shared.records.first(where: { $0.id == key })?.duration ?? 0
        let effectiveDuration = duration > 0 ? duration : existingDuration
        let record = RexWatchRecord(
            id: key,
            mediaID: spec.mediaID,
            title: spec.resolvedMediaTitle,
            episodeName: currentEpisodeName,
            episodeIndex: currentIndex ?? spec.episodeIndex,
            coverURL: spec.coverURL ?? "",
            streamURL: currentStreamURL.isEmpty ? urlString : currentStreamURL,
            headers: activeHeaders,
            position: pos,
            duration: effectiveDuration,
            sourceName: spec.sourceName ?? "",
            updatedAt: Date(),
            episodes: eps,
            hit: spec.hit.map { RexHistoryHit($0) },
            isLive: false,
            replay: activeReplay
        )
        RexWatchHistoryStore.shared.record(record)
    }

    private var canDownloadCurrent: Bool {
        guard !spec.isLive, !spec.isLocal else { return false }
        if activeReplay != nil { return true }
        let lower = currentStreamURL.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    private func enqueueDownload() {
        let url = currentStreamURL.isEmpty ? urlString : currentStreamURL
        let epName = currentEpisodeName
        let idx = currentIndex ?? spec.episodeIndex
        let group = spec.mediaID.map { "media:\($0)" } ?? spec.resolvedHistoryKey ?? "title:\(RexTitleMatcher.normalize(spec.resolvedMediaTitle))"
        let epKey = idx.map { "ep:\($0)|\(epName)" } ?? epName
        if let existing = RexDownloadManager.shared.task(forGroup: group, episodeKey: epKey) {
            switch existing.state {
            case .completed:
                showNotice("本集已下载完成")
            case .paused, .failed:
                RexDownloadManager.shared.resume(existing.id)
                showNotice("继续下载 \(epName)")
            default:
                showNotice("本集下载中 \(Int(existing.progress * 100))%")
            }
            return
        }
        let added = RexDownloadManager.shared.enqueue(
            title: spec.resolvedMediaTitle,
            subtitle: epName,
            coverURL: spec.coverURL ?? "",
            sourceURL: url,
            headers: activeHeaders,
            mediaID: spec.mediaID,
            mediaKey: group,
            episodeIndex: idx,
            episodeName: epName,
            replay: activeReplay
        )
        if added {
            showNotice(epName.isEmpty ? "已加入下载" : "\(epName) 已加入下载")
        } else {
            showNotice("已在下载列表中")
        }
    }

    private func captureSnapshot() {
        guard let item = player?.currentItem else { return }
        let asset = item.asset
        let time = CMTime(seconds: max(0, currentTime), preferredTimescale: 600)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        DispatchQueue.global(qos: .userInitiated).async {
            let cgImage: CGImage? = try? generator.copyCGImage(at: time, actualTime: nil)
            guard let cg = cgImage else {
                DispatchQueue.main.async { self.showNotice("截图失败") }
                return
            }
            let image = UIImage(cgImage: cg)
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                DispatchQueue.main.async {
                    guard status == .authorized || status == .limited else {
                        self.showNotice("需要相册权限才能保存截图")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAsset(from: image)
                    }) { success, _ in
                        DispatchQueue.main.async {
                            self.showNotice(success ? "截图已保存到相册" : "截图保存失败")
                        }
                    }
                }
            }
        }
    }

    // MARK: - 弹幕

    /// 拉取当前影片/集数的弹幕并生成轨道布局；直播不加载弹幕。
    private func reloadDanmaku(announce: Bool = false) {
        danmakuTask?.cancel()
        danmakuTask = nil
        danmakuComments = []
        danmakuVisibleComments = []
        danmakuFailedMessage = nil
        danmakuLoading = false
        danmakuSourceLabel = ""
        danmakuEpisodeTitle = ""
        guard settings.danmakuEnabled, !spec.isLive else { return }
        let title = spec.resolvedMediaTitle
        guard !title.isEmpty else { return }
        let epName = currentEpisodeName.isEmpty ? nil : currentEpisodeName
        let epIndex = currentIndex ?? spec.episodeIndex
        let apis = RexDanmakuService.candidateAPIs()
        danmakuLoading = true
        danmakuTask = Task {
            let result = await RexDanmakuService.fetchComments(title: title, episodeName: epName, episodeIndex: epIndex, apis: apis)
            if Task.isCancelled { return }
            await MainActor.run {
                danmakuLoading = false
                switch result {
                case .success(let res):
                    danmakuComments = res.comments
                    danmakuSourceLabel = res.sourceLabel
                    danmakuEpisodeTitle = res.episodeTitle
                    rebuildDanmakuLayout()
                    danmakuAnchor = Date()
                    RexLog.info(.app, "弹幕: 已加载 \(res.comments.count) 条 · 来源=\(res.sourceLabel) · 匹配=\(res.episodeTitle)")
                    if res.comments.isEmpty {
                        if announce { showNotice("该集暂未匹配到弹幕") }
                    } else if announce {
                        showNotice("已加载 \(res.comments.count) 条弹幕")
                    }
                case .failure(let error):
                    danmakuFailedMessage = error.localizedDescription
                    RexLog.warn(.app, "弹幕: 加载失败 · \(error.localizedDescription)")
                    if announce { showNotice("弹幕加载失败：\(error.localizedDescription)") }
                }
            }
        }
    }

    private func rebuildDanmakuLayout() {
        guard !danmakuComments.isEmpty else {
            danmakuVisibleComments = []
            return
        }
        // 按「弹幕类型」过滤：滚动 / 顶部固定 / 底部固定
        let visible = danmakuComments.filter { c in
            if c.isTop { return settings.danmakuShowTop }
            if c.isBottom { return settings.danmakuShowBottom }
            return settings.danmakuShowScroll
        }
        danmakuVisibleComments = visible
        // 轨道布局在覆盖层里按实际画面尺寸计算（横竖屏各自正确），这里只负责筛选
        danmakuAnchor = Date()
    }

    // MARK: - 弹幕设置面板（点击顶部「弹」按钮弹出）

    private var danmakuEnabledSourceCount: Int {
        settings.danmakuSources.filter { $0.isEnabled && !$0.trimmedAddress.isEmpty }.count
    }

    private var danmakuSourceDetail: String {
        let base = "已启用 \(danmakuEnabledSourceCount) 个"
        let label = danmakuSourceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? base : "\(base) · 本次命中 \(label)"
    }

    private var danmakuStatusText: String {
        if danmakuLoading { return "正在加载弹幕…" }
        if let failed = danmakuFailedMessage, !failed.isEmpty { return "加载失败：\(failed)" }
        if !danmakuComments.isEmpty {
            let ep = danmakuEpisodeTitle.isEmpty ? "" : " · \(danmakuEpisodeTitle)"
            return "已加载 \(danmakuComments.count) 条\(ep)"
        }
        if !settings.danmakuEnabled { return "弹幕已关闭" }
        return spec.isLive ? "直播不加载弹幕" : "暂未加载弹幕"
    }

    // MARK: - 弹幕设置面板（横屏右侧抽屉 / 竖屏底部抽屉）

    private var danmakuSettingsPanel: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack {
                Color.black.opacity(0.04)
                    .ignoresSafeArea()
                    .onTapGesture { closeDanmakuSettings() }

                if landscape {
                    HStack {
                        Spacer(minLength: 0)
                        danmakuSideDrawer(panelHeight: max(260, geo.size.height - 20))
                    }
                    .padding(.vertical, 10)
                    .padding(.trailing, 10)
                } else {
                    VStack {
                        Spacer(minLength: 0)
                        danmakuBottomDrawer(availableHeight: geo.size.height)
                    }
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea(edges: .bottom)
                }
            }
        }
    }

    /// 横屏：集中在右侧弹出的窄抽屉，列表装不下时可上下滑动
    private func danmakuSideDrawer(panelHeight: CGFloat) -> some View {
        let panelWidth = min(380, max(288, panelHeight * 0.86))
        return VStack(spacing: 0) {
            danmakuPanelHeader()
            if showDanmakuSources {
                danmakuSourcesEmbeddedScroll(maxHeight: max(180, panelHeight - 52))
            } else {
                danmakuPanelScroll(maxHeight: max(180, panelHeight - 52))
            }
        }
        .frame(width: panelWidth, height: panelHeight)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(hex: 0x15161E).opacity(0.58))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// 竖屏：底部抽出一半高度左右的抽屉，同样可滑动
    private func danmakuBottomDrawer(availableHeight: CGFloat) -> some View {
        let scrollHeight = min(max(220, availableHeight * 0.5), 460)
        return VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.22))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
            danmakuPanelHeader()
            if showDanmakuSources {
                danmakuSourcesEmbeddedScroll(maxHeight: scrollHeight)
            } else {
                danmakuPanelScroll(maxHeight: scrollHeight)
            }
        }
        .frame(maxWidth: .infinity)
        .background(
            RexTopRoundedShape(radius: 24)
                .fill(.ultraThinMaterial)
                .overlay(
                    RexTopRoundedShape(radius: 24)
                        .fill(Color(hex: 0x15161E).opacity(0.58))
                )
        )
    }

    private func danmakuPanelHeader() -> some View {
        HStack(spacing: 7) {
            if showDanmakuSources {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { showDanmakuSources = false }
                } label: {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.09))
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.88))
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                Text("弹幕接口")
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.leading, 2)
                Spacer(minLength: 4)
            } else {
                Text("弹幕设置")
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundColor(.white)
                Text("显示")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x9AA0B2))
                    .padding(.leading, 4)
                Toggle("", isOn: Binding(
                    get: { settings.danmakuEnabled },
                    set: { settings.danmakuEnabled = $0 }
                ))
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: RexTheme.accent))
                .scaleEffect(0.8, anchor: .leading)
                .frame(width: 44, height: 30, alignment: .leading)
                Spacer(minLength: 4)
            }
            Button {
                closeDanmakuSettings()
            } label: {
                ZStack {
                    Circle().fill(Color.white.opacity(0.09))
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.82))
                }
                .frame(width: 30, height: 30)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
    }

    /// 抽屉内嵌的弹幕接口管理（不整屏弹出）
    private func danmakuSourcesEmbeddedScroll(maxHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            DanmakuSourcesPanel(embedded: true, showsHeader: false)
                .padding(.horizontal, 12)
                .padding(.top, 2)
                .padding(.bottom, 24)
        }
        .frame(maxHeight: maxHeight)
        .mask(
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.94),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        )
    }

    private func danmakuPanelScroll(maxHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 0) {
                danmakuStepRow(title: "显示区域", value: "\(settings.danmakuAreaPercent)%",
                               canMinus: settings.danmakuAreaPercent > 20,
                               canPlus: settings.danmakuAreaPercent < 100,
                               onMinus: { settings.danmakuAreaPercent -= 10 },
                               onPlus: { settings.danmakuAreaPercent += 10 })
                danmakuRowDivider()

                danmakuStepRow(title: "弹幕密度", value: "\(settings.danmakuDensityPercent)%",
                               canMinus: settings.danmakuDensityPercent > 20,
                               canPlus: settings.danmakuDensityPercent < 100,
                               onMinus: { settings.danmakuDensityPercent -= 10 },
                               onPlus: { settings.danmakuDensityPercent += 10 })
                danmakuRowDivider()

                danmakuStepRow(title: "不透明度", value: "\(settings.danmakuOpacityPercent)%",
                               canMinus: settings.danmakuOpacityPercent > 40,
                               canPlus: settings.danmakuOpacityPercent < 100,
                               onMinus: { settings.danmakuOpacityPercent -= 10 },
                               onPlus: { settings.danmakuOpacityPercent += 10 })
                danmakuRowDivider()

                danmakuStepRow(title: "字体大小", value: "\(settings.danmakuFontPercent)%",
                               canMinus: settings.danmakuFontPercent > 70,
                               canPlus: settings.danmakuFontPercent < 150,
                               onMinus: { settings.danmakuFontPercent -= 10 },
                               onPlus: { settings.danmakuFontPercent += 10 })
                danmakuRowDivider()

                danmakuStepRow(title: "弹幕延迟", value: settings.danmakuDelayText,
                               canMinus: settings.danmakuDelay > RexPlayerSettings.danmakuDelayMin + 0.01,
                               canPlus: settings.danmakuDelay < RexPlayerSettings.danmakuDelayMax - 0.01,
                               onMinus: { settings.danmakuDelay -= 0.5 },
                               onPlus: { settings.danmakuDelay += 0.5 })
                danmakuRowDivider()

                danmakuStepRow(title: "弹幕速度", value: settings.danmakuSpeedText,
                               canMinus: settings.danmakuSpeedQuarter > 2,
                               canPlus: settings.danmakuSpeedQuarter < 8,
                               onMinus: { settings.danmakuSpeedQuarter -= 1 },
                               onPlus: { settings.danmakuSpeedQuarter += 1 })
                danmakuRowDivider()

                danmakuTypeGroup
                danmakuRowDivider()

                danmakuSourceRow
                danmakuRowDivider()

                danmakuReloadRow

                Text(danmakuStatusText)
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x6F7586))
                    .lineLimit(1)
                    .padding(.top, 7)
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 14)
        }
        .frame(maxHeight: maxHeight)
        .mask(
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.94),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        )
    }

    private func danmakuStepRow(title: String,
                                value: String,
                                canMinus: Bool,
                                canPlus: Bool,
                                onMinus: @escaping () -> Void,
                                onPlus: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Text("\(title)：")
                .font(.system(size: 13.8))
                .foregroundColor(Color(hex: 0xB9BECC))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(value)
                .font(.system(size: 14.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 6)
            danmakuStepper(canMinus: canMinus, canPlus: canPlus, onMinus: onMinus, onPlus: onPlus)
        }
        .frame(height: 52)
    }

    private func danmakuStepper(canMinus: Bool,
                                canPlus: Bool,
                                onMinus: @escaping () -> Void,
                                onPlus: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Button(action: onMinus) {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canMinus)
            .opacity(canMinus ? 1 : 0.3)

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 1, height: 15)

            Button(action: onPlus) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canPlus)
            .opacity(canPlus ? 1 : 0.3)
        }
        .foregroundColor(.white.opacity(0.92))
        .frame(width: 112, height: 32)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.075))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8)
        )
    }

    private func danmakuRowDivider() -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 0.6)
    }

    private var danmakuTypeGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("弹幕类型")
                    .font(.system(size: 13.8))
                    .foregroundColor(Color(hex: 0xB9BECC))
                Text("已选 \(settings.danmakuTypeCount) 项")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0xB9A8FF))
                Spacer(minLength: 0)
            }
            HStack(spacing: 7) {
                danmakuTypeChip("滚动", isOn: settings.danmakuShowScroll) { settings.danmakuShowScroll.toggle() }
                danmakuTypeChip("顶部", isOn: settings.danmakuShowTop) { settings.danmakuShowTop.toggle() }
                danmakuTypeChip("底部", isOn: settings.danmakuShowBottom) { settings.danmakuShowBottom.toggle() }
            }
        }
        .padding(.vertical, 12)
    }

    private func danmakuTypeChip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: isOn ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundColor(isOn ? Color(hex: 0xD6CBFF) : Color(hex: 0x9BA1B3))
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isOn ? RexTheme.accent.opacity(0.22) : Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isOn ? RexTheme.accent.opacity(0.6) : Color.white.opacity(0.05), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    private var danmakuSourceRow: some View {
        Button {
            openDanmakuSources()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [RexTheme.accent, Color(hex: 0xC05CFF)],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                    Text("弹")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 25, height: 25)

                VStack(alignment: .leading, spacing: 1) {
                    Text("弹幕接口")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(.white)
                    Text(danmakuSourceDetail)
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: 0x8A90A2))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: 0x6B7183))
            }
            .frame(height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var danmakuReloadRow: some View {
        Button {
            reloadDanmaku(announce: true)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(danmakuLoading ? "正在加载弹幕…" : "重新加载弹幕")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundColor(Color(hex: 0xC7B6FF))
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(danmakuLoading)
    }

    /// 方案 A：白条跟随控制栏 / 弹幕面板（不点屏幕控制栏隐藏时白条淡出，点屏幕回来）
    private func syncHomeIndicator() {
        RexHomeIndicatorState.shared.setHidden(!controlsVisible || showDanmakuSettings)
    }

    private func closeDanmakuSettings() {
        showDanmakuSources = false
        withAnimation(.easeIn(duration: 0.18)) { showDanmakuSettings = false }
    }

    /// 在右侧抽屉内切换到「弹幕接口」子页，不再整屏跳转
    private func openDanmakuSources() {
        withAnimation(.easeInOut(duration: 0.16)) { showDanmakuSources = true }
    }

    private func showNotice(_ text: String) {
        withAnimation(.easeOut(duration: 0.18)) { notice = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeIn(duration: 0.2)) {
                if notice == text { notice = nil }
            }
        }
    }

    private func showControls() {
        controlsVisible = true
        lastInteraction = Date()
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

/// 顶部圆角、底部直角的形状（弹幕设置面板背景）
private struct RexTopRoundedShape: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect,
                                byRoundingCorners: [.topLeft, .topRight],
                                cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}
