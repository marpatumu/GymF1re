import AVFoundation
import SwiftUI
import UIKit

struct CinemaVideoSheet: View {
    let exercise: ExerciseDefinition
    let catalog: BundledMediaCatalog
    let onClose: () -> Void
    @State private var player: AVPlayer?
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

    init(exercise: ExerciseDefinition, catalog: BundledMediaCatalog, defaultMuted: Bool, onClose: @escaping () -> Void) {
        self.exercise = exercise
        self.catalog = catalog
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
                    .frame(maxHeight: area.size.height * 0.4, alignment: .bottom)
                }
            }
        }
        .background(Color(red: 7/255, green: 8/255, blue: 12/255).ignoresSafeArea())
        .accessibilityAction(.escape, close)
        .preferredColorScheme(.dark)
        .onAppear(perform: setupPlayer)
        .onDisappear(perform: teardownPlayer)
    }

    private func close() {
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
                } else {
                    offlineFallbackView
                }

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
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private var offlineFallbackView: some View {
        VStack(spacing: 12) {
            if let img = PosterImageCache.image(for: catalog.posterURL(for: exercise.id)) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 24)
            }
            Label("未找到离线示范视频", systemImage: "film.stack")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.75))
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                EmberBadge(
                    text: exercise.muscle.title,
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
                EmberBadge(text: "离线高清", icon: "checkmark.seal.fill", foreground: Color(red: 52/255, green: 211/255, blue: 153/255), background: Color(red: 52/255, green: 211/255, blue: 153/255).opacity(0.16))
                Spacer()
                if isMuted {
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

    private var speedLabel: String {
        if abs(playbackRate - 0.5) < 0.05 { return "0.5×" }
        if abs(playbackRate - 0.75) < 0.05 { return "0.75×" }
        return "1.0×"
    }

    private func setupPlayer() {
        AudioSessionHelper.configure(muted: isMuted)
        guard let url = catalog.videoURL(for: exercise.id) else { return }
        let item = AVPlayerItem(url: url)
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

    private func teardownPlayer() {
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
