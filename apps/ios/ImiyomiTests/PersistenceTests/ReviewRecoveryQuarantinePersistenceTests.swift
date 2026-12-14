import XCTest
import SwiftData
@testable import WaniKaniCore

/// Run in the normal test host, without -UITesting: production construction guards apply.
@MainActor
final class ReviewRecoveryQuarantinePersistenceTests: ReviewStorageTestCase {
    func test_deferralCutoffSurvivesAnUnreadableUnrelatedArchive() throws {
        let store = PersistenceManager(inMemory: true)
        try seed(store)
        let active = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first)
        let raw = try JSONSerialization.jsonObject(with: active.snapshotData)
        var snapshot = try XCTUnwrap(raw as? [String: Any])
        snapshot["pendingCommitAssignmentID"] = 3
        active.snapshotData = try JSONSerialization.data(withJSONObject: snapshot)
        try store.save()
        let session = try XCTUnwrap(store.fetchReviewSession())
        let pending = try store.fetchPendingReviewsChecked()
        let request = try ReviewRecoveryQuarantineRequest(
            expectedSession: session, expectedPendingReviews: pending,
            expectedMutations: store.fetchReviewMutations(), expectedActiveQueue: store.fetchActiveQueueItemsChecked(),
            selections: [.init(assignmentID: 3, observedReplacement: nil)],
            reason: "Unconfirmed submission", quarantinedAt: now,
            successorSession: ReviewRecoveryQuarantineRequest.successor(
                from: session, removing: [3], pendingReviews: pending, savedAt: now
            ), deferredSubmission: .unconfirmed
        )
        try store.quarantineStaleReviewWork(request)
        XCTAssertNil(try store.fetchReviewMutation(assignmentID: 3))
        XCTAssertEqual(try store.fetchReviewQuarantines().first?.mutations.first {
            $0.assignmentID == 3
        }?.phase, ReviewMutationPhase.reconciliationRequired.rawValue)

