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

    func test_resizingReviewPreservesDraftAndCentersStudyColumn() throws {
        let app = launchReview(appearance: .light)
        defer {
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
        let field = app.textFields["review-answer-field"]
        let subject = app.staticTexts["app-screen-title"]
        let submit = app.buttons["review-submit-button"]
        let originalSubject = subject.label
        let question = try XCTUnwrap(field.placeholderValue)
        let isMeaning = question == "Enter meaning"
        field.tap()
        field.typeText(isMeaning ? "unrelate" : "ho")
        let draft = isMeaning ? "unrelate" : "ほ"
        XCTAssertEqual(field.value as? String, draft)
        let fieldInset = field.frame.minX - submit.frame.minX
        XCTAssertLessThan(app.frame.width, app.frame.height, "Start from the portrait viewport.")

        XCUIDevice.shared.orientation = .landscapeLeft
        let resized = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 5), .completed)
        XCTAssertEqual(subject.label, originalSubject)
        XCTAssertEqual(field.placeholderValue, question)
        XCTAssertEqual(field.value as? String, draft)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "review-landscape-draft-and-submit"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        assertStudyColumn(in: app, field: field, submit: submit, fieldInset: fieldInset)
        app.typeText(isMeaning ? "d" : "ka")
        let finishedDraft = isMeaning ? "unrelated" : "ほか"
        XCTAssertEqual(field.value as? String, finishedDraft, "Editing should continue without refocusing.")
        let column = submit.frame
        submit.tap()

        let result = app.descendants(matching: .any)["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.value as? String, "Your answer: \(finishedDraft)")
        XCTAssertEqual(app.buttons["review-next-button"].frame.maxX, column.maxX, accuracy: 2)
        XCUIDevice.shared.orientation = .portrait
        let undo = app.buttons["review-undo-button"]
        if !undo.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(undo.isHittable)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(subject.label, originalSubject)
        XCTAssertEqual(field.placeholderValue, question)
        XCTAssertFalse(result.exists)
    }

    private func assertStudyColumn(
        in app: XCUIApplication,
        field: XCUIElement,
        submit: XCUIElement,
        fieldInset: CGFloat
    ) {
        XCTAssertLessThanOrEqual(submit.frame.width, 601, "Keep Submit within the readable column.")
        XCTAssertEqual(field.frame.minX - submit.frame.minX, fieldInset, accuracy: 2)
        XCTAssertEqual(field.frame.midX, submit.frame.midX, accuracy: 2)
        XCTAssertEqual(submit.frame.midX, studyViewport(in: app).midX, accuracy: 8,
                       "Center the study controls in the scroll viewport.")
        XCTAssertTrue(field.isHittable)
        XCTAssertLessThanOrEqual(field.frame.maxY, submit.frame.minY + 1)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists)
        XCTAssertLessThanOrEqual(submit.frame.maxY, keyboard.frame.minY + 1)
        XCTAssertTrue(submit.isHittable)
    }

    private func launchReview(appearance: UITestAppearance, largerText: Bool = false) -> XCUIApplication {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "reviewVocabulary", colorTheme: "matcha", appearance: appearance
        )
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-UITestingInitialReviews",
            "-FixtureReviewSubjectNavigation", "-FixtureResetPersistentState"
        ]
        if largerText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        return app
    }

    private func exerciseSubmitBackground(appearance: UITestAppearance, largerText: Bool = false) throws {
        let app = launchReview(appearance: appearance, largerText: largerText)
        defer { app.terminate() }
        let field = app.textFields["review-answer-field"]
        field.tap()
        field.typeText(field.placeholderValue == "Enter meaning" ? "unrelated" : "hoka")
        let draft = field.value as? String
        let submit = app.buttons["review-submit-button"]
        XCTAssertTrue(submit.isHittable, "Submit must remain usable above the keyboard.")
        // The keyboard's prediction strip is also a ScrollView. Use screen
        // coordinates to drag the review content rather than the prediction strip.
        let viewport = studyViewport(in: app)
        let top = max(app.frame.minY, viewport.minY) + 25
        let bottom = app.keyboards.firstMatch.frame.minY - 25
        XCTAssertGreaterThan(bottom, top + 40)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: viewport.minX - app.frame.minX + 8, dy: top - app.frame.minY)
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
        try assertSubmitBackground(in: app, image: image, submit: submit.frame)

        submit.tap()
        XCTAssertTrue(app.staticTexts["review-answer-result"].waitForExistence(timeout: 5))
        let undo = app.buttons["review-undo-button"]
        if largerText {
            let next = app.buttons["review-next-button"]
            XCTAssertTrue(next.exists)
            XCTAssertLessThanOrEqual(undo.frame.maxY, next.frame.minY,
                                     "Stack the feedback actions at accessibility text sizes.")
        }
        if !undo.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(undo.isHittable)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
    }

    private func assertSubmitBackground(in app: XCUIApplication, image: CGImage, submit: CGRect) throws {
        let viewport = studyViewport(in: app)
        for sampleX in [viewport.minX + 4, viewport.maxX - 4] {
            let screen = try rgb(image, at: CGPoint(x: sampleX, y: submit.minY - 20), frame: app.frame)
            for sampleY in [submit.midY, submit.maxY + 4] {
                let bar = try rgb(image, at: CGPoint(x: sampleX, y: sampleY), frame: app.frame)
                for channel in 0..<3 {
                    XCTAssertEqual(bar[channel], screen[channel], accuracy: 3,
                                   "The Submit surround must continue the screen background.")
                }
            }
        }
    }

    private func studyViewport(in app: XCUIApplication) -> CGRect {
        // The ScrollView can extend behind the Duo's side bar. Its content uses the safe area.
        app.scrollViews.firstMatch.children(matching: .other).firstMatch.frame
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
