import XCTest
import UIKit

@MainActor
final class ReadingSubmissionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    func test_lightKeyboardReturnFinalizesReadingAndUndo() {
        exerciseSubmission(appearance: .light, keyboardReturn: true)
    }

    func test_darkStandardTextKeyboardReturnFinalizesReadingAndUndo() {
        exerciseSubmission(appearance: .dark, keyboardReturn: true)
    }

    func test_darkLargeTextSubmitFinalizesReadingAndUndo() {
        exerciseSubmission(appearance: .dark, keyboardReturn: false)
    }

    private func exerciseSubmission(appearance: UITestAppearance, keyboardReturn: Bool) {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "reviewVocabulary", appearance: appearance
        )
        app.launchArguments += ["-FixtureReviewTerminalN", "-FixtureResetPersistentState",
                                "-UIPreferredContentSizeCategoryName",
                                keyboardReturn ? UIContentSizeCategory.large.rawValue
                                    : UIContentSizeCategory.accessibilityMedium.rawValue]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }
        app.tabBars.buttons["Reviews"].tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        if field.placeholderValue == "Enter meaning" {
            field.tap()
            field.typeText("Book\n")
            XCTAssertTrue(app.staticTexts["review-answer-result"].waitForExistence(timeout: 5))
            app.buttons["review-next-button"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
        }
        XCTAssertEqual(field.placeholderValue, "Enter reading")
        field.tap()
        field.typeText("hon")
        XCTAssertEqual(field.value as? String, "ほn")
        if keyboardReturn {
            field.typeText("\n")
        } else {
            let submit = app.buttons["review-submit-button"]
            UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
            submit.tap()
        }
        let result = app.staticTexts["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Correct")
        XCTAssertEqual(result.value as? String, "Your answer: ほん")
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Finalized reading - \(appearance)"
        capture.lifetime = .keepAlways
        add(capture)
        app.buttons["review-undo-button"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.placeholderValue, "Enter reading")
        XCTAssertTrue(["", "Enter reading"].contains(field.value as? String ?? ""))
    }
}