        store.context.insert(PersistentReviewSession(
            id: "quarantine.unreadable", version: 99, snapshotData: Data(), updatedAt: .distantPast
        ))
        try store.save()
        XCTAssertEqual(try store.fetchDeferredReviewCutoffs(), [3: now.addingTimeInterval(-100)])
        XCTAssertThrowsError(try store.fetchReviewQuarantines())
    }

    func test_clearReviewSession_preservesNonactiveOriginalBytes() throws {
        let store = PersistenceManager(inMemory: true)
        let bytes = Data("original archive bytes".utf8)
        store.context.insert(PersistentReviewSession(
            id: "quarantine.00000000-0000-0000-0000-000000000001",
            version: 1, snapshotData: bytes, updatedAt: .distantPast
        ))
        try store.save()
        try store.saveReviewSession(.empty())

        try store.clearReviewSession()

        let rows = try store.context.fetch(FetchDescriptor<PersistentReviewSession>())
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.snapshotData, bytes)
        XCTAssertNil(try store.fetchReviewSession())
    }

    func test_quarantineArchivesExactEvidenceAndRemovesOnlySelectedPreparedAndRetryableWork() throws {
        let store = PersistenceManager(inMemory: true)
        try seed(store)
        let request = try request(store, selected: [1, 5])
        let original = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first)
        let originalBytes = original.snapshotData
        let originalDate = original.updatedAt
        let originalVersion = original.version
        let mutationRows = try store.context.fetch(FetchDescriptor<PersistentReviewMutation>())
        let rawPayloads = Dictionary(uniqueKeysWithValues: mutationRows.map { ($0.assignmentID, $0.payloadData) })
        let rawResults = Dictionary(uniqueKeysWithValues: mutationRows.map { ($0.assignmentID, $0.acceptedResultData) })
        let companions = try store.context.fetch(FetchDescriptor<PersistentCompanionQueueItem>())
        let dates = Dictionary(uniqueKeysWithValues: companions.map { ($0.id, $0.addedAt) })

        try store.quarantineStaleReviewWork(request)

        XCTAssertEqual(Set(try store.fetchPendingReviewsChecked().map(\.assignmentID)), [2, 3, 4])
        XCTAssertEqual(Set(try store.fetchReviewMutations().map { $0.payload.assignmentID }), [3, 4])
        XCTAssertEqual(Set(try store.fetchActiveQueueItemsChecked().map(\.assignmentID)), [2, 3, 4])
        XCTAssertEqual(try store.fetchReviewSession(), request.successorSession)
        let archive = try XCTUnwrap(store.fetchReviewQuarantines().first)
        XCTAssertEqual(archive.originalSession?.snapshotData, originalBytes)
        XCTAssertEqual(archive.originalSession?.version, originalVersion)
        XCTAssertEqual(archive.originalSession?.updatedAt, originalDate)
        XCTAssertEqual(Set(archive.pendingReviews.map(\.assignmentID)), [1, 2, 3, 4, 5])
        XCTAssertEqual(Set(archive.mutations.map(\.assignmentID)), [1, 3, 4, 5])
        XCTAssertEqual(archive.selections.map(\.assignmentID), [1, 5])
        for evidence in archive.mutations {
            XCTAssertEqual(evidence.payloadData, rawPayloads[evidence.assignmentID])
            XCTAssertEqual(evidence.acceptedResultData, rawResults[evidence.assignmentID] ?? nil)
        }
        for evidence in archive.companionQueue {
            XCTAssertEqual(evidence.addedAt, dates[evidence.id])
        }
        for id in [2, 3, 4] {
            XCTAssertEqual(
                try store.fetchPendingReviewsChecked().first { $0.assignmentID == id },
                request.expectedPendingReviews.first { $0.assignmentID == id }
            )
        }
        for id in [3, 4] {
            XCTAssertEqual(try store.fetchReviewMutation(assignmentID: id), request.expectedMutations.first {
                $0.payload.assignmentID == id
            })
        }
        XCTAssertFalse(store.context.hasChanges)
    }

    func test_saveFailureRollsBackArchiveCleanupAndSuccessorInOneSave() throws {
        let failure = SaveControl()
        let store = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { context in
                failure.calls += 1
                if failure.shouldFail { throw SaveFailure.injected }
                try context.save()
            }
        )
        try seed(store)
        let request = try request(store)
        let beforeCalls = failure.calls
        failure.shouldFail = true

        XCTAssertThrowsError(try store.quarantineStaleReviewWork(request))

        XCTAssertEqual(failure.calls, beforeCalls + 1)
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
        try assertOriginal(store, request)
        XCTAssertFalse(store.context.hasChanges)
        failure.shouldFail = false
        try store.quarantineStaleReviewWork(request)
        XCTAssertEqual(failure.calls, beforeCalls + 2)
        XCTAssertEqual(try store.fetchReviewQuarantines().count, 1)
    }

    func test_durableDriftAndDirtyContextRejectWithoutArchiveOrCleanup() throws {
        let store = PersistenceManager(inMemory: true)
        try seed(store)
        let request = try request(store)
        try store.upsertPendingReview(pending(9))
        let driftedPending = try store.fetchPendingReviewsChecked()
        XCTAssertThrowsError(try store.quarantineStaleReviewWork(request)) { error in
            XCTAssertEqual(error as? ReviewRecoveryQuarantineError, .evidenceChanged)
        }
        XCTAssertEqual(Set(try store.fetchPendingReviewsChecked()), Set(driftedPending))
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
        try store.deletePendingReview(assignmentID: 9)
        store.context.insert(PersistentCompanionQueueItem(
            assignmentID: 9, subjectID: 19, subjectType: "kanji", questionType: "Meaning"
        ))
        XCTAssertThrowsError(try store.quarantineStaleReviewWork(request)) { error in
            XCTAssertEqual(error as? ReviewAnswerPersistenceError, .dirtyPersistenceContext)
        }
        XCTAssertTrue(store.context.hasChanges)
        store.context.rollback()
        try assertOriginal(store, request)
    }

    func test_selectedJournalBecomingUncertainRejectsStaleRequestAndKeepsCompletePartner() throws {
        let store = PersistenceManager(inMemory: true)
        try seed(store)
        let request = try request(store)
        let original = try XCTUnwrap(store.fetchReviewMutation(assignmentID: 1))
        let uncertain = original.transitioning(to: .reconciliationRequired, updatedAt: now.addingTimeInterval(1))
        try store.saveReviewMutation(uncertain)

        XCTAssertThrowsError(try store.quarantineStaleReviewWork(request)) { error in
            XCTAssertEqual(error as? ReviewRecoveryQuarantineError, .evidenceChanged)
        }

        XCTAssertEqual(try store.fetchReviewMutation(assignmentID: 1), uncertain)
        XCTAssertEqual(store.fetchPendingReview(assignmentID: 1)?.isComplete, true)
        XCTAssertEqual(try store.fetchReviewSession(), request.expectedSession)
        XCTAssertEqual(try store.fetchActiveQueueItemsChecked().count, 5)
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
        XCTAssertFalse(store.context.hasChanges)
    }

    func test_archiveSurvivesClearAndActiveRecreation_andReadsFromFreshContext() throws {
        let store = PersistenceManager(inMemory: true)
        try seed(store)
        let request = try request(store)
        try store.quarantineStaleReviewWork(request)
        let archive = try XCTUnwrap(store.fetchReviewQuarantines().first)

        try store.clearReviewSession()
        XCTAssertNil(try store.fetchReviewSession())
        try store.saveReviewSession(.empty())
        XCTAssertEqual(try store.fetchReviewQuarantines(), [archive])
        let freshContext = ModelContext(store.container)
        let rows = try freshContext.fetch(FetchDescriptor<PersistentReviewSession>())
        let rawArchive = try XCTUnwrap(rows.first { $0.id.hasPrefix("quarantine.") })
        XCTAssertEqual(try JSONDecoder().decode(ReviewRecoveryQuarantine.self, from: rawArchive.snapshotData), archive)
        XCTAssertEqual(rows.filter { $0.id == "active" }.count, 1)
    }

    func test_noActiveSessionCanArchivePendingWithoutCreatingActionableSession() throws {
        let store = PersistenceManager(inMemory: true)
        try store.upsertPendingReview(pending(1))
        let request = try request(store)
        try store.quarantineStaleReviewWork(request)
        XCTAssertNil(try store.fetchReviewSession())
        XCTAssertTrue(try store.fetchPendingReviewsChecked().isEmpty)
        XCTAssertEqual(try store.fetchReviewQuarantines().first?.pendingReviews.count, 1)
    }

    func test_archiveDecoderDoesNotDecodeOriginalSessionOrMutationBytes() throws {
        let store = PersistenceManager(inMemory: true)
        try store.upsertPendingReview(pending(1))
        let archive = ReviewRecoveryQuarantine(
            request: try request(store),
            originalSession: .init(
                version: 999, snapshotData: Data("unrecognized original".utf8), updatedAt: .distantPast
            ),
            pendingReviews: [],
            mutations: [.init(assignmentID: 1, version: 999, payloadData: Data([0xff]), phase: "futurePhase",
                              acceptedResultData: Data([0xfe]), statusMessage: nil,
                              retryAvailableAt: nil, updatedAt: .distantPast)],
            companionQueue: []
        )
        store.context.insert(PersistentReviewSession(
            id: "quarantine.\(archive.id.uuidString)", version: archive.version,
            snapshotData: try JSONEncoder().encode(archive), updatedAt: archive.quarantinedAt
        ))
        try store.save()
        XCTAssertEqual(try store.fetchReviewQuarantines(), [archive])
        XCTAssertNil(try store.fetchReviewSession())
    }

    func test_repositoryCancellationRejectsBeforeAtomicStoreEntry() async throws {
        let store = PersistenceManager(inMemory: true)
        try store.upsertPendingReview(pending(1))
        let request = try request(store)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: MockReviewRepository(),
            persistenceManager: store
        )
        let task = Task { @MainActor in
            try await repository.quarantineStaleReviewWork(request)
        }
        task.cancel()
        do {
            try await task.value
            XCTFail("Expected cancellation before any archive write")
        } catch is CancellationError {}
        try assertOriginal(store, request)
        XCTAssertTrue(try store.fetchReviewQuarantines().isEmpty)
    }

}

