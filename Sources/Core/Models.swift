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
        case .dark: "深色曜石"
        case .light: "浅色珠光"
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
        }
    }

    public static func fromChinese(_ raw: String) -> MuscleGroup {
        MuscleGroup(rawValue: raw) ?? .chest
    }
}

public struct ExerciseDefinition: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let muscle: MuscleGroup
    public let role: String
    public let defaultRestSeconds: Int
    public let technique: String
    public let recordingRule: String
    public let videoURL: URL

    public init(id: String, name: String, muscle: MuscleGroup, role: String,
                defaultRestSeconds: Int, technique: String, recordingRule: String, videoURL: URL) {
        self.id = id
        self.name = name
        self.muscle = muscle
        self.role = role
        self.defaultRestSeconds = defaultRestSeconds
        self.technique = technique
        self.recordingRule = recordingRule
        self.videoURL = videoURL
    }

    public var isBodyweight: Bool { muscle == .abs }
    public var weightStepHalfKg: Int { role == "单关节孤立" ? 2 : 5 } // 1 kg or 2.5 kg
}

public struct PlannedExercise: Codable, Identifiable, Equatable, Sendable {
    public let exerciseID: String
    public let sets: Int
    public let reps: Int
    public let restSeconds: Int
    public let rirNote: String
    public var id: String { exerciseID }

    public init(exerciseID: String, sets: Int, reps: Int, restSeconds: Int, rirNote: String) {
        self.exerciseID = exerciseID
        self.sets = sets
        self.reps = reps
        self.restSeconds = restSeconds
        self.rirNote = rirNote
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
    public var exerciseName: String
    public var muscle: MuscleGroup
    public var targetSets: Int
    public var targetReps: Int
    public var restSeconds: Int
    public var sets: [SetEntry]

    public init(id: UUID = UUID(), exerciseID: String, exerciseName: String, muscle: MuscleGroup,
                targetSets: Int, targetReps: Int, restSeconds: Int, sets: [SetEntry]) {
        self.id = id
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.muscle = muscle
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.restSeconds = restSeconds
        self.sets = sets
    }

    public var completedWorkingSets: [SetEntry] {
        sets.filter { $0.isCompleted && !$0.isWarmup }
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

    public var totalTargetSets: Int { exercises.reduce(0) { $0 + $1.sets.filter { !$0.isWarmup }.count } }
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

    public init() {}
}

public struct GymF1reDatabase: Codable, Equatable, Sendable {
    public static let formatName = "gymf1re-backup"
    public static let currentVersion = 1
    public static let maxBytes = 16 * 1024 * 1024

    public var format: String
    public var version: Int
    public var started: Day
    public var workouts: [CompletedWorkout]
    public var activeWorkout: ActiveWorkout?
    public var temporaryRestDays: Set<Day>?
    public var supplements: [SupplementItem]
    public var supplementLogs: [SupplementLog]
    public var preferences: UserPreferences

    public init(started: Day = Day(), workouts: [CompletedWorkout] = [], activeWorkout: ActiveWorkout? = nil,
                supplements: [SupplementItem] = SupplementItem.starter, supplementLogs: [SupplementLog] = [],
                preferences: UserPreferences = UserPreferences()) {
        self.format = Self.formatName
        self.version = Self.currentVersion
        self.started = started
        self.workouts = workouts
        self.activeWorkout = activeWorkout
        self.supplements = supplements
        self.supplementLogs = supplementLogs
        self.preferences = preferences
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
