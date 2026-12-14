import XCTest

@MainActor
final class CommunityReaderUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }
    override func tearDownWithError() throws { application?.terminate() }

    func testTopicForumHandoff_preservesTopicAfterCancelAndDecline() {
        let app = launch()
        openTopic(in: app)
        assertHandoffCancellation(in: app)
        let progress = element("community-topic-progress", in: app).label
        topicHandoff(in: app).tap()
        app.buttons["Continue in Browser"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Couldn’t Open WaniKani Community"].waitForExistence(timeout: 5))
        app.buttons["external-handoff-community-retry"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Couldn’t Open WaniKani Community"].waitForExistence(timeout: 5))
        app.buttons["external-handoff-community-cancel"].firstMatch.tap()
        XCTAssertEqual(element("community-topic-progress", in: app).label, progress)
        XCTAssertTrue(element("community-topic-reader-notice", in: app).exists)
        assertPublicPostLinks(in: app)
    }

    func testReadOnlyTopicAndConfirmation_darkLargerText() {
        let app = launch(appearance: .dark)
        openTopic(in: app)
        assertHandoffCancellation(in: app)
    }

    private func launch(appearance: UITestAppearance = .light) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "communitySignedOut", "-FixtureResetPersistentState",
            "-FixtureExternalHandoffDiscarded"
        ]
        if appearance == .dark {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
            ]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        XCTAssertTrue(element("community-reader-notice", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "external-handoff-community").count, 1)
        XCTAssertTrue(app.staticTexts["community-privacy-note"].exists)
        XCTAssertFalse(app.buttons["community-new-topic"].exists)
        return app
    }

    private func openTopic(in app: XCUIApplication) {
        let topic = app.buttons["community-topic-1001"]
        reveal(topic, in: app)
        topic.tap()
        let progress = element("community-topic-progress", in: app)
        reveal(progress, in: app)
        XCTAssertFalse(progress.label.isEmpty)
        reveal(topicHandoff(in: app), in: app, scrollingUp: false)
    }

    private func assertHandoffCancellation(in app: XCUIApplication) {
        let before = element("community-topic-progress", in: app).label
        topicHandoff(in: app).tap()
        XCTAssertTrue(app.staticTexts["Open Official WaniKani Site?"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertEqual(element("community-topic-progress", in: app).label, before)
        XCTAssertTrue(element("community-topic-reader-notice", in: app).exists)
    }

    private func assertPublicPostLinks(in app: XCUIApplication) {
        let copy = app.buttons["community-copy-post-link"].firstMatch
        reveal(copy, in: app)
        XCTAssertTrue(app.buttons["community-share-post"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["To like posts, use the official Community website."].exists)
        XCTAssertFalse(app.staticTexts["To bookmark posts, use the official Community website."].exists)
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "community-post-like-")).count, 0
        )
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "community-post-bookmark-")).count, 0
        )
    }

    private func topicHandoff(in app: XCUIApplication) -> XCUIElement {
        element("community-topic-reader-notice", in: app)
            .buttons["external-handoff-community"].firstMatch
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = true) {
        for _ in 0..<16 {
            if element.exists && element.isHittable {
                let navigationBottom = app.navigationBars.allElementsBoundByIndex
                    .filter { $0.isHittable }.map { $0.frame.maxY }.max() ?? app.frame.minY
                let center = element.frame.midY
                if center > navigationBottom + 8 && center < app.frame.maxY - 40 { return }
            }
            let scroll = app.scrollViews.firstMatch
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollingUp ? 0.8 : 0.2))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollingUp ? 0.3 : 0.7))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }
}