private extension ReviewRecoveryQuarantinePersistenceTests {
    var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }

    func seed(_ store: PersistenceManager) throws {
        // Intentionally retain noncanonical JSON whitespace to catch decode/re-encode archiving.
        let original = ReviewSessionSnapshot.empty()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        store.context.insert(PersistentReviewSession(
            version: original.version, snapshotData: try encoder.encode(original),
            updatedAt: now.addingTimeInterval(-60)
        ))
        try store.save()
        for id in 1...5 {
            try store.upsertPendingReview(pending(id, complete: id != 2))
            let item = PersistentCompanionQueueItem(
                assignmentID: id, subjectID: id + 10, subjectType: "kanji", questionType: "Reading"
            )
            item.addedAt = now.addingTimeInterval(TimeInterval(-id))
            store.context.insert(item)
            try store.save()
        }
        let phases: [(Int, ReviewMutationPhase)] = [
            (1, .prepared), (3, .reconciliationRequired), (4, .accepted), (5, .retryable)
        ]
        for (id, phase) in phases {
            let payload = ReviewMutationPayload(
                assignmentID: id, subjectID: id + 10, subjectType: "kanji", incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0, createdAt: now
            )
            let review = Review(id: 400, object: "review", url: "https://example.invalid/reviews/400",
                                dataUpdatedAt: now,
                                data: .init(createdAt: now, assignmentID: id, subjectID: id + 10,
                                            spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                                            incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0))
            let result = phase == .accepted ? ReviewMutationAcceptedResult(review: review, updatedAssignment: nil) : nil
            let row = PersistentReviewMutation(
                assignmentID: id, version: 1, payloadData: try encoder.encode(payload), phase: phase.rawValue,
                acceptedResultData: try result.map { try encoder.encode($0) }, statusMessage: "original status",
                retryAvailableAt: now.addingTimeInterval(30), updatedAt: now
            )
            store.context.insert(row)
            try store.save()
        }
    }

    func pending(_ id: Int, complete: Bool = false) -> PendingReviewSnapshot {
        .init(assignmentID: id, subjectID: id + 10, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: complete,
              incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now,
              originalAvailableAt: now.addingTimeInterval(-100), originalSRSStage: 1)
    }

    func request(_ store: PersistenceManager, selected: [Int] = [1]) throws -> ReviewRecoveryQuarantineRequest {
        let original = try store.fetchReviewSession()
        let pending = try store.fetchPendingReviewsChecked()
        return try ReviewRecoveryQuarantineRequest(
            expectedSession: original, expectedPendingReviews: pending,
            expectedMutations: store.fetchReviewMutations(), expectedActiveQueue: store.fetchActiveQueueItemsChecked(),
            selections: selected.map { .init(assignmentID: $0, observedReplacement: .init(
                assignmentID: $0, subjectID: $0 + 10, subjectType: "kanji", availableAt: now, srsStage: 2
            )) }, reason: "Changed interval", quarantinedAt: now,
            successorSession: original.map {
                ReviewRecoveryQuarantineRequest.successor(
                    from: $0, removing: Set(selected), pendingReviews: pending, savedAt: now
                )
            }
        )
    }

    func assertOriginal(_ store: PersistenceManager, _ request: ReviewRecoveryQuarantineRequest) throws {
        try request.validateDurableEvidence(
            session: store.fetchReviewSession(), pendingReviews: store.fetchPendingReviewsChecked(),
            mutations: store.fetchReviewMutations(), activeQueue: store.fetchActiveQueueItemsChecked()
        )
    }

    enum SaveFailure: Error { case injected }
    final class SaveControl {
        var shouldFail = false
        var calls = 0
    }

}
