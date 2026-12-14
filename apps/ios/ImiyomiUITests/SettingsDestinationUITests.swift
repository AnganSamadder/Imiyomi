import XCTest

@MainActor
final class SettingsDestinationUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws { application?.terminate() }

    func testHelpExplainsWhoSupportsImiyomiAndOpensAbout() {
        let app = launchControlledSettings(extraArguments: [])
        let help = app.buttons["settings-help-guide"]
        reveal(help, in: app)
        XCTAssertTrue(help.label.contains("Help and Guides"))
        help.tap()

        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 5))
        let disclosure = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Imiyomi is an unofficial WaniKani client.")
        ).firstMatch
        reveal(disclosure, in: app)
        XCTAssertEqual(disclosure.identifier, "help-third-party-identity")
        let about = app.buttons["help-about-imiyomi"]
        reveal(about, in: app)
        XCTAssertEqual(about.label, "Privacy, Feedback, and Credits")
        capture("imiyomi-help-attribution", in: app)
        about.tap()

        XCTAssertTrue(app.navigationBars["About Imiyomi"].waitForExistence(timeout: 5))
        let identity = app.descendants(matching: .any)["about-app-info"]
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        XCTAssertTrue(identity.label.hasPrefix("Imiyomi"))
        XCTAssertTrue(identity.label.contains("Unofficial WaniKani client"))
        goBack(in: app)
        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 5))
    }

    func testAboutOffersOfflinePrivacyAndTestFlightFeedback() {
        let app = launchControlledSettings(extraArguments: [])
        openPage("about", in: app)
        XCTAssertTrue(app.navigationBars["About Imiyomi"].waitForExistence(timeout: 5))

        let privacy = app.buttons["about-privacy"]
        reveal(privacy, in: app)
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 5))
        let removal = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Check Saved Work"))
        reveal(removal.firstMatch, in: app)
        goBack(in: app)

        let feedback = app.buttons["about-feedback"]
        reveal(feedback, in: app)
        feedback.tap()
        XCTAssertTrue(app.navigationBars["Send Feedback"].waitForExistence(timeout: 5))
        let report = app.buttons["feedback-quick-report"]
        reveal(report, in: app)
        report.tap()
        XCTAssertTrue(app.buttons["Continue in Browser"].waitForExistence(timeout: 5))
        let reportURL = "https://imiyomi.angan.dev/support#report"
        let destination = app.staticTexts.matching(NSPredicate(format: "label == %@", reportURL))
        XCTAssertTrue(destination.firstMatch.exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Continue in Browser"].waitForNonExistence(timeout: 3))

        // The network-denied fixture rejects external actions before handing off to the browser.
        report.tap()
        let proceed = app.buttons["Continue in Browser"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 5))
        proceed.tap()
        let blocked = app.alerts["Couldn’t Open Report on the Website"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 5))
        XCTAssertTrue(blocked.staticTexts["External actions are disabled during testing."].exists)
        blocked.buttons["OK"].tap()
        XCTAssertTrue(blocked.waitForNonExistence(timeout: 3))
        let instructions = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Send Beta Feedback"))
        reveal(instructions.firstMatch, in: app)

        let email = app.buttons["feedback-email"]
        reveal(email, in: app)
        email.tap()
        let draft = app.alerts["Email the Developer"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(draft.buttons["Open Email Draft"].exists)
        XCTAssertTrue(draft.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "+imiyomi@gmail.com")
        ).firstMatch.exists)
        draft.buttons["Cancel"].tap()
        XCTAssertTrue(draft.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.navigationBars["Send Feedback"].exists)
        goBack(in: app)
        goBack(in: app)
        XCTAssertTrue(app.buttons["settings-about"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testFailedAudioSaveRemainsRecoverableAfterBack_light() {
        exerciseFailedSave(appearance: .light)
    }

    func testFailedAudioSaveRemainsRecoverableAfterBack_dark() {
        exerciseFailedSave(appearance: .dark)
    }

    func testFailedAudioSaveRemainsRecoverableAfterBack_largerText() {
        exerciseFailedSave(appearance: .dark, largerText: true)
    }

    func testCancelledInitialLoadCanRecoverOnRetainedDestination() {
        let app = UITestApplicationFactory.make(initialSettings: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-FixtureSettingsLoadHold", "-FixtureManualLoadingControl"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        openPage("audio", in: app)
        XCTAssertFalse(app.switches["settings-review-audio-autoplay"].exists)
        app.tabBars.buttons["Today"].tap()
        app.tabBars.buttons["Settings"].tap()
        let load = app.buttons["settings-load-start"]
        // A retained destination may resume loading through its hub's appearance.
        // Otherwise its explicit idle recovery must start the real load.
        if load.waitForExistence(timeout: 2) {
            reveal(load, in: app)
            load.tap()
        }
        let release = app.buttons["fixture-release-held-loads"]
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        release.tap()
        let reviewAudio = app.switches["settings-review-audio-autoplay"]
        XCTAssertTrue(reviewAudio.waitForExistence(timeout: 5))
        XCTAssertTrue(reviewAudio.isEnabled)
        XCTAssertEqual(reviewAudio.value as? String, "0")
        XCTAssertTrue(app.navigationBars["Audio"].exists)
    }

    func testPermissionRefreshesWhenNotificationsReopens() {
        let app = launchControlledSettings(extraArguments: ["-FixtureNotificationPermissionControl"])
        openPage("notifications", in: app)
        let permission = app.staticTexts["settings-notification-permission"]
        XCTAssertTrue(permission.waitForExistence(timeout: 5))
        XCTAssertEqual(permission.label, "Allowed")
        let reminders = app.switches["settings-study-notifications"]
        UITestNativeControl.toggle(reminders)
        XCTAssertEqual(reminders.value as? String, "1")
        app.tabBars.buttons["Today"].tap()
        let change = app.buttons["fixture-toggle-notification-permission"]
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        change.tap()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(permission.waitForExistence(timeout: 5))
        XCTAssertEqual(permission.label, "Blocked in iOS Settings")
        XCTAssertTrue(reminders.isEnabled, "A blocked permission must still allow explicitly disabling saved intent.")
        XCTAssertEqual(reminders.value as? String, "1")
        app.tabBars.buttons["Today"].tap()
        change.tap()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertEqual(permission.label, "Allowed")
        XCTAssertTrue(reminders.isEnabled)
        XCTAssertEqual(reminders.value as? String, "1", "Permission recovery must preserve the existing saved consent.")
        let explanation = app.staticTexts["settings-website-email-preferences-introduction"]
        reveal(explanation, in: app)
        XCTAssertTrue(explanation.label.contains("cannot read or change your current website email choices"))
        let website = app.buttons["external-handoff-accountSettings"]
        reveal(website, in: app)
        website.tap()
        XCTAssertTrue(app.buttons["Continue in Browser"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[
            "This opens your default browser. Your API token and app session are never shared."
        ].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Notifications"].exists)
    }

    func testReminderChoicesStayInactiveUntilRetryAndSurviveRelaunch() {
        let app = launchSettings(appearance: .light, largerText: false)
        openPage("notifications", in: app)
        let saved = app.staticTexts["settings-reminder-saved-choices"]
        reveal(saved, in: app)
        XCTAssertTrue(saved.label.contains("Review alerts on"))
        let reviews = app.switches["settings-reminder-reviews"]
        reveal(reviews, in: app)
        UITestNativeControl.toggle(reviews)
        let quiet = app.switches["settings-reminder-quiet-hours"]
        reveal(quiet, in: app)
        UITestNativeControl.toggle(quiet)
        let apply = app.buttons["settings-reminder-apply"]
        reveal(apply, in: app)
        apply.tap()
        let retry = app.buttons["settings-save-retry"]
        reveal(retry, in: app, down: true)
        XCTAssertTrue(saved.label.contains("Review alerts on"), "Failed drafts must not become saved choices.")
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        reveal(saved, in: app)
        XCTAssertTrue(saved.label.contains("Review alerts off"))
        XCTAssertFalse(saved.label.contains("Quiet hours off"))
        app.terminate()
        app.launch()
        openPage("notifications", in: app)
        reveal(saved, in: app)
        XCTAssertTrue(saved.label.contains("Review alerts off"))
        XCTAssertFalse(saved.label.contains("Quiet hours off"))
        reveal(reviews, in: app)
        XCTAssertEqual(reviews.value as? String, "0")
    }

    func testUnsupportedReminderSettingsStayBlockedAfterRetry() {
        let app = launchControlledSettings(extraArguments: ["-FixtureSettingsUnsupportedFormat"])
        openPage("notifications", in: app)
        let message = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "compatible app version"))
            .firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["settings-study-notifications"].exists)
        XCTAssertFalse(app.buttons["settings-reminder-apply"].exists)
        let retry = app.buttons["settings-notification-load-retry"]
        reveal(retry, in: app)
        retry.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings-reminder-apply"].exists)
    }

    func testAccountReplacementIsolatesHeldSaveSuccess() {
        exerciseHeldSaveAccountReplacement(fails: false)
    }

    func testAccountReplacementIsolatesHeldSaveFailure() {
        exerciseHeldSaveAccountReplacement(fails: true)
    }

    private func exerciseHeldSaveAccountReplacement(fails: Bool) {
        let app = launchControlledSettings(extraArguments: [
            fails ? "-FixtureSettingsSaveFailureAfterHold" : "-FixtureSettingsSaveHold"
        ])
        openPage("audio", in: app)
        let reviewAudio = app.switches["settings-review-audio-autoplay"]
        reveal(reviewAudio, in: app)
        UITestNativeControl.toggle(reviewAudio)
        XCTAssertTrue(app.descendants(matching: .any)["settings-save-in-progress"].waitForExistence(timeout: 5))
        goBack(in: app)
        openPage("data-account", in: app)
        let authentication = app.buttons["Authentication"]
        reveal(authentication, in: app)
        authentication.tap()
        let token = app.secureTextFields["wanikani-api-token-field"]
        reveal(token, in: app)
        token.tap()
        token.typeText("fixture-replacement-token")
        let submit = app.keyboards.buttons["Go"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()
        let confirm = app.alerts.buttons["Replace Token and Clear Data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(token.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["settings-audio"].waitForExistence(timeout: 10))
        let release = app.buttons["fixture-release-held-loads"]
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        release.tap()
        openPage("audio", in: app)
        reveal(reviewAudio, in: app)
        XCTAssertTrue(reviewAudio.isEnabled)
        XCTAssertEqual(reviewAudio.value as? String, "0")
        XCTAssertFalse(app.buttons["settings-save-retry"].exists)
        goBack(in: app)
        openPage("data-account", in: app)
        XCTAssertFalse(app.buttons["settings-save-retry"].exists)
        XCTAssertTrue(app.buttons["Authentication"].exists)
    }

    private func launchControlledSettings(extraArguments: [String]) -> XCUIApplication {
        let app = UITestApplicationFactory.make(initialSettings: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-FixtureManualLoadingControl"
        ] + extraArguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        return app
    }

    private func exerciseFailedSave(appearance: UITestAppearance, largerText: Bool = false) {
        let app = launchSettings(appearance: appearance, largerText: largerText)
        capture("settings-hub-\(appearance.rawValue)-\(largerText)", in: app)
        openPage("audio", in: app)
        let reviewAudio = app.switches["settings-review-audio-autoplay"]
        reveal(reviewAudio, in: app)
        XCTAssertEqual(reviewAudio.value as? String, "0")
        UITestNativeControl.toggle(reviewAudio)
        let retry = app.buttons["settings-save-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(reviewAudio.value as? String, "1", "A failed save must retain the draft.")
        goBack(in: app)
        reveal(retry, in: app, down: true)
        XCTAssertTrue(retry.isEnabled, "Recovery stays available on the hub after Back.")
        capture("settings-failed-save-hub-\(appearance.rawValue)-\(largerText)", in: app)
        openPage("study", in: app)
        reveal(retry, in: app, down: true)
        XCTAssertTrue(retry.isEnabled)
        let undo = app.switches["settings-undo-button"]
        reveal(undo, in: app)
        XCTAssertFalse(undo.isEnabled, "Unrelated controls stay disabled until the failed save is resolved.")
        goBack(in: app)
        openPage("audio", in: app)
        reveal(reviewAudio, in: app)
        XCTAssertEqual(reviewAudio.value as? String, "1")
        reveal(retry, in: app, down: true)
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        reveal(reviewAudio, in: app)
        XCTAssertTrue(reviewAudio.isEnabled)
        XCTAssertEqual(reviewAudio.value as? String, "1")
        app.terminate()
        app.launch()
        openPage("audio", in: app)
        reveal(reviewAudio, in: app)
        XCTAssertEqual(reviewAudio.value as? String, "1", "Retry must save the exact retained draft durably.")
    }

    private func launchSettings(appearance: UITestAppearance, largerText: Bool) -> XCUIApplication {
        let app = UITestApplicationFactory.make(initialSettings: true, appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-FixtureSettingsSaveStorageFailureOnce"
        ]
        if largerText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }

        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
        return app
    }

    private func openPage(_ name: String, in app: XCUIApplication) {
        let link = app.buttons["settings-\(name)"]
        XCTAssertTrue(link.waitForExistence(timeout: 5), "Settings must expose the \(name) destination.")
        reveal(link, in: app)
        link.tap()
    }

    private func goBack(in app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, down: Bool = false) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<16 where !element.isHittable {
            let frame = element.frame
            let shouldScrollDown = frame.isEmpty ? down : frame.midY < app.frame.midY
            if shouldScrollDown { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable,
                      "Control must remain reachable: \(element.identifier), frame: \(element.frame)")
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
