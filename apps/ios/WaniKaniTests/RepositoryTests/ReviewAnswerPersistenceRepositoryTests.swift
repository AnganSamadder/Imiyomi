import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct ReviewAnswerPersistenceRepositoryTests {
    @Test("A graded answer saves pending progress and active queue changes together")
    func persistsAnswerBatch() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: MockReviewRepository(),
            persistenceManager: persistence
        )
        try persistence.upsertActiveQueueItem(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            questionType: "Meaning"
        )
        let pending = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let reading = ActiveQueueItemSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            questionType: "Reading"
        )
        let meaning = ActiveQueueItemSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            questionType: "Meaning"
        )

        try await repository.persistReviewAnswer(
            pendingReview: pending,
            activeQueueUpserts: [reading],
            activeQueueDeletes: [meaning]
        )

        let savedPending = try #require(persistence.fetchPendingReview(assignmentID: 42))
        #expect(savedPending.incorrectMeaningAnswers == 1)
        #expect(savedPending.meaningCompleted == false)
        #expect(persistence.fetchActiveQueueItems() == [reading])
    }

    @Test("A final answer and its exact feedback session commit together before UI advancement")
    func persistsFinalAnswerAndFeedbackSessionAtomically() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: MockReviewRepository(),
            persistenceManager: persistence
        )
        let completedAt = Date(timeIntervalSince1970: 1_700_000_000.125)
        let pending = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: true,
            incorrectMeaningAnswers: 2,
            incorrectReadingAnswers: 1,
            updatedAt: completedAt
        )
        let session = ReviewSessionSnapshot.empty()

        try await repository.persistReviewAnswer(
            pendingReview: pending,
            activeQueueUpserts: [],
            activeQueueDeletes: [],
            sessionSnapshot: session
        )

        #expect(persistence.fetchPendingReview(assignmentID: 42) == pending)
        #expect(try persistence.fetchReviewSession() == session)
        #expect(try persistence.fetchReviewMutation(assignmentID: 42) == nil)
    }

    @Test("Undo atomically restores pending, queue, session, and prepared mutation state")
    func persistsUndoRecoveryEnvelopeAtomically() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: MockReviewRepository(),
            persistenceManager: persistence
        )
        let postAnswerPending = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "radical",
            hasReadings: false,
            meaningCompleted: true,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let active = ActiveQueueItemSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "radical",
            questionType: "Meaning"
        )
        let prepared = ReviewMutationSnapshot.prepared(
            ReviewMutationPayload(
                assignmentID: 42,
                subjectID: 420,
                subjectType: "radical",
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                createdAt: postAnswerPending.updatedAt
            ),
            updatedAt: postAnswerPending.updatedAt
        )
        try persistence.upsertPendingReview(postAnswerPending)
        try persistence.upsertActiveQueueItem(
            assignmentID: active.assignmentID,
            subjectID: active.subjectID,
            subjectType: active.subjectType,
            questionType: active.questionType
        )
        try persistence.saveReviewMutation(prepared)
        try persistence.saveReviewSession(.empty())
        let postUndoSession = ReviewSessionSnapshot.empty()

        try await repository.persistReviewUndo(
            pendingProgress: .delete(assignmentID: 42),
            activeQueueUpserts: [],
            activeQueueDeletes: [active],
            preparedMutationToDelete: prepared,
            sessionSnapshot: postUndoSession
        )

        #expect(persistence.fetchPendingReview(assignmentID: 42) == nil)
        #expect(persistence.fetchActiveQueueItems().isEmpty)
        #expect(try persistence.fetchReviewMutation(assignmentID: 42) == nil)
        #expect(try persistence.fetchReviewSession() == postUndoSession)
    }

    @Test("Undo rolls back all staged changes when exact prepared-journal validation fails")
    func undoJournalMismatchRollsBackPendingQueueAndSession() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: MockReviewRepository(),
            persistenceManager: persistence
        )
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let pending = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "radical",
            hasReadings: false,
            meaningCompleted: true,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: savedAt
        )
        let active = ActiveQueueItemSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "radical",
            questionType: "Meaning"
        )
        let durablePrepared = ReviewMutationSnapshot.prepared(
            ReviewMutationPayload(
                assignmentID: 42,
                subjectID: 420,
                subjectType: "radical",
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                createdAt: savedAt
            ),
            updatedAt: savedAt
        )
        let stalePrepared = durablePrepared.transitioning(
            to: .prepared,
            statusMessage: "stale",
            updatedAt: savedAt.addingTimeInterval(1)
        )
        let postAnswerSession = ReviewSessionSnapshot(
            state: "ready",
            phase: "feedback",
            queuePolicy: "normal",
            currentItem: nil,
            currentPromptSource: nil,
            unseenQueue: [],
            activeQueue: [],
            readyOrder: [],
            sessionItems: [],
            stepCount: 1,
            userAnswer: "Enter",
            lastAnswerCorrect: true,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: 42,
            attemptHistory: [],
            undo: nil,
            canUndo: true,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: false,
            wrapUpRemainingCount: 0,
            timerModeEnabled: false,
            pendingHalfCompletionCount: 1,
            pronunciationRandomOffset: 0,
            savedAt: savedAt
        )
        try persistence.upsertPendingReview(pending)
        try persistence.upsertActiveQueueItem(
            assignmentID: active.assignmentID,
            subjectID: active.subjectID,
            subjectType: active.subjectType,
            questionType: active.questionType
        )
        try persistence.saveReviewMutation(durablePrepared)
        try persistence.saveReviewSession(postAnswerSession)

        await #expect(throws: ReviewMutationError.journalMismatch) {
            try await repository.persistReviewUndo(
                pendingProgress: .delete(assignmentID: 42),
                activeQueueUpserts: [],
                activeQueueDeletes: [active],
                preparedMutationToDelete: stalePrepared,
                sessionSnapshot: .empty()
            )
        }

        #expect(persistence.fetchPendingReview(assignmentID: 42) == pending)
        #expect(persistence.fetchActiveQueueItems() == [active])
        #expect(try persistence.fetchReviewMutation(assignmentID: 42) == durablePrepared)
        #expect(try persistence.fetchReviewSession() == postAnswerSession)
    }

    @Test("A dirty shared context fails before the answer batch changes storage")
    func dirtyContextFailsBeforeAnswerMutation() async throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.autosaveEnabled = false
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: MockReviewRepository(),
            persistenceManager: persistence
        )
        let unresolved = PersistentPendingReview(
            assignmentID: 99,
            subjectID: 990,
            subjectType: "radical",
            hasReadings: false,
            meaningCompleted: false,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )
        persistence.context.insert(unresolved)
        let answer = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        await #expect(throws: ReviewAnswerPersistenceError.dirtyPersistenceContext) {
            try await repository.persistReviewAnswer(
                pendingReview: answer,
                activeQueueUpserts: [],
                activeQueueDeletes: [],
                sessionSnapshot: .empty()
            )
        }

        #expect(persistence.context.hasChanges)
        #expect(persistence.fetchPendingReview(assignmentID: 42) == nil)
        #expect(try persistence.fetchReviewMutation(assignmentID: 42) == nil)
        persistence.context.rollback()
    }
}
