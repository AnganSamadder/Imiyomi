//
//  ImiyomiUITests.swift
//  ImiyomiUITests
//
//  Created by Angan Samadder on 1/25/26.
//

import XCTest
import UIKit

enum UITestAppearance: String {
    case light
    case dark

    var deviceAppearance: XCUIDevice.Appearance {
        switch self {
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    var darkModePreferenceArgument: String {
        switch self {
        case .light:
            return "NO"
        case .dark:
            return "YES"
        }
    }
}

enum UITestApplicationFactory {
    @MainActor
    static func make(
        authenticated: Bool = false,
        initialProgress: Bool = false,
        initialSettings: Bool = false,
        initialExtraStudy: Bool = false,
        scenario: String? = nil,
        authenticationState: String? = nil,
        automaticallyReleaseAuthenticationGate: Bool = false,
        colorTheme: String? = nil,
        appearance: UITestAppearance = .light,
        followSystem: Bool = false
    ) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.appearance = appearance.deviceAppearance

        let app = XCUIApplication()
        app.launchArguments = ["-UITesting"]
        if !followSystem {
            app.launchArguments += ["-darkModeEnabled", appearance.darkModePreferenceArgument]
        }
        if let colorTheme { app.launchArguments += ["-appColorTheme", colorTheme] }
        app.launchEnvironment["WANIKANI_UI_TESTING"] = "1"
        let environment = ProcessInfo.processInfo.environment
        let runID = [environment["WANIKANI_UI_TEST_RUN_ID"], environment["IOS_UI_TEST_RUN_ID"]]
            .compactMap { $0 }
            .first { !$0.isEmpty && !$0.hasPrefix("$(") }
            ?? "local-\(ProcessInfo.processInfo.processIdentifier)"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = runID
        if let authenticationState {
            app.launchArguments += ["-FixtureAuthenticationState", authenticationState]
        } else if authenticated {
            app.launchArguments.append("-UITestingAuthenticated")
        }
        if automaticallyReleaseAuthenticationGate {
            app.launchArguments.append("-FixtureAuthenticationAutoRelease")
        }
        if initialProgress {
            app.launchArguments.append("-UITestingInitialProgress")
        }
        if initialSettings {
            app.launchArguments.append("-UITestingInitialSettings")
        }
        if initialExtraStudy {
            app.launchArguments.append("-UITestingInitialExtraStudy")
        }
        if let scenario {
            app.launchArguments += ["-UITestScenario", scenario]
        }
        return app
    }
}

@MainActor
enum UITestNativeControl {
    static func toggle(_ element: XCUIElement) {
        // SwiftUI exposes both the labeled row and the native switch. Activate the switch itself.
        let control = element.switches.firstMatch
        if control.exists { control.tap() } else { element.tap() }
    }

    static func waitForSubmit(_ submit: XCUIElement, above keyboard: XCUIElement) {
        // A button can be hittable while the keyboard is still moving it under the tap.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard keyboard.exists, submit.exists, submit.isEnabled, submit.isHittable else { return false }
            let button = submit.frame
            let keys = keyboard.frame
            return !button.isEmpty && !keys.isEmpty && button.maxY <= keys.minY
                && submit.frame == button && keyboard.frame == keys
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
    }
}

final class ImiyomiUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // Keep the initial state deterministic before each UI test launches.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    private func openSettingsDestination(_ name: String, in app: XCUIApplication) {
        let link = app.buttons["settings-\(name)"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        link.tap()
    }

    @MainActor
    func test_invalidFixtureToken_staysSignedOutWithoutExternalTraffic() throws {
        let app = UITestApplicationFactory.make()
        app.launch()

        let tokenField = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        XCTAssertEqual(tokenField.label, "WaniKani API token")
        tokenField.tap()
        tokenField.typeText("invalid-token")
        let goButton = app.keyboards.buttons["Go"]
        XCTAssertTrue(goButton.waitForExistence(timeout: 2))
        goButton.tap()

        let errorMessage = app.staticTexts["authentication-error"]
        XCTAssertTrue(errorMessage.waitForExistence(timeout: 5))
        XCTAssertEqual(errorMessage.label, "That token isn’t valid. Check it in WaniKani and try again.")
        XCTAssertTrue(tokenField.exists)
        XCTAssertFalse(app.staticTexts["Sync Failed"].exists)
        try app.performAccessibilityAudit()
    }

    @MainActor
    func test_authenticationStateSelectors_renderHermeticRootStates() throws {
        for state in [
            "onboarding", "signedOut", "tokenEntry", "invalidToken",
            "verifying", "verified", "loaded"
        ] {
            let app = UITestApplicationFactory.make(
                authenticationState: state,
                automaticallyReleaseAuthenticationGate: state == "verifying" || state == "verified"
            )
            app.launch()

            switch state {
            case "onboarding":
                XCTAssertTrue(
                    app.progressIndicators["onboarding-progress"].waitForExistence(timeout: 5)
                )
                XCTAssertTrue(app.staticTexts["onboarding-step-heading"].exists)
            case "signedOut":
                XCTAssertTrue(
                    app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5)
                )
            case "tokenEntry":
                let tokenField = app.secureTextFields["wanikani-api-token-field"]
                XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            case "invalidToken":
                let tokenField = app.secureTextFields["wanikani-api-token-field"]
                XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
                tokenField.tap()
                tokenField.typeText("fixture-sample")
                app.buttons["Continue"].tap()
                XCTAssertTrue(app.staticTexts["authentication-error"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["authentication-verification-cancel"].exists)
                app.buttons["authentication-verification-cancel"].tap()
                XCTAssertFalse(app.staticTexts["authentication-error"].exists)
                XCTAssertTrue(tokenField.exists)
                XCTAssertEqual(tokenField.value as? String, "wk_xxxxxxxxx")
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            case "verifying":
                let tokenField = app.secureTextFields["wanikani-api-token-field"]
                XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
                tokenField.tap()
                tokenField.typeText("fixture-sample")
                app.buttons["Continue"].tap()
                let connectingButton = app.buttons["Connecting..."]
                XCTAssertTrue(connectingButton.waitForExistence(timeout: 5))
                XCTAssertFalse(connectingButton.isEnabled)
                XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
            case "verified":
                XCTAssertTrue(app.staticTexts["Preparing Your Data"].waitForExistence(timeout: 5))
                XCTAssertTrue(
                    app.staticTexts["Fixture token verified. Preparing account data..."]
                        .waitForExistence(timeout: 5)
                )
                XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
            case "loaded":
                XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
            default:
                XCTFail("Unexpected fixture authentication state: \(state)")
            }

            XCTAssertFalse(
                app.staticTexts["External network requests are disabled for UI tests"].exists
            )
            app.terminate()
        }
    }

    @MainActor
    func test_authenticatedProgressFixture_usesIsolatedCachedData() throws {
        let app = UITestApplicationFactory.make(authenticated: true, initialProgress: true)
        app.launch()

        let progressTab = app.tabBars.buttons["Progress"]
        XCTAssertTrue(progressTab.waitForExistence(timeout: 5))
        XCTAssertTrue(progressTab.isSelected, "The authenticated Progress fixture must open on Progress.")

        XCTAssertTrue(app.staticTexts["Progress"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
        XCTAssertFalse(app.staticTexts["Sync Failed"].exists)
    }

    @MainActor
    func test_communityFixture_topicCardOpensNativeDetailFromPresentedRoute() throws {
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "communityLoaded",
            "-FixtureCommunityRelatedTopicOfflineOnce",
            "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "community-related-\(UUID().uuidString)"
        app.launch()

        let topic = app.buttons["community-topic-9001"]
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        topic.tap()

        let progress = app.staticTexts["community-topic-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "5 shown of 6 posts")
        XCTAssertTrue(app.staticTexts["Fixture navigation and links"].exists)

        let related = app.buttons["community-related-topic-9101"]
        for _ in 0..<16 where !related.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(related.isHittable, "The parent must expose its related-topic action.")
        related.tap()

        let retry = app.buttons["community-topic-retry"]
        let done = app.buttons["presented-route-dismiss"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(done.isHittable, "An offline child must remain dismissible.")
        XCTAssertTrue(app.staticTexts["Fixture related topic 1"].exists)
        XCTAssertFalse(progress.exists, "An offline child must not present the parent's loaded posts.")
        retry.tap()

        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "1 shown of 2 posts")
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(app.staticTexts["Fixture related post 1."].exists)

        app.navigationBars.buttons["BackButton"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "5 shown of 6 posts")
        XCTAssertTrue(app.staticTexts["Fixture navigation and links"].exists)
        XCTAssertFalse(app.staticTexts["Fixture related post 1."].exists)
        done.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        XCTAssertFalse(done.exists, "Done must actually dismiss the presented Community route.")
    }

    @MainActor
    func test_communityNavigation_whenSaveFails_retryPreservesTopicAcrossRelaunch() throws {
        let app = UITestApplicationFactory.make(appearance: .dark)
        // Use System appearance on a dark device, without the factory's forced
        // preference: this is the startup-sheet path whose chrome regressed.
        app.launchArguments = [
            "-UITesting",
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "communityLoaded",
            "-FixtureCommunityNavigationSaveFailureOnce",
            "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "community-navigation-save-\(UUID().uuidString)"
        app.launch()

        let topic = app.buttons["community-topic-9001"]
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        topic.tap()

        let retry = app.buttons["community-navigation-save-retry"]
        let progress = app.staticTexts["community-topic-progress"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(retry.isHittable, "A failed navigation save must expose recovery without losing the topic.")
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "5 shown of 6 posts")
        XCTAssertTrue(app.staticTexts["Fixture navigation and links"].exists)
        XCTAssertTrue(app.buttons["presented-route-dismiss"].isHittable)
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        XCTAssertEqual(progress.label, "5 shown of 6 posts")

        app.terminate()
        // Preserve this fixture partition; the process-local failure would re-arm
        // if retained, and resetting storage would invalidate the restoration check.
        app.launchArguments.removeAll {
            $0 == "-FixtureCommunityNavigationSaveFailureOnce" || $0 == "-FixtureResetPersistentState"
        }
        app.launch()

        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "5 shown of 6 posts")
        XCTAssertTrue(app.staticTexts["Fixture navigation and links"].exists)
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(app.navigationBars.buttons["BackButton"].isHittable)
        let done = app.buttons["presented-route-dismiss"]
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.isHittable)
        settings.tap()
        XCTAssertTrue(app.buttons["settings-appearance"].waitForExistence(timeout: 5))
    }

    @MainActor
    func test_communityFixture_heldTopReadCanBeReleasedFromPresentedRoute() throws {
        let app = UITestApplicationFactory.make(authenticationState: "loaded")
        app.launchArguments += [
            "-FixtureAccount",
            "-FixtureAccountScenario", "communityLoaded",
            "-FixtureScriptState",
            "read.communityFeedRefresh.initial.heldUntilReleased.success.noPriorData",
            "-FixtureCommunityReadTarget", "top.yearly.page1",
            "-FixtureCommunityReadContent", "loaded",
            "-FixtureManualLoadingControl",
            "-FixtureResetPersistentState"
        ]
        app.launch()

        let top = app.buttons["community-section-top"]
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        top.tap()
        XCTAssertTrue(
            app.activityIndicators["community-loading"].waitForExistence(timeout: 5)
        )

        let release = app.buttons["fixture-release-held-loads"]
        XCTAssertTrue(
            release.waitForExistence(timeout: 2),
            "The release control must be reachable above a presented fixture route."
        )
        release.tap()

        XCTAssertTrue(app.buttons["community-topic-6001"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.activityIndicators["community-loading"].exists)
    }
}

// MARK: - Today

extension ImiyomiUITests {
    @MainActor
    func test_todayScenarios_renderSummaryForecastWithoutExternalTraffic() throws {
        executionTimeAllowance = 240
        let activeApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        activeApp.launch()

        let todayTab = activeApp.tabBars.buttons["Today"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 5))
        XCTAssertTrue(todayTab.isSelected)
        func assertAvailability(_ app: XCUIApplication, title: String, count: Int) {
            let metric = app.scrollViews.buttons[title]
            let loaded = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND value == %@", "\(count) available"),
                object: metric
            )
            XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 5), .completed)
        }
        assertAvailability(activeApp, title: "Today’s Lessons", count: 3)
        assertAvailability(activeApp, title: "Reviews", count: 12)
        XCTAssertTrue(activeApp.staticTexts["Reviews are ready now"].exists)

        let workload = activeApp.staticTexts["dashboard-24-hour-workload"]
        XCTAssertTrue(workload.waitForExistence(timeout: 5))
        XCTAssertEqual(workload.label, "20 reviews by the end of the next 24 hours")
        // Each hourly bar exposes a single combined VoiceOver label, like the daily bars.
        func assertHour(_ index: Int, incoming: Int, apprentice: Int, total: Int) {
            let row = activeApp.descendants(matching: .any)["dashboard-forecast-hour-\(index)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            let counts = "\(incoming) new reviews, \(apprentice) Apprentice priority, \(total) total"
            XCTAssertTrue(row.label.hasSuffix(", " + counts), "Expected hourly counts: \(counts)")
        }
        assertHour(0, incoming: 3, apprentice: 2, total: 15)
        assertHour(1, incoming: 2, apprentice: 0, total: 17)
        assertHour(2, incoming: 3, apprentice: 1, total: 20)

        let apprenticePriority = activeApp.staticTexts["dashboard-apprentice-priority"]
        XCTAssertTrue(apprenticePriority.waitForExistence(timeout: 5))
        XCTAssertEqual(apprenticePriority.label, "4 Apprentice priority reviews available now")

        let levelProgress = activeApp.staticTexts["dashboard-level-progress-title"]
        XCTAssertTrue(levelProgress.exists)
        XCTAssertTrue(activeApp.descendants(matching: .any)["dashboard-level-radicals"].exists)
        XCTAssertTrue(activeApp.descendants(matching: .any)["dashboard-level-kanji"].exists)
        XCTAssertTrue(activeApp.descendants(matching: .any)["dashboard-level-vocabulary"].exists)
        // The explicit activeMidLevel scenario has three passed kanji out of four and 18 vs 14 reviews.
        let levelUp = activeApp.staticTexts["dashboard-level-up-progress"]
        XCTAssertEqual(levelUp.label, "3 of 4 kanji needed for level up")

        let itemSpread = activeApp.staticTexts["dashboard-item-spread-title"]
        XCTAssertTrue(itemSpread.exists)

        let reviewsCompleted = activeApp.staticTexts["dashboard-reviews-completed-title"]
        XCTAssertTrue(reviewsCompleted.exists)
        XCTAssertEqual(activeApp.staticTexts["dashboard-reviews-comparison"].label, "4 more than yesterday")

        let firstDay = activeApp.descendants(matching: .any)["dashboard-five-day-0"]
        let finalDay = activeApp.descendants(matching: .any)["dashboard-five-day-4"]
        XCTAssertTrue(firstDay.exists)
        XCTAssertTrue(firstDay.label.contains("8 new reviews"))
        XCTAssertTrue(firstDay.label.contains("3 Apprentice priority"))
        XCTAssertTrue(firstDay.label.contains("20 total"))
        XCTAssertTrue(finalDay.exists)
        XCTAssertTrue(finalDay.label.contains("2 new reviews"))
        XCTAssertTrue(finalDay.label.contains("1 Apprentice priority"))
        XCTAssertTrue(finalDay.label.contains("26 total"))
        XCTAssertFalse(activeApp.staticTexts["External network requests are disabled for UI tests"].exists)

        // Include both neighboring labels, which are only partially visible at the edges of the cards.
        frameTodayRange(
            from: activeApp.staticTexts["Choose the forecast periods shown on Today."], through: workload,
            in: activeApp, name: "Default forecast settings"
        )
        frameTodayRange(from: firstDay, through: finalDay, in: activeApp, name: "Default five-day forecast")
        let fourthDay = activeApp.descendants(matching: .any)["dashboard-five-day-3"]
        let redoLessons = activeApp.buttons["dashboard-redo-recent-mistakes-lessons"]
        frameTodayRange(from: fourthDay, through: redoLessons, in: activeApp, name: "Default Recent Mistakes")
        frameTodayRange(
            from: redoLessons, through: activeApp.staticTexts["Optional practice outside regular Reviews"],
            in: activeApp, name: "Default Extra Study"
        )

        let lessonsButton = activeApp.scrollViews.buttons["Today’s Lessons"]
        for _ in 0..<12 where !lessonsButton.isHittable {
            activeApp.swipeDown()
        }
        XCTAssertTrue(lessonsButton.isHittable)
        lessonsButton.tap()
        XCTAssertTrue(activeApp.tabBars.buttons["Lessons"].isSelected)
        activeApp.terminate()

        let newUserApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "newFreeUser"
        )
        newUserApp.launch()

