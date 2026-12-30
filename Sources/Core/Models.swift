import Foundation

public struct Day: Codable, Hashable, Comparable, Identifiable, Sendable {
    private let key: String
    public let year: Int
    public let month: Int
    public let dayNumber: Int
    public var id: String { key }

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return cal
    }

    public init(_ date: Date = Date(), zone: TimeZone = .current) {
        var cal = Self.utcCalendar
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        let y = c.year ?? 2026
        let m = c.month ?? 1
        let d = c.day ?? 1
        year = y
        month = m
        dayNumber = d
        key = String(format: "%04d-%02d-%02d", y, m, d)
    }

    public init?(_ key: String) {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == 3, (1900...9999).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]),
              let date = Self.utcCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else {
            return nil
        }
        let check = Self(date, zone: Self.utcCalendar.timeZone)
        guard check.key == key else { return nil }
        self.key = key
        self.year = parts[0]
        self.month = parts[1]
        self.dayNumber = parts[2]
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let parsed = Self(raw) else { throw GymF1reError.invalidData }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(key)
    }

    public var dateComponents: DateComponents {
        DateComponents(year: year, month: month, day: dayNumber)
    }

    private var utcDate: Date {
        Self.utcCalendar.date(from: dateComponents) ?? Date(timeIntervalSince1970: 0)
    }

    public func adding(_ days: Int) -> Day {
        let shifted = Self.utcCalendar.date(byAdding: .day, value: days, to: utcDate) ?? utcDate
        return Self(shifted, zone: Self.utcCalendar.timeZone)
    }

    public func days(since earlier: Day) -> Int {
        Self.utcCalendar.dateComponents([.day], from: earlier.utcDate, to: utcDate).day ?? 0
    }

    /// 0 = Monday ... 6 = Sunday
    public var weekday: Int { (Self.utcCalendar.component(.weekday, from: utcDate) + 5) % 7 }
    public var monday: Day { adding(-weekday) }
    public var short: String { String(format: "%02d/%02d", month, dayNumber) }
    public var weekdayTitle: String { ["周一", "周二", "周三", "周四", "周五", "周六", "周日"][weekday] }
    public var weekdayShort: String { ["一", "二", "三", "四", "五", "六", "日"][weekday] }

    public static func < (lhs: Day, rhs: Day) -> Bool { lhs.key < rhs.key }
}

public enum GymF1reError: LocalizedError, Equatable {
    case invalidData
    case unsupportedBackup
    case fileTooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidData: "数据格式无效，未更改本地记录。"
        case .unsupportedBackup: "不支持的备份文件格式。"
        case .fileTooLarge: "数据文件超出大小限制。"
        }
    }
}

public enum AppThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, dark, light
    public var id: Self { self }
    public var title: String {
        switch self {
        case .system: "跟随系统"
        case .dark: "深色余燃"
        case .light: "浅色暖纸"
        }
    }
}

public enum WorkoutSessionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard
    case express
    case boost
    public var id: Self { self }

    public var shortTitle: String {
        switch self {
        case .standard: "标准"
        case .express: "极速"
        case .boost: "拉满"
        }
    }
}

public enum ScheduleMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case rollingThreeOnOneOff = "rolling-3-1"
    case weeklySixDay = "weekly-6-1"
    public var id: Self { self }
    public var title: String {
        switch self {
        case .rollingThreeOnOneOff: "三练一休（推荐）"
        case .weeklySixDay: "固定周排期"
        }
    }
    public var subtitle: String {
        switch self {
        case .rollingThreeOnOneOff: "完成胸→背→肩 3 练后自动休息 1 天，漏练自动顺延不跳肌群"
        case .weeklySixDay: "周一至周日固定安排，周四休息"
        }
    }
}

public enum MuscleGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    case chest = "胸"
    case back = "背"
    case shoulders = "肩"
    case triceps = "三头"
    case biceps = "二头"
    case abs = "腹"
    case warmup = "热身"

    public var id: String { rawValue }
    public var title: String { rawValue }
    public var englishTag: String {
        switch self {
        case .chest: "CHEST"
        case .back: "BACK"
        case .shoulders: "DELTS"
        case .triceps: "TRICEPS"
        case .biceps: "BICEPS"
        case .abs: "CORE"
        case .warmup: "WARMUP"
        }
    }

    public static func fromChinese(_ raw: String) -> MuscleGroup {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "热身", "激活", "拉伸": return .warmup
        default: return MuscleGroup(rawValue: name) ?? .chest
        }
    }
}

