import XCTest

@MainActor
final class GymF1reUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testActiveWorkoutAndAllTabsDarkMode() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout"]
        app.launch()

        let activeHeader = app.descendants(matching: .any)["active-workout-header"].firstMatch
        XCTAssertTrue(wait(activeHeader, timeout: 10), "Active workout header should appear")

        let restAccessory = app.descendants(matching: .any)["liquid-rest-accessory"].firstMatch
        XCTAssertTrue(wait(restAccessory, timeout: 6), "Liquid Glass rest timer accessory should appear")
        XCTAssertTrue(wait(app.navigationBars["训记FIRE"].firstMatch, timeout: 5))
        capture("01-Train-Active-Dark")

        tapTab(app, title: "计划")
        XCTAssertTrue(wait(app.staticTexts["plan-schedule-heading"].firstMatch, timeout: 8))
        capture("03-Plan-Schedule")

        // Tab 3: Fuel Supplements
        tapTab(app, title: "补剂")
        XCTAssertTrue(wait(app.descendants(matching: .any)["fuel-manage-button"].firstMatch, timeout: 8))
        capture("04-Fuel-Supplements")

        // Tab 4: Insights Analytics
        tapTab(app, title: "数据")
        XCTAssertTrue(wait(app.descendants(matching: .any)["insights-kpi-grid"].firstMatch, timeout: 8))
        capture("05-Insights-Analytics")
        let trainingDay = app.buttons["heatmap-day-2026-12-05"].firstMatch
        XCTAssertTrue(wait(trainingDay, timeout: 6))
        trainingDay.tap()
        let detail = app.buttons["heatmap-workout-detail"].firstMatch
        XCTAssertTrue(wait(detail, timeout: 5))
        detail.tap()
        XCTAssertTrue(wait(app.navigationBars["训练明细"], timeout: 5))
        XCTAssertTrue(wait(app.buttons["history-detail-share"].firstMatch, timeout: 5), "History detail should offer Share Poster CTA")
        XCTAssertTrue(wait(app.buttons["history-detail-edit"].firstMatch, timeout: 5), "History detail should offer Edit CTA")
        capture("23-History-Detail-Actions")
        app.buttons["history-detail-edit"].firstMatch.tap()
        let saveEdit = app.buttons["history-edit-save"].firstMatch
        XCTAssertTrue(wait(saveEdit, timeout: 5), "History editor sheet should open")
        let weightDisplay = app.staticTexts["history-edit-weight-0-0"].firstMatch
        XCTAssertTrue(wait(weightDisplay, timeout: 4))
        let originalWeight = weightDisplay.label
        let plusHalf = app.buttons["history-edit-weight-plus-half-0-0"].firstMatch
        XCTAssertTrue(wait(plusHalf, timeout: 4))
        plusHalf.tap()
        let mutatedWeight = weightDisplay.label
        XCTAssertNotEqual(mutatedWeight, originalWeight, "0.5 kg step should mutate historical weight")
        saveEdit.tap()
        XCTAssertTrue(saveEdit.waitForNonExistence(timeout: 5))
        let updatedRow = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", mutatedWeight)).firstMatch
        XCTAssertTrue(wait(updatedRow, timeout: 5), "Updated historical weight \(mutatedWeight) should persist in detail view")
    }

    func testV17InlineSetEditorWarmupAndAutoCollapse() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout"]
        app.launch()

        let activeHeader = app.descendants(matching: .any)["active-workout-header"].firstMatch
        XCTAssertTrue(wait(activeHeader, timeout: 10))
        XCTAssertTrue(wait(app.descendants(matching: .any)["active-elapsed-timer"].firstMatch, timeout: 5))
        XCTAssertTrue(wait(app.buttons["active-note-chest-smith-incline-press"].firstMatch, timeout: 5), "Seeded equipment note should appear")

        // Tap weight cell on set 3 to open inline docked keypad editor
        let weightCell = app.buttons["set-weight-chest-smith-incline-press-3"].firstMatch
        XCTAssertTrue(wait(weightCell, timeout: 5))
        weightCell.tap()
        let dock = app.descendants(matching: .any)["inline-editor-dock"].firstMatch
        XCTAssertTrue(wait(dock, timeout: 5), "Inline set editor dock should appear without modal sheet")

        // Verify 6 -> .5 -> backspace -> 0 -> .5 produces 60.5 kg cleanly
        app.buttons["inline-key-6"].firstMatch.tap()
        app.buttons["inline-key-half"].firstMatch.tap()
        app.buttons["inline-key-backspace"].firstMatch.tap()
        app.buttons["inline-key-0"].firstMatch.tap()
        app.buttons["inline-key-half"].firstMatch.tap()
        let valueLabel = app.staticTexts["inline-editor-value"].firstMatch
        XCTAssertTrue(wait(valueLabel, timeout: 3))
        XCTAssertTrue(valueLabel.label.contains("60.5 kg"), "Unexpected inline value: \(valueLabel.label)")
        capture("21-Inline-Set-Editor")

        app.buttons["inline-editor-done"].firstMatch.tap()
        XCTAssertTrue(dock.waitForNonExistence(timeout: 5))

        // Toggle set 4 to Warmup W (strict before/after label & working-set total assertions), then restore
        let warmupBtn = app.buttons["set-warmup-chest-smith-incline-press-4"].firstMatch
        XCTAssertTrue(wait(warmupBtn, timeout: 4))
        XCTAssertTrue(warmupBtn.label.hasPrefix("第 4 组"), "Expected working set label before toggle, got: \(warmupBtn.label)")
        warmupBtn.tap()
        XCTAssertTrue(warmupBtn.label.hasPrefix("热身组 W"), "Expected warmup label after toggle, got: \(warmupBtn.label)")
        XCTAssertTrue(wait(app.staticTexts["2/18"].firstMatch, timeout: 4), "Marking set as warmup should exclude it from working target count")
        warmupBtn.tap()
        XCTAssertTrue(warmupBtn.label.hasPrefix("第 4 组"), "Expected working set label restored, got: \(warmupBtn.label)")
        XCTAssertTrue(wait(app.staticTexts["2/19"].firstMatch, timeout: 4), "Restoring working set should restore target count")

        app.buttons["set-check-chest-smith-incline-press-3"].firstMatch.tap()
        app.buttons["set-check-chest-smith-incline-press-4"].firstMatch.tap()
        let collapsed = app.buttons["collapsed-exercise-chest-smith-incline-press"].firstMatch
        XCTAssertTrue(wait(collapsed, timeout: 5), "Completed exercise card should auto-collapse into compact summary row")
        capture("22-Auto-Collapse-And-Notes")

        // Tap collapsed card to re-expand cleanly
        collapsed.tap()
        XCTAssertTrue(wait(app.buttons["set-check-chest-smith-incline-press-4"].firstMatch, timeout: 5))
    }

    func testResumeAfterSavingPartialWorkout() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout"]
        app.launch()
        let finish = app.buttons["finish-workout-button"].firstMatch
        XCTAssertTrue(wait(finish, timeout: 10))
        let progress = finish.label
        XCTAssertTrue(finish.isEnabled)
        finish.tap()
        let resume = app.buttons["resume-finished-workout"].firstMatch
        guard wait(resume, timeout: 8) else {
            capture("07-Summary-Failure")
            print(app.debugDescription)
            XCTFail("Saved workout should have a resume button in the summary")
            return
        }
        capture("07-Resume-Workout")
        XCTAssertTrue(app.staticTexts["partial-workout-saved"].exists)
        XCTAssertFalse(app.staticTexts["workout-congratulations"].exists)
        app.buttons["open-workout-share"].firstMatch.tap()
        verifyShareStyles(app, full: false)
        capture("12-Partial-Receipt")
        app.buttons["share-workout-close"].firstMatch.tap()
        XCTAssertTrue(wait(resume, timeout: 6))
        resume.tap()
        XCTAssertTrue(wait(app.descendants(matching: .any)["active-workout-header"].firstMatch, timeout: 6))
        XCTAssertTrue(finish.isEnabled)
        XCTAssertEqual(finish.label, progress)
    }

    func testTemporaryRestAndUndo() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()
        let rest = app.buttons["temporary-rest"].firstMatch
        XCTAssertTrue(wait(rest, timeout: 10))
        capture("09-Today")
        rest.tap()
        let undo = app.buttons["undo-temporary-rest"].firstMatch
        XCTAssertTrue(wait(undo, timeout: 5))
        capture("10-Today-Rest")
        let nextCard = app.buttons["rest-next-workout"].firstMatch
        XCTAssertTrue(wait(nextCard, timeout: 5), "Orange next-workout card should appear on Rest Day screen")
        XCTAssertTrue(nextCard.label.contains("明天 · 练胸日"), "Unexpected next workout label: \(nextCard.label)")
        XCTAssertFalse(app.buttons["start-workout-button"].exists)

        // Tap next-workout card to open UpcomingWorkoutPreviewSheet
        nextCard.tap()
        let closePreview = app.buttons["upcoming-preview-close"].firstMatch
        XCTAssertTrue(wait(closePreview, timeout: 5), "Upcoming workout preview sheet should open when tapping next-workout card")
        capture("10b-Rest-Next-Preview")
        closePreview.tap()
        XCTAssertTrue(closePreview.waitForNonExistence(timeout: 5))

        undo.tap()
        XCTAssertTrue(wait(app.buttons["start-workout-button"].firstMatch, timeout: 6))
        XCTAssertTrue(rest.exists)
    }

    func testCompletedWorkoutAndShareImage() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout", "--all-sets-done"]
        app.launch()
        let finish = app.buttons["finish-workout-button"].firstMatch
        XCTAssertTrue(wait(finish, timeout: 10))
        finish.tap()
        XCTAssertTrue(wait(app.staticTexts["workout-congratulations"].firstMatch, timeout: 8))
        XCTAssertFalse(app.staticTexts["partial-workout-saved"].exists)
        capture("11-Workout-Congratulations")
        app.buttons["open-workout-share"].firstMatch.tap()
        verifyShareStyles(app, full: true)
        capture("14-Share-Receipt")
        app.buttons["share-workout-close"].firstMatch.tap()
        let home = app.buttons["workout-summary-home"].firstMatch
        XCTAssertTrue(wait(home, timeout: 6))
        home.tap()
        let reopen = app.buttons["share-today-workout"].firstMatch
        XCTAssertTrue(wait(reopen, timeout: 6))
        reopen.tap()
        let image = app.descendants(matching: .any)["share-workout-sheet"].firstMatch
        XCTAssertTrue(wait(image, timeout: 6))
        XCTAssertTrue(image.label.contains("晚风"), "Reopening the same workout should preserve its selection")
        app.buttons["share-style-summit"].firstMatch.tap()
        XCTAssertTrue(image.label.contains("远山"))
        let savePhoto = app.buttons["save-workout-image"].firstMatch
        XCTAssertTrue(wait(savePhoto, timeout: 5), "One-tap Save-to-Photos button should appear alongside Share button")
        XCTAssertTrue(savePhoto.isHittable)
        let share = app.descendants(matching: .any)["share-workout-image"].firstMatch
        XCTAssertTrue(wait(share, timeout: 5))
        share.tap()
        let systemAction = NSPredicate(format: "label IN %@ OR label CONTAINS %@",
                                       ["拷贝", "复制", "打印", "Copy", "Print", "Assign to Contact"] as NSArray, "训记FIRE · 练胸日")
        let menu = app.descendants(matching: .any).matching(systemAction).firstMatch
        let appeared = wait(menu, timeout: 12)
        capture("15-System-Share")
        if !appeared {
            print(app.debugDescription)
            XCTFail("The system share menu did not appear for the selected card")
        }
    }

    func testSharePosterPixelAudit() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--share-visual-audit"]
        app.launch()
        let done = app.staticTexts["share-visual-audit-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 60), "Share visual audit should complete within 60s")
        XCTAssertEqual(done.label, "18/18 OK")
    }

    func testExerciseLibrarySearchAndSlimOfflinePlayer() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()
        tapTab(app, title: "计划")
        let library = app.buttons["动作库"].firstMatch
        XCTAssertTrue(wait(library, timeout: 6))
        library.tap()
        let video = app.buttons["library-video-chest-smith-flat-press"].firstMatch
        XCTAssertTrue(wait(video, timeout: 6))
        capture("08-Video-Library")

        // Verify 7th category: part-specific warmups filter
        let muscleScroll = app.scrollViews["library-muscle-scroll"].firstMatch
        let warmupTab = app.buttons["library-muscle-热身"].firstMatch
        for _ in 0..<3 where !warmupTab.exists || !warmupTab.isHittable {
            if muscleScroll.exists { muscleScroll.swipeLeft() } else { break }
        }
        XCTAssertTrue(wait(warmupTab, timeout: 5))
        warmupTab.tap()
        let warmupCard = app.buttons["library-video-warmup-band-dislocate"].firstMatch
        XCTAssertTrue(wait(warmupCard, timeout: 5), "Warmup category should list part-specific warmup exercises")
        capture("19-Warmup-Library")

        let allTab = app.buttons["library-muscle-all"].firstMatch
        for _ in 0..<3 where !allTab.exists || !allTab.isHittable {
            if muscleScroll.exists { muscleScroll.swipeRight() } else { break }
        }
        XCTAssertTrue(wait(allTab, timeout: 5))
        allTab.tap()

        // Verify search across the 100-exercise catalog
        let search = app.textFields["library-search-field"].firstMatch
        XCTAssertTrue(wait(search, timeout: 5))
        search.tap()
        search.typeText("卧推")
        XCTAssertTrue(wait(video, timeout: 5))

        // Open rich ExerciseDetailSheet, toggle favorite, then launch CinemaVideoSheet
        video.tap()
        let detailPlay = app.buttons["detail-play-video"].firstMatch
        XCTAssertTrue(wait(detailPlay, timeout: 6), "Exercise detail sheet should open")
        let favBtn = app.buttons["detail-favorite-button"].firstMatch
        XCTAssertTrue(wait(favBtn, timeout: 5), "Favorite button should exist in ExerciseDetailSheet")
        favBtn.tap()
        capture("18-Exercise-Detail")

        detailPlay.tap()
        let close = app.buttons["cinema-close-button"].firstMatch
        XCTAssertTrue(wait(close, timeout: 6))
        XCTAssertTrue(wait(app.buttons["cinema-download-button"].firstMatch, timeout: 5))
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))

        let closeDetail = app.buttons["detail-close-button"].firstMatch
        XCTAssertTrue(wait(closeDetail, timeout: 5))
        closeDetail.tap()
        XCTAssertTrue(wait(video, timeout: 5))
    }

    func testPreWorkoutWarmupAndAddExerciseMidWorkout() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()

        // Verify part-specific pre-workout warmup card on Today Launchpad
        let warmupToggle = app.buttons["today-warmup-toggle"].firstMatch
        XCTAssertTrue(wait(warmupToggle, timeout: 10), "Today Launchpad should show part-specific pre-workout warmups")
        warmupToggle.tap()

        // Start today's workout and add an exercise from the 100-exercise picker
        let startButton = app.buttons["start-workout-button"].firstMatch
        XCTAssertTrue(wait(startButton, timeout: 6))
        startButton.tap()
        XCTAssertTrue(wait(app.descendants(matching: .any)["active-workout-header"].firstMatch, timeout: 8))

        let addButton = app.buttons["active-add-exercise-button"].firstMatch
        for _ in 0..<6 where !addButton.exists || !addButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(wait(addButton, timeout: 6), "Add exercise CTA should be reachable in active workout")
        addButton.tap()

        let pickerSearch = app.textFields["add-exercise-search"].firstMatch
        XCTAssertTrue(wait(pickerSearch, timeout: 6))
        pickerSearch.tap()
        // Pure alias search ("空中自行车" does not appear in exercise name "仰卧蹬车", LEGACY_26 guaranteed active)
        pickerSearch.typeText("空中自行车")
        let bicycle = app.buttons["picker-exercise-abs-bicycle-crunch"].firstMatch
        XCTAssertTrue(wait(bicycle, timeout: 5), "Alias search should locate Bicycle Crunch")
        capture("20-Add-Exercise")
        bicycle.tap()
        XCTAssertTrue(pickerSearch.waitForNonExistence(timeout: 5))
        let addedCard = app.buttons["active-video-abs-bicycle-crunch"].firstMatch
        for _ in 0..<4 where !addedCard.exists {
            app.swipeUp()
        }
        XCTAssertTrue(wait(addedCard, timeout: 5), "Added exercise card should appear in active workout")
    }

    func testLaunchpadLightModeVideoAndSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--light-mode"]
        app.launch()

        let startButton = app.buttons["start-workout-button"].firstMatch
        XCTAssertTrue(wait(startButton, timeout: 10), "Start workout CTA should appear on Launchpad")
        capture("02-Train-Launchpad-Light")

        // Open and pop native NavigationStack Settings screen
        let openSettings = app.descendants(matching: .any)["open-settings"].firstMatch
        XCTAssertTrue(wait(openSettings, timeout: 6))
        openSettings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let downloadAllButton = app.descendants(matching: .any)["settings-media-download-all"].firstMatch
        if !wait(downloadAllButton, timeout: 8) {
            print("=== DEBUG HIERARCHY ON SETTINGS OPEN FAILURE ===")
            print(app.debugDescription)
            XCTFail("Settings view with offline media controls should open")
        }
        XCTAssertTrue(wait(app.descendants(matching: .any)["settings-media-import-pack"].firstMatch, timeout: 5))
        capture("17-Settings-Media")
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(wait(backButton, timeout: 5))
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(wait(startButton, timeout: 6))

        // Open offline Cinema Video Theater from first preview exercise card
        let previewVideoPredicate = NSPredicate(format: "identifier BEGINSWITH 'preview-video-'")
        let firstVideoButton = app.buttons.matching(previewVideoPredicate).firstMatch
        XCTAssertTrue(wait(firstVideoButton, timeout: 6))
        firstVideoButton.tap()

        let closeVideo = app.descendants(matching: .any)["cinema-close-button"].firstMatch
        if !wait(closeVideo, timeout: 8) {
            print("=== DEBUG HIERARCHY ON VIDEO OPEN FAILURE ===")
            print(app.debugDescription)
            XCTFail("Cinema video sheet should open")
        }
        sleep(1)
        capture("06-Video-Theater")
        closeVideo.tap()
    }

    func testV18ExpressModePermanentSwapAndCleanPlan() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()

        let summary = app.staticTexts["launchpad-session-summary"].firstMatch
        XCTAssertTrue(wait(summary, timeout: 10), "Launchpad session summary should appear")
        XCTAssertTrue(summary.label.contains("5 个动作"), "Expected 5 exercises in standard mode, got: \(summary.label)")

        // Switch to 30-min Express mode and verify trimmed exercise/set counts
        let expressBtn = app.buttons["launchpad-mode-express"].firstMatch
        XCTAssertTrue(wait(expressBtn, timeout: 5))
        expressBtn.tap()
        XCTAssertTrue(summary.label.contains("4 个动作"), "Expected 4 exercises in express mode, got: \(summary.label)")
        capture("24-V18-Express-Mode")

        // Switch to Boost (+1 set) then back to Standard
        let boostBtn = app.buttons["launchpad-mode-boost"].firstMatch
        XCTAssertTrue(wait(boostBtn, timeout: 4))
        boostBtn.tap()
        XCTAssertTrue(summary.label.contains("20 组"), "Expected 20 sets in boost mode, got: \(summary.label)")
        app.buttons["launchpad-mode-standard"].firstMatch.tap()
        XCTAssertTrue(summary.label.contains("19 组"), "Expected 19 sets restored in standard mode, got: \(summary.label)")

        // Open swap sheet on primary chest exercise, permanently swap to Dumbbell Incline Press
        let swapBtn = app.buttons["preview-swap-chest-smith-incline-press"].firstMatch
        XCTAssertTrue(wait(swapBtn, timeout: 5))
        swapBtn.tap()
        let permScope = app.buttons["swap-scope-permanent"].firstMatch
        XCTAssertTrue(wait(permScope, timeout: 5), "Permanent swap scope card should appear")
        permScope.tap()
        let candidate = app.buttons["swap-option-chest-dumbbell-incline-press"].firstMatch
        XCTAssertTrue(wait(candidate, timeout: 5))
        candidate.tap()
        XCTAssertTrue(permScope.waitForNonExistence(timeout: 5))
        XCTAssertTrue(wait(app.buttons["preview-detail-chest-dumbbell-incline-press"].firstMatch, timeout: 5), "Swapped exercise should appear on Launchpad")

        // Switch to Plan tab, expand Today's clean schedule, verify permanent swap propagated, then check future Chest B (Dec 15) & restore default
        tapTab(app, title: "计划")
        XCTAssertTrue(wait(app.staticTexts["plan-schedule-heading"].firstMatch, timeout: 6))
        let todayRow = app.buttons["plan-day-2026-12-07"].firstMatch
        XCTAssertTrue(wait(todayRow, timeout: 5))
        todayRow.tap()
        let planSwap = app.buttons["plan-swap-chest-dumbbell-incline-press"].firstMatch
        XCTAssertTrue(wait(planSwap, timeout: 5), "Expanded plan day should reflect permanent swap")
        capture("25-V18-Plan-Expanded")

        // Collapse today and scroll to future Chest B (2026-12-15, P4) to prove permanent cross-cycle persistence (not today-only)
        todayRow.tap()
        let futureChestB = app.buttons["plan-day-2026-12-15"].firstMatch
        for _ in 0..<4 where !futureChestB.exists || !futureChestB.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(wait(futureChestB, timeout: 5), "Future Chest B row (2026-12-15) should appear in 12-day schedule")
        futureChestB.tap()
        let futurePlanSwap = app.buttons["plan-swap-chest-dumbbell-incline-press"].firstMatch
        XCTAssertTrue(wait(futurePlanSwap, timeout: 5), "Permanent swap must persist on future Chest B day across phases")

        futurePlanSwap.tap()
        let restoreDefault = app.buttons["swap-restore-default"].firstMatch
        XCTAssertTrue(wait(restoreDefault, timeout: 5), "Restore official default button should appear for overridden slot")
        restoreDefault.tap()
        XCTAssertTrue(restoreDefault.waitForNonExistence(timeout: 5))
        XCTAssertTrue(wait(app.buttons["plan-swap-chest-smith-incline-press"].firstMatch, timeout: 5), "Restoring default should bring back Smith Incline Press")
    }

    private func verifyShareStyles(_ app: XCUIApplication, full: Bool) {
        let prefix = full ? "Full" : "Partial"
        let progress = full ? "已练 5 个动作，19 组" : "已练 1 个动作，2 组"
        let styles = [
            ("titan", "液钛"), ("noir", "暗房"), ("club", "火苗社"),
            ("summit", "远山"), ("atlas", "肌理"), ("dusk", "晚风")
        ]
        for (id, name) in styles {
            let button = app.buttons["share-style-\(id)"].firstMatch
            XCTAssertTrue(wait(button, timeout: 6))
            XCTAssertTrue(button.isHittable, "\(name) should be visible without scrolling")
            if id != "titan" { button.tap() }

            let expected = NSPredicate(format: "identifier == %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                       "share-workout-sheet", name, progress)
            let image = app.descendants(matching: .any).matching(expected).firstMatch
            XCTAssertTrue(wait(image, timeout: 6), "Expected \(name) · \(progress)")
            if full {
                save(XCTAttachment(screenshot: image.screenshot()), as: "\(prefix)-\(id)")
            }
            if full && id == "titan" { capture("16-Share-Selector") }
            if full && id == "atlas" { capture("13-Share-Atlas") }
            if full && id == "dusk" {
                let toggle = app.buttons["share-dusk-hide-details"].firstMatch
                XCTAssertTrue(wait(toggle, timeout: 4), "Dusk style should show hide-details toggle")
                toggle.tap()
                let summaryPred = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                              "share-workout-sheet", "仅摘要")
                XCTAssertTrue(wait(app.descendants(matching: .any).matching(summaryPred).firstMatch, timeout: 4))
                capture("14-Share-Dusk-Summary")
                toggle.tap()
            }
        }
    }

    private func wait(_ element: XCUIElement, timeout: TimeInterval = 8) -> Bool {
        element.exists || element.waitForExistence(timeout: timeout)
    }

    private func tapTab(_ app: XCUIApplication, title: String) {
        let tabBarButton = app.tabBars.buttons[title].firstMatch
        if wait(tabBarButton, timeout: 3) {
            tabBarButton.tap()
            return
        }
        let fallbackButton = app.buttons[title].firstMatch
        XCTAssertTrue(wait(fallbackButton, timeout: 5), "Tab '\(title)' should exist")
        fallbackButton.tap()
    }

    private func capture(_ name: String) {
        save(XCTAttachment(screenshot: XCUIScreen.main.screenshot()), as: name)
    }

    private func save(_ attachment: XCTAttachment, as name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