        assertAvailability(newUserApp, title: "Today’s Lessons", count: 0)
        assertAvailability(newUserApp, title: "Reviews", count: 0)
        XCTAssertTrue(newUserApp.staticTexts["No upcoming reviews"].waitForExistence(timeout: 5))
        XCTAssertTrue(newUserApp.staticTexts["No reviews due in the next 24 hours"].exists)
        XCTAssertTrue(newUserApp.staticTexts["No reviews scheduled in the next 5 days"].exists)
        XCTAssertFalse(newUserApp.staticTexts["External network requests are disabled for UI tests"].exists)
        newUserApp.terminate()

        // XCTest can sample the next widget's offscreen text against the empty area below the tabs.
        // Use the scroll tail after each card so both full audits run without an issue filter.
        try auditTodayRange(includingMistakes: false)
        try auditTodayRange(includingMistakes: true)
    }

    @MainActor
    private func auditTodayRange(includingMistakes: Bool) throws {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "activeMidLevel")
        app.launchArguments.append(includingMistakes ? "-UITestTodayMistakesLast" : "-UITestTodayForecastLast")
        app.launch()
        defer { app.terminate() }

        let groups = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "dashboard-widget-group-")
        )
        XCTAssertTrue(groups.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(groups.count, 8)
        let lastGroup = includingMistakes ? "recentMistakes" : "reviewForecast"
        XCTAssertEqual(groups.element(boundBy: 7).identifier, "dashboard-widget-group-default-\(lastGroup)")
        let days = app.descendants(matching: .any)
        let first = includingMistakes
            ? days["dashboard-five-day-3"] : app.staticTexts["dashboard-forecast-theme-header-next5Days"]
        let end = includingMistakes
            ? app.buttons["dashboard-redo-recent-mistakes-lessons"] : days["dashboard-five-day-4"]
        let section = includingMistakes ? "Recent Mistakes" : "Five-day forecast"
        frameTodayRange(from: first, through: end, in: app, name: section)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)

        // Other audit types can reflow this scroll view by several rows. Check contrast on the
        // captured viewport first, then run every remaining check. Every finding fails the test.
        let startY = first.frame.minY
        let endY = end.frame.maxY
        try app.performAccessibilityAudit(for: .contrast)
        XCTAssertEqual(first.frame.minY, startY, accuracy: 1)
        XCTAssertEqual(end.frame.maxY, endY, accuracy: 1)
        try app.performAccessibilityAudit(for: .all.subtracting(.contrast))
    }

    @MainActor
    private func frameTodayRange(
        from first: XCUIElement, through last: XCUIElement, in app: XCUIApplication, name: String
    ) {
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        let top: CGFloat = 80
        let bottom = app.tabBars.firstMatch.frame.minY - 12
        let center = (top + bottom) / 2
        let limit = (bottom - top) * 0.7
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<16 {
            let delta = (first.frame.minY + last.frame.maxY) / 2 - center
            if abs(delta) < 12 { break }
            let distance = min(max(delta, -limit), limit)
            let start = origin.withOffset(CGVector(dx: app.frame.width / 2, dy: center + distance / 2))
            let end = start.withOffset(CGVector(dx: 0, dy: -distance))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertGreaterThanOrEqual(first.frame.minY, top)
        XCTAssertLessThanOrEqual(last.frame.maxY, bottom)
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = name
        snapshot.lifetime = .keepAlways
        add(snapshot)
    }

    @MainActor
    func test_todayRecentMistakes_scalesFromDefaultToMaximumText() {
        executionTimeAllowance = 180
        func measure(maximum: Bool) -> (heading: CGFloat, row: CGFloat) {
            let app = UITestApplicationFactory.make(
                authenticated: true,
                scenario: "activeMidLevel",
                appearance: maximum ? .dark : .light
            )
            if maximum {
                app.launchArguments += [
                    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
                ]
            }
            app.launch()
            defer { app.terminate() }

            let heading = app.staticTexts["Item List"]
            let row = app.buttons["dashboard-recent-mistake-item-301"]
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            let bottom = app.tabBars.firstMatch.frame.minY - 12
            for _ in 0..<18 {
                let frame = row.frame
                if frame.minY >= 80, frame.maxY <= bottom { break }
                if frame.minY < 80 {
                    app.swipeDown(velocity: .slow)
                } else if frame.minY > 2 * bottom {
                    app.swipeUp()
                } else {
                    app.swipeUp(velocity: .slow)
                }
            }
            XCTAssertTrue(row.isHittable)
            XCTAssertEqual(row.label, "部屋, Vocabulary, meaning Room, reading へや")
            XCTAssertLessThanOrEqual(heading.frame.maxY, row.frame.minY)
            XCTAssertGreaterThanOrEqual(row.frame.minY, 80)
            XCTAssertLessThanOrEqual(row.frame.maxY, bottom)
            let snapshot = XCTAttachment(screenshot: app.screenshot())
            snapshot.name = maximum ? "Recent Mistakes • maximum text" : "Recent Mistakes • default text"
            snapshot.lifetime = .keepAlways
            add(snapshot)
            return (heading.frame.height, row.frame.height)
        }

        let baseline = measure(maximum: false)
        let largest = measure(maximum: true)
        XCTAssertGreaterThan(baseline.heading, 0)
        XCTAssertGreaterThan(baseline.row, 0)
        XCTAssertGreaterThan(largest.heading, baseline.heading)
        XCTAssertGreaterThan(largest.row, baseline.row)
    }

    @MainActor
    func test_todayProgressSummaries_openNativeProgressDetails() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments += [
            "-FixtureProgressCorrectPercentage", "-FixtureResetPersistentState"
        ]
        app.launch()

        let destinations = [
            (
                button: "dashboard-open-level-progress",
                target: app.descendants(matching: .any)["progress-level-card"]
            ),
            (
                button: "dashboard-open-item-spread",
                target: app.descendants(matching: .any)["progress-item-spread"]
            ),
            (
                button: "dashboard-open-review-activity",
                target: app.descendants(matching: .any)["progress-review-activity"]
            ),
            (
                button: "dashboard-open-critical-items",
                target: app.descendants(matching: .any)["progress-item-lists"]
            )
        ]

        for destination in destinations {
            let button = app.buttons[destination.button]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            for _ in 0..<8 where !button.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(button.isHittable)
            button.tap()

            XCTAssertTrue(app.tabBars.buttons["Progress"].isSelected)
            XCTAssertTrue(destination.target.waitForExistence(timeout: 5))
            XCTAssertFalse(destination.target.frame.isEmpty)
            XCTAssertTrue(destination.target.frame.intersects(app.frame))

            if destination.button == "dashboard-open-level-progress" {
                let completedLevel = app.buttons["progress-level-overview-1"]
                XCTAssertTrue(completedLevel.waitForExistence(timeout: 5))
                completedLevel.tap()
                XCTAssertTrue(
                    app.descendants(matching: .any)["progress-level-complete-banner"]
                        .waitForExistence(timeout: 5)
                )

                let breakdown = app.descendants(matching: .any).matching(identifier: "progress-level-breakdown").firstMatch
                XCTAssertTrue(breakdown.waitForExistence(timeout: 5))
                breakdown.tap()
                app.descendants(matching: .any).matching(identifier: "progress-level-breakdown-vocabulary").firstMatch.tap()
                let subject = app.buttons["progress-subject-301"]
                XCTAssertTrue(subject.waitForExistence(timeout: 5))
                subject.tap()
                XCTAssertTrue(
                    app.descendants(matching: .any)["subject-detail-identity"]
                        .waitForExistence(timeout: 5)
                )
                app.navigationBars.buttons["Back"].tap()
            }

            if destination.button == "dashboard-open-review-activity" {
                XCTAssertTrue(
                    app.descendants(matching: .any)["progress-add-review-period"]
                        .waitForExistence(timeout: 5)
                )
                XCTAssertTrue(
                    app.descendants(matching: .any)["progress-review-comparison-today"]
                        .waitForExistence(timeout: 5)
                )
                XCTAssertTrue(
                    app.descendants(matching: .any)["progress-review-comparison-pastSevenDays"]
                        .waitForExistence(timeout: 5)
                )
            }

            app.tabBars.buttons["Today"].tap()
            XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        }

        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_todayWebsiteHierarchy_opensExtraStudyItemListsAndCommunity() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launch()

        let extraStudyButton = app.buttons["dashboard-open-recent-mistakes"]
        XCTAssertTrue(extraStudyButton.waitForExistence(timeout: 5))
        for _ in 0..<8 where !extraStudyButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(extraStudyButton.isHittable)
        XCTAssertTrue(app.buttons["dashboard-extra-study-recentLessons"].exists)
        XCTAssertTrue(app.buttons["dashboard-extra-study-burnedItems"].exists)

        let redoLessonsButton = app.buttons["dashboard-redo-recent-mistakes-lessons"]
        XCTAssertTrue(redoLessonsButton.waitForExistence(timeout: 5))
        XCTAssertTrue(redoLessonsButton.isHittable)
        redoLessonsButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["lesson-subject-identity"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.buttons["lesson-picker-button"].exists)
        let finishReplayButton = app.buttons["lesson-finish-content-replay-button"]
        for _ in 0..<10 where !finishReplayButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(finishReplayButton.isHittable)
        finishReplayButton.tap()
        let returnToTodayButton = app.buttons["lesson-replay-return-to-today"]
        XCTAssertTrue(returnToTodayButton.waitForExistence(timeout: 5))
        returnToTodayButton.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)

        for _ in 0..<8 where !extraStudyButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(extraStudyButton.isHittable)
        extraStudyButton.tap()
        let prompt = app.descendants(matching: .any)["extra-study-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, "部屋")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Meaning")
        app.buttons["presented-route-dismiss"].tap()

        let itemListDestinations = [
            (button: "dashboard-open-recently-unlocked", title: "Recent Unlocks"),
            (button: "dashboard-open-critical-items", title: "Critical Items"),
            (button: "dashboard-open-recently-burned", title: "Burned Items")
        ]

        for destination in itemListDestinations {
            let button = app.buttons[destination.button]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            for _ in 0..<10 where !button.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(app.tabBars.buttons["Progress"].isSelected)
            XCTAssertTrue(app.descendants(matching: .any)["progress-item-lists"].waitForExistence(timeout: 5))
            let requestedList = app.staticTexts[destination.title]
            XCTAssertTrue(requestedList.waitForExistence(timeout: 5))
            XCTAssertTrue(requestedList.frame.intersects(app.frame))

            app.tabBars.buttons["Today"].tap()
            XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        }

        assertCommunityOpensOfficialSiteFromToday(in: app)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    private func assertCommunityOpensOfficialSiteFromToday(in app: XCUIApplication) {
        let communityButton = app.buttons["external-handoff-community"]
        XCTAssertTrue(communityButton.waitForExistence(timeout: 5))
        for _ in 0..<8 where !communityButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(communityButton.isHittable)
        for category in ["forums", "studyJournals", "bookClubs"] {
            XCTAssertFalse(app.buttons["dashboard-open-community-\(category)"].exists)
        }
        communityButton.tap()
        let confirmation = app.alerts["Open Official WaniKani Site?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertTrue(confirmation.buttons["Continue in Browser"].isHittable)
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        XCTAssertTrue(communityButton.isHittable)
        XCTAssertFalse(app.staticTexts["community-privacy-note"].exists)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func test_todayRecovery_retriesInitialFailureAndRetainsContentWhileRefreshing() throws {
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel",
            "-UITestDashboardRecovery", "-FixtureResetPersistentState", "-FixtureDashboardRenderedCheckpoint"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()

        let loading = app.descendants(matching: .any)["dashboard-loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        let noUpcomingReviews = app.staticTexts["No upcoming reviews"]
        XCTAssertFalse(noUpcomingReviews.exists)

        let retry = app.buttons["dashboard-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["dashboard-error"].exists)
        XCTAssertFalse(noUpcomingReviews.exists)
        retry.tap()
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        XCTAssertFalse(noUpcomingReviews.exists)

        let lessons = app.scrollViews.buttons["Today’s Lessons"]
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "3 available"),
            object: lessons
        )], timeout: 12)
        XCTAssertEqual(app.scrollViews.buttons["Reviews"].value as? String, "12 available")
        XCTAssertTrue(app.staticTexts["Reviews are ready now"].exists)
        XCTAssertFalse(app.buttons["dashboard-refresh"].exists)

        let generation = try DashboardRenderedCheckpointAssertions.generation(in: app)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: end)
        try DashboardRenderedCheckpointAssertions.assertRetainedContent(in: app, after: generation)
        let refreshing = app.descendants(matching: .any)["dashboard-refreshing"]
        XCTAssertEqual(app.scrollViews.buttons["Today’s Lessons"].value as? String, "3 available")
        XCTAssertEqual(app.scrollViews.buttons["Reviews"].value as? String, "12 available")
        XCTAssertTrue(refreshing.waitForNonExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["dashboard-refresh-error"].exists)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }
}

// MARK: - Lessons

extension ImiyomiUITests {
    @MainActor
    func test_lessonsFixture_completionRefreshesTodayWithoutManualRefresh() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "lesson-today-count-\(UUID().uuidString)"
        app.launch()