public enum ExerciseDifficulty: String, Codable, Equatable, CaseIterable, Sendable {
    case beginner, intermediate, advanced

    public var title: String {
        switch self {
        case .beginner: "入门"
        case .intermediate: "进阶"
        case .advanced: "高阶"
        }
    }
}

public enum ExerciseLoadMode: String, Codable, Equatable, Sendable {
    case external
    case bodyweight
}

public enum ExerciseStatus: String, Codable, Equatable, Sendable {
    case active
    case deprecated
}

public struct VolumeContribution: Codable, Equatable, Sendable {
    public let bucket: String
    public let weight: Double
    public let isDirect: Bool

    public init(bucket: String, weight: Double, isDirect: Bool) {
        self.bucket = bucket
        self.weight = weight
        self.isDirect = isDirect
    }
}

public struct ExerciseDefinition: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let muscle: MuscleGroup
    public let secondaryMuscles: [MuscleGroup]
    public let equipment: [String]
    public let role: String
    public let movementPattern: String
    public let loadMode: ExerciseLoadMode
    public let weightStepHalfKg: Int
    public let defaultRestSeconds: Int
    public let technique: String
    public let recordingRule: String
    public let alternativeIDs: [String]
    public let volumeContributions: [VolumeContribution]
    public let sourceURL: URL?
    public let status: ExerciseStatus
    public let subRegion: String
    public let aliases: [String]
    public let setupSteps: [String]
    public let commonMistakes: [String]
    public let unilateral: Bool
    public let difficulty: ExerciseDifficulty
    public let warmupForMuscles: [MuscleGroup]
    public let tags: [String]

    public init(
        id: String,
        name: String,
        muscle: MuscleGroup,
        secondaryMuscles: [MuscleGroup] = [],
        equipment: [String] = [],
        role: String,
        movementPattern: String = "general",
        loadMode: ExerciseLoadMode? = nil,
        weightStepHalfKg: Int? = nil,
        defaultRestSeconds: Int,
        technique: String,
        recordingRule: String,
        alternativeIDs: [String] = [],
        volumeContributions: [VolumeContribution]? = nil,
        sourceURL: URL? = nil,
        status: ExerciseStatus = .active,
        subRegion: String = "",
        aliases: [String] = [],
        setupSteps: [String] = [],
        commonMistakes: [String] = [],
        unilateral: Bool = false,
        difficulty: ExerciseDifficulty = .intermediate,
        warmupForMuscles: [MuscleGroup] = [],
        tags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.muscle = muscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.role = role
        self.movementPattern = movementPattern
        self.loadMode = loadMode ?? (muscle == .abs ? .bodyweight : .external)
        self.weightStepHalfKg = max(1, weightStepHalfKg ?? (role == "单关节孤立" ? 2 : 5))
        self.defaultRestSeconds = defaultRestSeconds
        self.technique = technique
        self.recordingRule = recordingRule
        self.alternativeIDs = alternativeIDs
        self.volumeContributions = volumeContributions ?? (muscle == .warmup ? [] : [VolumeContribution(bucket: muscle.title, weight: 1.0, isDirect: true)])
        self.sourceURL = sourceURL
        self.status = status
        self.subRegion = subRegion
        self.aliases = aliases
        self.setupSteps = setupSteps
        self.commonMistakes = commonMistakes
        self.unilateral = unilateral
        self.difficulty = difficulty
        self.warmupForMuscles = warmupForMuscles
        self.tags = tags
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, muscle, secondaryMuscles, equipment, role, movementPattern
        case loadMode, weightStepHalfKg, defaultRestSeconds, technique, recordingRule
        case alternativeIDs, volumeContributions, sourceURL, videoURL, status
        case subRegion, aliases, setupSteps, commonMistakes, unilateral, difficulty, warmupForMuscles, tags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        let name = try c.decode(String.self, forKey: .name)
        let muscle = try c.decode(MuscleGroup.self, forKey: .muscle)
        let secondaryMuscles = try c.decodeIfPresent([MuscleGroup].self, forKey: .secondaryMuscles) ?? []
        let equipment = try c.decodeIfPresent([String].self, forKey: .equipment) ?? []
        let role = try c.decode(String.self, forKey: .role)
        let movementPattern = try c.decodeIfPresent(String.self, forKey: .movementPattern) ?? "general"
        let loadMode = try c.decodeIfPresent(ExerciseLoadMode.self, forKey: .loadMode) ?? (muscle == .abs ? .bodyweight : .external)
        let weightStepHalfKg = try c.decodeIfPresent(Int.self, forKey: .weightStepHalfKg) ?? (role == "单关节孤立" ? 2 : 5)
        let defaultRestSeconds = try c.decode(Int.self, forKey: .defaultRestSeconds)
        let technique = try c.decode(String.self, forKey: .technique)
        let recordingRule = try c.decode(String.self, forKey: .recordingRule)
        let alternativeIDs = try c.decodeIfPresent([String].self, forKey: .alternativeIDs) ?? []
        let volumeContributions = try c.decodeIfPresent([VolumeContribution].self, forKey: .volumeContributions)
        let rawURL = try c.decodeIfPresent(String.self, forKey: .sourceURL)
            ?? c.decodeIfPresent(String.self, forKey: .videoURL)
        let sourceURL = rawURL.flatMap { $0.isEmpty ? nil : URL(string: $0) }
        let status = try c.decodeIfPresent(ExerciseStatus.self, forKey: .status) ?? .active

        self.init(
            id: id,
            name: name,
            muscle: muscle,
            secondaryMuscles: secondaryMuscles,
            equipment: equipment,
            role: role,
            movementPattern: movementPattern,
            loadMode: loadMode,
            weightStepHalfKg: weightStepHalfKg,
            defaultRestSeconds: defaultRestSeconds,
            technique: technique,
            recordingRule: recordingRule,
            alternativeIDs: alternativeIDs,
            volumeContributions: volumeContributions,
            sourceURL: sourceURL,
            status: status,
            subRegion: try c.decodeIfPresent(String.self, forKey: .subRegion) ?? "",
            aliases: try c.decodeIfPresent([String].self, forKey: .aliases) ?? [],
            setupSteps: try c.decodeIfPresent([String].self, forKey: .setupSteps) ?? [],
            commonMistakes: try c.decodeIfPresent([String].self, forKey: .commonMistakes) ?? [],
            unilateral: try c.decodeIfPresent(Bool.self, forKey: .unilateral) ?? false,
            difficulty: try c.decodeIfPresent(ExerciseDifficulty.self, forKey: .difficulty) ?? .intermediate,
            warmupForMuscles: try c.decodeIfPresent([MuscleGroup].self, forKey: .warmupForMuscles) ?? [],
            tags: try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(muscle, forKey: .muscle)
        try c.encode(secondaryMuscles, forKey: .secondaryMuscles)
        try c.encode(equipment, forKey: .equipment)
        try c.encode(role, forKey: .role)
        try c.encode(movementPattern, forKey: .movementPattern)
        try c.encode(loadMode, forKey: .loadMode)
        try c.encode(weightStepHalfKg, forKey: .weightStepHalfKg)
        try c.encode(defaultRestSeconds, forKey: .defaultRestSeconds)
        try c.encode(technique, forKey: .technique)
        try c.encode(recordingRule, forKey: .recordingRule)
        try c.encode(alternativeIDs, forKey: .alternativeIDs)
        try c.encode(volumeContributions, forKey: .volumeContributions)
        try c.encodeIfPresent(sourceURL?.absoluteString, forKey: .sourceURL)
        try c.encode(status, forKey: .status)
        try c.encode(subRegion, forKey: .subRegion)
        try c.encode(aliases, forKey: .aliases)
        try c.encode(setupSteps, forKey: .setupSteps)
        try c.encode(commonMistakes, forKey: .commonMistakes)
        try c.encode(unilateral, forKey: .unilateral)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encode(warmupForMuscles, forKey: .warmupForMuscles)
        try c.encode(tags, forKey: .tags)
    }

    public var isBodyweight: Bool { loadMode == .bodyweight }
    public var isWarmup: Bool { muscle == .warmup }
    public var isTimedHold: Bool {
        !isWarmup && (recordingRule.contains("坚持秒数") || recordingRule.contains("保持秒数") || name.contains("平板支撑"))
    }
    public var targetUnitLabel: String { isTimedHold ? "秒" : "次" }
    public var equipmentSummary: String { equipment.isEmpty ? "通用器械" : equipment.joined(separator: " · ") }
    public var videoURL: URL? { sourceURL }
}

