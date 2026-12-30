import Foundation

public struct MesocyclePhase: Identifiable, Equatable, Sendable {
    public let index: Int
    public var id: Int { index }

    public init(index: Int) { self.index = min(3, max(0, index)) }

    public var code: String { "P\(index + 1)" }
    public var title: String { ["蓄力期", "进阶期", "峰值期", "减载期"][index] }
    public var subtitle: String { ["MEV 建立", "MAV 爬坡", "MAV+ 突破", "疲劳消散"][index] }
    public var rirTarget: String { ["RIR 3", "RIR 2", "RIR 1", "RIR 3–4"][index] }
    public var isDeload: Bool { index == 3 }
    public var guidance: String {
        switch index {
        case 0: "从最低有效容量起步，锁定轨迹与离心节奏，建立稳定工作负重基线。"
        case 1: "在动作规范前提下稳步加组，优先在复合主项与肩中束推进渐进超负荷。"
        case 2: "到达周期最高适应容量（胸背单次严控 ≤11 组、肩部 ≤12 组），稳态器械可安全逼近 1 次余力。"
        default: "保持每动作 3 组、主动精简收尾孤立并减重 10–15%（RIR 3–4），消除神经与关节疲劳迎接超量恢复。"
        }
    }

    public static let all: [MesocyclePhase] = (0..<4).map(MesocyclePhase.init)
}

public enum DaySlotState: String, Codable, Equatable, Sendable {
    case inactive, ready, completed, partial, rest, missed, upcoming

    public var title: String {
        switch self {
        case .inactive: "未开始"
        case .ready: "今日训练"
        case .completed: "已完成"
        case .partial: "部分完成"
        case .rest: "休息日"
        case .missed: "未训练"
        case .upcoming: "待训练"
        }
    }
}

public struct DayPlan: Identifiable, Equatable, Sendable {
    public let day: Day
    public let state: DaySlotState
    public let template: WorkoutTemplate?
    public let completedWorkout: CompletedWorkout?
    public let stepInBlock: Int // 1..3 for workout, 0 for rest
    public let phaseIndex: Int
    public var id: Day { day }

    public var isTrainingDay: Bool { template != nil || completedWorkout != nil }
    public var isRestDay: Bool { state == .rest }
    var titleOverride: String? = nil
    var displayTitle: String { completedWorkout?.displayTitle ?? template?.title ?? titleOverride ?? state.title }
}

public struct ScheduleEngine {
    public let database: GymF1reDatabase
    public let today: Day
    public let catalog: ExerciseCatalog

    public init(database: GymF1reDatabase, today: Day = Day(), catalog: ExerciseCatalog = .bundled) {
        self.database = database
        self.today = today
        self.catalog = catalog
    }

    private func resolveTemplate(_ template: WorkoutTemplate) -> WorkoutTemplate {
        template.applyingOverrides(database.exerciseOverrides, catalog: catalog)
    }

    public func dayPlan(on day: Day) -> DayPlan {
        if database.preferences.scheduleMode == .weeklySixDay {
            return weeklyDayPlan(on: day)
        }
        let timeline = buildRollingTimeline(through: max(today, day))
        return timeline[day] ?? DayPlan(day: day, state: .inactive, template: nil, completedWorkout: nil, stepInBlock: 0, phaseIndex: 0)
    }

    public func isRestDay(_ day: Day) -> Bool { dayPlan(on: day).state == .rest }
    public func isTrainingDay(_ day: Day) -> Bool { dayPlan(on: day).isTrainingDay }

    public func upcomingSchedule(from start: Day, days: Int = 14) -> [DayPlan] {
        guard days > 0 else { return [] }
        let horizon = max(today, start.adding(days - 1))
        if database.preferences.scheduleMode == .weeklySixDay {
            return (0..<days).map { weeklyDayPlan(on: start.adding($0)) }
        }
        let timeline = buildRollingTimeline(through: horizon)
        return (0..<days).map { offset in
            let d = start.adding(offset)
            return timeline[d] ?? DayPlan(day: d, state: .inactive, template: nil, completedWorkout: nil, stepInBlock: 0, phaseIndex: 0)
        }
    }

    private func temporaryRestPlan(on day: Day, phaseIndex: Int) -> DayPlan {
        DayPlan(day: day, state: .rest, template: nil, completedWorkout: nil,
                stepInBlock: 0, phaseIndex: phaseIndex, titleOverride: "临时休息")
    }

