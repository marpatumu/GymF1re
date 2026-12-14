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
    public static let mesocycleTemplates: [WorkoutTemplate] = {
        let rirNotes = ["RIR 3 · 蓄力基线", "RIR 2 · 稳步进阶", "RIR 1 · 峰值张力", "RIR 3–4 · 主动减载"]
        var all: [WorkoutTemplate] = []
        for p in 0..<4 {
            let rir = rirNotes[p]
            let absA1 = (p == 0 || p == 2) ? "abs-knee-reach-crunch" : "abs-hammer-crunch"

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-chest-a",
                title: "练胸日",
                subtitle: "胸 · 三头 · 上腹",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: [.chest, .triceps, .abs],
                exercises: [
                    PlannedExercise(exerciseID: "chest-smith-flat-press", sets: [3, 4, 4, 2][p], reps: 8, restSeconds: 150, rirNote: rir),
                    PlannedExercise(exerciseID: "chest-dumbbell-incline-press", sets: [3, 3, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "chest-pec-deck-fly", sets: [2, 3, 3, 2][p], reps: 12, restSeconds: 90, rirNote: rir),
                    PlannedExercise(exerciseID: "triceps-rope-pushdown", sets: [3, 3, 4, 2][p], reps: 12, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: absA1, sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 60, rirNote: rir),
                ]
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-back-a",
                title: "练背日",
                subtitle: "背 · 二头 · 腹斜",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: [.back, .biceps, .abs],
                exercises: [
                    PlannedExercise(exerciseID: "back-pronated-wide-lat-pulldown", sets: [3, 4, 4, 2][p], reps: 8, restSeconds: 150, rirNote: rir),
                    PlannedExercise(exerciseID: "back-neutral-close-cable-row", sets: [3, 3, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "back-straight-arm-pulldown", sets: [2, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "biceps-seated-dumbbell-curl", sets: [3, 3, 4, 2][p], reps: 12, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "abs-alternating-heel-touch", sets: [2, 3, 3, 2][p], reps: 20, restSeconds: 60, rirNote: rir),
                ]
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-shoulder-a",
                title: "练肩日",
                subtitle: "肩 · 核心",
                track: "A 轨",
                phaseIndex: p,
                focusMuscles: [.shoulders, .abs],
                exercises: [
                    PlannedExercise(exerciseID: "shoulder-seated-dumbbell-press", sets: [3, 4, 4, 2][p], reps: 8, restSeconds: 150, rirNote: rir),
                    PlannedExercise(exerciseID: "shoulder-dumbbell-lateral-raise", sets: [3, 4, 4, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "shoulder-reverse-pec-deck", sets: [3, 3, 4, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "abs-seated-v-crunch", sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 60, rirNote: rir),
                ]
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-chest-b",
                title: "练胸日",
                subtitle: "胸 · 三头长头 · 下腹",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: [.chest, .triceps, .abs],
                exercises: [
                    PlannedExercise(exerciseID: "chest-machine-incline-press", sets: [3, 3, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "chest-dumbbell-flat-press", sets: [3, 3, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "chest-high-cable-fly", sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "triceps-single-cable-kickback", sets: [3, 3, 4, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "abs-supine-leg-raise", sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 60, rirNote: rir),
                ]
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-back-b",
                title: "练背日",
                subtitle: "背 · 后束 · 肱肌 · 腹斜",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: [.back, .shoulders, .biceps, .abs],
                exercises: [
                    PlannedExercise(exerciseID: "back-pronated-cable-row", sets: [3, 4, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "back-neutral-close-lat-pulldown", sets: [3, 3, 4, 2][p], reps: 10, restSeconds: 120, rirNote: rir),
                    PlannedExercise(exerciseID: "shoulder-standing-rope-face-pull", sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "biceps-standing-rope-hammer-curl", sets: [3, 3, 4, 2][p], reps: 12, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "abs-bicycle-crunch", sets: [2, 3, 3, 2][p], reps: 20, restSeconds: 60, rirNote: rir),
                ]
            ))

            all.append(WorkoutTemplate(
                id: "p\(p + 1)-shoulder-b",
                title: "练肩日",
                subtitle: "中束长短位 · 肩袖 · 二三头",
                track: "B 轨",
                phaseIndex: p,
                focusMuscles: [.shoulders, .biceps, .triceps],
                exercises: [
                    PlannedExercise(exerciseID: "shoulder-single-cable-lateral-raise", sets: [3, 4, 4, 2][p], reps: 12, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "shoulder-dumbbell-lateral-raise", sets: [2, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "shoulder-standing-rope-face-pull", sets: [3, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "biceps-seated-dumbbell-curl", sets: [2, 3, 3, 2][p], reps: 12, restSeconds: 75, rirNote: rir),
                    PlannedExercise(exerciseID: "triceps-rope-pushdown", sets: [2, 3, 3, 2][p], reps: 15, restSeconds: 75, rirNote: rir),
                ]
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