public struct PlannedExercise: Codable, Identifiable, Equatable, Sendable {
    public let exerciseID: String
    public let canonicalExerciseID: String
    public let sets: Int
    public let reps: Int
    public let restSeconds: Int
    public let rirNote: String
    public var id: String { exerciseID }
    public var isOverridden: Bool { exerciseID != canonicalExerciseID }

    public init(
        exerciseID: String,
        canonicalExerciseID: String? = nil,
        sets: Int,
        reps: Int,
        restSeconds: Int,
        rirNote: String
    ) {
        self.exerciseID = exerciseID
        self.canonicalExerciseID = canonicalExerciseID ?? exerciseID
        self.sets = sets
        self.reps = reps
        self.restSeconds = restSeconds
        self.rirNote = rirNote
    }

    private enum CodingKeys: String, CodingKey {
        case exerciseID, canonicalExerciseID, sets, reps, restSeconds, rirNote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let eid = try c.decode(String.self, forKey: .exerciseID)
        self.exerciseID = eid
        self.canonicalExerciseID = try c.decodeIfPresent(String.self, forKey: .canonicalExerciseID) ?? eid
        self.sets = try c.decode(Int.self, forKey: .sets)
        self.reps = try c.decode(Int.self, forKey: .reps)
        self.restSeconds = try c.decode(Int.self, forKey: .restSeconds)
        self.rirNote = try c.decode(String.self, forKey: .rirNote)
    }
}

