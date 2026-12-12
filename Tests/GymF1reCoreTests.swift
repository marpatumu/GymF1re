import XCTest
@testable import GymF1reCore

final class GymF1reCoreTests: XCTestCase {
    func testExerciseCatalogAndTemplateIntegrity() {
        XCTAssertEqual(ScientificProgram.exercises.count, 26)
        XCTAssertEqual(Set(ScientificProgram.exercises.map(\.id)).count, 26)
        XCTAssertEqual(ScientificProgram.mesocycleTemplates.count, 24)

        for phase in 0..<4 {
            let phaseTemplates = ScientificProgram.templates(forPhase: phase)
            XCTAssertEqual(phaseTemplates.count, 6)
            for tmpl in phaseTemplates {
                XCTAssertEqual(tmpl.phaseIndex, phase)
                XCTAssertFalse(tmpl.exercises.isEmpty)
                for planned in tmpl.exercises {
                    XCTAssertNotNil(ScientificProgram.exercise(planned.exerciseID), "Missing exercise \(planned.exerciseID)")
                    XCTAssertGreaterThan(planned.sets, 0)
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
        XCTAssertEqual(blockSets, [80, 93, 103, 58])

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
        XCTAssertLessThan(deloadTotal, peakTotal * 0.65)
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
