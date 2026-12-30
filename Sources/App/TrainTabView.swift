import SwiftUI

struct TrainTabView: View {
    private enum TrainModal: Identifiable {
        case swapActive(Int)
        case swapPlanned(ExerciseSwapContext)
        case addExercise
        case exerciseDetail(ExerciseDefinition)
        case editNote(id: String, name: String)
        case upcomingPreview(DayPlan)
        case share(CompletedWorkout)

        var id: String {
            switch self {
            case .swapActive(let idx): "swap-active-\(idx)"
            case .swapPlanned(let ctx): "swap-planned-\(ctx.id.uuidString)"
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
                                launchpadHero(plan, warmups: todayWarmups)
                                if let done = plan.completedWorkout {
                                    completedTodaySummary(done)
                                } else if let baseTemplate = store.launchpadTemplate(for: plan) {
                                    if warmupExpanded && !todayWarmups.isEmpty {
                                        warmupChecklistPanel(warmups: todayWarmups)
                                            .transition(.opacity.combined(with: .move(edge: .top)))
                                    }
                                    templatePreviewList(baseTemplate)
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
            case .swapActive(let idx):
                if let active = store.database.activeWorkout, active.exercises.indices.contains(idx) {
                    let current = active.exercises[idx]
                    let canPersist = current.canonicalExerciseID != nil && !active.templateID.hasPrefix("legacy-")
                    let slotKey = WorkoutTemplate.trackSlotKey(from: active.templateID)
                    let canonicalID = current.canonicalExerciseID ?? current.exerciseID
                    let siblings = Set(active.exercises.enumerated().compactMap { i, ex in i == idx ? nil : ex.exerciseID })
                    let permSiblings = canPersist
                        ? ScientificProgram.permanentSiblingExerciseIDs(
                            trackSlotKey: slotKey,
                            excludingCanonicalID: canonicalID,
                            overrides: store.database.exerciseOverrides,
                            catalog: store.exerciseCatalog
                        )
                        : []
                    let ctx = ExerciseSwapContext(
                        dayTitle: active.displayTitle,
                        trackSlotKey: slotKey,
                        currentExerciseID: current.exerciseID,
                        canonicalExerciseID: canonicalID,
                        muscle: current.muscle,
                        completedSetsCount: current.completedAnySetsCount,
                        excludedExerciseIDs: siblings,
                        permanentExcludedExerciseIDs: permSiblings,
                        allowTodayOnly: true,
                        allowPermanent: canPersist,
                        defaultScope: .todayOnly
                    )
                    ExerciseSwapSheet(
                        context: ctx,
                        store: store,
                        onApply: { chosen, scope in
                            setInlineEdit(nil)
                            _ = store.swapExercise(at: idx, with: chosen, persistPermanently: scope == .permanent)
                            activeModal = nil
                        },
                        onRestoreDefault: canPersist && current.exerciseID != canonicalID ? { scope in
                            if let orig = store.exercise(canonicalID) {
                                setInlineEdit(nil)
                                _ = store.swapExercise(at: idx, with: orig, persistPermanently: scope == .permanent)
                            }
                            activeModal = nil
                        } : nil
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            case .swapPlanned(let ctx):
                ExerciseSwapSheet(
                    context: ctx,
                    store: store,
                    onApply: { chosen, scope in
                        if scope == .permanent {
                            _ = store.setPermanentExerciseSwap(
                                trackSlotKey: ctx.trackSlotKey,
                                canonicalExerciseID: ctx.canonicalExerciseID,
                                replacementID: chosen.id
                            )
                        } else {
                            store.setTodayOneTimeSwap(
                                trackSlotKey: ctx.trackSlotKey,
                                canonicalExerciseID: ctx.canonicalExerciseID,
                                replacementID: chosen.id
                            )
                        }
                        activeModal = nil
                    },
                    onRestoreDefault: ctx.currentExerciseID != ctx.canonicalExerciseID ? { scope in
                        if scope == .permanent {
                            _ = store.setPermanentExerciseSwap(
                                trackSlotKey: ctx.trackSlotKey,
                                canonicalExerciseID: ctx.canonicalExerciseID,
                                replacementID: nil
                            )
                        } else {
                            store.setTodayOneTimeSwap(
                                trackSlotKey: ctx.trackSlotKey,
                                canonicalExerciseID: ctx.canonicalExerciseID,
                                replacementID: ctx.canonicalExerciseID
                            )
                        }
                        activeModal = nil
                    } : nil
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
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

    // MARK: - Editorial "余燃" Launchpad (Pre-Workout, Unified Dark & Warm-Stone Light)

    private func launchpadHero(_ plan: DayPlan, warmups: [ExerciseDefinition]) -> some View {
        let baseTemplate = store.launchpadTemplate(for: plan)
        let effectiveTemplate = baseTemplate?.applying(mode: store.selectedSessionMode, catalog: store.exerciseCatalog)
        let stdMinutes = baseTemplate?.estimatedMinutes ?? 45
        let expressMinutes = baseTemplate?.applying(mode: .express, catalog: store.exerciseCatalog).estimatedMinutes ?? 30
        let doneWarmups = warmups.filter { completedWarmupIDs.contains($0.id) }.count

        return VStack(alignment: .leading, spacing: 0) {
            // Slanted vector date lockup matching D-Edition "余燃"
            HStack(alignment: .bottom, spacing: 8) {
                RestVectorDateView(
                    text: store.today.short,
                    capHeight: 24,
                    horizontalScale: 1.08,
                    skewDegrees: -9.0,
                    ink: EmberTheme.primaryInk(scheme),
                    separator: EmberTheme.emberSlash(scheme)
                )
                Text(store.today.weekdayTitle)
                    .font(.system(size: 14, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                    .modifier(RestSkewXModifier(degrees: -8.0, anchorHeight: 15))
                    .padding(.bottom, 1)
                Spacer(minLength: 4)
                if let done = plan.completedWorkout {
                    EmberBadge(
                        text: done.isPartial ? "部分完成" : "已完成",
                        foreground: EmberTheme.emberEspresso,
                        background: EmberTheme.emberGlow
                    )
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(store.today.short) \(store.today.weekdayTitle)")
            .padding(.top, 2)

            // Editorial Hero Title + Ember Double Slash
            HStack(alignment: .center, spacing: 10) {
                Text(plan.displayTitle)
                    .font(.system(size: 38, weight: .black))
                    .tracking(-0.8)
                    .foregroundStyle(EmberTheme.primaryInk(scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                EmberDoubleSlashGlyph(height: 26, color: EmberTheme.emberSlash(scheme))
                Spacer(minLength: 0)
            }
            .padding(.top, 14)

            // Clean numeric subline
            Group {
                if let done = plan.completedWorkout {
                    Text("今日已练 \(done.totalCompletedSets) 组 · 共 \(WeightFormatter.tonnageString(fromHalfKg: done.totalTonnageHalfKg))")
                } else if let effective = effectiveTemplate {
                    Text("\(effective.exercises.count) 个动作 · \(effective.totalSets) 组 · 约 \(effective.estimatedMinutes) 分钟")
                        .accessibilityIdentifier("launchpad-session-summary")
                } else {
                    Text("今天没有安排训练")
                }
            }
            .font(.subheadline.weight(.medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.top, 6)

            // Ultra-restrained 4-step hairline rhythm bar
            if store.database.preferences.scheduleMode == .rollingThreeOnOneOff {
                rollingRhythmRail(step: plan.stepInBlock, isRest: plan.isRestDay, completed: plan.state == .completed)
                    .padding(.top, 16)
            }

            if let done = plan.completedWorkout, !done.exercises.isEmpty {
                VStack(spacing: 10) {
                    if done.totalCompletedSets > 0 {
                        Button {
                            activeModal = .share(done)
                        } label: {
                            Label("分享打卡图", systemImage: "square.and.arrow.up")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .gymGlassButton(prominent: !done.isPartial)
                        .tint(EmberTheme.ember)
                        .accessibilityIdentifier("share-today-workout")
                    }
                    Button {
                        store.resumeTodayWorkout(done.id)
                    } label: {
                        Label(done.isPartial ? "继续训练" : "撤销完成，继续训练", systemImage: "arrow.uturn.backward")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .gymGlassButton(prominent: done.isPartial)
                    .accessibilityIdentifier("resume-today-workout")
                }
                .padding(.top, 18)
            } else if let effective = effectiveTemplate, plan.completedWorkout == nil {
                // 3-Way Session Mode Rail (Standard / Express ~30m / Boost +1 Set)
                HStack(spacing: 6) {
                    sessionModeButton(mode: .standard, title: "标准 · \(stdMinutes)分")
                    sessionModeButton(mode: .express, title: "极速 · \(expressMinutes)分")
                    sessionModeButton(mode: .boost, title: "拉满 · +1组")
                }
                .padding(4)
                .background(EmberTheme.subtleGlass(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75)
                        .allowsHitTesting(false)
                )
                .padding(.top, 16)

                // Signature 17-Stripe Ember CTA Card (exact DNA from D-Edition "余燃")
                Button {
                    store.startWorkout(template: effective)
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Image("LaunchMark")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16, height: 13)
                                    .accessibilityHidden(true)
                                Text(launchpadCTAKicker(for: effective))
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(EmberTheme.emberUmber.opacity(0.92))

                            Text("开始今日训练")
                                .font(.system(size: 26, weight: .black))
                                .tracking(-0.5)
                                .foregroundStyle(EmberTheme.emberEspresso)
                                .modifier(RestSkewXModifier(degrees: -6.0, anchorHeight: 28))
                        }
                        Spacer(minLength: 8)
                        ZStack {
                            Circle()
                                .fill(EmberTheme.emberCircleFill)
                                .frame(width: 46, height: 46)
                            RestJumpArrowGlyph(scale: 0.90)
                        }
                    }
                    .padding(.leading, 22)
                    .padding(.trailing, 20)
                    .frame(maxWidth: .infinity, minHeight: 102, alignment: .leading)
                    .background {
                        RestScheduleCardBackground(cornerRadius: 22)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
                .shadow(color: EmberTheme.ember.opacity(scheme == .dark ? 0.24 : 0.16), radius: 18, y: 8)
                .accessibilityLabel("开始今日训练")
                .accessibilityHint("进入今日训练记组")
                .accessibilityIdentifier("start-workout-button")
                .padding(.top, 14)

                // Quiet secondary action row: Temporary Rest + Inline Warmup Pill
                HStack(spacing: 10) {
                    if plan.state == .ready {
                        Button {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.32)) {
                                store.setTemporaryRest(true, on: plan.day)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "moon.stars")
                                    .font(.caption.weight(.semibold))
                                Text("今天练不了")
                                    .font(.footnote.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(EmberTheme.subtleGlass(scheme), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(EmberTheme.subtleGlassBorder(scheme), lineWidth: 0.8)
                                    .allowsHitTesting(false)
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("标记今天临时休息，今天内可撤销")
                        .accessibilityIdentifier("temporary-rest")
                    }

                    if !warmups.isEmpty {
                        let teal = EmberTheme.muscleColor(.warmup, scheme: scheme)
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                warmupExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(teal)
                                    .frame(width: 7, height: 7)
                                Text("练前分部位热身")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(EmberTheme.primaryInk(scheme))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(doneWarmups > 0 ? "\(doneWarmups)/\(warmups.count)" : "\(warmups.count) 项 · 5 分")
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Image(systemName: warmupExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(EmberTheme.card(scheme), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.8)
                                    .allowsHitTesting(false)
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("today-warmup-toggle")
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    private func launchpadCTAKicker(for template: WorkoutTemplate) -> String {
        switch store.selectedSessionMode {
        case .express:
            return "极速精简 · 保留主项与核心"
        case .boost:
            if let first = template.exercises.first,
               let advice = OverloadAdvisor.suggest(
                   for: first,
                   before: store.today,
                   in: store.database.workouts,
                   catalog: store.exerciseCatalog,
                   isDeload: template.phaseIndex == 3
               ),
               advice.suggestedWeightHalfKg > 0 {
                return "精力拉满 · 主项加 1 组 · \(WeightFormatter.kgString(fromHalfKg: advice.suggestedWeightHalfKg))"
            }
            return "精力拉满 · 主项加 1 组冲量"
        case .standard:
            if let first = template.exercises.first,
               let advice = OverloadAdvisor.suggest(
                   for: first,
                   before: store.today,
                   in: store.database.workouts,
                   catalog: store.exerciseCatalog,
                   isDeload: template.phaseIndex == 3
               ),
               advice.suggestedWeightHalfKg > 0 {
                let prev = OverloadAdvisor.lastLog(for: first.exerciseID, before: store.today, in: store.database.workouts)
                if let prevW = prev?.maxWeightHalfKg, prevW > 0, prevW != advice.suggestedWeightHalfKg {
                    return "建议主推 \(WeightFormatter.kgString(fromHalfKg: advice.suggestedWeightHalfKg)) · 上次 \(WeightFormatter.kgString(fromHalfKg: prevW))"
                }
                return "建议主推 \(WeightFormatter.kgString(fromHalfKg: advice.suggestedWeightHalfKg))"
            }
            return "状态就绪 · 点击即刻开练"
        }
    }

    private func sessionModeButton(mode: WorkoutSessionMode, title: String) -> some View {
        let active = store.selectedSessionMode == mode
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                store.selectedSessionMode = mode
            }
        } label: {
            Text(title)
                .font(.caption.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(active ? EmberTheme.primaryInk(scheme) : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(
                    active ? EmberTheme.card(scheme) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .shadow(color: active ? Color.black.opacity(scheme == .dark ? 0.24 : 0.08) : .clear, radius: 6, y: 2)
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("launchpad-mode-\(mode.rawValue)")
    }

    private func rollingRhythmRail(step: Int, isRest: Bool, completed: Bool) -> some View {
        let nodes: [(idx: Int, title: String, code: String)] = [
            (1, "胸", "01"),
            (2, "背", "02"),
            (3, "肩", "03"),
            (0, "休", "04"),
        ]
        return HStack(spacing: 10) {
            ForEach(nodes, id: \.idx) { node in
                let isCurrent = isRest ? (node.idx == 0) : (node.idx == step)
                let isDone = (isRest && node.idx != 0) || (!isRest && node.idx > 0 && node.idx < step) || (isCurrent && completed)
                VStack(alignment: .leading, spacing: 6) {
                    Capsule()
                        .fill(isCurrent ? EmberTheme.ember : (isDone ? EmberTheme.ember.opacity(0.45) : EmberTheme.hairline(scheme)))
                        .frame(height: 3)
                    HStack(spacing: 4) {
                        Text(node.title)
                            .font(.caption2.weight(isCurrent ? .heavy : .semibold))
                            .foregroundStyle(isCurrent ? EmberTheme.primaryInk(scheme) : Color.secondary)
                        Spacer(minLength: 2)
                        if isCurrent {
                            Text(completed ? "已完" : "今日")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(EmberTheme.accentInk(scheme))
                        } else if isDone {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(EmberTheme.accentInk(scheme).opacity(0.75))
                        } else {
                            Text(node.code)
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.secondary.opacity(0.65))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func warmupChecklistPanel(warmups: [ExerciseDefinition]) -> some View {
        let teal = EmberTheme.muscleColor(.warmup, scheme: scheme)
        return VStack(spacing: 8) {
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
                                cornerRadius: 9,
                                showPlayBadge: false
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
        .surfaceCard(padding: 14, radius: 20)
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
        let trimmedIDs = template.trimmedCanonicalIDs(for: store.selectedSessionMode, catalog: store.exerciseCatalog)
        let adapted = template.applying(mode: store.selectedSessionMode, catalog: store.exerciseCatalog)
        let adaptedByCanonical = Dictionary(uniqueKeysWithValues: adapted.exercises.map { ($0.canonicalExerciseID, $0) })

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("今日动作")
                    .font(.headline.weight(.heavy))
                Spacer()
                if status.total > 0 {
                    if status.ready >= status.total {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(red: 52/255, green: 211/255, blue: 153/255))
                                .frame(width: 6, height: 6)
                            Text("\(status.ready)/\(status.total) 示范已离线")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    } else if store.mediaStore.isBatchDownloading {
                        Text("准备中 \(store.mediaStore.batchDoneCount)/\(store.mediaStore.batchTotalCount)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                    } else {
                        Button {
                            store.prepareTodayVideosNow()
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(EmberTheme.ember)
                                    .frame(width: 6, height: 6)
                                Text("离线 \(status.ready)/\(status.total) · 下载")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(EmberTheme.accentInk(scheme))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("train-download-today-videos")
                    }
                }
            }
            .padding(.top, 4)

            VStack(spacing: 0) {
                Rectangle()
                    .fill(EmberTheme.hairline(scheme))
                    .frame(height: 0.75)

                ForEach(Array(template.exercises.enumerated()), id: \.element.canonicalExerciseID) { idx, planned in
                    if let def = store.exercise(planned.exerciseID) {
                        let isTrimmed = trimmedIDs.contains(planned.canonicalExerciseID)
                        let effectivePlanned = adaptedByCanonical[planned.canonicalExerciseID] ?? planned
                        let advice = OverloadAdvisor.suggest(
                            for: effectivePlanned,
                            before: store.today,
                            in: store.database.workouts,
                            catalog: store.exerciseCatalog,
                            isDeload: template.phaseIndex == 3
                        )
                        let isSwapped = planned.isOverridden
                        let siblings = Set(template.exercises.enumerated().compactMap { i, item in i == idx ? nil : item.exerciseID })

                        HStack(spacing: 12) {
                            Button {
                                store.openVideo(exerciseID: def.id)
                            } label: {
                                OfflinePosterView(
                                    exerciseID: def.id,
                                    mediaStore: store.mediaStore,
                                    width: 58,
                                    height: 43,
                                    cornerRadius: 10,
                                    showPlayBadge: false
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("播放\(def.name)示范视频")

                            Button {
                                activeModal = .exerciseDetail(def)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(def.name)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(EmberTheme.primaryInk(scheme))
                                            .strikethrough(isTrimmed, color: .secondary)
                                            .lineLimit(1)
                                        Text(def.muscle.title)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(EmberTheme.subtleGlass(scheme), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        if isSwapped && !isTrimmed {
                                            Text("已换")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(EmberTheme.accentInk(scheme))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(EmberTheme.ember.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        }
                                    }

                                    if isTrimmed {
                                        Text("极速模式已精简")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                    } else {
                                        HStack(spacing: 7) {
                                            Text(def.isTimedHold
                                                 ? "\(effectivePlanned.sets)组×\(effectivePlanned.reps)秒 · 休\(WeightFormatter.restLabel(effectivePlanned.restSeconds))"
                                                 : "\(effectivePlanned.sets)×\(effectivePlanned.reps) · 休\(WeightFormatter.restLabel(effectivePlanned.restSeconds))")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                            if let advice {
                                                Text(advice.badgeText)
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(advice.isUpgrade ? EmberTheme.accentInk(scheme) : Color.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("preview-detail-\(def.id)")

                            HStack(spacing: 2) {
                                if !isTrimmed && !store.alternatives(for: def.id).isEmpty {
                                    let permSiblings = ScientificProgram.permanentSiblingExerciseIDs(
                                        trackSlotKey: template.trackSlotKey,
                                        excludingCanonicalID: planned.canonicalExerciseID,
                                        overrides: store.database.exerciseOverrides,
                                        catalog: store.exerciseCatalog
                                    )
                                    Button {
                                        activeModal = .swapPlanned(ExerciseSwapContext(
                                            dayTitle: template.title,
                                            trackSlotKey: template.trackSlotKey,
                                            currentExerciseID: def.id,
                                            canonicalExerciseID: planned.canonicalExerciseID,
                                            muscle: def.muscle,
                                            completedSetsCount: 0,
                                            excludedExerciseIDs: siblings,
                                            permanentExcludedExerciseIDs: permSiblings,
                                            allowTodayOnly: true,
                                            allowPermanent: true,
                                            defaultScope: .permanent
                                        ))
                                    } label: {
                                        Image(systemName: "arrow.left.arrow.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 32, height: 32)
                                            .background(EmberTheme.subtleGlass(scheme), in: Circle())
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75)
                                                    .allowsHitTesting(false)
                                            )
                                            .frame(width: 40, height: 40)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("替换\(def.name)")
                                    .accessibilityIdentifier("preview-swap-\(def.id)")
                                }

                                Button {
                                    store.openVideo(exerciseID: def.id)
                                } label: {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(EmberTheme.ember)
                                        .frame(width: 32, height: 32)
                                        .background(EmberTheme.ember.opacity(0.11), in: Circle())
                                        .overlay(
                                            Circle()
                                                .strokeBorder(EmberTheme.ember.opacity(0.26), lineWidth: 0.75)
                                                .allowsHitTesting(false)
                                        )
                                        .frame(width: 40, height: 40)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("播放\(def.name)示范")
                                .accessibilityIdentifier("preview-video-\(def.id)")
                            }
                        }
                        .padding(.vertical, 12)
                        .opacity(isTrimmed ? 0.42 : 1.0)

                        Rectangle()
                            .fill(EmberTheme.hairline(scheme))
                            .frame(height: 0.75)
                    }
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
        .accessibilityElement(children: .contain)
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
                            onSwap: { activeModal = .swapActive(exIndex) },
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
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(cascadeRemaining ? EmberTheme.accentInk(scheme) : Color.secondary)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(
                                cascadeRemaining ? EmberTheme.ember.opacity(0.16) : EmberTheme.elevated(scheme),
                                in: Capsule()
                            )
                            .fixedSize(horizontal: true, vertical: false)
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
                    numKey("⌫", systemImage: "delete.left", id: "inline-key-backspace") { handleBackspace() }
                }
                HStack(spacing: 6) {
                    ForEach(["6", "7", "8", "9", "0"], id: \.self) { digit in
                        numKey(digit) { appendDigit(digit) }
                    }
                    if target.field == .weight {
                        numKey(".5", id: "inline-key-half") { toggleHalfKg() }
                    } else {
                        numKey("清空", id: "inline-key-clear") { clearCurrentValue() }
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
        .accessibilityElement(children: .contain)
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
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .frame(maxWidth: .infinity, minHeight: 30)
        .foregroundStyle(delta > 0 ? EmberTheme.accentInk(scheme) : Color.primary)
        .background(
            delta > 0 ? EmberTheme.ember.opacity(0.14) : EmberTheme.elevated(scheme),
            in: Capsule()
        )
        .buttonStyle(.plain)
        .accessibilityIdentifier("inline-step-\(label)")
    }

    private func numKey(_ label: String, systemImage: String? = nil, id: String? = nil, action: @escaping () -> Void) -> some View {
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
        .accessibilityIdentifier(id ?? "inline-key-\(label)")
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

// MARK: - Unified Exercise Swapper (Today-Only vs Permanent Template Override)

enum ExerciseSwapScope: Equatable {
    case todayOnly
    case permanent
}

struct ExerciseSwapContext: Identifiable {
    let id = UUID()
    let dayTitle: String
    let trackSlotKey: String
    let currentExerciseID: String
    let canonicalExerciseID: String
    let muscle: MuscleGroup
    let completedSetsCount: Int
    let excludedExerciseIDs: Set<String>
    let permanentExcludedExerciseIDs: Set<String>
    let allowTodayOnly: Bool
    let allowPermanent: Bool
    let defaultScope: ExerciseSwapScope
}

struct ExerciseSwapSheet: View {
    let context: ExerciseSwapContext
    let store: AppStore
    let onApply: (ExerciseDefinition, ExerciseSwapScope) -> Void
    let onRestoreDefault: ((ExerciseSwapScope) -> Void)?

    @State private var scope: ExerciseSwapScope
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    init(
        context: ExerciseSwapContext,
        store: AppStore,
        onApply: @escaping (ExerciseDefinition, ExerciseSwapScope) -> Void,
        onRestoreDefault: ((ExerciseSwapScope) -> Void)? = nil
    ) {
        self.context = context
        self.store = store
        self.onApply = onApply
        self.onRestoreDefault = onRestoreDefault
        _scope = State(initialValue: context.defaultScope)
    }

    private var effectiveScope: ExerciseSwapScope {
        if !context.allowPermanent { return .todayOnly }
        if !context.allowTodayOnly { return .permanent }
        return scope
    }

    private var activeExcludedIDs: Set<String> {
        effectiveScope == .permanent
            ? context.excludedExerciseIDs.union(context.permanentExcludedExerciseIDs)
            : context.excludedExerciseIDs
    }

    private var candidateOptions: [ExerciseDefinition] {
        let excluded = activeExcludedIDs
        let base = store.alternatives(for: context.currentExerciseID)
            .filter { $0.id != context.currentExerciseID && !excluded.contains($0.id) }
        if !base.isEmpty { return base }
        return store.exerciseCatalog.exercises(in: context.muscle)
            .filter { $0.id != context.currentExerciseID && !excluded.contains($0.id) }
    }

    var body: some View {
        let currentName = store.exercise(context.currentExerciseID)?.name ?? "当前动作"
        let canonicalName = store.exercise(context.canonicalExerciseID)?.name
        let options = candidateOptions
        let canRestoreInCurrentScope = !activeExcludedIDs.contains(context.canonicalExerciseID)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("替换 · \(currentName)")
                                .font(.headline.weight(.black))
                                .foregroundStyle(EmberTheme.primaryInk(scheme))
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Text(context.dayTitle)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(EmberTheme.accentInk(scheme))
                        }
                        Text("系统会自动加载新动作的历史负重与器械备忘。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if context.completedSetsCount > 0 {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.orange)
                            Text("当前动作已完成 \(context.completedSetsCount) 组，替换后将按新动作重新记组。")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if context.allowTodayOnly && context.allowPermanent {
                        HStack(spacing: 8) {
                            scopeCard(
                                target: .todayOnly,
                                title: "仅今日替换",
                                detail: "器械被占，下次自动恢复",
                                id: "swap-scope-today"
                            )
                            scopeCard(
                                target: .permanent,
                                title: "以后永久替换",
                                detail: "\(context.dayTitle)默认采用，随时还原",
                                id: "swap-scope-permanent"
                            )
                        }
                    } else if context.allowPermanent {
                        Text("将永久替换后续\(context.dayTitle)中的该动作，随时可一键还原官方默认。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let onRestoreDefault, let canonicalName,
                       context.currentExerciseID != context.canonicalExerciseID,
                       canRestoreInCurrentScope {
                        let restoreTitle = effectiveScope == .permanent
                            ? "永久还原官方默认（\(canonicalName)）"
                            : "仅今日还原默认（\(canonicalName)）"
                        Button {
                            onRestoreDefault(effectiveScope)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.uturn.backward.circle.fill")
                                    .font(.subheadline.weight(.bold))
                                Text(restoreTitle)
                                    .font(.subheadline.weight(.bold))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(EmberTheme.ember.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(EmberTheme.ember.opacity(0.32), lineWidth: 0.9)
                                    .allowsHitTesting(false)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("swap-restore-default")
                    }

                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(EmberTheme.hairline(scheme))
                            .frame(height: 0.75)

                        if options.isEmpty {
                            Text("当前暂无可替换的同肌群动作。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(options) { option in
                                HStack(spacing: 12) {
                                    OfflinePosterView(
                                        exerciseID: option.id,
                                        mediaStore: store.mediaStore,
                                        width: 58,
                                        height: 43,
                                        cornerRadius: 10,
                                        showPlayBadge: false
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(option.name)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(EmberTheme.primaryInk(scheme))
                                            .lineLimit(1)
                                        Text("\(option.subRegion.isEmpty ? option.muscle.title : option.subRegion) · \(option.equipmentSummary) · 休 \(WeightFormatter.restLabel(option.defaultRestSeconds))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 6)
                                    Button {
                                        onApply(option, effectiveScope)
                                    } label: {
                                        Text("替换")
                                            .font(.caption.weight(.black))
                                            .foregroundStyle(EmberTheme.emberEspresso)
                                            .padding(.horizontal, 14)
                                            .frame(height: 32)
                                            .background(EmberTheme.ember, in: Capsule())
                                            .frame(minHeight: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("替换为\(option.name)")
                                    .accessibilityIdentifier("swap-option-\(option.id)")
                                }
                                .padding(.vertical, 7)

                                Rectangle()
                                    .fill(EmberTheme.hairline(scheme))
                                    .frame(height: 0.75)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background { AtmosphericBackdrop() }
            .navigationTitle("替换动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .accessibilityIdentifier("swap-sheet-close")
                }
            }
        }
    }

    private func scopeCard(target: ExerciseSwapScope, title: String, detail: String, id: String) -> some View {
        let active = scope == target
        return Button {
            withAnimation(.snappy(duration: 0.16)) { scope = target }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.black))
                    .foregroundStyle(EmberTheme.primaryInk(scheme))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
            .background(
                active ? EmberTheme.ember.opacity(scheme == .dark ? 0.15 : 0.11) : EmberTheme.subtleGlass(scheme),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(active ? EmberTheme.ember : EmberTheme.hairline(scheme), lineWidth: active ? 1.2 : 0.8)
                    .allowsHitTesting(false)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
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