public struct WorkoutTemplate: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let track: String
    public let phaseIndex: Int
    public let focusMuscles: [MuscleGroup]
    public let exercises: [PlannedExercise]

    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }
    public var estimatedMinutes: Int {
        let totalSecs = exercises.reduce(0) { $0 + $1.sets * ($1.restSeconds + 45) }
        return max(25, Int((Double(totalSecs) / 60.0).rounded()))
    }

    /// Canonical phase-independent track slot identifier (e.g. `"p3-chest-b"` -> `"chest-b"`).
    public static func trackSlotKey(from templateID: String) -> String {
        let chars = Array(templateID)
        if chars.count > 3, chars[0] == "p", ("1"..."9").contains(chars[1]), chars[2] == "-" {
            return String(chars.dropFirst(3))
        }
        return templateID
    }

    public var trackSlotKey: String { Self.trackSlotKey(from: id) }

    public static func overrideKey(trackSlotKey: String, canonicalExerciseID: String) -> String {
        "\(trackSlotKey)::\(canonicalExerciseID)"
    }

    public func overrideKey(for canonicalExerciseID: String) -> String {
        Self.overrideKey(trackSlotKey: trackSlotKey, canonicalExerciseID: canonicalExerciseID)
    }

    /// Applies user exercise swap overrides safely with fixed-point conflict elimination so
    /// chained swaps or rollbacks can never produce duplicate or deprecated exercises.
    public func applyingOverrides(_ overrides: [String: String]?, catalog: ExerciseCatalog = .bundled) -> WorkoutTemplate {
        guard let overrides, !overrides.isEmpty else { return self }

        var activeOverrides: [Int: ExerciseDefinition] = [:]
        for (idx, planned) in exercises.enumerated() {
            let key = overrideKey(for: planned.canonicalExerciseID)
            if let targetID = overrides[key],
               targetID != planned.exerciseID,
               let def = catalog.exercise(targetID),
               def.status == .active {
                activeOverrides[idx] = def
            }
        }

        guard !activeOverrides.isEmpty else { return self }

        // Fixed-point conflict elimination: drop any override whose target collides with an
        // un-overridden slot or with an earlier accepted override, repeating until zero duplicates remain.
        var changed = true
        while changed {
            changed = false
            var unoverriddenIDs = Set<String>()
            for (idx, planned) in exercises.enumerated() where activeOverrides[idx] == nil {
                unoverriddenIDs.insert(planned.exerciseID)
            }

            // First reject overrides that collide with any un-overridden slot
            for idx in activeOverrides.keys.sorted() {
                if let def = activeOverrides[idx], unoverriddenIDs.contains(def.id) {
                    activeOverrides.removeValue(forKey: idx)
                    changed = true
                }
            }

            // Next reject later overrides that collide with an earlier override's target
            var seenTargets = Set<String>()
            for idx in activeOverrides.keys.sorted() {
                if let def = activeOverrides[idx], !seenTargets.insert(def.id).inserted {
                    activeOverrides.removeValue(forKey: idx)
                    changed = true
                }
            }
        }

        guard !activeOverrides.isEmpty else { return self }

        let resolved: [PlannedExercise] = exercises.enumerated().map { idx, planned in
            guard let def = activeOverrides[idx] else { return planned }
            let previousWasTimed = catalog.exercise(planned.exerciseID)?.isTimedHold ?? false
            let adaptedReps: Int = {
                if def.isTimedHold && !previousWasTimed {
                    return max(planned.reps, 45)
                }
                if !def.isTimedHold && previousWasTimed {
                    return 15
                }
                return planned.reps
            }()
            return PlannedExercise(
                exerciseID: def.id,
                canonicalExerciseID: planned.canonicalExerciseID,
                sets: planned.sets,
                reps: adaptedReps,
                restSeconds: max(45, min(180, def.defaultRestSeconds)),
                rirNote: planned.rirNote
            )
        }

        return WorkoutTemplate(
            id: id,
            title: title,
            subtitle: subtitle,
            track: track,
            phaseIndex: phaseIndex,
            focusMuscles: focusMuscles,
            exercises: resolved
        )
    }

    /// Identifies canonical exercise IDs trimmed in Express (~30m) mode while preserving primary compound, arms, and abs.
    public func trimmedCanonicalIDs(for mode: WorkoutSessionMode, catalog: ExerciseCatalog = .bundled) -> Set<String> {
        guard mode == .express, exercises.count >= 5 else { return [] }
        let primaryMuscle = focusMuscles.first
        if let primaryMuscle,
           let trimIdx = exercises.indices.reversed().first(where: { idx in
               idx >= 2 && catalog.exercise(exercises[idx].exerciseID)?.muscle == primaryMuscle
           }) {
            return [exercises[trimIdx].canonicalExerciseID]
        }
        if let fallbackIdx = exercises.indices.reversed().first(where: { idx in
            idx >= 1 && catalog.exercise(exercises[idx].exerciseID)?.muscle != .abs
        }) {
            return [exercises[fallbackIdx].canonicalExerciseID]
        }
        return []
    }

    /// Produces the executable template for Standard, 30-Min Express, or +1 Set Boost mode.
    public func applying(mode: WorkoutSessionMode, catalog: ExerciseCatalog = .bundled) -> WorkoutTemplate {
        switch mode {
        case .standard:
            return self
        case .express:
            let trimmed = trimmedCanonicalIDs(for: .express, catalog: catalog)
            let adapted: [PlannedExercise] = exercises.compactMap { planned in
                guard !trimmed.contains(planned.canonicalExerciseID) else { return nil }
                let isAbs = catalog.exercise(planned.exerciseID)?.muscle == .abs
                let targetSets = isAbs ? planned.sets : min(planned.sets, 3)
                return PlannedExercise(
                    exerciseID: planned.exerciseID,
                    canonicalExerciseID: planned.canonicalExerciseID,
                    sets: max(3, targetSets),
                    reps: planned.reps,
                    restSeconds: planned.restSeconds,
                    rirNote: planned.rirNote
                )
            }
            return WorkoutTemplate(
                id: id,
                title: title,
                subtitle: subtitle,
                track: track,
                phaseIndex: phaseIndex,
                focusMuscles: focusMuscles,
                exercises: adapted.isEmpty ? exercises : adapted
            )
        case .boost:
            guard !exercises.isEmpty else { return self }
            let boosted: [PlannedExercise] = exercises.enumerated().map { idx, planned in
                guard idx == 0 else { return planned }
                return PlannedExercise(
                    exerciseID: planned.exerciseID,
                    canonicalExerciseID: planned.canonicalExerciseID,
                    sets: min(6, planned.sets + 1),
                    reps: planned.reps,
                    restSeconds: planned.restSeconds,
                    rirNote: planned.rirNote
                )
            }
            return WorkoutTemplate(
                id: id,
                title: title,
                subtitle: subtitle,
                track: track,
                phaseIndex: phaseIndex,
                focusMuscles: focusMuscles,
                exercises: boosted
            )
        }
    }
}

