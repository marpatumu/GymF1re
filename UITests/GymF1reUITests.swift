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
        capture("01-Train-Active-Dark")

        // Tab 2: Plan Science
        tapTab(app, title: "计划")
        XCTAssertTrue(app.descendants(matching: .any)["plan-mesocycle-card"].firstMatch.waitForExistence(timeout: 8))
        capture("03-Plan-Science")

        // Tab 3: Fuel Supplements
        tapTab(app, title: "补剂")
        XCTAssertTrue(app.descendants(matching: .any)["fuel-manage-button"].firstMatch.waitForExistence(timeout: 8))
        capture("04-Fuel-Supplements")

        // Tab 4: Insights Analytics
        tapTab(app, title: "数据")
        XCTAssertTrue(app.descendants(matching: .any)["insights-kpi-grid"].firstMatch.waitForExistence(timeout: 8))
        capture("05-Insights-Analytics")
    }

    func testLaunchpadLightModeVideoAndSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--seed-demo", "--light-mode"]
        app.launch()

        let startButton = app.buttons["start-workout-button"].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 10), "Start workout CTA should appear on Launchpad")
        capture("02-Train-Launchpad-Light")

        // Open offline Cinema Video Theater from first preview exercise poster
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

        // Wait for fullScreenCover dismissal animation to complete before opening Settings sheet
        let dismissed = NSPredicate(format: "exists == false")
        expectation(for: dismissed, evaluatedWith: closeVideo)
        waitForExpectations(timeout: 5)
        sleep(1)

        // Open and dismiss Settings sheet (use center coordinate for iOS 26 Liquid Glass toolbar buttons)
        let openSettings = app.buttons["open-settings"].firstMatch
        XCTAssertTrue(openSettings.waitForExistence(timeout: 6))
        openSettings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let doneSettings = app.descendants(matching: .any)["settings-done-button"].firstMatch
        if !doneSettings.waitForExistence(timeout: 8) {
            print("=== DEBUG HIERARCHY ON SETTINGS OPEN FAILURE ===")
            print(app.debugDescription)
            XCTFail("Settings sheet should open")
        }
        doneSettings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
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
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
