import XCTest
@testable import GymF1reCore

final class GymF1reCoreTests: XCTestCase {
    func testExerciseCatalogAndTemplateIntegrity() {
        XCTAssertGreaterThanOrEqual(ScientificProgram.exercises.count, 26)
        XCTAssertEqual(ScientificProgram.requiredTemplateExerciseIDs.count, 28)
        XCTAssertEqual(Set(ScientificProgram.exercises.map(\.id)).count, ScientificProgram.exercises.count)
        XCTAssertEqual(ScientificProgram.mesocycleTemplates.count, 24)

        for phase in 0..<4 {
            let phaseTemplates = ScientificProgram.templates(forPhase: phase)
            XCTAssertEqual(phaseTemplates.count, 6)
            for tmpl in phaseTemplates {
                XCTAssertEqual(tmpl.phaseIndex, phase)
                XCTAssertFalse(tmpl.exercises.isEmpty)
                for planned in tmpl.exercises {
                    let def = ScientificProgram.exercise(planned.exerciseID)
                    XCTAssertNotNil(def, "Missing exercise \(planned.exerciseID)")
                    XCTAssertEqual(def?.status, .active, "Template exercise must be active: \(planned.exerciseID)")
                    XCTAssertGreaterThanOrEqual(planned.sets, 3, "Every template exercise must have >= 3 sets: \(tmpl.id)/\(planned.exerciseID)")
                    XCTAssertGreaterThan(planned.reps, 0)
                    XCTAssertTrue((60...180).contains(planned.restSeconds))
                }
            }
        }

        // Alternatives for any exercise exclude itself and match same muscle group
        let smithFlat = ScientificProgram.exercise("chest-smith-flat-press")!
        let alts = ScientificProgram.alternatives(for: smithFlat.id)
        XCTAssertFalse(alts.isEmpty)
        XCTAssertTrue(alts.allSatisfy { $0.muscle == .chest && $0.id != smithFlat.id })
    }

    func testFourPhaseMesocycleVolumeAndRepDiversity() {
        let blockSets = (0..<4).map { phase in
            FractionalVolumeAudit(phaseIndex: phase, scheduleMode: .rollingThreeOnOneOff).totalBlockSets
        }
        // P1 MEV < P2 MAV < P3 MAV+ and P4 Deload < P1
        XCTAssertLessThan(blockSets[0], blockSets[1])
        XCTAssertLessThan(blockSets[1], blockSets[2])
        XCTAssertLessThan(blockSets[3], blockSets[0])
        XCTAssertEqual(blockSets, [90, 100, 108, 72])

        // Verify rep diversity spans strength-hypertrophy through metabolic isolation
        let allReps = Set(ScientificProgram.mesocycleTemplates.flatMap(\.exercises).map(\.reps))
        for expected in [8, 10, 12, 15, 20] {
            XCTAssertTrue(allReps.contains(expected), "Expected rep target \(expected) in program")
        }

        // Single-session per-muscle cap: chest/back <= 11 sets, 3-head delts <= 12 sets
        for tmpl in ScientificProgram.mesocycleTemplates {
            var perMuscle: [MuscleGroup: Int] = [:]
            for planned in tmpl.exercises {
                let muscle = ScientificProgram.exercise(planned.exerciseID)!.muscle
                perMuscle[muscle, default: 0] += planned.sets
            }
            for (muscle, sets) in perMuscle {
                let cap = muscle == .shoulders ? 12 : 11
                XCTAssertLessThanOrEqual(sets, cap, "Session \(tmpl.id) exceeded per-session cap for \(muscle.title): \(sets)")
            }
        }
    }

    func testFractionalVolumeAuditBounds() {
        let peakAudit = FractionalVolumeAudit(phaseIndex: 2, scheduleMode: .rollingThreeOnOneOff)
        let deloadAudit = FractionalVolumeAudit(phaseIndex: 3, scheduleMode: .rollingThreeOnOneOff)
        XCTAssertEqual(peakAudit.metrics.count, 7)

        for metric in peakAudit.metrics {
            XCTAssertGreaterThanOrEqual(metric.effectiveWeeklySets, metric.mev, "\(metric.title) below MEV at peak")
            XCTAssertLessThanOrEqual(metric.effectiveWeeklySets, metric.mrv, "\(metric.title) exceeded MRV at peak")
        }
        let peakTotal = peakAudit.metrics.reduce(0.0) { $0 + $1.effectiveWeeklySets }
        let deloadTotal = deloadAudit.metrics.reduce(0.0) { $0 + $1.effectiveWeeklySets }
        XCTAssertLessThan(deloadTotal, peakTotal * 0.72)
        let peakUpper = peakAudit.metrics.filter { $0.id != "腹" }.reduce(0.0) { $0 + $1.effectiveWeeklySets }
        let deloadUpper = deloadAudit.metrics.filter { $0.id != "腹" }.reduce(0.0) { $0 + $1.effectiveWeeklySets }
        XCTAssertLessThan(deloadUpper, peakUpper * 0.62)
    }

    func testRollingThreeOnOneOffScheduleAndMissedDayPause() {
        let start = Day("2026-12-01")!
        var db = GymF1reDatabase(started: start)

        // Day before start is inactive, never rest
        let preStart = ScheduleEngine(database: db, today: start).dayPlan(on: start.adding(-1))
        XCTAssertEqual(preStart.state, .inactive)
        XCTAssertFalse(preStart.isRestDay)

        // Complete 3 workouts on Dec 1, 2, 3 -> Dec 4 must be rest day!
        for offset in 0..<3 {
            let day = start.adding(offset)
            let tmpl = ScientificProgram.template(at: offset)
            db.workouts.append(makeWorkout(day: day, template: tmpl, weightHalfKg: 100))
        }
        let dec4 = start.adding(3)
        let engineOnRest = ScheduleEngine(database: db, today: dec4)
        let restPlan = engineOnRest.dayPlan(on: dec4)
        XCTAssertEqual(restPlan.state, .rest)
        XCTAssertTrue(restPlan.isRestDay)
        XCTAssertFalse(restPlan.isTrainingDay)

        // Dec 5 (after rest) resumes at template #3 (Chest B)
        let dec5 = start.adding(4)
        let planAfterRest = ScheduleEngine(database: db, today: dec5).dayPlan(on: dec5)
        XCTAssertEqual(planAfterRest.state, .ready)
        XCTAssertEqual(planAfterRest.template?.id, ScientificProgram.template(at: 3).id)

        // If Dec 5 is missed and today becomes Dec 6, Dec 5 is .missed and Dec 6 STILL serves template #3 (no muscle skipped!)
        let dec6 = start.adding(5)
        let engineAfterMiss = ScheduleEngine(database: db, today: dec6)
        XCTAssertEqual(engineAfterMiss.dayPlan(on: dec5).state, .missed)
        let dec6Plan = engineAfterMiss.dayPlan(on: dec6)
        XCTAssertEqual(dec6Plan.state, .ready)
        XCTAssertEqual(dec6Plan.template?.id, ScientificProgram.template(at: 3).id)
    }

    func testTemporaryRestPausesRollingScheduleUntilResumedOrUndone() {
        let start = Day("2026-12-07")!
        let today = start.adding(2)
        var db = GymF1reDatabase(started: start)
        db.workouts = (0..<2).map {
            makeWorkout(day: start.adding($0), template: ScientificProgram.template(at: $0), weightHalfKg: 60)
        }
        let original = ScheduleEngine(database: db, today: today).upcomingSchedule(from: today, days: 4)
        db.temporaryRestDays = [today]
        let plans = ScheduleEngine(database: db, today: today).upcomingSchedule(from: today, days: 4)
        XCTAssertEqual(plans.map(\.state), [.rest, .upcoming, .rest, .upcoming])
        XCTAssertEqual(plans[0].displayTitle, "临时休息")
        XCTAssertFalse(plans[0].isTrainingDay)
        XCTAssertEqual(plans[1].template?.id, original[0].template?.id)
        XCTAssertEqual(plans[1].stepInBlock, 3)
        XCTAssertEqual(plans[2].displayTitle, "休息日")
        XCTAssertEqual(plans[3].template?.id, original[2].template?.id)

        let tomorrow = today.adding(1)
        let next = ScheduleEngine(database: db, today: tomorrow).dayPlan(on: tomorrow)
        XCTAssertEqual(next.state, .ready)
        XCTAssertEqual(next.template?.id, original[0].template?.id)
        db.temporaryRestDays?.remove(today)
        XCTAssertEqual(ScheduleEngine(database: db, today: today).upcomingSchedule(from: today, days: 4), original)
    }

