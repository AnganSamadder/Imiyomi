import XCTest
@testable import WaniKaniCore

final class ReviewPresentationOrderTests: XCTestCase {
    func test_priority_matchesAllFourOfficialReviewOrderingPolicies() {
        XCTAssertEqual(ReviewPresentationOrder.shuffled.priority(srsStage: 8, subjectLevel: 60), 0)

        XCTAssertEqual(ReviewPresentationOrder.apprenticeFirst.priority(srsStage: 4, subjectLevel: 60), 0)
        XCTAssertEqual(ReviewPresentationOrder.apprenticeFirst.priority(srsStage: 5, subjectLevel: 1), 1)

        XCTAssertLessThan(
            ReviewPresentationOrder.lowerSRSStagesFirst.priority(srsStage: 2, subjectLevel: 60),
            ReviewPresentationOrder.lowerSRSStagesFirst.priority(srsStage: 7, subjectLevel: 1)
        )
        XCTAssertLessThan(
            ReviewPresentationOrder.lowerLevelsFirst.priority(srsStage: 8, subjectLevel: 1),
            ReviewPresentationOrder.lowerLevelsFirst.priority(srsStage: 1, subjectLevel: 5)
        )
    }

    func test_explanation_preservesOfficialOrderingIntent() {
        XCTAssertEqual(ReviewPresentationOrder.shuffled.explanation, "Randomizes the full queue.")
        XCTAssertEqual(
            ReviewPresentationOrder.apprenticeFirst.explanation,
            "Serves Apprentice items first, then shuffles the rest."
        )
        XCTAssertEqual(
            ReviewPresentationOrder.lowerSRSStagesFirst.explanation,
            "Serves Apprentice, Guru, Master, then Enlightened."
        )
        XCTAssertEqual(
            ReviewPresentationOrder.lowerLevelsFirst.explanation,
            "Prioritizes items from lower WaniKani levels."
        )
    }
}
