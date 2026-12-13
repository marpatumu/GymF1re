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
        XCTAssertTrue(activeHeader.waitForExistence(timeout: 10), "Active workout header should appear")

        let restAccessory = app.descendants(matching: .any)["liquid-rest-accessory"].firstMatch
        XCTAssertTrue(restAccessory.waitForExistence(timeout: 6), "Liquid Glass rest timer accessory should appear")
        XCTAssertTrue(app.navigationBars["训记FIRE"].firstMatch.waitForExistence(timeout: 5))
        capture("01-Train-Active-Dark")

        tapTab(app, title: "计划")
        XCTAssertTrue(app.staticTexts["plan-schedule-heading"].firstMatch.waitForExistence(timeout: 8))
        capture("03-Plan-Schedule")

        // Tab 3: Fuel Supplements
        tapTab(app, title: "补剂")
        XCTAssertTrue(app.descendants(matching: .any)["fuel-manage-button"].firstMatch.waitForExistence(timeout: 8))
        capture("04-Fuel-Supplements")

        // Tab 4: Insights Analytics
        tapTab(app, title: "数据")
        XCTAssertTrue(app.descendants(matching: .any)["insights-kpi-grid"].firstMatch.waitForExistence(timeout: 8))
        capture("05-Insights-Analytics")
        let trainingDay = app.buttons["heatmap-day-2026-12-05"].firstMatch
        XCTAssertTrue(trainingDay.waitForExistence(timeout: 6))
        trainingDay.tap()
        let detail = app.buttons["heatmap-workout-detail"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        detail.tap()
        XCTAssertTrue(app.navigationBars["训练明细"].waitForExistence(timeout: 5))
    }

    func testResumeAfterSavingPartialWorkout() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout"]
        app.launch()
        let finish = app.buttons["finish-workout-button"].firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 10))
        let progress = finish.label
        XCTAssertTrue(finish.isEnabled)
        finish.tap()
        let resume = app.buttons["resume-finished-workout"].firstMatch
        guard resume.waitForExistence(timeout: 8) else {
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
        XCTAssertTrue(resume.waitForExistence(timeout: 6))
        resume.tap()
        XCTAssertTrue(app.descendants(matching: .any)["active-workout-header"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(finish.isEnabled)
        XCTAssertEqual(finish.label, progress)
    }

    func testTemporaryRestAndUndo() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()
        let rest = app.buttons["temporary-rest"].firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 10))
        capture("09-Today")
        rest.tap()
        let undo = app.buttons["undo-temporary-rest"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["rest-next-workout"].firstMatch.label.contains("明天 · 练胸日"))
        XCTAssertFalse(app.buttons["start-workout-button"].exists)
        capture("10-Today-Rest")
        undo.tap()
        XCTAssertTrue(app.buttons["start-workout-button"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(rest.exists)
    }

    func testCompletedWorkoutAndShareImage() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--active-workout", "--all-sets-done"]
        app.launch()
        let finish = app.buttons["finish-workout-button"].firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 10))
        finish.tap()
        XCTAssertTrue(app.staticTexts["workout-congratulations"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["partial-workout-saved"].exists)
        capture("11-Workout-Congratulations")
        app.buttons["open-workout-share"].firstMatch.tap()
        verifyShareStyles(app, full: true)
        capture("14-Share-Receipt")
        app.buttons["share-workout-close"].firstMatch.tap()
        let home = app.buttons["workout-summary-home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 6))
        home.tap()
        let reopen = app.buttons["share-today-workout"].firstMatch
        XCTAssertTrue(reopen.waitForExistence(timeout: 6))
        reopen.tap()
        let image = app.descendants(matching: .any)["share-workout-sheet"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 6))
        XCTAssertTrue(image.label.contains("训练小票"), "Reopening the same workout should preserve its selection")
        app.buttons["share-style-summit"].firstMatch.tap()
        XCTAssertTrue(image.label.contains("雪线"))
        let share = app.descendants(matching: .any)["share-workout-image"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let systemAction = NSPredicate(format: "label IN %@ OR label CONTAINS %@",
                                       ["拷贝", "复制", "打印", "Copy", "Print", "Assign to Contact"] as NSArray, "训记FIRE · 练胸日")
        let menu = app.descendants(matching: .any).matching(systemAction).firstMatch
        let appeared = menu.waitForExistence(timeout: 12)
        capture("15-System-Share")
        if !appeared {
            print(app.debugDescription)
            XCTFail("The system share menu did not appear for the selected card")
        }
    }

    func testLibraryVideoCanCloseAfterHidingControls() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo"]
        app.launch()
        tapTab(app, title: "计划")
        let library = app.buttons["动作视频库"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 6))
        library.tap()
        let video = app.buttons["library-video-chest-smith-flat-press"].firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 6))
        capture("08-Video-Library")
        video.tap()
        let close = app.buttons["cinema-close-button"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 6))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()
        XCTAssertTrue(app.buttons["cinema-play-pause"].firstMatch.waitForNonExistence(timeout: 4))
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(video.waitForExistence(timeout: 5))
    }

    func testLaunchpadLightModeVideoAndSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--light-mode"]
        app.launch()

        let startButton = app.buttons["start-workout-button"].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 10), "Start workout CTA should appear on Launchpad")
        capture("02-Train-Launchpad-Light")

        // Open and pop native NavigationStack Settings screen
        let openSettings = app.descendants(matching: .any)["open-settings"].firstMatch
        XCTAssertTrue(openSettings.waitForExistence(timeout: 6))
        openSettings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let exportButton = app.descendants(matching: .any)["settings-export-button"].firstMatch
        if !exportButton.waitForExistence(timeout: 8) {
            print("=== DEBUG HIERARCHY ON SETTINGS OPEN FAILURE ===")
            print(app.debugDescription)
            XCTFail("Settings view should open")
        }
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(startButton.waitForExistence(timeout: 6))

        // Open offline Cinema Video Theater from first preview exercise card
        let previewVideoPredicate = NSPredicate(format: "identifier BEGINSWITH 'preview-video-'")
        let firstVideoButton = app.buttons.matching(previewVideoPredicate).firstMatch
        XCTAssertTrue(firstVideoButton.waitForExistence(timeout: 6))
        firstVideoButton.tap()

        let closeVideo = app.descendants(matching: .any)["cinema-close-button"].firstMatch
        if !closeVideo.waitForExistence(timeout: 8) {
            print("=== DEBUG HIERARCHY ON VIDEO OPEN FAILURE ===")
            print(app.debugDescription)
            XCTFail("Cinema video sheet should open")
        }
        sleep(1)
        capture("06-Video-Theater")
        closeVideo.tap()
    }

    private func verifyShareStyles(_ app: XCUIApplication, full: Bool) {
        let prefix = full ? "Full" : "Partial"
        let progress = full ? "已练 5 个动作，18 组" : "已练 1 个动作，2 组"
        let styles = [
            ("iron", "黑铁"), ("rush", "疾速"), ("summit", "雪线"),
            ("tide", "深潮"), ("poster", "火焰海报"), ("receipt", "训练小票")
        ]
        for (id, name) in styles {
            let button = app.buttons["share-style-\(id)"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6))
            XCTAssertTrue(button.isHittable, "\(name) should be visible without scrolling")
            if id != "iron" { button.tap() }

            let expected = NSPredicate(format: "identifier == %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                       "share-workout-sheet", name, progress)
            let image = app.descendants(matching: .any).matching(expected).firstMatch
            XCTAssertTrue(image.waitForExistence(timeout: 6), "Expected \(name) · \(progress)")
            save(XCTAttachment(screenshot: image.screenshot()), as: "\(prefix)-\(id)")
            if full && id == "iron" { capture("16-Share-Selector") }
            if full && id == "poster" { capture("13-Share-Poster") }
        }
    }

    private func tapTab(_ app: XCUIApplication, title: String) {
        let tabBarButton = app.tabBars.buttons[title].firstMatch
        if tabBarButton.waitForExistence(timeout: 3) {
            tabBarButton.tap()
            return
        }
        let fallbackButton = app.buttons[title].firstMatch
        XCTAssertTrue(fallbackButton.waitForExistence(timeout: 5), "Tab '\(title)' should exist")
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
