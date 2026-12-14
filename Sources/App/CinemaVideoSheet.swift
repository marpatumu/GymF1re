import AVFoundation
import SwiftUI
import UIKit

struct CinemaVideoSheet: View {
    let exercise: ExerciseDefinition
    let mediaStore: MediaStore
    let onClose: () -> Void
    @State private var player: AVPlayer?
    @State private var activeSource: VideoPlaySource?
    @State private var isPlaying = true
    @State private var isMuted: Bool
    @State private var isLooping = true
    @State private var playbackRate: Float = 1.0
    @State private var currentTime: Double = 0
    @State private var duration: Double = 1
    @State private var isScrubbing = false
    @State private var showHUD = true
    @State private var seekFlashText: String?
    @State private var timeObserver: Any?
    @State private var endObserver: NSObjectProtocol?
    @State private var loadTask: Task<Void, Never>?

    init(exercise: ExerciseDefinition, mediaStore: MediaStore, defaultMuted: Bool, onClose: @escaping () -> Void) {
        self.exercise = exercise
        self.mediaStore = mediaStore
        self.onClose = onClose
        _isMuted = State(initialValue: defaultMuted)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            GeometryReader { area in
                VStack(spacing: 0) {
                    videoStage
                    ViewThatFits(in: .vertical) {
                        techniquePanel.fixedSize(horizontal: false, vertical: true)
                        ScrollView { techniquePanel }
                    }
                    .frame(maxHeight: area.size.height * 0.42, alignment: .bottom)
                }
            }
        }
        .background(Color(red: 7/255, green: 8/255, blue: 12/255).ignoresSafeArea())
        .accessibilityAction(.escape, close)
        .preferredColorScheme(.dark)
        .onAppear(perform: loadOrDownloadVideo)
        .onDisappear(perform: teardownPlayer)
    }

    private func close() {
        loadTask?.cancel()
        isPlaying = false
        player?.pause()
        onClose()
    }

    private var videoStage: some View {
        GeometryReader { geo in
            ZStack {
                if let player {
                    CinemaPlayerLayerView(player: player)
                        .allowsHitTesting(false)

                    // Gesture layer for single-tap HUD toggle & double-tap seek
                    HStack(spacing: 0) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { seek(by: -5) }
                            .onTapGesture(count: 1) { toggleHUD() }
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { seek(by: 5) }
                            .onTapGesture(count: 1) { toggleHUD() }
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 20).onEnded { drag in
                            if drag.translation.height > 80 && drag.translation.height > abs(drag.translation.width) * 1.5 {
                                close()
                            }
                        }
                    )

                    if let flash = seekFlashText {
                        Text(flash)
                            .font(.headline.weight(.black).monospacedDigit())
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .liquidGlassCapsule(tint: EmberTheme.ember, interactive: false)
                            .allowsHitTesting(false)
                            .transition(.scale.combined(with: .opacity))
                    }

                    if showHUD {
                        VStack {
                            Spacer()
                            bottomControlHUD
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 14)
                        .transition(.opacity)
                    }
                } else {
                    mediaPlaceholderView
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private var mediaPlaceholderView: some View {
        let state = mediaStore.videoState(for: exercise.id)
        let entry = mediaStore.mediaEntry(for: exercise.id)
        let sizeText = entry?.video.map { MediaStore.formatBytes(Int64($0.byteCount)) } ?? ""

        VStack(spacing: 16) {
            ZStack {
                if let img = PosterImageCache.image(for: mediaStore.posterURL(for: exercise.id)) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.black.opacity(0.35))
                                .allowsHitTesting(false)
                        )
                        .padding(.horizontal, 24)
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 220)
                        .padding(.horizontal, 24)
                }

                switch state {
                case .downloading(let progress):
                    VStack(spacing: 10) {
                        EmberProgressRing(progress: progress, size: 58, lineWidth: 5)
                            .overlay(
                                Text("\(Int((progress * 100).rounded()))%")
                                    .font(.caption.weight(.black).monospacedDigit())
                                    .foregroundStyle(Color.white)
                            )
                        Text("正在下载示范视频 \(sizeText)")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.white)
                        Button("取消") {
                            mediaStore.cancelDownload(for: exercise.id)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .buttonStyle(.plain)
                    }
                    .padding(18)
                    .liquidGlassRounded(22, interactive: true)

                case .failed(let message):
                    VStack(spacing: 10) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(EmberTheme.emberGlow)
                        Text(message)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .multilineTextAlignment(.center)
                        Button {
                            triggerDownload(pinOffline: true)
                        } label: {
                            Label("重试下载", systemImage: "arrow.clockwise")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(EmberTheme.ember, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cinema-retry-download")
                    }
                    .padding(18)
                    .liquidGlassRounded(22, interactive: true)

                case .noVideo:
                    VStack(spacing: 8) {
                        Image(systemName: "text.book.closed.fill")
                            .font(.title2)
                            .foregroundStyle(Color.white.opacity(0.75))
                        Text("该动作暂无示范视频，请参考下方要点")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    .padding(18)
                    .liquidGlassRounded(22, interactive: false)

                case .notDownloaded, .offline, .cached:
                    VStack(spacing: 10) {
                        Button {
                            triggerDownload(pinOffline: true)
                        } label: {
                            Label("下载并离线保存 \(sizeText)", systemImage: "arrow.down.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(EmberTheme.ember, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cinema-download-button")

                        Text(mediaStore.isNetworkConnected
                             ? "下载一次后将永久保存在本机，无网也能秒播"
                             : "当前离线 · 联网后可下载，或在设置中导入离线包")
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .liquidGlassRounded(22, interactive: true)
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                EmberBadge(
                    text: exercise.subRegion.isEmpty ? exercise.muscle.title : "\(exercise.muscle.title) · \(exercise.subRegion)",
                    foreground: EmberTheme.emberGlow,
                    background: EmberTheme.ember.opacity(0.24)
                )
                Text(exercise.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlassCapsule(interactive: false)

            Spacer(minLength: 8)

            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.14), in: Circle())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            .accessibilityLabel("关闭视频")
            .accessibilityIdentifier("cinema-close-button")
        }
    }

    private var bottomControlHUD: some View {
        LiquidGlassCluster(spacing: 10) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Text(formatTime(currentTime))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(width: 36, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { currentTime },
                            set: { newVal in
                                currentTime = newVal
                                player?.seek(to: CMTime(seconds: newVal, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                            }
                        ),
                        in: 0...max(0.5, duration),
                        onEditingChanged: { editing in
                            isScrubbing = editing
                        }
                    )
                    .tint(EmberTheme.ember)

                    Text(formatTime(duration))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .frame(width: 36, alignment: .trailing)
                }

                HStack(spacing: 10) {
                    Button { seek(by: -5) } label: {
                        Image(systemName: "gobackward.5")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)

                    Button { togglePlayPause() } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline.weight(.black))
                            .foregroundStyle(Color.white)
                            .frame(width: 44, height: 36)
                            .background(EmberTheme.ember, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cinema-play-pause")

                    Button { seek(by: 5) } label: {
                        Image(systemName: "goforward.5")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    Button { cycleSpeed() } label: {
                        Text(speedLabel)
                            .font(.caption.monospacedDigit().weight(.bold))
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button { isLooping.toggle() } label: {
                        Image(systemName: "repeat")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isLooping ? EmberTheme.emberGlow : Color.white.opacity(0.5))
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("循环播放")

                    Button { toggleMute() } label: {
                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isMuted ? Color.white.opacity(0.7) : EmberTheme.emberGlow)
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isMuted ? "取消静音" : "静音")
                }
                .foregroundStyle(Color.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .liquidGlassRounded(24, interactive: true)
        }
    }

    private var techniquePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                EmberBadge(text: "休 \(WeightFormatter.restLabel(exercise.defaultRestSeconds))", foreground: Color.white.opacity(0.85), background: Color.white.opacity(0.10))
                if !exercise.equipment.isEmpty {
                    EmberBadge(text: exercise.equipmentSummary, foreground: Color.white.opacity(0.85), background: Color.white.opacity(0.10))
                }
                statusBadge
                Spacer()
                if isMuted && player != nil {
                    Text("静音不打断音乐")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("动作要点")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(EmberTheme.emberGlow)
                Text(exercise.technique)
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !exercise.commonMistakes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("避坑提示")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.orange)
                    ForEach(Array(exercise.commonMistakes.prefix(2).enumerated()), id: \.offset) { _, pitfall in
                        Text("• \(pitfall)")
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "scalemass.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.6))
                Text(exercise.recordingRule)
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.72))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 15/255, green: 17/255, blue: 23/255))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 0.75).allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let activeSource {
            EmberBadge(
                text: activeSource.badgeText,
                icon: "checkmark.seal.fill",
                foreground: Color(red: 52/255, green: 211/255, blue: 153/255),
                background: Color(red: 52/255, green: 211/255, blue: 153/255).opacity(0.16)
            )
        } else {
            switch mediaStore.videoState(for: exercise.id) {
            case .downloading:
                EmberBadge(text: "下载中", icon: "arrow.down.circle", foreground: EmberTheme.emberGlow, background: EmberTheme.ember.opacity(0.2))
            case .noVideo:
                EmberBadge(text: "纯文字", foreground: Color.white.opacity(0.7), background: Color.white.opacity(0.10))
            default:
                EmberBadge(text: "未离线", icon: "icloud.and.arrow.down", foreground: Color.white.opacity(0.75), background: Color.white.opacity(0.10))
            }
        }
    }

    private var speedLabel: String {
        if abs(playbackRate - 0.5) < 0.05 { return "0.5×" }
        if abs(playbackRate - 0.75) < 0.05 { return "0.75×" }
        return "1.0×"
    }

    private func loadOrDownloadVideo() {
        if let local = mediaStore.resolvePlayableVideo(for: exercise.id) {
            startPlayer(with: local)
            return
        }
        // In UI tests on slim IPA (no network guarantee), keep clean offline fallback ready without blocking tests.
        guard !AppStore.isUITesting else { return }
        if mediaStore.isNetworkConnected {
            triggerDownload(pinOffline: false)
        }
    }

    private func triggerDownload(pinOffline: Bool) {
        loadTask?.cancel()
        loadTask = Task {
            if let downloadedURL = await mediaStore.downloadVideo(for: exercise.id, pinOffline: pinOffline),
               !Task.isCancelled {
                let source: VideoPlaySource = pinOffline ? .offlinePinned(downloadedURL) : .tempCached(downloadedURL)
                startPlayer(with: source)
            }
        }
    }

    private func startPlayer(with source: VideoPlaySource) {
        teardownPlayerOnly()
        activeSource = source
        AudioSessionHelper.configure(muted: isMuted)
        let item = AVPlayerItem(url: source.url)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.isMuted = isMuted
        avPlayer.actionAtItemEnd = .none

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            Task { @MainActor in
                if !isScrubbing {
                    currentTime = max(0, time.seconds.isFinite ? time.seconds : 0)
                }
                if let total = avPlayer.currentItem?.duration.seconds, total.isFinite, total > 0 {
                    duration = total
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                guard player === avPlayer, isPlaying else { return }
                if isLooping {
                    avPlayer.seek(to: .zero)
                    avPlayer.playImmediately(atRate: playbackRate)
                    isPlaying = true
                } else {
                    isPlaying = false
                }
            }
        }

        self.player = avPlayer
        avPlayer.playImmediately(atRate: playbackRate)
        isPlaying = true
    }

    private func teardownPlayerOnly() {
        if let observer = timeObserver, let player {
            player.removeTimeObserver(observer)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        player?.pause()
        player = nil
        timeObserver = nil
        endObserver = nil
    }

    private func teardownPlayer() {
        loadTask?.cancel()
        loadTask = nil
        teardownPlayerOnly()
        AudioSessionHelper.configure(muted: true)
    }

    private func toggleHUD() {
        withAnimation(.easeInOut(duration: 0.2)) { showHUD.toggle() }
    }

    private func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if duration > 0 && currentTime >= duration - 0.2 {
                player.seek(to: .zero)
            }
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
        }
    }

    private func seek(by delta: Double) {
        guard let player else { return }
        let next = min(max(0, duration), max(0, currentTime + delta))
        currentTime = next
        player.seek(to: CMTime(seconds: next, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        let label = delta < 0 ? "\(Int(delta))s" : "+\(Int(delta))s"
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { seekFlashText = label }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if seekFlashText == label {
                withAnimation(.easeOut(duration: 0.2)) { seekFlashText = nil }
            }
        }
    }

    private func cycleSpeed() {
        let rates: [Float] = [1.0, 0.75, 0.5]
        let idx = rates.firstIndex(where: { abs($0 - playbackRate) < 0.05 }) ?? 0
        playbackRate = rates[(idx + 1) % rates.count]
        if isPlaying {
            player?.rate = playbackRate
        }
    }

    private func toggleMute() {
        isMuted.toggle()
        AudioSessionHelper.configure(muted: isMuted)
        player?.isMuted = isMuted
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct CinemaPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
