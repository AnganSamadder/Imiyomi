import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct SampleReviewRepositoryTests {
    private let store: SampleAccountStore
    private let repository: SampleReviewRepository
    private let assignment: AssignmentSnapshot

    init() throws {
        let store = SampleAccountStore()
        let assignment = try #require(store.reviewAssignments.first)
        self.store = store
        self.assignment = assignment
        repository = SampleReviewRepository(store: store)
    }

    private func makeViewModel() -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: store,
            subjectRelationsRepository: store,
            studyMaterialRepository: store,
            settingsRepository: store,
            shufflesInitialQueue: false,
            offlineStudyAvailability: .onlineOnly
        )
    }

    @Test func restoresFeedbackAndUndoUntilNextFinishesTheSampleReview() async throws {
        let initial = makeViewModel()
        await initial.load()
        try #require(initial.prompt?.questionType == .meaning)
        initial.userAnswer = "ocean"
        await initial.submitCurrentAnswer()
        #expect(try await repository.fetchActiveQueueItems().count == 2)
        await initial.undo()
        #expect(try await repository.fetchActiveQueueItems().isEmpty)
        #expect(try await repository.fetchPendingReviews().isEmpty)

        initial.userAnswer = "mountainn"
        await initial.submitCurrentAnswer()
        try #require(initial.lastAnswerCorrect == true)
        #expect(initial.answerFeedbackHint != nil)
        #expect(try await repository.countHalfCompletions() == 1)
        await initial.next()
        try #require(initial.prompt?.questionType == .reading)
        initial.userAnswer = "やま"
        await initial.submitCurrentAnswer()
        #expect(store.reviewAssignments == [assignment])
        #expect(try await repository.fetchReviewMutations().isEmpty)

        let restored = makeViewModel()
        await restored.load()
        try #require(restored.canUndo)
        await restored.undo()
        #expect(try await repository.countHalfCompletions() == 1)
        #expect(restored.prompt?.questionType == .reading)
        restored.userAnswer = "やま"
        await restored.submitCurrentAnswer()
        await restored.next()
        #expect(restored.state == .complete)
        #expect(restored.completionSummary.correct == 2)
        #expect(restored.completionSummary.incorrect == 0)
        #expect(restored.attemptHistory.last?.startingSRSStage == assignment.srsStage)
        #expect(store.reviewAssignments.isEmpty)
        #expect(try await repository.fetchPendingReviews().isEmpty)
        #expect(try await repository.fetchReviewMutations().isEmpty)
        await restored.returnToToday()
        #expect(try await repository.fetchReviewSession() == nil)
        #expect(SampleAccountStore().reviewAssignments.count == 1)
    }

    @Test func acceptsOnlyTheGradedPayloadAndRestoresBeforeFinalization() async throws {
        let initial = makeViewModel()
        await initial.load()
        initial.userAnswer = "ocean"
        await initial.submitCurrentAnswer()
        for _ in 0..<2 {
            await initial.next()
            let prompt = try #require(initial.prompt)
            initial.userAnswer = prompt.questionType == .meaning ? "mountain" : "やま"
            await initial.submitCurrentAnswer()
        }
        let pending = try #require(try await repository.fetchPendingReviews().first)
        let feedback = try #require(try await repository.fetchReviewSession())
        try #require(pending.isComplete)
        func payload(meaningMistakes: Int) -> ReviewMutationPayload {
            ReviewMutationPayload(
                assignmentID: assignment.id, subjectID: assignment.subjectID,
                subjectType: assignment.subjectType.rawValue,
                incorrectMeaningAnswers: meaningMistakes, incorrectReadingAnswers: 0, createdAt: pending.updatedAt
            )
        }
        await #expect(throws: ReviewMutationError.journalMismatch) {
            _ = try await repository.prepareReviewMutation(payload(meaningMistakes: 0))
        }
        await #expect(throws: ReviewMutationError.journalUnsupported) {
            _ = try await repository.submitReview(
                assignmentId: assignment.id, incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0
            )
        }
        await #expect(throws: ReviewAnswerPersistenceError.atomicBatchUnsupported) {
            _ = try await repository.finalizeOfflineReview(pending: pending, expected: feedback, successor: feedback)
        }

        let graded = payload(meaningMistakes: 1)
        let prepared = try await repository.prepareReviewMutation(graded)
        guard case .accepted(let accepted) = try await repository.submitReviewMutation(prepared) else {
            Issue.record("The graded sample review should be accepted locally.")
            return
        }
        #expect(accepted.acceptedResult?.isCoherent(with: graded) == true)
        await #expect(throws: ReviewMutationError.journalMismatch) {
            _ = try await repository.submitReviewMutation(prepared)
        }
        await #expect(throws: ReviewMutationError.journalMismatch) {
            try await repository.finalizeAcceptedReviewMutation(accepted, sessionSnapshot: feedback)
        }
        #expect(store.reviewAssignments == [assignment])
        #expect(try await repository.fetchReviewMutations() == [accepted])

        try await verifyRestoredProgress(for: graded)
    }

    private func verifyRestoredProgress(for graded: ReviewMutationPayload) async throws {
        let restored = makeViewModel()
        await restored.load()
        #expect(restored.canUndo == false)
        await restored.next()
        #expect(restored.state == .complete)
        #expect(restored.completionSummary.incorrect == 1)
        #expect(store.reviewAssignments.isEmpty)
        let progress = try await store.fetchProgress(now: Date())
        #expect(progress.currentSRSStage(for: assignment.subjectID) == assignment.srsStage)
        let accuracy = try #require(progress.summary(for: .today).correctPercentage)
        #expect(accuracy < 100)
        let practice = try await store.fetchExtraStudy(now: Date())
        #expect(practice.recentMistakes.map(\.id) == [assignment.subjectID])
        let expiry = try #require(practice.recentMistakesValidUntil)
        #expect(expiry == graded.createdAt.addingTimeInterval(24 * 60 * 60))
        let dashboard = DashboardHomeViewModel(repository: store, extraStudyRepository: store)
        await dashboard.retryExtraStudy()
        #expect(dashboard.recentMistakesCard?.count == 1)
        let expired = try await store.fetchExtraStudy(now: expiry.addingTimeInterval(1))
        #expect(expired.recentMistakes.isEmpty)
        #expect(expired.recentMistakesValidUntil == nil)
    }
}
