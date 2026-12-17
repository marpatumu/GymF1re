import Foundation

public enum SharePosterStyle: String, CaseIterable, Identifiable, Sendable {
    case titan
    case noir
    case club
    case summit
    case atlas
    case dusk

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .titan: "液钛"
        case .noir: "暗房"
        case .club: "火苗社"
        case .summit: "远山"
        case .atlas: "肌理"
        case .dusk: "晚风"
        }
    }

    public var artAssetName: String { rawValue }
}

public enum ShareAtlasFocus: String, Equatable, Sendable {
    case shoulder
    case chest
    case back
    case legs
    case arms
    case other
}

public struct SharePosterExercise: Equatable, Sendable {
    public let name: String
    public let sets: Int
    public let muscle: MuscleGroup?
    public let isSummary: Bool

    public init(name: String, sets: Int, muscle: MuscleGroup? = nil, isSummary: Bool = false) {
        self.name = name
        self.sets = sets
        self.muscle = muscle
        self.isSummary = isSummary
    }
}

public struct SharePosterRecord: Equatable, Sendable {
    public let title: String
    public let english: String
    public let dateISO: String
    public let exercises: [SharePosterExercise]
    public let showDetails: Bool

    public init(
        title: String,
        english: String? = nil,
        dateISO: String,
        exercises: [SharePosterExercise],
        showDetails: Bool = true
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmedTitle.isEmpty ? "训练日" : trimmedTitle
        let cleaned = exercises.compactMap { item -> SharePosterExercise? in
            let n = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty, item.sets >= 1 else { return nil }
            return SharePosterExercise(name: n, sets: item.sets, muscle: item.muscle, isSummary: item.isSummary)
        }
        self.exercises = cleaned
        let trimmedEnglish = english?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.english = trimmedEnglish.isEmpty ? Self.defaultEnglishTitle(for: self.title, exercises: cleaned) : trimmedEnglish
        self.dateISO = dateISO
        self.showDetails = showDetails
    }

    public init(workout: CompletedWorkout, showDetails: Bool = true) {
        var working = workout.exercises.compactMap { log -> SharePosterExercise? in
            let done = log.completedWorkingSets.count
            guard done > 0 else { return nil }
            return SharePosterExercise(name: log.exerciseName, sets: done, muscle: log.muscle)
        }
        if working.isEmpty {
            working = workout.exercises.compactMap { log -> SharePosterExercise? in
                let done = log.completedAnySetsCount
                guard done > 0 else { return nil }
                return SharePosterExercise(name: log.exerciseName, sets: done, muscle: log.muscle)
            }
        }
        self.init(
            title: workout.displayTitle,
            english: nil,
            dateISO: workout.day.id,
            exercises: working,
            showDetails: showDetails
        )
    }

    public var totalExercises: Int { exercises.count }
    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    public var dateDot: String {
        dateISO.replacingOccurrences(of: "-", with: ".")
    }