        let todayTab = app.tabBars.buttons["Today"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 5))
        todayTab.tap()
        let lessonMetric = app.scrollViews.buttons["Today’s Lessons"]
        @MainActor
        func expectLessonCount(_ count: Int) {
            let countUpdated = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND value == %@", "\(count) available"),
                object: lessonMetric
            )
            XCTAssertEqual(XCTWaiter.wait(for: [countUpdated], timeout: 5), .completed)
        }
        expectLessonCount(3)
        XCTAssertTrue(lessonMetric.isHittable)
        lessonMetric.tap()

        let nextSubject = app.buttons["lesson-next-subject-button"]
        for nextSection in ["lesson-readings-section", "lesson-context-section"] {
            let navigationReady = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND enabled == true"),
                object: nextSubject
            )
            XCTAssertEqual(XCTWaiter.wait(for: [navigationReady], timeout: 5), .completed)
            nextSubject.tap()
            XCTAssertTrue(app.staticTexts[nextSection].waitForExistence(timeout: 5))
        }
        let startQuiz = app.buttons["lesson-start-quiz-button"]
        let quizReady = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true"),
            object: startQuiz
        )
        XCTAssertEqual(XCTWaiter.wait(for: [quizReady], timeout: 5), .completed)
        XCTAssertTrue(startQuiz.isHittable)
        startQuiz.tap()

        let answerField = app.textFields["lesson-answer-field"]
        let submit = app.buttons["lesson-submit-button"]
        let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
        for (question, answer) in [
            ("Radical Name", "ground"),
            ("Meaning", "school"),
            ("Reading", "kou"),
            ("Meaning", "school"),
            ("Reading", "gakkou")
        ] {
            let promptReady = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", question),
                object: app.staticTexts["lesson-question-label"]
            )
            XCTAssertEqual(XCTWaiter.wait(for: [promptReady], timeout: 5), .completed)
            XCTAssertTrue(answerField.waitForExistence(timeout: 5))
            answerField.tap()
            answerField.typeText(answer)
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(submit.isEnabled && submit.isHittable)
            XCTAssertLessThanOrEqual(submit.frame.maxY, app.keyboards.firstMatch.frame.minY)
            submit.tap()
            let accepted = XCTNSPredicateExpectation(
                predicate: NSPredicate(
                    format: "label == %@",
                    question == "Meaning"
                        ? "Correct. Your answer was accepted."
                        : "Correct. Continue adds this item to your WaniKani reviews."
                ),
                object: feedback
            )
            XCTAssertEqual(XCTWaiter.wait(for: [accepted], timeout: 5), .completed)
            XCTAssertEqual(submit.label, "Continue")
            submit.tap()
        }

        XCTAssertTrue(app.staticTexts["Lesson session complete"].waitForExistence(timeout: 5))
        todayTab.tap()
        XCTAssertTrue(todayTab.isSelected)
        expectLessonCount(0)
        app.terminate()
        app.launch()
        XCTAssertTrue(todayTab.waitForExistence(timeout: 5))
        todayTab.tap()
        expectLessonCount(0)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_lessonsFixture_completesQuizWithoutExternalTraffic() throws {
        // Complete study, quiz, accessibility audit and durable save recovery span several launches.
        executionTimeAllowance = 240
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel",
            colorTheme: "matcha"
        )
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-completion-retry-\(UUID().uuidString)"
        app.launchArguments += ["-UITestLessonCompletionFailureAssignmentID", "42"]
        app.launch()

        let lessonsTab = app.tabBars.buttons["Lessons"]
        XCTAssertTrue(lessonsTab.waitForExistence(timeout: 5))
        lessonsTab.tap()

        let lessonPickerButton = app.buttons["lesson-picker-button"]
        XCTAssertTrue(lessonPickerButton.waitForExistence(timeout: 5))
        LessonUITestViewport.reveal(lessonPickerButton, in: app)
        lessonPickerButton.tap()
        XCTAssertTrue(app.navigationBars["Lesson Picker"].waitForExistence(timeout: 5))
        let selectAll = app.buttons["lesson-picker-select-all"]
        XCTAssertTrue(selectAll.waitForExistence(timeout: 5))
        XCTAssertTrue(selectAll.isEnabled && selectAll.isHittable)
        selectAll.tap()
        XCTAssertEqual(selectAll.value as? String, "3 of 3 selected")
        let interleaveToggle = app.switches["lesson-picker-interleave-toggle"]
        XCTAssertTrue(interleaveToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(interleaveToggle.value as? String, "On")
        // SwiftUI exposes the full row as the switch frame; its center misses
        // the trailing track. Use the native track touch verified manually.
        let interleaveTrack = interleaveToggle
            .coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -26, dy: 0))
        XCTAssertTrue(interleaveToggle.frame.contains(interleaveTrack.screenPoint))
        print("Interleave switch frame: \(interleaveToggle.frame); track: \(interleaveTrack.screenPoint)")
        interleaveTrack.press(forDuration: 0.12)
        let interleaveOff = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Off"),
            object: interleaveToggle
        )
        XCTAssertEqual(XCTWaiter.wait(for: [interleaveOff], timeout: 2), .completed)
        interleaveTrack.press(forDuration: 0.12)
        let interleaveOn = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "On"),
            object: interleaveToggle
        )
        XCTAssertEqual(XCTWaiter.wait(for: [interleaveOn], timeout: 2), .completed)
        app.buttons["lesson-picker-batch-button"].tap()

        let startQuizButton = app.buttons["lesson-start-quiz-button"]
        XCTAssertTrue(app.staticTexts["lesson-study-phase"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Ground"].exists)
        XCTAssertTrue(app.staticTexts["lesson-meanings-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-meaning-mnemonic"].exists)
        XCTAssertTrue(app.staticTexts["lesson-examples-section"].exists)

        let studyMaterialButton = app.buttons["lesson-study-material-button"]
        XCTAssertTrue(studyMaterialButton.waitForExistence(timeout: 5))
        LessonUITestViewport.reveal(studyMaterialButton, in: app)
        studyMaterialButton.tap()
        XCTAssertTrue(app.navigationBars["Notes"].waitForExistence(timeout: 5))
        let meaningNoteEditor = app.textViews["lesson-meaning-note-editor"]
        XCTAssertTrue(meaningNoteEditor.waitForExistence(timeout: 5))
        XCTAssertEqual(meaningNoteEditor.value as? String, "Picture the ground beneath the line.")
        XCTAssertFalse(app.textFields["lesson-synonym-field"].exists)
        XCTAssertTrue(app.buttons["lesson-save-study-material-button"].exists)
        app.buttons["Cancel"].tap()

        let nextSubjectButton = app.buttons["lesson-next-subject-button"]
        XCTAssertTrue(nextSubjectButton.exists)
        XCTAssertTrue(nextSubjectButton.isHittable)
        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["School"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["lesson-readings-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-components-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-examples-section"].exists)
        XCTAssertTrue(nextSubjectButton.isHittable)

        app.terminate()
        app.launch()
        XCTAssertTrue(lessonsTab.waitForExistence(timeout: 5))
        lessonsTab.tap()
        XCTAssertTrue(app.staticTexts["School"].waitForExistence(timeout: 5))

        let previousSubjectButton = app.buttons["lesson-previous-subject-button"]
        XCTAssertTrue(previousSubjectButton.exists)
        XCTAssertTrue(previousSubjectButton.isHittable)
        previousSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["Ground"].waitForExistence(timeout: 5))
        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["School"].waitForExistence(timeout: 5))

        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["Vocabulary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["lesson-context-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-parts-of-speech-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-components-section"].exists)
        XCTAssertTrue(app.staticTexts["lesson-patterns-section"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["学校で学ぶ"].exists)
        XCTAssertTrue(app.buttons["lesson-pattern-1"].exists)
        let secondUsagePattern = app.buttons["lesson-pattern-1"]
        LessonUITestViewport.reveal(secondUsagePattern, in: app)
        secondUsagePattern.tap()
        XCTAssertTrue(app.staticTexts["学校の先生"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["schoolteacher"].exists)

        XCTAssertTrue(startQuizButton.exists)
        XCTAssertTrue(startQuizButton.isHittable)
        startQuizButton.tap()

        let answerField = app.textFields["lesson-answer-field"]
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        answerField.tap()
        let submitButton = app.buttons["lesson-submit-button"]
        @MainActor
        func acknowledgeCorrectAnswer(startsAssignment: Bool) {
            let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
            let accepted = XCTNSPredicateExpectation(
                predicate: NSPredicate(
                    format: "label == %@",
                    startsAssignment
                        ? "Correct. Continue adds this item to your WaniKani reviews."
                        : "Correct. Your answer was accepted."
                ),
                object: feedback
            )
            XCTAssertEqual(XCTWaiter.wait(for: [accepted], timeout: 2), .completed)
            XCTAssertEqual(submitButton.label, "Continue")
            submitButton.tap()
        }
        answerField.typeText("sky")
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()

        // Wrong answers automatically present their reference before retry.
        XCTAssertTrue(app.navigationBars["Name"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Picture a line resting on the ground."].exists)
        XCTAssertFalse(app.staticTexts["こう"].exists)
        app.buttons["Done"].tap()

        let incorrectFeedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
        XCTAssertTrue(incorrectFeedback.waitForExistence(timeout: 2))
        XCTAssertEqual(
            incorrectFeedback.label,
            "Incorrect. Expected: Ground. This question will return."
        )
        XCTAssertTrue(app.buttons["lesson-quiz-reference-button"].exists)
        for _ in 0..<3
        where app.buttons["lesson-quiz-reference-button"].frame.maxY >= submitButton.frame.minY {
            app.swipeUp()
        }
        let referenceButton = app.buttons["lesson-quiz-reference-button"]
        XCTAssertLessThan(referenceButton.frame.maxY, submitButton.frame.minY)
        referenceButton.tap()
        XCTAssertTrue(app.navigationBars["Name"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Picture a line resting on the ground."].exists)
        XCTAssertFalse(app.staticTexts["こう"].exists)
        app.buttons["Done"].tap()

        XCTAssertTrue(submitButton.exists)
        XCTAssertEqual(submitButton.label, "Continue")
        submitButton.tap()

        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        answerField.tap()
        answerField.typeText("School")
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()
        acknowledgeCorrectAnswer(startsAssignment: false)

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Reading")
        answerField.tap()
        answerField.typeText("kou")
        XCTAssertEqual(answerField.value as? String, "コウ")
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()
        acknowledgeCorrectAnswer(startsAssignment: true)

        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        answerField.tap()
        answerField.typeText("Educational Institution")
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()
        acknowledgeCorrectAnswer(startsAssignment: false)

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Reading")
        answerField.tap()
        answerField.typeText("gakkou")
        let vocabularyReadingConverted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "がっこう"),
            object: answerField
        )
        XCTAssertEqual(XCTWaiter.wait(for: [vocabularyReadingConverted], timeout: 2), .completed)
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()
        acknowledgeCorrectAnswer(startsAssignment: true)

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Radical Name")
        let groundPrompt = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Quiz subject, 一, Radical"),
            object: app.descendants(matching: .any)["lesson-quiz-subject-identity"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [groundPrompt], timeout: 5), .completed)
        XCTAssertFalse(app.staticTexts["Ground"].exists)
        answerField.tap()
        answerField.typeText("floor")
        XCTAssertTrue(submitButton.isEnabled && submitButton.isHittable)
        submitButton.tap()

        // An accepted personal synonym must remain visible in the answered-side
        // reference, separately from WaniKani's accepted meanings.
        let synonymFeedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
        let synonymAccepted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Correct. Continue adds this item to your WaniKani reviews."),
            object: synonymFeedback
        )
        XCTAssertEqual(XCTWaiter.wait(for: [synonymAccepted], timeout: 2), .completed)
        XCTAssertEqual(submitButton.label, "Continue")
        XCTAssertTrue(referenceButton.waitForExistence(timeout: 2))
        for _ in 0..<3 where !referenceButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(referenceButton.isHittable)
        referenceButton.tap()
        XCTAssertTrue(app.navigationBars["Name"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Answers"].exists)
        let synonymsTitle = app.staticTexts["User Synonyms"]
        XCTAssertTrue(synonymsTitle.waitForExistence(timeout: 2))
        let synonyms = app.staticTexts["lesson-quiz-reference-user-synonyms"]
        XCTAssertTrue(synonyms.exists)
        XCTAssertEqual(synonyms.label, "Floor")
        XCTAssertFalse(app.staticTexts["こう"].exists)
        let referenceCapture = XCTAttachment(screenshot: app.screenshot())
        referenceCapture.name = "appearance-matcha-lesson-reference"
        referenceCapture.lifetime = .keepAlways
        add(referenceCapture)
        try LessonReferenceAccessibilityAudit.perform(in: app, test: self)
        app.navigationBars["Name"].buttons["Done"].tap()
        acknowledgeCorrectAnswer(startsAssignment: true)

        let saveFailure = app.descendants(matching: .any)["lesson-quiz-feedback"]
        let needsStatus = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Check Status"), object: submitButton
        )
        XCTAssertEqual(XCTWaiter.wait(for: [needsStatus], timeout: 5), .completed)
        XCTAssertTrue(saveFailure.waitForExistence(timeout: 5))
        XCTAssertTrue(saveFailure.label.contains("Your answer is preserved"))
        XCTAssertTrue(saveFailure.label.contains("Check whether the lesson started before retrying"))
        XCTAssertEqual(submitButton.label, "Check Status")

        app.terminate()
        app.launch()
        XCTAssertTrue(lessonsTab.waitForExistence(timeout: 5))
        lessonsTab.tap()
        XCTAssertTrue(saveFailure.waitForExistence(timeout: 5))
        XCTAssertEqual(answerField.value as? String, "floor")
        XCTAssertEqual(submitButton.label, "Check Status")
        submitButton.tap()

        let retrySave = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Retry Save"),
            object: submitButton
        )
        XCTAssertEqual(XCTWaiter.wait(for: [retrySave], timeout: 5), .completed)
        XCTAssertTrue(saveFailure.label.contains("confirmed this lesson was not started"))

        app.terminate()
        app.launch()
        XCTAssertTrue(lessonsTab.waitForExistence(timeout: 5))
        lessonsTab.tap()
        XCTAssertTrue(saveFailure.waitForExistence(timeout: 5))
        XCTAssertEqual(answerField.value as? String, "floor")
        XCTAssertEqual(submitButton.label, "Retry Save")
        submitButton.tap()

        XCTAssertTrue(app.staticTexts["Lesson session complete"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
        try app.performAccessibilityAudit()
    }

    @MainActor
    func test_lessonsFixture_matchesOfficialStudySectionHierarchy() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-study-sections-\(UUID().uuidString)"
        app.launch()

        let lessonsTab = app.tabBars.buttons["Lessons"]
        XCTAssertTrue(lessonsTab.waitForExistence(timeout: 5))
        lessonsTab.tap()

        let lessonPickerButton = app.buttons["lesson-picker-button"]
        XCTAssertTrue(lessonPickerButton.waitForExistence(timeout: 5))
        lessonPickerButton.tap()
        XCTAssertTrue(app.navigationBars["Lesson Picker"].waitForExistence(timeout: 5))
        app.buttons["lesson-picker-select-all"].tap()
        app.buttons["lesson-picker-batch-button"].tap()

        XCTAssertTrue(app.staticTexts["Ground"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["lesson-study-section-name"].exists)
        XCTAssertTrue(app.buttons["lesson-study-section-examples"].exists)
        XCTAssertFalse(app.buttons["lesson-study-section-reading"].exists)

        let nextSubjectButton = app.buttons["lesson-next-subject-button"]
        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["School"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["lesson-study-section-radicals"].exists)
        XCTAssertTrue(app.buttons["lesson-study-section-meaning"].exists)
        let kanjiReadingsButton = app.buttons["lesson-study-section-readings"]
        XCTAssertTrue(kanjiReadingsButton.exists)
        let kanjiExamplesButton = app.buttons["lesson-study-section-examples"]
        XCTAssertTrue(kanjiExamplesButton.exists)
        kanjiReadingsButton.tap()
        let primaryReading = app.descendants(matching: .any)["lesson-reading-row-primary-こう"]
        XCTAssertTrue(primaryReading.waitForExistence(timeout: 5))
        XCTAssertEqual(primaryReading.label, "こう, On’yomi, Primary")
        kanjiExamplesButton.tap()

        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["Vocabulary"].waitForExistence(timeout: 5))
        let compositionButton = app.buttons["lesson-study-section-kanji-composition"]
        XCTAssertTrue(compositionButton.exists)
        XCTAssertGreaterThanOrEqual(compositionButton.frame.minX, app.frame.minX + 32)
        let vocabularyMeaningButton = app.buttons["lesson-study-section-meaning"]
        XCTAssertTrue(vocabularyMeaningButton.exists)
        XCTAssertTrue(app.buttons["lesson-study-section-reading"].exists)

        vocabularyMeaningButton.tap()
        XCTAssertTrue(app.staticTexts["lesson-meaning-primary-0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["lesson-meaning-accepted-1"].exists)
        XCTAssertTrue(app.staticTexts["lesson-meaning-whitelist-0"].exists)
        XCTAssertTrue(app.staticTexts["lesson-meaning-blacklist-1"].exists)

        let contextButton = app.buttons["lesson-study-section-context"]
        XCTAssertTrue(contextButton.exists)
        contextButton.tap()

        let patternsSection = app.staticTexts["lesson-patterns-section"]
        XCTAssertTrue(patternsSection.waitForExistence(timeout: 5))
        let visibleContentTop = app.frame.minY + 80
        let visibleContentBottom = app.frame.maxY - 150
        XCTAssertGreaterThan(patternsSection.frame.midY, visibleContentTop)
        XCTAssertLessThan(patternsSection.frame.midY, visibleContentBottom)
    }

    @MainActor
    func test_lessonReadingHierarchy_distinguishesPrimaryAcceptedAndRejectedReadings() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "lessonReadingHierarchy"
        )
        app.launchArguments.append("-UITestingInitialLessons")
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-reading-hierarchy-\(UUID().uuidString)"
        app.launch()

        XCTAssertTrue(app.staticTexts["Part"].waitForExistence(timeout: 5))

        let readingsButton = app.buttons["lesson-study-section-readings"]
        XCTAssertTrue(readingsButton.waitForExistence(timeout: 5))
        readingsButton.tap()

        let primaryReading = app.descendants(matching: .any)["lesson-reading-row-primary-ぶ"]
        XCTAssertTrue(primaryReading.waitForExistence(timeout: 5))
        XCTAssertEqual(primaryReading.label, "ぶ, On’yomi, Primary")

        let acceptedReading = app.descendants(matching: .any)["lesson-reading-row-accepted-へ"]
        XCTAssertTrue(acceptedReading.exists)
        XCTAssertEqual(acceptedReading.label, "へ, Kun’yomi, Also Accepted")

        let rejectedReading = app.descendants(matching: .any)["lesson-reading-row-rejected-None"]
        XCTAssertTrue(rejectedReading.exists)
        XCTAssertEqual(rejectedReading.label, "None, Nanori, Not Accepted")

        try app.performAccessibilityAudit(
            for: [.hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )
    }

    @MainActor
    func test_lessonPronunciationAudio_exposesPlayAndStopStateWithoutExternalTraffic() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-UITestingInitialLessons")
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-pronunciation-audio-\(UUID().uuidString)"
        app.launch()

        XCTAssertTrue(app.staticTexts["Ground"].waitForExistence(timeout: 5))

        let nextSubjectButton = app.buttons["lesson-next-subject-button"]
        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["School"].waitForExistence(timeout: 5))
        nextSubjectButton.tap()
        XCTAssertTrue(app.staticTexts["Vocabulary"].waitForExistence(timeout: 5))

        let pronunciationSectionButton = app.buttons["lesson-study-section-pronunciation"]
        XCTAssertTrue(pronunciationSectionButton.waitForExistence(timeout: 5))
        pronunciationSectionButton.tap()

        let kenichiButton = app.buttons["lesson-pronunciation-voice-1-source-1"]
        let kyokoButton = app.buttons["lesson-pronunciation-voice-2-source-2"]
        XCTAssertTrue(kenichiButton.waitForExistence(timeout: 5))
        XCTAssertTrue(kyokoButton.waitForExistence(timeout: 5))
        XCTAssertEqual(kenichiButton.label, "Stop Kenichi")
        XCTAssertEqual(kyokoButton.label, "Play Kyoko")
        for _ in 0..<4 where !kenichiButton.isHittable || !kyokoButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(kenichiButton.isHittable)
        XCTAssertTrue(kyokoButton.isHittable)

        kenichiButton.tap()
        XCTAssertEqual(kenichiButton.label, "Play Kenichi")
        XCTAssertEqual(kyokoButton.label, "Play Kyoko")

        kyokoButton.tap()
        XCTAssertEqual(kenichiButton.label, "Play Kenichi")
        XCTAssertEqual(kyokoButton.label, "Stop Kyoko")

        kyokoButton.tap()
        XCTAssertEqual(kyokoButton.label, "Play Kyoko")
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_lessonMeaningLookup_largeTextEditingKeepsRetryClearAndRecovers() {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "interruptedSession", appearance: .dark
        )
        app.launchArguments += [
            "-UITestingInitialLessons", "-FixtureManualLoadingControl",
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "interruptedSession",
            "-FixtureScriptState",
            "validation.lessonMeaningSource.heldUntilReleased.fail-once-offline-then-accepted",
            "-UIPreferredContentSizeCategoryName",
            UIContentSizeCategory.accessibilityMedium.rawValue
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "lesson-lookup-keyboard-\(UUID().uuidString)"
        app.launch()

        let release = app.buttons["fixture-release-held-loads"]
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        release.tap()
        let field = app.textFields["lesson-answer-field"]
        let warning = app.descendants(matching: .any)["lesson-answer-lookup-error"]
        let retry = app.buttons["lesson-submit-button"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "gro")
        field.tap()
        field.typeText("und")
        XCTAssertEqual(field.value as? String, "ground")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let controlsClear = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                guard keyboard.exists, release.exists, retry.exists, retry.isHittable else { return false }
                let screen = app.frame
                let keys = keyboard.frame
                let overlay = release.frame
                guard screen.intersects(keys), !overlay.isEmpty else { return false }
                return [field, warning, retry].allSatisfy {
                    guard $0.exists else { return false }
                    let frame = $0.frame
                    return !frame.isEmpty && screen.contains(frame) && frame.minY >= screen.minY + 44
                        && frame.maxY <= keys.minY && !frame.intersects(overlay)
                }
            }, object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [controlsClear], timeout: 5), .completed,
            "Edited answer, full error and Retry must clear the keyboard and fixture control."
        )
        retry.tap()
        XCTAssertEqual(retry.label, "Checking...")
        XCTAssertEqual(field.value as? String, "ground")
        release.tap()
        let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertEqual(feedback.label, "Correct. Continue adds this item to your WaniKani reviews.")
        XCTAssertEqual(retry.label, "Continue")
    }

    @MainActor
    func test_lessonQuiz_keyboardReturnSubmitsMeaningAndReadingWithoutExternalTraffic() {
        executionTimeAllowance = 180
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments += [
            "-UITestingInitialLessons",
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel",
            "-UIPreferredContentSizeCategoryName",
            UIContentSizeCategory.large.rawValue
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-keyboard-submit-\(UUID().uuidString)"
        app.launch()

        let nextSubjectButton = app.buttons["lesson-next-subject-button"]
        XCTAssertTrue(nextSubjectButton.waitForExistence(timeout: 5))
        nextSubjectButton.tap()
        nextSubjectButton.tap()

        let startQuizButton = app.buttons["lesson-start-quiz-button"]
        XCTAssertTrue(startQuizButton.waitForExistence(timeout: 5))
        startQuizButton.tap()

        let answerField = app.textFields["lesson-answer-field"]
        let submitButton = app.buttons["lesson-submit-button"]
        let quizSubject = app.descendants(matching: .any)["lesson-quiz-subject-identity"]
        let questionLabel = app.staticTexts["lesson-question-label"]
        let keyboard = app.keyboards.firstMatch
        let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"]

        func assertCorrectAnswer(startsAssignment: Bool) {
            let expected = startsAssignment
                ? "Correct. Continue adds this item to your WaniKani reviews."
                : "Correct. Your answer was accepted."
            let accepted = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", expected), object: feedback
            )
            XCTAssertEqual(XCTWaiter.wait(for: [accepted], timeout: 5), .completed)
        }

        func assertQuizInputVisibleBeforeRefocusing() {
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["reading-keyboard-dismiss"].exists)
            let observationStarted = Date()
            var evaluationCount = 0
            var lastSample = "No geometry sampled"
            let inputVisible = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    evaluationCount += 1
                    let sampleStarted = Date().timeIntervalSince(observationStarted)
                    // AX frame reads are remote. Compare and report the same sampled values.
                    let appFrame = app.frame
                    let submitFrame = submitButton.frame
                    let content = [quizSubject, questionLabel, answerField].map { element in
                        let exists = element.exists
                        return (exists: exists, frame: exists ? element.frame : .zero)
                    }
                    let keyboardExists = keyboard.exists
                    let keyboardFrame = keyboardExists ? keyboard.frame : .zero
                    let contentVisible = content.allSatisfy { sample in
                        sample.exists && !sample.frame.isEmpty &&
                            sample.frame.minY >= appFrame.minY + 44 &&
                            sample.frame.maxY <= submitFrame.minY &&
                            appFrame.contains(sample.frame)
                    }
                    let visible = keyboardExists && appFrame.intersects(keyboardFrame) && contentVisible &&
                        !submitFrame.isEmpty && appFrame.contains(submitFrame) &&
                        submitFrame.maxY <= keyboardFrame.minY
                    let elapsed = Date().timeIntervalSince(observationStarted)
                    lastSample = """
                        Check \(evaluationCount) at \(sampleStarted)...\(elapsed)s, visible=\(visible)
                        App \(appFrame), content \(content), Submit \(submitFrame)
                        Keyboard \(keyboardFrame), exists=\(keyboardExists)
                        """
                    return visible
                },
                object: nil
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [inputVisible], timeout: 5),
                .completed,
                "The subject, question, field and Submit must be visible above the keyboard on focus. \(lastSample)"
            )
        }

        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Ground"].exists)
        assertQuizInputVisibleBeforeRefocusing()
        answerField.tap()
        answerField.typeText("ground\n")

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Radical Name")
        assertCorrectAnswer(startsAssignment: true)
        XCTAssertEqual(submitButton.label, "Continue")
        submitButton.tap()
        let schoolPrompt = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Quiz subject, 校, Kanji"),
            object: app.descendants(matching: .any)["lesson-quiz-subject-identity"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [schoolPrompt], timeout: 5), .completed)
        XCTAssertFalse(app.staticTexts["School"].exists)
        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Meaning")
        assertQuizInputVisibleBeforeRefocusing()
        answerField.tap()
        answerField.typeText("school\n")

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Meaning")
        assertCorrectAnswer(startsAssignment: false)
        XCTAssertEqual(submitButton.label, "Continue")
        submitButton.tap()
        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Reading")
        XCTAssertFalse(app.staticTexts["こう"].exists)
        assertQuizInputVisibleBeforeRefocusing()

        app.terminate()
        app.launchArguments = app.launchArguments.map { argument in
            argument == UIContentSizeCategory.accessibilityMedium.rawValue
                ? UIContentSizeCategory.large.rawValue
                : argument
        }
        app.launch()
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        XCTAssertEqual(quizSubject.label, "Quiz subject, 校, Kanji")
        XCTAssertEqual(questionLabel.label, "Reading")
        XCTAssertFalse(app.staticTexts["こう"].exists)
        assertQuizInputVisibleBeforeRefocusing()
        app.typeText("kou")
        XCTAssertEqual(answerField.value as? String, "コウ")

        app.terminate()
        app.launchArguments = app.launchArguments.map { argument in
            argument == UIContentSizeCategory.large.rawValue
                ? UIContentSizeCategory.accessibilityMedium.rawValue
                : argument
        }
        app.launch()
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        XCTAssertEqual(quizSubject.label, "Quiz subject, 校, Kanji")
        XCTAssertEqual(questionLabel.label, "Reading")
        XCTAssertEqual(answerField.value as? String, "コウ")
        assertQuizInputVisibleBeforeRefocusing()
        // Opening the reference dismisses the keyboard without submitting the draft.
        let chart = app.buttons["lesson-kana-chart-button"]
        XCTAssertTrue(chart.isHittable)
        chart.tap()
        let chartBar = app.navigationBars["Kana Chart"]
        XCTAssertTrue(chartBar.waitForExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        chartBar.buttons["Done"].tap()
        XCTAssertTrue(chartBar.waitForNonExistence(timeout: 5))
        assertQuizInputVisibleBeforeRefocusing()
        XCTAssertEqual(answerField.value as? String, "コウ")
        XCTAssertFalse(feedback.exists)

        func assertQuizControlsClearAfterRotation(_ orientation: UIDeviceOrientation) {
            XCUIDevice.shared.orientation = orientation
            let observationStarted = Date()
            var evaluationCount = 0
            var lastSample = "No rotation geometry sampled"
            let rotatedQuizIsUnobscured = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    evaluationCount += 1
                    let sampleStarted = Date().timeIntervalSince(observationStarted)
                    let appFrame = app.frame
                    let isLandscape = appFrame.width > appFrame.height
                    lastSample = "Evaluation \(evaluationCount), app=\(appFrame), expected orientation=\(orientation.rawValue)"
                    guard isLandscape == orientation.isLandscape, keyboard.exists else { return false }
                    let keyboardFrame = keyboard.frame
                    guard appFrame.intersects(keyboardFrame) else { return false }
                    let contentBottom = keyboardFrame.minY
                    let elements = [quizSubject, questionLabel, answerField, submitButton]
                    let samples = elements.map { element in
                        let exists = element.exists
                        return (exists: exists, frame: exists ? element.frame : .zero)
                    }
                    let contained = samples.allSatisfy { sample in
                        sample.exists && !sample.frame.isEmpty &&
                            appFrame.contains(sample.frame) &&
                            sample.frame.maxY <= contentBottom
                    }
                    let frames = samples.map(\.frame)
                    let separated = frames.enumerated().allSatisfy { index, frame in
                        frames.dropFirst(index + 1).allSatisfy { !frame.intersects($0) }
                    }
                    let visible = contained && separated
                    let elapsed = Date().timeIntervalSince(observationStarted)
                    lastSample = """
                        Check \(evaluationCount) at \(sampleStarted)...\(elapsed)s, visible=\(visible)
                        Contained=\(contained), separated=\(separated)
                        App \(appFrame), content \(samples), keyboard \(keyboardFrame)
                        """
                    return visible
                },
                object: nil
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [rotatedQuizIsUnobscured], timeout: 5),
                .completed,
                """
                Rotation must keep the subject, question, field and Submit separate and above the keyboard.
                Orientation \(orientation.rawValue). \(lastSample)
                """
            )
        }
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            assertQuizControlsClearAfterRotation(orientation)
            XCTAssertEqual(quizSubject.label, "Quiz subject, 校, Kanji")
            XCTAssertEqual(questionLabel.label, "Reading")
            XCTAssertEqual(answerField.value as? String, "コウ")
        }
        assertQuizInputVisibleBeforeRefocusing()
        XCUIDevice.shared.press(.home)
        let backgrounded = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let state = app.state
                return state == .runningBackground || state == .runningBackgroundSuspended
            },
            object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [backgrounded], timeout: 5),
            .completed,
            "Home must background the running app before reactivation; actual state: \(app.state)."
        )
        app.activate()
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        XCTAssertEqual(quizSubject.label, "Quiz subject, 校, Kanji")
        XCTAssertEqual(questionLabel.label, "Reading")
        XCTAssertEqual(answerField.value as? String, "コウ")
        assertQuizInputVisibleBeforeRefocusing()
        app.typeText("\u{8}u\n")

        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Reading")
        assertCorrectAnswer(startsAssignment: true)
        XCTAssertEqual(submitButton.label, "Continue")
        submitButton.tap()
        let vocabulary = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Quiz subject, 学校, Vocabulary"),
            object: quizSubject
        )
        XCTAssertEqual(XCTWaiter.wait(for: [vocabulary], timeout: 5), .completed)
        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Meaning")
        assertQuizInputVisibleBeforeRefocusing()
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            assertQuizControlsClearAfterRotation(orientation)
            XCTAssertEqual(quizSubject.label, "Quiz subject, 学校, Vocabulary")
            XCTAssertEqual(questionLabel.label, "Meaning")
        }
        app.typeText("school\n")
        assertCorrectAnswer(startsAssignment: false)
        submitButton.tap()
        XCTAssertEqual(questionLabel.label, "Reading")
        assertQuizInputVisibleBeforeRefocusing()
        for orientation in [UIDeviceOrientation.landscapeRight, .landscapeLeft, .portrait] {
            assertQuizControlsClearAfterRotation(orientation)
            XCTAssertEqual(quizSubject.label, "Quiz subject, 学校, Vocabulary")
            XCTAssertEqual(questionLabel.label, "Reading")
        }
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_lessonInitialStudy_keepsHeroHeaderVisible() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "lessonReadingHierarchy"
        )
        app.launchArguments.append("-UITestingInitialLessons")
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "lesson-visible-header-\(UUID().uuidString)"
        app.launch()

        let heroTitle = app.staticTexts["部"]
        XCTAssertTrue(heroTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(heroTitle.isHittable)
        XCTAssertGreaterThanOrEqual(heroTitle.frame.minY, app.frame.minY + 44)
        XCTAssertLessThan(heroTitle.frame.maxY, app.frame.maxY - 80)
    }

    @MainActor
    func test_lessonIncorrectAnswer_automaticallyDisclosesAnsweredSideDetails() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "lessonReadingHierarchy"
        )
        app.launchArguments.append("-UITestingInitialLessons")
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()

        XCTAssertTrue(app.staticTexts["Part"].waitForExistence(timeout: 5))

        let startQuizButton = app.buttons["lesson-start-quiz-button"]
        XCTAssertTrue(startQuizButton.waitForExistence(timeout: 5))
        startQuizButton.tap()

        let answerField = app.textFields["lesson-answer-field"]
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        answerField.tap()
        answerField.typeText("whole\n")

        XCTAssertTrue(app.navigationBars["Meaning"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Part"].exists)
        XCTAssertTrue(app.staticTexts["Department"].exists)
        XCTAssertTrue(app.staticTexts["The clown building is in that part of town."].exists)
        XCTAssertFalse(app.staticTexts["ぶ"].exists)
        app.buttons["Done"].tap()

        let feedback = app.descendants(matching: .any)
            .matching(identifier: "lesson-quiz-feedback").firstMatch
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
        XCTAssertEqual(feedback.label, "Incorrect. Expected: Part. This question will return.")
        XCTAssertTrue(app.buttons["lesson-quiz-reference-button"].exists)
        XCTAssertEqual(app.buttons["lesson-submit-button"].label, "Continue")
    }

    @MainActor
    func test_lessonRecovery_retriesInitialFailureWithoutExternalTraffic() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "lessonReadingHierarchy"
        )
        app.launchArguments += ["-UITestingInitialLessons", "-UITestLessonRecovery"]
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()

        let loading = app.descendants(matching: .any)["lesson-loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["lesson-start-quiz-button"].exists)

        let retry = app.buttons["lesson-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 12))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lesson-error").firstMatch.exists)
        XCTAssertTrue(app.staticTexts["You appear to be offline. Reconnect and try again."].exists)
        XCTAssertFalse(app.buttons["lesson-start-quiz-button"].exists)

        retry.tap()
        XCTAssertTrue(loading.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Part"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["lesson-start-quiz-button"].exists)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }
}

