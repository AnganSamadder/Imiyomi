import XCTest

@MainActor
final class RootSyncUITests: XCTestCase {
    func testSlowSyncShowsHelpWithoutOfferingASecondSync() {
        let app = UITestApplicationFactory.make(authenticationState: "verified", appearance: .dark)
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let stage = app.staticTexts["authentication-sync-stage"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["authentication-sync-wait-help"].waitForExistence(timeout: 10))
        XCTAssertTrue(stage.exists)
        XCTAssertFalse(app.buttons["authentication-sync-retry"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    func testOfflineSyncRetriesIntoTheAppWithoutOpeningStudyEarly() {
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
            "-FixtureOfflineReference", "reconnect", "-FixtureOnlineOnly", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let retry = app.buttons["authentication-sync-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["authentication-sync-failure-message"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(app.buttons["authentication-cached-continue"].exists)
        retry.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(retry.exists)
        XCTAssertFalse(app.staticTexts["authentication-sync-wait-help"].exists)
    }
}