public struct SetEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var index: Int
    /// Integer half-kilogram units (e.g. 85 == 42.5 kg) for exact lossless math.
    public var weightHalfKg: Int
    public var reps: Int
    public var isWarmup: Bool
    public var isCompleted: Bool

    public init(id: UUID = UUID(), index: Int, weightHalfKg: Int, reps: Int,
                isWarmup: Bool = false, isCompleted: Bool = false) {
        self.id = id
        self.index = index
        self.weightHalfKg = max(0, min(1000, weightHalfKg))
        self.reps = max(1, min(100, reps))
        self.isWarmup = isWarmup
        self.isCompleted = isCompleted
    }

    public var tonnageHalfKg: Int { isWarmup ? 0 : weightHalfKg * reps }

    public var estimatedOneRMHalfKg: Int {
        guard !isWarmup, weightHalfKg > 0, reps > 0 else { return 0 }
        return Int((Double(weightHalfKg) * (1.0 + Double(reps) / 30.0)).rounded())
    }
}

public enum WeightFormatter {
    public static func string(fromHalfKg value: Int) -> String {
        value.isMultiple(of: 2) ? "\(value / 2)" : "\(value / 2).5"
    }

    public static func kgString(fromHalfKg value: Int) -> String {
        string(fromHalfKg: value) + " kg"
    }

