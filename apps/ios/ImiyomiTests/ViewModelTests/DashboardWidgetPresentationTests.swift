import Foundation
import XCTest
@testable import WaniKani

@MainActor
final class DashboardWidgetPresentationTests: XCTestCase {
    func test_communityDestinations_whenMapped_distinguishForumRootFromNativeCategories() {
        XCTAssertFalse(DashboardCommunityDestination.forums.requiresNativeCategoryResolution)
        XCTAssertEqual(
            DashboardCommunityDestination.allCases.filter(\.requiresNativeCategoryResolution),
            [.studyJournals, .bookClubs]
        )
    }

    func test_recentMistakesFlashcardState_revealsAdvancesCompletesAndRestarts() {
        var state = DashboardRecentMistakesFlashcardState(subjectIDs: [201, 202])

        state.revealOrAdvance()
        XCTAssertTrue(state.isAnswerRevealed)
        XCTAssertEqual(state.currentSubjectID, 201)

        state.revealOrAdvance()
        XCTAssertFalse(state.isAnswerRevealed)
        XCTAssertEqual(state.currentSubjectID, 202)

        state.revealOrAdvance()
        state.revealOrAdvance()
        XCTAssertTrue(state.isComplete)
        XCTAssertNil(state.currentSubjectID)

        state.restart()
        XCTAssertFalse(state.isComplete)
        XCTAssertFalse(state.isAnswerRevealed)
        XCTAssertEqual(state.currentSubjectID, 201)
    }

    func test_recentMistakesFlashcardState_whenSourceChanges_resetsToFirstConcealedCard() {
        var state = DashboardRecentMistakesFlashcardState(subjectIDs: [201, 202])
        state.revealOrAdvance()
        state.revealOrAdvance()
        state.revealOrAdvance()

        state.reconcile(subjectIDs: [301])

        XCTAssertFalse(state.isComplete)
        XCTAssertFalse(state.isAnswerRevealed)
        XCTAssertEqual(state.currentSubjectID, 301)
        XCTAssertFalse(state.canGoPrevious)
        XCTAssertFalse(state.canGoNext)
    }
}
