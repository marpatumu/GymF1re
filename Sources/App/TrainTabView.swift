import SwiftUI

struct TrainTabView: View {
    private enum TrainModal: Identifiable {
        case swapExercise(Int)
        case addExercise
        case exerciseDetail(ExerciseDefinition)
        case editNote(id: String, name: String)
        case upcomingPreview(DayPlan)
        case share(CompletedWorkout)

        var id: String {
            switch self {
            case .swapExercise(let idx): "swap-\(idx)"
            case .addExercise: "add-exercise"
            case .exerciseDetail(let def): "detail-\(def.id)"
            case .editNote(let id, _): "note-\(id)"
            case .upcomingPreview(let plan): "upcoming-\(plan.day.id)"
            case .share(let workout): "share-\(workout.id)"
            }
        }
    }

    @Bindable var store: AppStore
    @State private var activeModal: TrainModal? = nil
    @State private var inlineEditTarget: SetEditTarget? = nil
    @State private var expandedCompletedIDs: Set<UUID> = []
    @State private var pendingRemoveExerciseIndex: Int? = nil
    @State private var confirmingDiscard = false
    @State private var warmupExpanded = false
    @State private var completedWarmupDay: Day? = nil
    @State private var completedWarmupIDs: Set<String> = []
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func setInlineEdit(_ target: SetEditTarget?) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            inlineEditTarget = target
        }
    }

    private var completedActiveExerciseIDs: Set<UUID> {
        Set((store.database.activeWorkout?.exercises ?? []).filter(\.isAllTargetSetsDone).map(\.id))
    }

    var body: some View {
        let plan = store.todayPlan
        let todayWarmups = store.warmupsForToday()
        let isTempRest = store.database.isTemporaryRest(plan.day)
        let showsRestPoster = store.database.activeWorkout == nil
            && (isTempRest || (plan.completedWorkout == nil && plan.template == nil && plan.isRestDay))

        Group {
            if showsRestPoster {
                RestDayEmberView(
                    day: plan.day,
                    isTemporaryRest: isTempRest,
                    store: store
                ) { nextPlan in
                    activeModal = .upcomingPreview(nextPlan)
                }
                .transition(reduceMotion ? .identity : .opacity)
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if let active = store.database.activeWorkout {
                                activeWorkoutHeader(active)
                                if !todayWarmups.isEmpty {
                                    preWorkoutWarmupCard(warmups: todayWarmups)
                                }
                                activeExercisesList(active, scrollProxy: scrollProxy)
                                activeFooterActions(active)
                            } else {
                                launchpadHero(plan)
                                if let done = plan.completedWorkout {
                                    completedTodaySummary(done)
                                } else if let template = plan.template {
                                    if !todayWarmups.isEmpty {
                                        preWorkoutWarmupCard(warmups: todayWarmups)
                                    }
                                    templatePreviewList(template)
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, store.database.activeWorkout != nil ? 110 : 36)
                    }
                    .background { AtmosphericBackdrop() }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if let target = inlineEditTarget,
                           let active = store.database.activeWorkout,
                           active.exercises.indices.contains(target.exerciseIndex),
                           active.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) {
                            InlineSetEditorDock(
                                store: store,
                                target: target,
                                onSwitchField: { nextField in
                                    setInlineEdit(SetEditTarget(
                                        exerciseIndex: target.exerciseIndex,
                                        setIndex: target.setIndex,
                                        field: nextField
                                    ))
                                },
                                onDeleteSet: store.canRemoveSet(exerciseIndex: target.exerciseIndex, setIndex: target.setIndex) ? {
                                    let exIdx = target.exerciseIndex
                                    let setIdx = target.setIndex
                                    setInlineEdit(nil)
                                    store.removeSet(exerciseIndex: exIdx, setIndex: setIdx)
                                } : nil,
                                onDismiss: {
                                    setInlineEdit(nil)
                                }
                            )
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .navigationTitle(AppBrand.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbarColorScheme(showsRestPoster ? .dark : nil, for: .navigationBar)
        .toolbarColorScheme(showsRestPoster ? .dark : nil, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsSheet(store: store)
                } label: {
                    Image(systemName: "gearshape.fill")
                }
                .accessibilityLabel("设置")
                .accessibilityIdentifier("open-settings")
            }
        }
        .confirmationDialog(
            "移除该动作？",
            isPresented: Binding(
                get: { pendingRemoveExerciseIndex != nil },
                set: { if !$0 { pendingRemoveExerciseIndex = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let idx = pendingRemoveExerciseIndex,
               let active = store.database.activeWorkout,
               active.exercises.indices.contains(idx) {
                Button("移除「\(active.exercises[idx].exerciseName)」", role: .destructive) {
                    setInlineEdit(nil)
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                        store.removeExerciseFromActiveWorkout(at: idx)
                    }
                    pendingRemoveExerciseIndex = nil
                }
            }
            Button("保留", role: .cancel) { pendingRemoveExerciseIndex = nil }
        } message: {
            Text("该动作已有打勾记录，仅从本次训练移除，不影响后续计划。")
        }
        .sheet(item: $activeModal) { modal in
            switch modal {
            case .share(let workout):
                WorkoutShareSheet(workout: workout)
            case .swapExercise(let idx):
                if let active = store.database.activeWorkout, active.exercises.indices.contains(idx) {
                    SwapExerciseSheet(
                        current: active.exercises[idx],
                        store: store
                    ) { chosen in
                        setInlineEdit(nil)
                        store.swapExercise(at: idx, with: chosen)
                        activeModal = nil
                    }
                    .presentationDetents([.medium, .large])
                }
            case .addExercise:
                AddExercisePickerSheet(store: store) { chosen, sets, reps in
                    store.addExerciseToActiveWorkout(chosen, sets: sets, reps: reps)
                    activeModal = nil
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            case .exerciseDetail(let def):
                ExerciseDetailSheet(exercise: def, store: store)
            case .editNote(let id, let name):
                ExerciseNoteEditorSheet(
                    exerciseID: id,
                    exerciseName: name,
                    store: store
                )
                .presentationDetents([.height(280), .medium])
                .presentationDragIndicator(.visible)
            case .upcomingPreview(let nextPlan):
                UpcomingWorkoutPreviewSheet(
                    plan: nextPlan,
                    today: store.today,
                    isTemporaryRest: store.database.isTemporaryRest(store.today),
                    store: store
                )
            }
        }
        .onAppear {
            if completedWarmupDay != store.today {
                completedWarmupDay = store.today
                completedWarmupIDs.removeAll()
            }
        }
        .onDisappear {
            setInlineEdit(nil)
        }
        .onChange(of: store.database.activeWorkout?.id) { _, _ in
            setInlineEdit(nil)
            expandedCompletedIDs.removeAll()
        }
        .onChange(of: completedActiveExerciseIDs) { _, completedIDs in
            expandedCompletedIDs = expandedCompletedIDs.intersection(completedIDs)
        }
        .onChange(of: store.today) { _, newDay in
            if completedWarmupDay != newDay {
                completedWarmupDay = newDay
                completedWarmupIDs.removeAll()
            }
        }
    }

    // MARK: - Launchpad (Pre-Workout)

    private func launchpadHero(_ plan: DayPlan) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("\(store.today.short) · \(store.today.weekdayTitle)")
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(Color.white.opacity(0.65))
                Spacer(minLength: 4)
                EmberBadge(
                    text: plan.state.title,
                    foreground: plan.state == .completed ? Color.black : Color.white,
                    background: plan.state == .completed ? EmberTheme.emberGlow : Color.white.opacity(0.14)
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(plan.displayTitle)
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)

                if let done = plan.completedWorkout {
                    Text("今日已练 \(done.totalCompletedSets) 组 · 共 \(WeightFormatter.tonnageString(fromHalfKg: done.totalTonnageHalfKg))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EmberTheme.emberGlow)
                } else if let tmpl = plan.template {
                    Text("\(tmpl.exercises.count) 个动作 · \(tmpl.totalSets) 组 · 约 \(tmpl.estimatedMinutes) 分钟")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EmberTheme.emberGlow)
                } else {
                    Text("今天没有安排训练")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.75))
                }
            }

            if store.database.preferences.scheduleMode == .rollingThreeOnOneOff {
                rollingOrbit(step: plan.stepInBlock, isRest: plan.isRestDay, completed: plan.state == .completed)
            }

            if let done = plan.completedWorkout, !done.exercises.isEmpty {
                if done.totalCompletedSets > 0 {
                    Button {
                        activeModal = .share(done)
                    } label: {
                        Label("分享打卡图", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .gymGlassButton(prominent: !done.isPartial)
                    .accessibilityIdentifier("share-today-workout")
                }
                Button {
                    store.resumeTodayWorkout(done.id)
                } label: {
                    Label(done.isPartial ? "继续训练" : "撤销完成，继续训练", systemImage: "arrow.uturn.backward")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .gymGlassButton(prominent: done.isPartial)
                .accessibilityIdentifier("resume-today-workout")
            } else if let tmpl = plan.template, plan.completedWorkout == nil {
                Button {
                    store.startWorkout(template: tmpl)
                } label: {
                    HStack(spacing: 8) {
                        Image("LaunchMark").renderingMode(.template)
                            .resizable().scaledToFit().frame(width: 22, height: 19)
                            .accessibilityHidden(true)
                        Text("开始今日训练")
                    }
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .gymGlassButton(prominent: true)
                .tint(EmberTheme.ember)
                .accessibilityIdentifier("start-workout-button")
                if plan.state == .ready {
                    Button {
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.32)) {
                            store.setTemporaryRest(true, on: plan.day)
                        }
                    } label: {
                        Label("今天练不了", systemImage: "moon.stars")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.8))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("标记今天临时休息，今天内可撤销")
                    .accessibilityIdentifier("temporary-rest")
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topLeading) {
                Color(red: 14/255, green: 15/255, blue: 20/255)
                RadialGradient(
                    colors: [EmberTheme.ember.opacity(plan.isRestDay ? 0.14 : 0.32), Color.clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 240
                )
            }
            .clipShape(shape)
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1
            )
            .allowsHitTesting(false)
        )
        .shadow(color: EmberTheme.ember.opacity(scheme == .dark ? 0.18 : 0.14), radius: 22, y: 10)
    }

    private func rollingOrbit(step: Int, isRest: Bool, completed: Bool) -> some View {
        let nodes: [(idx: Int, title: String, icon: String)] = [
            (1, "胸", "flame.fill"),
            (2, "背", "figure.strengthtraining.traditional"),
            (3, "肩", "bolt.fill"),
            (0, "休", "moon.stars.fill"),
        ]
        return HStack(spacing: 8) {
            ForEach(nodes, id: \.idx) { node in
                let isCurrent = isRest ? (node.idx == 0) : (node.idx == step)
                let isDone = (isRest && node.idx != 0) || (!isRest && node.idx > 0 && node.idx < step) || (isCurrent && completed)
                HStack(spacing: 4) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : node.icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isCurrent ? EmberTheme.emberGlow : (isDone ? EmberTheme.emberGlow.opacity(0.75) : Color.white.opacity(0.32)))
                    Text(node.title)
                        .font(.caption2.weight(isCurrent ? .black : .semibold))
                        .foregroundStyle(isCurrent ? Color.white : Color.white.opacity(isDone ? 0.78 : 0.45))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(isCurrent ? Color.white.opacity(0.16) : Color.white.opacity(0.06))
                )
                .overlay(
                    Capsule().strokeBorder(isCurrent ? EmberTheme.emberGlow.opacity(0.7) : Color.clear, lineWidth: 1)
                        .allowsHitTesting(false)
                )
            }
        }
    }

    private func preWorkoutWarmupCard(warmups: [ExerciseDefinition]) -> some View {
        let teal = EmberTheme.muscleColor(.warmup, scheme: scheme)
        let doneCount = warmups.filter { completedWarmupIDs.contains($0.id) }.count

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    warmupExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "figure.flexibility")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(teal)
                        .frame(width: 34, height: 34)
                        .background(teal.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("练前分部位热身")
                                .font(.subheadline.weight(.heavy))
                                .foregroundStyle(Color.primary)
                            EmberBadge(
                                text: doneCount > 0 ? "已完成 \(doneCount)/\(warmups.count)" : "\(warmups.count) 项 · 约 5 分",
                                foreground: teal,
                                background: teal.opacity(0.14)
                            )
                        }
                        Text(warmups.prefix(3).map(\.name).joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: warmupExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today-warmup-toggle")

            if warmupExpanded {
                Divider()
                VStack(spacing: 8) {
                    ForEach(warmups) { item in
                        let isDone = completedWarmupIDs.contains(item.id)
                        HStack(spacing: 10) {
                            Button {
                                if completedWarmupDay != store.today {
                                    completedWarmupDay = store.today
                                    completedWarmupIDs.removeAll()
                                }
                                if isDone {
                                    completedWarmupIDs.remove(item.id)
                                } else {
                                    completedWarmupIDs.insert(item.id)
                                }
                            } label: {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(isDone ? teal : Color.secondary.opacity(0.5))
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)

                            Button {
                                activeModal = .exerciseDetail(item)
                            } label: {
                                HStack(spacing: 10) {
                                    OfflinePosterView(
                                        exerciseID: item.id,
                                        mediaStore: store.mediaStore,
                                        width: 52,
                                        height: 38,
                                        cornerRadius: 9
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.footnote.weight(.bold))
                                            .foregroundStyle(isDone ? Color.secondary : Color.primary)
                                            .strikethrough(isDone, color: Color.secondary)
                                            .lineLimit(1)
                                        Text(item.recordingRule)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 2)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .surfaceCard(padding: 14, radius: 22)
    }

    private func templatePreviewList(_ template: WorkoutTemplate) -> some View {
        let exerciseIDs = template.exercises.map(\.exerciseID)
        let status = store.mediaStore.offlineCount(for: exerciseIDs)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日动作")
                    .font(.title3.weight(.heavy))
                Spacer()
                Text("点文字看详解 · 点播放看示范")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if status.total > 0 {
                HStack(spacing: 8) {
                    if status.ready >= status.total {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(red: 52/255, green: 211/255, blue: 153/255))
                        Text("今日示范已离线就绪（\(status.ready)/\(status.total)）")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        Image(systemName: "icloud.and.arrow.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                        Text("示范视频已离线 \(status.ready) / \(status.total)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        if store.mediaStore.isBatchDownloading {
                            Text("准备中 \(store.mediaStore.batchDoneCount)/\(store.mediaStore.batchTotalCount)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(EmberTheme.accentInk(scheme))
                        } else {
                            Button("下载剩余") {
                                store.prepareTodayVideosNow()
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("train-download-today-videos")
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(EmberTheme.card(scheme).opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75)
                        .allowsHitTesting(false)
                )
            }

            ForEach(template.exercises) { planned in
                if let def = store.exercise(planned.exerciseID) {
                    let advice = OverloadAdvisor.suggest(
                        for: planned,
                        before: store.today,
                        in: store.database.workouts,
                        catalog: store.exerciseCatalog,
                        isDeload: template.phaseIndex == 3
                    )
                    let accent = EmberTheme.muscleColor(def.muscle, scheme: scheme)
                    HStack(spacing: 12) {
                        Button {
                            store.openVideo(exerciseID: def.id)
                        } label: {
                            OfflinePosterView(exerciseID: def.id, mediaStore: store.mediaStore, width: 68, height: 50, cornerRadius: 12)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("播放\(def.name)示范视频")

                        Button {
                            activeModal = .exerciseDetail(def)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(def.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    EmberBadge(text: def.muscle.title, foreground: accent, background: accent.opacity(0.14))
                                }
                                HStack(spacing: 8) {
                                    Text("\(planned.sets) 组 × \(planned.reps) 次")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(Color.primary)
                                    Text("休 \(WeightFormatter.restLabel(planned.restSeconds))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                if let advice {
                                    Text(advice.badgeText)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(advice.isUpgrade ? EmberTheme.accentInk(scheme) : Color.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("preview-detail-\(def.id)")

                        Button {
                            store.openVideo(exerciseID: def.id)
                        } label: {
                            Image(systemName: "play.circle.fill")
                                .font(.title3)
                                .foregroundStyle(EmberTheme.ember.opacity(0.88))
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("播放\(def.name)示范")
                        .accessibilityIdentifier("preview-video-\(def.id)")
                    }
                    .surfaceCard(padding: 12, radius: 20)
                }
            }
        }
    }

    private func completedTodaySummary(_ workout: CompletedWorkout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("今日训练记录", systemImage: "checkmark.seal.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(EmberTheme.accentInk(scheme))
                Spacer()
                Text("\(workout.durationSeconds / 60) 分钟")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ForEach(workout.exercises) { ex in
                HStack {
                    Text(ex.exerciseName).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(ex.muscle == .warmup
                         ? "热身 \(ex.completedAnySetsCount) 组"
                         : "\(ex.completedWorkingSets.count) 组 · 最高 \(WeightFormatter.kgString(fromHalfKg: ex.maxWeightHalfKg))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .surfaceCard()
    }

    // MARK: - Live Set-by-Set Workout Mode (The 100× Experience!)

    private static func formatElapsed(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    private func activeWorkoutHeader(_ active: ActiveWorkout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                EmberProgressRing(
                    progress: active.progress,
                    size: 56,
                    lineWidth: 5.5,
                    trackColor: Color.primary.opacity(0.12),
                    accent: EmberTheme.ember
                )
                .overlay {
                    Text("\(active.completedSetsCount)/\(active.totalTargetSets)")
                        .font(.system(.caption, design: .rounded, weight: .black).monospacedDigit())
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("进行中")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(active.displayTitle)
                        .font(.title3.weight(.black))
                    Text("累计举起 \(WeightFormatter.tonnageString(fromHalfKg: active.totalTonnageHalfKg))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)

                if AppStore.isUITesting {
                    elapsedTimerPill(seconds: max(0, Int(Date().timeIntervalSince(active.startedAt))))
                } else {
                    TimelineView(.periodic(from: active.startedAt, by: 1)) { context in
                        elapsedTimerPill(seconds: max(0, Int(context.date.timeIntervalSince(active.startedAt))))
                    }
                }
            }
        }
        .surfaceCard(padding: 16, radius: 24)
        .accessibilityIdentifier("active-workout-header")
    }

    private func elapsedTimerPill(seconds: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "clock.fill")
                .font(.caption2.weight(.bold))
            Text(Self.formatElapsed(seconds))
                .font(.caption.weight(.bold).monospacedDigit())
        }
        .foregroundStyle(EmberTheme.accentInk(scheme))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(EmberTheme.ember.opacity(0.14), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已练时长 \(Self.formatElapsed(seconds))")
        .accessibilityIdentifier("active-elapsed-timer")
    }

    private func activeExercisesList(_ active: ActiveWorkout, scrollProxy: ScrollViewProxy) -> some View {
        VStack(spacing: 12) {
            ForEach(Array(active.exercises.enumerated()), id: \.element.id) { exIndex, exerciseLog in
                let isAllDone = exerciseLog.isAllTargetSetsDone
                let isCollapsed = isAllDone
                    && !expandedCompletedIDs.contains(exerciseLog.id)
                    && inlineEditTarget?.exerciseIndex != exIndex

                Group {
                    if isCollapsed {
                        CollapsedExerciseCard(
                            exerciseLog: exerciseLog,
                            store: store
                        ) {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) {
                                _ = expandedCompletedIDs.insert(exerciseLog.id)
                            }
                        }
                    } else {
                        ActiveExerciseCard(
                            exerciseIndex: exIndex,
                            totalExercises: active.exercises.count,
                            exerciseLog: exerciseLog,
                            previousLog: OverloadAdvisor.lastLog(for: exerciseLog.exerciseID, before: active.day, in: store.database.workouts),
                            noteText: store.exerciseNote(for: exerciseLog.exerciseID),
                            activeEditTarget: inlineEditTarget?.exerciseIndex == exIndex ? inlineEditTarget : nil,
                            store: store,
                            onTapSetLoad: { setIdx, field in
                                setInlineEdit(SetEditTarget(exerciseIndex: exIndex, setIndex: setIdx, field: field))
                                if exerciseLog.sets.indices.contains(setIdx) {
                                    let rowID = "set-row-\(exerciseLog.id.uuidString)-\(exerciseLog.sets[setIdx].id.uuidString)"
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(70))
                                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                            scrollProxy.scrollTo(rowID, anchor: .center)
                                        }
                                    }
                                }
                            },
                            onToggleSetCompletion: { setIdx in
                                let willBeCompleted = !exerciseLog.sets[setIdx].isCompleted
                                if !willBeCompleted {
                                    expandedCompletedIDs.remove(exerciseLog.id)
                                }
                                if inlineEditTarget?.exerciseIndex == exIndex && inlineEditTarget?.setIndex == setIdx {
                                    setInlineEdit(nil)
                                }
                                withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
                                    store.toggleSetCompletion(exerciseIndex: exIndex, setIndex: setIdx)
                                }
                            },
                            onDeleteSet: { setIdx in
                                if inlineEditTarget?.exerciseIndex == exIndex {
                                    setInlineEdit(nil)
                                }
                                withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                                    store.removeSet(exerciseIndex: exIndex, setIndex: setIdx)
                                }
                            },
                            onSwap: { activeModal = .swapExercise(exIndex) },
                            onInspectDetail: {
                                if let def = store.exercise(exerciseLog.exerciseID) {
                                    activeModal = .exerciseDetail(def)
                                }
                            },
                            onEditNote: {
                                activeModal = .editNote(id: exerciseLog.exerciseID, name: exerciseLog.exerciseName)
                            },
                            onMove: { delta in
                                setInlineEdit(nil)
                                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                                    store.moveExercise(at: exIndex, by: delta)
                                }
                            },
                            onRemove: {
                                if exerciseLog.completedAnySetsCount > 0 {
                                    pendingRemoveExerciseIndex = exIndex
                                } else {
                                    setInlineEdit(nil)
                                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                                        store.removeExerciseFromActiveWorkout(at: exIndex)
                                    }
                                }
                            },
                            onCollapse: isAllDone ? {
                                if inlineEditTarget?.exerciseIndex == exIndex {
                                    setInlineEdit(nil)
                                }
                                withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) {
                                    _ = expandedCompletedIDs.remove(exerciseLog.id)
                                }
                            } : nil
                        )
                    }
                }
                .id(exerciseLog.id)
            }
        }
    }

    private func activeFooterActions(_ active: ActiveWorkout) -> some View {
        let allCompleted = active.completedSetsCount >= active.totalTargetSets && active.totalTargetSets > 0
        let addExerciseButton = Button {
            activeModal = .addExercise
        } label: {
            Label("从动作库添加动作", systemImage: "plus.circle.fill")
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .gymGlassButton(prominent: false)
        .accessibilityIdentifier("active-add-exercise-button")

        let finishButton = Button {
            store.finishActiveWorkout()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                Text(allCompleted ? "完成本次训练" : "今天先练到这，保存 \(active.completedSetsCount) 组")
            }
            .font(.headline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .gymGlassButton(prominent: true)
        .tint(EmberTheme.ember)
        .disabled(active.completedSetsCount == 0)
        .accessibilityIdentifier("finish-workout-button")

        return VStack(spacing: 12) {
            if allCompleted {
                finishButton
                addExerciseButton
            } else {
                addExerciseButton
                finishButton
            }

            Button(active.previousCompletion == nil ? "放弃本次训练" : "放弃本次修改", role: .destructive) {
                confirmingDiscard = true
            }
            .font(.footnote.weight(.semibold))
            .padding(.vertical, 4)
            .confirmationDialog(active.previousCompletion == nil ? "放弃本次训练？" : "放弃修改并恢复上次保存的记录？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button(active.previousCompletion == nil ? "放弃并清空进度" : "恢复上次记录", role: .destructive) {
                    completedWarmupIDs.removeAll()
                    store.discardActiveWorkout()
                }
                Button("继续训练", role: .cancel) {}
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Live Set Matrix Exercise Cards & Inline Dock Editor

private extension ExerciseLog {
    var isAllTargetSetsDone: Bool {
        guard !sets.isEmpty else { return false }
        if muscle == .warmup {
            return completedAnySetsCount >= sets.count
        }
        let workingTarget = sets.filter { !$0.isWarmup }.count
        return workingTarget > 0 && completedWorkingSets.count >= workingTarget
    }
}

private struct CollapsedExerciseCard: View {
    let exerciseLog: ExerciseLog
    let store: AppStore
    let onExpand: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let doneText: String = {
            if exerciseLog.muscle == .warmup {
                return "热身 \(exerciseLog.completedAnySetsCount) 组"
            }
            let workingCount = exerciseLog.completedWorkingSets.count
            if exerciseLog.maxWeightHalfKg > 0 {
                return "\(workingCount) 组 · 最高 \(WeightFormatter.kgString(fromHalfKg: exerciseLog.maxWeightHalfKg)) · \(WeightFormatter.tonnageString(fromHalfKg: exerciseLog.totalTonnageHalfKg))"
            }
            return "\(workingCount) 组已完成"
        }()

        Button(action: onExpand) {
            HStack(spacing: 11) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(EmberTheme.ember)

                OfflinePosterView(
                    exerciseID: exerciseLog.exerciseID,
                    mediaStore: store.mediaStore,
                    width: 44,
                    height: 32,
                    cornerRadius: 8,
                    showPlayBadge: false
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(exerciseLog.exerciseName)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text(doneText)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                EmberTheme.card(scheme).opacity(scheme == .dark ? 0.78 : 0.92),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(EmberTheme.ember.opacity(0.42), lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(exerciseLog.exerciseName)，已完成，\(doneText)，点击展开")
        .accessibilityIdentifier("collapsed-exercise-\(exerciseLog.exerciseID)")
    }
}

private enum SetEditField: Equatable {
    case weight
    case reps
}

private struct SetEditTarget: Identifiable, Equatable {
    let exerciseIndex: Int
    let setIndex: Int
    let field: SetEditField
    var id: String { "\(exerciseIndex)-\(setIndex)" }
}

private struct ActiveExerciseCard: View {
    let exerciseIndex: Int
    let totalExercises: Int
    let exerciseLog: ExerciseLog
    let previousLog: ExerciseLog?
    let noteText: String
    let activeEditTarget: SetEditTarget?
    let store: AppStore
    let onTapSetLoad: (Int, SetEditField) -> Void
    let onToggleSetCompletion: (Int) -> Void
    let onDeleteSet: (Int) -> Void
    let onSwap: () -> Void
    let onInspectDetail: () -> Void
    let onEditNote: () -> Void
    let onMove: (Int) -> Void
    let onRemove: () -> Void
    let onCollapse: (() -> Void)?
    @State private var showTechnique = false
    @State private var revealedDeleteSetID: UUID? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let def = store.exercise(exerciseLog.exerciseID)
        let accent = EmberTheme.muscleColor(exerciseLog.muscle, scheme: scheme)
        let allDone = exerciseLog.isAllTargetSetsDone

        VStack(alignment: .leading, spacing: 11) {
            // Card Header
            HStack(alignment: .center, spacing: 10) {
                Button {
                    store.openVideo(exerciseID: exerciseLog.exerciseID)
                } label: {
                    OfflinePosterView(exerciseID: exerciseLog.exerciseID, mediaStore: store.mediaStore, width: 58, height: 44, cornerRadius: 11)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("active-video-\(exerciseLog.exerciseID)")

                VStack(alignment: .leading, spacing: 3) {
                    Text(exerciseLog.exerciseName)
                        .font(.headline.weight(.heavy))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("目标 \(exerciseLog.targetSets)×\(exerciseLog.targetReps)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(accent)
                        Text("· 休 \(WeightFormatter.restLabel(exerciseLog.restSeconds))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)

                if let onCollapse {
                    Button(action: onCollapse) {
                        Image(systemName: "chevron.up.circle.fill")
                            .font(.title3)
                            .foregroundStyle(EmberTheme.ember.opacity(0.85))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("折叠已完成动作")
                }

                Menu {
                    Button(action: onEditNote) {
                        Label(noteText.isEmpty ? "添加器械挡位备忘" : "编辑器械挡位备忘", systemImage: "note.text")
                    }
                    Button(action: onInspectDetail) {
                        Label("动作详解与避坑", systemImage: "doc.text.magnifyingglass")
                    }
                    Button {
                        withAnimation { showTechnique.toggle() }
                    } label: {
                        Label(showTechnique ? "收起动作要点" : "展开快捷要点", systemImage: "text.alignleft")
                    }
                    Button {
                        store.addSet(exerciseIndex: exerciseIndex)
                    } label: {
                        Label("加一组", systemImage: "plus.circle")
                    }
                    if !store.alternatives(for: exerciseLog.exerciseID).isEmpty {
                        Button(action: onSwap) {
                            Label("替换同肌群动作", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    if exerciseIndex > 0 {
                        Button { onMove(-1) } label: {
                            Label("上移一位", systemImage: "arrow.up")
                        }
                    }
                    if exerciseIndex < totalExercises - 1 {
                        Button { onMove(1) } label: {
                            Label("下移一位", systemImage: "arrow.down")
                        }
                    }
                    Button {
                        store.restTimer.start(
                            seconds: exerciseLog.restSeconds,
                            exerciseName: exerciseLog.exerciseName,
                            workoutTitle: store.database.activeWorkout?.displayTitle ?? AppBrand.name,
                            sourceExerciseLogID: exerciseLog.id
                        )
                    } label: {
                        Label("手动开启组间计时", systemImage: "timer")
                    }
                    if store.canRemoveExercise(at: exerciseIndex) {
                        Divider()
                        Button(role: .destructive, action: onRemove) {
                            Label("移除本动作", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .accessibilityIdentifier("active-menu-\(exerciseLog.exerciseID)")
            }

            if !noteText.isEmpty {
                Button(action: onEditNote) {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                        Text(noteText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.primary.opacity(0.86))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: "pencil")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EmberTheme.ember.opacity(scheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(EmberTheme.ember.opacity(0.24), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("active-note-\(exerciseLog.exerciseID)")
            }

            if showTechnique, let def {
                VStack(alignment: .leading, spacing: 4) {
                    Text(def.technique).font(.caption).foregroundStyle(.secondary)
                    Label(def.recordingRule, systemImage: "scalemass")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(EmberTheme.accentInk(scheme))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Column Headers
            HStack(spacing: 8) {
                Text("组").frame(width: 28, alignment: .center)
                Text("上次").frame(width: 64, alignment: .leading)
                Text("重量 kg").frame(maxWidth: .infinity, alignment: .center)
                Text("次数").frame(width: 58, alignment: .center)
                Text("完成").frame(width: 38, alignment: .center)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.secondary)

            // Live Set Rows (with Warmup W toggle, 1-tap prev fill & swipe-to-delete)
            ForEach(Array(exerciseLog.sets.enumerated()), id: \.element.id) { sIdx, set in
                let isWarmupTag = exerciseLog.muscle != .warmup && set.isWarmup
                let workingOrd = exerciseLog.workingOrdinal(at: sIdx)
                let prevSet = workingOrd.flatMap { ord in
                    previousLog?.completedWorkingSet(forWorkingOrdinal: ord)
                }
                let canDeleteRow = store.canRemoveSet(exerciseIndex: exerciseIndex, setIndex: sIdx)
                let isEditingWeight = activeEditTarget?.setIndex == sIdx && activeEditTarget?.field == .weight
                let isEditingReps = activeEditTarget?.setIndex == sIdx && activeEditTarget?.field == .reps

                SwipeableSetRow(
                    setID: set.id,
                    canDelete: canDeleteRow,
                    revealedID: $revealedDeleteSetID,
                    onDelete: { onDeleteSet(sIdx) }
                ) {
                    HStack(spacing: 8) {
                        Button {
                            revealedDeleteSetID = nil
                            store.toggleSetWarmup(exerciseIndex: exerciseIndex, setIndex: sIdx)
                        } label: {
                            Text(exerciseLog.setShortBadge(at: sIdx))
                                .font(.caption.weight(.black).monospacedDigit())
                                .foregroundStyle(
                                    isWarmupTag
                                        ? EmberTheme.muscleColor(.warmup, scheme: scheme)
                                        : (set.isCompleted ? EmberTheme.accentInk(scheme) : Color.secondary)
                                )
                                .frame(width: 28, height: 28)
                                .background(
                                    isWarmupTag
                                        ? EmberTheme.muscleColor(.warmup, scheme: scheme).opacity(0.16)
                                        : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(exerciseLog.muscle == .warmup)
                        .accessibilityLabel(isWarmupTag ? "热身组 W，点击切换为正式组" : "第 \(workingOrd ?? set.index) 组，点击切换为热身组")
                        .accessibilityIdentifier("set-warmup-\(exerciseLog.exerciseID)-\(sIdx + 1)")

                        if let prev = prevSet, !isWarmupTag {
                            Button {
                                revealedDeleteSetID = nil
                                store.applyPreviousSet(
                                    exerciseIndex: exerciseIndex,
                                    setIndex: sIdx,
                                    weightHalfKg: prev.weightHalfKg,
                                    reps: prev.reps
                                )
                            } label: {
                                Text("\(WeightFormatter.string(fromHalfKg: prev.weightHalfKg))×\(prev.reps)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 64, alignment: .leading)
                                    .lineLimit(1)
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("点击一键沿用上次重量与次数")
                        } else {
                            Text(isWarmupTag ? "热身" : "—")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(isWarmupTag ? EmberTheme.muscleColor(.warmup, scheme: scheme).opacity(0.85) : Color.secondary)
                                .frame(width: 64, alignment: .leading)
                                .lineLimit(1)
                        }

                        Button {
                            revealedDeleteSetID = nil
                            onTapSetLoad(sIdx, .weight)
                        } label: {
                            Text(WeightFormatter.string(fromHalfKg: set.weightHalfKg))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(isEditingWeight ? EmberTheme.accentInk(scheme) : Color.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    isEditingWeight ? EmberTheme.ember.opacity(0.16) : EmberTheme.elevated(scheme),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(isEditingWeight ? EmberTheme.ember : Color.clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("set-weight-\(exerciseLog.exerciseID)-\(sIdx + 1)")

                        Button {
                            revealedDeleteSetID = nil
                            onTapSetLoad(sIdx, .reps)
                        } label: {
                            Text("\(set.reps)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(isEditingReps ? EmberTheme.accentInk(scheme) : Color.primary)
                                .frame(width: 58, height: 36)
                                .background(
                                    isEditingReps ? EmberTheme.ember.opacity(0.16) : EmberTheme.elevated(scheme),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(isEditingReps ? EmberTheme.ember : Color.clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("set-reps-\(exerciseLog.exerciseID)-\(sIdx + 1)")

                        Button {
                            revealedDeleteSetID = nil
                            onToggleSetCompletion(sIdx)
                        } label: {
                            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(
                                    set.isCompleted
                                        ? (isWarmupTag ? EmberTheme.muscleColor(.warmup, scheme: scheme) : EmberTheme.ember)
                                        : Color.secondary.opacity(0.45)
                                )
                                .frame(width: 38, height: 38)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("set-check-\(exerciseLog.exerciseID)-\(sIdx + 1)")
                    }
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                set.isCompleted
                                    ? (isWarmupTag ? EmberTheme.muscleColor(.warmup, scheme: scheme).opacity(0.10) : EmberTheme.ember.opacity(scheme == .dark ? 0.12 : 0.08))
                                    : Color.clear
                            )
                    )
                    .contextMenu {
                        if exerciseLog.muscle != .warmup {
                            Button {
                                store.toggleSetWarmup(exerciseIndex: exerciseIndex, setIndex: sIdx)
                            } label: {
                                Label(isWarmupTag ? "切换为正式组" : "标记为热身组 W", systemImage: "flame")
                            }
                        }
                        if canDeleteRow {
                            Button(role: .destructive) {
                                onDeleteSet(sIdx)
                            } label: {
                                Label("删除这一组", systemImage: "trash")
                            }
                        }
                    }
                }
                .id("set-row-\(exerciseLog.id.uuidString)-\(set.id.uuidString)")
            }

            // Quick Add Set + Warmup Hint Row
            HStack(spacing: 8) {
                Button {
                    revealedDeleteSetID = nil
                    store.addSet(exerciseIndex: exerciseIndex)
                } label: {
                    Label("加一组", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(EmberTheme.elevated(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("add-set-\(exerciseLog.exerciseID)")

                if noteText.isEmpty {
                    Button(action: onEditNote) {
                        Label("备忘", systemImage: "note.text.badge.plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(EmberTheme.elevated(scheme).opacity(0.75), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
                if exerciseLog.totalTonnageHalfKg > 0 {
                    Text("小计 \(WeightFormatter.tonnageString(fromHalfKg: exerciseLog.totalTonnageHalfKg))")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(accent)
                }
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EmberTheme.card(scheme).opacity(scheme == .dark ? 0.88 : 0.96),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(allDone ? EmberTheme.ember : accent.opacity(0.8))
                .frame(width: 3.5)
                .padding(.vertical, 16)
                .padding(.leading, 5)
                .allowsHitTesting(false)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(allDone ? AnyShapeStyle(EmberTheme.ember.opacity(0.55)) : AnyShapeStyle(EmberTheme.rimGradient(scheme)),
                              lineWidth: allDone ? 1.2 : 0.75)
                .allowsHitTesting(false)
        )
        .sensoryFeedback(.impact(flexibility: .soft), trigger: exerciseLog.completedWorkingSets.count)
    }
}

private struct SwipeableSetRow<Content: View>: View {
    let setID: UUID
    let canDelete: Bool
    @Binding var revealedID: UUID?
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var dragX: CGFloat = 0

    private var isOpen: Bool { canDelete && revealedID == setID }
    private var currentOffset: CGFloat {
        guard canDelete else { return 0 }
        let base: CGFloat = isOpen ? -66 : 0
        return min(0, max(-82, base + dragX))
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if canDelete && (isOpen || dragX < -6) {
                Button(role: .destructive) {
                    revealedID = nil
                    dragX = 0
                    onDelete()
                } label: {
                    Text("删除")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 58, height: 36)
                        .background(Color.red.opacity(0.90), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }

            content()
                .offset(x: currentOffset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            guard canDelete else { return }
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                            dragX = value.translation.width
                        }
                        .onEnded { value in
                            guard canDelete else {
                                dragX = 0
                                return
                            }
                            let projected = (isOpen ? -66 : 0) + value.translation.width
                            withAnimation(.snappy(duration: 0.2)) {
                                if abs(value.translation.width) > abs(value.translation.height) * 1.2 && projected < -34 {
                                    revealedID = setID
                                } else if isOpen && value.translation.width > 18 {
                                    revealedID = nil
                                }
                                dragX = 0
                            }
                        }
                )
        }
        .clipped()
    }
}

// MARK: - Inline Docked Quick Weight / Reps Editor + Built-in Numeric Keypad & Plate Strip

private struct InlineSetEditorDock: View {
    let store: AppStore
    let target: SetEditTarget
    let onSwitchField: (SetEditField) -> Void
    let onDeleteSet: (() -> Void)?
    let onDismiss: () -> Void

    @State private var weightHalfKg: Int = 0
    @State private var reps: Int = 10
    @State private var cascadeRemaining = true
    @State private var showPlates = false
    @State private var includeOlympicBar = false
    @State private var freshTyping = true
    @State private var digitBuffer = ""
    @Environment(\.colorScheme) private var scheme

    private var activeExercise: ExerciseLog? {
        guard let active = store.database.activeWorkout,
              active.exercises.indices.contains(target.exerciseIndex) else { return nil }
        return active.exercises[target.exerciseIndex]
    }

    private var currentStoreSet: SetEntry? {
        guard let ex = activeExercise, ex.sets.indices.contains(target.setIndex) else { return nil }
        return ex.sets[target.setIndex]
    }

    private var isEditingWarmupSet: Bool {
        guard let ex = activeExercise, let set = currentStoreSet else { return false }
        return ex.muscle != .warmup && set.isWarmup
    }

    var body: some View {
        let setLabel = activeExercise?.setDisplayLabel(at: target.setIndex) ?? "第 \(target.setIndex + 1) 组"
        VStack(spacing: 8) {
            // Top bar: context + mode switch + cascade + plates + delete + done
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(activeExercise?.exerciseName ?? "")
                        .font(.caption.weight(.heavy))
                        .lineLimit(1)
                    Text("\(setLabel) · \(target.field == .weight ? WeightFormatter.kgString(fromHalfKg: weightHalfKg) : "\(reps) 次")")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(EmberTheme.accentInk(scheme))
                        .accessibilityIdentifier("inline-editor-value")
                }

                Spacer(minLength: 4)

                // Weight / Reps pill toggle
                HStack(spacing: 2) {
                    fieldPill("重量", field: .weight)
                    fieldPill("次数", field: .reps)
                }
                .padding(2)
                .background(EmberTheme.elevated(scheme), in: Capsule())

                if target.field == .weight {
                    Button {
                        withAnimation(.snappy(duration: 0.18)) { showPlates.toggle() }
                    } label: {
                        Image(systemName: "dumbbell.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(showPlates ? Color.white : Color.primary)
                            .frame(width: 30, height: 28)
                            .background(showPlates ? EmberTheme.ember : EmberTheme.elevated(scheme), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("杠铃片速算")
                }

                if let onDeleteSet {
                    Button(role: .destructive, action: onDeleteSet) {
                        Image(systemName: "trash")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.red.opacity(0.88))
                            .frame(width: 30, height: 28)
                            .background(EmberTheme.elevated(scheme), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("删除该组")
                    .accessibilityIdentifier("inline-delete-set")
                }

                Button("完成", action: onDismiss)
                    .font(.caption.weight(.black))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(EmberTheme.ember, in: Capsule())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("inline-editor-done")
            }

            // Optional 1-row plate breakdown strip
            if target.field == .weight && showPlates {
                let breakdown = PlateBreakdown.calculate(totalHalfKg: weightHalfKg, barHalfKg: includeOlympicBar ? 40 : 0)
                HStack(spacing: 6) {
                    Button {
                        includeOlympicBar.toggle()
                    } label: {
                        Text(includeOlympicBar ? "含20kg杆" : "不含杆")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(includeOlympicBar ? EmberTheme.accentInk(scheme) : Color.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(EmberTheme.elevated(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if breakdown.platesPerSide.isEmpty {
                        Text("每侧无需挂片")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                Text("每侧:")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ForEach(breakdown.platesPerSide) { plate in
                                    Text("\(plate.label)kg×\(plate.countPerSide)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(EmberTheme.elevated(scheme), in: Capsule())
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            // Step chips + cascade toggle
            HStack(spacing: 6) {
                if target.field == .weight {
                    stepChip("-5", delta: -10)
                    stepChip("-2.5", delta: -5)
                    stepChip("+2.5", delta: 5)
                    stepChip("+5", delta: 10)
                    if !isEditingWarmupSet {
                        Button {
                            cascadeRemaining.toggle()
                            commitChange()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: cascadeRemaining ? "checkmark.circle.fill" : "circle")
                                    .font(.caption2.weight(.bold))
                                Text("同步后组")
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(cascadeRemaining ? EmberTheme.accentInk(scheme) : Color.secondary)
                            .padding(.horizontal, 9)
                            .frame(height: 30)
                            .background(
                                cascadeRemaining ? EmberTheme.ember.opacity(0.16) : EmberTheme.elevated(scheme),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("inline-cascade-toggle")
                    }
                } else {
                    stepChip("-2", delta: -2)
                    stepChip("-1", delta: -1)
                    stepChip("+1", delta: 1)
                    stepChip("+2", delta: 2)
                    stepChip("+5", delta: 5)
                }
            }

            // Compact 2-row built-in numeric keypad (instant, zero keyboard jump)
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(["1", "2", "3", "4", "5"], id: \.self) { digit in
                        numKey(digit) { appendDigit(digit) }
                    }
                    numKey("⌫", systemImage: "delete.left") { handleBackspace() }
                        .accessibilityIdentifier("inline-key-backspace")
                }
                HStack(spacing: 6) {
                    ForEach(["6", "7", "8", "9", "0"], id: \.self) { digit in
                        numKey(digit) { appendDigit(digit) }
                    }
                    if target.field == .weight {
                        numKey(".5") { toggleHalfKg() }
                            .accessibilityIdentifier("inline-key-half")
                    } else {
                        numKey("清空") { clearCurrentValue() }
                            .accessibilityIdentifier("inline-key-clear")
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            EmberTheme.card(scheme).opacity(scheme == .dark ? 0.96 : 0.98),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(EmberTheme.ember.opacity(0.35), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .shadow(color: Color.black.opacity(scheme == .dark ? 0.45 : 0.14), radius: 18, y: -4)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityIdentifier("inline-editor-dock")
        .onAppear(perform: syncFromStore)
        .onChange(of: target) { _, _ in syncFromStore() }
        .onChange(of: currentStoreSet) { _, newSet in
            guard let newSet else { return }
            if newSet.weightHalfKg != weightHalfKg || newSet.reps != reps {
                weightHalfKg = newSet.weightHalfKg
                reps = newSet.reps
                freshTyping = true
                digitBuffer = ""
            }
        }
    }

    private func fieldPill(_ title: String, field: SetEditField) -> some View {
        let active = target.field == field
        return Button(title) {
            onSwitchField(field)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(active ? Color.white : Color.secondary)
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(active ? EmberTheme.ember : Color.clear, in: Capsule())
        .buttonStyle(.plain)
    }

    private func stepChip(_ label: String, delta: Int) -> some View {
        Button(label) {
            freshTyping = true
            digitBuffer = ""
            if target.field == .weight {
                weightHalfKg = max(0, min(1000, weightHalfKg + delta))
            } else {
                reps = max(1, min(100, reps + delta))
            }
            commitChange()
        }
        .font(.caption.weight(.bold).monospacedDigit())
        .frame(maxWidth: .infinity, minHeight: 30)
        .foregroundStyle(delta > 0 ? EmberTheme.accentInk(scheme) : Color.primary)
        .background(
            delta > 0 ? EmberTheme.ember.opacity(0.14) : EmberTheme.elevated(scheme),
            in: Capsule()
        )
        .buttonStyle(.plain)
        .accessibilityIdentifier("inline-step-\(label)")
    }

    private func numKey(_ label: String, systemImage: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.bold))
                } else {
                    Text(label)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                }
            }
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("inline-key-\(label)")
    }

    private func syncFromStore() {
        freshTyping = true
        digitBuffer = ""
        guard let active = store.database.activeWorkout,
              active.exercises.indices.contains(target.exerciseIndex),
              active.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) else { return }
        let ex = active.exercises[target.exerciseIndex]
        let s = ex.sets[target.setIndex]
        weightHalfKg = s.weightHalfKg
        reps = s.reps
        if let def = store.exercise(ex.exerciseID) {
            includeOlympicBar = def.equipment.contains("杠铃")
                && !def.equipment.contains("史密斯机")
                && !def.name.contains("曲杆")
        }
    }

    private func appendDigit(_ digit: String) {
        if target.field == .weight {
            let nextText = freshTyping ? digit : (digitBuffer + digit)
            guard let wholeKg = Int(nextText), wholeKg <= 500 else { return }
            freshTyping = false
            digitBuffer = nextText
            weightHalfKg = wholeKg * 2
        } else {
            let nextText = freshTyping ? digit : (digitBuffer + digit)
            guard let val = Int(nextText), val <= 100 else { return }
            freshTyping = false
            digitBuffer = nextText
            reps = max(1, val)
        }
        commitChange()
    }

    private func toggleHalfKg() {
        if weightHalfKg.isMultiple(of: 2) {
            weightHalfKg = min(1000, weightHalfKg + 1)
        } else {
            weightHalfKg = max(0, weightHalfKg - 1)
        }
        freshTyping = true
        digitBuffer = ""
        commitChange()
    }

    private func handleBackspace() {
        if target.field == .weight {
            if !weightHalfKg.isMultiple(of: 2) {
                weightHalfKg -= 1
                let whole = weightHalfKg / 2
                digitBuffer = whole > 0 ? "\(whole)" : ""
                freshTyping = whole == 0
            } else {
                let whole = weightHalfKg / 2
                let nextWhole = whole / 10
                weightHalfKg = nextWhole * 2
                digitBuffer = nextWhole > 0 ? "\(nextWhole)" : ""
                freshTyping = nextWhole == 0
            }
        } else {
            let nextReps = reps / 10
            if nextReps <= 0 {
                reps = 1
                digitBuffer = ""
                freshTyping = true
            } else {
                reps = nextReps
                digitBuffer = "\(nextReps)"
                freshTyping = false
            }
        }
        commitChange()
    }

    private func clearCurrentValue() {
        freshTyping = true
        digitBuffer = ""
        if target.field == .weight {
            weightHalfKg = 0
        } else {
            reps = 1
        }
        commitChange()
    }

    private func commitChange() {
        let latest = currentStoreSet
        let finalWeight = target.field == .weight ? weightHalfKg : (latest?.weightHalfKg ?? weightHalfKg)
        let finalReps = target.field == .reps ? reps : (latest?.reps ?? reps)
        store.updateSet(
            exerciseIndex: target.exerciseIndex,
            setIndex: target.setIndex,
            weightHalfKg: finalWeight,
            reps: finalReps,
            cascadeRemaining: target.field == .weight && !isEditingWarmupSet && cascadeRemaining
        )
    }
}

// MARK: - Per-Exercise Equipment / Setup Note Editor

private struct ExerciseNoteEditorSheet: View {
    let exerciseID: String
    let exerciseName: String
    let store: AppStore
    @State private var text = ""
    @State private var saveError: String? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private let quickPresets = ["凳子第 3 格", "绳索 5 号孔", "窄握距", "离心慢放 3 秒"]

    private var trimmedLength: Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    private var isOverLimit: Bool {
        trimmedLength > GymF1reDatabase.maxExerciseNoteLength
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("记录器械挡位、握距或发力提示，下次练到「\(exerciseName)」自动显示。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    Text("\(trimmedLength)/\(GymF1reDatabase.maxExerciseNoteLength)")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(isOverLimit ? Color.red : Color.secondary)
                }

                TextField("如：斜凳第 3 格 · 绳索挂 5 号孔", text: $text, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isOverLimit ? Color.red.opacity(0.7) : Color.clear, lineWidth: 1)
                    )
                    .accessibilityIdentifier("exercise-note-field")

                if isOverLimit {
                    Text("备忘最多 \(GymF1reDatabase.maxExerciseNoteLength) 字，请精简后再保存。")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.red)
                } else if let saveError {
                    Text(saveError)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.red)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickPresets, id: \.self) { preset in
                            Button(preset) {
                                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                let candidate = trimmed.isEmpty ? preset : "\(trimmed) · \(preset)"
                                if candidate.count <= GymF1reDatabase.maxExerciseNoteLength {
                                    text = candidate
                                    saveError = nil
                                }
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(EmberTheme.elevated(scheme), in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(18)
            .navigationTitle("器械挡位备忘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if store.setExerciseNote(text, for: exerciseID) {
                            dismiss()
                        } else {
                            saveError = "保存失败，已保留当前草稿，请重试。"
                        }
                    }
                    .fontWeight(.bold)
                    .disabled(isOverLimit)
                    .accessibilityIdentifier("exercise-note-save")
                }
            }
            .onAppear {
                text = store.exerciseNote(for: exerciseID)
            }
        }
    }
}

// MARK: - Mid-Workout Exercise Swapper

private struct SwapExerciseSheet: View {
    let current: ExerciseLog
    let store: AppStore
    let onSelect: (ExerciseDefinition) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let options = store.alternatives(for: current.exerciseID)
        let doneSets = current.completedAnySetsCount
        NavigationStack {
            List {
                if doneSets > 0 {
                    Section {
                        Label("当前动作已完成 \(doneSets) 组，替换后将按新动作重新记组。", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
                Section {
                    ForEach(options) { option in
                        Button {
                            onSelect(option)
                        } label: {
                            HStack(spacing: 12) {
                                OfflinePosterView(exerciseID: option.id, mediaStore: store.mediaStore, width: 56, height: 42, cornerRadius: 10)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.name).font(.headline).foregroundStyle(Color.primary)
                                    Text("\(option.equipmentSummary) · 休 \(WeightFormatter.restLabel(option.defaultRestSeconds))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("同肌群推荐替代（\(current.muscle.title)）")
                } footer: {
                    Text("优先推荐相同动作模式与器械，切换后自动读取新动作的历史负重。")
                }
            }
            .navigationTitle("替换动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
        }
    }
}

// MARK: - Mid-Workout Full-Catalog Add Exercise Picker

private struct AddExercisePickerSheet: View {
    let store: AppStore
    let onSelect: (ExerciseDefinition, Int, Int) -> Void

    @State private var searchText = ""
    @State private var selectedMuscle: MuscleGroup? = nil
    @State private var favoritesOnly = false
    @State private var targetSets = 3
    @State private var targetReps = 10
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private var filtered: [ExerciseDefinition] {
        let base = store.exerciseCatalog.exercises(in: selectedMuscle, query: searchText)
        if favoritesOnly {
            return base.filter { store.isFavoriteExercise($0.id) }
        }
        return base
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("搜索 \(store.exerciseCatalog.activeExercises.count) 个动作、俗称或器械", text: $searchText)
                        .font(.subheadline)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .accessibilityIdentifier("add-exercise-search")
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(EmberTheme.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            favoritesOnly.toggle()
                        } label: {
                            Label("收藏", systemImage: favoritesOnly ? "heart.fill" : "heart")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .foregroundStyle(favoritesOnly ? Color.white : Color.primary)
                                .background(favoritesOnly ? EmberTheme.ember : EmberTheme.elevated(scheme), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        musclePill(title: "全部", muscle: nil)
                        ForEach(MuscleGroup.allCases) { m in
                            musclePill(title: m.title, muscle: m)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // Quick target sets x reps selector
                HStack(spacing: 10) {
                    Text("默认组次")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    presetChip(label: "3×10", sets: 3, reps: 10)
                    presetChip(label: "4×8", sets: 4, reps: 8)
                    presetChip(label: "4×12", sets: 4, reps: 12)
                    presetChip(label: "2×15", sets: 2, reps: 15)
                }
                .padding(.horizontal, 16)

                List {
                    ForEach(filtered) { def in
                        let accent = EmberTheme.muscleColor(def.muscle, scheme: scheme)
                        Button {
                            onSelect(def, def.isWarmup ? 2 : targetSets, def.isWarmup ? 15 : targetReps)
                        } label: {
                            HStack(spacing: 12) {
                                OfflinePosterView(exerciseID: def.id, mediaStore: store.mediaStore, width: 56, height: 42, cornerRadius: 10)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(def.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.primary)
                                    HStack(spacing: 6) {
                                        Text(def.subRegion.isEmpty ? def.muscle.title : "\(def.muscle.title) · \(def.subRegion)")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(accent)
                                        Text("· \(def.equipmentSummary)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(EmberTheme.ember)
                            }
                        }
                        .accessibilityIdentifier("picker-exercise-\(def.id)")
                    }
                }
                .listStyle(.plain)
            }
            .padding(.top, 8)
            .navigationTitle("添加训练动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .accessibilityIdentifier("add-exercise-close")
                }
            }
        }
    }

    private func musclePill(title: String, muscle: MuscleGroup?) -> some View {
        let active = selectedMuscle == muscle
        let tint = muscle.map { EmberTheme.muscleColor($0, scheme: scheme) } ?? EmberTheme.ember
        return Button(title) {
            selectedMuscle = muscle
        }
        .font(.caption.weight(.bold))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(active ? Color.white : Color.primary)
        .background(active ? tint : EmberTheme.elevated(scheme), in: Capsule())
        .buttonStyle(.plain)
    }

    private func presetChip(label: String, sets: Int, reps: Int) -> some View {
        let active = targetSets == sets && targetReps == reps
        return Button(label) {
            targetSets = sets
            targetReps = reps
        }
        .font(.caption2.weight(.bold).monospacedDigit())
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(active ? Color.white : Color.primary)
        .background(active ? EmberTheme.ember : EmberTheme.elevated(scheme), in: Capsule())
        .buttonStyle(.plain)
    }
}

// MARK: - Post-Workout Celebration + 1-Tap Supplement Sync

private struct CompletionMark: View {
    let animate: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var played = false

    var body: some View {
        let settled = played || reduceMotion || !animate
        ZStack {
            Circle().fill(EmberTheme.ember.opacity(0.10))
            Circle().trim(from: 0, to: settled ? 1 : 0)
                .stroke(EmberTheme.emberGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image("LaunchMark").renderingMode(.template)
                .resizable().scaledToFit().frame(width: 56, height: 47)
                .foregroundStyle(.primary)
                .shadow(color: EmberTheme.ember.opacity(0.36), radius: 10)
                .scaleEffect(settled ? 1 : 0.84)
        }
        .frame(width: 94, height: 94)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 28, weight: .bold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.black, EmberTheme.emberGlow)
                .scaleEffect(settled ? 1 : 0.72)
                .opacity(settled ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.19).delay(0.48), value: played)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !settled else { return }
            withAnimation(.smooth(duration: 0.56)) { played = true }
        }
    }
}

struct WorkoutSummarySheet: View {
    let celebration: WorkoutCelebration
    let store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false

    var body: some View {
        let w = celebration.workout
        let enabledSupps = store.database.supplements.filter(\.isEnabled)
        let takenToday = enabledSupps.filter { store.isSupplementTaken(itemID: $0.id, on: store.today) }.count
        let needSupps = takenToday < enabledSupps.count

        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 10) {
                        if w.isPartial {
                            Image(systemName: "bookmark.fill")
                                .font(.largeTitle)
                                .foregroundStyle(EmberTheme.emberGradient)
                            Text("已保存 \(w.totalCompletedSets) 组")
                                .font(.title.bold())
                                .accessibilityIdentifier("partial-workout-saved")
                        } else {
                            CompletionMark(animate: celebration.animateCompletion)
                            Text(w.day == store.today ? "恭喜，今日训练完成" : "恭喜，本次训练完成")
                                .font(.title.bold())
                                .multilineTextAlignment(.center)
                                .accessibilityIdentifier("workout-congratulations")
                        }
                        Text(w.displayTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)

                    HStack(spacing: 12) {
                        statTile(title: "总容量", value: WeightFormatter.tonnageString(fromHalfKg: w.totalTonnageHalfKg))
                        statTile(title: "完成组数", value: "\(w.totalCompletedSets) 组")
                        statTile(title: "耗时", value: "\(max(1, w.durationSeconds / 60)) 分")
                    }

                    Button { sharing = true } label: {
                        Label("分享打卡图", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .gymGlassButton(prominent: !w.isPartial)
                    .accessibilityIdentifier("open-workout-share")

                    if w.day == store.today {
                        Button {
                            store.resumeTodayWorkout(w.id)
                        } label: {
                            Label(w.isPartial ? "继续训练" : "撤销完成，继续训练", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .gymGlassButton(prominent: w.isPartial)
                        .accessibilityIdentifier("resume-finished-workout")
                    }

                    if !celebration.newPRs.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("突破个人纪录（New PR）", systemImage: "trophy.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Color.yellow)
                            ForEach(celebration.newPRs) { pr in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(pr.exerciseName)
                                        .font(.subheadline.weight(.bold))
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text(pr.summaryText)
                                        .font(.caption.weight(.heavy).monospacedDigit())
                                        .foregroundStyle(EmberTheme.emberGlow)
                                }
                                .accessibilityIdentifier("pr-breakthrough-\(pr.exerciseID)")
                            }
                        }
                        .surfaceCard()
                    }

                    if needSupps {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("练后营养窗口", systemImage: "capsule.lefthalf.filled")
                                .font(.headline.weight(.bold))
                            Text("今日补剂已打卡 \(takenToday)/\(enabledSupps.count)，练后一键补齐。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("一键打卡今日全部补剂") {
                                store.checkAllTodaySupplements()
                                dismiss()
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .gymGlassButton(prominent: true)
                            .tint(EmberTheme.ember)
                        }
                        .surfaceCard()
                    }

                    Button("返回首页") { dismiss() }
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .gymGlassButton(prominent: false)
                        .accessibilityIdentifier("workout-summary-home")
                }
                .padding(20)
            }
            .navigationTitle("训练小结")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $sharing) {
                WorkoutShareSheet(workout: w)
            }
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .black).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .surfaceCard(padding: 12, radius: 18)
    }
}
