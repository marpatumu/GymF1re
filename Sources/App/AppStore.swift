import AVFoundation
import Observation
import SwiftUI
import UIKit
import UserNotifications

enum AppTab: String, CaseIterable, Identifiable {
    case train, plan, fuel, insights
    var id: Self { self }
}

struct WorkoutCelebration: Identifiable, Equatable {
    let id = UUID()
    let workout: CompletedWorkout
    let newPRs: [PRBreakthrough]
    let animateCompletion: Bool
}

struct VideoRequest: Identifiable {
    let id = UUID()
    let exercise: ExerciseDefinition
}

@MainActor
@Observable
final class RestTimerController {
    nonisolated static let notificationID = "gymf1re.rest-timer"

    private(set) var isRunning = false
    private(set) var remainingSeconds = 0
    private(set) var totalSeconds = 90
    private(set) var exerciseName: String?
    private(set) var completedTick = 0
    private(set) var sessionID: String = ""
    private(set) var sourceExerciseLogID: UUID?
    private(set) var isExerciseTransition = false
    private(set) var isWarmupSetRest = false
    let liveActivity = RestLiveActivityManager()

    @ObservationIgnored private var startDate: Date?
    @ObservationIgnored private var endDate: Date?
    @ObservationIgnored private var workoutTitle: String = AppBrand.name
    @ObservationIgnored private var setProgress: String = "组间休息"
    @ObservationIgnored private var terminatedSessionIDs: Set<String> = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var notificationTask: Task<Void, Never>?
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    var remainingFraction: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(1, max(0, Double(remainingSeconds) / Double(totalSeconds)))
    }

    var formattedRemaining: String {
        String(format: "%d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }

    func start(
        seconds: Int,
        exerciseName: String?,
        workoutTitle: String = AppBrand.name,
        setProgress: String = "组间休息",
        sourceExerciseLogID: UUID? = nil,
        isExerciseTransition: Bool = false,
        isWarmupSetRest: Bool = false
    ) {
        let clamped = max(15, seconds)
        let now = Date()
        let end = now.addingTimeInterval(TimeInterval(clamped))
        let newSessionID = UUID().uuidString
        totalSeconds = clamped
        remainingSeconds = clamped
        self.sessionID = newSessionID
        self.exerciseName = exerciseName
        self.workoutTitle = workoutTitle
        self.setProgress = setProgress
        self.sourceExerciseLogID = sourceExerciseLogID
        self.isExerciseTransition = isExerciseTransition
        self.isWarmupSetRest = isWarmupSetRest
        self.startDate = now
        self.endDate = end
        isRunning = true
        scheduleNotification(at: end, exerciseName: exerciseName)
        liveActivity.startOrUpdate(
            sessionID: newSessionID,
            sourceExerciseLogID: sourceExerciseLogID?.uuidString ?? "",
            isExerciseTransition: isExerciseTransition,
            workoutTitle: workoutTitle,
            exerciseName: exerciseName ?? "组间休息",
            setProgress: setProgress,
            startDate: now,
            endDate: end,
            totalSeconds: clamped
        )
        startTicker()
    }

    func updateDisplay(exerciseName: String, setProgress: String, isExerciseTransition: Bool? = nil) {
        guard isRunning, let startDate, let endDate, endDate > Date() else { return }
        let nextTransition = isExerciseTransition ?? self.isExerciseTransition
        guard self.exerciseName != exerciseName || self.setProgress != setProgress || self.isExerciseTransition != nextTransition else { return }
        self.exerciseName = exerciseName
        self.setProgress = setProgress
        self.isExerciseTransition = nextTransition
        scheduleNotification(at: endDate, exerciseName: exerciseName)
        liveActivity.startOrUpdate(
            sessionID: sessionID,
            sourceExerciseLogID: sourceExerciseLogID?.uuidString ?? "",
            isExerciseTransition: nextTransition,
            workoutTitle: workoutTitle,
            exerciseName: exerciseName,
            setProgress: setProgress,
            startDate: startDate,
            endDate: endDate,
            totalSeconds: totalSeconds
        )
    }

    func adjust(by delta: Int) {
        _ = adjust(by: delta, matchingSessionID: nil)
    }

    @discardableResult
    func adjust(by delta: Int, matchingSessionID: String?) -> Bool {
        if let target = matchingSessionID, !target.isEmpty, terminatedSessionIDs.contains(target) {
            return true
        }
        if !isRunning {
            restoreFromLiveActivityIfNeeded()
        }
        guard isRunning, let endDate else { return false }
        if let target = matchingSessionID, !target.isEmpty, target != sessionID {
            // Stale button tap from an older rest round -> absorb without touching current round
            return true
        }
        let now = Date()
        guard endDate > now else {
            finish()
            return true
        }
        let left = max(5, Int(ceil(endDate.timeIntervalSince(now))) + delta)
        let newEnd = now.addingTimeInterval(TimeInterval(left))
        let effectiveStart = min(startDate ?? now, now)
        totalSeconds = Int(ceil(newEnd.timeIntervalSince(effectiveStart)))
        remainingSeconds = left
        self.startDate = effectiveStart
        self.endDate = newEnd
        scheduleNotification(at: newEnd, exerciseName: exerciseName)
        liveActivity.startOrUpdate(
            sessionID: sessionID,
            sourceExerciseLogID: sourceExerciseLogID?.uuidString ?? "",
            isExerciseTransition: isExerciseTransition,
            workoutTitle: workoutTitle,
            exerciseName: exerciseName ?? "组间休息",
            setProgress: setProgress,
            startDate: effectiveStart,
            endDate: newEnd,
            totalSeconds: totalSeconds
        )
        return true
    }

    func stop() {
        _ = stop(matchingSessionID: nil)
    }

    @discardableResult
    func stop(matchingSessionID: String?) -> Bool {
        if let target = matchingSessionID, !target.isEmpty, terminatedSessionIDs.contains(target) {
            return true
        }
        if !isRunning {
            restoreFromLiveActivityIfNeeded()
        }
        if let target = matchingSessionID, !target.isEmpty, isRunning, target != sessionID {
            // Stale stop tap from a previous rest round -> ignore safely
            return true
        }
        guard isRunning || matchingSessionID == nil else { return false }
        if !sessionID.isEmpty {
            terminatedSessionIDs.insert(sessionID)
        }
        if let target = matchingSessionID, !target.isEmpty {
            terminatedSessionIDs.insert(target)
        }
        notificationTask?.cancel()
        task?.cancel()
        task = nil
        startDate = nil
        endDate = nil
        isRunning = false
        remainingSeconds = 0
        exerciseName = nil
        sessionID = ""
        sourceExerciseLogID = nil
        isExerciseTransition = false
        isWarmupSetRest = false
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        liveActivity.stopImmediately()
        return true
    }

    func restoreFromLiveActivityIfNeeded() {
        // When already running in-process, controller state is authoritative (prevents stale async Activity snapshots from overwriting).
        guard !isRunning else { return }
        guard let ongoing = liveActivity.activeOngoingActivityState() else { return }
        let state = ongoing.state
        guard state.sessionID.isEmpty || !terminatedSessionIDs.contains(state.sessionID) else { return }
        let now = Date()
        let left = Int(ceil(state.endDate.timeIntervalSince(now)))
        guard left > 0 else { return }
        sessionID = state.sessionID
        sourceExerciseLogID = UUID(uuidString: state.sourceExerciseLogID)
        isExerciseTransition = state.isExerciseTransition
        isWarmupSetRest = state.setProgress.hasPrefix("热身组")
        workoutTitle = ongoing.workoutTitle
        exerciseName = state.exerciseName
        setProgress = state.setProgress
        startDate = state.startDate
        endDate = state.endDate
        totalSeconds = max(left, state.totalSeconds)
        remainingSeconds = left
        isRunning = true
        startTicker()
    }

    func syncOnForeground() {
        restoreFromLiveActivityIfNeeded()
        guard isRunning, let endDate else { return }
        let left = Int(ceil(endDate.timeIntervalSinceNow))
        if left <= 0 {
            finish()
        } else {
            remainingSeconds = left
        }
    }

    private func startTicker() {
        task?.cancel()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return
        }
        #endif
        task = Task { [weak self] in
            while let self, !Task.isCancelled, let endDate = self.endDate {
                let left = Int(ceil(endDate.timeIntervalSinceNow))
                if left <= 0 {
                    self.finish()
                    return
                }
                if self.remainingSeconds != left {
                    self.remainingSeconds = left
                }
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
        }
    }

    private func finish() {
        guard isRunning, let deadline = endDate else { return }
        let isRecent = deadline.timeIntervalSinceNow >= -2
        let finishedSessionID = sessionID
        let finishedSourceLogID = sourceExerciseLogID?.uuidString ?? ""
        let finishedTransition = isExerciseTransition
        let finishedName = exerciseName ?? "组间休息"
        let finishedProgress = setProgress
        let finishedTotal = totalSeconds
        if !finishedSessionID.isEmpty {
            terminatedSessionIDs.insert(finishedSessionID)
        }
        task?.cancel()
        task = nil
        startDate = nil
        endDate = nil
        isRunning = false
        remainingSeconds = 0
        exerciseName = nil
        sessionID = ""
        sourceExerciseLogID = nil
        isExerciseTransition = false
        isWarmupSetRest = false
        notificationTask?.cancel()
        if UIApplication.shared.applicationState == .active {
            center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
            if isRecent {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)
                completedTick += 1
            }
        }
        guard isRecent else {
            liveActivity.stopImmediately()
            return
        }
        liveActivity.finish(
            sessionID: finishedSessionID,
            sourceExerciseLogID: finishedSourceLogID,
            isExerciseTransition: finishedTransition,
            exerciseName: finishedName,
            setProgress: finishedProgress,
            totalSeconds: finishedTotal
        )
    }

    private func scheduleNotification(at deadline: Date, exerciseName: String?) {
        guard !AppStore.isUITesting else { return }
        notificationTask?.cancel()
        let center = self.center
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
        notificationTask = Task { [weak self] in
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled else { return }
            if status == .notDetermined {
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            } else if status == .denied {
                return
            }
            let delay = deadline.timeIntervalSinceNow
            guard !Task.isCancelled, self?.endDate == deadline, delay > 0 else { return }
            let content = UNMutableNotificationContent()
            content.title = "休息结束，继续训练"
            content.body = exerciseName ?? "准备好就开始下一组"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

@MainActor
@Observable
final class AppStore {
    static var isUITesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--ui-testing")
        #else
        false
        #endif
    }

    var selectedTab: AppTab = .train
    var today: Day = Day()
    var database: GymF1reDatabase
    var restTimer = RestTimerController()
    var videoRequest: VideoRequest? = nil
    var celebrationRequest: WorkoutCelebration? = nil
    var toastMessage: String?
    var selectedSessionMode: WorkoutSessionMode = .standard
    var todayOneTimeSwaps: [String: String] = [:]

    let mediaStore = MediaStore()
    var databaseRecoveryWarning: String? = nil
    private let databaseURL: URL
    @ObservationIgnored private var reminderTask: Task<Void, Never>?

    var exerciseCatalog: ExerciseCatalog { mediaStore.exerciseCatalog }
    var scheduleEngine: ScheduleEngine { ScheduleEngine(database: database, today: today, catalog: exerciseCatalog) }
    var todayPlan: DayPlan { scheduleEngine.dayPlan(on: today) }
    var analytics: AnalyticsSnapshot { AnalyticsEngine.snapshot(database: database, today: today) }

    var permanentSwapCount: Int {
        database.exerciseOverrides?.count ?? 0
    }

    var bestWeightByExerciseID: [String: Int] {
        var result: [String: Int] = [:]
        for workout in database.workouts {
            for ex in workout.exercises where !ex.completedWorkingSets.isEmpty {
                let w = ex.maxWeightHalfKg
                if w > (result[ex.exerciseID] ?? 0) {
                    result[ex.exerciseID] = w
                }
            }
        }
        return result
    }

    var completedExerciseIDs: Set<String> {
        var ids = Set<String>()
        for workout in database.workouts {
            for ex in workout.exercises where !ex.completedWorkingSets.isEmpty {
                ids.insert(ex.exerciseID)
            }
        }
        return ids
    }

    func launchpadTemplate(for plan: DayPlan) -> WorkoutTemplate? {
        guard let tmpl = plan.template else { return nil }
        guard plan.day == today, !todayOneTimeSwaps.isEmpty else { return tmpl }
        let base = ScientificProgram.mesocycleTemplates.first(where: { $0.id == tmpl.id }) ?? tmpl
        var combined = database.exerciseOverrides ?? [:]
        for (key, value) in todayOneTimeSwaps {
            combined[key] = value
        }
        return base.applyingOverrides(combined, catalog: exerciseCatalog)
    }

    func effectiveLaunchpadTemplate(for plan: DayPlan) -> WorkoutTemplate? {
        launchpadTemplate(for: plan)?.applying(mode: selectedSessionMode, catalog: exerciseCatalog)
    }

    @discardableResult
    func setPermanentExerciseSwap(trackSlotKey: String, canonicalExerciseID: String, replacementID: String?) -> Bool {
        let key = WorkoutTemplate.overrideKey(trackSlotKey: trackSlotKey, canonicalExerciseID: canonicalExerciseID)
        let effectiveReplacement = (replacementID == canonicalExerciseID) ? nil : replacementID

        guard ScientificProgram.validatePermanentOverride(
            trackSlotKey: trackSlotKey,
            canonicalExerciseID: canonicalExerciseID,
            replacementID: effectiveReplacement,
            existingOverrides: database.exerciseOverrides,
            catalog: exerciseCatalog
        ) else {
            showToast(effectiveReplacement == nil
                      ? "官方默认动作正被本排期其他位置使用，请先调整该位置后再还原"
                      : "该动作已在标准排期其他位置，无法永久替换（可仅今日替换）")
            return false
        }

        var updated = database
        var overrides = updated.exerciseOverrides ?? [:]

        if let replacementID = effectiveReplacement,
           let def = exerciseCatalog.exercise(replacementID) {
            overrides[key] = def.id
            updated.exerciseOverrides = overrides
            guard saveWorkoutChange(updated) else { return false }
            todayOneTimeSwaps.removeValue(forKey: key)
            prepareTodayVideosIfNeeded()
            showToast("已永久替换为「\(def.name)」")
            return true
        } else {
            overrides.removeValue(forKey: key)
            updated.exerciseOverrides = overrides.isEmpty ? nil : overrides
            guard saveWorkoutChange(updated) else { return false }
            todayOneTimeSwaps.removeValue(forKey: key)
            prepareTodayVideosIfNeeded()
            if let orig = exerciseCatalog.exercise(canonicalExerciseID) {
                showToast("已永久还原官方默认「\(orig.name)」")
            } else {
                showToast("已永久还原官方默认动作")
            }
            return true
        }
    }

    func setTodayOneTimeSwap(trackSlotKey: String, canonicalExerciseID: String, replacementID: String?) {
        let key = WorkoutTemplate.overrideKey(trackSlotKey: trackSlotKey, canonicalExerciseID: canonicalExerciseID)
        if let replacementID {
            guard let def = exerciseCatalog.exercise(replacementID), def.status == .active else { return }
            let permanentID = database.overriddenExerciseID(trackSlotKey: trackSlotKey, canonicalExerciseID: canonicalExerciseID) ?? canonicalExerciseID
            if def.id == permanentID {
                todayOneTimeSwaps.removeValue(forKey: key)
            } else {
                todayOneTimeSwaps[key] = def.id
            }
            prepareTodayVideosIfNeeded()
            showToast(def.id == canonicalExerciseID ? "已仅今日还原「\(def.name)」" : "已仅今日替换为「\(def.name)」")
        } else {
            todayOneTimeSwaps.removeValue(forKey: key)
            showToast("已恢复今日默认动作")
        }
    }

    @discardableResult
    func resetAllPermanentSwaps() -> Bool {
        var updated = database
        updated.exerciseOverrides = nil
        guard saveWorkoutChange(updated) else { return false }
        prepareTodayVideosIfNeeded()
        showToast("已恢复全部官方默认动作")
        return true
    }

    func exercise(_ id: String) -> ExerciseDefinition? {
        mediaStore.exercise(id)
    }

    func alternatives(for exerciseID: String) -> [ExerciseDefinition] {
        mediaStore.alternatives(for: exerciseID)
    }

    func isFavoriteExercise(_ exerciseID: String) -> Bool {
        database.preferences.favoriteExerciseIDs.contains(exerciseID)
    }

    func exerciseNote(for exerciseID: String) -> String {
        database.note(for: exerciseID)
    }

    @discardableResult
    func setExerciseNote(_ note: String, for exerciseID: String) -> Bool {
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = database
        var notes = updated.exerciseNotes ?? [:]
        if clean.isEmpty {
            notes.removeValue(forKey: exerciseID)
        } else {
            notes[exerciseID] = String(clean.prefix(GymF1reDatabase.maxExerciseNoteLength))
        }
        updated.exerciseNotes = notes.isEmpty ? nil : notes
        return saveWorkoutChange(updated)
    }

    func toggleFavoriteExercise(_ exerciseID: String) {
        var updated = database
        if isFavoriteExercise(exerciseID) {
            updated.preferences.favoriteExerciseIDs.removeAll { $0 == exerciseID }
        } else {
            updated.preferences.favoriteExerciseIDs.append(exerciseID)
        }
        _ = saveWorkoutChange(updated)
    }

    func warmupsForToday() -> [ExerciseDefinition] {
        let activeMuscles = database.activeWorkout?.exercises.map(\.muscle).filter { $0 != .warmup } ?? []
        let muscles = activeMuscles.isEmpty ? (todayPlan.template?.focusMuscles ?? []) : activeMuscles
        return Array(exerciseCatalog.warmups(for: muscles).prefix(6))
    }

    var preferredColorScheme: ColorScheme? {
        switch database.preferences.themeMode {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }

    init() {
        let url = Self.resolveDatabaseURL()
        self.databaseURL = url
        if !Self.isUITesting, FileManager.default.fileExists(atPath: url.path) {
            if let data = try? Data(contentsOf: url),
               let loaded = try? GymF1reDatabase.decode(data) {
                self.database = loaded
            } else {
                // Preserve corrupt file instead of silently overwriting user history
                let stamp = Int(Date().timeIntervalSince1970)
                let backup = url.deletingLastPathComponent().appendingPathComponent("database.corrupt-\(stamp).json")
                try? FileManager.default.copyItem(at: url, to: backup)
                self.database = GymF1reDatabase(started: Day())
                self.databaseRecoveryWarning = "检测到历史记录文件异常，已保留原文件副本，未覆盖旧数据。"
            }
        } else {
            self.database = GymF1reDatabase(started: Day())
        }
        #if DEBUG
        applyUITestSeedIfNeeded()
        #endif
        mediaStore.wifiOnlyAutoDownload = database.preferences.wifiOnlyAutoDownload
        if !Self.isUITesting {
            #if canImport(AppIntents) && canImport(ActivityKit) && os(iOS)
            RestTimerIntentBridge.onAdjust = { [weak self] delta, targetSessionID in
                guard let self else { return false }
                return self.restTimer.adjust(by: delta, matchingSessionID: targetSessionID)
            }
            RestTimerIntentBridge.onStop = { [weak self] targetSessionID in
                guard let self else { return false }
                return self.restTimer.stop(matchingSessionID: targetSessionID)
            }
            #endif
            restTimer.liveActivity.cleanupStaleOnLaunch()
            restTimer.restoreFromLiveActivityIfNeeded()
            prepareTodayVideosIfNeeded()
        }
    }

    func refreshDay() {
        guard !Self.isUITesting else { return }
        let now = Day()
        if now != today {
            today = now
            selectedSessionMode = .standard
            todayOneTimeSwaps.removeAll()
        }
        restTimer.syncOnForeground()
        prepareTodayVideosIfNeeded()
    }

    func prepareTodayVideosIfNeeded() {
        guard !Self.isUITesting, database.preferences.autoPrepareTodayVideos else { return }
        let ids = todayPlannedExerciseIDs()
        guard !ids.isEmpty else { return }
        mediaStore.prepareVideos(
            for: ids,
            pinOffline: true,
            respectWifiOnly: true,
            wifiOnlyPreference: database.preferences.wifiOnlyAutoDownload
        )
    }

    func prepareTodayVideosNow() {
        let ids = todayPlannedExerciseIDs()
        guard !ids.isEmpty else { return }
        mediaStore.prepareVideos(
            for: ids,
            pinOffline: true,
            respectWifiOnly: false,
            wifiOnlyPreference: false
        )
    }

    func todayPlannedExerciseIDs() -> [String] {
        if let active = database.activeWorkout {
            return active.exercises.map(\.exerciseID)
        }
        if let tmpl = launchpadTemplate(for: todayPlan) {
            return tmpl.exercises.map(\.exerciseID)
        }
        return []
    }

    // MARK: - Live Workout Actions

    func setTemporaryRest(_ rest: Bool, on day: Day) {
        refreshDay()
        guard day == today, database.activeWorkout == nil,
              (rest ? todayPlan.state == .ready : database.isTemporaryRest(day)) else { return }
        var updated = database
        var days = updated.temporaryRestDays ?? []
        if rest { days.insert(day) } else { days.remove(day) }
        updated.temporaryRestDays = days.isEmpty ? nil : days
        guard saveWorkoutChange(updated) else { return }
        scheduleDailyReminderIfNeeded()
    }

    func startWorkout(template: WorkoutTemplate, for day: Day? = nil) {
        let targetDay = day ?? today
        guard database.activeWorkout == nil, !database.isTemporaryRest(targetDay),
              !database.workouts.contains(where: { $0.day == targetDay }) else { return }
        let isDeload = template.phaseIndex == 3
        let logs: [ExerciseLog] = template.exercises.compactMap { planned in
            guard let def = mediaStore.exercise(planned.exerciseID) else { return nil }
            let prev = OverloadAdvisor.lastLog(for: planned.exerciseID, before: targetDay, in: database.workouts)
            let suggestion = OverloadAdvisor.suggest(for: planned, before: targetDay, in: database.workouts, catalog: exerciseCatalog, isDeload: isDeload)
            let defaultWeight = suggestion?.suggestedWeightHalfKg ?? prev?.maxWeightHalfKg ?? 0
            let sets: [SetEntry] = (1...max(1, planned.sets)).map { idx in
                let prevSetWeight = prev?.completedWorkingSet(forWorkingOrdinal: idx)?.weightHalfKg
                let w = (suggestion?.isUpgrade == true || isDeload) ? defaultWeight : (prevSetWeight ?? defaultWeight)
                return SetEntry(index: idx, weightHalfKg: def.isBodyweight || def.isWarmup ? 0 : w, reps: planned.reps, isWarmup: def.isWarmup, isCompleted: false)
            }
            return ExerciseLog(
                exerciseID: def.id,
                canonicalExerciseID: planned.canonicalExerciseID,
                exerciseName: def.name,
                muscle: def.muscle,
                targetSets: planned.sets,
                targetReps: planned.reps,
                restSeconds: planned.restSeconds,
                sets: sets
            )
        }

        var updated = database
        updated.activeWorkout = ActiveWorkout(
            day: targetDay,
            templateID: template.id,
            title: template.title,
            subtitle: template.subtitle,
            phaseIndex: template.phaseIndex,
            startedAt: Date(),
            exercises: logs
        )
        guard saveWorkoutChange(updated) else { return }
        selectedSessionMode = .standard
        todayOneTimeSwaps.removeAll()
    }

    func toggleSetCompletion(exerciseIndex: Int, setIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }

        let nowCompleted = !active.exercises[exerciseIndex].sets[setIndex].isCompleted
        let setIsWarmup = active.exercises[exerciseIndex].sets[setIndex].isWarmup
        let sourceLogID = active.exercises[exerciseIndex].id
        active.exercises[exerciseIndex].sets[setIndex].isCompleted = nowCompleted
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }

        if nowCompleted && database.preferences.autoStartRestTimer {
            if let plan = RestIntervalAdvisor.planAfterCompletingSet(
                in: active.exercises,
                exerciseIndex: exerciseIndex,
                completedSetIsWarmup: setIsWarmup
            ) {
                restTimer.start(
                    seconds: plan.seconds,
                    exerciseName: plan.exerciseName,
                    workoutTitle: active.displayTitle,
                    setProgress: plan.setProgress,
                    sourceExerciseLogID: sourceLogID,
                    isExerciseTransition: plan.isExerciseTransition,
                    isWarmupSetRest: setIsWarmup && active.exercises[exerciseIndex].muscle != .warmup
                )
            } else {
                restTimer.stop()
            }
        } else if !nowCompleted {
            syncRestTimerAfterExerciseMutation()
        }
    }

    func canRemoveSet(exerciseIndex: Int, setIndex: Int) -> Bool {
        guard let active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.count > 1,
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return false }
        let ex = active.exercises[exerciseIndex]
        if ex.muscle != .warmup && !ex.sets[setIndex].isWarmup {
            return ex.sets.filter { !$0.isWarmup }.count > 1
        }
        return true
    }

    func canRemoveExercise(at exerciseIndex: Int) -> Bool {
        guard let active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises.count > 1 else { return false }
        let target = active.exercises[exerciseIndex]
        if target.muscle != .warmup {
            return active.exercises.filter { $0.muscle != .warmup }.count > 1
        }
        return true
    }

    func toggleSetWarmup(exerciseIndex: Int, setIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].muscle != .warmup,
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }

        let currentlyWarmup = active.exercises[exerciseIndex].sets[setIndex].isWarmup
        if !currentlyWarmup {
            let remainingWorking = active.exercises[exerciseIndex].sets.filter { !$0.isWarmup }.count
            guard remainingWorking > 1 else {
                showToast("至少保留 1 组正式组")
                return
            }
        }
        active.exercises[exerciseIndex].sets[setIndex].isWarmup = !currentlyWarmup
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
    }

    func applyPreviousSet(exerciseIndex: Int, setIndex: Int, weightHalfKg: Int, reps: Int) {
        updateSet(
            exerciseIndex: exerciseIndex,
            setIndex: setIndex,
            weightHalfKg: weightHalfKg,
            reps: reps,
            cascadeRemaining: false
        )
    }

    func moveExercise(at exerciseIndex: Int, by delta: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex) else { return }
        let targetIndex = exerciseIndex + delta
        guard active.exercises.indices.contains(targetIndex) else { return }
        let moved = active.exercises.remove(at: exerciseIndex)
        active.exercises.insert(moved, at: targetIndex)
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
    }

    func removeExerciseFromActiveWorkout(at exerciseIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex) else { return }
        guard canRemoveExercise(at: exerciseIndex) else {
            showToast("至少保留 1 个正式训练动作")
            return
        }
        let removed = active.exercises.remove(at: exerciseIndex)
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
        showToast("已移除「\(removed.exerciseName)」")
    }

    private func syncRestTimerAfterExerciseMutation() {
        guard restTimer.isRunning, let active = database.activeWorkout else { return }

        let hasAnyUnfinished = active.exercises.contains { item in
            let itemWarmup = item.muscle == .warmup
            let itemDone = itemWarmup ? item.completedAnySetsCount : item.completedWorkingSets.count
            let itemTotal = max(1, itemWarmup ? item.sets.count : item.sets.filter { !$0.isWarmup }.count)
            return itemDone < itemTotal
        }
        guard hasAnyUnfinished else {
            restTimer.stop()
            return
        }

        if let srcLogID = restTimer.sourceExerciseLogID {
            if let srcIdx = active.exercises.firstIndex(where: { $0.id == srcLogID }) {
                if restTimer.isWarmupSetRest {
                    return
                }
                if let plan = RestIntervalAdvisor.planAfterCompletingSet(in: active.exercises, exerciseIndex: srcIdx) {
                    restTimer.updateDisplay(
                        exerciseName: plan.exerciseName,
                        setProgress: plan.setProgress,
                        isExerciseTransition: plan.isExerciseTransition
                    )
                } else {
                    restTimer.stop()
                }
            } else if restTimer.isExerciseTransition {
                if let nextEx = active.exercises.first(where: { item in
                    let itemWarmup = item.muscle == .warmup
                    let itemDone = itemWarmup ? item.completedAnySetsCount : item.completedWorkingSets.count
                    let itemTotal = max(1, itemWarmup ? item.sets.count : item.sets.filter { !$0.isWarmup }.count)
                    return itemDone < itemTotal
                }) {
                    restTimer.updateDisplay(
                        exerciseName: "换项 · \(nextEx.exerciseName)",
                        setProgress: "换项过渡 · 下一项",
                        isExerciseTransition: true
                    )
                } else {
                    restTimer.stop()
                }
            } else {
                restTimer.stop()
            }
        } else if restTimer.isExerciseTransition {
            if let nextEx = active.exercises.first(where: { item in
                let itemWarmup = item.muscle == .warmup
                let itemDone = itemWarmup ? item.completedAnySetsCount : item.completedWorkingSets.count
                let itemTotal = max(1, itemWarmup ? item.sets.count : item.sets.filter { !$0.isWarmup }.count)
                return itemDone < itemTotal
            }) {
                restTimer.updateDisplay(
                    exerciseName: "换项 · \(nextEx.exerciseName)",
                    setProgress: "换项过渡 · 下一项",
                    isExerciseTransition: true
                )
            } else {
                restTimer.stop()
            }
        }
    }

    func updateSet(exerciseIndex: Int, setIndex: Int, weightHalfKg: Int, reps: Int, cascadeRemaining: Bool) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }

        let clampedWeight = max(0, min(1000, weightHalfKg))
        let clampedReps = max(1, min(100, reps))
        let sourceIsWarmup = active.exercises[exerciseIndex].sets[setIndex].isWarmup
        active.exercises[exerciseIndex].sets[setIndex].weightHalfKg = clampedWeight
        active.exercises[exerciseIndex].sets[setIndex].reps = clampedReps
        if cascadeRemaining {
            for idx in (setIndex + 1)..<active.exercises[exerciseIndex].sets.count {
                let candidate = active.exercises[exerciseIndex].sets[idx]
                if !candidate.isCompleted && candidate.isWarmup == sourceIsWarmup {
                    active.exercises[exerciseIndex].sets[idx].weightHalfKg = clampedWeight
                }
            }
        }
        var updated = database
        updated.activeWorkout = active
        _ = saveWorkoutChange(updated)
    }

    func addSet(exerciseIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex) else { return }
        let last = active.exercises[exerciseIndex].sets.last
        let nextNum = active.exercises[exerciseIndex].sets.count + 1
        let newSet = SetEntry(
            index: nextNum,
            weightHalfKg: last?.weightHalfKg ?? 0,
            reps: last?.reps ?? active.exercises[exerciseIndex].targetReps,
            isWarmup: active.exercises[exerciseIndex].muscle == .warmup,
            isCompleted: false
        )
        active.exercises[exerciseIndex].sets.append(newSet)
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
    }

    func removeSet(exerciseIndex: Int, setIndex: Int) {
        guard canRemoveSet(exerciseIndex: exerciseIndex, setIndex: setIndex),
              var active = database.activeWorkout else {
            showToast("至少保留 1 组正式组")
            return
        }
        active.exercises[exerciseIndex].sets.remove(at: setIndex)
        for idx in active.exercises[exerciseIndex].sets.indices {
            active.exercises[exerciseIndex].sets[idx].index = idx + 1
        }
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
    }

    private func exerciseLog(
        for def: ExerciseDefinition,
        canonicalExerciseID: String? = nil,
        restSecondsOverride: Int? = nil,
        on day: Day,
        sets: Int,
        reps: Int
    ) -> ExerciseLog {
        let previous = OverloadAdvisor.lastLog(for: def.id, before: day, in: database.workouts)
        let weight = def.isBodyweight || def.isWarmup ? 0 : (previous?.maxWeightHalfKg ?? 0)
        let entries = (1...max(1, sets)).map { index in
            SetEntry(index: index, weightHalfKg: weight, reps: reps, isWarmup: def.isWarmup)
        }
        return ExerciseLog(
            exerciseID: def.id,
            canonicalExerciseID: canonicalExerciseID,
            exerciseName: def.name,
            muscle: def.muscle,
            targetSets: entries.count,
            targetReps: max(1, min(100, reps)),
            restSeconds: restSecondsOverride ?? def.defaultRestSeconds,
            sets: entries
        )
    }

    func addExerciseToActiveWorkout(_ def: ExerciseDefinition, sets: Int = 3, reps: Int = 10) {
        let resolved = exerciseCatalog.exercise(def.id) ?? def
        guard resolved.status == .active else {
            showToast("「\(resolved.name)」已下线，无法加入训练")
            return
        }
        guard var active = database.activeWorkout else { return }
        if let existingIndex = active.exercises.firstIndex(where: { $0.exerciseID == resolved.id }) {
            let last = active.exercises[existingIndex].sets.last
            let nextNum = active.exercises[existingIndex].sets.count + 1
            let extra = SetEntry(
                index: nextNum,
                weightHalfKg: last?.weightHalfKg ?? 0,
                reps: last?.reps ?? max(1, min(100, reps)),
                isWarmup: resolved.isWarmup,
                isCompleted: false
            )
            active.exercises[existingIndex].sets.append(extra)
            var updated = database
            updated.activeWorkout = active
            guard saveWorkoutChange(updated) else { return }
            syncRestTimerAfterExerciseMutation()
            showToast("「\(resolved.name)」已在训练中，已追加 1 组")
            return
        }
        active.exercises.append(exerciseLog(for: resolved, on: active.day, sets: sets, reps: reps))
        var updated = database
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return }
        syncRestTimerAfterExerciseMutation()
        showToast("已添加「\(resolved.name)」")
    }

    @discardableResult
    func swapExercise(at exerciseIndex: Int, with replacement: ExerciseDefinition, persistPermanently: Bool = false) -> Bool {
        let resolved = exerciseCatalog.exercise(replacement.id) ?? replacement
        guard resolved.status == .active else {
            showToast("「\(resolved.name)」已下线，无法替换为该动作")
            return false
        }
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex) else { return false }

        // Prevent creating duplicate exercises in the same active workout
        let duplicateInActive = active.exercises.enumerated().contains { idx, ex in
            idx != exerciseIndex && ex.exerciseID == resolved.id
        }
        guard !duplicateInActive else {
            showToast("本次训练已包含「\(resolved.name)」，不能重复替换")
            return false
        }

        let current = active.exercises[exerciseIndex]
        let preservedCanonicalID = current.canonicalExerciseID
        let shouldPersist = persistPermanently && preservedCanonicalID != nil && !active.templateID.hasPrefix("legacy-")

        if shouldPersist, let canonicalID = preservedCanonicalID {
            let slotKey = WorkoutTemplate.trackSlotKey(from: active.templateID)
            let effectiveReplacement = (resolved.id == canonicalID) ? nil : resolved.id
            guard ScientificProgram.validatePermanentOverride(
                trackSlotKey: slotKey,
                canonicalExerciseID: canonicalID,
                replacementID: effectiveReplacement,
                existingOverrides: database.exerciseOverrides,
                catalog: exerciseCatalog
            ) else {
                showToast(effectiveReplacement == nil
                          ? "官方默认动作正被本排期其他位置使用，无法永久还原（可仅今日还原）"
                          : "该动作已在标准排期其他位置，无法永久替换（可仅今日替换）")
                return false
            }
        }

        let previousWasTimed = exerciseCatalog.exercise(current.exerciseID)?.isTimedHold ?? false
        let adaptedReps: Int = {
            if resolved.isTimedHold && !previousWasTimed {
                return max(current.targetReps, 45)
            }
            if !resolved.isTimedHold && previousWasTimed {
                return 15
            }
            return current.targetReps
        }()
        let prescribedRest: Int? = {
            if let canonicalID = preservedCanonicalID, resolved.id == canonicalID {
                return ScientificProgram.prescribedRestSeconds(templateID: active.templateID, canonicalExerciseID: canonicalID)
            }
            return nil
        }()

        active.exercises[exerciseIndex] = exerciseLog(
            for: resolved,
            canonicalExerciseID: preservedCanonicalID,
            restSecondsOverride: prescribedRest,
            on: active.day,
            sets: current.targetSets,
            reps: adaptedReps
        )
        var updated = database
        updated.activeWorkout = active
        if shouldPersist, let canonicalID = preservedCanonicalID {
            let slotKey = WorkoutTemplate.trackSlotKey(from: active.templateID)
            let overrideKey = WorkoutTemplate.overrideKey(trackSlotKey: slotKey, canonicalExerciseID: canonicalID)
            var overrides = updated.exerciseOverrides ?? [:]
            if resolved.id == canonicalID {
                overrides.removeValue(forKey: overrideKey)
            } else {
                overrides[overrideKey] = resolved.id
            }
            updated.exerciseOverrides = overrides.isEmpty ? nil : overrides
        }
        guard saveWorkoutChange(updated) else { return false }
        syncRestTimerAfterExerciseMutation()
        if shouldPersist {
            showToast(resolved.id == preservedCanonicalID ? "已永久还原官方默认「\(resolved.name)」" : "已永久替换为「\(resolved.name)」")
        } else {
            showToast(resolved.id == preservedCanonicalID ? "已仅今日还原「\(resolved.name)」" : "已替换为「\(resolved.name)」")
        }
        return true
    }

    @discardableResult
    func resumeTodayWorkout(_ id: UUID) -> Bool {
        guard database.activeWorkout == nil,
              let index = database.workouts.firstIndex(where: { $0.id == id && $0.day == today }),
              !database.workouts[index].exercises.isEmpty else { return false }

        var updated = database
        let saved = updated.workouts.remove(at: index)
        let template = ScientificProgram.mesocycleTemplates.first { $0.id == saved.templateID }
        var active = ActiveWorkout(
            id: saved.id,
            day: saved.day,
            templateID: saved.templateID,
            title: saved.displayTitle,
            subtitle: template?.subtitle ?? "",
            phaseIndex: saved.phaseIndex,
            startedAt: saved.startedAt,
            exercises: saved.exercises
        )
        active.previousCompletion = saved
        updated.activeWorkout = active
        guard saveWorkoutChange(updated) else { return false }
        celebrationRequest = nil
        selectedTab = .train
        return true
    }

    func discardActiveWorkout() {
        guard let active = database.activeWorkout else { return }
        var updated = database
        if let saved = active.previousCompletion {
            updated.workouts.append(saved)
        }
        updated.activeWorkout = nil
        guard saveWorkoutChange(updated) else { return }
        restTimer.stop()
    }

    func finishActiveWorkout() {
        guard let active = database.activeWorkout else { return }
        let completedSets = active.completedSetsCount
        guard completedSets > 0 else { return }
        let isPartial = completedSets < active.totalTargetSets
        let finished = CompletedWorkout(
            id: active.id,
            day: active.day,
            templateID: active.templateID,
            title: active.displayTitle,
            phaseIndex: active.phaseIndex,
            startedAt: active.startedAt,
            finishedAt: Date(),
            exercises: active.exercises,
            isPartial: isPartial
        )
        let prs = AnalyticsEngine.detectPRBreakthroughs(in: finished, priorWorkouts: database.workouts)
        var updated = database
        updated.workouts.removeAll { $0.day == finished.day }
        updated.workouts.append(finished)
        updated.activeWorkout = nil
        guard saveWorkoutChange(updated) else { return }
        restTimer.stop()
        selectedTab = .train
        celebrationRequest = WorkoutCelebration(workout: finished, newPRs: prs,
                                                animateCompletion: !isPartial && active.previousCompletion?.isPartial != false)
        scheduleDailyReminderIfNeeded()
    }

    @discardableResult
    func updateCompletedWorkout(_ updated: CompletedWorkout) -> Bool {
        var next = database
        guard let idx = next.workouts.firstIndex(where: { $0.id == updated.id }) else { return false }
        next.workouts[idx] = updated
        if saveWorkoutChange(next) {
            showToast("训练记录已更新")
            return true
        }
        return false
    }

    @discardableResult
    func deleteCompletedWorkout(_ id: UUID) -> Bool {
        var next = database
        let before = next.workouts.count
        next.workouts.removeAll { $0.id == id }
        guard next.workouts.count != before else { return false }
        if saveWorkoutChange(next) {
            scheduleDailyReminderIfNeeded()
            showToast("已删除该条训练记录")
            return true
        }
        return false
    }

    // MARK: - Supplements

    func isSupplementTaken(itemID: String, on day: Day) -> Bool {
        database.supplementLogs.contains { $0.day == day && $0.itemID == itemID }
    }

    func toggleSupplement(_ item: SupplementItem, on day: Day) {
        if let idx = database.supplementLogs.firstIndex(where: { $0.day == day && $0.itemID == item.id }) {
            database.supplementLogs.remove(at: idx)
        } else {
            database.supplementLogs.append(SupplementLog(day: day, itemID: item.id, itemName: item.name))
        }
        persist()
    }

    func checkAllTodaySupplements() {
        for item in database.supplements where item.isEnabled {
            if !isSupplementTaken(itemID: item.id, on: today) {
                database.supplementLogs.append(SupplementLog(day: today, itemID: item.id, itemName: item.name))
            }
        }
        persist()
        showToast("今日补剂已全部打卡")
    }

    func saveSupplementItem(_ item: SupplementItem) {
        if let idx = database.supplements.firstIndex(where: { $0.id == item.id }) {
            database.supplements[idx] = item
        } else {
            database.supplements.append(item)
        }
        persist()
    }

    // MARK: - Preferences & Backup

    func updatePreferences(_ mutate: (inout UserPreferences) -> Void) {
        mutate(&database.preferences)
        mediaStore.wifiOnlyAutoDownload = database.preferences.wifiOnlyAutoDownload
        persist()
        scheduleDailyReminderIfNeeded()
    }

    func exportBackupJSON() throws -> Data {
        try database.encoded(pretty: true)
    }

    func importBackupJSON(_ bytes: Data) throws -> ImportSummary {
        let summary = try BackupImporter.merge(bytes: bytes, into: &database)
        persist()
        scheduleDailyReminderIfNeeded()
        return summary
    }

    func openVideo(exerciseID: String) {
        if let def = mediaStore.exercise(exerciseID) {
            videoRequest = VideoRequest(exercise: def)
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            if self.toastMessage == message { self.toastMessage = nil }
        }
    }

    // MARK: - Daily Training Reminder

    func scheduleDailyReminderIfNeeded() {
        guard !Self.isUITesting else { return }
        let center = UNUserNotificationCenter.current()
        let prefix = "gymf1re.daily."
        reminderTask?.cancel()
        reminderTask = Task {
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
            guard database.preferences.reminderEnabled else { return }
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted, !Task.isCancelled else { return }
            let upcoming = scheduleEngine.upcomingSchedule(from: today, days: 14)
            for plan in upcoming where plan.state == .ready || plan.state == .upcoming {
                guard !Task.isCancelled else { return }
                var comps = plan.day.dateComponents
                comps.hour = database.preferences.reminderHour
                comps.minute = database.preferences.reminderMinute
                let content = UNMutableNotificationContent()
                content.title = "\(AppBrand.name) · 今日开练"
                content.body = plan.template.map { "\($0.title)（\($0.totalSets) 组）已就绪" } ?? "今天的训练已准备就绪"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: prefix + plan.day.id, content: content, trigger: trigger))
            }
        }
    }

    // MARK: - Persistence & Test Seed

    private func saveWorkoutChange(_ updated: GymF1reDatabase) -> Bool {
        do {
            try writeDatabase(updated)
            database = updated
            return true
        } catch {
            showToast("保存失败，已保留原进度，请重试")
            return false
        }
    }

    private func persist() {
        try? writeDatabase(database)
    }

    private func writeDatabase(_ snapshot: GymF1reDatabase) throws {
        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try snapshot.encoded().write(to: databaseURL, options: .atomic)
    }

    private static func resolveDatabaseURL() -> URL {
        if isUITesting {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("GymF1re-UITest-\(UUID().uuidString)/database.json")
        }
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("GymF1re/database.json")
    }

    #if DEBUG
    private func applyUITestSeedIfNeeded() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--ui-testing") else { return }
        UserDefaults.standard.removeObject(forKey: "share.duskHideDetails")
        let fixedToday = Day("2026-12-07")!
        self.today = fixedToday
        if args.contains("--light-mode") {
            database.preferences.themeMode = .light
        } else {
            database.preferences.themeMode = .dark
        }
        guard args.contains("--seed-demo") else { return }

        let start = fixedToday.adding(-20)
        database.started = start
        var seeded: [CompletedWorkout] = []
        // Seed 10 realistic workouts in 3-on-1-off rhythm before today so Analytics, PRs & Overload hints shine!
        let trainOffsets = [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16, 17, 18]
        for (idx, off) in trainOffsets.enumerated() {
            let d = start.adding(off)
            let tmpl = ScientificProgram.template(at: idx)
            let bump = (idx / 6) * 5 // progressive +2.5kg across cycles
            let logs: [ExerciseLog] = tmpl.exercises.compactMap { planned in
                guard let def = mediaStore.exercise(planned.exerciseID) else { return nil }
                let baseW: Int = {
                    if def.isBodyweight { return 0 }
                    if def.id.contains("smith") { return 100 + bump }
                    if def.id.contains("pulldown") || def.id.contains("row") { return 90 + bump }
                    if def.id.contains("press") { return 40 + bump }
                    if def.id.contains("fly") || def.id.contains("pec-deck") { return 70 + bump }
                    if def.id.contains("lateral") { return 20 + (bump / 2) }
                    return 30 + (bump / 2)
                }()
                let sets = (1...planned.sets).map { sIdx in
                    SetEntry(index: sIdx, weightHalfKg: baseW, reps: planned.reps, isWarmup: false, isCompleted: true)
                }
                return ExerciseLog(exerciseID: def.id, exerciseName: def.name, muscle: def.muscle,
                                   targetSets: planned.sets, targetReps: planned.reps,
                                   restSeconds: planned.restSeconds, sets: sets)
            }
            let end = Date().addingTimeInterval(TimeInterval(-86400 * (20 - off)))
            seeded.append(CompletedWorkout(day: d, templateID: tmpl.id, title: tmpl.title,
                                           phaseIndex: tmpl.phaseIndex, startedAt: end.addingTimeInterval(-3120),
                                           finishedAt: end, exercises: logs, isPartial: false))
            // Seed supplement logs on training days
            for item in database.supplements where item.isEnabled {
                database.supplementLogs.append(SupplementLog(day: d, itemID: item.id, itemName: item.name))
            }
        }
        database.workouts = seeded
        database.exerciseNotes = [
            "chest-smith-incline-press": "斜凳第 3 格 · 落点锁骨下方",
        ]
        // Mark 2 of 3 supplements taken today
        for item in database.supplements.prefix(2) {
            database.supplementLogs.append(SupplementLog(day: fixedToday, itemID: item.id, itemName: item.name))
        }
        if args.contains("--active-workout") {
            let plan = scheduleEngine.dayPlan(on: fixedToday)
            if let tmpl = plan.template {
                startWorkout(template: tmpl, for: fixedToday)
                if var active = database.activeWorkout, !active.exercises.isEmpty {
                    active.exercises[0].sets[0].isCompleted = true
                    if active.exercises[0].sets.count > 1 {
                        active.exercises[0].sets[1].isCompleted = true
                    }
                    if args.contains("--all-sets-done") {
                        for ex in active.exercises.indices {
                            for setIndex in active.exercises[ex].sets.indices {
                                active.exercises[ex].sets[setIndex].isCompleted = true
                            }
                        }
                    }
                    database.activeWorkout = active
                    restTimer.start(seconds: 135, exerciseName: active.exercises[0].exerciseName)
                }
            }
        }
    }
    #endif
}

enum AudioSessionHelper {
    @MainActor
    static func configure(muted: Bool) {
        let session = AVAudioSession.sharedInstance()
        if muted {
            if session.category != .ambient || !session.categoryOptions.contains(.mixWithOthers) {
                try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            }
        } else {
            if session.category != .playback || session.mode != .moviePlayback {
                try? session.setCategory(.playback, mode: .moviePlayback)
            }
        }
    }
}
