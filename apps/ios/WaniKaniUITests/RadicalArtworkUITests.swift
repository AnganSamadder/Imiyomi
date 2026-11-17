import XCTest
import UIKit

@MainActor
final class RadicalArtworkUITests: XCTestCase {
    func test_imageRadicalReviewHidesAnswerAcrossAppearancesAndLargerText() {
        for arguments in [["-AppleInterfaceStyle", "Light"], ["-AppleInterfaceStyle", "Dark"],
                          ["-AppleInterfaceStyle", "Dark", "-UIPreferredContentSizeCategoryName",
                           "UICTContentSizeCategoryAccessibilityM"]] {
            let app = launch(arguments: arguments)
            defer { app.terminate() }
            let heading = app.descendants(matching: .any).matching(identifier: "app-screen-title").firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(heading.label, "Radical, image character")
            XCTAssertFalse(app.staticTexts["pope"].exists)
            XCTAssertFalse(app.staticTexts["Pope"].exists)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Image radical review \(arguments.joined(separator: " "))"
            capture.lifetime = .keepAlways
            add(capture)
        }
    }

    func test_imageRadicalRemainsVisibleAfterKeyboardDismissal() throws {
        let app = launch(arguments: ["-AppleInterfaceStyle", "Dark"])
        defer { app.terminate() }
        let heading = app.descendants(matching: .any).matching(identifier: "app-screen-title").firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let artwork = app.webViews.firstMatch
        XCTAssertTrue(artwork.waitForExistence(timeout: 5))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            ((try? self.glyphInk(in: artwork.frame, app: app)) ?? 0) > 30
        }, object: artwork)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        let start = heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 120)))
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 3), .completed)
        XCTAssertGreaterThan(try glyphInk(in: artwork.frame, app: app), 30,
                             "The radical must remain visible after keyboard dismissal")
        XCTAssertFalse(app.staticTexts["字"].exists)
    }

    private func glyphInk(in frame: CGRect, app: XCUIApplication) throws -> Int {
        let screenshot = try XCTUnwrap(app.screenshot().image.cgImage)
        let scale = CGFloat(screenshot.width) / app.frame.width
        let image = try XCTUnwrap(screenshot.cropping(to: CGRect(
            x: frame.minX * scale, y: frame.minY * scale,
            width: frame.width * scale, height: frame.height * scale)))
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 0, to: bytes.count, by: 4).filter {
            bytes[$0] > 220 && bytes[$0 + 1] > 220 && bytes[$0 + 2] > 220
        }.count
    }

    func test_corruptImageExposesAccessibleRetryWithoutRevealingAnswer() {
        let app = launch(arguments: ["-FixtureReviewImageRadicalCorrupt"])
        defer { app.terminate() }
        let retry = app.buttons["Retry character image"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(retry.isHittable)
        XCTAssertGreaterThanOrEqual(retry.frame.width, 44)
        XCTAssertGreaterThanOrEqual(retry.frame.height, 44)
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["pope"].exists)
        XCTAssertTrue(app.textFields["review-answer-field"].exists)
    }

    private func launch(arguments: [String]) -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "activeMidLevel",
            appearance: arguments.contains("Dark") ? .dark : .light)
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureResetPersistentState", "-FixtureReviewSingleRadical", "-FixtureReviewImageRadical"] + arguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 5))
        reviews.tap()
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
        return app
    }
}