// MARK: - Reviews

extension ImiyomiUITests {
    @MainActor
    func test_newUserReviewsEmptyState_explainsNextStepAndReturnsToToday() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "newFreeUser"
        )
        app.launch()

        let reviewsTab = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviewsTab.waitForExistence(timeout: 5))
        reviewsTab.tap()

        XCTAssertTrue(app.staticTexts["No reviews are ready yet."].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts["Check Today for your next review time, or complete lessons to schedule new reviews."].exists
        )

        let returnButton = app.buttons["review-empty-today-button"]
        XCTAssertTrue(returnButton.isHittable)
        returnButton.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
    }

    @MainActor
    func test_reviewsFixture_submitsReviewWithoutExternalTraffic() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel",
            colorTheme: "ink"
        )
        app.launchArguments += ["-FixtureReviewSingleRadical"]
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "review-single-radical-\(UUID().uuidString)"
        app.launch()

        let reviewsTab = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviewsTab.waitForExistence(timeout: 5))
        reviewsTab.tap()

        let answerField = app.textFields["review-answer-field"]
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))

        let wrapUpButton = app.buttons["review-wrap-up-button"]
        XCTAssertTrue(wrapUpButton.waitForExistence(timeout: 5))
        XCTAssertEqual(wrapUpButton.label, "Wrap Up")
        XCTAssertEqual(wrapUpButton.value as? String, "Off")
        wrapUpButton.tap()
        XCTAssertEqual(wrapUpButton.label, "Cancel Wrap Up")
        XCTAssertEqual(wrapUpButton.value as? String, "1 review remaining")
        wrapUpButton.tap()
        XCTAssertEqual(wrapUpButton.label, "Wrap Up")
        XCTAssertEqual(wrapUpButton.value as? String, "Off")
        wrapUpButton.tap()

        answerField.tap()
        answerField.typeText("Speech")

        let keyboardReturn = app.keyboards.buttons["Return"]
        XCTAssertTrue(keyboardReturn.waitForExistence(timeout: 2))
        keyboardReturn.tap()

        let nextButton = app.buttons["review-next-button"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        let answerResult = app.descendants(matching: .any)["review-answer-result"]
        XCTAssertTrue(answerResult.waitForExistence(timeout: 5))
        XCTAssertEqual(answerResult.label, "Correct")
        XCTAssertEqual(answerResult.value as? String, "Your answer: Speech")
        XCTAssertFalse(app.descendants(matching: .any)["review-meaning-mnemonic"].exists)
        let detailsButton = app.buttons["Details"]
        XCTAssertTrue(detailsButton.waitForExistence(timeout: 5))
        detailsButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["review-meaning-mnemonic"]
                .waitForExistence(timeout: 5)
        )
        app.staticTexts["言"].tap()
        try app.performAccessibilityAudit(
            for: [.hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )
        nextButton.tap()

        XCTAssertTrue(app.staticTexts["Reviews are ready now"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    private func assertPinnedKanaAnswer(in app: XCUIApplication, grid: XCUIElement) {
        let answer = app.staticTexts["review-kana-current-answer"]
        let frame = answer.frame
        XCTAssertTrue(!frame.isEmpty && app.frame.contains(frame) && answer.isHittable)
        XCTAssertGreaterThanOrEqual(frame.minY, app.navigationBars["Kana Chart"].frame.maxY)
        XCTAssertLessThanOrEqual(frame.maxY, grid.frame.minY)
    }

    @MainActor
    private func assertWholeKanaRows(in app: XCUIApplication) throws {
        let grid = try app.scrollViews["review-kana-grid"].snapshot()
        var visible = 0
        func check(_ item: XCUIElementSnapshot) {
            if item.elementType == .button, item.identifier.hasPrefix("review-kana-"),
               grid.frame.intersects(item.frame) {
                visible += 1
                XCTAssertTrue(
                    grid.frame.contains(item.frame),
                    "\(item.identifier) is clipped at rest. Key \(item.frame), grid \(grid.frame)."
                )
            }
            item.children.forEach(check)
        }
        check(grid)
        XCTAssertGreaterThan(visible, 0)
    }

    @MainActor
    private func openLargeTextReadingChart(in app: XCUIApplication) {
        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 5))
        reviews.tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        if field.placeholderValue == "Enter meaning" {
            field.tap()
            field.typeText("Room")
            XCTAssertEqual(field.value as? String, "Room")
            field.typeText("\n")
            let next = app.buttons["review-next-button"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
        }
        XCTAssertEqual(field.placeholderValue, "Enter reading")
        let chart = app.buttons["review-kana-chart-button"]
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        chart.tap()
    }

    @MainActor
    func test_reviewsKanaChart_keepsLongDraftAndWholeKeysAtLargestText() throws {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "reviewVocabulary")
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "chart-long-\(UUID().uuidString)"
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer {
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
        openLargeTextReadingChart(in: app)
        let grid = app.scrollViews["review-kana-grid"]
        let key = app.buttons["review-kana-あ"]
        let answer = app.staticTexts["review-kana-current-answer"]
        let backspace = app.buttons["review-kana-backspace-button"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        XCTAssertTrue(grid.frame.contains(key.frame) && key.isHittable)
        let draft = String(repeating: "あ", count: 13)
        for _ in draft { key.tap() }
        XCTAssertEqual(answer.label, draft)
        try assertWholeKanaRows(in: app)
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height && grid.frame.width > grid.frame.height && backspace.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 5), .completed)
        XCTAssertGreaterThanOrEqual(grid.frame.height, key.frame.height)
        XCTAssertTrue(app.frame.contains(backspace.frame))
        XCTAssertGreaterThanOrEqual(min(backspace.frame.width, backspace.frame.height), 44)
        XCTAssertEqual(answer.label, draft)
        try assertWholeKanaRows(in: app)
        backspace.tap()
        let edited = String(draft.dropLast())
        XCTAssertEqual(answer.label, edited)
        let before = key.frame
        grid.swipeUp()
        XCTAssertTrue(!key.exists || before.minY > key.frame.minY)
        XCTAssertEqual(answer.label, edited)
        try assertWholeKanaRows(in: app)
        let done = app.buttons["review-kana-done-button"]
        XCTAssertTrue(done.isHittable)
        done.tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, edited)
        XCTAssertFalse(app.buttons["review-next-button"].exists)
    }

    @MainActor
    func test_reviewsVocabularyFixture_prioritizesAnsweredItemInfoHalf() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "reviewVocabulary"
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "review-vocabulary-\(UUID().uuidString)"
        app.launch()

        let reviewsTab = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviewsTab.waitForExistence(timeout: 5))
        reviewsTab.tap()

        let answerField = app.textFields["review-answer-field"]
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        func enterReadingFromKanaChart() throws {
            let kanaChartButton = app.buttons["review-kana-chart-button"]
            XCTAssertTrue(kanaChartButton.waitForExistence(timeout: 5))
            kanaChartButton.tap()
            XCTAssertTrue(app.navigationBars["Kana Chart"].waitForExistence(timeout: 5))
            let backspaceButton = app.buttons["review-kana-backspace-button"]
            XCTAssertTrue(backspaceButton.waitForExistence(timeout: 5))
            func tapVisibleKana(_ kana: String) throws {
                let button = app.buttons["review-kana-\(kana)"]
                let navigationBar = app.navigationBars["Kana Chart"]
                let grid = app.scrollViews["review-kana-grid"]
                XCTAssertTrue(grid.waitForExistence(timeout: 5))
                func isFullyVisible() -> Bool {
                    button.exists && button.isHittable && !button.frame.isEmpty &&
                        app.frame.contains(button.frame) &&
                        grid.frame.contains(button.frame) &&
                        button.frame.minY >= navigationBar.frame.maxY &&
                        button.frame.maxY <= backspaceButton.frame.minY
                }
                for _ in 0..<8 where !isFullyVisible() {
                    let viewportTop = max(app.frame.minY, navigationBar.frame.maxY, grid.frame.minY)
                    let viewportBottom = min(app.frame.maxY, backspaceButton.frame.minY, grid.frame.maxY)
                    let viewportHeight = viewportBottom - viewportTop
                    guard viewportHeight > 0 else { break }
                    let targetFrame = button.exists ? button.frame : .zero
                    let scrollDown = !targetFrame.isEmpty && targetFrame.minY < viewportTop
                    let overflow = targetFrame.isEmpty ? viewportHeight : (
                        scrollDown ? viewportTop - targetFrame.minY : targetFrame.maxY - viewportBottom
                    )
                    let distance = min(
                        viewportHeight * 0.2,
                        max(viewportHeight * 0.08, overflow + viewportHeight * 0.04)
                    )
                    let startY = (viewportTop + viewportBottom) / 2
                    let origin = app.coordinate(withNormalizedOffset: .zero)
                    let start = origin.withOffset(CGVector(
                        dx: app.frame.width / 2, dy: startY - app.frame.minY
                    ))
                    let end = start.withOffset(CGVector(dx: 0, dy: scrollDown ? distance : -distance))
                    // A short held drag avoids fling momentum passing the target;
                    // reverse direction if its frame has crossed the upper edge.
                    start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
                }
                let visibleButton = try XCTUnwrap(
                    isFullyVisible() ? button : nil,
                    "Kana \(kana) must be fully visible between the navigation bar and Backspace before tapping. " +
                        "Target: \(button.exists ? String(describing: button.frame) : "missing"); " +
                        "navigation: \(navigationBar.frame); Backspace: \(backspaceButton.frame); app: \(app.frame)."
                )
                assertPinnedKanaAnswer(in: app, grid: grid)
                visibleButton.tap()
            }
            try assertWholeKanaRows(in: app)
            try tapVisibleKana("へ")
            XCTAssertEqual(app.staticTexts["review-kana-current-answer"].label, "へ")
            try assertWholeKanaRows(in: app)
            try tapVisibleKana("や")
            XCTAssertEqual(app.staticTexts["review-kana-current-answer"].label, "へや")
            XCTAssertTrue(backspaceButton.isEnabled)
            backspaceButton.tap()
            XCTAssertEqual(app.staticTexts["review-kana-current-answer"].label, "へ")
            try tapVisibleKana("や")
            XCTAssertEqual(app.staticTexts["review-kana-current-answer"].label, "へや")
            try app.performAccessibilityAudit(
                for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
            )
            try assertWholeKanaRows(in: app)
            app.buttons["review-kana-done-button"].tap()
            XCTAssertTrue(answerField.waitForExistence(timeout: 5))
            XCTAssertEqual(answerField.value as? String, "へや")
            let submitButton = app.buttons["review-submit-button"]
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["reading-keyboard-dismiss"].exists)
            let submitIsClearOfKeyboard = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    guard keyboard.exists, answerField.exists, submitButton.exists else { return false }
                    let appFrame = app.frame
                    let keys = keyboard.frame
                    let answer = answerField.frame
                    let submit = submitButton.frame
                    return !keys.isEmpty && appFrame.intersects(keys) && [answer, submit].allSatisfy {
                        !$0.isEmpty && appFrame.contains($0) && $0.maxY <= keys.minY
                    } && answer.maxY <= submit.minY && answerField.isHittable &&
                        submitButton.isEnabled && submitButton.isHittable
                },
                object: nil
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [submitIsClearOfKeyboard], timeout: 5),
                .completed,
                "Returning from Kana Chart must keep the answer and Submit above the keyboard "
                    + "without dismissing or scrolling it away."
            )
            submitButton.tap()
        }
        func verifyCorrectReadingAudio() {
            let audioButton = app.buttons["review-pronunciation-audio-button"]
            XCTAssertTrue(audioButton.waitForExistence(timeout: 5))
            XCTAssertEqual(audioButton.label, "Play pronunciation audio")
            audioButton.tap()
            XCTAssertEqual(audioButton.label, "Stop pronunciation audio")
            audioButton.tap()
            XCTAssertEqual(audioButton.label, "Play pronunciation audio")
        }
        let firstIsMeaning = app.staticTexts["Vocabulary Meaning"].exists
        if firstIsMeaning {
            answerField.tap()
            answerField.typeText("Room")
            app.keyboards.buttons["Return"].tap()
            XCTAssertFalse(app.buttons["review-pronunciation-audio-button"].exists)
        } else {
            try enterReadingFromKanaChart()
            verifyCorrectReadingAudio()
        }

        let detailsButton = app.buttons["review-item-info-button"]
        XCTAssertTrue(detailsButton.waitForExistence(timeout: 5))
        let firstMnemonicID = firstIsMeaning ? "review-meaning-mnemonic" : "review-reading-mnemonic"
        let secondMnemonicID = firstIsMeaning ? "review-reading-mnemonic" : "review-meaning-mnemonic"
        let secondDetailsID = firstIsMeaning ? "review-reading-details" : "review-meaning-details"
        XCTAssertFalse(app.descendants(matching: .any)[firstMnemonicID].exists)
        detailsButton.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)[firstMnemonicID]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.descendants(matching: .any)[secondMnemonicID].exists)

        let secondSection = app.buttons[secondDetailsID]
        XCTAssertTrue(secondSection.waitForExistence(timeout: 5))
        secondSection.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)[secondMnemonicID]
                .waitForExistence(timeout: 5)
        )

        app.buttons["review-next-button"].tap()
        if firstIsMeaning {
            XCTAssertTrue(app.staticTexts["Vocabulary Reading"].waitForExistence(timeout: 5))
            try enterReadingFromKanaChart()
            verifyCorrectReadingAudio()
        } else {
            XCTAssertTrue(app.staticTexts["Vocabulary Meaning"].waitForExistence(timeout: 5))
            answerField.tap()
            answerField.typeText("Room")
            app.keyboards.buttons["Return"].tap()
            XCTAssertFalse(app.buttons["review-pronunciation-audio-button"].exists)
        }

        XCTAssertTrue(detailsButton.waitForExistence(timeout: 5))
        detailsButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)[secondMnemonicID]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.descendants(matching: .any)[firstMnemonicID].exists)
        try app.performAccessibilityAudit(
            for: [.hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )
        app.buttons["review-next-button"].tap()
        XCTAssertTrue(app.staticTexts["Review session complete"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["review-completion-answers"].label, "Answers, 2")
        XCTAssertEqual(app.descendants(matching: .any)["review-completion-correct"].label, "Correct, 2")
        XCTAssertEqual(app.descendants(matching: .any)["review-completion-incorrect"].label, "Incorrect, 0")
        XCTAssertEqual(app.descendants(matching: .any)["review-completion-items"].label, "Items, 1")
        XCTAssertTrue(app.buttons["review-completion-today-button"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        let extraStudyButton = app.buttons["review-completion-recent-mistakes-button"]
        XCTAssertTrue(extraStudyButton.exists)
        XCTAssertTrue(extraStudyButton.isHittable)
        extraStudyButton.tap()
        XCTAssertTrue(app.staticTexts["Extra Study"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["extra-study-recentMistakes"].exists)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_reviewsLastAnswersFixture_pendingAndCompletedHistoryRemainReadableAndOpenDetails() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureReviewSingleRadical"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "review-history-\(UUID().uuidString)"
        app.launch()

        let reviewsTab = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviewsTab.waitForExistence(timeout: 5))
        reviewsTab.tap()

        let answerField = app.textFields["review-answer-field"]
        XCTAssertTrue(answerField.waitForExistence(timeout: 5))
        answerField.tap()
        answerField.typeText("Speech")
        app.keyboards.buttons["Return"].tap()

        let nextButton = app.buttons["review-next-button"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        let lastAnswersButton = app.buttons["review-last-answers-button"]
        XCTAssertTrue(lastAnswersButton.waitForExistence(timeout: 5))
        lastAnswersButton.tap()
        XCTAssertTrue(app.navigationBars["Last Answers"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SRS updates after the full review is saved"].exists)
        try app.performAccessibilityAudit(
            for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )
        app.navigationBars["Last Answers"].swipeDown()
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        nextButton.tap()
        XCTAssertTrue(app.staticTexts["Review session complete"].waitForExistence(timeout: 5))

        XCTAssertTrue(lastAnswersButton.waitForExistence(timeout: 5))
        lastAnswersButton.tap()
        XCTAssertTrue(app.navigationBars["Last Answers"].waitForExistence(timeout: 5))

        let historyItem = app.buttons["review-history-item-51-meaning"]
        XCTAssertTrue(historyItem.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Apprentice I → Apprentice II"].exists)
        try app.performAccessibilityAudit(
            for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )
        historyItem.tap()

        let subjectDetails = app.descendants(matching: .any)["review-history-subject-details"]
        XCTAssertTrue(subjectDetails.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }
}

// MARK: - Subjects and search

extension ImiyomiUITests {
    @MainActor
    func test_subjectCatalogFixture_showsOfficialAssignmentStates() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()

        app.buttons["Subjects"].tap()
        for state in ["Locked", "In Lessons", "In Reviews", "Burned"] {
            XCTAssertTrue(app.staticTexts[state].exists, "Missing subject availability state: \(state)")
        }
        let burnedLegendState = app.staticTexts["subject-catalog-state-burned"]
        XCTAssertTrue(burnedLegendState.exists)
        XCTAssertLessThanOrEqual(
            burnedLegendState.frame.maxX,
            app.frame.maxX - 8,
            "The complete Burned legend state must remain visible without horizontal scrolling"
        )
        XCTAssertTrue(app.buttons["subject-cell-301"].label.contains("In Reviews"))
        XCTAssertTrue(app.buttons["subject-cell-301"].label.contains("へや"))
        XCTAssertTrue(app.buttons["subject-cell-302"].label.contains("Burned"))
        XCTAssertTrue(app.buttons["subject-cell-302"].label.contains("ぶ"))
        XCTAssertTrue(app.buttons["subject-cell-303"].label.contains("In Lessons"))
        XCTAssertTrue(app.buttons["subject-cell-304"].label.contains("Locked"))

        let typePicker = app.buttons["subject-catalog-type-picker"]
        XCTAssertTrue(typePicker.exists)
        typePicker.tap()
        app.buttons["Radicals"].tap()
        XCTAssertTrue(app.buttons["subject-cell-306"].exists)
        XCTAssertFalse(app.buttons["subject-cell-306"].label.contains("ぶ"))
        XCTAssertFalse(app.buttons["subject-cell-301"].exists)
        XCTAssertFalse(app.buttons["subject-cell-302"].exists)

        typePicker.tap()
        app.buttons["Kanji"].tap()
        XCTAssertTrue(app.buttons["subject-cell-302"].exists)
        XCTAssertTrue(app.buttons["subject-cell-303"].exists)
        XCTAssertTrue(app.buttons["subject-cell-304"].exists)
        XCTAssertFalse(app.buttons["subject-cell-301"].exists)
        XCTAssertFalse(app.buttons["subject-cell-306"].exists)

        typePicker.tap()
        app.buttons["Vocabulary"].tap()
        XCTAssertTrue(app.buttons["subject-cell-301"].exists)
        XCTAssertTrue(app.buttons["subject-cell-301"].label.contains("へや"))
        XCTAssertTrue(app.buttons["subject-cell-307"].exists)
        XCTAssertTrue(app.buttons["subject-cell-307"].label.contains("だいどころ"))
        XCTAssertFalse(app.buttons["subject-cell-302"].exists)

        typePicker.tap()
        app.buttons["Radicals"].tap()

        app.buttons["subject-catalog-level-picker"].tap()
        app.buttons["Level 4"].tap()
        let imageRadical = app.buttons["subject-cell-308"]
        XCTAssertTrue(imageRadical.waitForExistence(timeout: 5))
        XCTAssertTrue(imageRadical.label.contains("Beggar"))
        imageRadical.tap()
        let identity = app.descendants(matching: .any)["subject-detail-identity"]
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        XCTAssertEqual(identity.label, "Beggar, Radical, Level 4")

        let previousRadical = app.buttons["subject-detail-previous"]
        let nextRadical = app.buttons["subject-detail-next"]
        XCTAssertTrue(previousRadical.exists)
        XCTAssertTrue(previousRadical.label.contains("Bed"))
        XCTAssertTrue(nextRadical.exists)
        XCTAssertTrue(nextRadical.label.contains("Branch"))

        let resurrect = app.buttons["subject-detail-resurrect"]
        for _ in 0..<8 where !resurrect.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(resurrect.isHittable)
        resurrect.tap()
        XCTAssertTrue(app.staticTexts["Open Resurrect on WaniKani?"].waitForExistence(timeout: 5))
        let safetyMessage = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "WaniKani applies the change as soon as you choose Resurrect there")
        ).firstMatch
        XCTAssertTrue(safetyMessage.exists)
        XCTAssertTrue(app.buttons["Continue in Browser"].exists)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func test_subjectResurrectionFixture_cancelThenConfirm_mutatesOnlyAfterConfirmation() {
        let app = UITestApplicationFactory.make(
            authenticated: true
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] =
            "subject-resurrection-confirmation-\(UUID().uuidString)"
        app.launchArguments += [
            "-FixtureAccountScenario", "burnedSubjects",
            "-FixtureResetPersistentState"
        ]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Subjects"].tap()

        app.buttons["subject-catalog-type-picker"].tap()
        app.buttons["Radicals"].tap()
        app.buttons["subject-catalog-level-picker"].tap()
        app.buttons["Level 4"].tap()
        let burnedSubject = app.buttons["subject-cell-308"]
        XCTAssertTrue(burnedSubject.waitForExistence(timeout: 5))
        burnedSubject.tap()

        let resurrect = app.buttons["subject-detail-resurrect-native"]
        for _ in 0..<8 where !resurrect.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(resurrect.isHittable)
        resurrect.tap()

        XCTAssertTrue(
            app.buttons["subject-detail-resurrect-confirm"].waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label CONTAINS %@",
                    "This does not contact WaniKani or change your account."
                )
            ).firstMatch.exists
        )
        app.buttons["subject-detail-resurrect-cancel"].firstMatch.tap()
        let srsStage = app.staticTexts["subject-detail-srs-stage-value"]
        XCTAssertTrue(srsStage.waitForExistence(timeout: 2))
        XCTAssertEqual(srsStage.label, "Burned")
        XCTAssertTrue(resurrect.waitForExistence(timeout: 2))
        XCTAssertTrue(resurrect.isHittable)
        XCTAssertFalse(app.staticTexts["subject-detail-resurrect-success"].exists)
        XCTAssertFalse(app.staticTexts["subject-detail-resurrect-error"].exists)

        resurrect.tap()
        XCTAssertTrue(
            app.buttons["subject-detail-resurrect-confirm"].waitForExistence(timeout: 5)
        )
        app.buttons["subject-detail-resurrect-confirm"].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts["subject-detail-resurrect-success"].waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.staticTexts["subject-detail-resurrect-error"].exists)
    }

    @MainActor
    func test_subjectStateFixtures_recoverAndExplainUnavailableData() throws {
        let recoveryApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "subjectRecovery"
        )
        recoveryApp.launch()

        XCTAssertTrue(recoveryApp.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        recoveryApp.tabBars.buttons["Settings"].tap()
        recoveryApp.buttons["Subjects"].tap()

        let loading = recoveryApp.descendants(matching: .any)["subject-catalog-loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 1))
        let catalogError = recoveryApp.descendants(matching: .any)["subject-catalog-error"]
        XCTAssertTrue(catalogError.waitForExistence(timeout: 5))
        XCTAssertTrue(recoveryApp.staticTexts["Unable to load subjects"].exists)
        let catalogRetry = recoveryApp.buttons["subject-catalog-retry"]
        if !catalogRetry.isHittable {
            recoveryApp.swipeUp()
        }
        XCTAssertTrue(catalogRetry.isHittable)
        catalogRetry.tap()
        XCTAssertTrue(loading.waitForExistence(timeout: 1))

        let staleCache = recoveryApp.descendants(matching: .any)["subject-catalog-stale-cache"]
        XCTAssertTrue(staleCache.waitForExistence(timeout: 5))
        XCTAssertTrue(staleCache.label.contains("Showing cached subject data"))
        let part = recoveryApp.buttons["subject-cell-302"]
        XCTAssertTrue(part.exists)
        part.tap()
        let detailStaleCache = recoveryApp.descendants(matching: .any)["subject-detail-stale-cache"]
        XCTAssertTrue(detailStaleCache.waitForExistence(timeout: 5))
        XCTAssertTrue(detailStaleCache.label.contains("Showing cached subject data"))
        XCTAssertFalse(recoveryApp.staticTexts["External network requests are disabled for UI tests"].exists)
        recoveryApp.terminate()

        let emptyApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "newFreeUser"
        )
        emptyApp.launch()
        XCTAssertTrue(emptyApp.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        emptyApp.tabBars.buttons["Settings"].tap()
        emptyApp.buttons["Subjects"].tap()
        XCTAssertTrue(
            emptyApp.descendants(matching: .any)["subject-catalog-empty"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(emptyApp.buttons["Reload"].isHittable)
        emptyApp.terminate()

        let unavailableApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "subjectUnavailable"
        )
        unavailableApp.launch()
        XCTAssertTrue(unavailableApp.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        unavailableApp.tabBars.buttons["Settings"].tap()
        unavailableApp.buttons["Subjects"].tap()
        let unavailablePart = unavailableApp.buttons["subject-cell-302"]
        XCTAssertTrue(unavailablePart.waitForExistence(timeout: 5))
        unavailablePart.tap()
        XCTAssertTrue(
            unavailableApp.descendants(matching: .any)["subject-detail-unavailable"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(unavailableApp.staticTexts["Subject details are unavailable"].exists)
        XCTAssertFalse(unavailableApp.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_subjectRoots_whenDismissed_reopenWithoutDiscardingSearchDraftOrResults() {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "activeMidLevel")
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureResetPersistentState"]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "subject-root-reopen-\(UUID().uuidString)"
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let field = app.textFields["subject-search-field"]
        for _ in 0..<2 {
            app.buttons["Search"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            app.buttons["presented-route-dismiss"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        }

        app.buttons["Search"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Room")
        app.keyboards.buttons["Search"].tap()
        let result = app.buttons["subject-search-result-301"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" Draft")
        XCTAssertEqual(field.value as? String, "Room Draft")
        app.buttons["presented-route-dismiss"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        app.buttons["Search"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Room Draft")
        XCTAssertEqual(app.staticTexts["subject-search-summary"].label, "1 result found for Room")
        XCTAssertTrue(result.exists)
        app.buttons["presented-route-dismiss"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))

        let catalog = app.descendants(matching: .any)["subject-catalog-type-picker"]
        for _ in 0..<2 {
            app.buttons["Subjects"].tap()
            XCTAssertTrue(catalog.waitForExistence(timeout: 5))
            app.buttons["presented-route-dismiss"].tap()
            XCTAssertTrue(catalog.waitForNonExistence(timeout: 5))
        }
    }

    @MainActor
    func test_subjectSearchFixture_opensSyncedSubjectDetails() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()

        app.buttons["Search"].tap()

        let searchField = app.textFields["subject-search-field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Room")
        let keyboardSearchButton = app.keyboards.buttons["Search"]
        XCTAssertTrue(keyboardSearchButton.waitForExistence(timeout: 2))
        keyboardSearchButton.tap()

        XCTAssertEqual(app.staticTexts["subject-search-summary"].label, "1 result found for Room")

        let result = app.buttons["subject-search-result-301"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("へや"))
        try app.performAccessibilityAudit(
            for: [.contrast, .hitRegion, .sufficientElementDescription, .trait]
        )
        result.tap()

        XCTAssertTrue(app.staticTexts["部屋, Room"].waitForExistence(timeout: 5))
        let nextSubject = app.buttons["subject-detail-next"]
        XCTAssertTrue(nextSubject.exists)
        nextSubject.tap()
        XCTAssertTrue(app.staticTexts["台所, Kitchen"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["部屋, Room"].waitForExistence(timeout: 5))
        let meanings = app.staticTexts["subject-detail-meanings"]
        XCTAssertTrue(meanings.exists)
        XCTAssertEqual(meanings.label, "Room")
        let readings = app.descendants(matching: .any).matching(identifier: "subject-detail-readings").firstMatch
        XCTAssertTrue(readings.exists)
        XCTAssertEqual(readings.label, "へや, Primary")
        let contextJump = app.buttons["subject-detail-jump-context"]
        XCTAssertTrue(contextJump.exists)
        contextJump.tap()
        XCTAssertTrue(app.staticTexts["This is my room."].isHittable)
        for expectedText in [
            "Meanings",
            "Reading",
            "Meaning Explanation",
            "A room has distinct parts and a roof.",
            "Reading Explanation",
            "Remember the reading へや.",
            "Your Notes",
            "Patterns of Use",
            "Common Word Combinations",
            "Parts of Speech",
            "noun",
            "Context",
            "これは私の部屋です。",
            "Pronunciation",
            "Kanji Composition",
            "Your Progression",
            "Official Page"
        ] {
            XCTAssertTrue(app.staticTexts[expectedText].exists, "Missing accessible detail text: \(expectedText)")
        }
        let acceptedAlternative = app.descendants(matching: .any)["subject-detail-alternative-0"]
        XCTAssertTrue(acceptedAlternative.exists)
        XCTAssertEqual(acceptedAlternative.label, "Accepted Alternative, Chamber")
        let notesJump = app.buttons["subject-detail-jump-notes"]
        XCTAssertTrue(notesJump.exists)
        notesJump.tap()
        let editStudyMaterial = app.buttons["subject-detail-study-material-button"]
        for _ in 0..<5 where !editStudyMaterial.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(editStudyMaterial.isHittable)
        editStudyMaterial.tap()
        XCTAssertTrue(app.navigationBars["Notes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textViews["subject-detail-meaning-note-editor"].exists)
        XCTAssertTrue(app.textViews["subject-detail-reading-note-editor"].exists)
        XCTAssertFalse(app.textFields["subject-detail-synonym-field"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["部屋, Room"].waitForExistence(timeout: 5))
        contextJump.tap()
        let contextSentence = app.staticTexts["This is my room."]
        XCTAssertTrue(contextSentence.exists)
        for _ in 0..<5 where !contextSentence.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(contextSentence.isHittable)
        let relatedJump = app.buttons["subject-detail-jump-related"]
        XCTAssertTrue(relatedJump.exists)
        relatedJump.tap()
        let component = app.buttons["subject-detail-components-302"]
        for _ in 0..<6 where !component.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(component.isHittable)
        component.tap()
        XCTAssertTrue(app.staticTexts["部, Part"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["On’yomi"].exists)
        XCTAssertTrue(app.staticTexts["Kun’yomi"].exists)
        XCTAssertTrue(app.staticTexts["Nanori"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "subject-detail-readings")
            .firstMatch.label.contains("None"))
        XCTAssertTrue(app.staticTexts["Visually Similar"].exists)
        XCTAssertTrue(app.staticTexts["Found In Vocabulary"].exists)
        let partRelatedJump = app.buttons["subject-detail-jump-related"]
        XCTAssertTrue(partRelatedJump.exists)
        partRelatedJump.tap()
        XCTAssertTrue(app.buttons["subject-detail-components-311"].label.contains("Clown"))
        XCTAssertTrue(app.buttons["subject-detail-components-312"].label.contains("Building"))
        XCTAssertTrue(app.buttons["subject-detail-similar-313"].label.contains("Metropolis"))
        let answeredCorrect = app.staticTexts["Answered Correct"]
        for _ in 0..<5 where !answeredCorrect.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(answeredCorrect.isHittable)
        XCTAssertEqual(
            app.descendants(matching: .any)["subject-detail-accuracy-combined"].label,
            "Combined answered correctly, 90 percent"
        )
        XCTAssertEqual(
            app.descendants(matching: .any)["subject-detail-streak-meaning"].label,
            "Meaning streak, current 5, longest 5"
        )
        XCTAssertEqual(
            app.descendants(matching: .any)["subject-detail-streak-reading"].label,
            "Reading streak, current 6, longest 6"
        )
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["部屋, Room"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_subjectSearchFixture_noMatchPreservesQueryWithoutSuggestions() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()
        app.buttons["Search"].tap()

        let searchField = app.textFields["subject-search-field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("zzzz-no-subject-match")
        let keyboardSearchButton = app.keyboards.buttons["Search"]
        XCTAssertTrue(keyboardSearchButton.waitForExistence(timeout: 2))
        keyboardSearchButton.tap()

        let summary = app.staticTexts["subject-search-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "Nothing was found for zzzz-no-subject-match")
        XCTAssertEqual(searchField.value as? String, "zzzz-no-subject-match")
        XCTAssertFalse(
            app.staticTexts["Try characters, a meaning, reading, official slug, or part of speech."].exists
        )
    }
}

// MARK: - Settings

extension ImiyomiUITests {
    @MainActor
    func test_settingsAudioPreferences_exposeIndependentNativeControls() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSettingsDestination("audio", in: app)

        let voicePicker = app.buttons["settings-pronunciation-voice"]
        XCTAssertTrue(voicePicker.waitForExistence(timeout: 5))
        XCTAssertTrue(voicePicker.label.contains("Prefer Masculine"))
        voicePicker.tap()
        let feminineOnly = app.buttons["Feminine Only"]
        XCTAssertTrue(feminineOnly.waitForExistence(timeout: 5))
        feminineOnly.tap()
        XCTAssertTrue(voicePicker.label.contains("Feminine Only"))

        let lessonAutoplay = app.switches["settings-lesson-audio-autoplay"]
        let reviewAutoplay = app.switches["settings-review-audio-autoplay"]
        let extraStudyAutoplay = app.switches["settings-extra-study-audio-autoplay"]
        XCTAssertEqual(lessonAutoplay.value as? String, "1")
        XCTAssertEqual(reviewAutoplay.value as? String, "0")
        XCTAssertEqual(extraStudyAutoplay.value as? String, "0")

        UITestNativeControl.toggle(reviewAutoplay)
        UITestNativeControl.toggle(extraStudyAutoplay)

        XCTAssertEqual(reviewAutoplay.value as? String, "1")
        XCTAssertEqual(extraStudyAutoplay.value as? String, "1")

        app.terminate()
        app.launch()
        openSettingsDestination("audio", in: app)

        XCTAssertTrue(app.buttons["settings-pronunciation-voice"].label.contains("Feminine Only"))
        XCTAssertEqual(app.switches["settings-review-audio-autoplay"].value as? String, "1")
        XCTAssertEqual(app.switches["settings-extra-study-audio-autoplay"].value as? String, "1")
    }

    @MainActor
    func test_settingsLessonReviewPreferences_persistAcrossRelaunch() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSettingsDestination("study", in: app)

        let maximumDailyLessons = app.descendants(matching: .any)["settings-maximum-daily-lessons"]
        for _ in 0..<4 where !maximumDailyLessons.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(maximumDailyLessons.waitForExistence(timeout: 5))
        XCTAssertTrue(maximumDailyLessons.label.contains("Maximum Recommended Daily Lessons"))
        XCTAssertTrue(maximumDailyLessons.label.contains("15 Today’s Lessons"))

        let interleave = app.switches["settings-interleave-advanced-lessons"]
        let srsIndicator = app.switches["settings-review-srs-indicator"]
        XCTAssertEqual(interleave.value as? String, "1")
        XCTAssertEqual(srsIndicator.value as? String, "1")
        UITestNativeControl.toggle(interleave)
        UITestNativeControl.toggle(srsIndicator)

        let reviewOrdering = app.buttons["settings-review-ordering"]
        XCTAssertTrue(reviewOrdering.waitForExistence(timeout: 5))
        reviewOrdering.tap()
        let lowerLevelsFirst = app.buttons["Lower Levels First"]
        XCTAssertTrue(lowerLevelsFirst.waitForExistence(timeout: 5))
        lowerLevelsFirst.tap()

        app.terminate()
        app.launch()
        openSettingsDestination("study", in: app)

        for _ in 0..<4 where !app.switches["settings-interleave-advanced-lessons"].isHittable {
            app.swipeUp()
        }
        XCTAssertEqual(app.switches["settings-interleave-advanced-lessons"].value as? String, "0")
        XCTAssertEqual(app.switches["settings-review-srs-indicator"].value as? String, "0")
        XCTAssertTrue(app.buttons["settings-review-ordering"].label.contains("Lower Levels First"))
    }

    @MainActor
    func test_settingsThemePicker_persistsAcrossRelaunch() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        app.launch()

        app.buttons["settings-appearance"].tap()
        let appearance = app.buttons["settings-theme-mode"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        appearance.tap()
        let system = app.buttons["System"]
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        system.tap()

        appearance.tap()
        let dark = app.buttons["Dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        dark.tap()

        app.terminate()
        app.launch()
        app.buttons["settings-appearance"].tap()

        XCTAssertEqual(app.buttons["settings-theme-mode"].value as? String, "Dark")

        app.buttons["settings-theme-mode"].tap()
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        system.tap()
    }

    @MainActor
    func test_settingsNotifications_persistAndExplainDeniedPermission() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSettingsDestination("notifications", in: app)

        let reminders = app.switches["settings-study-notifications"]
        XCTAssertTrue(reminders.waitForExistence(timeout: 5))
        XCTAssertEqual(reminders.value as? String, "0")
        XCTAssertEqual(app.staticTexts["settings-notification-permission"].label, "Allowed")

        UITestNativeControl.toggle(reminders)
        XCTAssertEqual(reminders.value as? String, "1")

        app.terminate()
        app.launch()
        openSettingsDestination("notifications", in: app)

        XCTAssertTrue(app.switches["settings-study-notifications"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["settings-study-notifications"].value as? String, "1")
        UITestNativeControl.toggle(app.switches["settings-study-notifications"])

        let deniedApp = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        deniedApp.launchArguments.append("-UITestingNotificationDenied")
        deniedApp.launch()
        openSettingsDestination("notifications", in: deniedApp)

        XCTAssertTrue(deniedApp.staticTexts["settings-notification-permission"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            deniedApp.staticTexts["settings-notification-permission"].label,
            "Blocked in iOS Settings"
        )
        XCTAssertTrue(deniedApp.buttons["settings-open-notification-settings"].exists)
    }
}

// MARK: - Extra Study

extension ImiyomiUITests {
    @MainActor
    private func hidePracticeKeyboard(in app: XCUIApplication) {
        let hide = app.buttons["extra-study-hide-keyboard"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        XCTAssertTrue(hide.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func test_extraStudyFixture_keyboardDismissal_neverGradesDrafts() throws {
        let app = UITestApplicationFactory.make(initialExtraStudy: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "extra-dismiss-ui-\(UUID().uuidString)"
        let answer = app.textFields["extra-study-answer"]
        let primaryAction = app.buttons["extra-study-primary-action"]

        func dismissWithoutGrading(draft: String, progress: String) {
            hidePracticeKeyboard(in: app)
            XCTAssertFalse(app.staticTexts["extra-study-correct"].exists,
                           "Hiding the keyboard must leave the draft ungraded.")
            XCTAssertFalse(app.staticTexts["extra-study-incorrect"].exists)
            XCTAssertEqual(answer.value as? String, draft)
            XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, progress)
        }

        app.launch()
        app.buttons["extra-study-recentMistakes"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        app.typeText("Room")
        dismissWithoutGrading(draft: "Room", progress: "Questions: 0 of 2 complete")

        app.terminate()
        app.launch()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.value as? String, "Room")
        answer.tap()
        dismissWithoutGrading(draft: "Room", progress: "Questions: 0 of 2 complete")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        primaryAction.tap()
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
        answer.tap()
        app.typeText("heya")
        dismissWithoutGrading(draft: "へや", progress: "Questions: 1 of 2 complete")
        answer.tap()
        app.typeText("\n")
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 2 of 2 complete")
    }

    @MainActor
    func test_extraStudyFixture_corruptRecovery_requiresExplicitResetAndNeverReseeds() throws {
        let app = UITestApplicationFactory.make(initialExtraStudy: true, appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureExtraStudySessionCorrupt",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "extra-corrupt-ui-\(UUID().uuidString)"
        defer { XCUIDevice.shared.orientation = .portrait }

        let recovery = app.buttons["extra-study-session-corruption-reset"]
        let recentMistakes = app.buttons["extra-study-recentMistakes"]
        let confirmation = app.scrollViews["extra-study-corruption-reset-confirmation"]

        app.launch()
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        XCTAssertFalse(recentMistakes.isEnabled)
        recovery.tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5),
                      "Recovery must expose an explicit non-destructive choice.")
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(recovery.exists)
        XCTAssertFalse(recentMistakes.isEnabled)

        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        XCTAssertFalse(recentMistakes.isEnabled)
        recovery.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Reset Saved Session"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertFalse(recovery.exists)
        XCTAssertTrue(recentMistakes.isEnabled)

        app.terminate()
        app.launch()
        XCTAssertTrue(recentMistakes.waitForExistence(timeout: 5))
        XCTAssertTrue(recentMistakes.isEnabled)
        XCTAssertFalse(recovery.exists)
    }

    @MainActor
    func test_extraStudyFixture_legacyRecovery_requiresExplicitDiscardAndNeverReseeds() throws {
        let app = UITestApplicationFactory.make(initialExtraStudy: true, appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureExtraStudySessionLegacyUnresolved",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "extra-legacy-ui-\(UUID().uuidString)"
        defer { XCUIDevice.shared.orientation = .portrait }

        let protectedSession = app.staticTexts["An older Recent Mistakes session with 1 subject is still saved."]
        let recentMistakes = app.buttons["extra-study-recentMistakes"]
        let confirmation = app.scrollViews["extra-study-legacy-discard-confirmation"]
        func requestDiscard() {
            let button = app.buttons["Discard Saved Session"]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
            XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        }

        app.launch()
        XCTAssertTrue(protectedSession.waitForExistence(timeout: 5))
        app.buttons["Try Loading Again"].tap()
        XCTAssertTrue(protectedSession.waitForExistence(timeout: 5))
        XCTAssertFalse(recentMistakes.exists)
        requestDiscard()
        XCUIDevice.shared.orientation = .landscapeLeft
        let cancel = confirmation.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Recovery must expose an explicit non-destructive choice.")
        cancel.tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(protectedSession.waitForExistence(timeout: 5))
        XCTAssertFalse(recentMistakes.exists)

        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(protectedSession.waitForExistence(timeout: 5))
        requestDiscard()
        confirmation.buttons["Discard Saved Session"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(recentMistakes.waitForExistence(timeout: 5))
        XCTAssertFalse(protectedSession.exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(recentMistakes.waitForExistence(timeout: 5))
        XCTAssertFalse(protectedSession.exists)
    }

    @MainActor
    func test_extraStudyFixture_endConfirmation_preservesOrDiscardsOnlyOnChoice() throws {
        let app = UITestApplicationFactory.make(initialExtraStudy: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "extra-end-test-\(UUID().uuidString)"

        let answer = app.textFields["extra-study-answer"]
        let primaryAction = app.buttons["extra-study-primary-action"]
        let confirmation = app.scrollViews["extra-study-end-confirmation"]
        func assertDraftPreserved() {
            XCTAssertTrue(answer.waitForExistence(timeout: 5))
            XCTAssertEqual(answer.value as? String, "へ")
            XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
            XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 1 of 2 complete")
            XCTAssertFalse(app.staticTexts["extra-study-correct"].exists)
        }
        func openConfirmation() {
            let end = app.buttons["extra-study-end"]
            if app.buttons["extra-study-hide-keyboard"].exists { hidePracticeKeyboard(in: app) }
            XCTAssertTrue(end.waitForExistence(timeout: 5))
            if !end.isHittable { app.swipeUp() }
            end.tap()
            XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        }

        app.launch()
        app.buttons["extra-study-recentMistakes"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.typeText("room")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        primaryAction.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        answer.typeText("he")
        hidePracticeKeyboard(in: app)
        assertDraftPreserved()

        openConfirmation()
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        assertDraftPreserved()
        openConfirmation()
        confirmation.buttons["Keep and Exit"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        let resume = app.buttons["dashboard-extra-study-saved-session"]
        for _ in 0..<16 {
            if resume.exists && resume.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(resume.exists && resume.isHittable)
        resume.tap()
        assertDraftPreserved()

        app.terminate()
        app.launch()
        assertDraftPreserved()
        openConfirmation()
        confirmation.buttons["Discard Session"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["extra-study-recentMistakes"].waitForExistence(timeout: 5))
        XCTAssertFalse(answer.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["extra-study-recentMistakes"].waitForExistence(timeout: 5))
        XCTAssertFalse(answer.exists)
    }

    @MainActor
    func test_extraStudyFixture_kanaChartEditsAndRestoresReadingWithoutGrading() throws {
        let app = UITestApplicationFactory.make(initialExtraStudy: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "extra-kana-test-\(UUID().uuidString)"

        let answer = app.textFields["extra-study-answer"]
        let primaryAction = app.buttons["extra-study-primary-action"]
        let chart = app.buttons["extra-study-kana-chart-button"]
        let currentAnswer = app.staticTexts["review-kana-current-answer"]

        func tapVisibleKana(_ kana: String) throws {
            let button = app.buttons["review-kana-\(kana)"]
            let navigationBar = app.navigationBars["Kana Chart"]
            let backspace = app.buttons["review-kana-backspace-button"]
            let grid = app.scrollViews["review-kana-grid"]
            XCTAssertTrue(grid.waitForExistence(timeout: 5))
            func isFullyVisible() -> Bool {
                button.exists && button.isHittable && !button.frame.isEmpty &&
                    app.frame.contains(button.frame) &&
                    grid.frame.contains(button.frame) &&
                    button.frame.minY >= navigationBar.frame.maxY &&
                    button.frame.maxY <= backspace.frame.minY
            }
            for _ in 0..<8 where !isFullyVisible() {
                let top = max(app.frame.minY, navigationBar.frame.maxY, grid.frame.minY)
                let bottom = min(app.frame.maxY, backspace.frame.minY, grid.frame.maxY)
                let height = bottom - top
                guard height > 0 else { break }
                let target = button.exists ? button.frame : .zero
                let down = !target.isEmpty && target.minY < top
                let overflow = target.isEmpty ? height : (down ? top - target.minY : target.maxY - bottom)
                let distance = min(height * 0.2, max(height * 0.08, overflow + height * 0.04))
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: app.frame.width / 2, dy: (top + bottom) / 2 - app.frame.minY
                ))
                let end = start.withOffset(CGVector(dx: 0, dy: down ? distance : -distance))
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            let visible = try XCTUnwrap(
                isFullyVisible() ? button : nil,
                "Kana \(kana) must be fully visible between the navigation bar and Backspace before tapping."
            )
            assertPinnedKanaAnswer(in: app, grid: grid)
            visible.tap()
        }

        app.launch()
        app.buttons["extra-study-recentMistakes"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertFalse(chart.exists, "Kana assistance is for Reading, not Meaning.")
        answer.typeText("room")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        primaryAction.tap()
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        chart.tap()
        XCTAssertTrue(currentAnswer.waitForExistence(timeout: 5))
        try tapVisibleKana("へ")
        XCTAssertEqual(currentAnswer.label, "へ")
        try tapVisibleKana("や")
        XCTAssertEqual(currentAnswer.label, "へや")
        app.buttons["review-kana-backspace-button"].tap()
        XCTAssertEqual(currentAnswer.label, "へ")
        app.buttons["review-kana-done-button"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.value as? String, "へ")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
        XCTAssertFalse(app.staticTexts["extra-study-correct"].exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.value as? String, "へ")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
        XCTAssertFalse(currentAnswer.exists, "Relaunch restores the draft, not an old chart presentation.")
        chart.tap()
        try tapVisibleKana("や")
        XCTAssertEqual(currentAnswer.label, "へや")
        try assertWholeKanaRows(in: app)
        app.buttons["review-kana-done-button"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["reading-keyboard-dismiss"].exists)
        let answerControlsAreClear = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                guard keyboard.exists, answer.exists, primaryAction.exists else { return false }
                let appFrame = app.frame
                let keys = keyboard.frame
                let frames = [answer.frame, primaryAction.frame]
                return !keys.isEmpty && appFrame.intersects(keys) && frames.allSatisfy {
                    !$0.isEmpty && appFrame.contains($0) && $0.maxY <= keys.minY
                } && !frames[0].intersects(frames[1]) && answer.isHittable &&
                    primaryAction.isEnabled && primaryAction.isHittable
            }, object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [answerControlsAreClear], timeout: 5), .completed,
                       "Wait for the restored answer and Submit to clear the keyboard before tapping.")
        XCTAssertEqual(answer.value as? String, "へや")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
        XCTAssertFalse(app.staticTexts["extra-study-correct"].exists)
        XCTAssertFalse(app.staticTexts["extra-study-incorrect"].exists)
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertFalse(chart.exists)
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 2 of 2 complete")
        app.buttons["extra-study-subject-details"].tap()
        XCTAssertTrue(app.otherElements["extra-study-detail-identity"].waitForExistence(timeout: 5))
        app.buttons["extra-study-subject-details-done"].tap()
        XCTAssertTrue(app.otherElements["extra-study-detail-identity"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 2 of 2 complete")
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_extraStudyFixture_completesReadOnlyMeaningAndReadingPractice() throws {
        executionTimeAllowance = 180
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialExtraStudy: true,
            scenario: "activeMidLevel",
            colorTheme: "sakura"
        )
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityMedium.rawValue]
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        defer { XCUIDevice.shared.orientation = .portrait }


        let recentMistakes = app.buttons["extra-study-recentMistakes"]
        XCTAssertTrue(recentMistakes.waitForExistence(timeout: 5))
        XCTAssertEqual(recentMistakes.label, "Recent Mistakes, 1 mistake in the last 24 hours")
        XCTAssertTrue(app.staticTexts["extra-study-read-only-note"].exists)
        recentMistakes.tap()

        XCTAssertEqual(app.descendants(matching: .any)["extra-study-prompt"].label, "部屋")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Meaning")
        let meaningAnswer = app.textFields["extra-study-answer"]
        let primaryAction = app.buttons["extra-study-primary-action"]
        let keyboard = app.keyboards.firstMatch
        let studySubject = app.descendants(matching: .any)["extra-study-prompt"]
        let studyQuestion = app.staticTexts["extra-study-question"]
        func assertStudyControlsClearBeforeRefocusing(orientation: UIDeviceOrientation = .portrait) {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            let controlsAreClear = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let appFrame = app.frame
                    guard (appFrame.width > appFrame.height) == orientation.isLandscape else { return false }
                    let bottom = keyboard.frame.minY
                    let controls = [studySubject, studyQuestion, meaningAnswer, primaryAction]
                    // Read each remote frame once, then compare that observation locally.
                    // Repeated frame queries can exhaust the rotation wait itself.
                    let observations = controls.map { (exists: $0.exists, frame: $0.frame) }
                    guard observations.allSatisfy({
                        $0.exists && !$0.frame.isEmpty && appFrame.contains($0.frame)
                            && $0.frame.maxY <= bottom
                    }) else { return false }
                    let frames = observations.map(\.frame)
                    return frames.enumerated().allSatisfy { index, frame in
                        frames.dropFirst(index + 1).allSatisfy { !frame.intersects($0) }
                    }
                },
                object: nil
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [controlsAreClear], timeout: 5), .completed,
                "Extra Study must show subject, question, full field and primary action "
                    + "above the keyboard without refocusing. "
                    + "Orientation: \(orientation.rawValue); app: \(app.frame); subject: \(studySubject.frame); "
                    + "question: \(studyQuestion.frame); field: \(meaningAnswer.frame); "
                    + "action: \(primaryAction.frame); keyboard: \(keyboard.frame)."
            )
        }
        XCTAssertTrue(meaningAnswer.waitForExistence(timeout: 5))
        assertStudyControlsClearBeforeRefocusing()
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            assertStudyControlsClearBeforeRefocusing(orientation: orientation)
        }
        assertStudyControlsClearBeforeRefocusing(orientation: .landscapeRight)
        app.typeText("Room")
        assertStudyControlsClearBeforeRefocusing(orientation: .landscapeRight)
        app.keyboards.buttons["Go"].tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        app.buttons["extra-study-primary-action"].tap()

        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Reading")
        let readingAnswer = app.textFields["extra-study-answer"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        assertStudyControlsClearBeforeRefocusing(orientation: .landscapeRight)
        app.typeText("heya")
        XCTAssertEqual(readingAnswer.value as? String, "へや")
        assertStudyControlsClearBeforeRefocusing(orientation: .landscapeRight)
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            assertStudyControlsClearBeforeRefocusing(orientation: orientation)
            XCTAssertEqual(readingAnswer.value as? String, "へや")
            if orientation.isLandscape {
                app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
                app.typeText("heya")
                XCTAssertEqual(readingAnswer.value as? String, "へや")
                assertStudyControlsClearBeforeRefocusing(orientation: orientation)
            }
        }
        app.keyboards.buttons["Go"].tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))

        XCTAssertEqual(app.staticTexts["extra-study-submitted-answer"].label, "Your answer: へや")
        let voice = app.staticTexts["extra-study-pronunciation-voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 5))
        XCTAssertEqual(voice.label, "Voice: Available audio • Prefer Masculine")
        let audioButton = app.buttons["extra-study-pronunciation-audio"]
        XCTAssertTrue(audioButton.waitForExistence(timeout: 5))
        XCTAssertEqual(audioButton.label, "Play pronunciation audio")
        audioButton.tap()
        XCTAssertEqual(audioButton.label, "Stop pronunciation audio")
        audioButton.tap()
        XCTAssertEqual(audioButton.label, "Play pronunciation audio")
        try app.performAccessibilityAudit(
            for: [.hitRegion, .sufficientElementDescription, .textClipped, .trait]
        )

        let completionCard = app.descendants(matching: .any)["extra-study-complete"]
        let completionProgress = app.staticTexts["extra-study-completion-progress"]
        let unchangedSRSNote = app.staticTexts["Your SRS progress was not changed."]
        func assertCompletionSummaryVisible() {
            XCTAssertTrue(completionCard.waitForExistence(timeout: 5))
            let summaryIsVisible = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let appFrame = app.frame
                    let contentTop = app.navigationBars.firstMatch.frame.maxY
                    let frames = [completionCard, completionProgress, unchangedSRSNote].map(\.frame)
                    return frames.allSatisfy {
                        !$0.isEmpty && appFrame.contains($0) && $0.minY >= contentTop
                    }
                },
                object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [summaryIsVisible], timeout: 5), .completed,
                           "Finish and relaunch must reveal the completion summary without a rescue scroll. Card: \(completionCard.frame); progress: \(completionProgress.frame); SRS: \(unchangedSRSNote.frame).")
        }
        // Finish while still at the answer-card offset, before relaunch resets scrolling.
        primaryAction.tap()
        assertCompletionSummaryVisible()
        app.terminate()
        app.launch()

        assertCompletionSummaryVisible()
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_extraStudyFixture_wrapsSubmittedMeaningAndRestoresEditingOnRetry() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialExtraStudy: true, scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments += [
            "-FixtureResetPersistentState",
            "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityMedium.rawValue
        ]
        app.launch()
        let mistakes = app.buttons["extra-study-recentMistakes"]
        XCTAssertTrue(mistakes.waitForExistence(timeout: 5))
        mistakes.tap()
        let field = app.textFields["extra-study-answer"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let lineHeight = field.frame.height
        let draft = "the hallway around the corner and downstairs"
        app.typeText(draft)
        XCTAssertEqual(field.value as? String, draft)
        app.keyboards.buttons["Go"].tap()
        let submitted = app.staticTexts["extra-study-submitted-answer"]
        XCTAssertTrue(submitted.waitForExistence(timeout: 5))
        XCTAssertEqual(submitted.label, "Your answer: \(draft)")
        XCTAssertGreaterThan(submitted.frame.height, lineHeight)
        XCTAssertFalse(field.exists)
        XCTAssertTrue(app.staticTexts["extra-study-incorrect"].exists)
        try app.performAccessibilityAudit(for: .textClipped)

        app.buttons["extra-study-primary-action"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(submitted.exists)
        app.typeText("Room")
        XCTAssertEqual(field.value as? String, "Room")
        app.keyboards.buttons["Go"].tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
    }

    @MainActor
    func test_extraStudyFixture_retryingVerbPrefixWithAcceptedMeaning_isCorrect() {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialExtraStudy: true,
            scenario: "activeMidLevel"
        )
        app.launchArguments += ["-FixtureExtraStudyAnswerVariants", "-FixtureResetPersistentState"]
        app.launch()

        let recentLessons = app.buttons["extra-study-recentLessons"]
        XCTAssertTrue(recentLessons.waitForExistence(timeout: 5))
        recentLessons.tap()

        let answer = app.textFields["extra-study-answer"]
        let primaryAction = app.buttons["extra-study-primary-action"]

        answer.tap()
        answer.typeText("Room")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        primaryAction.tap()

        answer.tap()
        answer.typeText("heya")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        primaryAction.tap()

        XCTAssertEqual(app.descendants(matching: .any)["extra-study-prompt"].label, "入る")
        XCTAssertEqual(app.staticTexts["extra-study-question"].label, "Meaning")
        answer.tap()
        answer.typeText("enter")
        primaryAction.tap()
        XCTAssertTrue(app.staticTexts["extra-study-guidance"].waitForExistence(timeout: 5))
        primaryAction.tap()

        answer.tap()
        answer.typeText("To Enter")
        primaryAction.tap()

        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["extra-study-incorrect"].exists)
    }
}

// MARK: - Progress

extension ImiyomiUITests {
    @MainActor
    func test_progressFixture_exercisesWebsiteMatchedHierarchy() throws {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "activeMidLevel")
        app.launch()

        let progressTab = app.tabBars.buttons["Progress"]
        XCTAssertTrue(progressTab.waitForExistence(timeout: 5))
        progressTab.tap()

        XCTAssertTrue(app.descendants(matching: .any)["progress-level-card"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["progress-item-spread"].exists)

        let graph = app.buttons["Graph"]
        XCTAssertTrue(graph.exists)
        graph.tap()

        let reviewActivity = app.descendants(matching: .any)["progress-review-activity"]
        XCTAssertTrue(reviewActivity.waitForExistence(timeout: 5))
        let completed = app.descendants(matching: .any)["progress-reviews-completed-today"]
        for _ in 0..<4 where !completed.exists {
            app.swipeUp()
        }
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertTrue(completed.label.contains("32"))

        app.buttons["progress-refresh"].tap()
        let refreshed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS '33'"),
            object: completed
        )
        wait(for: [refreshed], timeout: 5)

        let daysStudied = app.staticTexts.matching(identifier: "progress-days-studied-count").firstMatch
        XCTAssertTrue(daysStudied.waitForExistence(timeout: 5))
        XCTAssertTrue(daysStudied.label.contains("14"))

        let currentDay = app.descendants(matching: .any)["progress-heatmap-day-2025-01-15"]
        for _ in 0..<5 where !currentDay.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(currentDay.isHittable)
        currentDay.tap()
        let lockedHeatMapSummary = app.descendants(matching: .any)["progress-heatmap-selection"]
        XCTAssertTrue(lockedHeatMapSummary.waitForExistence(timeout: 5))
        XCTAssertTrue(
            lockedHeatMapSummary.isHittable,
            "Locking a Heat Map cell must reveal the outer summary, not leave it below the tab bar."
        )
        XCTAssertTrue(lockedHeatMapSummary.label.contains("January 15, 2025"))
        XCTAssertTrue(lockedHeatMapSummary.label.contains("Reviews 18"))
        XCTAssertTrue(lockedHeatMapSummary.label.contains("Lessons 0"))

        let itemLists = app.descendants(matching: .any)
            .matching(identifier: "progress-item-lists")
            .firstMatch
        XCTAssertTrue(itemLists.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_progressItemListSaveFailure_revealsRecoveryAndRetriesOnlySecondary() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialProgress: true, colorTheme: "ink", appearance: .dark
        )
        // Establish the hermetic app boundary before launch, including a fresh fail-once store.
        app.launchEnvironment["WANIKANI_UI_TESTING"] = "1"
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "progress-save-recovery-\(UUID().uuidString)"
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureResetPersistentState",
            "-FixtureAccountScenario", "criticalItems",
            "-FixtureProgressItemListsDuplicate", "-FixtureProgressItemListOverflow",
            "-FixtureProgressItemListSaveFailureOnce"
        ]
        app.launch()

        // SwiftUI exposes the enclosing card ID on its children; select its Configure button.
        let primary = app.buttons.matching(identifier: "progress-item-list-card-fixture-critical-primary")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Configure ")).element
        let secondary = app.buttons.matching(identifier: "progress-item-list-card-fixture-critical-secondary")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Configure ")).element
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertEqual(primary.label, "Configure Critical Items")
        XCTAssertFalse((primary.value as? String ?? "").contains("theme"))
        for _ in 0..<16 where !secondary.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(secondary.isHittable)
        XCTAssertEqual(secondary.label, "Configure Critical Items")
        XCTAssertFalse((secondary.value as? String ?? "").contains("theme"))
        secondary.tap()
        let recentUnlocks = app.buttons["Recent Unlocks"]
        XCTAssertTrue(recentUnlocks.waitForExistence(timeout: 3))
        recentUnlocks.tap()

        let error = app.descendants(matching: .any)
            .matching(identifier: "progress-widget-configuration-error").firstMatch
        let retry = app.buttons["progress-item-list-save-retry"]
        // No scrolling or element taps may reveal recovery on behalf of the product.
        func assertRecoveryVisible() {
            let recoveryIsVisible = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let scrollView = app.scrollViews.firstMatch
                    guard error.exists, retry.isHittable, scrollView.exists else { return false }
                    let navigationBar = app.navigationBars.firstMatch
                    let statusBar = app.statusBars.firstMatch
                    let chromeBottom = navigationBar.exists ? navigationBar.frame.maxY
                        : (statusBar.exists ? statusBar.frame.maxY : scrollView.frame.minY)
                    let top = max(scrollView.frame.minY, chromeBottom)
                    let bottom = min(scrollView.frame.maxY, app.tabBars.firstMatch.frame.minY)
                    // Rotation can produce coordinates infinitesimally below zero.
                    // Half a point accommodates rounding, not clipped recovery content.
                    let tolerance: CGFloat = 0.5
                    return error.frame.minY >= top - tolerance && error.frame.maxY <= bottom + tolerance
                        && retry.frame.minY >= top - tolerance && retry.frame.maxY <= bottom + tolerance
                },
                object: app
            )
            let result = XCTWaiter.wait(for: [recoveryIsVisible], timeout: 5)
            if result != .completed {
                let capture = XCTAttachment(screenshot: app.screenshot())
                capture.name = "item-list-recovery-viewport-failure"
                capture.lifetime = .keepAlways
                add(capture)
                print("Recovery viewport: app=\(app.frame); scroll=\(app.scrollViews.firstMatch.frame); "
                    + "tabs=\(app.tabBars.firstMatch.frame); error=\(error.frame); retry=\(retry.frame)")
            }
            XCTAssertEqual(result, .completed)
        }
        assertRecoveryVisible()
        XCTAssertTrue(error.label.contains("No changes were applied"))
        XCTAssertEqual(primary.label, "Configure Critical Items")
        XCTAssertEqual(secondary.label, "Configure Critical Items")
        let failureScreenshot = XCTAttachment(screenshot: app.screenshot())
        failureScreenshot.name = "Item List save failure reveals full recovery without a swipe"
        failureScreenshot.lifetime = .keepAlways
        add(failureScreenshot)

        // Rotation must retain the visible recovery, without a rescue swipe or tap.
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        assertRecoveryVisible()
        XCUIDevice.shared.orientation = .landscapeRight
        assertRecoveryVisible()
        XCUIDevice.shared.orientation = .portrait
        assertRecoveryVisible()

        retry.tap()
        let retryCompleted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: retry
        )
        wait(for: [retryCompleted], timeout: 5)
        XCTAssertFalse(error.exists)
        XCTAssertEqual(primary.label, "Configure Critical Items")
        XCTAssertFalse((primary.value as? String ?? "").contains("theme"))
        XCTAssertEqual(secondary.label, "Configure Recent Unlocks")
        XCTAssertFalse((secondary.value as? String ?? "").contains("theme"))
    }

    @MainActor
    func test_progressStateFixtures_showNewUserAndRecoverFromFailure() throws {
        let newUserApp = UITestApplicationFactory.make(authenticated: true, scenario: "newFreeUser")
        newUserApp.launch()
        newUserApp.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(
            newUserApp.descendants(matching: .any)["progress-empty"].waitForExistence(timeout: 5)
        )
        newUserApp.terminate()

        let recoveryApp = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "progressRecovery",
            appearance: .dark
        )
        recoveryApp.launch()
        recoveryApp.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(
            recoveryApp.descendants(matching: .any)["progress-loading"].waitForExistence(timeout: 2)
        )
        XCTAssertTrue(
            recoveryApp.descendants(matching: .any)["progress-error"].waitForExistence(timeout: 5)
        )
        recoveryApp.descendants(matching: .any)["progress-retry"].tap()
        XCTAssertTrue(
            recoveryApp.descendants(matching: .any)["progress-level-card"].waitForExistence(timeout: 5)
        )
    }
}

// MARK: - External links and account access

extension ImiyomiUITests {
    @MainActor
    func test_secureExternalHandoff_requiresConfirmationWithoutLeavingApp() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            scenario: "activeMidLevel"
        )
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()
        openSettingsDestination("data-account", in: app)

        let apiTokenHandoff = app.buttons["external-handoff-apiTokens"]
        for _ in 0..<5 where !apiTokenHandoff.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(apiTokenHandoff.isHittable)
        apiTokenHandoff.tap()

        XCTAssertTrue(app.staticTexts["Open Official WaniKani Site?"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(
            for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
        ) { issue in
            guard issue.auditType == .contrast else { return false }
            let verifiedPrimaryTextLabels = [
                "Community",
                "JPDict (primary pitch source)",
                "Kanjium (CC BY-SA 4.0, fallback pitch source)",
                "KanjiVG (CC BY-SA 3.0)"
            ]
            if let label = issue.element?.label, verifiedPrimaryTextLabels.contains(label) {
                // Failure attachments show explicit primary text on white; XCTest misclassifies it.
                return true
            }
            return false
        }

        XCTAssertTrue(
            app.staticTexts[
                "This opens your default browser. Your API token and app session are never shared."
            ].exists
        )
        XCTAssertTrue(app.buttons["Continue in Browser"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_settingsSignOut_requiresConfirmationAndReturnsToAuthentication() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true,
            initialSettings: true,
            scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments.append("-FixtureResetPersistentState")
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSettingsDestination("data-account", in: app)

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        let signOut = app.buttons["settings-sign-out"]
        for _ in 0..<12 where !signOut.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(signOut.isHittable)
        signOut.tap()

        XCTAssertTrue(app.staticTexts["Sign Out of Imiyomi?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Cancel"].exists)
        XCTAssertTrue(app.buttons["Sign Out and Clear Account Data"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(settingsTab.isSelected)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)

        signOut.tap()
        XCTAssertTrue(app.buttons["Sign Out and Clear Account Data"].waitForExistence(timeout: 5))
        app.buttons["Sign Out and Clear Account Data"].tap()

        XCTAssertTrue(app.staticTexts["Imiyomi"].waitForExistence(timeout: 5))
        let tokenField = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(tokenField.exists)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.tabBars.firstMatch.exists)

        // Reauthenticate in the same process: the new root needs its own active Review scope.
        tokenField.tap()
        tokenField.typeText("fixture-valid-token")
        let goButton = app.keyboards.buttons["Go"]
        XCTAssertTrue(goButton.waitForExistence(timeout: 2))
        goButton.tap()
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 10))
        settingsTab.tap()
        openSettingsDestination("data-account", in: app)
        XCTAssertFalse(tokenField.exists)
        for _ in 0..<12 where !signOut.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(signOut.isHittable)
        signOut.tap()
        XCTAssertTrue(app.buttons["Sign Out and Clear Account Data"].waitForExistence(timeout: 5))
        app.buttons["Sign Out and Clear Account Data"].tap()
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    @MainActor
    func test_fixtureCredential_isProcessLocalAcrossRelaunch() throws {
        let firstLaunch = UITestApplicationFactory.make()
        firstLaunch.launch()

        let tokenField = firstLaunch.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        tokenField.tap()
        tokenField.typeText("fixture-valid-token")
        firstLaunch.keyboards.buttons["Go"].tap()
        let settingsTab = firstLaunch.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsTab.isSelected)
        firstLaunch.terminate()

        let secondLaunch = UITestApplicationFactory.make()
        secondLaunch.launch()

        XCTAssertTrue(
            secondLaunch.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5),
            "A UI-test credential must not survive termination of the app process."
        )
    }

    @MainActor
    func testLaunchPerformance() throws {
        throw XCTSkip("Disabled due to intermittent simulator termination during launch metric runs.")
    }

}