    func testTemporaryRestLeavesFixedWeekUnchangedAfterToday() {
        let wednesday = Day("2026-12-09")!
        var db = GymF1reDatabase(started: wednesday)
        db.preferences.scheduleMode = .weeklySixDay
        let original = ScheduleEngine(database: db, today: wednesday).upcomingSchedule(from: wednesday, days: 8)
        db.temporaryRestDays = [wednesday]
        let plans = ScheduleEngine(database: db, today: wednesday).upcomingSchedule(from: wednesday, days: 8)
        XCTAssertEqual(plans[0].state, .rest)
        XCTAssertEqual(plans[0].displayTitle, "临时休息")
        XCTAssertFalse(plans[0].isTrainingDay)
        XCTAssertEqual(plans[1].displayTitle, "休息日")
        XCTAssertEqual(plans.dropFirst(), original.dropFirst())
    }

    func testTemporaryRestPreservesStreakAndDoesNotRecordTraining() {
        let start = Day("2026-12-07")!
        let rest = start.adding(1)
        var db = GymF1reDatabase(started: start)
        db.workouts = [makeWorkout(day: start, template: ScientificProgram.template(at: 0), weightHalfKg: 60)]
        db.temporaryRestDays = [rest]
        let result = AnalyticsEngine.snapshot(database: db, today: rest.adding(1))
        XCTAssertEqual(result.heatmap.suffix(3).map(\.state), [.completed, .rest, .ready])
        XCTAssertEqual(result.heatmap.first { $0.day == rest }?.title, "临时休息")
        XCTAssertEqual(result.currentStreak, 1)
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertEqual(result.totalWorkouts, 1)
    }

    func testTemporaryRestBackupAndSavedWorkoutPrecedence() throws {
        let today = Day("2026-12-07")!
        var db = GymF1reDatabase(started: today)
        let oldBackup = try db.encoded()
        XCTAssertFalse(String(decoding: oldBackup, as: UTF8.self).contains("temporaryRestDays"))
        XCTAssertFalse(try GymF1reDatabase.decode(oldBackup).isTemporaryRest(today))
        db.temporaryRestDays = [today]
        let restored = try GymF1reDatabase.decode(db.encoded())
        XCTAssertTrue(restored.isTemporaryRest(today))
        var imported = GymF1reDatabase(started: today)
        _ = try BackupImporter.merge(bytes: db.encoded(), into: &imported)
        XCTAssertTrue(imported.isTemporaryRest(today))

        var partial = makeWorkout(day: today, template: ScientificProgram.template(at: 0), weightHalfKg: 60)
        partial.exercises[0].sets[0].isCompleted = false
        partial.isPartial = true
        db.workouts = [partial]
        _ = try BackupImporter.merge(bytes: db.encoded(), into: &imported)
        XCTAssertFalse(imported.isTemporaryRest(today))
        XCTAssertEqual(imported.workouts.first?.id, partial.id)
        XCTAssertFalse(db.isTemporaryRest(today))
        for mode in ScheduleMode.allCases {
            db.preferences.scheduleMode = mode
            let plan = ScheduleEngine(database: db, today: today).dayPlan(on: today)
            XCTAssertEqual(plan.state, .partial)
            XCTAssertEqual(plan.completedWorkout, partial)
        }
    }

    func testBarbellPlateCalculator() {
        // 100 kg total with 20 kg barbell -> 40 kg per side = 2x20 kg
        let b1 = PlateBreakdown.calculate(totalHalfKg: 200, barHalfKg: 40)
        XCTAssertEqual(b1.platesPerSide, [PlateBreakdown.Plate(kg: 20, countPerSide: 2)])
        XCTAssertEqual(b1.remainderHalfKg, 0)

        // 62.5 kg total with 20 kg barbell -> 21.25 kg per side = 20 + 1.25 kg
        let b2 = PlateBreakdown.calculate(totalHalfKg: 125, barHalfKg: 40)
        XCTAssertEqual(b2.platesPerSide, [
            PlateBreakdown.Plate(kg: 20, countPerSide: 1),
            PlateBreakdown.Plate(kg: 1.25, countPerSide: 1),
        ])
        XCTAssertEqual(b2.remainderHalfKg, 0)

        // 50 kg pin/smith load with 0 kg bar -> 25 kg per side = 20 + 5 kg
        let b3 = PlateBreakdown.calculate(totalHalfKg: 100, barHalfKg: 0)
        XCTAssertEqual(b3.platesPerSide, [
            PlateBreakdown.Plate(kg: 20, countPerSide: 1),
            PlateBreakdown.Plate(kg: 5, countPerSide: 1),
        ])
        XCTAssertEqual(b3.remainderHalfKg, 0)
    }

    func testOverloadAdvisorAndAnalytics() {
        let day1 = Day("2026-12-01")!
        let day2 = Day("2026-12-02")!
        let day3 = Day("2026-12-03")!
        let day4 = Day("2026-12-04")! // rest day
        let day5 = Day("2026-12-05")!

        var db = GymF1reDatabase(started: day1)
        let t0 = ScientificProgram.template(at: 0)
        let t1 = ScientificProgram.template(at: 1)
        let t2 = ScientificProgram.template(at: 2)
        db.workouts = [
            makeWorkout(day: day1, template: t0, weightHalfKg: 100),
            makeWorkout(day: day2, template: t1, weightHalfKg: 90),
            makeWorkout(day: day3, template: t2, weightHalfKg: 40),
        ]

        // Overload advisor recommends +2.5kg (+5 halfKg) for compound hit-all-sets exercise
        let firstPlanned = t0.exercises[0]
        let suggestion = OverloadAdvisor.suggest(for: firstPlanned, before: day5, in: db.workouts)
        XCTAssertNotNil(suggestion)
        XCTAssertTrue(suggestion?.isUpgrade == true)
        XCTAssertEqual(suggestion?.suggestedWeightHalfKg, 105)

        // Supplement adherence: only log on the 3 training days (NOT on rest day4) -> must be 100%
        for d in [day1, day2, day3] {
            for item in db.supplements where item.isEnabled {
                db.supplementLogs.append(SupplementLog(day: d, itemID: item.id, itemName: item.name))
            }
        }
        let snap = AnalyticsEngine.snapshot(database: db, today: day4)
        XCTAssertEqual(snap.currentStreak, 3)
        XCTAssertEqual(snap.trainingDaySupplementPercent, 100)
        XCTAssertFalse(snap.personalRecords.isEmpty)

        // Temporary rest on day5 also counts as rest day and keeps supplement adherence 100%
        db.temporaryRestDays = [day5]
        let tempEngine = ScheduleEngine(database: db, today: day5)
        XCTAssertTrue(tempEngine.isRestDay(day5))
        XCTAssertFalse(tempEngine.isTrainingDay(day5))
        let tempSnap = AnalyticsEngine.snapshot(database: db, today: day5)
        XCTAssertEqual(tempSnap.currentStreak, 3)
        XCTAssertEqual(tempSnap.trainingDaySupplementPercent, 100)
        db.temporaryRestDays = nil

        // New heavier workout triggers PR detection
        let heavier = makeWorkout(day: day5, template: t0, weightHalfKg: 110)
        let prs = AnalyticsEngine.detectNewPRs(in: heavier, priorWorkouts: db.workouts)
        XCTAssertFalse(prs.isEmpty)
    }

    func testHeatmapShowsSavedDaysAndPreservesMissedTrainingTitle() throws {
        let today = Day("2026-12-12")!
        let start = today.adding(-6)
        var database = GymF1reDatabase(started: start)
        database.workouts = (0..<3).map { offset in
            makeWorkout(day: start.adding(offset), template: ScientificProgram.template(at: offset), weightHalfKg: 40)
        }
        database.workouts[1].isPartial = true
        database.workouts[1].exercises[0].sets[0].isCompleted = false
        let result = AnalyticsEngine.snapshot(database: database, today: today)
        XCTAssertEqual(result.heatmap.map(\.day), (-27...0).map { today.adding($0) })
        XCTAssertEqual(result.recordedDays, 3)
        XCTAssertEqual(result.heatmap.first?.state, .inactive)
        XCTAssertEqual(result.heatmap.suffix(7).map(\.state), [.completed, .partial, .completed, .rest, .missed, .missed, .ready])
        let partial = try XCTUnwrap(result.heatmap.first { $0.state == .partial })
        XCTAssertEqual(partial.workout?.totalCompletedSets, ScientificProgram.template(at: 1).totalSets - 1)
        XCTAssertEqual(result.heatmap.first { $0.state == .missed }?.title, "练胸日")
        XCTAssertEqual(result.heatmap.last?.title, "练胸日")
    }

