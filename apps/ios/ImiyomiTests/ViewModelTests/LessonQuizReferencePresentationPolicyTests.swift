import XCTest
@testable import WaniKani

final class LessonQuizReferencePresentationPolicyTests: XCTestCase {
    func test_shouldPresentAutomatically_requiresVisibleLessonRouteForOrdinarySession() {
        XCTAssertFalse(
            LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: true,
                canShowQuizReference: true,
                isRouteActive: false,
                isContentReplay: false
            )
        )
        XCTAssertTrue(
            LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: true,
                canShowQuizReference: true,
                isRouteActive: true,
                isContentReplay: false
            )
        )
    }

    func test_shouldPresentAutomatically_keepsContentReplayPresentationActive() {
        XCTAssertTrue(
            LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: true,
                canShowQuizReference: true,
                isRouteActive: false,
                isContentReplay: true
            )
        )
    }

    func test_shouldPresentAutomatically_requiresRetryAndReferenceContent() {
        XCTAssertFalse(
            LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: false,
                canShowQuizReference: true,
                isRouteActive: true,
                isContentReplay: false
            )
        )
        XCTAssertFalse(
            LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: true,
                canShowQuizReference: false,
                isRouteActive: true,
                isContentReplay: false
            )
        )
    }
}
