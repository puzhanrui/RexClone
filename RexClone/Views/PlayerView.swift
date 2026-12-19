import SwiftUI
import AVFoundation
import UIKit

// MARK: - 播放画面层

private final class PlayerSurfaceUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct PlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerSurfaceUIView {
        let view = PlayerSurfaceUIView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerSurfaceUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

// MARK: - 播放器

struct PlayerView: View {
    let urlString: String
    let title: String
    var headers: [String: String] = [:]
    var hit: CatSourceHit? = nil
    var episodes: [CatSourceEpisode] = []
    var episodeIndex: Int? = nil

    @EnvironmentObject private var router: RexRouter

    @State private var player: AVPlayer?
    @State private var currentIndex: Int?
    @State private var currentTitle: String = ""
    @State private var loadFailed = false
    @State private var isResolvingEpisode = false

    @State private var controlsVisible = true
    @State private var lastInteraction = Date()
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var isPlaying = false
    @State private var isBuffering = false
    @State private var isSeeking = false
    @State private var rate: Float = 1.0
    @State private var showEpisodes = false
    @State private var showSpeed = false
    @State private var timeObserver: Any?
    @State private var didSetup = false

    private let speedOptions: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0]

    private var hasEpisodes: Bool { episodes.count > 1 }
    private var hasNextEpisode: Bool {
        guard let index = currentIndex else { return false }
        return index + 1 < episodes.count
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player {
                PlayerSurfaceView(player: player)
                    .ignoresSafeArea()
            }

            if loadFailed {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 28))
                        .foregroundColor(.white.opacity(0.75))
                    Text("无法播放该地址")
                        .font(.rex(14, .medium))
                        .foregroundColor(.white.opacity(0.85))
                    Button {
                        router.pop()
                    } label: {
                        Text("返回")
                            .font(.rex(14, .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 22)
                            .frame(height: 36)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                    .buttonStyle(.plain)
                }
            } else if player == nil {
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("正在加载…")
                        .font(.rex(13.5, .medium))
                        .foregroundColor(.white.opacity(0.8))
                }
            }

            // 点击画面显示/隐藏控制栏
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        controlsVisible.toggle()
                        if controlsVisible { lastInteraction = Date() }
                    }
                }

            if controlsVisible {
                controlsOverlay
                    .transition(.opacity)
            }

            if showEpisodes {
                episodePanel
            }
            if showSpeed {
                speedPanel
            }
        }
        .onAppear {
            OrientationManager.shared.enterPlayer()
            if !didSetup {
                didSetup = true
                setup()
            }
        }
        .onDisappear {
            removeTimeObserver()
            player?.pause()
            OrientationManager.shared.exitPlayer()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem,
                  item === player?.currentItem else { return }
            if let index = currentIndex, index + 1 < episodes.count {
                selectEpisode(index + 1)
            } else {
                isPlaying = false
                showControls()
            }
        }
        .task(id: lastInteraction) {
            guard controlsVisible, isPlaying else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            if isPlaying && !isSeeking && !showEpisodes && !showSpeed {
                withAnimation(.easeInOut(duration: 0.2)) {
                    controlsVisible = false
                }
            }
        }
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
        HStack(spacing: 12) {
            Button {
                router.pop()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
            .buttonStyle(.plain)

            Text(currentTitle.isEmpty ? title : currentTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0)

            if isResolvingEpisode {
                ProgressView().tint(.white)
            }

            Button {
                showControls()
                OrientationManager.shared.toggleOrientation()
            } label: {
                Image(systemName: "rotate.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("旋转屏幕")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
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
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(formatTime(currentTime))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))
                    .frame(minWidth: 44, alignment: .leading)
                Slider(value: seekBinding, in: 0...max(duration, 1), onEditingChanged: { editing in
                    showControls()
                    isSeeking = editing
                    if !editing {
                        let target = CMTime(seconds: currentTime, preferredTimescale: 600)
                        player?.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
                    }
                })
                .tint(.white)
                Text(formatTime(duration))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))
                    .frame(minWidth: 44, alignment: .trailing)
            }

            HStack(spacing: 22) {
                Button {
                    togglePlay()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)

                if hasNextEpisode {
                    Button {
                        showControls()
                        if let index = currentIndex { selectEpisode(index + 1) }
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("下一集")
                }

                Spacer(minLength: 0)

                Button {
                    showControls()
                    showSpeed = true
                } label: {
                    Text(rateLabel)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(height: 34)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)

                if hasEpisodes {
                    Button {
                        showControls()
                        showEpisodes = true
                    } label: {
                        Text("选集")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(height: 34)
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.plain)
                }

                Text("原画")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                    .frame(height: 34)
                    .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }

    private var rateLabel: String {
        if abs(rate - 1.0) < 0.001 { return "倍速" }
        return rateText(rate)
    }

    private func rateText(_ value: Float) -> String {
        if value == value.rounded() { return String(format: "%.1fx", value) }
        return String(format: "%.2fx", value)
    }

    // MARK: - 选集 / 倍速 面板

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

    private func rateTitle(_ value: Float) -> String {
        if abs(value - 1.0) < 0.001 { return "1.0x 正常" }
        return rateText(value)
    }

    // MARK: - 播放控制

    private func setup() {
        currentIndex = episodeIndex
        currentTitle = title
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        load(urlString: urlString, title: title)
    }

    private func load(urlString raw: String, title: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            loadFailed = true
            RexLog.warn(.app, "播放地址无效: \(trimmed.prefix(80))")
            return
        }
        loadFailed = false
        var options: [String: Any] = [:]
        if !headers.isEmpty {
            // 部分 CDN 校验 Referer / User-Agent，带上网盘与站点要求的请求头
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options.isEmpty ? nil : options)
        let item = AVPlayerItem(asset: asset)
        let p: AVPlayer
        if let existing = player {
            p = existing
        } else {
            p = AVPlayer()
            player = p
            attachTimeObserver(to: p)
        }
        p.replaceCurrentItem(with: item)
        currentTime = 0
        duration = 0
        p.playImmediately(atRate: rate)
        isPlaying = true
        showControls()
        RexLog.info(.app, "开始播放 \(title) · \(url.host ?? "") \(headers.isEmpty ? "" : "带请求头")")
    }

    private func attachTimeObserver(to p: AVPlayer) {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = p.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            guard !isSeeking else { return }
            if time.seconds.isFinite { currentTime = max(0, time.seconds) }
            if let d = p.currentItem?.duration.seconds, d.isFinite, d > 0 {
                duration = d
            }
            let playing = p.timeControlStatus != .paused
            if isPlaying != playing { isPlaying = playing }
            let buffering = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
            if isBuffering != buffering { isBuffering = buffering }
        }
    }

    private func removeTimeObserver() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
    }

    private func togglePlay() {
        guard let p = player else { return }
        showControls()
        if p.timeControlStatus == .paused {
            if duration > 0 && currentTime >= duration - 0.3 {
                p.seek(to: .zero)
                currentTime = 0
            }
            p.playImmediately(atRate: rate)
            isPlaying = true
        } else {
            p.pause()
            isPlaying = false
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

    private func selectEpisode(_ index: Int) {
        guard episodes.indices.contains(index) else { return }
        let ep = episodes[index]
        showEpisodes = false
        let nextTitle = [hit?.title ?? "", ep.name].filter { !$0.isEmpty }.joined(separator: " ")
        if ep.url.hasPrefix("catvod|") {
            guard let hit = hit, !isResolvingEpisode else { return }
            isResolvingEpisode = true
            Task {
                let resolved = await CatSourceService.shared.resolvePlay(hit: hit, episode: ep)
                await MainActor.run {
                    isResolvingEpisode = false
                    guard let resolved = resolved else { return }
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

    private var seekBinding: Binding<Double> {
        Binding(
            get: { currentTime },
            set: { newValue in currentTime = newValue }
        )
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
