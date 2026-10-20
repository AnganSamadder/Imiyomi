import XCTest

final class AppearanceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func test_globalThemePersistsAcrossNavigationRelaunchAndReset() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-global"
        app.launch()
        openAppearance(app)
        restoreDefaults(app)

        for theme in ["matcha", "sakura", "ink", "wanikani"] {
            let choice = app.buttons["appearance-theme-\(theme)"]
            reveal(choice, in: app)
            choice.tap()
            XCTAssertEqual(choice.value as? String, "Selected")
        }
        app.buttons["appearance-theme-matcha"].tap()
        let mode = app.buttons["settings-theme-mode"]
        reveal(mode, in: app, downward: true)
        mode.tap()
        app.buttons["Dark"].tap()
        XCTAssertEqual(mode.value as? String, "Dark")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let appearance = app.buttons["settings-appearance"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        XCTAssertTrue((appearance.value as? String)?.contains("Matcha") == true)
        app.tabBars.buttons["Today"].tap()
        XCTAssertFalse(app.staticTexts["Blood and Matcha"].exists)
        app.tabBars.buttons["Settings"].tap()
        openAppearance(app)
        XCTAssertEqual(app.buttons["appearance-theme-matcha"].value as? String, "Selected")

        app.terminate()
        app.launch()
        openAppearance(app)
        XCTAssertEqual(app.buttons["appearance-theme-matcha"].value as? String, "Selected")
        XCTAssertEqual(app.buttons["settings-theme-mode"].value as? String, "Dark")
        restoreDefaults(app)
        reveal(mode, in: app, downward: true)
        XCTAssertEqual(mode.value as? String, "System")
        XCTAssertEqual(app.buttons["appearance-theme-wanikani"].value as? String, "Selected")
    }

    @MainActor
    func test_largeTextThemesPreviewAndResetRemainReachable() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel", appearance: .dark
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-large"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openAppearance(app)
        let ink = app.buttons["appearance-theme-ink"]
        reveal(ink, in: app)
        ink.tap()
        XCTAssertEqual(ink.value as? String, "Selected")
        let preview = app.staticTexts["appearance-current-theme"]
        reveal(preview, in: app)
        XCTAssertEqual(preview.label, "Ink")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "appearance-dark-largest-text-preview"
        attachment.lifetime = .keepAlways
        add(attachment)
        restoreDefaults(app)
        let mode = app.buttons["settings-theme-mode"]
        reveal(mode, in: app, downward: true)
        XCTAssertEqual(mode.value as? String, "System")
    }

    @MainActor
    private func openAppearance(_ app: XCUIApplication) {
        let entry = app.buttons["settings-appearance"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        reveal(entry, in: app, downward: true)
        entry.tap()
        XCTAssertTrue(app.buttons["settings-theme-mode"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func restoreDefaults(_ app: XCUIApplication) {
        let reset = app.buttons["appearance-restore-defaults"]
        reveal(reset, in: app)
        if reset.isEnabled { reset.tap() }
        for _ in 0..<12 where !app.buttons["settings-theme-mode"].isHittable { app.swipeDown() }
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, downward: Bool = false) {
        for _ in 0..<16 where !element.isHittable {
            if downward { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
    }
}
