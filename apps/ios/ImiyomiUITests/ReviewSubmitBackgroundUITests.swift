import ImageIO
import UIKit
import Vision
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
        try exerciseResizeReview()
    }

    func test_resizingReviewPreservesReadingComposition() throws {
        try exerciseResizeReview(startOnReading: true)
    }

    func test_resizingReviewWithLargestTextKeepsPromptAndFieldUsable() throws {
        try exerciseResizeReview(largerText: true)
    }

    func test_resizingReadingWithLargestTextKeepsPromptAndCompositionVisible() throws {
        try exerciseResizeReview(startOnReading: true, largerText: true)
    }

    private func exerciseResizeReview(startOnReading: Bool = false, largerText: Bool = false) throws {
        let app = launchReview(appearance: .light, largerText: largerText)
        defer {
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
        let field = app.textFields["review-answer-field"]
        let submit = app.buttons["review-submit-button"]
        if startOnReading { advanceToReading(in: app, field: field) }
        let subject = activeSubject(in: app).label
        let question = try XCTUnwrap(field.placeholderValue)
        let isMeaning = question == "Enter meaning"
        field.tap()
        field.typeText(isMeaning ? "unrelate" : "hon")
        let draft = isMeaning ? "unrelate" : "ほn"
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertLessThan(app.frame.width, app.frame.height, "Start from the portrait viewport.")
        if !largerText {
            assertFullPortraitPrompt(in: app, field: field, submit: submit)
        }

        rotate(to: .landscapeLeft, in: app)
        XCTAssertEqual(field.placeholderValue, question)
        XCTAssertEqual(field.value as? String, draft)
        try capturePrompt("review-landscape-draft-and-submit", subject: subject, meaning: isMeaning, ocr: largerText)
        assertStudyColumn(in: app, field: field, submit: submit, largerText: largerText)
        assertPromptVisible(in: app, subject: subject, isMeaning: isMeaning)
        app.typeText(isMeaning ? "d" : "ka")
        let finishedDraft = isMeaning ? "unrelated" : "ほんか"
        XCTAssertEqual(field.value as? String, finishedDraft, "Editing should continue without refocusing.")
        let column = submit.frame
        submit.tap()

        let result = app.descendants(matching: .any)["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.value as? String, "Your answer: \(finishedDraft)")
        let undo = app.buttons["review-undo-button"]
        if !largerText {
            assertLandscapeFeedback(in: app, undo: undo, column: column)
        }
        rotate(to: .portrait, in: app)
        let feedback = app.scrollViews.containing(.button, identifier: "review-undo-button").firstMatch
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "Portrait feedback places Undo in the scroll view.")
        if undo.frame.isEmpty || !feedback.frame.contains(undo.frame) || !undo.isHittable { feedback.swipeUp() }
        XCTAssertTrue(undo.isHittable)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(activeSubject(in: app).label, subject)
        XCTAssertEqual(field.placeholderValue, question)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(result.exists)
    }

    private func rotate(to orientation: UIDeviceOrientation, in app: XCUIApplication) {
        XCUIDevice.shared.orientation = orientation
        let resized = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let window = app.frame
            return orientation.isLandscape ? window.width > window.height : window.height > window.width
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 5), .completed)
    }

    private func assertFullPortraitPrompt(in app: XCUIApplication, field: XCUIElement, submit: XCUIElement) {
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        let hero = app.staticTexts["app-screen-title"]
        XCTAssertTrue(hero.isHittable, "The focused portrait review has room for its full subject header.")
        XCTAssertLessThanOrEqual(hero.frame.maxY, field.frame.minY)
        XCTAssertEqual(submit.frame.midX, expectedStudyColumn(in: app).midX, accuracy: 2)
        XCTAssertEqual(field.frame.midX, submit.frame.midX, accuracy: 2)
        // The card and field each inset the editable text from the study column.
        XCTAssertGreaterThanOrEqual(field.frame.width, submit.frame.width - 60)
    }

    private func assertLandscapeFeedback(in app: XCUIApplication, undo: XCUIElement, column: CGRect) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let next = app.buttons["review-next-button"]
        XCTAssertTrue(undo.isHittable && next.isHittable)
        XCTAssertEqual(undo.frame.union(next.frame).midX, column.midX, accuracy: 2)
        XCTAssertEqual(next.frame.maxX, column.maxX, accuracy: 2)
        XCTAssertEqual(undo.frame.minY, next.frame.minY, accuracy: 1)
        XCTAssertEqual(undo.frame.height, next.frame.height, accuracy: 1)
        XCTAssertGreaterThanOrEqual(undo.frame.height, 44)
        for name in ["Today", "Reviews", "Lessons", "Progress", "Settings"] {
            let tab = app.tabBars.buttons[name]
            guard tab.exists, tab.isHittable else {
                XCTFail("The \(name) tab must remain visible and tappable in landscape feedback.")
                continue
            }
            XCTAssertFalse(tab.frame.intersects(undo.frame) || tab.frame.intersects(next.frame),
                           "Feedback actions must clear the system tabs.")
        }
    }

    private func capturePrompt(_ name: String, subject: String, meaning: Bool, ocr: Bool) throws {
        let image = XCUIScreen.main.screenshot()
        let screenshot = XCTAttachment(screenshot: image)
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        guard ocr else { return }

        // AX labels can remain complete even when the navigation bar covers the glyphs.
        // Check each script with its own recognizer against the same captured pixels.
        let data = image.pngRepresentation
        if XCUIDevice.shared.orientation.isLandscape {
            try assertPromptPadding(data)
        }
        let checks = [("ja-JP", [subject]), ("en-US", ["Vocabulary", meaning ? "Meaning" : "Reading"])]
        for (language, words) in checks {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = [language]
            try VNImageRequestHandler(data: data).perform([request])
            let rendered = (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: " ")
            for word in words {
                XCTAssertTrue(rendered.contains(word), "Expected \(word) in the screenshot. OCR read: \(rendered)")
            }
        }
    }

    // In this light landscape fixture, the left card is purple with white study text.
    // OCR can reconstruct a word even if its first or last strokes extend under system chrome.
    private func assertPromptPadding(_ data: Data) throws {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 844
        ]
        let image = try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
        let width = image.width
        let height = image.height
        XCTAssertGreaterThan(width, height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var card = IndexSet()
        var text = IndexSet()
        for row in 0..<height {
            let start = row * width * 4
            let band = stride(from: start, to: start + width * 2, by: 4).filter { index in
                let green = Int(pixels[index + 1])
                return Int(pixels[index + 2]) > green + 60 && Int(pixels[index]) > green + 25
            }
            guard band.count >= width / 20, let first = band.first, let last = band.last else { continue }
            card.insert(row)
            if stride(from: first, to: last, by: 4).contains(where: { index in
                min(pixels[index], pixels[index + 1], pixels[index + 2]) > 241
            }) {
                text.insert(row)
            }
        }
        let above = try XCTUnwrap(text.first) - XCTUnwrap(card.first)
        let below = try XCTUnwrap(card.last) - XCTUnwrap(text.last)
        XCTAssertGreaterThanOrEqual(min(above, below), 3, "Study text touches the top or bottom edge of the card.")
    }

    private func advanceToReading(in app: XCUIApplication, field: XCUIElement) {
        if field.placeholderValue == "Enter meaning" {
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            field.typeText("Room")
            XCTAssertEqual(field.value as? String, "Room")
            field.typeText("\n")
            XCTAssertTrue(app.buttons["review-next-button"].waitForExistence(timeout: 5))
            app.buttons["review-next-button"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
        }
        XCTAssertEqual(field.placeholderValue, "Enter reading")
    }

    private func assertStudyColumn(
        in app: XCUIApplication,
        field: XCUIElement,
        submit: XCUIElement,
        largerText: Bool
    ) {
        let editor = field.frame
        let action = submit.frame
        XCTAssertLessThanOrEqual(action.width, 601, "Keep Submit within the readable column.")
        if largerText {
            XCTAssertEqual(submit.label, "Submit")
            XCTAssertGreaterThanOrEqual(action.width, 44)
            XCTAssertGreaterThanOrEqual(action.height, 44)
        } else {
            XCTAssertGreaterThanOrEqual(editor.minX, action.minX - 1)
            XCTAssertLessThanOrEqual(editor.maxX, action.maxX + 1)
            XCTAssertEqual(action.midX, expectedStudyColumn(in: app).midX, accuracy: 2,
                           "Align the study controls within the usable area.")
        }
        XCTAssertTrue(field.isHittable)
        XCTAssertTrue(submit.isHittable)
        XCTAssertFalse(editor.intersects(action), "Submit must leave the focused editor visible.")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists)
        XCTAssertLessThanOrEqual(max(editor.maxY, action.maxY), keyboard.frame.minY + 1)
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
        let subject = activeSubject(in: app).label
        let isMeaning = field.placeholderValue == "Enter meaning"
        field.tap()
        field.typeText(isMeaning ? "unrelated" : "hoka")
        let draft = field.value as? String
        if largerText {
            try capturePrompt("review-largest-text-draft-and-submit", subject: subject, meaning: isMeaning, ocr: true)
        }
        assertPromptVisible(in: app, subject: subject, isMeaning: isMeaning)
        let submit = app.buttons["review-submit-button"]
        XCTAssertTrue(submit.isHittable, "Submit must remain usable above the keyboard.")
        let editor = field.frame
        let action = submit.frame
        let isInline = (editor.minY..<editor.maxY).contains(action.midY)
        let expectedColumn = expectedStudyColumn(in: app)
        if isInline {
            assertStudyColumn(in: app, field: field, submit: submit, largerText: largerText)
            // Only the editable text is inset an additional 12 points inside its container.
            XCTAssertEqual(editor.union(action).midX, expectedColumn.midX, accuracy: 8)
        } else {
            XCTAssertEqual(action.midX, expectedColumn.midX, accuracy: 2)
            XCTAssertEqual(action.width, expectedColumn.width, accuracy: 2)
        }
        dismissKeyboard(in: app, columnMinX: isInline ? editor.minX : action.minX)
        XCTAssertEqual(field.value as? String, draft, "Dismissing the keyboard must preserve the draft.")
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
        XCTAssertTrue(submit.isHittable)
        XCTAssertEqual(submit.frame.midX, expectedColumn.midX, accuracy: 2)
        XCTAssertEqual(submit.frame.width, expectedColumn.width, accuracy: 2)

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

    private func dismissKeyboard(in app: XCUIApplication, columnMinX: CGFloat) {
        // Start inside the balanced study column. The scroll view's full frame
        // includes the padding beside it and can also extend beneath the side rail.
        let viewport = studyViewport(in: app)
        let top = max(app.frame.minY, viewport.minY) + 25
        let bottom = app.keyboards.firstMatch.frame.minY - 25
        XCTAssertGreaterThan(bottom, top + 40)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: columnMinX + 8 - app.frame.minX, dy: top - app.frame.minY)
        )
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: bottom - top)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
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

    private func studyScrollView(in app: XCUIApplication) -> XCUIElement {
        app.scrollViews.containing(.textField, identifier: "review-answer-field").firstMatch
    }

    private func expectedStudyColumn(in app: XCUIApplication) -> CGRect {
        let usable = studyViewport(in: app).insetBy(dx: 16, dy: 0)
        let width = min(usable.width, 600)
        let windowCenter = app.windows.firstMatch.frame.midX
        let left = min(max(windowCenter - width / 2, usable.minX), usable.maxX - width)
        return CGRect(x: left, y: usable.minY, width: width, height: usable.height)
    }

    private func studyViewport(in app: XCUIApplication) -> CGRect {
        let answerID = "review-answer-field"
        let scrollView = studyScrollView(in: app)
        // The ScrollView can extend behind the Duo's side bar. Its content uses the safe area.
        let content = scrollView.children(matching: .other).containing(.textField, identifier: answerID).firstMatch
        return content.exists ? content.frame : scrollView.frame
    }

    private func activeSubject(in app: XCUIApplication) -> XCUIElement {
        let compactSubject = app.descendants(matching: .any)["review-active-subject"].firstMatch
        return compactSubject.exists ? compactSubject : app.staticTexts["app-screen-title"]
    }

    private func assertPromptVisible(in app: XCUIApplication, subject: String, isMeaning: Bool) {
        let character = activeSubject(in: app)
        let question = isMeaning ? "Meaning" : "Reading"
        let compactKind = app.descendants(matching: .any)["review-active-question-kind"].firstMatch
        let expectedKind = "Vocabulary \(question)"
        let kind = compactKind.exists ? compactKind : app.staticTexts[expectedKind]
        let keyboard = app.keyboards.firstMatch
        XCTAssertFalse(subject.isEmpty)
        XCTAssertEqual(character.label, subject)
        XCTAssertEqual(kind.label, expectedKind)
        let editor = app.textFields["review-answer-field"].frame
        let submit = app.buttons["review-submit-button"].frame
        for cue in [character, kind] {
            XCTAssertTrue(cue.isHittable, "\(cue.label) must stay visible while typing.")
            XCTAssertGreaterThanOrEqual(cue.frame.minY, app.frame.minY)
            XCTAssertLessThanOrEqual(cue.frame.maxY, keyboard.frame.minY)
            XCTAssertFalse(cue.frame.intersects(editor) || cue.frame.intersects(submit))
        }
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