    private func weeklyDayPlan(on day: Day) -> DayPlan {
        if day < database.started {
            return DayPlan(day: day, state: .inactive, template: nil, completedWorkout: nil, stepInBlock: 0, phaseIndex: 0)
        }
        let workoutByDay = Dictionary(database.workouts.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let elapsedWeeks = max(0, day.monday.days(since: database.started.monday)) / 7
        let phase = elapsedWeeks % 4
        if let done = workoutByDay[day] {
            let state: DaySlotState = done.isPartial ? .partial : .completed
            return DayPlan(day: day, state: state, template: nil, completedWorkout: done, stepInBlock: (day.weekday % 3) + 1, phaseIndex: done.phaseIndex)
        }
        if database.isTemporaryRest(day) {
            return temporaryRestPlan(on: day, phaseIndex: phase)
        }
        if day.weekday == 3 {
            return DayPlan(day: day, state: .rest, template: nil, completedWorkout: nil, stepInBlock: 0, phaseIndex: phase)
        }
        let slotIdx = day.weekday < 3 ? day.weekday : day.weekday - 1
        let template = resolveTemplate(ScientificProgram.templates(forPhase: phase)[slotIdx])
        let state: DaySlotState = day < today ? .missed : (day == today ? .ready : .upcoming)
        return DayPlan(day: day, state: state, template: template, completedWorkout: nil, stepInBlock: (slotIdx % 3) + 1, phaseIndex: phase)
    }

    private func buildRollingTimeline(through horizon: Day) -> [Day: DayPlan] {
        var result: [Day: DayPlan] = [:]
        guard horizon >= database.started else { return result }

        let byDay = Dictionary(database.workouts.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        var nextTemplateIdx = 0
        var completedInBlock = 0
        var restPending = false
        var cursor = database.started

        while cursor <= horizon {
            if database.isTemporaryRest(cursor) {
                // Keep both the next workout and any scheduled rest pending.
                let phase = ScientificProgram.template(at: nextTemplateIdx).phaseIndex
                result[cursor] = temporaryRestPlan(on: cursor, phaseIndex: phase)
            } else if restPending {
                if let done = byDay[cursor] {
                    let state: DaySlotState = done.isPartial ? .partial : .completed
                    let tmpl = resolveTemplate(ScientificProgram.template(at: nextTemplateIdx))
                    result[cursor] = DayPlan(day: cursor, state: state, template: tmpl, completedWorkout: done,
                                             stepInBlock: 1, phaseIndex: done.phaseIndex)
                    restPending = false
                    completedInBlock = 1
                    nextTemplateIdx += 1
                } else {
                    let nextTmpl = ScientificProgram.template(at: nextTemplateIdx)
                    result[cursor] = DayPlan(day: cursor, state: .rest, template: nil, completedWorkout: nil,
                                             stepInBlock: 0, phaseIndex: nextTmpl.phaseIndex)
                    restPending = false
                    completedInBlock = 0
                }
            } else {
                let tmpl = resolveTemplate(ScientificProgram.template(at: nextTemplateIdx))
                if let done = byDay[cursor] {
                    let state: DaySlotState = done.isPartial ? .partial : .completed
                    let step = completedInBlock + 1
                    result[cursor] = DayPlan(day: cursor, state: state, template: tmpl, completedWorkout: done,
                                             stepInBlock: step, phaseIndex: done.phaseIndex)
                    completedInBlock += 1
                    nextTemplateIdx += 1
                    if completedInBlock >= 3 {
                        restPending = true
                        completedInBlock = 0
                    }
                } else if cursor < today {
                    // Missed day pauses queue on the exact template without skipping a muscle group.
                    result[cursor] = DayPlan(day: cursor, state: .missed, template: nil, completedWorkout: nil,
                                             stepInBlock: completedInBlock + 1, phaseIndex: tmpl.phaseIndex,
                                             titleOverride: tmpl.title)
                } else {
                    let state: DaySlotState = cursor == today ? .ready : .upcoming
                    let step = completedInBlock + 1
                    result[cursor] = DayPlan(day: cursor, state: state, template: tmpl, completedWorkout: nil,
                                             stepInBlock: step, phaseIndex: tmpl.phaseIndex)
                    completedInBlock += 1
                    nextTemplateIdx += 1
                    if completedInBlock >= 3 {
                        restPending = true
                        completedInBlock = 0
                    }
                }
            }
            cursor = cursor.adding(1)
        }
        return result
    }
}

public struct MuscleVolumeMetric: Identifiable, Equatable, Sendable {
    public enum Zone: Equatable, Sendable {
        case deload, mev, optimal, high
        public var label: String {
            switch self {
            case .deload: "减载恢复"
            case .mev: "MEV 起步"
            case .optimal: "MAV 最佳"
            case .high: "高负荷"
            }
        }
    }

    public let id: String
    public let title: String
    public let directSets: Double
    public let fractionalSets: Double
    public let mev: Double
    public let mavLow: Double
    public let mavHigh: Double
    public let mrv: Double

    public var effectiveWeeklySets: Double { directSets + fractionalSets }
    public var zone: Zone {
        if effectiveWeeklySets < mev { return .deload }
        if effectiveWeeklySets < mavLow { return .mev }
        if effectiveWeeklySets <= mavHigh + 1.0 { return .optimal }
        return .high
    }

    public var formattedSets: String {
        let rounded = (effectiveWeeklySets * 10).rounded() / 10
        return abs(rounded - rounded.rounded()) < 0.05
            ? "\(Int(rounded.rounded())) 组"
            : String(format: "%.1f 组", rounded)
    }
}

public struct FractionalVolumeAudit: Equatable, Sendable {
    public let phaseIndex: Int
    public let totalBlockSets: Int
    public let metrics: [MuscleVolumeMetric]

    public init(phaseIndex: Int, scheduleMode: ScheduleMode, catalog: ExerciseCatalog = .bundled) {
        let clamped = min(3, max(0, phaseIndex))
        self.phaseIndex = clamped
        let templates = ScientificProgram.templates(forPhase: clamped)
        let allPlanned = templates.flatMap(\.exercises).filter { catalog.exercise($0.exerciseID)?.isWarmup != true }
        self.totalBlockSets = allPlanned.reduce(0) { $0 + $1.sets }

        let scale = scheduleMode == .rollingThreeOnOneOff ? (7.0 / 8.0) : 1.0
        var direct: [String: Double] = [:]
        var indirect: [String: Double] = [:]

        for planned in allPlanned {
            guard let def = catalog.exercise(planned.exerciseID) else { continue }
            let s = Double(planned.sets) * scale
            for contrib in def.volumeContributions {
                if contrib.isDirect {
                    direct[contrib.bucket, default: 0] += s * contrib.weight
                } else {
                    indirect[contrib.bucket, default: 0] += s * contrib.weight
                }
            }
        }

        let specs: [(String, String, Double, Double, Double, Double)] = [
            ("胸", "胸部", 8, 12, 20, 22),
            ("背", "背部", 8, 12, 20, 25),
            ("肩中束", "肩中束", 6, 10, 18, 24),
            ("肩后束", "肩后束", 6, 10, 18, 24),
            ("三头", "三头肌", 6, 10, 18, 22),
            ("二头", "二头肌", 6, 10, 18, 22),
            ("腹", "核心腹肌", 4, 8, 16, 22),
        ]

        self.metrics = specs.map { id, title, mev, mavLow, mavHigh, mrv in
            MuscleVolumeMetric(id: id, title: title, directSets: direct[id, default: 0],
                               fractionalSets: indirect[id, default: 0],
                               mev: mev, mavLow: mavLow, mavHigh: mavHigh, mrv: mrv)
        }
    }
}

public struct OverloadSuggestion: Equatable, Sendable {
    public let suggestedWeightHalfKg: Int
    public let badgeText: String
    public let isUpgrade: Bool
}

public enum OverloadAdvisor {
    public static func lastLog(for exerciseID: String, before day: Day, in workouts: [CompletedWorkout]) -> ExerciseLog? {
        workouts
            .filter { $0.day < day }
            .sorted { $0.day > $1.day }
            .lazy
            .compactMap { workout in
                workout.exercises.first { $0.exerciseID == exerciseID && !$0.completedWorkingSets.isEmpty }
            }
            .first
    }

    public static func suggest(for planned: PlannedExercise, before day: Day, in workouts: [CompletedWorkout], catalog: ExerciseCatalog = .bundled, isDeload: Bool = false) -> OverloadSuggestion? {
        guard let def = catalog.exercise(planned.exerciseID),
              let prev = lastLog(for: planned.exerciseID, before: day, in: workouts) else { return nil }
        let completed = prev.completedWorkingSets
        guard !completed.isEmpty else { return nil }
        let topWeight = prev.maxWeightHalfKg
        guard !def.isBodyweight, topWeight > 0 else {
            return OverloadSuggestion(suggestedWeightHalfKg: 0, badgeText: isDeload ? "减载轻控" : "徒手慢放控制", isUpgrade: false)
        }
        if isDeload {
            let step = max(1, def.weightStepHalfKg)
            let rawDeload = Int((Double(topWeight) * 0.90).rounded())
            let snapped = max(step, (rawDeload / step) * step)
            let deloadWeight = min(topWeight, snapped)
            return OverloadSuggestion(
                suggestedWeightHalfKg: deloadWeight,
                badgeText: "减载建议 \(WeightFormatter.kgString(fromHalfKg: deloadWeight))",
                isUpgrade: false
            )
        }
        let hitAllTargets = completed.count >= planned.sets && completed.allSatisfy { $0.reps >= planned.reps }
        if hitAllTargets {
            let nextWeight = min(1000, topWeight + def.weightStepHalfKg)
            return OverloadSuggestion(
                suggestedWeightHalfKg: nextWeight,
                badgeText: "建议进阶 \(WeightFormatter.kgString(fromHalfKg: nextWeight))",
                isUpgrade: true
            )
        }
        return OverloadSuggestion(
            suggestedWeightHalfKg: topWeight,
            badgeText: "上次 \(WeightFormatter.kgString(fromHalfKg: topWeight))",
            isUpgrade: false
        )
    }
}

public struct RestTransitionPlan: Equatable, Sendable {
    public let seconds: Int
    public let exerciseName: String
    public let setProgress: String
    public let isExerciseTransition: Bool

    public init(seconds: Int, exerciseName: String, setProgress: String, isExerciseTransition: Bool) {
        self.seconds = seconds
        self.exerciseName = exerciseName
        self.setProgress = setProgress
        self.isExerciseTransition = isExerciseTransition
    }
}

public enum RestIntervalAdvisor {
    /// Extra seconds granted when transitioning to a new exercise/station after completing all sets of the current exercise.
    public static let exerciseTransitionBonusSeconds = 45
    public static let minimumExerciseTransitionSeconds = 120
    public static let maximumExerciseTransitionSeconds = 210

    /// Compute the rest timer plan right after a set is marked completed.
    /// - Warmup set (`W`) on a working exercise: grants a crisp 45s prep rest without interfering with working sets.
    /// - Intra-exercise working set: uses `exercise.restSeconds`.
    /// - Final set of an exercise with another unfinished exercise remaining: grants a longer station-transition rest.
    /// - Final set of the entire workout (no unfinished exercises left): returns `nil` so no unnecessary timer starts.
    public static func planAfterCompletingSet(
        in exercises: [ExerciseLog],
        exerciseIndex: Int,
        completedSetIsWarmup: Bool = false
    ) -> RestTransitionPlan? {
        guard exercises.indices.contains(exerciseIndex) else { return nil }
        let ex = exercises[exerciseIndex]
        let isWarmupExercise = ex.muscle == .warmup
        if completedSetIsWarmup && !isWarmupExercise {
            return RestTransitionPlan(
                seconds: 45,
                exerciseName: ex.exerciseName,
                setProgress: "热身组 · 准备正式组",
                isExerciseTransition: false
            )
        }
        let doneSets = isWarmupExercise ? ex.completedAnySetsCount : ex.completedWorkingSets.count
        let totalSets = max(1, isWarmupExercise ? ex.sets.count : ex.sets.filter { !$0.isWarmup }.count)

        if doneSets < totalSets {
            return RestTransitionPlan(
                seconds: max(15, ex.restSeconds),
                exerciseName: ex.exerciseName,
                setProgress: isWarmupExercise ? "热身 \(doneSets)/\(totalSets) 组" : "第 \(doneSets)/\(totalSets) 组",
                isExerciseTransition: false
            )
        }

        // Current exercise is fully completed -> find the next unfinished exercise (forward first, then wrap around)
        let searchOrder = Array((exerciseIndex + 1)..<exercises.count) + Array(0..<exerciseIndex)
        guard let nextIdx = searchOrder.first(where: { idx in
            let item = exercises[idx]
            let itemWarmup = item.muscle == .warmup
            let itemDone = itemWarmup ? item.completedAnySetsCount : item.completedWorkingSets.count
            let itemTotal = max(1, itemWarmup ? item.sets.count : item.sets.filter { !$0.isWarmup }.count)
            return itemDone < itemTotal
        }) else {
            return nil
        }

        let nextEx = exercises[nextIdx]
        let transitionSeconds: Int = isWarmupExercise
            ? max(60, min(120, ex.restSeconds + 30))
            : max(minimumExerciseTransitionSeconds, min(maximumExerciseTransitionSeconds, ex.restSeconds + exerciseTransitionBonusSeconds))

        return RestTransitionPlan(
            seconds: transitionSeconds,
            exerciseName: "换项 · \(nextEx.exerciseName)",
            setProgress: "换项过渡 · 下一项",
            isExerciseTransition: true
        )
    }
}

public struct PlateBreakdown: Equatable, Sendable {
    public struct Plate: Identifiable, Equatable, Sendable {
        public let kg: Double
        public let countPerSide: Int
        public var id: Double { kg }
        public var label: String {
            abs(kg - kg.rounded()) < 0.01 ? "\(Int(kg.rounded()))" : String(format: "%.2g", kg)
        }
    }

    public let totalHalfKg: Int
    public let barHalfKg: Int
    public let platesPerSide: [Plate]
    public let remainderHalfKg: Int

    public static func calculate(totalHalfKg: Int, barHalfKg: Int = 0) -> PlateBreakdown {
        let loadHalfKg = max(0, totalHalfKg - barHalfKg)
        // Per side in quarter-kg units (1.25 kg == 5 quarter-kg)
        var perSideQuarterKg = loadHalfKg // since loadHalfKg / 2 kg = loadHalfKg * 2 quarter-kg? Wait: 1 halfKg = 0.5 kg -> per side = 0.25 kg = 1 quarter-kg!
        let available: [(kg: Double, q: Int)] = [
            (20.0, 80), (15.0, 60), (10.0, 40), (5.0, 20), (2.5, 10), (1.25, 5)
        ]
        var plates: [Plate] = []
        for item in available {
            let count = perSideQuarterKg / item.q
            if count > 0 {
                plates.append(Plate(kg: item.kg, countPerSide: count))
                perSideQuarterKg -= count * item.q
            }
        }
        return PlateBreakdown(totalHalfKg: totalHalfKg, barHalfKg: barHalfKg, platesPerSide: plates, remainderHalfKg: perSideQuarterKg)
    }
}

public struct ExerciseTrendPoint: Identifiable, Equatable, Sendable {
    public let day: Day
    public let estimatedOneRMHalfKg: Int
    public let tonnageHalfKg: Int
    public let maxWeightHalfKg: Int
    public var id: Day { day }
}

public struct PRBreakthrough: Identifiable, Equatable, Sendable {
    public let exerciseID: String
    public let exerciseName: String
    public let previousWeightHalfKg: Int
    public let newWeightHalfKg: Int
    public let previousOneRMHalfKg: Int
    public let newOneRMHalfKg: Int
    public var id: String { exerciseID }

    public var weightDeltaHalfKg: Int { newWeightHalfKg - previousWeightHalfKg }
    public var oneRMDeltaHalfKg: Int { newOneRMHalfKg - previousOneRMHalfKg }

    public var summaryText: String {
        if newWeightHalfKg > previousWeightHalfKg && previousWeightHalfKg > 0 {
            return "\(WeightFormatter.string(fromHalfKg: previousWeightHalfKg)) → \(WeightFormatter.kgString(fromHalfKg: newWeightHalfKg)) (+\(WeightFormatter.kgString(fromHalfKg: weightDeltaHalfKg)))"
        }
        return "e1RM \(WeightFormatter.string(fromHalfKg: previousOneRMHalfKg)) → \(WeightFormatter.kgString(fromHalfKg: newOneRMHalfKg)) (+\(WeightFormatter.kgString(fromHalfKg: max(1, oneRMDeltaHalfKg))))"
    }
}

public struct PersonalRecord: Identifiable, Equatable, Sendable {
    public let exerciseID: String
    public let exerciseName: String
    public let muscle: MuscleGroup
    public let bestWeightHalfKg: Int
    public let bestOneRMHalfKg: Int
    public let achievedOn: Day
    public let sessionCount: Int
    public var id: String { exerciseID }
}

public struct HeatmapCell: Identifiable, Equatable, Sendable {
    public let day: Day
    public let state: DaySlotState
    public let title: String
    public let workout: CompletedWorkout?
    public let activeSets: Int?
    public var id: Day { day }
}

public struct AnalyticsSnapshot: Equatable, Sendable {
    public let totalWorkouts: Int
    public let currentStreak: Int
    public let thirtyDayTonnageHalfKg: Int
    public let trainingDaySupplementPercent: Int?
    public let heatmap: [HeatmapCell]
    public var recordedDays: Int { heatmap.filter { $0.workout != nil }.count }
    public let personalRecords: [PersonalRecord]
    public let weeklyCompletedSets: [(label: String, sets: Int)]

    public static func == (lhs: AnalyticsSnapshot, rhs: AnalyticsSnapshot) -> Bool {
        lhs.totalWorkouts == rhs.totalWorkouts && lhs.currentStreak == rhs.currentStreak &&
        lhs.thirtyDayTonnageHalfKg == rhs.thirtyDayTonnageHalfKg &&
        lhs.trainingDaySupplementPercent == rhs.trainingDaySupplementPercent &&
        lhs.heatmap == rhs.heatmap && lhs.personalRecords == rhs.personalRecords
    }
}

public enum AnalyticsEngine {
    public static func snapshot(database: GymF1reDatabase, today: Day = Day()) -> AnalyticsSnapshot {
        let engine = ScheduleEngine(database: database, today: today)
        let sorted = database.workouts.sorted { $0.day < $1.day }
        let totalWorkouts = sorted.count

        // Streak (rest days do not break streak)
        let trainedDays = Set(sorted.map(\.day))
        var streak = 0
        var cursor = today
        while cursor >= database.started {
            if trainedDays.contains(cursor) {
                streak += 1
            } else if engine.isRestDay(cursor) {
                // rest day preserves streak
            } else if cursor == today {
                // today not logged yet
            } else {
                break
            }
            cursor = cursor.adding(-1)
        }

        // 30-day tonnage
        let cutoff = today.adding(-29)
        let tonnage30 = sorted.filter { $0.day >= cutoff && $0.day <= today }
            .reduce(0) { $0 + $1.totalTonnageHalfKg }

        // Training-day-only supplement adherence (last 28 days)
        let heatStart = today.adding(-27)
        let plans28 = engine.upcomingSchedule(from: heatStart, days: 28)
        let heatmap = plans28.map { plan in
            let active = database.activeWorkout?.day == plan.day ? database.activeWorkout : nil
            return HeatmapCell(day: plan.day, state: active == nil ? plan.state : .ready,
                               title: active?.displayTitle ?? plan.displayTitle,
                               workout: plan.completedWorkout, activeSets: active?.completedSetsCount)
        }

        let activeSupps = database.supplements.filter(\.isEnabled)
        let trainingDays28 = plans28.filter { $0.day >= database.started && $0.day <= today && $0.isTrainingDay }.map(\.day)
        let suppPercent: Int?
        if !trainingDays28.isEmpty && !activeSupps.isEmpty {
            let trainingSet = Set(trainingDays28)
            let activeIDs = Set(activeSupps.map(\.id))
            let takenCount = database.supplementLogs.filter { trainingSet.contains($0.day) && activeIDs.contains($0.itemID) }.count
            let totalPossible = trainingDays28.count * activeSupps.count
            suppPercent = Int((Double(takenCount) / Double(max(1, totalPossible)) * 100.0).rounded())
        } else {
            suppPercent = nil
        }

        // Personal records
        var prMap: [String: (name: String, muscle: MuscleGroup, weight: Int, e1rm: Int, day: Day, count: Int)] = [:]
        for w in sorted {
            for ex in w.exercises where !ex.completedWorkingSets.isEmpty {
                let bestW = ex.maxWeightHalfKg
                let best1RM = ex.bestEstimatedOneRMHalfKg
                guard bestW > 0 else { continue }
                if var cur = prMap[ex.exerciseID] {
                    cur.count += 1
                    if best1RM > cur.e1rm || (best1RM == cur.e1rm && bestW > cur.weight) {
                        cur.weight = max(cur.weight, bestW)
                        cur.e1rm = best1RM
                        cur.day = w.day
                    } else {
                        cur.weight = max(cur.weight, bestW)
                    }
                    prMap[ex.exerciseID] = cur
                } else {
                    prMap[ex.exerciseID] = (ex.exerciseName, ex.muscle, bestW, best1RM, w.day, 1)
                }
            }
        }
        let prs = prMap.map { id, v in
            PersonalRecord(exerciseID: id, exerciseName: v.name, muscle: v.muscle,
                           bestWeightHalfKg: v.weight, bestOneRMHalfKg: v.e1rm,
                           achievedOn: v.day, sessionCount: v.count)
        }.sorted { ($0.bestOneRMHalfKg, $0.sessionCount) > ($1.bestOneRMHalfKg, $1.sessionCount) }

        // Last 4 calendar weeks completed sets
        let thisMonday = today.monday
        let weekly = (0..<4).map { offset -> (String, Int) in
            let mon = thisMonday.adding((offset - 3) * 7)
            let sun = min(mon.adding(6), today)
            let sets = sorted.filter { $0.day >= mon && $0.day <= sun }.reduce(0) { $0 + $1.totalCompletedSets }
            return (["三周前", "两周前", "上周", "本周"][offset], sets)
        }

        return AnalyticsSnapshot(
            totalWorkouts: totalWorkouts,
            currentStreak: streak,
            thirtyDayTonnageHalfKg: tonnage30,
            trainingDaySupplementPercent: suppPercent,
            heatmap: heatmap,
            personalRecords: prs,
            weeklyCompletedSets: weekly
        )
    }

    public static func trendPoints(for exerciseID: String, in workouts: [CompletedWorkout]) -> [ExerciseTrendPoint] {
        workouts
            .sorted { $0.day < $1.day }
            .compactMap { workout -> ExerciseTrendPoint? in
                guard let log = workout.exercises.first(where: { $0.exerciseID == exerciseID && !$0.completedWorkingSets.isEmpty }),
                      log.maxWeightHalfKg > 0 else { return nil }
                return ExerciseTrendPoint(
                    day: workout.day,
                    estimatedOneRMHalfKg: log.bestEstimatedOneRMHalfKg,
                    tonnageHalfKg: log.totalTonnageHalfKg,
                    maxWeightHalfKg: log.maxWeightHalfKg
                )
            }
    }

    public static func detectPRBreakthroughs(in completed: CompletedWorkout, priorWorkouts: [CompletedWorkout]) -> [PRBreakthrough] {
        var order: [String] = []
        var aggregated: [String: (name: String, maxWeight: Int, bestOneRM: Int)] = [:]
        for ex in completed.exercises where ex.bestEstimatedOneRMHalfKg > 0 {
            if var cur = aggregated[ex.exerciseID] {
                cur.maxWeight = max(cur.maxWeight, ex.maxWeightHalfKg)
                cur.bestOneRM = max(cur.bestOneRM, ex.bestEstimatedOneRMHalfKg)
                aggregated[ex.exerciseID] = cur
            } else {
                order.append(ex.exerciseID)
                aggregated[ex.exerciseID] = (ex.exerciseName, ex.maxWeightHalfKg, ex.bestEstimatedOneRMHalfKg)
            }
        }

        var broken: [PRBreakthrough] = []
        for exerciseID in order {
            guard let summary = aggregated[exerciseID] else { continue }
            let matching = priorWorkouts
                .filter { $0.id != completed.id }
                .flatMap(\.exercises)
                .filter { $0.exerciseID == exerciseID }
            let prevBestOneRM = matching.map(\.bestEstimatedOneRMHalfKg).max() ?? 0
            let prevBestWeight = matching.map(\.maxWeightHalfKg).max() ?? 0
            if prevBestOneRM > 0 && (summary.bestOneRM > prevBestOneRM || summary.maxWeight > prevBestWeight) {
                broken.append(PRBreakthrough(
                    exerciseID: exerciseID,
                    exerciseName: summary.name,
                    previousWeightHalfKg: prevBestWeight,
                    newWeightHalfKg: summary.maxWeight,
                    previousOneRMHalfKg: prevBestOneRM,
                    newOneRMHalfKg: summary.bestOneRM
                ))
            }
        }
        return broken
    }

    public static func detectNewPRs(in completed: CompletedWorkout, priorWorkouts: [CompletedWorkout]) -> [String] {
        detectPRBreakthroughs(in: completed, priorWorkouts: priorWorkouts).map(\.exerciseName)
    }
}
