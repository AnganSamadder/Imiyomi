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

        tapReconnect(in: app)
        let reconnectFailure = app.alerts["Couldn’t reconnect"]
        XCTAssertTrue(reconnectFailure.waitForExistence(timeout: 10))
        reconnectFailure.buttons["Continue offline"].tap()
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
        tapReconnect(in: app)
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

    func testOnlineOnlyKeepsSavedAnswersWithoutOfferingOfflineStudyOrSyncingThem() throws {
        let app = launch(largerText: false, extraArguments: [
            "-FixtureOfflineReview", "-FixtureReviewSingleRadical", "-UITestScenario", "reviewSubmissionRetry"
        ])
        let offlineEntry = app.buttons["review-offline-entry"]
        XCTAssertTrue(offlineEntry.waitForExistence(timeout: 10))
        offlineEntry.tap()
        gradeAndAdvanceSpeech(in: app)
        let saved = app.staticTexts["offline-review-status"]
        let savedExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "1 saved on this device"), object: saved
        )
        XCTAssertEqual(XCTWaiter.wait(for: [savedExpectation], timeout: 10), .completed)

        guard let selection = app.launchArguments.firstIndex(of: "-FixtureOfflineReference") else {
            return XCTFail("Expected an explicit offline-reference fixture")
        }
        app.launchArguments[selection + 1] = "reconnect"
        app.launchArguments.append("-FixtureOnlineOnly")
        relaunch(app)

        let retry = app.buttons["authentication-sync-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(offlineEntry.exists)
        XCTAssertFalse(app.buttons["authentication-cached-continue"].exists)
        retry.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons["Reviews"].tap()
        let history = app.buttons["review-last-answers-button"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        app.buttons["review-saved-work-button"].tap()
        XCTAssertTrue(app.navigationBars["Saved Work"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["No archived review work."].exists)
        XCTAssertTrue(app.staticTexts["Saved on this device"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["review-saved-work-loading"].exists)
        XCTAssertFalse(app.staticTexts["Synced to WaniKani"].exists)
        try inspectSavedSpeech(in: app, link: "review-saved-offline-answers", title: "Local Answers")
        XCTAssertTrue(app.staticTexts["Saved on this device"].exists)
    }

    func testOnlineOnlyKeepsRecoveryForAnUnconfirmedOnlineSubmission() throws {
        let app = UITestApplicationFactory.make(appearance: .light)
        application = app
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "submissionResponseLostOnce",
            "-FixtureOnlineOnly", "-FixtureOfflineReview", "-FixtureReviewSingleRadical",
            "-UITestScenario", "reviewSubmissionRetry", "-FixtureResetPersistentState"
        ]
        app.launch()
        gradeAndAdvanceSpeech(in: app)
        let continueReviews = app.buttons["review-continue-past-unconfirmed"]
        XCTAssertTrue(continueReviews.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["review-check-status-button"].exists)
        XCTAssertFalse(app.buttons["review-continue-offline"].exists)
        reveal(continueReviews, in: app)
        continueReviews.tap()
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: continueReviews)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed)
        let history = app.buttons["review-last-answers-button"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        let saved = app.buttons["review-saved-work-button"]
        reveal(saved, in: app)
        saved.tap()
        let unknown = app.staticTexts["Upload could not be confirmed"]
        XCTAssertTrue(unknown.waitForExistence(timeout: 5))
        try inspectSavedSpeech(in: app, link: "review-saved-original-session", title: "Original Session")
        XCTAssertTrue(unknown.exists)
        app.navigationBars["Saved Work"].buttons["Done"].tap()
        app.buttons["review-history-done"].tap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
    }

    func testContinueOfflineLeavesUnconfirmedReviewAndKeepsAnswersReachableAtLargestText() throws {
        let app = UITestApplicationFactory.make(appearance: .dark)
        application = app
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "submissionResponseLostOnce",
            "-FixtureOfflineReview", "-FixtureOfflineReviewRecovery", "-FixtureReviewSingleRadical",
            "-UITestScenario", "reviewSubmissionRetry", "-FixtureResetPersistentState",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        gradeAndAdvanceSpeech(in: app)
        let continueOffline = app.buttons["review-continue-offline"]
        XCTAssertTrue(continueOffline.waitForExistence(timeout: 10))
        reveal(continueOffline, in: app)
        attachReviewScreenshot("continue-offline-confirmation", in: app)
        continueOffline.tap()

        XCTAssertTrue(app.buttons["review-offline-reconnect"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["review-continue-past-unconfirmed"].exists)
        gradeAndAdvanceSpeech(in: app)
        let status = app.staticTexts["offline-review-status"]
        XCTAssertTrue(status.label.contains("1 saved on this device"))
        XCTAssertFalse(app.staticTexts["offline-review-sync-status"].exists)
        let answer = app.textFields["review-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["review-submit-button"].isHittable)
        attachReviewScreenshot("offline-focused-after-save", in: app)
        answer.typeText("draft")
        XCTAssertEqual(answer.value as? String, "draft")

        app.buttons["review-last-answers-button"].tap()
        let localAnswer = app.descendants(matching: .any)["review-offline-history-answer"].firstMatch
        XCTAssertTrue(localAnswer.waitForExistence(timeout: 5))
        XCTAssertTrue(localAnswer.label.contains("Speech"))
        attachReviewScreenshot("offline-last-answers", in: app)
        let savedWork = app.buttons["review-saved-work-button"]
        reveal(savedWork, in: app)
        savedWork.tap()
        XCTAssertTrue(app.staticTexts["Waiting to sync"].waitForExistence(timeout: 5))
        attachReviewScreenshot("offline-saved-work", in: app)
        reveal(app.buttons["review-saved-offline-answers"], in: app)
        let list = app.descendants(matching: .any)["review-saved-work-list"].firstMatch
        let character = list.staticTexts["言"].firstMatch
        XCTAssertTrue(character.exists)
        XCTAssertGreaterThanOrEqual(character.frame.minY, app.navigationBars["Saved Work"].frame.maxY,
                                    "Keep the subject and its status visible with the action")
        try inspectSavedSpeech(in: app, link: "review-saved-offline-answers", title: "Local Answers")
        app.navigationBars["Saved Work"].buttons["Done"].tap()
        app.buttons["review-history-done"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.value as? String, "draft")
        XCTAssertTrue(answer.isHittable)
    }

    func testCheckingUnconfirmedOfflineUploadReturnsStillDueCardToReviews() {
        let app = launch(largerText: false, extraArguments: [
            "-FixtureOfflineReview", "-FixtureOfflineReviewUnconfirmedUpload", "-FixtureReviewSingleRadical",
            "-UITestScenario", "reviewSubmissionRetry"
        ])
        let enter = app.buttons["review-offline-entry"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        gradeAndAdvanceSpeech(in: app)

        guard let selection = app.launchArguments.firstIndex(of: "-FixtureOfflineReference") else {
            return XCTFail("Expected a connectivity fixture")
        }
        app.launchArguments[selection + 1] = "reconnect"
        relaunch(app)
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        tapReconnect(in: app)

        let check = app.buttons["Check Status"]
        func openUnconfirmedUpload() {
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
            app.tabBars.buttons["Reviews"].tap()
            let history = app.buttons["review-last-answers-button"]
            XCTAssertTrue(history.waitForExistence(timeout: 5))
            history.tap()
            app.buttons["review-saved-work-button"].tap()
            XCTAssertTrue(check.waitForExistence(timeout: 10))
        }
        openUnconfirmedUpload()
        // The reconnect fixture remains online. No new sync transition can reveal the action.
        relaunch(app)
        openUnconfirmedUpload()
        attachReviewScreenshot("unconfirmed-offline-upload", in: app)
        check.tap()
        let status = app.alerts["Review status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.staticTexts["The card was returned to Reviews. Your original answer is still saved."].exists)
        status.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Upload unconfirmed · returned to Reviews"].exists)
        app.navigationBars["Saved Work"].buttons["Done"].tap()
        app.buttons["review-history-done"].tap()
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
    }

    private func gradeAndAdvanceSpeech(in app: XCUIApplication) {
        let answer = app.textFields["review-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        answer.tap()
        answer.typeText("Speech")
        app.buttons["review-submit-button"].tap()
        let next = app.buttons["review-next-button"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        reveal(next, in: app)
        next.tap()
    }

    private func tapReconnect(in app: XCUIApplication) {
        let reconnect = app.buttons["review-offline-reconnect"]
        XCTAssertTrue(reconnect.waitForExistence(timeout: 5))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: reconnect)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        reconnect.tap()
    }

    private func attachReviewScreenshot(_ name: String, in app: XCUIApplication) {
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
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

    func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<14 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
