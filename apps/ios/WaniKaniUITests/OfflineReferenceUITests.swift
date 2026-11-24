import XCTest

@MainActor
final class OfflineReferenceUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }
    override func tearDownWithError() throws { application?.terminate() }

    func testColdSearchDefinitionBackRetryAndRelaunch() {
        let app = launch(largerText: false)
        enterReference(in: app)
        searchImage(in: app)
        openImageAndReturn(in: app)
        let retry = app.buttons["cached-sync-retry"]
        reveal(retry, in: app)
        retry.tap()
        enterReference(in: app)
        assertRestoredSearch(in: app)
        relaunch(app)
        enterReference(in: app)
        assertRestoredSearch(in: app)
        app.buttons["offline-reference-result-9900001"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["offline-reference-definition-9900001"].firstMatch
                .waitForExistence(timeout: 5))
        relaunch(app)
        enterReference(in: app, restoredSubject: 9_900_001)
        XCTAssertTrue(
            app.descendants(matching: .any)["offline-reference-definition-9900001"].firstMatch
                .waitForExistence(timeout: 5))
    }

    func testDarkLargerTextSearchAndMissingAssetRemainReadable() {
        let app = launch(largerText: true)
        enterReference(in: app)
        searchImage(in: app)
        openImageAndReturn(in: app)
    }

    func testWarmOfflineEntryAfterSuccessfulBootstrap() {
        let app = launch(largerText: false, selection: "warmOffline", settings: true)
        let data = app.buttons["settings-data-account"]
        XCTAssertTrue(data.waitForExistence(timeout: 10))
        reveal(data, in: app)
        data.tap()
        // The freshness card supplies the identifier inherited by its children.
        let retry = app.buttons["Retry Sync"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        reveal(retry, in: app)
        retry.tap()
        enterReference(in: app)
        searchImage(in: app)
        openImageAndReturn(in: app)
    }

    func testReconnectLeavesCachedShellThroughVerifiedBootstrap() {
        let app = launch(largerText: false, selection: "reconnect")
        enterReference(in: app)
        searchImage(in: app)
        openImageAndReturn(in: app)
        let retry = app.buttons["cached-sync-retry"]
        reveal(retry, in: app)
        retry.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["offline-reference-query"].exists)
        XCTAssertFalse(app.buttons["authentication-cached-continue"].exists)
    }

    func testColdOfflineReviewSurvivesRelaunchAndReconnect() {
        let app = launch(largerText: false, selection: "available", extraArguments: [
            "-FixtureOfflineReview", "-FixtureReviewSingleRadical", "-UITestScenario", "reviewSubmissionRetry"
        ])
        let enter = app.buttons["review-offline-entry"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        reveal(enter, in: app)
        enter.tap()
        let answer = app.textFields["review-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        answer.tap()
        answer.typeText("Speech")
        app.buttons["review-submit-button"].tap()
        let next = app.buttons["review-next-button"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        let status = app.staticTexts["offline-review-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("1 saved on this device"))

        relaunch(app)
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        reveal(enter, in: app)
        enter.tap()
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("1 saved on this device"))
        XCTAssertFalse(answer.exists)

        // Start a separate connectivity fixture phase without resetting the account journal.
        guard let selection = app.launchArguments.firstIndex(of: "-FixtureOfflineReference") else {
            return XCTFail("Expected an explicit offline-reference fixture")
        }
        app.launchArguments[selection + 1] = "reconnect"
        relaunch(app)
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        reveal(enter, in: app)
        enter.tap()
        app.buttons["review-offline-reconnect"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons["Reviews"].tap()
        let synced = app.staticTexts.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "offline-review-sync-status", "Offline reviews synced"
        )).firstMatch
        XCTAssertTrue(synced.waitForExistence(timeout: 10))
        let history = app.buttons["review-last-answers-button"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        app.buttons["review-saved-work-button"].tap()
        XCTAssertTrue(app.staticTexts["Synced to WaniKani"].waitForExistence(timeout: 5))
    }

    private func relaunch(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
    }

    private func launch(
        largerText: Bool, selection: String = "available", settings: Bool = false, extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: largerText ? .dark : .light)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "offline", "-FixtureCachedManifestState", "fresh",
            "-FixtureOfflineReference", selection, "-FixtureResetPersistentState"
        ]
        if settings { app.launchArguments.append("-UITestingInitialSettings") }
        if largerText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchArguments += extraArguments
        application = app
        app.launch()
        return app
    }

    private func enterReference(in app: XCUIApplication, restoredSubject: Int? = nil) {
        let enter = app.buttons["authentication-cached-continue"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        reveal(enter, in: app)
        XCTAssertTrue(enter.isEnabled)
        enter.tap()
        if let restoredSubject {
            XCTAssertTrue(
                app.descendants(matching: .any)["offline-reference-definition-\(restoredSubject)"].firstMatch
                    .waitForExistence(timeout: 10))
        } else {
            XCTAssertTrue(app.staticTexts["offline-reference-coverage"].waitForExistence(timeout: 10))
        }
    }

    private func searchImage(in app: XCUIApplication) {
        let query = app.textFields["offline-reference-query"]
        reveal(query, in: app)
        query.tap()
        query.typeText("Image")
        XCTAssertFalse(app.buttons["offline-reference-result-9900001"].exists)
        let searchKey = app.keyboards.buttons["Search"]
        if searchKey.exists {
            searchKey.tap()
        } else {
            let submit = app.buttons["offline-reference-submit"]
            reveal(submit, in: app)
            submit.tap()
        }
        assertRestoredSearch(in: app)
    }

    private func assertRestoredSearch(in app: XCUIApplication) {
        let query = app.textFields["offline-reference-query"]
        XCTAssertEqual(query.value as? String, "Image")
        let result = app.buttons["offline-reference-result-9900001"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        reveal(result, in: app)
    }

    private func openImageAndReturn(in app: XCUIApplication) {
        let result = app.buttons["offline-reference-result-9900001"]
        reveal(result, in: app)
        result.tap()
        let definition = app.descendants(matching: .any)["offline-reference-definition-9900001"].firstMatch
        XCTAssertTrue(definition.waitForExistence(timeout: 5))
        let asset = app.staticTexts["offline-reference-missing-assets"]
        reveal(asset, in: app)
        XCTAssertTrue(asset.label.contains("not downloaded"))
        app.navigationBars.buttons.firstMatch.tap()
        assertRestoredSearch(in: app)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<14 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
