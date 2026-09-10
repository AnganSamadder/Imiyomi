import XCTest
@testable import WaniKani

@MainActor
final class ReviewSessionAccessibilityFocusPolicyTests: XCTestCase {
    func test_target_prioritizesGradedResultAndUsesCorrectionOnlyWhileAnswering() {
        XCTAssertNil(
            ReviewAnswerAccessibilityFocusPolicy.target(
                phase: .answering,
                hasCorrection: false
            )
        )
        XCTAssertEqual(
            ReviewAnswerAccessibilityFocusPolicy.target(
                phase: .answering,
                hasCorrection: true
            ),
            .correction
        )
        XCTAssertEqual(
            ReviewAnswerAccessibilityFocusPolicy.target(
                phase: .feedback,
                hasCorrection: false
            ),
            .result
        )
        XCTAssertEqual(
            ReviewAnswerAccessibilityFocusPolicy.target(
                phase: .feedback,
                hasCorrection: true
            ),
            .result,
            "A stale correction must not steal focus from the graded result."
        )
    }
}
