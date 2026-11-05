import UIKit
import XCTest

@MainActor
final class ReviewSubmitBackgroundUITests: FixtureUITestCase {
    func test_submitBackgroundMatchesScreen_light() throws {
        try exerciseSubmitBackground(appearance: .light)
    }

    func test_submitBackgroundMatchesScreen_dark() throws {
        try exerciseSubmitBackground(appearance: .dark)
    }

    func test_submitBackgroundMatchesScreen_largerText() throws {
        try exerciseSubmitBackground(appearance: .dark, largerText: true)
    }

    private func exerciseSubmitBackground(appearance: UITestAppearance, largerText: Bool = false) throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "reviewVocabulary", colorTheme: "matcha", appearance: appearance
        )
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureReviewSubjectNavigation", "-FixtureResetPersistentState"
        ]
        if largerText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }
        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 5))
        reviews.tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(field.placeholderValue == "Enter meaning" ? "unrelated" : "hoka")
        let draft = field.value as? String
        let submit = app.buttons["review-submit-button"]
        XCTAssertTrue(submit.isHittable, "Submit must remain usable above the keyboard.")
        // The keyboard's prediction strip is also a ScrollView. Use screen
        // coordinates to drag the review content rather than the prediction strip.
        let top = app.navigationBars.firstMatch.frame.maxY + 25
        let bottom = app.keyboards.firstMatch.frame.minY - 25
        XCTAssertGreaterThan(bottom, top + 40)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: 8, dy: top)
        )
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: bottom - top)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, draft, "Dismissing the keyboard must preserve the draft.")
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
        XCTAssertTrue(submit.isHittable)

        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "submit-background-\(appearance.rawValue)-\(largerText ? "large" : "standard")"
        attachment.lifetime = .keepAlways
        add(attachment)
        // Compare the empty screen margin with the margin beside and below Submit.
        // Relative positions avoid depending on a particular device or palette RGB value.
        let image = try XCTUnwrap(screenshot.image.cgImage)
        for x in [app.frame.minX + 4, app.frame.maxX - 4] {
            let screen = try rgb(image, at: CGPoint(x: x, y: submit.frame.minY - 20), frame: app.frame)
            for y in [submit.frame.midY, submit.frame.maxY + 4] {
                let bar = try rgb(image, at: CGPoint(x: x, y: y), frame: app.frame)
                for channel in 0..<3 {
                    XCTAssertEqual(bar[channel], screen[channel], accuracy: 3,
                                   "The Submit surround must continue the screen background.")
                }
            }
        }

        submit.tap()
        XCTAssertTrue(app.staticTexts["review-answer-result"].waitForExistence(timeout: 5))
        let undo = app.buttons["review-undo-button"]
        if !undo.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(undo.isHittable)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
    }

    private func rgb(_ image: CGImage, at point: CGPoint, frame: CGRect) throws -> [Double] {
        let scaleX = CGFloat(image.width) / frame.width
        let scaleY = CGFloat(image.height) / frame.height
        let rect = CGRect(x: (point.x - frame.minX) * scaleX,
                          y: (point.y - frame.minY) * scaleY, width: 2, height: 2).integral
        let patch = try XCTUnwrap(image.cropping(to: rect))
        var pixels = [UInt8](repeating: 0, count: 4)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(patch, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixels.prefix(3).map(Double.init)
    }
}
