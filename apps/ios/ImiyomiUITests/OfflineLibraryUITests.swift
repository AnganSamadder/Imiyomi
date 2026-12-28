import XCTest

@MainActor
final class OfflineLibraryUITests: XCTestCase {
    func testOfflineSyncOffersOnlyDefinitionsUntilReconnect() {
        continueAfterFailure = false
        let app = launch(manifest: "stale")
        defer { app.terminate() }
        let browse = app.buttons["offline-library-open"]
        XCTAssertTrue(browse.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["offline-library-last-sync"].exists)
        XCTAssertFalse(app.buttons["review-offline-entry"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        reveal(browse, in: app)
        browse.tap()

        let query = app.textFields["offline-reference-query"]
        XCTAssertTrue(query.waitForExistence(timeout: 10))
        reveal(query, in: app)
        query.tap()
        query.typeText("Image")
        let search = app.keyboards.buttons["Search"]
        if search.exists {
            search.tap()
        } else {
            let submit = app.buttons["offline-reference-submit"]
            reveal(submit, in: app)
            submit.tap()
        }
        let result = app.buttons["offline-reference-result-9900001"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        reveal(result, in: app)
        result.tap()
        let definition = app.descendants(matching: .any)["offline-reference-definition-9900001"].firstMatch
        XCTAssertTrue(definition.waitForExistence(timeout: 5))
        let assets = app.staticTexts["offline-reference-missing-assets"]
        reveal(assets, in: app)
        XCTAssertTrue(assets.label.contains("not downloaded"))
        XCTAssertFalse(app.textFields["review-answer-field"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        app.navigationBars.buttons.firstMatch.tap()

        let retry = app.buttons["cached-sync-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        reveal(retry, in: app)
        retry.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(query.exists)
        XCTAssertFalse(browse.exists)
    }

    func testAnotherAccountsSnapshotOffersNeitherLibraryNorStudy() {
        let app = launch(manifest: "wrongAccount")
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["authentication-sync-retry"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["offline-library-open"].exists)
        XCTAssertFalse(app.staticTexts["offline-library-last-sync"].exists)
        XCTAssertFalse(app.buttons["review-offline-entry"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    private func launch(manifest: String) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: .light)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
            "-FixtureOnlineOnly", "-FixtureOfflineReview", "-FixtureCachedManifestState", manifest,
            "-FixtureOfflineReference", "reconnect", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
