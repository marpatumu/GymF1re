import Foundation

public enum CatalogValidationError: LocalizedError, Equatable {
    case unsupportedFormat(String)
    case unsupportedSchemaVersion(Int)
    case emptyExercises
    case duplicateExerciseID(String)
    case missingRequiredTemplateExercise(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let fmt): "动作库格式不支持：\(fmt)"
        case .unsupportedSchemaVersion(let v): "动作库版本 v\(v) 超出当前 App 支持范围，请更新 App。"
        case .emptyExercises: "动作库为空，已保留上一版有效清单。"
        case .duplicateExerciseID(let id): "动作库包含重复动作 ID：\(id)"
        case .missingRequiredTemplateExercise(let id): "新动作库缺少当前训练计划必需动作：\(id)"
        }
    }
}

public struct ExerciseCatalogDocument: Codable, Equatable, Sendable {
    public static let expectedFormat = "gymf1re-exercise-catalog"
    public static let maxSupportedSchemaVersion = 2

    public let format: String
    public let schemaVersion: Int
    public let contentVersion: Int
    public let minAppVersion: String
    public let exercises: [ExerciseDefinition]

    public init(
        format: String = Self.expectedFormat,
        schemaVersion: Int = 1,
        contentVersion: Int = 1,
        minAppVersion: String = "1.5.0",
        exercises: [ExerciseDefinition]
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.contentVersion = contentVersion
        self.minAppVersion = minAppVersion
        self.exercises = exercises
    }

    public func validate(requiredExerciseIDs: Set<String> = []) throws {
        guard format == Self.expectedFormat else {
            throw CatalogValidationError.unsupportedFormat(format)
        }
        guard (1...Self.maxSupportedSchemaVersion).contains(schemaVersion) else {
            throw CatalogValidationError.unsupportedSchemaVersion(schemaVersion)
        }
        guard !exercises.isEmpty else {
            throw CatalogValidationError.emptyExercises
        }
        var seen = Set<String>()
        for ex in exercises {
            if !seen.insert(ex.id).inserted {
                throw CatalogValidationError.duplicateExerciseID(ex.id)
            }
        }
        for req in requiredExerciseIDs where !seen.contains(req) {
            throw CatalogValidationError.missingRequiredTemplateExercise(req)
        }
    }
}

/// Data-driven exercise repository supporting bundled seed + validated remote catalog + future custom overrides.
public struct ExerciseCatalog: Equatable, Sendable {
    public let contentVersion: Int
    public let exercises: [ExerciseDefinition]
    public let exerciseByID: [String: ExerciseDefinition]

    public init(exercises: [ExerciseDefinition], contentVersion: Int = 1) {
        self.contentVersion = contentVersion
        var ordered: [ExerciseDefinition] = []
        var map: [String: ExerciseDefinition] = [:]
        ordered.reserveCapacity(exercises.count)
        for ex in exercises {
            if map[ex.id] == nil {
                ordered.append(ex)
                map[ex.id] = ex
            } else {
                // Safe override without crashing on duplicate IDs
                if let idx = ordered.firstIndex(where: { $0.id == ex.id }) {
                    ordered[idx] = ex
                }
                map[ex.id] = ex
            }
        }
        self.exercises = ordered
        self.exerciseByID = map
    }

    public init(document: ExerciseCatalogDocument) {
        self.init(exercises: document.exercises, contentVersion: document.contentVersion)
    }

    public static let bundled: ExerciseCatalog = {
        if let loaded = loadFromBundle() {
            return loaded
        }
        return ExerciseCatalog(exercises: [])
    }()