    func testBackupImporterNativeAndLegacyXunJi() throws {
        let day1 = Day("2026-11-20")!
        var sourceDB = GymF1reDatabase(started: day1)
        sourceDB.workouts.append(makeWorkout(day: day1, template: ScientificProgram.template(at: 0), weightHalfKg: 120))
        sourceDB.supplementLogs.append(SupplementLog(day: day1, itemID: "creatine", itemName: "肌酸"))

        let nativeBytes = try sourceDB.encoded(pretty: true)
        var targetDB = GymF1reDatabase(started: Day("2026-12-01")!)
        let nativeSummary = try BackupImporter.merge(bytes: nativeBytes, into: &targetDB)
        XCTAssertEqual(nativeSummary.importedWorkouts, 1)
        XCTAssertEqual(nativeSummary.importedSupplements, 1)
        XCTAssertEqual(targetDB.started, day1)

        // Second import dedupes cleanly
        let secondSummary = try BackupImporter.merge(bytes: nativeBytes, into: &targetDB)
        XCTAssertEqual(secondSummary.importedWorkouts, 0)
        XCTAssertEqual(secondSummary.skippedWorkouts, 1)

        // Legacy 训记 backup JSON import
        let legacyJSON = """
        {
          "format": "xunji-training",
          "version": 5,
          "started": "2026-11-10",
          "records": [
            {
              "day": "2026-11-12",
              "status": "completed",
              "actual": [
                {
                  "exercise": {
                    "id": "chest-smith-flat-press",
                    "name": "史密斯平板卧推",
                    "muscle": "胸",
                    "sets": 4,
                    "reps": 8
                  },
                  "halfKg": 110,
                  "sets": 4,
                  "reps": 8
                }
              ]
            }
          ],
          "supplements": {
            "items": [
              { "id": "creatine", "name": "肌酸", "enabled": true, "sortOrder": 0 }
            ],
            "entries": [
              { "day": "2026-11-12", "itemID": "creatine", "itemName": "肌酸", "status": "taken" }
            ]
          }
        }
        """.data(using: .utf8)!

        let legacySummary = try BackupImporter.merge(bytes: legacyJSON, into: &targetDB)
        XCTAssertEqual(legacySummary.sourceLabel, "旧版训记备份")
        XCTAssertEqual(legacySummary.importedWorkouts, 1)
        XCTAssertEqual(legacySummary.importedSupplements, 1)
        XCTAssertEqual(targetDB.workouts.count, 2)

        // Invalid payload throws unsupportedBackup
        XCTAssertThrowsError(try BackupImporter.merge(bytes: Data("{\"foo\":1}".utf8), into: &targetDB))
    }

    func testDataDrivenCatalogValidationMergeAndMediaManifestSafety() throws {
        // 1. Validation rejects missing required template exercise IDs
        let subsetDoc = ExerciseCatalogDocument(exercises: Array(ExerciseCatalog.bundled.exercises.prefix(3)))
        XCTAssertThrowsError(try subsetDoc.validate(requiredExerciseIDs: ScientificProgram.requiredTemplateExerciseIDs))

        // 2. Validation rejects duplicate exercise IDs
        if let first = ExerciseCatalog.bundled.exercises.first {
            let dupDoc = ExerciseCatalogDocument(exercises: [first, first])
            XCTAssertThrowsError(try dupDoc.validate())
            // Yet ExerciseCatalog(exercises:) handles duplicates safely without crashing
            let safeCatalog = ExerciseCatalog(exercises: [first, first])
            XCTAssertEqual(safeCatalog.exercises.count, 1)
        }

        // 3. Explicit loadMode decouples bodyweight from MuscleGroup.abs (e.g. chest push-up)
        let pushup = ExerciseDefinition(
            id: "chest-bodyweight-pushup",
            name: "标准俯卧撑",
            muscle: .chest,
            secondaryMuscles: [.triceps, .shoulders],
            equipment: ["徒手"],
            role: "复合辅助",
            movementPattern: "horizontal-press",
            loadMode: .bodyweight,
            weightStepHalfKg: 5,
            defaultRestSeconds: 90,
            technique: "核心收紧身体成一条直线，慢下快推。",
            recordingRule: "徒手动作外加重量记 0 kg",
            alternativeIDs: ["chest-smith-flat-press"],
            volumeContributions: [
                VolumeContribution(bucket: "胸", weight: 1.0, isDirect: true),
                VolumeContribution(bucket: "三头", weight: 0.5, isDirect: false),
            ]
        )
        XCTAssertTrue(pushup.isBodyweight)
        let nextVersion = ExerciseCatalog.bundled.contentVersion + 1
        let overlay = ExerciseCatalogDocument(contentVersion: nextVersion, exercises: [pushup])
        let merged = ExerciseCatalog.bundled.merging(overlay: overlay)
        XCTAssertEqual(merged.contentVersion, nextVersion)
        XCTAssertEqual(merged.exercises.count, ExerciseCatalog.bundled.exercises.count + 1)
        XCTAssertEqual(merged.exercise("chest-bodyweight-pushup")?.isBodyweight, true)
        XCTAssertEqual(merged.alternatives(for: "chest-bodyweight-pushup").first?.id, "chest-smith-flat-press")

        // 4. MediaManifest safety: rejects path traversal and invalid hashes
        let badAsset = MediaAssetFile(sha256: String(repeating: "a", count: 64), byteCount: 1024, path: "../escape.mp4")
        let badManifest = MediaManifestDocument(entries: [
            MediaManifestEntry(exerciseID: "chest-smith-flat-press", video: badAsset, poster: nil)
        ])
        XCTAssertThrowsError(try badManifest.validate())

        let goodVideo = MediaAssetFile(sha256: String(repeating: "b", count: 64), byteCount: 2048, path: "v/\(String(repeating: "b", count: 64)).mp4")
        let goodPoster = MediaAssetFile(sha256: String(repeating: "c", count: 64), byteCount: 1024, path: "p/\(String(repeating: "c", count: 64)).jpg")
        let goodManifest = MediaManifestDocument(entries: [
            MediaManifestEntry(exerciseID: "chest-smith-flat-press", video: goodVideo, poster: goodPoster)
        ])
        XCTAssertNoThrow(try goodManifest.validate())
        // Duplicate entries in MediaManifestIndex never crash
        let dupIndex = MediaManifestIndex(entries: [goodManifest.entries[0], goodManifest.entries[0]])
        XCTAssertEqual(dupIndex.entries.count, 1)
    }

    private func warmup(_ id: String, for muscles: [MuscleGroup], region: String = "", status: ExerciseStatus = .active) -> ExerciseDefinition {
        ExerciseDefinition(
            id: id, name: "弹力带外旋", muscle: .warmup, equipment: ["弹力带"], role: "激活",
            defaultRestSeconds: 30, technique: "肘部贴身", recordingRule: "每侧计次",
            status: status, subRegion: region, aliases: ["Band External Rotation"],
            setupSteps: ["固定弹力带"], commonMistakes: ["耸肩"], unilateral: true,
            difficulty: .beginner, warmupForMuscles: muscles, tags: ["动态拉伸"]
        )
    }

    func testWarmupsRankTargetsBeforeGeneralAndExcludeUnrelated() {
        XCTAssertEqual(MuscleGroup.warmup.englishTag, "WARMUP")
        for name in ["热身", "激活", "拉伸"] {
            XCTAssertEqual(MuscleGroup.fromChinese(name), .warmup)
        }
        for muscle in MuscleGroup.allCases {
            XCTAssertEqual(MuscleGroup.fromChinese(muscle.title), muscle)
        }
        let catalog = ExerciseCatalog(exercises: [
            warmup("general", for: []), warmup("back", for: [.back]),
            warmup("shoulder", for: [.shoulders]), warmup("cuff", for: [.chest, .shoulders]),
            warmup("retired", for: [.chest], status: .deprecated)
        ])
        XCTAssertEqual(catalog.warmups(for: .chest).map(\.id), ["cuff", "general"])
        XCTAssertEqual(catalog.warmups(for: [.chest, .shoulders, .chest]).map(\.id), ["cuff", "shoulder", "general"])
        XCTAssertTrue(catalog.warmups(for: []).isEmpty)
    }

