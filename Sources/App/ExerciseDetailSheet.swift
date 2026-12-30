import SwiftUI

struct ExerciseDetailSheet: View {
    @Bindable var store: AppStore
    @State private var currentExercise: ExerciseDefinition
    @State private var presentedVideoExercise: ExerciseDefinition? = nil
    var onAddToWorkout: ((ExerciseDefinition) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    init(
        exercise: ExerciseDefinition,
        store: AppStore,
        onAddToWorkout: ((ExerciseDefinition) -> Void)? = nil
    ) {
        self.store = store
        _currentExercise = State(initialValue: exercise)
        self.onAddToWorkout = onAddToWorkout
    }

    var body: some View {
        let ex = store.exercise(currentExercise.id) ?? currentExercise
        let accent = EmberTheme.muscleColor(ex.muscle, scheme: scheme)
        let isFav = store.isFavoriteExercise(ex.id)
        let vState = store.mediaStore.videoState(for: ex.id)
        let alternatives = Array(store.alternatives(for: ex.id).filter { $0.status == .active }.prefix(6))
        let lastLog = OverloadAdvisor.lastLog(for: ex.id, before: store.today.adding(1), in: store.database.workouts)
        let bestHalfKg = store.database.workouts
            .flatMap(\.exercises)
            .filter { $0.exerciseID == ex.id }
            .map(\.maxWeightHalfKg)
            .max() ?? 0

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    heroMediaCard(exercise: ex, accent: accent, videoState: vState)
                    identityHeader(exercise: ex, accent: accent)

                    if ex.isWarmup && !ex.warmupForMuscles.isEmpty {
                        warmupTargetsCard(exercise: ex)
                    } else if !ex.isWarmup {
                        historyStrip(exercise: ex, lastLog: lastLog, bestHalfKg: bestHalfKg, accent: accent)
                    }

                    if !ex.setupSteps.isEmpty {
                        setupStepsCard(steps: ex.setupSteps, accent: accent)
                    }

                    techniqueAndRecordingCard(exercise: ex)

                    if !ex.commonMistakes.isEmpty {
                        commonMistakesCard(mistakes: ex.commonMistakes)
                    }

                    if !alternatives.isEmpty {
                        alternativesSection(alternatives: alternatives)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background { AtmosphericBackdrop() }
            .safeAreaInset(edge: .bottom) {
                bottomActionBar(exercise: ex, videoState: vState)
            }
            .navigationTitle(ex.isWarmup ? "热身指南" : "动作详解")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.toggleFavoriteExercise(ex.id)
                    } label: {
                        Image(systemName: isFav ? "heart.fill" : "heart")
                            .renderingMode(.template)
                            .font(.body.weight(.semibold))
                    }
                    .tint(isFav ? EmberTheme.ember : (scheme == .dark ? Color.white : Color.primary))
                    .accessibilityLabel(isFav ? "取消收藏" : "收藏动作")
                    .accessibilityIdentifier("detail-favorite-button")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.bold)
                        .accessibilityIdentifier("detail-close-button")
                }
            }
        }
        .fullScreenCover(item: $presentedVideoExercise) { videoExercise in
            CinemaVideoSheet(
                exercise: videoExercise,
                mediaStore: store.mediaStore,
                defaultMuted: store.database.preferences.videoMutedByDefault,
                onClose: { presentedVideoExercise = nil }
            )
        }
    }

    // MARK: - Hero Poster & Video Status

    private func heroMediaCard(exercise: ExerciseDefinition, accent: Color, videoState: VideoItemState) -> some View {
        let entry = store.mediaStore.mediaEntry(for: exercise.id)
        let sizeText = entry?.video.map { MediaStore.formatBytes(Int64($0.byteCount)) } ?? ""

        return Button {
            presentedVideoExercise = exercise
        } label: {
            GeometryReader { geo in
                ZStack {
                    OfflinePosterView(
                        exerciseID: exercise.id,
                        mediaStore: store.mediaStore,
                        width: geo.size.width,
                        height: 204,
                        cornerRadius: 24,
                        showPlayBadge: false
                    )

                    LinearGradient(
                        colors: [Color.black.opacity(0.15), Color.black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .allowsHitTesting(false)

                    VStack {
                        HStack {
                            EmberBadge(
                                text: exercise.subRegion.isEmpty ? exercise.muscle.title : "\(exercise.muscle.title) · \(exercise.subRegion)",
                                foreground: Color.white,
                                background: accent.opacity(0.88)
                            )
                            Spacer()
                            heroVideoStateBadge(videoState, sizeText: sizeText)
                        }
                        Spacer()
                        HStack {
                            if let author = entry?.author, !author.isEmpty {
                                Label("示范：\(author)", systemImage: "person.crop.circle")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.white.opacity(0.85))
                                    .lineLimit(1)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                Image(systemName: videoState == .noVideo ? "text.book.closed.fill" : "play.fill")
                                    .font(.caption.weight(.black))
                                Text(videoState.isPlayableLocally ? "立即播放" : (videoState == .noVideo ? "查看文字模式" : "观看示范"))
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(EmberTheme.ember, in: Capsule())
                        }
                    }
                    .padding(14)
                }
            }
            .frame(height: 204)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail-hero-play")
    }

    @ViewBuilder
    private func heroVideoStateBadge(_ state: VideoItemState, sizeText: String) -> some View {
        switch state {
        case .offline:
            EmberBadge(
                text: "已离线",
                icon: "checkmark.circle.fill",
                foreground: Color(red: 52/255, green: 211/255, blue: 153/255),
                background: Color.black.opacity(0.60)
            )
        case .cached:
            EmberBadge(
                text: "已缓存",
                icon: "bolt.circle.fill",
                foreground: Color.cyan,
                background: Color.black.opacity(0.60)
            )
        case .downloading(let progress):
            EmberBadge(
                text: "下载中 \(Int((progress * 100).rounded()))%",
                foreground: EmberTheme.emberGlow,
                background: Color.black.opacity(0.65)
            )
        case .noVideo:
            EmberBadge(text: "文字详解", foreground: Color.white.opacity(0.85), background: Color.black.opacity(0.55))
        case .notDownloaded, .failed:
            EmberBadge(
                text: sizeText.isEmpty ? "云端示范" : "云端 \(sizeText)",
                icon: "icloud.and.arrow.down",
                foreground: Color.white.opacity(0.90),
                background: Color.black.opacity(0.60)
            )
        }
    }

    // MARK: - Identity & Tags

    private func identityHeader(exercise: ExerciseDefinition, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(exercise.name)
                .font(.title2.weight(.black))
                .foregroundStyle(Color.primary)
                .accessibilityIdentifier("detail-exercise-name")

            if !exercise.aliases.isEmpty {
                Text("俗称 / 别名：\(exercise.aliases.prefix(4).joined(separator: " · "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if exercise.status == .deprecated {
                        EmberBadge(text: "已下线动作", foreground: Color.secondary, background: EmberTheme.elevated(scheme))
                    }
                    EmberBadge(text: exercise.difficulty.title, foreground: accent, background: accent.opacity(0.14))
                    EmberBadge(text: exercise.role, foreground: Color.primary, background: EmberTheme.elevated(scheme))
                    if exercise.unilateral {
                        EmberBadge(text: "单边动作", icon: "arrow.left.arrow.right", foreground: EmberTheme.accentInk(scheme), background: EmberTheme.ember.opacity(0.14))
                    }
                    EmberBadge(
                        text: exercise.isWarmup ? "建议组休 \(exercise.defaultRestSeconds)s" : "建议休 \(WeightFormatter.restLabel(exercise.defaultRestSeconds))",
                        icon: "timer",
                        foreground: Color.primary,
                        background: EmberTheme.elevated(scheme)
                    )
                    ForEach(exercise.equipment, id: \.self) { eq in
                        EmberBadge(text: eq, foreground: Color.secondary, background: EmberTheme.elevated(scheme))
                    }
                }
            }
        }
    }

    // MARK: - Warmup Target Muscles

    private func warmupTargetsCard(exercise: ExerciseDefinition) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("适用练前部位", systemImage: "flame.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EmberTheme.muscleColor(.warmup, scheme: scheme))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(exercise.warmupForMuscles) { target in
                        let c = EmberTheme.muscleColor(target, scheme: scheme)
                        EmberBadge(text: "练\(target.title)前推荐", foreground: c, background: c.opacity(0.15))
                    }
                }
            }
        }
        .surfaceCard(padding: 14, radius: 20)
    }

    // MARK: - Personal Record / History Strip

    private func historyStrip(exercise: ExerciseDefinition, lastLog: ExerciseLog?, bestHalfKg: Int, accent: Color) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("历史最佳")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(bestHalfKg > 0 ? WeightFormatter.kgString(fromHalfKg: bestHalfKg) : (exercise.isBodyweight ? "徒手自重" : "尚无记录"))
                    .font(.headline.weight(.black).monospacedDigit())
                    .foregroundStyle(bestHalfKg > 0 ? accent : Color.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider().frame(height: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text("最近一次")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let lastLog, let topSet = lastLog.completedWorkingSets.max(by: { $0.weightHalfKg < $1.weightHalfKg }) {
                    Text("\(WeightFormatter.kgString(fromHalfKg: topSet.weightHalfKg)) × \(topSet.reps)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                } else {
                    Text("加入训练后自动追踪")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .surfaceCard(padding: 14, radius: 20)
    }

    // MARK: - Setup Steps

    private func setupStepsCard(steps: [String], accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("器械调节与准备", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color.primary)

            ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(idx + 1)")
                        .font(.caption2.weight(.black).monospacedDigit())
                        .foregroundStyle(accent)
                        .frame(width: 22, height: 22)
                        .background(accent.opacity(0.16), in: Circle())
                    Text(step)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .surfaceCard(padding: 16, radius: 22)
    }

    // MARK: - Technique & Recording Rule

    private func techniqueAndRecordingCard(exercise: ExerciseDefinition) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("核心动作要点", systemImage: "bolt.heart.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(EmberTheme.accentInk(scheme))

            Text(exercise.technique)
                .font(.subheadline)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: exercise.isWarmup ? "clock.badge.checkmark" : "scalemass.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                Text(exercise.recordingRule)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .surfaceCard(padding: 16, radius: 22)
    }

    // MARK: - Common Mistakes (Pitfall Guide)

    private func commonMistakesCard(mistakes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("常见代偿与避坑", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color.orange)

            ForEach(Array(mistakes.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(Color.orange.opacity(0.85))
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)
                    Text(item)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary.opacity(0.90))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(scheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.85)
                .allowsHitTesting(false)
        )
    }

    // MARK: - Smart Alternatives

    private func alternativesSection(alternatives: [ExerciseDefinition]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("同肌群替代动作")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color.primary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(alternatives) { alt in
                        Button {
                            let resolved = store.exercise(alt.id) ?? alt
                            guard resolved.status == .active else { return }
                            withAnimation(.easeInOut(duration: 0.2)) {
                                currentExercise = resolved
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                OfflinePosterView(
                                    exerciseID: alt.id,
                                    mediaStore: store.mediaStore,
                                    width: 128,
                                    height: 76,
                                    cornerRadius: 12
                                )
                                Text(alt.name)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(alt.equipment.first ?? alt.muscle.title)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 128, alignment: .leading)
                            .surfaceCard(padding: 8, radius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Sticky Bottom Action Bar

    private func bottomActionBar(exercise: ExerciseDefinition, videoState: VideoItemState) -> some View {
        let canAddToWorkout = store.database.activeWorkout != nil && exercise.status == .active
        return HStack(spacing: 10) {
            if exercise.status == .active && !videoState.isPlayableLocally && videoState != .noVideo {
                Button {
                    Task { _ = await store.mediaStore.downloadVideo(for: exercise.id, pinOffline: true) }
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title3.weight(.semibold))
                        .frame(width: 48, height: 46)
                }
                .gymGlassButton(prominent: false)
                .accessibilityLabel("下载并离线保存")
            }

            Button {
                presentedVideoExercise = exercise
            } label: {
                Label(videoState.isPlayableLocally ? "播放示范视频" : "打开视频讲解", systemImage: "play.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .gymGlassButton(prominent: !canAddToWorkout)
            .tint(EmberTheme.ember)
            .accessibilityIdentifier("detail-play-video")

            if canAddToWorkout {
                Button {
                    if let onAddToWorkout {
                        onAddToWorkout(exercise)
                    } else {
                        store.addExerciseToActiveWorkout(
                            exercise,
                            sets: exercise.isWarmup ? 2 : 3,
                            reps: exercise.isWarmup ? 15 : 10
                        )
                    }
                    dismiss()
                } label: {
                    Label("加入训练", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .gymGlassButton(prominent: true)
                .tint(EmberTheme.ember)
                .accessibilityIdentifier("detail-add-to-workout")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}
