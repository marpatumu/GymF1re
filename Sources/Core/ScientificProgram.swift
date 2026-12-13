import Foundation

public enum ScientificProgram {
    public static let programTitle = "\(AppBrand.name) · 科学周期 A/B"

    public static let exercises: [ExerciseDefinition] = [
        // Chest (6)
        ExerciseDefinition(
            id: "chest-smith-flat-press",
            name: "史密斯平板卧推",
            muscle: .chest,
            role: "复合主项",
            defaultRestSeconds: 150,
            technique: "设好凳位与安全限位，沉肩稳定，离心 2 秒可控下放至胸骨中段，爆发推起。",
            recordingRule: "记录两侧外加杠铃片合计（不含杆重）",
            videoURL: URL(string: "https://www.douyin.com/video/7667176928184454436")!
        ),
        ExerciseDefinition(
            id: "chest-dumbbell-incline-press",
            name: "上斜哑铃卧推",
            muscle: .chest,
            role: "复合辅助",
            defaultRestSeconds: 120,
            technique: "30° 上斜凳，肩胛微收贴凳，肘部内收 30°–45°，充分感受上胸深拉后平稳推起。",
            recordingRule: "哑铃记录单只重量",
            videoURL: URL(string: "https://www.douyin.com/video/7667176928184454436")!
        ),
        ExerciseDefinition(
            id: "chest-pec-deck-fly",
            name: "蝴蝶机夹胸",
            muscle: .chest,
            role: "单关节孤立",
            defaultRestSeconds: 90,
            technique: "调好座高使握把对准胸中段，微屈肘以大臂带动向中线夹合，顶峰停顿 1 秒慢放。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7640892819325930761")!
        ),
        ExerciseDefinition(
            id: "chest-machine-incline-press",
            name: "器械坐姿上斜推胸",
            muscle: .chest,
            role: "复合主项",
            defaultRestSeconds: 120,
            technique: "调好座高对齐上胸发力轨迹，背部紧贴靠垫，稳态轨道专注上胸收缩。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7640892819325930761")!
        ),
        ExerciseDefinition(
            id: "chest-dumbbell-flat-press",
            name: "哑铃平板卧推",
            muscle: .chest,
            role: "复合辅助",
            defaultRestSeconds: 120,
            technique: "核心收紧脚踩实，下放至胸肌充分拉长，保持手腕中立对齐前臂，控制节奏推起。",
            recordingRule: "哑铃记录单只重量",
            videoURL: URL(string: "https://www.douyin.com/video/7640892819325930761")!
        ),
        ExerciseDefinition(
            id: "chest-high-cable-fly",
            name: "高位绳索向下夹胸",
            muscle: .chest,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "高位滑轮前跨半步稳定躯干，沿斜下弧线向腹前夹合，全程保持绳索恒定张力。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7646413042896724473")!
        ),

        // Back (5)
        ExerciseDefinition(
            id: "back-pronated-wide-lat-pulldown",
            name: "宽距正握高位下拉",
            muscle: .back,
            role: "复合主项",
            defaultRestSeconds: 150,
            technique: "正握略宽于肩，先下沉肩胛再以手肘向下带动拉至上胸，顶峰微停避免后仰借力。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7671541012209406373")!
        ),
        ExerciseDefinition(
            id: "back-neutral-close-cable-row",
            name: "窄距对握坐姿绳索划船",
            muscle: .back,
            role: "复合辅助",
            defaultRestSeconds: 120,
            technique: "双脚踩稳脊柱中立，手肘贴身沿低位拉向肚脐，感受下背阔与中背挤压，离心慢放。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7671541012209406373")!
        ),
        ExerciseDefinition(
            id: "back-straight-arm-pulldown",
            name: "直臂绳索下压",
            muscle: .back,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "俯身微屈髋，肘部微屈锁定角度，以背阔肌带动横杆压向大腿前侧，减少二头代偿。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7671541012209406373")!
        ),
        ExerciseDefinition(
            id: "back-neutral-close-lat-pulldown",
            name: "窄距对握高位下拉",
            muscle: .back,
            role: "复合辅助",
            defaultRestSeconds: 120,
            technique: "对握窄把，肘部沿身前垂直向下拉至胸骨下缘，充分拉伸与收缩背阔肌下段。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7671541012209406373")!
        ),
        ExerciseDefinition(
            id: "back-pronated-cable-row",
            name: "正握坐姿绳索划船",
            muscle: .back,
            role: "复合主项",
            defaultRestSeconds: 120,
            technique: "正握把略高于肘拉向上腹与下胸之间，主动后缩肩胛主攻上背菱形肌与中斜方。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7600619216958695537")!
        ),

        // Shoulders (5)
        ExerciseDefinition(
            id: "shoulder-seated-dumbbell-press",
            name: "坐姿哑铃推肩",
            muscle: .shoulders,
            role: "复合主项",
            defaultRestSeconds: 150,
            technique: "高靠背坐稳核心收紧，大臂置于肩胛平面（略前倾约 30°），下放至耳侧垂直推起。",
            recordingRule: "哑铃记录单只重量",
            videoURL: URL(string: "https://www.douyin.com/video/7640800197064572005")!
        ),
        ExerciseDefinition(
            id: "shoulder-dumbbell-lateral-raise",
            name: "哑铃侧平举",
            muscle: .shoulders,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "躯干微前倾稳定，手肘引导向两侧斜前方抬至与肩同高，强化中束顶峰短缩位。",
            recordingRule: "哑铃记录单只重量",
            videoURL: URL(string: "https://www.douyin.com/video/7573393996026842431")!
        ),
        ExerciseDefinition(
            id: "shoulder-single-cable-lateral-raise",
            name: "单侧绳索侧平举",
            muscle: .shoulders,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "绳轮调至手腕高度，另一手扶架稳定，单侧平稳拉起并在底部保持中束拉长位张力。",
            recordingRule: "记录单侧标示负重（每侧完成目标次数）",
            videoURL: URL(string: "https://www.douyin.com/video/7573393996026842431")!
        ),
        ExerciseDefinition(
            id: "shoulder-reverse-pec-deck",
            name: "蝴蝶机反向飞鸟",
            muscle: .shoulders,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "胸贴靠垫沉肩不耸肩，大臂向两侧弧形展开孤立后束，避免肩胛过度夹背代偿。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7573393996026842431")!
        ),
        ExerciseDefinition(
            id: "shoulder-standing-rope-face-pull",
            name: "站姿绳索面拉",
            muscle: .shoulders,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "滑轮略高于胸，双手拉向额头两侧同时顺势外旋肩关节，强化后束与肩袖稳定。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7640800197064572005")!
        ),

        // Triceps (2)
        ExerciseDefinition(
            id: "triceps-rope-pushdown",
            name: "三头绳索下压",
            muscle: .triceps,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "大臂贴身固定不动，纯粹伸肘向下并略向两侧分开绳头，顶峰收紧离心慢放。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7637824322236662715")!
        ),
        ExerciseDefinition(
            id: "triceps-single-cable-kickback",
            name: "单臂绳索肩伸位臂屈伸",
            muscle: .triceps,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "俯身撑架使大臂稳固于身侧后方，伸肘至三头长头顶峰短缩并控制回放。",
            recordingRule: "记录单侧标示负重（每侧完成目标组次）",
            videoURL: URL(string: "https://www.douyin.com/video/7516507151537753344")!
        ),

        // Biceps (2)
        ExerciseDefinition(
            id: "biceps-seated-dumbbell-curl",
            name: "坐姿哑铃弯举",
            muscle: .biceps,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "坐稳沉肩固定上臂，旋后掌心向上平稳弯举并慢放 2 秒，禁止躯干前后借力。",
            recordingRule: "哑铃记录单只重量",
            videoURL: URL(string: "https://www.douyin.com/video/7516507151537753344")!
        ),
        ExerciseDefinition(
            id: "biceps-standing-rope-hammer-curl",
            name: "站姿绳索锤式弯举",
            muscle: .biceps,
            role: "单关节孤立",
            defaultRestSeconds: 75,
            technique: "对握绳把保持拳眼朝上，上臂贴近体侧稳定弯举，强化肱肌与肱桡肌厚度。",
            recordingRule: "按同一器械标示记录",
            videoURL: URL(string: "https://www.douyin.com/video/7641931461406248238")!
        ),

        // Abs (6)
        ExerciseDefinition(
            id: "abs-knee-reach-crunch",
            name: "摸膝卷腹",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "仰卧屈膝下腰贴地，吐气卷起胸椎使指尖滑向膝盖，顶端停顿 1 秒慢落。",
            recordingRule: "徒手动作外加重量记 0 kg",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
        ExerciseDefinition(
            id: "abs-hammer-crunch",
            name: "锤式卷腹",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "双手合握随上背卷起向前上方延伸，专注腹直肌上段收缩而非甩臂起坐。",
            recordingRule: "徒手动作外加重量记 0 kg",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
        ExerciseDefinition(
            id: "abs-alternating-heel-touch",
            name: "交替触踝",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "微卷上背离地，躯干侧屈交替轻触同侧脚踝，左右合计 20 次保持腹斜肌张力。",
            recordingRule: "徒手动作外加重量记 0 kg（每侧 10 次）",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
        ExerciseDefinition(
            id: "abs-seated-v-crunch",
            name: "坐姿 V 字卷腹",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "坐姿微后倾双手在后轻撑，吐气同步收膝卷胸形成 V 字挤压全腹，慢速伸展。",
            recordingRule: "徒手动作外加重量记 0 kg",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
        ExerciseDefinition(
            id: "abs-supine-leg-raise",
            name: "仰卧举腿",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "仰卧下背压实垫面，控制骨盆后倾卷起下腹抬腿，离心 2 秒缓降避免腰部反弓。",
            recordingRule: "徒手动作外加重量记 0 kg",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
        ExerciseDefinition(
            id: "abs-bicycle-crunch",
            name: "仰卧蹬车",
            muscle: .abs,
            role: "核心控制",
            defaultRestSeconds: 60,
            technique: "上身旋转配合对侧肘膝靠近，左右合计 20 次，慢速控制不拉拽颈部。",
            recordingRule: "徒手动作外加重量记 0 kg（每侧 10 次）",
            videoURL: URL(string: "https://www.douyin.com/video/7270744287271210255")!
        ),
    ]

    public static let exerciseByID: [String: ExerciseDefinition] = Dictionary(
        uniqueKeysWithValues: exercises.map { ($0.id, $0) }
    )

    public static func exercise(_ id: String) -> ExerciseDefinition? {
        exerciseByID[id]
    }

    public static func alternatives(for exerciseID: String) -> [ExerciseDefinition] {
        guard let current = exerciseByID[exerciseID] else { return [] }
        return exercises.filter { $0.muscle == current.muscle && $0.id != exerciseID }
    }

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
