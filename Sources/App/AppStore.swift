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
    let newPRs: [String]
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
    let liveActivity = RestLiveActivityManager()

    @ObservationIgnored private var startDate: Date?
    @ObservationIgnored private var endDate: Date?
    @ObservationIgnored private var workoutTitle: String = AppBrand.name
    @ObservationIgnored private var setProgress: String = "组间休息"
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
        setProgress: String = "组间休息"
    ) {
        let clamped = max(15, seconds)
        let now = Date()
        let end = now.addingTimeInterval(TimeInterval(clamped))
        totalSeconds = clamped
        remainingSeconds = clamped
        self.exerciseName = exerciseName
        self.workoutTitle = workoutTitle
        self.setProgress = setProgress
        self.startDate = now
        self.endDate = end
        isRunning = true
        scheduleNotification(at: end, exerciseName: exerciseName)
        liveActivity.startOrUpdate(
            workoutTitle: workoutTitle,
            exerciseName: exerciseName ?? "组间休息",
            setProgress: setProgress,
            startDate: now,
            endDate: end,
            totalSeconds: clamped
        )
        startTicker()
    }

    func adjust(by delta: Int) {
        guard isRunning, let endDate else { return }
        let now = Date()
        let left = max(5, Int(ceil(endDate.timeIntervalSince(now))) + delta)
        let newEnd = now.addingTimeInterval(TimeInterval(left))
        let effectiveStart = min(startDate ?? now, now)
        totalSeconds = Int(ceil(newEnd.timeIntervalSince(effectiveStart)))
        remainingSeconds = left
        self.startDate = effectiveStart
        self.endDate = newEnd
        scheduleNotification(at: newEnd, exerciseName: exerciseName)
        liveActivity.startOrUpdate(
            workoutTitle: workoutTitle,
            exerciseName: exerciseName ?? "组间休息",
            setProgress: setProgress,
            startDate: effectiveStart,
            endDate: newEnd,
            totalSeconds: totalSeconds
        )
    }

    func stop() {
        notificationTask?.cancel()
        task?.cancel()
        task = nil
        startDate = nil
        endDate = nil
        isRunning = false
        remainingSeconds = 0
        exerciseName = nil
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        liveActivity.stopImmediately()
    }

    func syncOnForeground() {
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
        task = Task { [weak self] in
            while let self, !Task.isCancelled, let endDate = self.endDate {
                let left = Int(ceil(endDate.timeIntervalSinceNow))
                if left <= 0 {
                    self.finish()
                    return
                }
                self.remainingSeconds = left
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
        }
    }

    private func finish() {
        guard isRunning, let deadline = endDate else { return }
        let isRecent = deadline.timeIntervalSinceNow >= -2
        let finishedName = exerciseName ?? "组间休息"
        let finishedProgress = setProgress
        let finishedTotal = totalSeconds
        task?.cancel()
        task = nil
        startDate = nil
        endDate = nil
        isRunning = false
        remainingSeconds = 0
        exerciseName = nil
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
        liveActivity.finish(exerciseName: finishedName, setProgress: finishedProgress, totalSeconds: finishedTotal)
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

    let mediaCatalog = BundledMediaCatalog()
    private let databaseURL: URL
    @ObservationIgnored private var reminderTask: Task<Void, Never>?

    var scheduleEngine: ScheduleEngine { ScheduleEngine(database: database, today: today) }
    var todayPlan: DayPlan { scheduleEngine.dayPlan(on: today) }
    var analytics: AnalyticsSnapshot { AnalyticsEngine.snapshot(database: database, today: today) }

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
        if !Self.isUITesting, FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url),
           let loaded = try? GymF1reDatabase.decode(data) {
            self.database = loaded
        } else {
            self.database = GymF1reDatabase(started: Day())
        }
        #if DEBUG
        applyUITestSeedIfNeeded()
        #endif
        if !Self.isUITesting {
            restTimer.liveActivity.cleanupStaleOnLaunch()
        }
    }

    func refreshDay() {
        guard !Self.isUITesting else { return }
        let now = Day()
        if now != today { today = now }
        restTimer.syncOnForeground()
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
        let logs: [ExerciseLog] = template.exercises.compactMap { planned in
            guard let def = ScientificProgram.exercise(planned.exerciseID) else { return nil }
            let prev = OverloadAdvisor.lastLog(for: planned.exerciseID, before: targetDay, in: database.workouts)
            let suggestion = OverloadAdvisor.suggest(for: planned, before: targetDay, in: database.workouts)
            let defaultWeight = suggestion?.suggestedWeightHalfKg ?? prev?.maxWeightHalfKg ?? 0
            let sets: [SetEntry] = (1...planned.sets).map { idx in
                let prevSetWeight = prev?.completedWorkingSets.dropFirst(idx - 1).first?.weightHalfKg
                let w = suggestion?.isUpgrade == true ? defaultWeight : (prevSetWeight ?? defaultWeight)
                return SetEntry(index: idx, weightHalfKg: def.isBodyweight ? 0 : w, reps: planned.reps, isWarmup: false, isCompleted: false)
            }
            return ExerciseLog(
                exerciseID: def.id,
                exerciseName: def.name,
                muscle: def.muscle,
                targetSets: planned.sets,
                targetReps: planned.reps,
                restSeconds: planned.restSeconds,
                sets: sets
            )
        }

        database.activeWorkout = ActiveWorkout(
            day: targetDay,
            templateID: template.id,
            title: template.title,
            subtitle: template.subtitle,
            phaseIndex: template.phaseIndex,
            startedAt: Date(),
            exercises: logs
        )
        persist()
    }

    func toggleSetCompletion(exerciseIndex: Int, setIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }

        let nowCompleted = !active.exercises[exerciseIndex].sets[setIndex].isCompleted
        active.exercises[exerciseIndex].sets[setIndex].isCompleted = nowCompleted
        database.activeWorkout = active
        persist()

        if nowCompleted && database.preferences.autoStartRestTimer {
            let ex = active.exercises[exerciseIndex]
            let doneSets = ex.completedWorkingSets.count
            let totalSets = max(1, ex.sets.filter { !$0.isWarmup }.count)
            restTimer.start(
                seconds: ex.restSeconds,
                exerciseName: ex.exerciseName,
                workoutTitle: active.displayTitle,
                setProgress: "第 \(doneSets)/\(totalSets) 组"
            )
        }
    }

    func updateSet(exerciseIndex: Int, setIndex: Int, weightHalfKg: Int, reps: Int, cascadeRemaining: Bool) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }

        active.exercises[exerciseIndex].sets[setIndex].weightHalfKg = max(0, min(1000, weightHalfKg))
        active.exercises[exerciseIndex].sets[setIndex].reps = max(1, min(100, reps))
        if cascadeRemaining {
            for idx in (setIndex + 1)..<active.exercises[exerciseIndex].sets.count {
                if !active.exercises[exerciseIndex].sets[idx].isCompleted {
                    active.exercises[exerciseIndex].sets[idx].weightHalfKg = max(0, min(1000, weightHalfKg))
                }
            }
        }
        database.activeWorkout = active
        persist()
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
            isWarmup: false,
            isCompleted: false
        )
        active.exercises[exerciseIndex].sets.append(newSet)
        database.activeWorkout = active
        persist()
    }

    func removeSet(exerciseIndex: Int, setIndex: Int) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex),
              active.exercises[exerciseIndex].sets.count > 1,
              active.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        active.exercises[exerciseIndex].sets.remove(at: setIndex)
        for idx in active.exercises[exerciseIndex].sets.indices {
            active.exercises[exerciseIndex].sets[idx].index = idx + 1
        }
        database.activeWorkout = active
        persist()
    }

    func swapExercise(at exerciseIndex: Int, with replacement: ExerciseDefinition) {
        guard var active = database.activeWorkout,
              active.exercises.indices.contains(exerciseIndex) else { return }
        let current = active.exercises[exerciseIndex]
        let prev = OverloadAdvisor.lastLog(for: replacement.id, before: active.day, in: database.workouts)
        let defaultW = replacement.isBodyweight ? 0 : (prev?.maxWeightHalfKg ?? 0)
        let sets = (1...max(1, current.targetSets)).map { idx in
            SetEntry(index: idx, weightHalfKg: defaultW, reps: current.targetReps, isWarmup: false, isCompleted: false)
        }
        active.exercises[exerciseIndex] = ExerciseLog(
            exerciseID: replacement.id,
            exerciseName: replacement.name,
            muscle: replacement.muscle,
            targetSets: current.targetSets,
            targetReps: current.targetReps,
            restSeconds: replacement.defaultRestSeconds,
            sets: sets
        )
        database.activeWorkout = active
        persist()
        showToast("已替换为「\(replacement.name)」")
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
        let prs = AnalyticsEngine.detectNewPRs(in: finished, priorWorkouts: database.workouts)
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

    func updateCompletedWorkout(_ updated: CompletedWorkout) {
        if let idx = database.workouts.firstIndex(where: { $0.id == updated.id }) {
            database.workouts[idx] = updated
            persist()
            showToast("记录已更新")
        }
    }

    func deleteCompletedWorkout(_ id: UUID) {
        database.workouts.removeAll { $0.id == id }
        persist()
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
        if let def = ScientificProgram.exercise(exerciseID) {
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
                guard let def = ScientificProgram.exercise(planned.exerciseID) else { return nil }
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