    public static func tonnageString(fromHalfKg halfKg: Int) -> String {
        let kg = Double(halfKg) / 2.0
        if kg >= 1000 {
            return String(format: "%.2f 吨", kg / 1000.0)
        }
        if abs(kg - kg.rounded()) < 0.05 {
            return "\(Int(kg.rounded())) kg"
        }
        return String(format: "%.1f kg", kg)
    }

    public static func restLabel(_ seconds: Int) -> String {
        seconds >= 120 && seconds.isMultiple(of: 60) ? "\(seconds / 60) 分" : "\(seconds)s"
    }
}

public struct ExerciseLog: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var exerciseID: String
    public var canonicalExerciseID: String?
    public var exerciseName: String
    public var muscle: MuscleGroup
    public var targetSets: Int
    public var targetReps: Int
    public var restSeconds: Int
    public var sets: [SetEntry]

    public init(id: UUID = UUID(), exerciseID: String, canonicalExerciseID: String? = nil, exerciseName: String, muscle: MuscleGroup,
                targetSets: Int, targetReps: Int, restSeconds: Int, sets: [SetEntry]) {
        self.id = id
        self.exerciseID = exerciseID
        self.canonicalExerciseID = canonicalExerciseID
        self.exerciseName = exerciseName
        self.muscle = muscle
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.restSeconds = restSeconds
        self.sets = sets
    }

    public var completedWorkingSets: [SetEntry] {
        muscle == .warmup ? [] : sets.filter { $0.isCompleted && !$0.isWarmup }
    }

    /// All completed sets including warmup sets (for UI progress & rest timer display only; excluded from tonnage/PR).
    public var completedAnySetsCount: Int {
        sets.filter(\.isCompleted).count
    }

    public var totalTonnageHalfKg: Int {
        completedWorkingSets.reduce(0) { $0 + $1.tonnageHalfKg }
    }

    public var maxWeightHalfKg: Int {
        completedWorkingSets.map(\.weightHalfKg).max() ?? 0
    }

    public var bestEstimatedOneRMHalfKg: Int {
        completedWorkingSets.map(\.estimatedOneRMHalfKg).max() ?? 0
    }

    public func workingOrdinal(at setIndex: Int) -> Int? {
        guard sets.indices.contains(setIndex) else { return nil }
        if muscle == .warmup { return setIndex + 1 }
        guard !sets[setIndex].isWarmup else { return nil }
        var ord = 0
        for idx in 0...setIndex where !sets[idx].isWarmup {
            ord += 1
        }
        return ord
    }

    public func setShortBadge(at setIndex: Int) -> String {
        guard sets.indices.contains(setIndex) else { return "\(setIndex + 1)" }
        if muscle != .warmup && sets[setIndex].isWarmup { return "W" }
        return "\(workingOrdinal(at: setIndex) ?? (setIndex + 1))"
    }

    public func setDisplayLabel(at setIndex: Int) -> String {
        guard sets.indices.contains(setIndex) else { return "第 \(setIndex + 1) 组" }
        if muscle == .warmup { return "热身第 \(setIndex + 1) 组" }
        if sets[setIndex].isWarmup { return "热身组 W" }
        return "第 \(workingOrdinal(at: setIndex) ?? (setIndex + 1)) 组"
    }

    public func completedWorkingSet(forWorkingOrdinal ordinal: Int) -> SetEntry? {
        guard muscle != .warmup, ordinal >= 1 else { return nil }
        var currentOrdinal = 0
        for set in sets where !set.isWarmup {
            currentOrdinal += 1
            if currentOrdinal == ordinal {
                return set.isCompleted ? set : nil
            }
        }
        return nil
    }
}

