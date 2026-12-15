import XCTest
import UIKit

private let appearancePresets: [(id: String, name: String)] = [
    ("imiyomi", "Imiyomi"), ("wanikani", "Classic"), ("matcha", "Matcha"), ("sakura", "Sakura"),
    ("ink", "Ink"), ("aurora", "Aurora"), ("marigold", "Marigold"), ("deep-sea", "Deep Sea"),
    ("ember", "Ember"), ("blue-hour", "Blue Hour"), ("parchment", "Parchment"),
    ("wisteria", "Wisteria"), ("neon-dusk", "Neon Dusk")
]

private struct AppearanceAuditElement {
    let type: XCUIElement.ElementType
    let label: String
    let frame: CGRect
}

private enum AppearanceAuditScope {
    static func isOccludedPresetLabel(
        isContrast: Bool, reported: AppearanceAuditElement,
        preset: AppearanceAuditElement?, navigationBottom: CGFloat
    ) -> Bool {
        guard isContrast, reported.type == .staticText,
              let preset, preset.type == .button,
              !reported.label.isEmpty, reported.label == preset.label,
              reported.frame == preset.frame, !reported.frame.isEmpty,
              [reported.frame.origin.x, reported.frame.origin.y,
               reported.frame.width, reported.frame.height, navigationBottom].allSatisfy({ $0.isFinite }),
              navigationBottom > 0 else { return false }
        // Only the synthesized whole-card label partly outside the app window
        // and entirely behind this screen's opaque navigation/status region.
        return reported.frame.minY < 0 && reported.frame.maxY <= navigationBottom
    }
    @MainActor
    static func isOccludedPresetLabel(_ issue: XCUIAccessibilityAuditIssue, in app: XCUIApplication) -> Bool {
        guard issue.auditType == .contrast, let element = issue.element, element.exists else { return false }
        let reported = AppearanceAuditElement(type: element.elementType, label: element.label, frame: element.frame)
        let navigation = app.navigationBars.firstMatch
        guard navigation.exists else { return false }
        for (theme, _) in appearancePresets {
            let button = app.buttons["appearance-theme-\(theme)"]
            guard button.exists, button.label == reported.label else { continue }
            let preset = AppearanceAuditElement(type: button.elementType, label: button.label, frame: button.frame)
            guard AppearanceAuditScope.isOccludedPresetLabel(
                isContrast: true, reported: reported, preset: preset, navigationBottom: navigation.frame.maxY
            ) else { continue }
            // Prove ownership through this exact preset's descendants as well
            // as its label and frame; never exempt unrelated navigation text.
            return button.staticTexts.allElementsBoundByIndex.contains {
                $0.label == reported.label && $0.frame == reported.frame
            }
        }
        return false
    }

