import Foundation

public struct ImportSummary: Equatable, Sendable {
    public let sourceLabel: String
    public let importedWorkouts: Int
    public let skippedWorkouts: Int
    public let importedSupplements: Int
}

/// Imports either a native GymF1re backup JSON or a legacy "训记" (xunji-training v1-v5) backup JSON losslessly.
public enum BackupImporter {
    public static func merge(bytes: Data, into database: inout GymF1reDatabase) throws -> ImportSummary {
        guard bytes.count <= GymF1reDatabase.maxBytes else { throw GymF1reError.fileTooLarge }

        if let native = try? GymF1reDatabase.decode(bytes) {
            return mergeNative(native, into: &database)
        }
        if let legacy = try? decodeLegacyXunJi(bytes) {
            return mergeLegacy(legacy, into: &database)
        }
        throw GymF1reError.unsupportedBackup
    }

    private static func mergeNative(_ incoming: GymF1reDatabase, into db: inout GymF1reDatabase) -> ImportSummary {
        var existingDays = Set(db.workouts.map(\.day))
        if let active = db.activeWorkout { existingDays.insert(active.day) }
        var addedW = 0
        var skippedW = 0
        var savedWorkouts = incoming.workouts
        if let original = incoming.activeWorkout?.previousCompletion { savedWorkouts.append(original) }
        for w in savedWorkouts {
            if !existingDays.insert(w.day).inserted {
                skippedW += 1
            } else {
                db.workouts.append(w)
                addedW += 1
            }
        }
        db.started = min(db.started, incoming.started)
        let restDays = (db.temporaryRestDays ?? []).union(incoming.temporaryRestDays ?? []).subtracting(existingDays)
        db.temporaryRestDays = restDays.isEmpty ? nil : restDays
        if let incomingNotes = incoming.exerciseNotes, !incomingNotes.isEmpty {
            var mergedNotes = db.exerciseNotes ?? [:]
            for (exerciseID, note) in incomingNotes {
                let clean = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(GymF1reDatabase.maxExerciseNoteLength))
                if !clean.isEmpty && (mergedNotes[exerciseID]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                    mergedNotes[exerciseID] = clean
                }
            }
            db.exerciseNotes = mergedNotes.isEmpty ? nil : mergedNotes
        }
        if let incomingOverrides = incoming.exerciseOverrides, !incomingOverrides.isEmpty {
            var mergedOverrides = db.exerciseOverrides ?? [:]
            for slotKey in incomingOverrides.keys.sorted() {
                guard let exerciseID = incomingOverrides[slotKey],
                      !slotKey.isEmpty, !exerciseID.isEmpty,
                      mergedOverrides[slotKey] == nil else { continue }
                let parts = slotKey.components(separatedBy: "::")
                if parts.count == 2,
                   !ScientificProgram.validatePermanentOverride(
                       trackSlotKey: parts[0],
                       canonicalExerciseID: parts[1],
                       replacementID: exerciseID,
                       existingOverrides: mergedOverrides
                   ) {
                    continue
                }
                mergedOverrides[slotKey] = exerciseID
            }
            db.exerciseOverrides = mergedOverrides.isEmpty ? nil : mergedOverrides
        }
        let existingSuppIDs = Set(db.supplements.map(\.id))
        for item in incoming.supplements where !existingSuppIDs.contains(item.id) {
            db.supplements.append(item)
        }
        let existingLogIDs = Set(db.supplementLogs.map(\.id))
        var addedS = 0
        for log in incoming.supplementLogs where !existingLogIDs.contains(log.id) {
            db.supplementLogs.append(log)
            addedS += 1
        }
        return ImportSummary(sourceLabel: "\(AppBrand.name) 备份", importedWorkouts: addedW, skippedWorkouts: skippedW, importedSupplements: addedS)
    }

    // MARK: - Legacy 训记 (xunji-training v1-v5) Support

    private struct LegacyFile: Decodable {
        let format: String
        let started: Day
        let records: [LegacyRecord]
        let supplements: LegacySupplements?
    }

    private struct LegacyRecord: Decodable {
        let day: Day
        let status: String
        let actual: [LegacyActual]
    }

    private struct LegacyActual: Decodable {
        let exercise: LegacyExercise
        let halfKg: Int?
        let sets: Int?
        let reps: Int?
    }

    private struct LegacyExercise: Decodable {
        let id: String
        let name: String
        let muscle: String
        let sets: Int
        let reps: Int
    }

    private struct LegacySupplements: Decodable {
        let items: [LegacySuppItem]
        let entries: [LegacySuppEntry]
    }

    private struct LegacySuppItem: Decodable {
        let id: String
        let name: String
        let enabled: Bool
        let sortOrder: Int
    }

    private struct LegacySuppEntry: Decodable {
        let day: Day
        let itemID: String
        let itemName: String
        let status: String
    }

    private static func decodeLegacyXunJi(_ bytes: Data) throws -> LegacyFile {
        let file = try JSONDecoder().decode(LegacyFile.self, from: bytes)
        guard file.format == "xunji-training" else { throw GymF1reError.unsupportedBackup }
        return file
    }

    private static func mergeLegacy(_ legacy: LegacyFile, into db: inout GymF1reDatabase) -> ImportSummary {
        var existingDays = Set(db.workouts.map(\.day))
        if let active = db.activeWorkout { existingDays.insert(active.day) }
        var addedW = 0
        var skippedW = 0

        for rec in legacy.records where rec.status != "missed" {
            if !existingDays.insert(rec.day).inserted {
                skippedW += 1
                continue
            }
            db.temporaryRestDays?.remove(rec.day)
            let logs: [ExerciseLog] = rec.actual.map { act in
                let muscle = MuscleGroup.fromChinese(act.exercise.muscle)
                let setCount = max(1, act.sets ?? act.exercise.sets)
                let repCount = max(1, act.reps ?? act.exercise.reps)
                let weight = act.halfKg ?? 0
                let entries = (1...setCount).map { idx in
                    SetEntry(index: idx, weightHalfKg: weight, reps: repCount, isWarmup: muscle == .warmup, isCompleted: true)
                }
                let def = ScientificProgram.exercise(act.exercise.id)
                return ExerciseLog(
                    exerciseID: act.exercise.id,
                    exerciseName: act.exercise.name,
                    muscle: muscle,
                    targetSets: act.exercise.sets,
                    targetReps: act.exercise.reps,
                    restSeconds: def?.defaultRestSeconds ?? 90,
                    sets: entries
                )
            }
            let title = Array(Set(logs.map(\.muscle.title))).joined(separator: " · ")
            let finished = Date()
            let workout = CompletedWorkout(
                day: rec.day,
                templateID: "legacy-\(rec.day.id)",
                title: title.isEmpty ? "导入训练" : title,
                phaseIndex: 0,
                startedAt: finished.addingTimeInterval(-2700),
                finishedAt: finished,
                exercises: logs,
                isPartial: rec.status == "partial"
            )
            db.workouts.append(workout)
            addedW += 1
        }

        db.started = min(db.started, legacy.started)
        var addedS = 0
        if let supps = legacy.supplements {
            let existingIDs = Set(db.supplements.map(\.id))
            for item in supps.items where !existingIDs.contains(item.id) {
                db.supplements.append(SupplementItem(id: item.id, name: item.name, isEnabled: item.enabled, sortOrder: item.sortOrder))
            }
            let existingLogIDs = Set(db.supplementLogs.map(\.id))
            for entry in supps.entries where entry.status == "taken" {
                let log = SupplementLog(day: entry.day, itemID: entry.itemID, itemName: entry.itemName)
                if !existingLogIDs.contains(log.id) {
                    db.supplementLogs.append(log)
                    addedS += 1
                }
            }
        }
        return ImportSummary(sourceLabel: "旧版训记备份", importedWorkouts: addedW, skippedWorkouts: skippedW, importedSupplements: addedS)
    }
}