    public var dateComponents: (year: Int, month: Int, day: Int) {
        let parts = dateISO.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return (2026, 1, 1) }
        return (parts[0], parts[1], parts[2])
    }

    public var weekdayEnglish: String {
        if let d = Day(dateISO) {
            let names = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
            return names[d.weekday]
        }
        return "MON"
    }

    public var chineseDate: String {
        let c = dateComponents
        return "\(Self.cnYear(c.year))年\(Self.cnCount(c.month))月\(Self.cnCount(c.day))日"
    }

    public var noirMasthead: String {
        let upper = english.uppercased()
        return upper == "SHOULDER DAY" ? "SHOULDERS" : upper
    }

    public var duskLetteringAssetName: String? {
        switch title {
        case "练肩日": "lettering"
        case "练胸日": "lettering-chest"
        case "练背日": "lettering-back"
        default: nil
        }
    }

    public var atlasFocus: ShareAtlasFocus {
        Self.resolveAtlasFocus(title: title, exercises: exercises)
    }

    public func visibleExercises(maxRows: Int = 8) -> [SharePosterExercise] {
        guard maxRows >= 2, exercises.count > maxRows else { return exercises }
        let kept = Array(exercises.prefix(maxRows - 1))
        let overflow = exercises.dropFirst(maxRows - 1)
        let remSets = overflow.reduce(0) { $0 + $1.sets }
        return kept + [
            SharePosterExercise(
                name: "另 \(overflow.count) 个动作",
                sets: remSets,
                muscle: nil,
                isSummary: true
            )
        ]
    }

    public func suggestedFilename(style: SharePosterStyle) -> String {
        "\(dateISO)_\(title)_\(style.title).png"
    }

    public static func defaultEnglishTitle(for title: String, exercises: [SharePosterExercise]) -> String {
        let map: [String: String] = [
            "练肩日": "Shoulder Day",
            "练胸日": "Chest Day",
            "练背日": "Back Day",
            "练腿日": "Leg Day",
            "练臀日": "Glute Day",
            "手臂日": "Arm Day",
            "练臂日": "Arm Day",
            "练腹日": "Core Day",
            "核心日": "Core Day",
            "全身训练": "Full Body",
            "有氧日": "Cardio Day",
            "上肢日": "Upper Body",
            "下肢日": "Lower Body",
        ]
        if let exact = map[title] { return exact }

        // Title keyword match before muscle fallback
        switch resolveAtlasFocus(title: title, exercises: exercises) {
        case .shoulder: return "Shoulder Day"
        case .chest: return "Chest Day"
        case .back: return "Back Day"
        case .legs: return "Leg Day"
        case .arms: return "Arm Day"
        case .other:
            let nonWarmup = exercises.compactMap(\.muscle).filter { $0 != .warmup }
            if !nonWarmup.isEmpty && nonWarmup.allSatisfy({ $0 == .abs }) {
                return "Core Day"
            }
            return "Training Day"
        }
    }

    public static func resolveAtlasFocus(title: String, exercises: [SharePosterExercise]) -> ShareAtlasFocus {
        var titleMatches: [ShareAtlasFocus] = []
        if title.contains("肩") { titleMatches.append(.shoulder) }
        if title.contains("胸") { titleMatches.append(.chest) }
        if title.contains("背") { titleMatches.append(.back) }
        if title.contains("腿") || title.contains("下肢") { titleMatches.append(.legs) }
        if title.contains("手臂") || title.contains("练臂") || title.contains("二头")
            || title.contains("三头") || title.contains("臂日") {
            titleMatches.append(.arms)
        }
        if titleMatches.count == 1 { return titleMatches[0] }
        if titleMatches.count > 1 { return .other }

        // Fallback to actual exercised primary muscles (excluding warmup & abs)
        var muscleMatches: [ShareAtlasFocus] = []
        var seen = Set<ShareAtlasFocus>()
        for ex in exercises {
            guard let m = ex.muscle else { continue }
            let mapped: ShareAtlasFocus? = switch m {
            case .shoulders: .shoulder
            case .chest: .chest
            case .back: .back
            case .biceps, .triceps: .arms
            case .abs, .warmup: nil
            }
            if let mapped, seen.insert(mapped).inserted {
                muscleMatches.append(mapped)
            }
        }
        return muscleMatches.count == 1 ? muscleMatches[0] : .other
    }

    private static let cnDigits = Array("〇一二三四五六七八九")

    public static func cnYear(_ year: Int) -> String {
        String(year).map { ch -> String in
            if let d = ch.wholeNumberValue, d >= 0, d < 10 {
                return String(cnDigits[d])
            }
            return String(ch)
        }.joined()
    }

    public static func cnCount(_ value: Int) -> String {
        let n = max(0, value)
        if n < 10 { return String(cnDigits[n]) }
        if n < 100 {
            let tens = n / 10
            let ones = n % 10
            let prefix = tens == 1 ? "" : String(cnDigits[tens])
            let suffix = ones == 0 ? "" : String(cnDigits[ones])
            return prefix + "十" + suffix
        }
        if n < 1000 {
            let hundreds = n / 100
            let rem = n % 100
            let head = "\(cnDigits[hundreds])百"
            if rem == 0 { return head }
            if rem < 10 { return head + "零" + String(cnDigits[rem]) }
            let tens = rem / 10
            let ones = rem % 10
            let tail = ones == 0 ? "" : String(cnDigits[ones])
            return head + "\(cnDigits[tens])十" + tail
        }
        return String(n)
    }
}

