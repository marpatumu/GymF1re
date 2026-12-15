import SwiftUI

struct TrainTabView: View {
    private enum TrainModal: Identifiable {
        case editSet(SetEditTarget)
        case swapExercise(Int)
        case addExercise
        case exerciseDetail(ExerciseDefinition)
        case share(CompletedWorkout)

        var id: String {
            switch self {
            case .editSet(let target): "edit-\(target.id)"
            case .swapExercise(let idx): "swap-\(idx)"
            case .addExercise: "add-exercise"
            case .exerciseDetail(let def): "detail-\(def.id)"
            case .share(let workout): "share-\(workout.id)"
            }
        }
    }

    @Bindable var store: AppStore
    @State private var activeModal: TrainModal? = nil
    @State private var confirmingDiscard = false
    @State private var warmupExpanded = false
    @State private var completedWarmupDay: Day? = nil
    @State private var completedWarmupIDs: Set<String> = []
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let plan = store.todayPlan
        let todayWarmups = store.warmupsForToday()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let active = store.database.activeWorkout {
                    activeWorkoutHeader(active)
                    if !todayWarmups.isEmpty {
                        preWorkoutWarmupCard(warmups: todayWarmups)
                    }
                    activeExercisesList(active)
                    activeFooterActions(active)
                } else if store.database.isTemporaryRest(plan.day) {
                    temporaryRestCard(plan.day)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 6)))
                } else {
                    launchpadHero(plan)
                    if let done = plan.completedWorkout {
                        completedTodaySummary(done)
                    } else if let template = plan.template {
                        if !todayWarmups.isEmpty {
                            preWorkoutWarmupCard(warmups: todayWarmups)
                        }
                        templatePreviewList(template)
                    } else if plan.isRestDay {
                        restDaySanctuary
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle(AppBrand.name)
        .navigationBarTitleDisplayMode(.large)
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
        .sheet(item: $activeModal) { modal in
            switch modal {
            case .share(let workout):
                WorkoutShareSheet(workout: workout)
            case .editSet(let target):
                SetWeightPlateSheet(store: store, target: target)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            case .swapExercise(let idx):
                if let active = store.database.activeWorkout, active.exercises.indices.contains(idx) {
                    SwapExerciseSheet(
                        current: active.exercises[idx],
                        store: store
                    ) { chosen in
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
            }
        }
        .onAppear {
            if completedWarmupDay != store.today {
                completedWarmupDay = store.today
                completedWarmupIDs.removeAll()
            }
        }
        .onChange(of: store.today) { _, newDay in
            if completedWarmupDay != newDay {
                completedWarmupDay = newDay
                completedWarmupIDs.removeAll()
            }
        }
    }

    // MARK: - Launchpad (Pre-Workout)

    private func temporaryRestCard(_ day: Day) -> some View {
        let rolling = store.database.preferences.scheduleMode == .rollingThreeOnOneOff
        let next = store.scheduleEngine.upcomingSchedule(from: day.adding(1), days: 7)
            .first { $0.state == .upcoming && $0.template != nil }
        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("\(day.short) · \(day.weekdayTitle)")
                    .font(.caption.monospaced().bold())
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "moon.stars.fill")
                    .font(.title2)
                    .foregroundStyle(EmberTheme.accentInk(scheme))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("今天休息").font(.title.bold())
                Text(rolling ? "训练顺延一天，连练记录保留。" : "之后按原计划训练，连练记录保留。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let next {
                let when = next.day == day.adding(1) ? "明天" : "\(next.day.short) \(next.day.weekdayTitle)"
                HStack {
                    Text("下次训练").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(when) · \(next.displayTitle)").bold()
                        .accessibilityIdentifier("rest-next-workout")
                }
                .font(.subheadline)
            }
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.28)) {
                    store.setTemporaryRest(false, on: day)
                }
            } label: {
                Label("撤销休息，恢复今日计划", systemImage: "arrow.uturn.backward")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .gymGlassButton(prominent: false)
            .accessibilityIdentifier("undo-temporary-rest")
        }
        .surfaceCard(padding: 20, radius: 28)
    }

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
                Text("点击动作即播示范")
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
                    Button {
                        store.openVideo(exerciseID: def.id)
                    } label: {
                        HStack(spacing: 12) {
                            OfflinePosterView(exerciseID: def.id, mediaStore: store.mediaStore, width: 68, height: 50, cornerRadius: 12)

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
                            Spacer(minLength: 4)
                            Image(systemName: "play.circle.fill")
                                .font(.title3)
                                .foregroundStyle(EmberTheme.ember.opacity(0.85))
                        }
                        .surfaceCard(padding: 12, radius: 20)
                    }
                    .buttonStyle(.plain)
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityIdentifier("preview-video-\(def.id)")
                }
            }
        }
    }

    private var restDaySanctuary: some View {
        let tomorrow = store.today.adding(1)
        let nextPlan = store.scheduleEngine.dayPlan(on: tomorrow)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars.fill")
                    .font(.title2)
                    .foregroundStyle(EmberTheme.accentInk(scheme))
                    .frame(width: 46, height: 46)
                    .background(EmberTheme.ember.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("今日休息")
                        .font(.headline.weight(.bold))
                    Text("今天暂停训练提醒和补剂打卡。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let nextTemplate = nextPlan.template {
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("明日预告 · \(tomorrow.weekdayTitle)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                        Text(nextTemplate.title)
                            .font(.subheadline.weight(.bold))
                        Text("\(nextTemplate.exercises.count) 个动作 · \(nextTemplate.totalSets) 组")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("提前开练") {
                        store.startWorkout(template: nextTemplate)
                    }
                    .font(.caption.weight(.bold))
                    .gymGlassButton(prominent: false)
                }
            }
        }
        .surfaceCard()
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

    private func activeWorkoutHeader(_ active: ActiveWorkout) -> some View {
        return VStack(alignment: .leading, spacing: 12) {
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
            }
        }
        .surfaceCard(padding: 16, radius: 24)
        .accessibilityIdentifier("active-workout-header")
    }

    private func activeExercisesList(_ active: ActiveWorkout) -> some View {
        ForEach(Array(active.exercises.enumerated()), id: \.element.id) { exIndex, exerciseLog in
            ActiveExerciseCard(
                exerciseIndex: exIndex,
                exerciseLog: exerciseLog,
                previousLog: OverloadAdvisor.lastLog(for: exerciseLog.exerciseID, before: active.day, in: store.database.workouts),
                store: store,
                onTapSetLoad: { setIdx in
                    activeModal = .editSet(SetEditTarget(exerciseIndex: exIndex, setIndex: setIdx))
                },
                onSwap: { activeModal = .swapExercise(exIndex) },
                onInspectDetail: {
                    if let def = store.exercise(exerciseLog.exerciseID) {
                        activeModal = .exerciseDetail(def)
                    }
                }
            )
        }
    }

    private func activeFooterActions(_ active: ActiveWorkout) -> some View {
        VStack(spacing: 12) {
            Button {
                activeModal = .addExercise
            } label: {
                Label("从动作库添加动作", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .gymGlassButton(prominent: false)
            .accessibilityIdentifier("active-add-exercise-button")

            Button {
                store.finishActiveWorkout()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                    Text(active.completedSetsCount >= active.totalTargetSets ? "完成本次训练" : "今天先练到这，保存 \(active.completedSetsCount) 组")
                }
                .font(.headline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .gymGlassButton(prominent: true)
            .tint(EmberTheme.ember)
            .disabled(active.completedSetsCount == 0)
            .accessibilityIdentifier("finish-workout-button")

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

// MARK: - Live Set Matrix Exercise Card

private struct ActiveExerciseCard: View {
    let exerciseIndex: Int
    let exerciseLog: ExerciseLog
    let previousLog: ExerciseLog?
    let store: AppStore
    let onTapSetLoad: (Int) -> Void
    let onSwap: () -> Void
    let onInspectDetail: () -> Void
    @State private var showTechnique = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let def = store.exercise(exerciseLog.exerciseID)
        let accent = EmberTheme.muscleColor(exerciseLog.muscle, scheme: scheme)
        let allDone: Bool = {
            guard !exerciseLog.sets.isEmpty else { return false }
            if exerciseLog.muscle == .warmup {
                return exerciseLog.completedAnySetsCount >= exerciseLog.sets.count
            }
            let workingTarget = exerciseLog.sets.filter { !$0.isWarmup }.count
            return workingTarget > 0 && exerciseLog.completedWorkingSets.count >= workingTarget
        }()

        VStack(alignment: .leading, spacing: 12) {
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

                Menu {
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
                    Button {
                        store.restTimer.start(
                            seconds: exerciseLog.restSeconds,
                            exerciseName: exerciseLog.exerciseName,
                            workoutTitle: store.database.activeWorkout?.displayTitle ?? AppBrand.name
                        )
                    } label: {
                        Label("手动开启组间计时", systemImage: "timer")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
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
                Text("组").frame(width: 26, alignment: .center)
                Text("上次").frame(width: 64, alignment: .leading)
                Text("重量 kg").frame(maxWidth: .infinity, alignment: .center)
                Text("次数").frame(width: 58, alignment: .center)
                Text("完成").frame(width: 38, alignment: .center)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.secondary)

            // Live Set Rows
            ForEach(Array(exerciseLog.sets.enumerated()), id: \.element.id) { sIdx, set in
                let prevSet = previousLog?.completedWorkingSets.dropFirst(sIdx).first
                HStack(spacing: 8) {
                    Text("\(set.index)")
                        .font(.caption.weight(.heavy).monospacedDigit())
                        .foregroundStyle(set.isCompleted ? EmberTheme.accentInk(scheme) : Color.secondary)
                        .frame(width: 26)

                    Text(prevSet.map { "\(WeightFormatter.string(fromHalfKg: $0.weightHalfKg))×\($0.reps)" } ?? "—")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .leading)
                        .lineLimit(1)

                    Button {
                        onTapSetLoad(sIdx)
                    } label: {
                        Text(WeightFormatter.string(fromHalfKg: set.weightHalfKg))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onTapSetLoad(sIdx)
                    } label: {
                        Text("\(set.reps)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.primary)
                            .frame(width: 58, height: 36)
                            .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.toggleSetCompletion(exerciseIndex: exerciseIndex, setIndex: sIdx)
                    } label: {
                        Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(set.isCompleted ? EmberTheme.ember : Color.secondary.opacity(0.45))
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("set-check-\(exerciseLog.exerciseID)-\(sIdx + 1)")
                }
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(set.isCompleted ? EmberTheme.ember.opacity(scheme == .dark ? 0.12 : 0.08) : Color.clear)
                )
            }

            // Quick Add Set Row
            HStack {
                Button {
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

// MARK: - Quick Weight, Reps & Barbell Plate Calculator Sheet

private struct SetEditTarget: Identifiable {
    let exerciseIndex: Int
    let setIndex: Int
    var id: String { "\(exerciseIndex)-\(setIndex)" }
}

private struct SetWeightPlateSheet: View {
    let store: AppStore
    let target: SetEditTarget
    @State private var weightHalfKg: Int = 0
    @State private var reps: Int = 10
    @State private var cascadeRemaining = true
    @State private var includeOlympicBar = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let active = store.database.activeWorkout,
                       active.exercises.indices.contains(target.exerciseIndex) {
                        let ex = active.exercises[target.exerciseIndex]
                        let def = store.exercise(ex.exerciseID)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(ex.exerciseName) · 第 \(target.setIndex + 1) 组")
                                .font(.headline.weight(.heavy))
                            if let rule = def?.recordingRule {
                                Text(rule).font(.caption).foregroundStyle(.secondary)
                            }
                        }

                        // Weight Adjuster
                        VStack(spacing: 12) {
                            Text(WeightFormatter.kgString(fromHalfKg: weightHalfKg))
                                .font(.system(size: 38, weight: .black, design: .rounded).monospacedDigit())
                                .foregroundStyle(EmberTheme.accentInk(scheme))

                            LiquidGlassCluster(spacing: 8) {
                                HStack(spacing: 8) {
                                    stepChip("-5", delta: -10)
                                    stepChip("-2.5", delta: -5)
                                    stepChip("-1", delta: -2)
                                    stepChip("+1", delta: 2)
                                    stepChip("+2.5", delta: 5)
                                    stepChip("+5", delta: 10)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .surfaceCard(padding: 16, radius: 22)

                        // Reps Adjuster
                        HStack {
                            Text("次数")
                                .font(.headline.weight(.bold))
                            Spacer()
                            Button { reps = max(1, reps - 1) } label: {
                                Image(systemName: "minus").frame(width: 40, height: 36)
                            }
                            .gymGlassButton(prominent: false)

                            Text("\(reps) 次")
                                .font(.title3.weight(.black).monospacedDigit())
                                .frame(minWidth: 66)

                            Button { reps = min(100, reps + 1) } label: {
                                Image(systemName: "plus").frame(width: 40, height: 36)
                            }
                            .gymGlassButton(prominent: false)
                        }
                        .surfaceCard(padding: 14, radius: 20)

                        Toggle("同步重量到后续未完成组", isOn: $cascadeRemaining)
                            .font(.subheadline.weight(.semibold))
                            .tint(EmberTheme.ember)
                            .surfaceCard(padding: 14, radius: 20)

                        // Built-in Plate Calculator
                        if weightHalfKg > 0 {
                            plateCalculatorCard
                        }
                    }
                }
                .padding(18)
            }
            .navigationTitle("调整重量与次数")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认") {
                        store.updateSet(
                            exerciseIndex: target.exerciseIndex,
                            setIndex: target.setIndex,
                            weightHalfKg: weightHalfKg,
                            reps: reps,
                            cascadeRemaining: cascadeRemaining
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if let active = store.database.activeWorkout,
                   active.exercises.indices.contains(target.exerciseIndex),
                   active.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) {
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
            }
        }
    }

    private func stepChip(_ label: String, delta: Int) -> some View {
        Button(label) {
            weightHalfKg = max(0, min(1000, weightHalfKg + delta))
        }
        .font(.caption.weight(.bold).monospacedDigit())
        .frame(maxWidth: .infinity, minHeight: 36)
        .foregroundStyle(delta > 0 ? EmberTheme.accentInk(scheme) : Color.primary)
        .liquidGlassCapsule(tint: delta > 0 ? EmberTheme.ember : nil, interactive: true)
        .buttonStyle(.plain)
    }

    private var plateCalculatorCard: some View {
        let breakdown = PlateBreakdown.calculate(totalHalfKg: weightHalfKg, barHalfKg: includeOlympicBar ? 40 : 0)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("杠铃片速算（每侧）", systemImage: "dumbbell.fill")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Toggle("含 20kg 杆", isOn: $includeOlympicBar)
                    .labelsHidden()
                    .tint(EmberTheme.ember)
                Text("含20kg杆").font(.caption2).foregroundStyle(.secondary)
            }
            if breakdown.platesPerSide.isEmpty {
                Text("无需额外挂片").font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(breakdown.platesPerSide) { plate in
                        VStack(spacing: 2) {
                            Text("\(plate.label)kg")
                                .font(.caption.weight(.black).monospacedDigit())
                            Text("×\(plate.countPerSide)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .surfaceCard(padding: 14, radius: 20)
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
                        VStack(alignment: .leading, spacing: 8) {
                            Label("突破个人纪录（New PR）", systemImage: "trophy.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Color.yellow)
                            ForEach(celebration.newPRs, id: \.self) { name in
                                Text("• \(name)").font(.subheadline.weight(.semibold))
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
