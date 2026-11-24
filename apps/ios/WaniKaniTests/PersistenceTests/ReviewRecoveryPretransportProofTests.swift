import XCTest
import SwiftData
@testable import WaniKaniCore

/// Normal host only: these tests construct the real in-memory account store.
@MainActor
final class ReviewRecoveryPretransportProofTests: ReviewStorageTestCase {
    func test_offlineCompletionPersistsInOneSaveWithoutTransportOrHistory() throws {
        let store = PersistenceManager(inMemory: true)
        let pending = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        try store.upsertPendingReview(pending)
        try store.saveReviewSession(original)

        let completion = try store.finalizeOfflineReview(pending: pending, expected: original, successor: successor)

        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [completion])
        XCTAssertEqual(completion.payload.createdAt, pending.updatedAt)
        XCTAssertEqual(completion.attempts, original.attemptHistory)
        XCTAssertEqual(try store.fetchReviewSession(), successor)
        XCTAssertTrue(try store.fetchPendingReviewsChecked().isEmpty)
        XCTAssertTrue(try store.fetchReviewMutations().isEmpty)
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)
        XCTAssertThrowsError(try store.finalizeOfflineReview(pending: pending, expected: original, successor: successor))
    }

    func test_completeModernPretransportFeedbackArchivesWithoutCreatingJournal() throws {
        let store = PersistenceManager(inMemory: true)
        let pending = pending(complete: true)
        let original = session(complete: true)
        try store.upsertPendingReview(pending)
        try store.saveReviewSession(original)
        try original.validateLocalFeedbackRecovery(pending: pending, mutations: [])
        let request = try request(session: original, pending: pending)

        try store.quarantineStaleReviewWork(request)

        XCTAssertTrue(try store.fetchPendingReviewsChecked().isEmpty)
        XCTAssertTrue(try store.fetchReviewMutations().isEmpty)
        let successor = try XCTUnwrap(store.fetchReviewSession())
        XCTAssertEqual(successor.state, "rebuildAfterQuarantine")
        XCTAssertNil(successor.pendingCommitAssignmentID)
        XCTAssertFalse(successor.canUndo)
        XCTAssertEqual(successor.attemptHistory, original.attemptHistory)
        let archive = try XCTUnwrap(store.fetchReviewQuarantines().first)
        let archived = try XCTUnwrap(archive.originalSession)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: archived.snapshotData), original)
        XCTAssertEqual(archive.pendingReviews, [ReviewRecoveryPendingEvidence(pending)])
        XCTAssertTrue(archive.mutations.isEmpty)
    }

    func test_completeWithoutExactModernProofRejectsAndPreservesStorage() throws {
        let original = session(complete: true)
        let pending = pending(complete: true)
        let variants: [[String: Any]] = [
            ["undo": NSNull()], ["version": 1], ["state": "pendingSubmission"],
            ["phase": "answering"], ["canUndo": false], ["lastAnswerCorrect": false],
            ["pendingCommitAssignmentID": 2], ["attemptHistory": []],
            ["localResourceBundle": NSNull()]
        ]
        for changes in variants {
            let candidate = try changing(original, fields: changes)
            let store = PersistenceManager(inMemory: true)
            try store.upsertPendingReview(pending)
            if candidate.version == ReviewSessionSnapshot.currentVersion {
                try store.saveReviewSession(candidate)
            } else {
                store.context.insert(PersistentReviewSession(
                    version: candidate.version, snapshotData: try JSONEncoder().encode(candidate),
                    updatedAt: candidate.savedAt
                ))
                try store.save()
            }
            XCTAssertThrowsError(try candidate.validateLocalFeedbackRecovery(pending: pending, mutations: []))
            XCTAssertThrowsError(try store.quarantineStaleReviewWork(request(session: candidate, pending: pending)))
            XCTAssertEqual(try store.fetchPendingReviewsChecked(), [pending])
            XCTAssertEqual(try store.fetchReviewSession(), candidate)
            XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
            XCTAssertTrue(try store.fetchReviewMutations().isEmpty)
            XCTAssertFalse(store.context.hasChanges)
        }
    }

    func test_proofRejectsAmbiguousUndoHistoryIdentityAndAnyJournal() throws {
        let original = session(complete: true)
        let pending = pending(complete: true)
        let encoded = try JSONEncoder().encode(original)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let undo = try XCTUnwrap(fields["undo"] as? [String: Any])
        let attempts = try XCTUnwrap(fields["attemptHistory"] as? [[String: Any]])
        var variants: [[String: Any]] = []
        for change in [["wasComplete": false], ["previousAttemptCount": 7]] as [[String: Any]] {
            variants.append(["undo": undo.merging(change) { _, changed in changed }])
        }
        for change in [
            ["timestamp": 0], ["startingSRSStage": 1], ["endingSRSStage": 2],
            ["questionType": "Meaning"], ["subjectID": 99], ["wasCorrect": false]
        ] as [[String: Any]] {
            variants.append(["attemptHistory": [attempts[0].merging(change) { _, changed in changed }]])
        }
        let progress = try XCTUnwrap(undo["previousSessionItem"] as? [String: Any])
        for change in [["incorrectMeaningAnswers": 8], ["meaningCorrect": false]] as [[String: Any]] {
            let next = progress.merging(change) { _, changed in changed }
            variants.append(["undo": undo.merging(["previousSessionItem": next]) { _, changed in changed }])
        }
        for change in variants {
            let candidate = try changing(original, fields: change)
            XCTAssertThrowsError(try candidate.validateLocalFeedbackRecovery(pending: pending, mutations: []))
            XCTAssertThrowsError(try request(session: candidate, pending: pending))
        }
        let payload = ReviewMutationPayload(
            assignmentID: 1, subjectID: 11, subjectType: "kanji",
            incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, createdAt: now
        )
        for phase in [ReviewMutationPhase.prepared, .retryable, .accepted, .reconciliationRequired] {
            let mutation = ReviewMutationSnapshot(payload: payload, phase: phase, updatedAt: now)
            XCTAssertThrowsError(try original.validateLocalFeedbackRecovery(pending: pending, mutations: [mutation]))
        }
    }

    func test_archivingOtherWorkPreparesCompatibleCompleteCurrentBeforeResettingUndo() throws {
        let store = PersistenceManager(inMemory: true)
        let original = session(complete: true)
        let pending = pending(complete: true)
        try store.upsertPendingReview(pending)
        try store.upsertPendingReview(otherPending)
        try store.saveReviewSession(original)
        let request = try request(session: original, pending: pending, selected: [2], otherPending: [otherPending])
        let retained = try XCTUnwrap(request.retainedPretransportMutation)
        XCTAssertEqual(retained.payload.assignmentID, 1)
        XCTAssertEqual(retained.payload.createdAt, pending.updatedAt)
        XCTAssertEqual(retained.payload.incorrectMeaningAnswers, pending.incorrectMeaningAnswers)
        XCTAssertEqual(retained.payload.incorrectReadingAnswers, pending.incorrectReadingAnswers)
        XCTAssertEqual(retained.phase, .prepared)

        try store.quarantineStaleReviewWork(request)

        XCTAssertEqual(try store.fetchReviewMutations(), [retained])
        XCTAssertEqual(try store.fetchPendingReviewsChecked(), [pending])
        let next = try XCTUnwrap(store.fetchReviewSession())
        XCTAssertEqual(next.currentItem, original.currentItem)
        XCTAssertEqual(next.userAnswer, original.userAnswer)
        XCTAssertEqual(next.pendingCommitAssignmentID, 1)
        XCTAssertNil(next.undo)
        XCTAssertFalse(next.canUndo)
        try next.validatePendingRecoveryIdentity(assignmentID: 1, subjectID: 11, subjectType: "kanji")
        let archive = try XCTUnwrap(store.fetchReviewQuarantines().first)
        XCTAssertTrue(archive.mutations.isEmpty)
        let bytes = try XCTUnwrap(archive.originalSession?.snapshotData)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: bytes).undo, original.undo)
    }

    func test_retainedJournalSaveFailureRollsBackUndoArchiveAndBothPendingRows() throws {
        let failure = SaveSwitch()
        let store = PersistenceManager(
            inMemory: true, recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { context in
                if failure.shouldFail { throw SaveFailure.injected }
                try context.save()
            }
        )
        let original = session(complete: true)
        let pending = pending(complete: true)
        try store.upsertPendingReview(pending)
        try store.upsertPendingReview(otherPending)
        try store.saveReviewSession(original)
        let request = try request(session: original, pending: pending, selected: [2], otherPending: [otherPending])
        failure.shouldFail = true

        XCTAssertThrowsError(try store.quarantineStaleReviewWork(request))

        XCTAssertTrue(try store.fetchReviewMutations().isEmpty)
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
        XCTAssertEqual(try store.fetchReviewSession(), original)
        XCTAssertEqual(Set(try store.fetchPendingReviewsChecked()), Set([pending, otherPending]))
        XCTAssertFalse(store.context.hasChanges)
    }

    func test_unprovenRetainedCompletionRejectsArchiveOfOtherStaleWork() throws {
        let original = try changing(session(complete: true), fields: ["undo": NSNull()])
        XCTAssertThrowsError(try request(
            session: original, pending: pending(complete: true), selected: [2], otherPending: [otherPending]
        ))
    }

    func test_mockMirrorsRetainedPreparedJournalWithoutSubmitting() async throws {
        let repository = MockReviewSessionRepository()
        let original = session(complete: true)
        let pending = pending(complete: true)
        repository.reviewSessionSnapshot = original
        repository.pendingReviews = [1: pending, 2: otherPending]
        let request = try request(session: original, pending: pending, selected: [2], otherPending: [otherPending])

        try await repository.quarantineStaleReviewWork(request)

        XCTAssertEqual(repository.reviewMutations[1], request.retainedPretransportMutation)
        XCTAssertEqual(repository.pendingReviews, [1: pending])
        XCTAssertNil(repository.reviewSessionSnapshot?.undo)
        XCTAssertFalse(try XCTUnwrap(repository.reviewSessionSnapshot).canUndo)
        XCTAssertTrue(repository.reviewQuarantines[0].mutations.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_knownLegacyPartialArchivePreservesOriginalVersionHistoryAndRebuildMarker() throws {
        let store = PersistenceManager(inMemory: true)
        let original = session(complete: false, version: ReviewSessionSnapshot.legacyVersion)
        let pending = pending(complete: false)
        try store.upsertPendingReview(pending)
        let bytes = try JSONEncoder().encode(original)
        store.context.insert(PersistentReviewSession(version: original.version, snapshotData: bytes, updatedAt: now))
        try store.save()

        try store.quarantineStaleReviewWork(request(session: original, pending: pending))

        let next = try XCTUnwrap(store.fetchReviewSession())
        XCTAssertEqual(next.version, ReviewSessionSnapshot.legacyVersion)
        XCTAssertEqual(next.state, "rebuildAfterQuarantine")
        XCTAssertEqual(next.attemptHistory, original.attemptHistory)
        XCTAssertNil(next.currentItem)
        XCTAssertTrue(try store.fetchPendingReviewsChecked().isEmpty)
        XCTAssertEqual(try store.fetchReviewQuarantines().first?.originalSession?.snapshotData, bytes)
        // The quarantine path must not weaken the ordinary write contract.
        XCTAssertThrowsError(try store.saveReviewSession(original))
    }

    func test_unknownSessionVersionCannotArchiveEvenPartialWork() throws {
        let store = PersistenceManager(inMemory: true)
        let original = session(complete: false, version: 999)
        let pending = pending(complete: false)
        let bytes = try JSONEncoder().encode(original)
        try store.upsertPendingReview(pending)
        store.context.insert(PersistentReviewSession(version: 999, snapshotData: bytes, updatedAt: now))
        try store.save()
        XCTAssertThrowsError(try request(session: original, pending: pending))
        XCTAssertEqual(try store.fetchPendingReviewsChecked(), [pending])
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
        XCTAssertEqual(try store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first?.snapshotData, bytes)
    }
}

private extension ReviewRecoveryPretransportProofTests {
    var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }

    func pending(complete: Bool) -> PendingReviewSnapshot {
        .init(assignmentID: 1, subjectID: 11, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: complete,
              incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now,
              originalAvailableAt: now.addingTimeInterval(-100), originalSRSStage: 1)
    }

    func session(complete: Bool, version: Int = ReviewSessionSnapshot.currentVersion) -> ReviewSessionSnapshot {
        let prompt = ReviewSessionQueueEntrySnapshot(
            assignmentID: 1, subjectID: 11, subjectType: "kanji", questionType: complete ? "Reading" : "Meaning",
            readyAtStep: 4, srsStage: 1, availableAt: now.addingTimeInterval(-100),
            unlockedAt: nil, startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
        )
        let progress = ReviewSessionProgressSnapshot(
            assignmentID: 1, subjectID: 11, subjectType: "kanji", incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0, meaningCorrect: complete, readingCorrect: false,
            hasReadings: true, pendingUpdatedAt: now.addingTimeInterval(-1)
        )
        let subject = SubjectSnapshot(
            id: 11, object: "kanji", characters: "一", slug: "一", level: 1,
            meanings: [.init(meaning: "One", primary: true, acceptedAnswer: true)],
            readings: [.init(reading: "いち", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        return ReviewSessionSnapshot(
            version: version, state: "ready", phase: "feedback", queuePolicy: "normal",
            currentItem: prompt, currentPromptSource: "active", unseenQueue: [], activeQueue: [],
            readyOrder: [], sessionItems: complete ? [] : [.init(
                assignmentID: 1, subjectID: 11, subjectType: "kanji", incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0, meaningCorrect: true, readingCorrect: false,
                hasReadings: true, pendingUpdatedAt: now
            )], stepCount: 4,
            userAnswer: complete ? "いち" : "One", lastAnswerCorrect: true, answerFeedbackHint: nil,
            submissionError: nil, retryAvailableAt: nil, pendingCommitAssignmentID: complete ? 1 : nil,
            attemptHistory: [.init(id: UUID(), assignmentID: 1, subjectID: 11, characters: "一",
                                   subjectMeaning: "One", questionType: prompt.questionType,
                                   userAnswer: complete ? "いち" : "One",
                                   wasCorrect: true, timestamp: now, startingSRSStage: nil, endingSRSStage: nil)],
            undo: .init(previousPrompt: prompt, previousSessionItem: progress, restoredQueueItem: prompt,
                        previousAttemptCount: 0, wasComplete: complete, previousStepCount: 4,
                        previousPromptSource: "active", restoreServedActivePersistence: true,
                        activeMutations: [], removedUnseenItems: []),
            canUndo: true, isRetryingUndoPersistence: false, isWrapUpEnabled: false, wrapUpRemainingCount: 0,
            timerModeEnabled: false, pendingHalfCompletionCount: complete ? 0 : 1,
            pronunciationRandomOffset: 0,
            localResourceBundle: version == ReviewSessionSnapshot.currentVersion ? .init(subjects: [subject]) : nil,
            savedAt: now
        )
    }

    func request(
        session: ReviewSessionSnapshot, pending: PendingReviewSnapshot,
        selected: [Int] = [1], otherPending: [PendingReviewSnapshot] = []
    ) throws -> ReviewRecoveryQuarantineRequest {
        try .init(
            expectedSession: session, expectedPendingReviews: [pending] + otherPending,
            expectedMutations: [], expectedActiveQueue: [],
            selections: selected.map { .init(assignmentID: $0, observedReplacement: nil) },
            reason: "Changed interval", quarantinedAt: now,
            successorSession: ReviewRecoveryQuarantineRequest.successor(
                from: session, removing: Set(selected), pendingReviews: [pending] + otherPending, savedAt: now
            )
        )
    }

    var otherPending: PendingReviewSnapshot {
        .init(assignmentID: 2, subjectID: 12, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: false,
              incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now,
              originalAvailableAt: now.addingTimeInterval(-100), originalSRSStage: 1)
    }

    enum SaveFailure: Error { case injected }
    final class SaveSwitch { var shouldFail = false }

    func changing(_ session: ReviewSessionSnapshot, fields: [String: Any]) throws -> ReviewSessionSnapshot {
        let encoded = try JSONEncoder().encode(session)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let changed = original.merging(fields) { _, value in value }
        return try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: changed)
        )
    }
}
