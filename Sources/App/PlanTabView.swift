import SwiftUI

private enum LibraryDownloadFilter: String, CaseIterable, Identifiable {
    case all = "全部状态"
    case offline = "已离线"
    case notDownloaded = "未下载"
    var id: Self { self }
}

struct PlanTabView: View {
    @Bindable var store: AppStore
    @State private var showingLibrary = false
    @State private var searchText = ""
    @State private var selectedMuscleFilter: MuscleGroup? = nil
    @State private var selectedSubRegion: String? = nil
    @State private var selectedEquipmentFilter: String? = nil
    @State private var favoritesOnly = false
    @State private var downloadFilter: LibraryDownloadFilter = .all
    @State private var expandedDay: Day? = nil
    @State private var selectedExerciseDetail: ExerciseDefinition? = nil
    @State private var pendingSwap: ExerciseSwapContext? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Picker("计划内容", selection: $showingLibrary) {
                Text("动作排期").tag(false)
                Text("动作库").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)

            ScrollView {
                if showingLibrary {
                    exerciseLibrarySection
                } else {
                    upcomingScheduleSection(plans: store.scheduleEngine.upcomingSchedule(from: store.today, days: 12))
                }
            }
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .contentMargins(.bottom, 36, for: .scrollContent)
            .id(showingLibrary)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle("训练计划")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $selectedExerciseDetail) { exercise in
            ExerciseDetailSheet(exercise: exercise, store: store)
        }
        .sheet(item: $pendingSwap) { ctx in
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
                    pendingSwap = nil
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
                    pendingSwap = nil
                } : nil
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func upcomingScheduleSection(plans: [DayPlan]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("未来 12 天")
                    .font(.title3.weight(.heavy))
                    .accessibilityIdentifier("plan-schedule-heading")
                Spacer()
                Text(store.database.preferences.scheduleMode == .rollingThreeOnOneOff ? "三练一休 · 点击展开" : "固定周排期 · 点击展开")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(plans) { item in
                let isToday = item.day == store.today
                let activeToday = (isToday && store.database.activeWorkout?.day == item.day) ? store.database.activeWorkout : nil
                let isRest = item.isRestDay && item.completedWorkout == nil && activeToday == nil
                let isExpanded = expandedDay == item.day && !isRest
                let displayTemplate: WorkoutTemplate? = {
                    if activeToday != nil || item.completedWorkout != nil { return nil }
                    if isToday { return store.effectiveLaunchpadTemplate(for: item) }
                    return item.template
                }()
                let leadColor = (activeToday?.exercises.first?.muscle ?? displayTemplate?.focusMuscles.first).map {
                    EmberTheme.muscleColor($0, scheme: scheme)
                } ?? Color.secondary.opacity(0.28)
                let restCaption = item.displayTitle == "临时休息"
                    ? "临时休息 · 补剂同休"
                    : (store.database.preferences.scheduleMode == .rollingThreeOnOneOff ? "三练一休 · 补剂同休" : "固定休息 · 补剂同休")

                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        guard !isRest else { return }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            expandedDay = isExpanded ? nil : item.day
                        }
                    } label: {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(isToday ? EmberTheme.ember : (isRest ? EmberTheme.hairline(scheme) : leadColor.opacity(0.85)))
                                .frame(width: 3, height: 30)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.day.weekdayTitle)
                                    .font(.subheadline.weight(.heavy))
                                    .foregroundStyle(isToday ? EmberTheme.accentInk(scheme) : (isRest ? Color.secondary : EmberTheme.primaryInk(scheme)))
                                Text(item.day.short)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 46, alignment: .leading)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(activeToday?.displayTitle ?? item.displayTitle)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(isRest ? Color.secondary : EmberTheme.primaryInk(scheme))
                                    if isToday {
                                        EmberBadge(text: activeToday != nil ? "进行中" : "今天", foreground: EmberTheme.emberEspresso, background: EmberTheme.ember)
                                    }
                                }
                                if let activeToday {
                                    Text("\(activeToday.exercises.count) 个动作 · 已练 \(activeToday.completedSetsCount)/\(activeToday.totalTargetSets) 组")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                } else if let workout = item.completedWorkout {
                                    Text("\(item.state.title) · 已练 \(workout.totalCompletedSets) 组")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                } else if let tmpl = displayTemplate {
                                    Text("\(tmpl.exercises.count) 个动作 · \(tmpl.totalSets) 组")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                } else if isRest {
                                    Text(restCaption)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 4)
                            if !isRest {
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(isExpanded ? EmberTheme.accentInk(scheme) : Color.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isRest)
                    .accessibilityIdentifier("plan-day-\(item.day.id)")

                    if isExpanded {
                        Rectangle()
                            .fill(EmberTheme.hairline(scheme))
                            .frame(height: 0.75)

                        VStack(spacing: 0) {
                            if let activeToday {
                                ForEach(Array(activeToday.exercises.enumerated()), id: \.element.id) { idx, exercise in
                                    HStack(spacing: 8) {
                                        Text(exercise.exerciseName)
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(EmberTheme.primaryInk(scheme))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(exercise.muscle == .warmup
                                             ? "热身 \(exercise.completedAnySetsCount)/\(exercise.sets.count) 组"
                                             : "已练 \(exercise.completedWorkingSets.count)/\(exercise.sets.filter { !$0.isWarmup }.count) 组")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 11)
                                    if idx < activeToday.exercises.count - 1 {
                                        Rectangle()
                                            .fill(EmberTheme.hairline(scheme).opacity(0.7))
                                            .frame(height: 0.75)
                                    }
                                }
                            } else if let workout = item.completedWorkout {
                                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { idx, exercise in
                                    HStack {
                                        Text(exercise.exerciseName)
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(EmberTheme.primaryInk(scheme))
                                        Spacer()
                                        Text(exercise.muscle == .warmup ? "热身 \(exercise.completedAnySetsCount) 组" : "已练 \(exercise.completedWorkingSets.count) 组")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 11)
                                    if idx < workout.exercises.count - 1 {
                                        Rectangle()
                                            .fill(EmberTheme.hairline(scheme).opacity(0.7))
                                            .frame(height: 0.75)
                                    }
                                }
                            } else if let tmpl = displayTemplate {
                                ForEach(Array(tmpl.exercises.enumerated()), id: \.element.canonicalExerciseID) { idx, planned in
                                    if let def = store.exercise(planned.exerciseID) {
                                        let isSwapped = planned.isOverridden
                                        let siblings = Set(tmpl.exercises.enumerated().compactMap { i, p in i == idx ? nil : p.exerciseID })
                                        let permSiblings = ScientificProgram.permanentSiblingExerciseIDs(
                                            trackSlotKey: tmpl.trackSlotKey,
                                            excludingCanonicalID: planned.canonicalExerciseID,
                                            overrides: store.database.exerciseOverrides,
                                            catalog: store.exerciseCatalog
                                        )

                                        HStack(spacing: 2) {
                                            Button {
                                                selectedExerciseDetail = def
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Text(def.name)
                                                        .font(.footnote.weight(.semibold))
                                                        .foregroundStyle(EmberTheme.primaryInk(scheme))
                                                        .lineLimit(1)
                                                    if isSwapped {
                                                        Text("已换")
                                                            .font(.system(size: 9.5, weight: .bold))
                                                            .foregroundStyle(EmberTheme.accentInk(scheme))
                                                            .padding(.horizontal, 5)
                                                            .padding(.vertical, 2)
                                                            .background(EmberTheme.ember.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                    }
                                                    Spacer(minLength: 4)
                                                    Text("\(planned.sets) 组 × \(planned.reps) \(def.targetUnitLabel)")
                                                        .font(.caption.monospacedDigit())
                                                        .foregroundStyle(.secondary)
                                                }
                                                .frame(minHeight: 44)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityHint("查看动作详解与示范视频")

                                            if !store.alternatives(for: def.id).isEmpty {
                                                Button {
                                                    let allowToday = isToday && store.database.activeWorkout == nil
                                                    pendingSwap = ExerciseSwapContext(
                                                        dayTitle: tmpl.title,
                                                        trackSlotKey: tmpl.trackSlotKey,
                                                        currentExerciseID: def.id,
                                                        canonicalExerciseID: planned.canonicalExerciseID,
                                                        muscle: def.muscle,
                                                        completedSetsCount: 0,
                                                        excludedExerciseIDs: siblings,
                                                        permanentExcludedExerciseIDs: permSiblings,
                                                        allowTodayOnly: allowToday,
                                                        allowPermanent: true,
                                                        defaultScope: .permanent
                                                    )
                                                } label: {
                                                    Image(systemName: "arrow.left.arrow.right")
                                                        .font(.system(size: 10.5, weight: .bold))
                                                        .foregroundStyle(.secondary)
                                                        .frame(width: 28, height: 28)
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
                                                .accessibilityIdentifier("plan-swap-\(def.id)")
                                            }

                                            Button {
                                                selectedExerciseDetail = def
                                            } label: {
                                                Image(systemName: "play.fill")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(EmberTheme.ember)
                                                    .frame(width: 28, height: 28)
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
                                            .accessibilityLabel("查看\(def.name)详解与示范")
                                        }

                                        if idx < tmpl.exercises.count - 1 {
                                            Rectangle()
                                                .fill(EmberTheme.hairline(scheme).opacity(0.7))
                                                .frame(height: 0.75)
                                        }
                                    }
                                }
                            } else {
                                Text("当天没有安排训练。")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 12)
                            }
                        }
                        .padding(.leading, 29)
                        .padding(.trailing, 8)
                        .padding(.bottom, 6)
                    }
                }
                .background(
                    (isRest ? EmberTheme.card(scheme).opacity(scheme == .dark ? 0.52 : 0.72) : EmberTheme.card(scheme)),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            isToday ? AnyShapeStyle(EmberTheme.ember.opacity(0.50)) : AnyShapeStyle(EmberTheme.hairline(scheme)),
                            lineWidth: isToday ? 1.1 : 0.8
                        )
                        .allowsHitTesting(false)
                )
            }
        }
    }

    private var availableSubRegions: [String] {
        guard let muscle = selectedMuscleFilter else { return [] }
        return store.exerciseCatalog.subRegions(for: muscle)
    }

    private var filteredExercises: [ExerciseDefinition] {
        let base = store.exerciseCatalog.exercises(
            in: selectedMuscleFilter,
            subRegion: selectedSubRegion,
            equipment: selectedEquipmentFilter,
            query: searchText
        )
        return base.filter { def in
            if favoritesOnly && !store.isFavoriteExercise(def.id) { return false }
            switch downloadFilter {
            case .all: return true
            case .offline:
                return store.mediaStore.videoState(for: def.id).isPlayableLocally
            case .notDownloaded:
                return !store.mediaStore.videoState(for: def.id).isPlayableLocally
            }
        }
    }

    private var exerciseLibrarySection: some View {
        let filtered = filteredExercises
        let total = store.exerciseCatalog.activeExercises.count
        let subRegions = availableSubRegions
        let bestWeights = store.bestWeightByExerciseID
        let completedIDs = store.completedExerciseIDs
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("动作库")
                    .font(.title3.weight(.heavy))
                    .accessibilityIdentifier("library-heading")
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(red: 52/255, green: 211/255, blue: 153/255))
                        .frame(width: 6, height: 6)
                    Text("\(store.mediaStore.offlineVideoCount)/\(store.mediaStore.availableVideoCount) 离线 · \(filtered.count)/\(total)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            // Alias-powered Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("搜索动作、俗称（如 蝴蝶机/V把/面拉）或器械", text: $searchText)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .accessibilityIdentifier("library-search-field")
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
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
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75)
                    .allowsHitTesting(false)
            )

            // 7-Category Muscle filter chips (including 分部位热身)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "全部", muscle: nil, count: total)
                    ForEach(MuscleGroup.allCases) { m in
                        let cnt = store.exerciseCatalog.exercises(in: m).count
                        filterChip(title: m.title, muscle: m, count: cnt)
                    }
                }
            }
            .accessibilityIdentifier("library-muscle-scroll")

            // Dynamic Sub-Region / Warmup Body-Part chip row
            if !subRegions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        subRegionChip(title: selectedMuscleFilter == .warmup ? "全部热身" : "全部区域", value: nil)
                        ForEach(subRegions, id: \.self) { region in
                            subRegionChip(title: region, value: region)
                        }
                    }
                }
                .transition(.opacity)
            }

            // Secondary filter row: equipment + favorites + download state + quick offline download
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { favoritesOnly.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: favoritesOnly ? "heart.fill" : "heart")
                                .font(.caption2.weight(.bold))
                            Text("收藏")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(favoritesOnly ? Color.white : Color.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(favoritesOnly ? AnyShapeStyle(EmberTheme.ember) : AnyShapeStyle(EmberTheme.card(scheme)), in: Capsule())
                        .overlay(Capsule().strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75).allowsHitTesting(false))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("library-favorites-filter")

                    Menu {
                        Button("全部器械") { selectedEquipmentFilter = nil }
                        ForEach(store.exerciseCatalog.allEquipments, id: \.self) { eq in
                            Button(eq) { selectedEquipmentFilter = eq }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedEquipmentFilter ?? "全部器械")
                            Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selectedEquipmentFilter == nil ? Color.primary : EmberTheme.accentInk(scheme))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(EmberTheme.card(scheme), in: Capsule())
                        .overlay(Capsule().strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75).allowsHitTesting(false))
                    }

                    Menu {
                        ForEach(LibraryDownloadFilter.allCases) { f in
                            Button(f.rawValue) { downloadFilter = f }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(downloadFilter.rawValue)
                            Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(downloadFilter == .all ? Color.primary : EmberTheme.accentInk(scheme))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(EmberTheme.card(scheme), in: Capsule())
                        .overlay(Capsule().strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75).allowsHitTesting(false))
                    }

                    if store.mediaStore.isBatchDownloading {
                        Button {
                            store.mediaStore.cancelBatchDownload()
                        } label: {
                            Text("下载中 \(store.mediaStore.batchDoneCount)/\(store.mediaStore.batchTotalCount)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(EmberTheme.accentInk(scheme))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(EmberTheme.ember.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    } else if store.mediaStore.offlineVideoCount < store.mediaStore.availableVideoCount {
                        Button {
                            store.mediaStore.downloadAllOfflineVideos()
                        } label: {
                            Label("全库离线", systemImage: "arrow.down.circle")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(EmberTheme.accentInk(scheme))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(EmberTheme.ember.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("library-download-all")
                    }
                }
            }

            if filtered.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: favoritesOnly ? "heart.slash" : "magnifyingglass")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text(favoritesOnly ? "还没有收藏任何动作" : "没有符合筛选条件的动作")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if selectedMuscleFilter != nil || selectedSubRegion != nil || selectedEquipmentFilter != nil || favoritesOnly || !searchText.isEmpty {
                        Button("重置筛选") {
                            withAnimation {
                                searchText = ""
                                selectedMuscleFilter = nil
                                selectedSubRegion = nil
                                selectedEquipmentFilter = nil
                                favoritesOnly = false
                                downloadFilter = .all
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(EmberTheme.accentInk(scheme))
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(filtered) { def in
                        let vState = store.mediaStore.videoState(for: def.id)
                        let isFav = store.isFavoriteExercise(def.id)
                        let regionTitle = def.subRegion.isEmpty ? def.muscle.title : def.subRegion
                        let regionSummary = def.equipment.first.map { "\(regionTitle) · \($0)" } ?? regionTitle
                        let bestWeight = bestWeights[def.id] ?? 0
                        let hasDone = completedIDs.contains(def.id)

                        Button {
                            selectedExerciseDetail = def
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                GeometryReader { bounds in
                                    ZStack {
                                        OfflinePosterView(
                                            exerciseID: def.id,
                                            mediaStore: store.mediaStore,
                                            width: bounds.size.width,
                                            height: 108,
                                            cornerRadius: 0,
                                            showPlayBadge: false,
                                            fallbackTitle: def.name
                                        )
                                        VStack {
                                            HStack {
                                                if isFav {
                                                    Image(systemName: "heart.fill")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundStyle(EmberTheme.ember)
                                                        .padding(5)
                                                        .background(Color.black.opacity(0.60), in: Circle())
                                                }
                                                Spacer()
                                                videoStateDot(vState)
                                            }
                                            Spacer()
                                        }
                                        .padding(8)
                                        .allowsHitTesting(false)
                                    }
                                }
                                .frame(height: 108)
                                .clipped()

                                HStack(spacing: 6) {
                                    Text(regionSummary)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    if bestWeight > 0 {
                                        Text("PR \(WeightFormatter.kgString(fromHalfKg: bestWeight))")
                                            .font(.system(size: 11, weight: .heavy).monospacedDigit())
                                            .foregroundStyle(EmberTheme.accentInk(scheme))
                                            .lineLimit(1)
                                    } else if hasDone {
                                        Text(def.isBodyweight ? "徒手已练" : "已练")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(EmberTheme.accentInk(scheme))
                                            .lineLimit(1)
                                    } else {
                                        Text("未记录")
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(Color.secondary.opacity(0.62))
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 9)
                            }
                            .background(EmberTheme.card(scheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.8)
                                    .allowsHitTesting(false)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(def.name)
                        .contextMenu {
                            Button {
                                store.openVideo(exerciseID: def.id)
                            } label: {
                                Label("直接播放示范", systemImage: "play.circle")
                            }
                            Button {
                                store.toggleFavoriteExercise(def.id)
                            } label: {
                                Label(isFav ? "取消收藏" : "收藏动作", systemImage: isFav ? "heart.slash" : "heart")
                            }
                            if store.database.activeWorkout != nil {
                                Button {
                                    store.addExerciseToActiveWorkout(
                                        def,
                                        sets: def.isWarmup ? 2 : 3,
                                        reps: def.isWarmup ? 15 : 10
                                    )
                                } label: {
                                    Label("加入当前训练", systemImage: "plus.circle")
                                }
                            }
                            if vState.isPlayableLocally {
                                Button(role: .destructive) {
                                    store.mediaStore.removeOfflineVideo(for: def.id)
                                } label: {
                                    Label("移除离线视频", systemImage: "trash")
                                }
                            } else if vState != .noVideo {
                                Button {
                                    Task { _ = await store.mediaStore.downloadVideo(for: def.id, pinOffline: true) }
                                } label: {
                                    Label("下载并离线保存", systemImage: "arrow.down.circle")
                                }
                            }
                        }
                        .accessibilityIdentifier("library-video-\(def.id)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func videoStateDot(_ state: VideoItemState) -> some View {
        switch state {
        case .offline:
            Circle()
                .fill(Color(red: 52/255, green: 211/255, blue: 153/255))
                .frame(width: 8, height: 8)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.65), lineWidth: 2))
        case .cached:
            Circle()
                .fill(Color.cyan)
                .frame(width: 8, height: 8)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.65), lineWidth: 2))
        case .downloading(let progress):
            EmberProgressRing(progress: progress, size: 18, lineWidth: 2.2)
                .padding(2)
                .background(Color.black.opacity(0.65), in: Circle())
        case .noVideo:
            EmptyView()
        case .notDownloaded, .failed:
            Circle()
                .strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5)
                .frame(width: 8.5, height: 8.5)
                .background(Color.black.opacity(0.45), in: Circle())
        }
    }

    private func filterChip(title: String, muscle: MuscleGroup?, count: Int) -> some View {
        let active = selectedMuscleFilter == muscle
        let tint = muscle.map { EmberTheme.muscleColor($0, scheme: scheme) } ?? EmberTheme.ember
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                selectedMuscleFilter = muscle
                selectedSubRegion = nil
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .opacity(active ? 0.85 : 0.55)
            }
            .font(.caption.weight(.bold))
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(active ? AnyShapeStyle(tint) : AnyShapeStyle(EmberTheme.card(scheme)), in: Capsule())
            .overlay(Capsule().strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75).allowsHitTesting(false))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library-muscle-\(muscle?.id ?? "all")")
    }

    private func subRegionChip(title: String, value: String?) -> some View {
        let active = selectedSubRegion == value
        let accent = selectedMuscleFilter.map { EmberTheme.muscleColor($0, scheme: scheme) } ?? EmberTheme.accentInk(scheme)
        return Button(title) {
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedSubRegion = value
            }
        }
        .font(.caption2.weight(.bold))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .foregroundStyle(active ? accent : Color.secondary)
        .background(active ? accent.opacity(0.16) : EmberTheme.elevated(scheme).opacity(0.75), in: Capsule())
        .overlay(
            Capsule().strokeBorder(active ? accent.opacity(0.45) : Color.clear, lineWidth: 0.8)
                .allowsHitTesting(false)
        )
        .buttonStyle(.plain)
    }
}
