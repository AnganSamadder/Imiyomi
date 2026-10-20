import XCTest
import UIKit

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
            capture("appearance-\(theme)-light", in: app)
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
    func test_systemModeUpdatesRenderedThemeAndExplicitModeOverridesDevice() throws {
        defer { XCUIDevice.shared.appearance = .light }
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel"
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-system"
        app.launch()
        openAppearance(app)
        restoreDefaults(app)
        XCTAssertEqual(app.buttons["settings-theme-mode"].value as? String, "System")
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
            // False records every issue as a test failure; none is waived.
            return false
        }

        let mode = app.buttons["settings-theme-mode"]
        reveal(mode, in: app, downward: true)
        mode.tap()
        app.buttons["Light"].tap()
        XCTAssertEqual(mode.value as? String, "Light")
        assertSurface([239, 243, 232], in: app)
        restoreDefaults(app)
        XCUIDevice.shared.appearance = .light
    }

    @MainActor
    func test_darkThemeReachesProgressTodaySheetsAndCommunity() throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "activeMidLevel",
            colorTheme: "ink", appearance: .dark
        )
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: "appearance"] += "-surfaces"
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
        let community = app.buttons["Community"]
        reveal(community, in: app)
        community.tap()
        let done = app.buttons["presented-route-dismiss"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        capture("appearance-ink-dark-community", in: app)
        done.tap()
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
        let explanation = app.staticTexts["Restores WaniKani colors and System display mode."]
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

    @MainActor
    private func assertSurface(_ expected: [Int], in app: XCUIApplication) {
        // Sample the screen's left margin, outside cards and text, to prove actual
        // root palette propagation rather than only the selected setting's label.
        let deadline = Date().addingTimeInterval(5)
        var actual: [Int] = []
        repeat {
            actual = surfacePixel(in: app)
            if actual.count == 3, zip(actual, expected).allSatisfy({ abs($0 - $1) <= 8 }) { return }
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline
        XCTFail("Rendered surface \(actual) did not match \(expected)")
    }

    @MainActor
    private func surfacePixel(in app: XCUIApplication) -> [Int] {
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