// MARK: - Adaptive List & Grid Metrics (1080 × 1440 Design Space)

public struct ShareRowMetrics: Equatable, Sendable {
    public let centerY: Double
    public let gap: Double
    public let scale: Double

    public init(centerY: Double, gap: Double, scale: Double) {
        self.centerY = centerY
        self.gap = gap
        self.scale = scale
    }

    public func rowY(index: Int, count: Int) -> Double {
        centerY + (Double(index) - Double(count - 1) / 2.0) * gap
    }
}

public struct ShareGridMetrics: Equatable, Sendable {
    public let centerY: Double
    public let dy: Double
    public let scale: Double

    public init(centerY: Double, dy: Double, scale: Double) {
        self.centerY = centerY
        self.dy = dy
        self.scale = scale
    }

    public func cellPosition(index: Int, count: Int) -> (col: Double, y: Double) {
        let ny = max(1, (count + 1) / 2)
        let row = index / 2
        let col = index % 2
        let resolvedCol: Double = (row == ny - 1 && count % 2 == 1) ? 0.5 : Double(col)
        let y = centerY + (Double(row) - Double(ny - 1) / 2.0) * dy
        return (resolvedCol, y)
    }
}

public enum SharePosterLayout {
    public static func titanRows(visibleCount: Int) -> ShareRowMetrics {
        let n = max(1, visibleCount)
        if n <= 4 { return ShareRowMetrics(centerY: 1269, gap: 65, scale: 1.0) }
        // Clean region below plate shadow: top divider y=1136 .. bottom edge y=1408 (272pt)
        let span = 272.0
        let gap = span / Double(n)
        let scale = min(1.0, gap / 62.0)
        return ShareRowMetrics(centerY: 1136.0 + span / 2.0, gap: gap, scale: scale)
    }

    public static func noirRows(visibleCount: Int) -> ShareRowMetrics {
        let n = max(1, visibleCount)
        if n <= 4 { return ShareRowMetrics(centerY: 1202, gap: 89, scale: 1.0) }
        // Aligns top rule y=1024 with title & bottom rule y=1380 with stat labels (356pt)
        let span = 356.0
        let gap = span / Double(n)
        let scale = min(1.0, gap / 76.0)
        return ShareRowMetrics(centerY: 1202, gap: gap, scale: scale)
    }

    public static func clubRows(visibleCount: Int) -> ShareRowMetrics {
        let n = max(1, visibleCount)
        if n <= 4 { return ShareRowMetrics(centerY: 1203, gap: 83, scale: 1.0) }
        // Between banner rule y=1010 and bottom frame rule y=1391 (clean inner 336pt)
        let span = 336.0
        let gap = span / Double(n)
        let scale = min(1.0, gap / 76.0)
        return ShareRowMetrics(centerY: 1202, gap: gap, scale: scale)
    }

    public static func atlasRows(visibleCount: Int) -> ShareRowMetrics {
        let n = max(1, visibleCount)
        let start = 949.0
        let end = 1376.0
        let gh = min(111.0, (end - start) / Double(n))
        let scale = n <= 4 ? 1.0 : min(1.0, gh / 84.0)
        return ShareRowMetrics(centerY: (start + end) / 2.0, gap: gh, scale: scale)
    }

    public static func summitGrid(visibleCount: Int) -> ShareGridMetrics {
        let n = max(1, visibleCount)
        if n <= 4 { return ShareGridMetrics(centerY: 1285, dy: 72, scale: 1.0) }
        let rows = (n + 1) / 2
        if rows == 3 {
            return ShareGridMetrics(centerY: 1282, dy: 50, scale: 27.0 / 33.0)
        }
        return ShareGridMetrics(centerY: 1282, dy: 39, scale: 23.0 / 33.0)
    }

    public static func duskGrid(visibleCount: Int) -> ShareGridMetrics {
        let n = max(1, visibleCount)
        if n <= 4 { return ShareGridMetrics(centerY: 1243, dy: 84, scale: 1.0) }
        let rows = (n + 1) / 2
        if rows == 3 {
            return ShareGridMetrics(centerY: 1228, dy: 58, scale: 29.0 / 35.0)
        }
        return ShareGridMetrics(centerY: 1222, dy: 45, scale: 24.0 / 35.0)
    }
}
