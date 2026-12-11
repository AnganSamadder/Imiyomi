import XCTest
import Testing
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

@MainActor
struct ReviewSessionRecoveryFocusPolicyTests {
    @Test
    func automaticInputFocusRequiresReadyAnsweringWithoutErrorOrChart() {
        #expect(ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: true, phase: .answering,
            hasSubmissionError: false, isKanaChartPresented: false
        ))
        #expect(ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: false, phase: .answering,
            hasSubmissionError: false, isKanaChartPresented: false
        ) == false)
        #expect(ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: true, phase: .feedback,
            hasSubmissionError: false, isKanaChartPresented: false
        ) == false)
        #expect(ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: true, phase: .answering,
            hasSubmissionError: false, isKanaChartPresented: true
        ) == false)
    }

    @Test(arguments: [false, true])
    func failedAnswerDoesNotAutomaticallyReopenKeyboard(isKanaChartPresented: Bool) {
        #expect(ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: true, phase: .answering,
            hasSubmissionError: true, isKanaChartPresented: isKanaChartPresented
        ) == false)
    }

    @Test(arguments: [false, true])
    func submissionErrorTakesAccessibilityPriorityOverCorrection(hasCorrection: Bool) {
        #expect(ReviewAnswerAccessibilityFocusPolicy.target(
            phase: .answering, hasCorrection: hasCorrection, hasSubmissionError: true
        ) == .submissionError)
    }

    @Test
    func gradedResultKeepsAccessibilityPriorityOverStaleError() {
        #expect(ReviewAnswerAccessibilityFocusPolicy.target(
            phase: .feedback, hasCorrection: true, hasSubmissionError: true
        ) == .result)
    }
}
