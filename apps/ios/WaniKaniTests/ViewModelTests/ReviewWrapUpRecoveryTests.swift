import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

extension ReviewWrapUpBatchTests {
    @Test(arguments: [ReviewMutationPhase.accepted, .reconciliationRequired, .retryable, .prepared])
    func inferredPendingOutsideSelectedBatchFailsBeforePruningOrPersistence(phase: ReviewMutationPhase) async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        let frozen = try #require(repository.reviewSessionSnapshot)
        try #require(frozen.pendingCommitAssignmentID == nil)
        try #require(frozen.wrapUpAssignmentIDs == Array(1...10))
        let pending = PendingReviewSnapshot(
            assignmentID: 11, subjectID: 111, subjectType: "radical", hasReadings: false,
            meaningCompleted: true, readingCompleted: true,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now,
            originalAvailableAt: now, originalSRSStage: 1
        )
        let review = Review(
            id: 11, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 11, subjectID: 111,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
        repository.pendingReviews[11] = pending
        repository.reviewMutations[11] = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: 11, subjectID: 111, subjectType: "radical",
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: now
            ),
            phase: phase,
            acceptedResult: phase == .accepted
                ? ReviewMutationAcceptedResult(review: review, updatedAssignment: nil) : nil,
            updatedAt: now
        )
        repository.activeQueueItems["999-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: 999, subjectID: 9990, subjectType: "radical", questionType: "Meaning"
        )
        let mutationsBefore = repository.reviewMutations
        let activeBefore = repository.activeQueueItems
        let restored = makeSUT()

        await restored.load()

        if case .failed = restored.state {} else { Issue.record("Inferred pending membership must fail closed") }
        await restored.next()
        await restored.persistVisibleSessionFromView()
        #expect(repository.reviewSessionSnapshot == frozen)
        #expect(repository.pendingReviews[11] == pending)
        #expect(repository.reviewMutations == mutationsBefore)
        #expect(repository.activeQueueItems == activeBefore)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.acceptedMutationFinalizationAttemptCount == 0)
    }

}