    public static func loadFromBundle(bundle: Bundle? = nil) -> ExerciseCatalog? {
        var candidates: [Bundle] = []
        if let bundle { candidates.append(bundle) }
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif
        candidates.append(Bundle.main)

        for b in candidates {
            if let url = b.url(forResource: "ExerciseCatalog", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let doc = try? JSONDecoder().decode(ExerciseCatalogDocument.self, from: data),
               (try? doc.validate()) != nil {
                return ExerciseCatalog(document: doc)
            }
        }
        return nil
    }

    /// Merge base seed + validated remote overlay + user custom/override entries without losing immutable IDs.
    public func merging(overlay: ExerciseCatalogDocument, customExercises: [ExerciseDefinition] = []) -> ExerciseCatalog {
        var ordered = exercises
        var indexByID = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element.id, $0.offset) })

        for incoming in overlay.exercises {
            if let idx = indexByID[incoming.id] {
                ordered[idx] = incoming
            } else {
                indexByID[incoming.id] = ordered.count
                ordered.append(incoming)
            }
        }
        for custom in customExercises {
            if let idx = indexByID[custom.id] {
                ordered[idx] = custom
            } else {
                indexByID[custom.id] = ordered.count
                ordered.append(custom)
            }
        }
        return ExerciseCatalog(exercises: ordered, contentVersion: max(contentVersion, overlay.contentVersion))
    }

    public var activeExercises: [ExerciseDefinition] {
        exercises.filter { $0.status == .active }
    }

    public var allEquipments: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ex in activeExercises {
            for eq in ex.equipment where seen.insert(eq).inserted {
                result.append(eq)
            }
        }
        return result
    }

    public func exercise(_ id: String) -> ExerciseDefinition? {
        exerciseByID[id]
    }

    public func warmups(for muscle: MuscleGroup) -> [ExerciseDefinition] {
        warmups(for: [muscle])
    }

    public func warmups(for muscles: [MuscleGroup]) -> [ExerciseDefinition] {
        var uniqueMuscles: [MuscleGroup] = []
        for m in muscles where m != .warmup && !uniqueMuscles.contains(m) {
            uniqueMuscles.append(m)
        }
        guard !uniqueMuscles.isEmpty else { return [] }
        let candidates = activeExercises.filter(\.isWarmup)
        var seen = Set<String>()
        var ranked: [ExerciseDefinition] = []

        // First pass: guarantee balanced representation across all target muscles (up to 2 primary slots per muscle)
        let primaryQuota = uniqueMuscles.count > 1 ? 2 : Int.max
        for muscle in uniqueMuscles {
            var picked = 0
            for exercise in candidates where exercise.warmupForMuscles.contains(muscle) && seen.insert(exercise.id).inserted {
                ranked.append(exercise)
                picked += 1
                if picked >= primaryQuota { break }
            }
        }
        // Second pass: append remaining muscle-matched warmups in priority order
        for muscle in uniqueMuscles {
            for exercise in candidates where exercise.warmupForMuscles.contains(muscle) && seen.insert(exercise.id).inserted {
                ranked.append(exercise)
            }
        }
        return ranked + candidates.filter { $0.warmupForMuscles.isEmpty && seen.insert($0.id).inserted }
    }

    public func subRegions(for muscle: MuscleGroup) -> [String] {
        var seen = Set<String>()
        return exercises(in: muscle).map(\.subRegion).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    public func matchesSearch(_ def: ExerciseDefinition, query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return true }
        var fields = [def.name, def.subRegion, def.muscle.title, def.role]
        fields += def.aliases + def.equipment + def.tags
        fields += def.warmupForMuscles.map(\.title)
        return fields.contains { $0.localizedCaseInsensitiveContains(term) }
    }

    public func exercises(in muscle: MuscleGroup?, subRegion: String? = nil, equipment: String? = nil, query: String = "") -> [ExerciseDefinition] {
        activeExercises.filter { exercise in
            if let muscle, exercise.muscle != muscle { return false }
            if let subRegion, exercise.subRegion != subRegion { return false }
            if let equipment, !exercise.equipment.contains(equipment) { return false }
            return matchesSearch(exercise, query: query)
        }
    }

    /// Smart 3-tier alternatives:
    /// - Warmups: curated alternativeIDs -> same subRegion (matching movementPattern first) -> overlapping warmupForMuscles (general warmups only if still empty).
    /// - Training exercises: curated alternativeIDs -> same muscle + movementPattern + loadMode -> same muscle.
    public func alternatives(for exerciseID: String) -> [ExerciseDefinition] {
        guard let current = exerciseByID[exerciseID] else { return [] }
        var seen: Set<String> = [current.id]
        var ranked: [ExerciseDefinition] = []

        for altID in current.alternativeIDs {
            if let def = exerciseByID[altID], def.status == .active, seen.insert(def.id).inserted {
                ranked.append(def)
            }
        }

        if current.isWarmup {
            let activeWarmups = activeExercises.filter(\.isWarmup)
            if !current.subRegion.isEmpty {
                for def in activeWarmups where def.subRegion == current.subRegion && def.movementPattern == current.movementPattern && def.loadMode == current.loadMode {
                    if seen.insert(def.id).inserted { ranked.append(def) }
                }
                for def in activeWarmups where def.subRegion == current.subRegion {
                    if seen.insert(def.id).inserted { ranked.append(def) }
                }
            }
            if !current.warmupForMuscles.isEmpty {
                let targetSet = Set(current.warmupForMuscles)
                for def in activeWarmups where !targetSet.isDisjoint(with: def.warmupForMuscles) {
                    if seen.insert(def.id).inserted { ranked.append(def) }
                }
            }
            if ranked.isEmpty {
                for def in activeWarmups where def.warmupForMuscles.isEmpty {
                    if seen.insert(def.id).inserted { ranked.append(def) }
                }
            }
            if ranked.isEmpty && current.subRegion.isEmpty && current.warmupForMuscles.isEmpty {
                for def in activeWarmups {
                    if seen.insert(def.id).inserted { ranked.append(def) }
                }
            }
            return ranked
        }

        for def in activeExercises where def.muscle == current.muscle && def.movementPattern == current.movementPattern && def.loadMode == current.loadMode {
            if seen.insert(def.id).inserted { ranked.append(def) }
        }
        for def in activeExercises where def.muscle == current.muscle {
            if seen.insert(def.id).inserted { ranked.append(def) }
        }
        return ranked
    }
}

public extension MediaManifestIndex {
    /// Manifest entries whose exercises are currently active in `catalog`.
    func activeEntries(in catalog: ExerciseCatalog) -> [MediaManifestEntry] {
        let activeIDs = Set(catalog.activeExercises.map(\.id))
        return entries.filter { activeIDs.contains($0.exerciseID) }
    }

    /// Count of active exercises in `catalog` that have an associated video asset.
    func videoCount(in catalog: ExerciseCatalog) -> Int {
        activeEntries(in: catalog).filter { $0.video != nil }.count
    }

    /// Deduplicated total byte count of videos referenced by active exercises in `catalog`.
    func totalVideoBytes(in catalog: ExerciseCatalog) -> Int {
        var seen = Set<String>()
        return activeEntries(in: catalog).compactMap(\.video).reduce(0) { sum, file in
            seen.insert(file.sha256).inserted ? sum + file.byteCount : sum
        }
    }

    /// Set of video SHA-256 hashes referenced by active exercises in `catalog`.
    func activeVideoSHAs(in catalog: ExerciseCatalog) -> Set<String> {
        Set(activeEntries(in: catalog).compactMap { $0.video?.sha256 })
    }

    /// Set of poster SHA-256 hashes referenced by active exercises in `catalog`.
    func activePosterSHAs(in catalog: ExerciseCatalog) -> Set<String> {
        Set(activeEntries(in: catalog).compactMap { $0.poster?.sha256 })
    }
}