    func testCatalogV2RoundTripAndV1Defaults() throws {
        let exercise = warmup("cuff", for: [.chest, .shoulders], region: "肩袖热身")
        XCTAssertTrue(exercise.isWarmup)
        XCTAssertTrue(exercise.volumeContributions.isEmpty)
        XCTAssertEqual(ExerciseDifficulty.allCases.map(\.title), ["入门", "进阶", "高阶"])
        let doc = ExerciseCatalogDocument(schemaVersion: 2, exercises: [exercise])
        let decoded = try JSONDecoder().decode(ExerciseCatalogDocument.self, from: JSONEncoder().encode(doc))
        try decoded.validate()
        XCTAssertEqual(decoded, doc)
        XCTAssertThrowsError(try ExerciseCatalogDocument(schemaVersion: 3, exercises: [exercise]).validate())

        let legacy = Data("""
        {"format":"gymf1re-exercise-catalog","schemaVersion":1,"contentVersion":1,"minAppVersion":"1.5.0",
         "exercises":[{"id":"press","name":"卧推","muscle":"胸","role":"主项","defaultRestSeconds":90,
                       "technique":"稳定肩胛","recordingRule":"总重"}]}
        """.utf8)
        let old = try JSONDecoder().decode(ExerciseCatalogDocument.self, from: legacy)
        try old.validate()
        let press = try XCTUnwrap(old.exercises.first)
        XCTAssertEqual(press.subRegion, "")
        XCTAssertTrue(press.aliases.isEmpty && press.setupSteps.isEmpty && press.commonMistakes.isEmpty)
        XCTAssertFalse(press.unilateral || press.isWarmup)
        XCTAssertEqual(press.difficulty, .intermediate)
        XCTAssertTrue(press.warmupForMuscles.isEmpty && press.tags.isEmpty)
        XCTAssertEqual(press.volumeContributions, [VolumeContribution(bucket: "胸", weight: 1, isDirect: true)])
    }

    func testExerciseSearchAndFilters() {
        let cuff = warmup("cuff", for: [.chest], region: "肩袖热身")
        let catalog = ExerciseCatalog(exercises: [
            cuff, warmup("second", for: [], region: "肩袖热身"), warmup("general", for: []),
            warmup("wrist", for: [.biceps], region: "手腕"), warmup("old", for: [], region: "旧", status: .deprecated)
        ])
        for query in ["外旋", " eXterNAL ", "力带", "肩袖", "热身", "激活", "动态", "胸", " "] {
            XCTAssertTrue(catalog.matchesSearch(cuff, query: query), query)
        }
        XCTAssertFalse(catalog.matchesSearch(cuff, query: "哑铃"))
        XCTAssertEqual(catalog.subRegions(for: .warmup), ["肩袖热身", "手腕"])
        XCTAssertEqual(catalog.exercises(in: nil, subRegion: "肩袖热身", equipment: "弹力带", query: "胸"), [cuff])
        XCTAssertTrue(catalog.exercises(in: .chest, query: "胸").isEmpty)
        XCTAssertTrue(catalog.exercises(in: .warmup, equipment: "杠铃").isEmpty)
    }