    static func assertOcclusionFilterRejectsVisibleAndUnrelatedElements() {
        let frame = CGRect(x: 16, y: -80, width: 181, height: 96)
        let preset = AppearanceAuditElement(type: .button, label: "Matcha", frame: frame)
        let report = AppearanceAuditElement(type: .staticText, label: "Matcha", frame: frame)
        func classify(_ element: AppearanceAuditElement, owner: AppearanceAuditElement?) -> Bool {
            AppearanceAuditScope.isOccludedPresetLabel(
                isContrast: true, reported: element, preset: owner, navigationBottom: 124
            )
        }
        XCTAssertTrue(classify(report, owner: preset))
        XCTAssertFalse(classify(report, owner: nil))
        XCTAssertFalse(classify(.init(type: .staticText, label: "Other", frame: frame), owner: preset))
        XCTAssertFalse(classify(.init(type: .button, label: "Matcha", frame: frame), owner: preset))
        let shifted = AppearanceAuditElement(type: .staticText, label: "Matcha", frame: frame.offsetBy(dx: 1, dy: 0))
        XCTAssertFalse(classify(shifted, owner: preset))
        for rectangle in [CGRect(x: 16, y: 200, width: 181, height: 96),
                          CGRect(x: 16, y: -20, width: 181, height: 160),
                          CGRect(x: 16, y: -80, width: CGFloat.infinity, height: 96)] {
            let element = AppearanceAuditElement(type: .staticText, label: "Matcha", frame: rectangle)
            let owner = AppearanceAuditElement(type: .button, label: "Matcha", frame: rectangle)
            XCTAssertFalse(classify(element, owner: owner))
        }
        XCTAssertFalse(AppearanceAuditScope.isOccludedPresetLabel(
            isContrast: false, reported: report, preset: preset, navigationBottom: 124
        ))
    }
}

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

        for (theme, name) in appearancePresets {
            let choice = app.buttons["appearance-theme-\(theme)"]
            reveal(choice, in: app)
            XCTAssertEqual(choice.label, name)
            XCTAssertTrue(choice.isEnabled)
            XCTAssertGreaterThanOrEqual(choice.frame.height, 44)
            choice.tap()
            XCTAssertTrue(choice.isSelected)
            XCTAssertEqual(choice.value as? String, "Selected")
            capture("appearance-\(theme)-light", in: app)
        }
        checkThemePersistence("neon-dusk", name: "Neon Dusk", darkSurface: [31, 16, 38], in: app)
        let matcha = app.buttons["appearance-theme-matcha"]
        reveal(matcha, in: app)
        matcha.tap()
        checkThemePersistence("matcha", name: "Matcha", darkSurface: [20, 26, 18], in: app)
    }

    @MainActor
    private func checkThemePersistence(
        _ id: String, name: String, darkSurface: [Int], in app: XCUIApplication
    ) {
        let mode = app.buttons["settings-theme-mode"]
        reveal(mode, in: app, downward: true)
        mode.tap()
        app.buttons["Dark"].tap()
        XCTAssertEqual(mode.value as? String, "Dark")
        let choice = app.buttons["appearance-theme-\(id)"]
        reveal(choice, in: app)
        XCTAssertEqual(choice.value as? String, "Selected")
        capture("appearance-\(id)-picker-dark", in: app)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let appearance = app.buttons["settings-appearance"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        XCTAssertTrue((appearance.value as? String)?.contains(name) == true)
        app.tabBars.buttons["Today"].tap()
        XCTAssertFalse(app.staticTexts["Blood and Matcha"].exists)
        assertSurface(darkSurface, in: app)
        capture("appearance-\(id)-today-dark", in: app)
        app.tabBars.buttons["Settings"].tap()
        openAppearance(app)
        reveal(choice, in: app)
        XCTAssertEqual(choice.value as? String, "Selected")

        app.terminate()
        app.launch()
        openAppearance(app)
        XCTAssertEqual(app.buttons["settings-theme-mode"].value as? String, "Dark")
        reveal(choice, in: app)
        XCTAssertEqual(choice.value as? String, "Selected")
        restoreDefaults(app)
        reveal(mode, in: app, downward: true)
        XCTAssertEqual(mode.value as? String, "System")
        XCTAssertEqual(app.buttons["appearance-theme-imiyomi"].value as? String, "Selected")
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
        for (id, name) in [("ink", "Ink"), ("parchment", "Parchment")] {
            let choice = app.buttons["appearance-theme-\(id)"]
            reveal(choice, in: app)
            choice.tap()
            XCTAssertEqual(choice.value as? String, "Selected")
            let preview = app.staticTexts["appearance-current-theme"]
            reveal(preview, in: app)
            XCTAssertEqual(preview.label, name)
            capture("appearance-\(id)-dark-largest-text-preview", in: app)
            restoreDefaults(app)
            let mode = app.buttons["settings-theme-mode"]
            reveal(mode, in: app, downward: true)
            XCTAssertEqual(mode.value as? String, "System")
        }
    }

    @MainActor
    func test_systemWithoutOverrideFollowsLiveChangesAndColdDarkLaunch() {
        let device = XCUIDevice.shared
        let prior = device.appearance
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel",
            appearance: .dark, followSystem: true
        )
        defer {
            app.terminate()
            device.appearance = prior
        }
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        XCTAssertFalse(app.launchArguments.contains("-darkModeEnabled"))
        app.launch()
        openAppearance(app)
        let mode = app.buttons["settings-theme-mode"]
        XCTAssertEqual(mode.value as? String, "System")
        XCTAssertEqual(device.appearance, .dark)
        assertSurface([16, 27, 27], in: app)
        for appearance in [UITestAppearance.light, .dark] {
            device.appearance = appearance.deviceAppearance
            XCTAssertEqual(device.appearance, appearance.deviceAppearance)
            XCTAssertEqual(mode.value as? String, "System")
            assertSurface(appearance == .dark ? [16, 27, 27] : [248, 244, 235], in: app)
        }
    }

    @MainActor
    func test_systemModeUpdatesRenderedThemeAndExplicitModeOverridesDevice() throws {
        AppearanceAuditScope.assertOcclusionFilterRejectsVisibleAndUnrelatedElements()
        defer { XCUIDevice.shared.appearance = .light }
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-system"
        app.launch()
        openAppearance(app)
        restoreDefaults(app)
        XCTAssertEqual(app.buttons["settings-theme-mode"].value as? String, "System")
        XCUIDevice.shared.appearance = .light
        assertSurface([248, 244, 235], in: app)
        XCUIDevice.shared.appearance = .dark
        assertSurface([16, 27, 27], in: app)
        app.buttons["appearance-theme-matcha"].tap()

        XCUIDevice.shared.appearance = .light
        assertSurface([239, 243, 232], in: app)
        capture("appearance-matcha-system-light", in: app)
        XCUIDevice.shared.appearance = .dark
        assertSurface([20, 26, 18], in: app)
        capture("appearance-matcha-system-dark", in: app)
        revealPreviewForAudit(in: app)
        capture("appearance-matcha-dark-preview-audit", in: app)
        try app.performAccessibilityAudit(for: .contrast) { issue in
            let detail = "\(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "No element supplied")"
            print("Appearance contrast audit: \(detail)")
            let attachment = XCTAttachment(string: detail)
            attachment.name = "appearance-contrast-issue"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            if AppearanceAuditScope.isOccludedPresetLabel(issue, in: app) {
                let reason = XCTAttachment(
                    string: "Offscreen synthesized preset label, entirely behind opaque navigation."
                )
                reason.name = "appearance-offscreen-contrast-exclusion"
                reason.lifetime = .keepAlways
                self.add(reason)
                return true
            }
            // Every visible or unclassified finding remains a test failure.
            return false
        }

        let mode = app.buttons["settings-theme-mode"]
        reveal(mode, in: app, downward: true)
        mode.tap()
        app.buttons["Light"].tap()
        XCTAssertEqual(mode.value as? String, "Light")
        assertSurface([239, 243, 232], in: app)
        restoreDefaults(app)
        assertSurface([16, 27, 27], in: app)
        app.terminate()
        app.launch()
        openAppearance(app)
        XCTAssertEqual(mode.value as? String, "System")
        assertSurface([16, 27, 27], in: app)
        XCUIDevice.shared.appearance = .light
        assertSurface([248, 244, 235], in: app)
    }

    @MainActor
    func test_darkThemeReachesProgressTodaySheetsAndCommunity() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel",
            colorTheme: "ink", appearance: .dark
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-surfaces"
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments.append("-FixtureExternalHandoffDiscarded")
        app.launch()
        for tab in ["Progress", "Today"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.staticTexts["app-screen-title"].waitForExistence(timeout: 5))
            assertSurface([18, 23, 31], in: app)
            capture("appearance-ink-dark-\(tab.lowercased())", in: app)
            XCTAssertFalse(app.staticTexts["Blood and Matcha"].exists)
        }
        app.buttons["dashboard-open-widget-customization"].tap()
        XCTAssertTrue(app.navigationBars["Customize Today"].waitForExistence(timeout: 5))
        capture("appearance-ink-dark-customize-sheet", in: app)
        app.buttons["Done"].firstMatch.tap()
        app.tabBars.buttons["Settings"].tap()
        let community = app.buttons["external-handoff-community"]
        reveal(community, in: app)
        XCTAssertFalse(app.buttons["settings-community"].exists)
        community.tap()
        let confirmation = app.alerts["Open Official WaniKani Site?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        capture("appearance-ink-dark-community", in: app)
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)
        XCTAssertTrue(community.isHittable)
        community.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Continue in Browser"].tap()
        let failure = app.alerts["Couldn’t Open WaniKani Community"]
        XCTAssertTrue(failure.waitForExistence(timeout: 5))
        failure.buttons["external-handoff-community-cancel"].firstMatch.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)
        XCTAssertFalse(app.staticTexts["community-privacy-note"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.buttons["settings-appearance"].exists)
    }

    @MainActor
    func test_globalThemeReachesSignedOutRootWithoutExternalTraffic() throws {
        let app = UITestApplicationFactory.make()
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-signedout"
        app.launchArguments += ["-appColorTheme", "ink"]
        app.launch()
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
        assertSurface([237, 240, 245], in: app)
        capture("appearance-ink-signed-out", in: app)
    }

    @MainActor
    func test_lessonReferenceUsesGlobalThemeAndAccessibleDismissal() throws {
        try checkLessonReference(largeText: false)
    }

    @MainActor
    func test_matchaReferenceDoneAtAccessibilityXXXL() throws {
        try checkLessonReference(largeText: true)
    }

    @MainActor
    private func checkLessonReference(largeText: Bool) throws {
        LessonReferenceAccessibilityAudit.assertClassifierBoundaries()
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "activeMidLevel", colorTheme: "matcha"
        )
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launchArguments += ["-UITestingInitialLessons"]
        if largeText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue
            ]
        }
        app.launch()
        let next = app.buttons["lesson-next-subject-button"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        next.tap()
        app.buttons["lesson-start-quiz-button"].tap()
        let field = app.textFields["lesson-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        field.typeText("wrong")
        XCTAssertEqual(field.value as? String, "wrong")
        let submit = app.buttons["lesson-submit-button"]
        if largeText { reveal(submit, in: app) }
        UITestNativeControl.waitForSubmit(submit, above: keyboard)
        submit.tap()
        let reference = app.navigationBars["Name"]
        XCTAssertTrue(reference.waitForExistence(timeout: 5))
        assertSurface([239, 243, 232], in: app)
        let done = reference.buttons["lesson-quiz-reference-dismiss"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertEqual(done.label, "Done")
        XCTAssertTrue(done.isEnabled && done.isHittable)
        capture(largeText ? "appearance-matcha-reference-AXXXL" : "appearance-matcha-lesson-reference", in: app)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "lesson-reference-accessibility-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        try LessonReferenceAccessibilityAudit.perform(in: app, test: self)
        done.tap()
        XCTAssertTrue(reference.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["lesson-quiz-feedback"].exists)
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
        for _ in 0..<12 {
            if app.buttons["settings-theme-mode"].isHittable { break }
            app.swipeDown()
        }
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, downward: Bool = false) {
        for _ in 0..<16 {
            if element.isHittable { break }
            if downward { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func revealPreviewForAudit(in app: XCUIApplication) {
        let preview = app.otherElements["appearance-preview"].firstMatch
        let explanation = app.staticTexts["Restores Imiyomi colors and System display mode."]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let top = app.navigationBars.firstMatch.frame.maxY + 8
        let bottom = app.tabBars.firstMatch.frame.minY - 8
        for _ in 0..<8 {
            if preview.frame.minY >= top && explanation.frame.maxY <= bottom { break }
            let delta = preview.frame.minY < top
                ? preview.frame.minY - top - 16
                : explanation.frame.maxY - bottom + 16
            let distance = max(-220, min(220, delta))
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)))
        }
        // Audit readable content, after proving the whole preview and reset text
        // are clear of navigation chrome and the translucent bottom tab bar.
        XCTAssertGreaterThanOrEqual(preview.frame.minY, top)
        XCTAssertLessThanOrEqual(preview.frame.maxY, bottom)
        XCTAssertLessThanOrEqual(explanation.frame.maxY, bottom)
    }

    @MainActor
    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

}

private extension AppearanceUITests {
    @MainActor
    func assertSurface(_ expected: [Int], in app: XCUIApplication) {
        // Sample the screen's left margin, outside cards and text, to prove actual
        // root palette propagation rather than only the selected setting's label.
        let deadline = Date().addingTimeInterval(5)
        var actual: [Int] = []
        repeat {
            actual = surfacePixel(in: app)
            if actual.count == 3, zip(actual, expected).allSatisfy({ abs($0 - $1) <= 8 }) { return }
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline
        let failure = XCTAttachment(screenshot: app.screenshot())
        failure.name = "Surface mismatch"
        failure.lifetime = .keepAlways
        add(failure)
        XCTFail("Rendered surface \(actual) did not match \(expected)")
    }

    @MainActor
    func surfacePixel(in app: XCUIApplication) -> [Int] {
        guard let source = app.screenshot().image.cgImage,
              let pixel = source.cropping(to: CGRect(
                x: Int(Double(source.width) * 0.01), y: source.height / 2, width: 1, height: 1
              )) else { return [] }
        var bytes = [UInt8](repeating: 0, count: 4)
        let result = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        return result ? bytes.prefix(3).map(Int.init) : []
    }
}
