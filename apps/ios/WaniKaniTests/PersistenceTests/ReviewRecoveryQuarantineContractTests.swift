import XCTest
@testable import WaniKaniCore

final class ReviewRecoveryQuarantineContractTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func test_successor_preservesCompatibleFeedbackDeadlineHistoryAndUncertainCommit_resetsUndo() throws {
        let original = try session(current: 2, pendingCommit: 3)
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1], pendingReviews: [pending(1), pending(2)], savedAt: now
        )
        XCTAssertEqual(next.currentItem, original.currentItem)
        XCTAssertEqual(next.phase, original.phase)
        XCTAssertEqual(next.state, original.state)
        XCTAssertEqual(next.stateMessage, original.stateMessage)
        XCTAssertEqual(next.userAnswer, "typed feedback")
        XCTAssertEqual(next.lastAnswerCorrect, false)
        XCTAssertEqual(next.answerFeedbackHint, "reading hint")
        XCTAssertEqual(next.submissionError, original.submissionError)
        XCTAssertEqual(next.retryAvailableAt, original.retryAvailableAt)
        XCTAssertEqual(next.pendingCommitAssignmentID, 3)
        XCTAssertEqual(next.attemptHistory, original.attemptHistory)
        XCTAssertEqual(next.localResourceBundle, original.localResourceBundle)
        XCTAssertEqual(next.stepCount, original.stepCount)
        XCTAssertEqual(next.queueRandomState, original.queueRandomState)
        XCTAssertFalse(next.canUndo)
        XCTAssertNil(next.undo)
        XCTAssertFalse(next.isRetryingUndoPersistence)
        XCTAssertEqual(next.unseenQueue.map(\.assignmentID), [2])
        XCTAssertEqual(next.activeQueue.map(\.assignmentID), [2])
        XCTAssertEqual(next.readyOrder.map(\.assignmentID), [2])
        XCTAssertEqual(next.delayedOrder?.map(\.assignmentID), [2])
        XCTAssertEqual(next.sessionItems.map(\.assignmentID), [2])
        XCTAssertEqual(next.pendingHalfCompletionCount, 1)
        XCTAssertEqual(next.wrapUpAssignmentIDs, [2])
        XCTAssertEqual(next.wrapUpRemainingCount, 1)
        XCTAssertTrue(next.isWrapUpEnabled)
    }

    func test_successor_staleCurrentClearsDraftAndSelectedCommit_butPreservesDeadlineAndHistory() throws {
        let original = try session(current: 1, pendingCommit: 1)
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1, 2], pendingReviews: [pending(1)], savedAt: now
        )
        XCTAssertNil(next.currentItem)
        XCTAssertNil(next.currentPromptSource)
        XCTAssertEqual(next.state, "rebuildAfterQuarantine")
        XCTAssertEqual(next.phase, "answering")
        XCTAssertEqual(next.userAnswer, "")
        XCTAssertNil(next.lastAnswerCorrect)
        XCTAssertNil(next.answerFeedbackHint)
        XCTAssertNil(next.submissionError)
        XCTAssertNil(next.pendingCommitAssignmentID)
        XCTAssertEqual(next.retryAvailableAt, original.retryAvailableAt)
        XCTAssertEqual(next.attemptHistory, original.attemptHistory)
        XCTAssertEqual(next.localResourceBundle, original.localResourceBundle)
        XCTAssertTrue(next.isWrapUpEnabled, "An exhausted batch must still exit instead of resuming outside work")
        XCTAssertNil(next.wrapUpAssignmentIDs)
        XCTAssertEqual(next.wrapUpRemainingCount, 0)
    }

    func test_successor_wrapMembershipCountsOutstandingPendingOutsideSessionQueue() throws {
        let original = try session(current: 1, pendingCommit: nil, changes: [
            "wrapUpAssignmentIDs": [1, 3], "wrapUpRemainingCount": 2
        ])
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1], pendingReviews: [pending(3, complete: true)], savedAt: now
        )
        XCTAssertEqual(next.wrapUpAssignmentIDs, [3])
        XCTAssertEqual(next.wrapUpRemainingCount, 1)
        XCTAssertTrue(next.isWrapUpEnabled)
    }

    func test_successor_legacyWrapCounterIsBoundedByOutstandingWork() throws {
        let original = try session(current: 1, pendingCommit: nil, changes: [
            "wrapUpAssignmentIDs": NSNull(), "wrapUpRemainingCount": 10
        ])
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1], pendingReviews: [], savedAt: now
        )
        XCTAssertNil(next.wrapUpAssignmentIDs)
        XCTAssertEqual(next.wrapUpRemainingCount, 1)
    }

    func test_successorDoesNotCountFinalizedCurrentFeedbackAsOutstandingWrapUpWork() throws {
        let base = try session(current: 2, pendingCommit: nil)
        let unfinished = base.sessionItems.filter { $0.assignmentID == 1 }
        let encoded = try JSONEncoder().encode(unfinished)
        let original = try session(current: 2, pendingCommit: nil, changes: [
            "sessionItems": JSONSerialization.jsonObject(with: encoded),
            "unseenQueue": [], "activeQueue": [], "readyOrder": [], "delayedOrder": [],
            "wrapUpRemainingCount": 1, "canUndo": false, "undo": NSNull()
        ])
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1], pendingReviews: [], savedAt: now
        )
        XCTAssertEqual(next.wrapUpRemainingCount, 0)
        XCTAssertTrue(next.isWrapUpEnabled)
        XCTAssertEqual(next.wrapUpAssignmentIDs, [2])
        XCTAssertEqual(next.currentItem, original.currentItem)
    }

    func test_successorMarksOldAttemptIDsAndDurablyRequestsQueueRebuild() throws {
        let original = try session(current: 2, pendingCommit: nil)
        let next = ReviewRecoveryQuarantineRequest.successor(
            from: original, removing: [1], pendingReviews: [pending(1), pending(2)], savedAt: now
        )
        XCTAssertEqual(next.attemptHistory, original.attemptHistory)
        XCTAssertEqual(next.quarantinedAttemptIDs, original.attemptHistory.map(\.id))
        XCTAssertEqual(next.needsQueueRebuildAfterQuarantine, true)
        let roundTrip = try JSONDecoder().decode(ReviewSessionSnapshot.self, from: JSONEncoder().encode(next))
        XCTAssertEqual(roundTrip, next)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        fields.removeValue(forKey: "quarantinedAttemptIDs")
        fields.removeValue(forKey: "needsQueueRebuildAfterQuarantine")
        let legacy = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: fields)
        )
        XCTAssertNil(legacy.quarantinedAttemptIDs)
        XCTAssertNil(legacy.needsQueueRebuildAfterQuarantine)
    }

    func test_requestRejectsEmptyUnknownAndDuplicateSelection() throws {
        for ids in [[], [99], [1, 1]] as [[Int]] {
            XCTAssertThrowsError(try request(ids: ids))
        }
    }

    func test_requestRejectsAcceptedUncertainAndCompletePendingWithoutSafeJournal() throws {
        for phase in [ReviewMutationPhase.accepted, .reconciliationRequired] {
            XCTAssertThrowsError(try request(mutations: [mutation(1, phase: phase)])) { error in
                XCTAssertEqual(error as? ReviewRecoveryQuarantineError, .protectedWork(1))
            }
        }
        XCTAssertThrowsError(try request(pending: [pending(1, complete: true)])) { error in
            XCTAssertEqual(error as? ReviewRecoveryQuarantineError, .protectedWork(1))
        }
    }

    func test_requestRejectsSuccessorThatChangesUnrelatedFeedback() throws {
        let original = try session(current: 2, pendingCommit: nil)
        XCTAssertThrowsError(try ReviewRecoveryQuarantineRequest(
            expectedSession: original, expectedPendingReviews: [pending(1)],
            expectedMutations: [], expectedActiveQueue: [],
            selections: [.init(assignmentID: 1, observedReplacement: nil)],
            reason: "Changed interval", quarantinedAt: now,
            successorSession: .empty()
        ))
    }

    func test_requestRejectsPendingMutationMismatchAndReplacementMismatch() throws {
        XCTAssertThrowsError(try request(pending: [pending(1)], mutations: [mutation(1)]))
        XCTAssertThrowsError(try ReviewRecoveryQuarantineRequest(
            expectedSession: nil, expectedPendingReviews: [pending(1)],
            expectedMutations: [], expectedActiveQueue: [],
            selections: [.init(assignmentID: 1, observedReplacement: .init(
                assignmentID: 2, subjectID: 11, subjectType: "kanji", availableAt: now, srsStage: 2
            ))], reason: "Changed interval", quarantinedAt: now, successorSession: nil
        ))
    }

    func test_durableComparisonRejectsEveryCollectionDrift() throws {
        let request = try request(mutations: [mutation(3, phase: .reconciliationRequired)])
        try request.validateDurableEvidence(
            session: nil, pendingReviews: [pending(1)], mutations: request.expectedMutations, activeQueue: []
        )
        XCTAssertThrowsError(try request.validateDurableEvidence(
            session: .empty(), pendingReviews: [pending(1)], mutations: request.expectedMutations, activeQueue: []
        ))
        XCTAssertThrowsError(try request.validateDurableEvidence(
            session: nil, pendingReviews: [], mutations: request.expectedMutations, activeQueue: []
        ))
        XCTAssertThrowsError(try request.validateDurableEvidence(
            session: nil, pendingReviews: [pending(1)], mutations: [], activeQueue: []
        ))
        XCTAssertThrowsError(try request.validateDurableEvidence(
            session: nil, pendingReviews: [pending(1)], mutations: request.expectedMutations,
            activeQueue: [.init(assignmentID: 3, subjectID: 13, subjectType: "kanji", questionType: "Reading")]
        ))
    }

    private func request(
        ids: [Int] = [1], pending: [PendingReviewSnapshot]? = nil,
        mutations: [ReviewMutationSnapshot] = []
    ) throws -> ReviewRecoveryQuarantineRequest {
        try ReviewRecoveryQuarantineRequest(
            expectedSession: nil, expectedPendingReviews: pending ?? [self.pending(1)],
            expectedMutations: mutations, expectedActiveQueue: [],
            selections: ids.map { .init(assignmentID: $0, observedReplacement: nil) },
            reason: "Changed interval", quarantinedAt: now, successorSession: nil
        )
    }

    private func pending(_ id: Int, complete: Bool = false) -> PendingReviewSnapshot {
        .init(assignmentID: id, subjectID: id + 10, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: complete,
              incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now,
              originalAvailableAt: now.addingTimeInterval(-100), originalSRSStage: 1)
    }

    private func mutation(_ id: Int, phase: ReviewMutationPhase = .prepared) -> ReviewMutationSnapshot {
        .init(payload: .init(assignmentID: id, subjectID: id + 10, subjectType: "kanji",
                             incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, createdAt: now),
              phase: phase, updatedAt: now)
    }

    private func session(
        current: Int, pendingCommit: Int?, changes: [String: Any] = [:]
    ) throws -> ReviewSessionSnapshot {
        let items = [1, 2].map { id in
            ReviewSessionQueueEntrySnapshot(
                assignmentID: id, subjectID: id + 10, subjectType: "kanji", questionType: "Reading",
                readyAtStep: 7, srsStage: 1, availableAt: now.addingTimeInterval(-100),
                unlockedAt: nil, startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        let progress = [1, 2].map { id in
            ReviewSessionProgressSnapshot(
                assignmentID: id, subjectID: id + 10, subjectType: "kanji", incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0, meaningCorrect: true, readingCorrect: false, hasReadings: true
            )
        }
        let snapshot = ReviewSessionSnapshot(
            state: "active", stateMessage: "saved feedback", phase: "feedback", queuePolicy: "normal",
            currentItem: items[current - 1], currentPromptSource: "active",
            unseenQueue: items, activeQueue: items, readyOrder: items.map(\.key), delayedOrder: items.map(\.key),
            sessionItems: progress, stepCount: 6, userAnswer: "typed feedback", lastAnswerCorrect: false,
            answerFeedbackHint: "reading hint", submissionError: "wait", retryAvailableAt: now.addingTimeInterval(30),
            pendingCommitAssignmentID: pendingCommit,
            attemptHistory: [.init(id: UUID(), assignmentID: 1, subjectID: 11, characters: "一",
                                   subjectMeaning: "one", questionType: "Reading", userAnswer: "old answer",
                                   wasCorrect: false, timestamp: now, startingSRSStage: 1, endingSRSStage: nil)],
            undo: .init(previousPrompt: items[0], previousSessionItem: progress[0], restoredQueueItem: items[0],
                        previousAttemptCount: 0, wasComplete: false, previousStepCount: 5,
                        previousPromptSource: "active", restoreServedActivePersistence: true,
                        activeMutations: [], removedUnseenItems: []),
            canUndo: true, isRetryingUndoPersistence: true,
            isWrapUpEnabled: true, wrapUpRemainingCount: 2, wrapUpAssignmentIDs: [1, 2],
            timerModeEnabled: true, pendingHalfCompletionCount: 2, pronunciationRandomOffset: 9,
            queueRandomState: 44, localResourceBundle: .init(subjects: []), savedAt: now
        )
        guard !changes.isEmpty else { return snapshot }
        let data = try JSONEncoder().encode(snapshot)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for (key, value) in changes { fields[key] = value }
        return try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: fields)
        )
    }
}