    func testFavoritesDecodeMissingFieldAndPreserveOrderInBackup() throws {
        var preferences = try JSONDecoder().decode(UserPreferences.self, from: Data(#"{"reminderHour":8}"#.utf8))
        XCTAssertTrue(preferences.favoriteExerciseIDs.isEmpty)
        XCTAssertEqual(preferences.reminderHour, 8)
        preferences.favoriteExerciseIDs = ["cuff", "chest-smith-flat-press"]
        let database = GymF1reDatabase(preferences: preferences)
        XCTAssertEqual(try GymF1reDatabase.decode(database.encoded()).preferences, preferences)
    }

    func testWarmupExcludedFromPlannedAndRecordedVolume() {
        let exercise = warmup("chest-barbell-flat-press", for: [.chest])
        let catalog = ExerciseCatalog(exercises: [exercise])
        let audit = FractionalVolumeAudit(phaseIndex: 0, scheduleMode: .weeklySixDay, catalog: catalog)
        XCTAssertEqual(audit.totalBlockSets, 90 - 3)
        XCTAssertTrue(audit.metrics.allSatisfy { $0.effectiveWeeklySets == 0 })
        let log = ExerciseLog(exerciseID: exercise.id, exerciseName: exercise.name, muscle: .warmup,
                              targetSets: 1, targetReps: 10, restSeconds: 30,
                              sets: [SetEntry(index: 1, weightHalfKg: 10, reps: 10, isCompleted: true)])
        let active = ActiveWorkout(day: Day(), templateID: "test", title: "热身", subtitle: "", phaseIndex: 0, exercises: [log])
        XCTAssertEqual(active.totalTargetSets, 0)
        XCTAssertEqual(active.completedSetsCount, 0)
        XCTAssertEqual(active.totalTonnageHalfKg, 0)
    }

    func testTextOnlyAndPosterOnlyEntriesDoNotCountAsVideos() {
        let poster = MediaAssetFile(sha256: String(repeating: "a", count: 64), byteCount: 10, path: "p/demo.jpg")
        let index = MediaManifestIndex(entries: [
            MediaManifestEntry(exerciseID: "text", video: nil, poster: nil),
            MediaManifestEntry(exerciseID: "poster", video: nil, poster: poster)
        ])
        XCTAssertNil(index.entry(for: "missing"))
        XCTAssertEqual(index.videoCount, 0)
        XCTAssertEqual(index.totalVideoBytes, 0)

        // Incremental manifest overlay must preserve unrelated existing entries
        let video = MediaAssetFile(sha256: String(repeating: "b", count: 64), byteCount: 2048, path: "v/demo.mp4")
        let overlay = MediaManifestDocument(contentVersion: 2, entries: [
            MediaManifestEntry(exerciseID: "added", video: video, poster: poster)
        ])
        let merged = index.merging(overlay: overlay)
        XCTAssertEqual(merged.contentVersion, 2)
        XCTAssertEqual(merged.entries.count, 3)
        XCTAssertNotNil(merged.entry(for: "poster"))
        XCTAssertNotNil(merged.entry(for: "added")?.video)
    }

    func testMultiMuscleWarmupsBalanceSecondaryTargets() {
        let backWarmups = (1...5).map { warmup("back-\($0)", for: [.back]) }
        let bicepWarmup = warmup("bicep-1", for: [.biceps])
        let catalog = ExerciseCatalog(exercises: backWarmups + [bicepWarmup])
        let top6 = Array(catalog.warmups(for: [.back, .biceps]).prefix(6))
        XCTAssertTrue(top6.contains(where: { $0.id == "bicep-1" }), "Secondary muscle warmup should be included in top-6 recommendation")
    }

    func testDeprecatedExerciseHidingAndHistoryLookupSafety() {
        let activeMain = ExerciseDefinition(
            id: "chest-active-main",
            name: "史密斯平板卧推",
            muscle: .chest,
            equipment: ["史密斯架"],
            role: "主项复合",
            movementPattern: "horizontal-press",
            defaultRestSeconds: 120,
            technique: "稳定肩胛",
            recordingRule: "总重",
            alternativeIDs: ["chest-retired-press", "chest-active-alt"]
        )
        let activeAlt = ExerciseDefinition(
            id: "chest-active-alt",
            name: "哑铃平板卧推",
            muscle: .chest,
            equipment: ["哑铃"],
            role: "复合辅助",
            movementPattern: "horizontal-press",
            defaultRestSeconds: 90,
            technique: "控制下放",
            recordingRule: "单只哑铃重量"
        )
        let retired = ExerciseDefinition(
            id: "chest-retired-press",
            name: "已下线悍马推胸",
            muscle: .chest,
            equipment: ["悍马机"],
            role: "复合辅助",
            movementPattern: "horizontal-press",
            defaultRestSeconds: 90,
            technique: "沉肩推起",
            recordingRule: "单侧挂片",
            status: .deprecated
        )

        let catalog = ExerciseCatalog(exercises: [activeMain, activeAlt, retired], contentVersion: 3)
        XCTAssertEqual(catalog.activeExercises.map(\.id), ["chest-active-main", "chest-active-alt"])
        XCTAssertEqual(catalog.exercises(in: .chest).map(\.id), ["chest-active-main", "chest-active-alt"])
        XCTAssertTrue(catalog.exercises(in: nil, query: "悍马").isEmpty)
        XCTAssertEqual(catalog.alternatives(for: "chest-active-main").map(\.id), ["chest-active-alt"])
        // Historical workouts referencing deprecated IDs still resolve safely
        XCTAssertEqual(catalog.exercise("chest-retired-press")?.status, .deprecated)
        XCTAssertEqual(catalog.exercise("chest-retired-press")?.name, "已下线悍马推胸")
    }

    func testManifestTombstoneDecodingAndActiveOnlyVideoCounts() throws {
        let shaA = String(repeating: "a", count: 64)
        let shaB = String(repeating: "b", count: 64)
        let shaPoster = String(repeating: "c", count: 64)

        let activeEx = ExerciseDefinition(
            id: "chest-active",
            name: "活跃卧推",
            muscle: .chest,
            role: "主项",
            defaultRestSeconds: 90,
            technique: "稳定肩胛",
            recordingRule: "总重",
            status: .active
        )
        let deprecatedEx = ExerciseDefinition(
            id: "chest-deprecated",
            name: "已下线动作",
            muscle: .chest,
            role: "辅助",
            defaultRestSeconds: 90,
            technique: "稳定肩胛",
            recordingRule: "总重",
            status: .deprecated
        )
        let catalog = ExerciseCatalog(exercises: [activeEx, deprecatedEx], contentVersion: 3)

        // Active-only video counts ignore deprecated entries even if manifest still carries a video
        let preTombstoneManifest = MediaManifestIndex(entries: [
            MediaManifestEntry(
                exerciseID: "chest-active",
                video: MediaAssetFile(sha256: shaA, byteCount: 1000, path: "v/\(shaA).mp4"),
                poster: MediaAssetFile(sha256: shaPoster, byteCount: 200, path: "p/\(shaPoster).jpg")
            ),
            MediaManifestEntry(
                exerciseID: "chest-deprecated",
                video: MediaAssetFile(sha256: shaB, byteCount: 5000, path: "v/\(shaB).mp4"),
                poster: nil
            ),
        ], contentVersion: 2)
        XCTAssertEqual(preTombstoneManifest.videoCount, 2)
        XCTAssertEqual(preTombstoneManifest.videoCount(in: catalog), 1)
        XCTAssertEqual(preTombstoneManifest.totalVideoBytes(in: catalog), 1000)
        XCTAssertEqual(preTombstoneManifest.activeVideoSHAs(in: catalog), [shaA])
        XCTAssertEqual(preTombstoneManifest.activePosterSHAs(in: catalog), [shaPoster])

        // Tombstone JSON with all required non-optional metadata decodes cleanly and clears deprecated video
        let tombstoneJSON = Data("""
        {
          "format": "gymf1re-media-manifest",
          "schemaVersion": 2,
          "contentVersion": 3,
          "minAppVersion": "1.6.0",
          "entries": [
            {
              "exerciseID": "chest-deprecated",
              "video": null,
              "poster": null,
              "author": "",
              "sourceURL": "",
              "sourceStart": 0,
              "sourceEnd": 0
            }
          ]
        }
        """.utf8)
        let tombstoneDoc = try MediaManifestIndex.decodeSafe(tombstoneJSON)
        let merged = preTombstoneManifest.merging(overlay: tombstoneDoc)
        XCTAssertEqual(merged.contentVersion, 3)
        XCTAssertNil(merged.entry(for: "chest-deprecated")?.video)
        XCTAssertNil(merged.entry(for: "chest-deprecated")?.poster)
        XCTAssertEqual(merged.videoCount, 1)
        XCTAssertEqual(merged.videoCount(in: catalog), 1)

        // Tombstone missing required metadata fields must fail decoding
        let incompleteTombstoneJSON = Data("""
        {
          "format": "gymf1re-media-manifest",
          "schemaVersion": 2,
          "contentVersion": 3,
          "minAppVersion": "1.6.0",
          "entries": [
            { "exerciseID": "chest-deprecated", "video": null, "poster": null }
          ]
        }
        """.utf8)
        XCTAssertThrowsError(try MediaManifestIndex.decodeSafe(incompleteTombstoneJSON))
    }

    func testWarmupAlternativesScopeToSubRegionAndTargetMuscles() {
        let wristPrimary = ExerciseDefinition(
            id: "warmup-wrist-1",
            name: "腕关节热身",
            muscle: .warmup,
            equipment: ["徒手"],
            role: "激活",
            movementPattern: "wrist-mobility",
            defaultRestSeconds: 30,
            technique: "轻柔绕环",
            recordingRule: "每侧计次",
            alternativeIDs: ["warmup-wrist-retired"],
            status: .active,
            subRegion: "手腕热身",
            warmupForMuscles: [.biceps]
        )
        let wristRetired = warmup("warmup-wrist-retired", for: [.biceps], region: "手腕热身", status: .deprecated)
        let wristSameRegion = warmup("warmup-wrist-2", for: [.biceps, .chest], region: "手腕热身")
        let bicepOtherRegion = warmup("warmup-bicep-band", for: [.biceps], region: "肘部热身")
        let unrelatedAbs = warmup("warmup-abs-deadbug", for: [.abs], region: "核心激活")

        let catalog = ExerciseCatalog(exercises: [
            wristPrimary, wristRetired, wristSameRegion, bicepOtherRegion, unrelatedAbs
        ])
        let alts = catalog.alternatives(for: "warmup-wrist-1")
        XCTAssertEqual(alts.map(\.id), ["warmup-wrist-2", "warmup-bicep-band"])
        XCTAssertFalse(alts.contains(where: { $0.id == "warmup-wrist-retired" }))
        XCTAssertFalse(alts.contains(where: { $0.id == "warmup-abs-deadbug" }))

        // Isolated body-part warmup does not recommend unrelated body-part warmups
        XCTAssertTrue(catalog.alternatives(for: "warmup-abs-deadbug").isEmpty)
    }

    func testThinMuscularSplitRulesPullupAlternationBenchEveryChestDayAndNoShoulderOnBackDays() {
        for phase in 0..<4 {
            let templates = ScientificProgram.templates(forPhase: phase)
            let chestA = templates[0], backA = templates[1], shoulderA = templates[2]
            let chestB = templates[3], backB = templates[4], shoulderB = templates[5]

            // Every chest day includes a bench press
            for chest in [chestA, chestB] {
                let names = chest.exercises.compactMap { ScientificProgram.exercise($0.exerciseID)?.name }
                XCTAssertTrue(names.contains(where: { $0.contains("卧推") }), "\(chest.id) must include bench press")
            }

            // Back days have ZERO shoulder-tagged exercises, and pull-ups alternate cleanly between Back A and Back B
            for back in [backA, backB] {
                let muscles = back.exercises.compactMap { ScientificProgram.exercise($0.exerciseID)?.muscle }
                XCTAssertFalse(muscles.contains(.shoulders), "\(back.id) must not contain shoulder-tagged exercises")
            }
            XCTAssertTrue(backA.exercises.contains(where: { $0.exerciseID == "back-wide-pullup" }))
            XCTAssertFalse(backB.exercises.contains(where: { $0.exerciseID == "back-wide-pullup" }))
            XCTAssertTrue(backB.exercises.contains(where: { $0.exerciseID == "back-pronated-wide-lat-pulldown" }))

            // All 4 phases (including P4 Deload) retain 4 sets of abs on every training day
            for tmpl in [chestA, backA, shoulderA, chestB, backB, shoulderB] {
                let absPlanned = tmpl.exercises.filter { ScientificProgram.exercise($0.exerciseID)?.muscle == .abs }
                XCTAssertFalse(absPlanned.isEmpty, "\(tmpl.id) should include abs in phase \(phase + 1)")
                XCTAssertTrue(absPlanned.allSatisfy { $0.sets == 4 }, "\(tmpl.id) abs should have 4 sets in phase \(phase + 1)")
            }
        }
    }

    func testDeloadOverloadAdvisorDoesNotAutoUpgradeWeight() {
        let day1 = Day("2026-12-01")!
        let day2 = Day("2026-12-05")!
        let tmpl = ScientificProgram.templates(forPhase: 2)[0] // P3 chest-a
        let workout = makeWorkout(day: day1, template: tmpl, weightHalfKg: 120) // 60 kg
        let deloadPlanned = ScientificProgram.templates(forPhase: 3)[0].exercises[0] // P4 barbell flat press (3 sets)

        let normalAdvice = OverloadAdvisor.suggest(for: deloadPlanned, before: day2, in: [workout], isDeload: false)
        XCTAssertEqual(normalAdvice?.isUpgrade, true)
        XCTAssertEqual(normalAdvice?.suggestedWeightHalfKg, 125) // 62.5 kg

        let deloadAdvice = OverloadAdvisor.suggest(for: deloadPlanned, before: day2, in: [workout], isDeload: true)
        XCTAssertEqual(deloadAdvice?.isUpgrade, false)
        XCTAssertEqual(deloadAdvice?.suggestedWeightHalfKg, 105) // 60 * 0.9 = 54 kg snapped down to 5 kg (2.5 kg step) -> 52.5 kg (105 half-kg)
        XCTAssertTrue(deloadAdvice?.badgeText.contains("减载") == true)
    }

    func testRestIntervalAdvisorGrantsLongerTransitionBetweenExercisesAndStopsAtWorkoutEnd() {
        let ex1 = ExerciseLog(
            exerciseID: "chest-barbell-flat-press",
            exerciseName: "杠铃平板卧推",
            muscle: .chest,
            targetSets: 3,
            targetReps: 8,
            restSeconds: 150,
            sets: [
                SetEntry(index: 1, weightHalfKg: 120, reps: 8, isCompleted: true),
                SetEntry(index: 2, weightHalfKg: 120, reps: 8, isCompleted: false),
                SetEntry(index: 3, weightHalfKg: 120, reps: 8, isCompleted: false),
            ]
        )
        let ex2 = ExerciseLog(
            exerciseID: "triceps-overhead-rope-extension",
            exerciseName: "过顶绳索臂屈伸",
            muscle: .triceps,
            targetSets: 3,
            targetReps: 12,
            restSeconds: 75,
            sets: [
                SetEntry(index: 1, weightHalfKg: 40, reps: 12, isCompleted: false),
                SetEntry(index: 2, weightHalfKg: 40, reps: 12, isCompleted: false),
                SetEntry(index: 3, weightHalfKg: 40, reps: 12, isCompleted: false),
            ]
        )

        // Intra-exercise set uses standard exercise rest
        let intra = RestIntervalAdvisor.planAfterCompletingSet(in: [ex1, ex2], exerciseIndex: 0)
        XCTAssertEqual(intra?.seconds, 150)
        XCTAssertEqual(intra?.isExerciseTransition, false)
        XCTAssertEqual(intra?.exerciseName, "杠铃平板卧推")

        // Completing final set of ex1 grants longer transition rest (+45s = 195s) pointing to ex2
        var ex1Done = ex1
        ex1Done.sets[1].isCompleted = true
        ex1Done.sets[2].isCompleted = true
        let transition = RestIntervalAdvisor.planAfterCompletingSet(in: [ex1Done, ex2], exerciseIndex: 0)
        XCTAssertEqual(transition?.seconds, 195)
        XCTAssertEqual(transition?.isExerciseTransition, true)
        XCTAssertEqual(transition?.exerciseName, "换项 · 过顶绳索臂屈伸")

        // Completing final set of ex2 (75s + 45s = 120s minimum transition) when ex1 still unfinished wraps around
        var ex2Done = ex2
        for idx in ex2Done.sets.indices { ex2Done.sets[idx].isCompleted = true }
        let wrapTransition = RestIntervalAdvisor.planAfterCompletingSet(in: [ex1, ex2Done], exerciseIndex: 1)
        XCTAssertEqual(wrapTransition?.seconds, 120)
        XCTAssertEqual(wrapTransition?.isExerciseTransition, true)
        XCTAssertEqual(wrapTransition?.exerciseName, "换项 · 杠铃平板卧推")

        // Completing very last set of entire workout returns nil (no pointless timer)
        let allDone = RestIntervalAdvisor.planAfterCompletingSet(in: [ex1Done, ex2Done], exerciseIndex: 1)
        XCTAssertNil(allDone)

        // Completing a warmup set (`W`) on a working exercise triggers a crisp 45s prep rest
        let warmupRest = RestIntervalAdvisor.planAfterCompletingSet(
            in: [ex1, ex2],
            exerciseIndex: 0,
            completedSetIsWarmup: true
        )
        XCTAssertEqual(warmupRest?.seconds, 45)
        XCTAssertEqual(warmupRest?.isExerciseTransition, false)
        XCTAssertEqual(warmupRest?.setProgress, "热身组 · 准备正式组")
    }

    func testPRBreakthroughDeltasAndExerciseNotesBackupCompat() throws {
        let day1 = Day("2026-12-01")!
        let day2 = Day("2026-12-05")!
        let tmpl = ScientificProgram.template(at: 0)

        let prior = makeWorkout(day: day1, template: tmpl, weightHalfKg: 105) // 52.5 kg
        let newer = makeWorkout(day: day2, template: tmpl, weightHalfKg: 110) // 55 kg
        let breakthroughs = AnalyticsEngine.detectPRBreakthroughs(in: newer, priorWorkouts: [prior])
        let benchPR = try XCTUnwrap(breakthroughs.first { $0.exerciseID == tmpl.exercises[0].exerciseID })
        XCTAssertEqual(benchPR.previousWeightHalfKg, 105)
        XCTAssertEqual(benchPR.newWeightHalfKg, 110)
        XCTAssertEqual(benchPR.weightDeltaHalfKg, 5)
        XCTAssertEqual(benchPR.summaryText, "52.5 → 55 kg (+2.5 kg)")

        // Duplicate exerciseID logs in the same workout aggregate cleanly into a single PRBreakthrough
        var duplicated = newer
        var heavierClone = duplicated.exercises[0]
        heavierClone.id = UUID()
        heavierClone.sets[0].weightHalfKg = 115 // 57.5 kg
        duplicated.exercises.append(heavierClone)
        let dedupedPRs = AnalyticsEngine.detectPRBreakthroughs(in: duplicated, priorWorkouts: [prior])
        let matchingBenchPRs = dedupedPRs.filter { $0.exerciseID == tmpl.exercises[0].exerciseID }
        XCTAssertEqual(matchingBenchPRs.count, 1)
        XCTAssertEqual(matchingBenchPRs.first?.newWeightHalfKg, 115)

        // Warmup W display labels preserve working set ordinals cleanly
        let mixedLog = ExerciseLog(
            exerciseID: "chest-barbell-flat-press",
            exerciseName: "杠铃平板卧推",
            muscle: .chest,
            targetSets: 2,
            targetReps: 8,
            restSeconds: 150,
            sets: [
                SetEntry(index: 1, weightHalfKg: 40, reps: 10, isWarmup: true, isCompleted: true),
                SetEntry(index: 2, weightHalfKg: 100, reps: 8, isWarmup: false, isCompleted: false),
                SetEntry(index: 3, weightHalfKg: 100, reps: 8, isWarmup: false, isCompleted: true),
            ]
        )
        XCTAssertEqual(mixedLog.setShortBadge(at: 0), "W")
        XCTAssertEqual(mixedLog.setDisplayLabel(at: 0), "热身组 W")
        XCTAssertEqual(mixedLog.setShortBadge(at: 1), "1")
        XCTAssertEqual(mixedLog.setDisplayLabel(at: 2), "第 2 组")
        XCTAssertNil(mixedLog.completedWorkingSet(forWorkingOrdinal: 1))
        XCTAssertEqual(mixedLog.completedWorkingSet(forWorkingOrdinal: 2)?.weightHalfKg, 100)

        // Exercise notes encode cleanly, decode backward-compatibly when omitted, and merge non-destructively with length cap
        var source = GymF1reDatabase(started: day1)
        let bareBytes = try source.encoded()
        XCTAssertFalse(String(decoding: bareBytes, as: UTF8.self).contains("exerciseNotes"))
        XCTAssertEqual(try GymF1reDatabase.decode(bareBytes).note(for: "chest-smith-incline-press"), "")

        let overlongNote = String(repeating: "凳", count: 100)
        source.exerciseNotes = [
            "chest-smith-incline-press": "斜凳第 3 格",
            "back-t-bar-row": overlongNote,
        ]
        var target = GymF1reDatabase(started: day1, exerciseNotes: ["chest-smith-incline-press": "本地已有备忘"])
        _ = try BackupImporter.merge(bytes: source.encoded(), into: &target)
        XCTAssertEqual(target.note(for: "chest-smith-incline-press"), "本地已有备忘")
        XCTAssertEqual(target.note(for: "back-t-bar-row").count, GymF1reDatabase.maxExerciseNoteLength)
    }

    func testSharePosterRecordBindingAndChineseFormatting() {
        let day = Day("2026-12-17")!
        let shoulderTemplate = ScientificProgram.templates(forPhase: 2)[5] // P3 shoulder-b (4 exercises)
        let workout = makeWorkout(day: day, template: shoulderTemplate, weightHalfKg: 40)
        let record = SharePosterRecord(workout: workout)

        XCTAssertEqual(record.title, "练肩日")
        XCTAssertEqual(record.english, "Shoulder Day")
        XCTAssertEqual(record.noirMasthead, "SHOULDERS")
        XCTAssertEqual(record.dateDot, "2026.12.17")
        XCTAssertEqual(record.weekdayEnglish, "THU")
        XCTAssertEqual(record.chineseDate, "二〇二六年十二月十七日")
        XCTAssertEqual(record.totalExercises, 4)
        XCTAssertEqual(record.totalSets, workout.totalCompletedSets)
        XCTAssertEqual(record.atlasFocus, .shoulder)
        XCTAssertEqual(record.duskLetteringAssetName, "lettering")
        XCTAssertEqual(record.suggestedFilename(style: .titan), "2026-12-17_练肩日_液钛.png")
        XCTAssertEqual(SharePosterRecord.cnCount(4), "四")
        XCTAssertEqual(SharePosterRecord.cnCount(16), "十六")
        XCTAssertEqual(SharePosterRecord.cnCount(20), "二十")
        XCTAssertEqual(SharePosterRecord.cnCount(105), "一百零五")

        // 5-exercise Chest day binds dynamically with no 4-exercise limit
        let chestTemplate = ScientificProgram.templates(forPhase: 2)[0] // P3 chest-a (5 exercises)
        let chestRecord = SharePosterRecord(workout: makeWorkout(day: day, template: chestTemplate, weightHalfKg: 100))
        XCTAssertEqual(chestRecord.title, "练胸日")
        XCTAssertEqual(chestRecord.english, "Chest Day")
        XCTAssertEqual(chestRecord.noirMasthead, "CHEST DAY")
        XCTAssertEqual(chestRecord.duskLetteringAssetName, "lettering-chest")
        XCTAssertEqual(chestRecord.totalExercises, 5)
        XCTAssertEqual(chestRecord.visibleExercises(maxRows: 8).count, 5)

        // >8 exercises collapses overflow cleanly while preserving exact totals
        let ten = (1...10).map { SharePosterExercise(name: "动作\($0)", sets: 3, muscle: .back) }
        let big = SharePosterRecord(title: "练背日", dateISO: "2026-12-17", exercises: ten)
        XCTAssertEqual(big.duskLetteringAssetName, "lettering-back")
        XCTAssertNil(SharePosterRecord(title: "训练日", dateISO: "2026-12-17", exercises: ten).duskLetteringAssetName)
        let vis = big.visibleExercises(maxRows: 8)
        XCTAssertEqual(big.totalExercises, 10)
        XCTAssertEqual(big.totalSets, 30)
        XCTAssertEqual(vis.count, 8)
        XCTAssertEqual(vis.last?.name, "另 3 个动作")
        XCTAssertEqual(vis.last?.sets, 9)
        XCTAssertEqual(vis.last?.isSummary, true)
    }

    func testShareAtlasFocusAutoSwitchesByTitleAndMuscles() {
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "练肩日", exercises: []), .shoulder)
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "练胸日", exercises: []), .chest)
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "练背日", exercises: []), .back)
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "练腿日", exercises: []), .legs)
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "练臂日", exercises: []), .arms)
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "胸背超级组", exercises: []), .other)

        // Generic title falls back to actual trained primary muscle (ignoring abs & warmup)
        let backPlusAbs = [
            SharePosterExercise(name: "宽距正握引体向上", sets: 4, muscle: .back),
            SharePosterExercise(name: "仰卧举腿", sets: 3, muscle: .abs),
        ]
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "训练日", exercises: backPlusAbs), .back)

        let multi = [
            SharePosterExercise(name: "杠铃平板卧推", sets: 4, muscle: .chest),
            SharePosterExercise(name: "宽距正握引体向上", sets: 4, muscle: .back),
        ]
        XCTAssertEqual(SharePosterRecord.resolveAtlasFocus(title: "训练日", exercises: multi), .other)
    }

    func testSharePosterLayoutMatchesDesignSpecForFourAndFitsUpToEightWithoutCollision() {
        // Exact posters.js parity for 1..4 exercises
        XCTAssertEqual(SharePosterLayout.titanRows(visibleCount: 4), ShareRowMetrics(centerY: 1269, gap: 65, scale: 1.0))
        XCTAssertEqual(SharePosterLayout.noirRows(visibleCount: 4), ShareRowMetrics(centerY: 1202, gap: 89, scale: 1.0))
        XCTAssertEqual(SharePosterLayout.clubRows(visibleCount: 4), ShareRowMetrics(centerY: 1203, gap: 83, scale: 1.0))
        XCTAssertEqual(SharePosterLayout.atlasRows(visibleCount: 4), ShareRowMetrics(centerY: 1162.5, gap: 106.75, scale: 1.0))
        XCTAssertEqual(SharePosterLayout.summitGrid(visibleCount: 4), ShareGridMetrics(centerY: 1285, dy: 72, scale: 1.0))
        XCTAssertEqual(SharePosterLayout.duskGrid(visibleCount: 4), ShareGridMetrics(centerY: 1243, dy: 84, scale: 1.0))

        // 5..8 exercises stay strictly within safe bounds on all 6 layouts
        for n in 5...8 {
            let t = SharePosterLayout.titanRows(visibleCount: n)
            XCTAssertGreaterThanOrEqual(t.rowY(index: 0, count: n) - t.gap / 2.0, 1135)
            XCTAssertLessThanOrEqual(t.rowY(index: n - 1, count: n) + t.gap / 2.0, 1410)

            let nr = SharePosterLayout.noirRows(visibleCount: n)
            XCTAssertEqual(nr.rowY(index: 0, count: n) - nr.gap / 2.0, 1024, accuracy: 0.5)
            XCTAssertEqual(nr.rowY(index: n - 1, count: n) + nr.gap / 2.0, 1380, accuracy: 0.5)

            let cl = SharePosterLayout.clubRows(visibleCount: n)
            XCTAssertGreaterThanOrEqual(cl.rowY(index: 0, count: n) - cl.gap / 2.0, 1020)
            XCTAssertLessThanOrEqual(cl.rowY(index: n - 1, count: n) + cl.gap / 2.0, 1384)

            let at = SharePosterLayout.atlasRows(visibleCount: n)
            XCTAssertEqual(at.rowY(index: 0, count: n) - at.gap / 2.0, 949, accuracy: 0.5)
            XCTAssertEqual(at.rowY(index: n - 1, count: n) + at.gap / 2.0, 1376, accuracy: 0.5)

            let sm = SharePosterLayout.summitGrid(visibleCount: n)
            XCTAssertGreaterThanOrEqual(sm.cellPosition(index: 0, count: n).y - 16, 1195)
            XCTAssertLessThanOrEqual(sm.cellPosition(index: n - 1, count: n).y + 16, 1365)

            let dk = SharePosterLayout.duskGrid(visibleCount: n)
            XCTAssertGreaterThanOrEqual(dk.cellPosition(index: 0, count: n).y - 16, 1130)
            XCTAssertLessThanOrEqual(dk.cellPosition(index: n - 1, count: n).y + 16, 1340)
        }
    }

    func testV18PermanentExerciseOverridesSessionModesAndBackupCompat() throws {
        // 1. Track slot key strips phase prefix cleanly
        XCTAssertEqual(WorkoutTemplate.trackSlotKey(from: "p3-chest-b"), "chest-b")
        XCTAssertEqual(WorkoutTemplate.trackSlotKey(from: "p1-back-a"), "back-a")
        XCTAssertEqual(WorkoutTemplate.trackSlotKey(from: "legacy-2026-12-01"), "legacy-2026-12-01")

        // 2. Permanent override applies across ALL 4 phases for matching track slot, preserves canonicalExerciseID, and avoids duplicates
        let key = WorkoutTemplate.overrideKey(trackSlotKey: "chest-b", canonicalExerciseID: "chest-smith-incline-press")
        let overrides = [key: "chest-dumbbell-incline-press"]
        for phase in 0..<4 {
            let base = ScientificProgram.templates(forPhase: phase)[3] // chest-b
            let resolved = base.applyingOverrides(overrides)
            XCTAssertEqual(resolved.exercises[0].exerciseID, "chest-dumbbell-incline-press")
            XCTAssertEqual(resolved.exercises[0].canonicalExerciseID, "chest-smith-incline-press")
            XCTAssertTrue(resolved.exercises[0].isOverridden)
            XCTAssertEqual(resolved.exercises[0].sets, base.exercises[0].sets)
            XCTAssertEqual(resolved.exercises[0].reps, base.exercises[0].reps)
            // Other tracks (e.g. chest-a) are untouched
            let chestA = ScientificProgram.templates(forPhase: phase)[0].applyingOverrides(overrides)
            XCTAssertEqual(chestA.exercises[0].exerciseID, "chest-barbell-flat-press")
            XCTAssertFalse(chestA.exercises[0].isOverridden)
        }

        // Duplicate collision guard & chained rollback (A->B, B->C, C untouched must eliminate ALL duplicates)
        let colliding = [key: "chest-dumbbell-flat-press"]
        let p3ChestB = ScientificProgram.templates(forPhase: 2)[3]
        let guarded = p3ChestB.applyingOverrides(colliding)
        XCTAssertEqual(Set(guarded.exercises.map(\.exerciseID)).count, guarded.exercises.count)
        XCTAssertEqual(guarded.exercises[0].exerciseID, "chest-smith-incline-press")

        let keyB = WorkoutTemplate.overrideKey(trackSlotKey: "chest-b", canonicalExerciseID: "chest-dumbbell-flat-press")
        let chainedConflict = [
            key: "chest-dumbbell-flat-press",
            keyB: "chest-high-cable-fly",
        ]
        let chainedResolved = p3ChestB.applyingOverrides(chainedConflict)
        XCTAssertEqual(Set(chainedResolved.exercises.map(\.exerciseID)).count, chainedResolved.exercises.count)
        XCTAssertEqual(chainedResolved.exercises[0].exerciseID, "chest-smith-incline-press")
        XCTAssertEqual(chainedResolved.exercises[1].exerciseID, "chest-dumbbell-flat-press")
        XCTAssertEqual(chainedResolved.exercises[2].exerciseID, "chest-high-cable-fly")

        // Permanent override validator rejects swaps that collide with standard-mode sibling slots
        XCTAssertFalse(ScientificProgram.validatePermanentOverride(
            trackSlotKey: "chest-b",
            canonicalExerciseID: "chest-smith-incline-press",
            replacementID: "chest-high-cable-fly",
            existingOverrides: nil
        ))
        XCTAssertTrue(ScientificProgram.validatePermanentOverride(
            trackSlotKey: "chest-b",
            canonicalExerciseID: "chest-smith-incline-press",
            replacementID: "chest-dumbbell-incline-press",
            existingOverrides: nil
        ))

        // Prescribed restSeconds lookup preserves official template rest vs catalog default
        XCTAssertEqual(ScientificProgram.prescribedRestSeconds(templateID: "p1-chest-a", canonicalExerciseID: "chest-barbell-flat-press"), 150)

        // Timed hold swap adapts target unit & default hold seconds cleanly
        let absKey = WorkoutTemplate.overrideKey(trackSlotKey: "chest-b", canonicalExerciseID: "abs-ab-wheel-rollout")
        let plankResolved = p3ChestB.applyingOverrides([absKey: "abs-standard-plank"])
        XCTAssertEqual(plankResolved.exercises.last?.exerciseID, "abs-standard-plank")
        XCTAssertEqual(plankResolved.exercises.last?.reps, 45)
        XCTAssertEqual(ScientificProgram.exercise("abs-standard-plank")?.isTimedHold, true)
        XCTAssertEqual(ScientificProgram.exercise("abs-standard-plank")?.targetUnitLabel, "秒")
        XCTAssertEqual(ScientificProgram.exercise("warmup-band-pull-apart")?.isTimedHold, false)

        // Deprecated override target falls back to canonical exercise safely
        let retired = ExerciseDefinition(
            id: "chest-retired-demo",
            name: "已下线测试卧推",
            muscle: .chest,
            role: "主项",
            defaultRestSeconds: 90,
            technique: "稳定",
            recordingRule: "总重",
            status: .deprecated
        )
        let customCatalog = ExerciseCatalog(exercises: ExerciseCatalog.bundled.exercises + [retired])
        let retiredResolved = p3ChestB.applyingOverrides([key: "chest-retired-demo"], catalog: customCatalog)
        XCTAssertEqual(retiredResolved.exercises[0].exerciseID, "chest-smith-incline-press")

        // 3. ScheduleEngine applies permanent overrides in both rolling & fixed-week schedules
        let start = Day("2026-12-01")!
        var db = GymF1reDatabase(started: start, exerciseOverrides: overrides)
        // Complete first 3 workouts (A-track) + rest day -> Day 5 (index 4) serves Chest B
        for offset in 0..<3 {
            db.workouts.append(makeWorkout(day: start.adding(offset), template: ScientificProgram.template(at: offset), weightHalfKg: 80))
        }
        let dec5 = start.adding(4)
        let rollingPlan = ScheduleEngine(database: db, today: dec5).dayPlan(on: dec5)
        XCTAssertEqual(rollingPlan.template?.exercises.first?.exerciseID, "chest-dumbbell-incline-press")
        XCTAssertEqual(rollingPlan.template?.exercises.first?.canonicalExerciseID, "chest-smith-incline-press")

        db.preferences.scheduleMode = .weeklySixDay
        let fri = Day("2026-12-04")! // Friday = slot 3 = chest-b
        let weeklyPlan = ScheduleEngine(database: db, today: fri).dayPlan(on: fri)
        XCTAssertEqual(weeklyPlan.template?.exercises.first?.exerciseID, "chest-dumbbell-incline-press")

        // 4. WorkoutSessionMode: Standard, Express (~30m), Boost (+1 set on primary)
        let standard = p3ChestB.applying(mode: .standard)
        XCTAssertEqual(standard, p3ChestB)

        let express = p3ChestB.applying(mode: .express)
        XCTAssertEqual(express.exercises.count, 4, "5-exercise chest day should trim 3rd chest isolation in express mode")
        XCTAssertFalse(express.exercises.contains(where: { $0.exerciseID == "chest-high-cable-fly" }))
        XCTAssertTrue(express.exercises.contains(where: { $0.exerciseID == "chest-smith-incline-press" }))
        XCTAssertTrue(express.exercises.contains(where: { $0.exerciseID == "triceps-rope-pushdown" }))
        XCTAssertEqual(express.exercises.last?.sets, 4, "Express mode preserves 4-set abs")
        XCTAssertTrue(express.exercises.dropLast().allSatisfy { $0.sets == 3 }, "Non-abs exercises trim cleanly to 3 sets in express mode")
        XCTAssertLessThan(express.estimatedMinutes, standard.estimatedMinutes)

        let boost = p3ChestB.applying(mode: .boost)
        XCTAssertEqual(boost.exercises.count, p3ChestB.exercises.count)
        XCTAssertEqual(boost.exercises[0].sets, p3ChestB.exercises[0].sets + 1)
        XCTAssertEqual(boost.exercises[1].sets, p3ChestB.exercises[1].sets)

        // 5. Backup backward compatibility & non-destructive merge of exerciseOverrides
        let emptyBytes = try GymF1reDatabase(started: start).encoded()
        XCTAssertFalse(String(decoding: emptyBytes, as: UTF8.self).contains("exerciseOverrides"))
        XCTAssertNil(try GymF1reDatabase.decode(emptyBytes).exerciseOverrides)

        var source = GymF1reDatabase(started: start, exerciseOverrides: [
            key: "chest-dumbbell-incline-press",
            "back-a::back-wide-pullup": "back-pronated-wide-lat-pulldown",
        ])
        var target = GymF1reDatabase(started: start, exerciseOverrides: [key: "chest-machine-incline-press"])
        _ = try BackupImporter.merge(bytes: source.encoded(), into: &target)
        XCTAssertEqual(target.overriddenExerciseID(trackSlotKey: "chest-b", canonicalExerciseID: "chest-smith-incline-press"), "chest-machine-incline-press")
        XCTAssertEqual(target.overriddenExerciseID(trackSlotKey: "back-a", canonicalExerciseID: "back-wide-pullup"), "back-pronated-wide-lat-pulldown")
    }

    private func makeWorkout(day: Day, template: WorkoutTemplate, weightHalfKg: Int) -> CompletedWorkout {
        let logs: [ExerciseLog] = template.exercises.map { planned in
            let def = ScientificProgram.exercise(planned.exerciseID)!
            let sets = (1...planned.sets).map { idx in
                SetEntry(index: idx, weightHalfKg: def.isBodyweight ? 0 : weightHalfKg, reps: planned.reps, isWarmup: false, isCompleted: true)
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
        let end = Date()
        return CompletedWorkout(
            day: day,
            templateID: template.id,
            title: template.title,
            phaseIndex: template.phaseIndex,
            startedAt: end.addingTimeInterval(-3000),
            finishedAt: end,
            exercises: logs,
            isPartial: false
        )
    }
}