public struct ActiveWorkout: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var day: Day
    public var templateID: String
    public var title: String
    public var subtitle: String
    public var phaseIndex: Int
    public var startedAt: Date
    public var exercises: [ExerciseLog]
    var previousCompletion: CompletedWorkout?

    var displayTitle: String { ScientificProgram.dayTitle(templateID: templateID, fallback: title) }

    public init(id: UUID = UUID(), day: Day, templateID: String, title: String, subtitle: String,
                phaseIndex: Int, startedAt: Date = Date(), exercises: [ExerciseLog]) {
        self.id = id
        self.day = day
        self.templateID = templateID
        self.title = title
        self.subtitle = subtitle
        self.phaseIndex = phaseIndex
        self.startedAt = startedAt
        self.exercises = exercises
    }

    public var totalTargetSets: Int { exercises.filter { $0.muscle != .warmup }.reduce(0) { $0 + $1.sets.filter { !$0.isWarmup }.count } }
    public var completedSetsCount: Int { exercises.reduce(0) { $0 + $1.completedWorkingSets.count } }
    public var totalTonnageHalfKg: Int { exercises.reduce(0) { $0 + $1.totalTonnageHalfKg } }
    public var progress: Double {
        guard totalTargetSets > 0 else { return 0 }
        return min(1, Double(completedSetsCount) / Double(totalTargetSets))
    }
}

public struct CompletedWorkout: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var day: Day
    public var templateID: String
    public var title: String
    public var phaseIndex: Int
    public var startedAt: Date
    public var finishedAt: Date
    public var exercises: [ExerciseLog]
    public var isPartial: Bool

    var displayTitle: String { ScientificProgram.dayTitle(templateID: templateID, fallback: title) }

    public init(id: UUID = UUID(), day: Day, templateID: String, title: String, phaseIndex: Int,
                startedAt: Date, finishedAt: Date, exercises: [ExerciseLog], isPartial: Bool) {
        self.id = id
        self.day = day
        self.templateID = templateID
        self.title = title
        self.phaseIndex = phaseIndex
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.exercises = exercises
        self.isPartial = isPartial
    }

    public var durationSeconds: Int { max(60, Int(finishedAt.timeIntervalSince(startedAt))) }
    public var totalCompletedSets: Int { exercises.reduce(0) { $0 + $1.completedWorkingSets.count } }
    public var totalTonnageHalfKg: Int { exercises.reduce(0) { $0 + $1.totalTonnageHalfKg } }
    public var muscles: [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        return exercises.map(\.muscle).filter { seen.insert($0).inserted }
    }
}

public struct SupplementItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var dosageHint: String
    public var isEnabled: Bool
    public var sortOrder: Int

    public init(id: String, name: String, dosageHint: String = "", isEnabled: Bool = true, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.dosageHint = dosageHint
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
    }

    public static let starter: [SupplementItem] = [
        SupplementItem(id: "creatine", name: "肌酸", dosageHint: "训练日 5g", isEnabled: true, sortOrder: 0),
        SupplementItem(id: "protein-powder", name: "蛋白粉", dosageHint: "练后 1 勺", isEnabled: true, sortOrder: 1),
        SupplementItem(id: "rice-cereal", name: "米糊", dosageHint: "练前/后快碳", isEnabled: true, sortOrder: 2),
    ]
}

public struct SupplementLog: Codable, Identifiable, Equatable, Sendable {
    public var id: String { "\(day.id)::\(itemID)" }
    public var day: Day
    public var itemID: String
    public var itemName: String
    public var takenAt: Date

    public init(day: Day, itemID: String, itemName: String, takenAt: Date = Date()) {
        self.day = day
        self.itemID = itemID
        self.itemName = itemName
        self.takenAt = takenAt
    }
}

