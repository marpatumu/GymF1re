import Foundation

public enum ScientificProgram {
    public static let programTitle = "\(AppBrand.name) · 科学周期 A/B"

    /// Seed exercises loaded from bundled data-driven `ExerciseCatalog.json`.
    public static var exercises: [ExerciseDefinition] {
        ExerciseCatalog.bundled.exercises
    }

    public static var exerciseByID: [String: ExerciseDefinition] {
        ExerciseCatalog.bundled.exerciseByID
    }

    public static func exercise(_ id: String) -> ExerciseDefinition? {
        ExerciseCatalog.bundled.exercise(id)
    }

    public static func alternatives(for exerciseID: String) -> [ExerciseDefinition] {
        ExerciseCatalog.bundled.alternatives(for: exerciseID)
    }

    public static let requiredTemplateExerciseIDs: Set<String> = Set(
        mesocycleTemplates.flatMap { $0.exercises.map(\.exerciseID) }
    )

    static func dayTitle(templateID: String, fallback: String) -> String {
        mesocycleTemplates.first { $0.id == templateID }?.title ?? fallback
    }

    /// 24 structured workout templates = 4 mesocycle phases × 6 distinct A/B workouts (32-day rolling 3-on-1-off mesocycle).
    /// Thin-muscular (薄肌) split: Chest+Triceps+Abs -> Back+Biceps+Abs -> Shoulders+Abs -> Rest.
    /// Every exercise in every phase (including P4 Deload) has >= 3 sets; P4 deloads by trimming auxiliary isolations and load.
    public static let mesocycleTemplates: [WorkoutTemplate] = {
        let rirNotes = ["RIR 3 · 蓄力基线", "RIR 2 · 稳步进阶", "RIR 1 · 峰值张力", "RIR 3–4 · 减载 10–15%"]

        func plannedList(_ specs: [(String, [Int], Int, Int)], phase p: Int, rir: String) -> [PlannedExercise] {
            specs.compactMap { id, setsByPhase, reps, rest in
                let s = setsByPhase[p]
                guard s >= 3 else { return nil }
                return PlannedExercise(exerciseID: id, sets: s, reps: reps, restSeconds: rest, rirNote: rir)
            }
        }

        var all: [WorkoutTemplate] = []
        for p in 0..<4 {
            let rir = rirNotes[p]
            let isDeload = (p == 3)

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-chest-a",
                title: "练胸日",
                subtitle: "中上胸卧推 · 三头长头 · 负重上腹",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: [.chest, .triceps, .abs],
                exercises: plannedList([
                    ("chest-barbell-flat-press", [3, 4, 4, 3], 8, 150),
                    ("chest-dumbbell-incline-press", [3, 3, 4, 3], 10, 120),
                    ("chest-pec-deck-fly", [3, 3, 3, 0], 12, 90),
                    ("triceps-overhead-rope-extension", [3, 4, 4, 3], 12, 75),
                    ("abs-kneeling-cable-crunch", [3, 3, 3, 3], 15, 75),
                ], phase: p, rir: rir)
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-back-a",
                title: "练背日",
                subtitle: isDeload ? "引体宽度 · 中背 · 二头长头" : "引体宽度 · 中背 · 二头长头 · 下腹",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: isDeload ? [.back, .biceps] : [.back, .biceps, .abs],
                exercises: plannedList([
                    ("back-wide-pullup", [3, 4, 4, 3], 8, 150),
                    ("back-t-bar-row", [3, 3, 4, 3], 10, 120),
                    ("back-straight-arm-pulldown", [3, 3, 3, 0], 15, 75),
                    ("biceps-incline-dumbbell-curl", [3, 4, 4, 3], 12, 75),
                    ("abs-supine-leg-raise", [3, 3, 3, 0], 15, 60),
                ], phase: p, rir: rir)
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-shoulder-a",
                title: "练肩日",
                subtitle: "直角肩三维 · 悬垂下腹",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: [.shoulders, .abs],
                exercises: plannedList([
                    ("shoulder-seated-dumbbell-press", [3, 3, 4, 3], 10, 120),
                    ("shoulder-dumbbell-lateral-raise", [3, 4, 4, 3], 15, 75),
                    ("shoulder-reverse-pec-deck", [3, 3, 4, 3], 15, 75),
                    ("abs-hanging-leg-raise", [3, 3, 3, 3], 12, 75),
                ], phase: p, rir: rir)
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-chest-b",
                title: "练胸日",
                subtitle: isDeload ? "上斜卧推 · 三头下压" : "上斜主推 · 下胸沿 · 三头 · 核心",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: isDeload ? [.chest, .triceps] : [.chest, .triceps, .abs],
                exercises: plannedList([
                    ("chest-smith-incline-press", [3, 4, 4, 3], 8, 150),
                    ("chest-dumbbell-flat-press", [3, 3, 4, 0], 10, 120),
                    ("chest-high-cable-fly", [3, 3, 3, 0], 15, 75),
                    ("triceps-rope-pushdown", [3, 4, 4, 3], 12, 75),
                    ("abs-ab-wheel-rollout", [3, 3, 3, 0], 12, 75),
                ], phase: p, rir: rir)
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-back-b",
                title: "练背日",
                subtitle: isDeload ? "高位下拉 · 下背阔 · 二头肌峰" : "高位下拉 · 下背阔 · 二头肌峰 · 上腹",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: isDeload ? [.back, .biceps] : [.back, .biceps, .abs],
                exercises: plannedList([
                    ("back-pronated-wide-lat-pulldown", [3, 4, 4, 3], 10, 120),
                    ("back-single-arm-dumbbell-row", [3, 3, 4, 3], 10, 90),
                    ("back-single-arm-cable-pulldown", [3, 3, 3, 0], 12, 90),
                    ("biceps-preacher-curl", [3, 4, 4, 3], 12, 90),
                    ("abs-knee-reach-crunch", [3, 3, 3, 0], 20, 60),
                ], phase: p, rir: rir)
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-shoulder-b",
                title: "练肩日",
                subtitle: "中束双曲线 · 后束肩袖 · 侧腹",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: [.shoulders, .abs],
                exercises: plannedList([
                    ("shoulder-single-cable-lateral-raise", [3, 4, 4, 3], 12, 75),
                    ("shoulder-cable-y-raise", [3, 3, 4, 0], 15, 75),
                    ("shoulder-standing-rope-face-pull", [3, 3, 4, 3], 15, 75),
                    ("abs-bicycle-crunch", [3, 3, 3, 3], 20, 60),
                ], phase: p, rir: rir)
            ))
        }
        return all
    }()

    public static func templates(forPhase phase: Int) -> [WorkoutTemplate] {
        let clamped = min(3, max(0, phase))
        return mesocycleTemplates.filter { $0.phaseIndex == clamped }
    }

    public static func template(at index: Int) -> WorkoutTemplate {
        let count = mesocycleTemplates.count
        let wrapped = ((index % count) + count) % count
        return mesocycleTemplates[wrapped]
    }
}