public struct UserPreferences: Codable, Equatable, Sendable {
    public var themeMode: AppThemeMode = .dark
    public var scheduleMode: ScheduleMode = .rollingThreeOnOneOff
    public var autoStartRestTimer: Bool = true
    public var videoMutedByDefault: Bool = true
    public var reminderEnabled: Bool = false
    public var reminderHour: Int = 19
    public var reminderMinute: Int = 0
    public var wifiOnlyAutoDownload: Bool = true
    public var autoPrepareTodayVideos: Bool = true
    public var favoriteExerciseIDs: [String] = []

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case themeMode, scheduleMode, autoStartRestTimer, videoMutedByDefault
        case reminderEnabled, reminderHour, reminderMinute
        case wifiOnlyAutoDownload, autoPrepareTodayVideos, favoriteExerciseIDs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        themeMode = try c.decodeIfPresent(AppThemeMode.self, forKey: .themeMode) ?? .dark
        scheduleMode = try c.decodeIfPresent(ScheduleMode.self, forKey: .scheduleMode) ?? .rollingThreeOnOneOff
        autoStartRestTimer = try c.decodeIfPresent(Bool.self, forKey: .autoStartRestTimer) ?? true
        videoMutedByDefault = try c.decodeIfPresent(Bool.self, forKey: .videoMutedByDefault) ?? true
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 19
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 0
        wifiOnlyAutoDownload = try c.decodeIfPresent(Bool.self, forKey: .wifiOnlyAutoDownload) ?? true
        autoPrepareTodayVideos = try c.decodeIfPresent(Bool.self, forKey: .autoPrepareTodayVideos) ?? true
        favoriteExerciseIDs = try c.decodeIfPresent([String].self, forKey: .favoriteExerciseIDs) ?? []
    }
}

public struct GymF1reDatabase: Codable, Equatable, Sendable {
    public static let formatName = "gymf1re-backup"
    public static let currentVersion = 1
    public static let maxBytes = 16 * 1024 * 1024
    public static let maxExerciseNoteLength = 80

    public var format: String
    public var version: Int
    public var started: Day
    public var workouts: [CompletedWorkout]
    public var activeWorkout: ActiveWorkout?
    public var temporaryRestDays: Set<Day>?
    public var exerciseNotes: [String: String]?
    public var exerciseOverrides: [String: String]?
    public var supplements: [SupplementItem]
    public var supplementLogs: [SupplementLog]
    public var preferences: UserPreferences

    public init(started: Day = Day(), workouts: [CompletedWorkout] = [], activeWorkout: ActiveWorkout? = nil,
                exerciseNotes: [String: String]? = nil, exerciseOverrides: [String: String]? = nil,
                supplements: [SupplementItem] = SupplementItem.starter, supplementLogs: [SupplementLog] = [],
                preferences: UserPreferences = UserPreferences()) {
        self.format = Self.formatName
        self.version = Self.currentVersion
        self.started = started
        self.workouts = workouts
        self.activeWorkout = activeWorkout
        self.exerciseNotes = exerciseNotes
        self.exerciseOverrides = exerciseOverrides
        self.supplements = supplements
        self.supplementLogs = supplementLogs
        self.preferences = preferences
    }

    public func note(for exerciseID: String) -> String {
        exerciseNotes?[exerciseID] ?? ""
    }

    public func overriddenExerciseID(trackSlotKey: String, canonicalExerciseID: String) -> String? {
        exerciseOverrides?[WorkoutTemplate.overrideKey(trackSlotKey: trackSlotKey, canonicalExerciseID: canonicalExerciseID)]
    }

    public func isTemporaryRest(_ day: Day) -> Bool {
        temporaryRestDays?.contains(day) == true && activeWorkout?.day != day && !workouts.contains { $0.day == day }
    }

    public func encoded(pretty: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        let bytes = try encoder.encode(self)
        guard bytes.count <= Self.maxBytes else { throw GymF1reError.fileTooLarge }
        return bytes
    }

    public static func decode(_ bytes: Data) throws -> GymF1reDatabase {
        guard bytes.count <= Self.maxBytes else { throw GymF1reError.fileTooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let db = try decoder.decode(GymF1reDatabase.self, from: bytes)
        guard db.format == Self.formatName else { throw GymF1reError.unsupportedBackup }
        return db
    }
}
