import XCTest
import SwiftData
@testable import WaniKaniCore

/// Normal host only: these tests construct the real in-memory account store.
@MainActor
final class ReviewRecoveryPretransportProofTests: ReviewStorageTestCase {
    func test_deniedReviewArchivesOriginalAnswersWithoutAnotherRequest() async throws {
        let store = PersistenceManager(inMemory: true)
        let answer = pending(complete: true)
        let original = session(complete: true)
        try store.upsertPendingReview(answer)
        try store.saveReviewSession(original)
        let client = MockNetworkClient()
        client.responses = [NetworkError.unknown(NSError(domain: "NetworkClient", code: 403))]
        func repository() -> ReviewSessionRepository {
            ReviewSessionRepository(
                assignmentRepository: MockAssignmentRepository(),
                reviewRepository: ReviewRepository(api: WaniKaniAPI(networkClient: client, apiToken: "synthetic")),
                persistenceManager: store
            )
        }
        let first = repository()
        let prepared = try await first.prepareReviewMutation(.init(
            assignmentID: answer.assignmentID, subjectID: answer.subjectID, subjectType: answer.subjectType,
            incorrectMeaningAnswers: answer.incorrectMeaningAnswers,
            incorrectReadingAnswers: answer.incorrectReadingAnswers, createdAt: answer.updatedAt
        ))
        guard case .retryable(let denied) = try await first.submitReviewMutation(prepared) else {
            return XCTFail("Expected an authoritative rejection")
        }
        XCTAssertEqual(denied.submissionDeferral, .denied)
        XCTAssertTrue(denied.statusMessage?.contains("Manage API Tokens") == true)
        // The process can stop after the journal changes but before the visible session is saved.
        let resumed = repository()
        let request = try ReviewRecoveryQuarantineRequest(
            expectedSession: original, expectedPendingReviews: [answer],
            expectedMutations: try await resumed.fetchReviewMutations(), expectedActiveQueue: [],
            selections: [.init(assignmentID: answer.assignmentID, observedReplacement: nil)],
            reason: "Permission denied", quarantinedAt: now,
            successorSession: ReviewRecoveryQuarantineRequest.successor(
                from: original, removing: [answer.assignmentID], pendingReviews: [answer], savedAt: now
            ), deferredSubmission: .denied
        )
        try await resumed.quarantineStaleReviewWork(request)

        try await resumed.clearReviewSession()
        let archives = try await repository().fetchReviewQuarantines()
        let archive = try XCTUnwrap(archives.first)
        let data = try XCTUnwrap(archive.originalSession?.snapshotData)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: data), original)
        XCTAssertEqual(archive.pendingReviews, [ReviewRecoveryPendingEvidence(answer)])
        XCTAssertEqual(archive.mutations.first?.statusMessage, denied.statusMessage)
        XCTAssertEqual(archive.deferredThrough, answer.originalAvailableAt)
        XCTAssertTrue(try store.fetchReviewMutations().isEmpty)
        XCTAssertTrue(try store.fetchPendingReviewsChecked().isEmpty)
        XCTAssertTrue(try store.fetchOfflineReviewCompletions().isEmpty)
        XCTAssertEqual(client.capturedEndpoints.map(\.path), ["/reviews"])
        XCTAssertEqual(client.capturedEndpoints.map(\.method), [.post])
    }

    func test_onlineOnlyKeepsPreviouslySavedWorkAcrossReviewReloadAndReconnect() async throws {
        let store = PersistenceManager(inMemory: true)
        let waiting = try saveOfflineCompletion(in: store, assignmentID: 1)
        let previous = try saveOfflineCompletion(in: store, assignmentID: 2)
        let held = previous.transitioning(to: .unconfirmed)
        try store.updateOfflineReview(previous, to: held)

        // Use the original offline record shape from before the sync feature.
        let legacyRecord = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first {
            $0.id == "offline-review.\(waiting.id.uuidString)"
        })
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: legacyRecord.snapshotData) as? [String: Any])
        legacyJSON.removeValue(forKey: "replayOwnerID")
        legacyJSON.removeValue(forKey: "savedSyncStatus")
        legacyJSON.removeValue(forKey: "assignmentRevision")
        let originalBytes = try JSONSerialization.data(withJSONObject: legacyJSON)
        legacyRecord.snapshotData = originalBytes
        try store.save()

        let remote = MockReviewRepository()
        remote.currentUserError = NetworkError.noConnection
        remote.currentAssignment = offlineAssignment(for: held)
        let repository = ReviewSessionRepository(assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote, persistenceManager: store)
        let before = try await repository.fetchOfflineReviewCompletions()

        try await repository.clearReviewSession()
        _ = try await repository.startReviewSession()
        let retryDeadline = try await repository.syncOfflineReviewBacklog()
        let canReviewAgain = try await repository.allowFreshReview(afterUnconfirmedOfflineReview: held.id)
        let after = try await repository.fetchOfflineReviewCompletions()

        XCTAssertNil(retryDeadline)
        XCTAssertFalse(canReviewAgain)
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertEqual(Set(before.map(\.syncStatus)), [.waiting, .unconfirmed])
        XCTAssertEqual(Set(after.map(\.id)), [waiting.id, held.id])
        XCTAssertEqual(after.sorted { $0.id.uuidString < $1.id.uuidString },
                       before.sorted { $0.id.uuidString < $1.id.uuidString })
        XCTAssertEqual(legacyRecord.snapshotData, originalBytes)
    }

    func test_onlineOnlyRejectsOfflineCompletionWithoutChangingTheDraft() async throws {
        let store = PersistenceManager(inMemory: true)
        let pending = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        try store.upsertPendingReview(pending)
        try store.saveReviewSession(original)
        let remote = MockReviewRepository()
        let repository = ReviewSessionRepository(assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote, persistenceManager: store)

        do {
            _ = try await repository.finalizeOfflineReview(pending: pending, expected: original, successor: successor)
            XCTFail("Online-only review should not create an offline completion")
        } catch OfflineReferenceError.unavailable {}

        XCTAssertEqual(try store.fetchReviewSession(), original)
        XCTAssertEqual(try store.fetchPendingReviewsChecked(), [pending])
        XCTAssertTrue(try store.fetchOfflineReviewCompletions().isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_offlineBacklogUploadsOriginalAnswerOnlyOnceWhenIntervalMatches() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion)
        remote.mockSubmission = offlineReceipt(for: completion)
        let repository = backlogRepository(store, remote)

        _ = try await repository.syncOfflineReviewBacklog()
        _ = try await repository.syncOfflineReviewBacklog()
        let older = offlineAssignment(for: completion)
        try store.saveAssignmentsOrThrow([Assignment(id: older.id, object: older.object, url: older.url,
                                                     dataUpdatedAt: nil, data: older.data)])
        try store.saveAssignmentsOrThrow([offlineAssignment(for: completion)])

        XCTAssertEqual(remote.checkedAssignmentIDs, [completion.interval.assignmentID])
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(remote.lastSubmittedCreatedAt, completion.payload.createdAt)
        XCTAssertEqual(try store.fetchRetainedReviewActivityChecked().count, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().first?.syncStatus, .synced)
        XCTAssertEqual(store.fetchAssignment(id: completion.interval.assignmentID)?.availableAt,
                       now.addingTimeInterval(86_400))
    }

    func offlineReceipt(for completion: OfflineReviewCompletion) -> ReviewSubmission {
        let review = Review(
            id: 0, object: "review", url: "", dataUpdatedAt: now,
            data: ReviewData(createdAt: completion.payload.createdAt, assignmentID: completion.payload.assignmentID,
                subjectID: completion.payload.subjectID, spacedRepetitionSystemID: 1,
                startingSRSStage: completion.interval.srsStage, endingSRSStage: 2,
                incorrectMeaningAnswers: completion.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: completion.payload.incorrectReadingAnswers)
        )
        return ReviewSubmission(review: review, updatedAssignment: offlineAssignment(
            for: completion, due: now.addingTimeInterval(86_400), revision: now, stage: 2
        ))
    }

    func test_offlineBacklogKeepsAnswerWhenAnotherDeviceReviewedTheInterval() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion, due: now.addingTimeInterval(-1))

        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        let saved = try XCTUnwrap(store.fetchOfflineReviewCompletions().first)
        XCTAssertEqual(saved.syncStatus, .scheduleChanged)
        XCTAssertEqual(saved.payload, completion.payload)
        XCTAssertEqual(saved.attempts, completion.attempts)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)
    }

    func test_offlineBacklogDoesNotPostAfterARefreshAlreadyStoredANewerInterval() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion)
        let newer = offlineAssignment(for: completion, due: now, revision: now, stage: 2)
        remote.onAssignmentLookup = { _ in try store.saveAssignmentsOrThrow([newer]) }

        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().first?.syncStatus, .scheduleChanged)
        XCTAssertEqual(store.fetchAssignment(id: newer.id)?.availableAt, now)
    }

    func test_offlineBacklogCommitsInFlightReceiptAndPausesTheRestUntilReachable() async throws {
        let store = PersistenceManager(inMemory: true)
        let records = try [saveOfflineCompletion(in: store, assignmentID: 1), saveOfflineCompletion(in: store, assignmentID: 2)]
        let remote = MockReviewRepository()
        remote.currentAssignments = Dictionary(uniqueKeysWithValues: records.map { ($0.interval.assignmentID, offlineAssignment(for: $0)) })
        let receipts = Dictionary(uniqueKeysWithValues: records.map { ($0.interval.assignmentID, offlineReceipt(for: $0)) })
        var reachable = true
        remote.submit = { id in
            reachable = false
            return try XCTUnwrap(receipts[id])
        }
        let repository = backlogRepository(store, remote)

        _ = try await repository.syncOfflineReviewBacklog(while: { reachable })

        XCTAssertEqual(remote.checkedAssignmentIDs.count, 1)
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().filter { $0.syncStatus == .synced }.count, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().filter { $0.syncStatus == .waiting }.count, 1)

        reachable = true
        _ = try await repository.syncOfflineReviewBacklog(while: { reachable })

        XCTAssertEqual(remote.submitReviewCallCount, 2)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().filter { $0.syncStatus == .synced }.count, 2)
        let activity = try store.context.fetch(FetchDescriptor<PersistentReview>(sortBy: [SortDescriptor(\.id)]))
        XCTAssertEqual(activity.map(\.id), [-2, -1])
    }

    func test_missingAssignmentReservesTheStaleIntervalStillInCache() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.onAssignmentLookup = { _ in throw NetworkError.unknown(NSError(domain: "NetworkClient", code: 404)) }

        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        let stored = try XCTUnwrap(store.fetchOfflineReviewCompletion(id: completion.id))
        XCTAssertEqual(stored.syncStatus, .scheduleChanged)
        XCTAssertTrue(stored.syncStatus.reservesOriginalInterval)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_confirmedOfflineReceiptIsRetriedLocallyAndKeepsExistingHistory() async throws {
        let failure = SaveSwitch()
        let store = PersistenceManager(inMemory: true, recentMistakeReviewFetcher: { _ in [] }, saveChanges: {
            if failure.shouldFail {
                failure.shouldFail = false
                throw SaveFailure.injected
            }
            try $0.save()
        })
        let completion = try saveOfflineCompletion(in: store)
        let receipt = offlineReceipt(for: completion)
        try store.saveSubmittedReview(receipt.review)
        let name = "Imiyomi.tests.receipt.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = SessionManager(
            persistenceManager: store, preferencesManager: PreferencesManager(userDefaults: defaults)
        )
        // Completing the session retires the active row, but leaves its receipt.
        try store.clearReviewSession()
        XCTAssertTrue(try session.blocksLogin(replacingCredential: true))
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion, burnedAt: now.addingTimeInterval(-8_000))
        remote.submit = { _ in
            failure.shouldFail = true
            return receipt
        }

        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletion(id: completion.id)?.syncStatus, .synced)
        XCTAssertFalse(try session.blocksLogin(replacingCredential: true))
        XCTAssertEqual(try store.context.fetch(FetchDescriptor<PersistentReview>()).map(\.id), [-1])
    }

    func test_offlineBacklogContinuesAfterAConflictOnAnotherAssignment() async throws {
        let store = PersistenceManager(inMemory: true)
        let conflict = try saveOfflineCompletion(in: store, assignmentID: 1)
        let eligible = try saveOfflineCompletion(in: store, assignmentID: 2)
        let remote = MockReviewRepository()
        remote.currentAssignments = [
            1: offlineAssignment(for: conflict, due: now.addingTimeInterval(-1)),
            2: offlineAssignment(for: eligible)
        ]
        remote.mockSubmission = offlineReceipt(for: eligible)

        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        let results = try store.fetchOfflineReviewCompletions()
        XCTAssertEqual(results.first(where: { $0.id == conflict.id })?.syncStatus, .scheduleChanged)
        XCTAssertEqual(results.first(where: { $0.id == eligible.id })?.syncStatus, .synced)
        XCTAssertEqual(Set(remote.checkedAssignmentIDs), [1, 2])
        XCTAssertEqual(remote.submitReviewCallCount, 1)
    }

    func test_offlineBacklogHoldsWorkWhenServerAccountHasChanged() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentUser = .mock(id: "different-test-user")

        do {
            _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
            XCTFail("Expected a mismatched account to cancel the worker")
        } catch is CancellationError {}

        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [completion])
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_offlineBacklogRespectsRateLimitBeforeAssignmentLookup() async throws {
        let store = PersistenceManager(inMemory: true)
        _ = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentUserError = NetworkError.rateLimited(retryAfter: 20)

        let deadline = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        remote.currentUserError = nil
        let resumedDeadline = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        XCTAssertEqual(deadline, now.addingTimeInterval(50))
        XCTAssertEqual(resumedDeadline, deadline)
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_offlineBacklogPersistsLostResponseWithoutResubmittingOnRelaunch() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion)
        remote.error = NetworkError.noConnection

        do {
            _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
            XCTFail("Expected the connection loss to pause the worker")
        } catch NetworkError.noConnection {}
        remote.error = nil
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()

        let saved = try XCTUnwrap(store.fetchOfflineReviewCompletions().first)
        XCTAssertEqual(saved.syncStatus, .unconfirmed)
        XCTAssertEqual(saved.payload, completion.payload)
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)

        let repository = backlogRepository(store, remote)
        remote.currentAssignment = offlineAssignment(for: completion, due: now.addingTimeInterval(100), revision: now)
        let canReviewMovedAssignment = try await repository.allowFreshReview(afterUnconfirmedOfflineReview: completion.id)
        XCTAssertFalse(canReviewMovedAssignment)
        XCTAssertEqual(try store.fetchOfflineReviewCompletion(id: completion.id)?.syncStatus, .unconfirmed)

        // Model a separate held answer whose live schedule never advanced.
        let unchanged = try saveOfflineCompletion(in: store, assignmentID: 2)
        try store.updateOfflineReview(unchanged, to: unchanged.transitioning(to: .unconfirmed))
        remote.currentAssignment = offlineAssignment(for: unchanged)
        let canReviewAgain = try await repository.allowFreshReview(afterUnconfirmedOfflineReview: unchanged.id)
        XCTAssertTrue(canReviewAgain)
        let released = try XCTUnwrap(store.fetchOfflineReviewCompletion(id: unchanged.id))
        XCTAssertEqual(released.syncStatus, .unconfirmedReviewAvailable)
        XCTAssertFalse(released.syncStatus.reservesOriginalInterval)
        XCTAssertEqual(released.attempts, unchanged.attempts)
        _ = try await repository.syncOfflineReviewBacklog()
        XCTAssertEqual(remote.submitReviewCallCount, 1)
    }

    func test_offlineBacklogUsesDurableRateLimitAcrossWorkerRestarts() async throws {
        let store = PersistenceManager(inMemory: true)
        let completion = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: completion)
        remote.error = NetworkError.rateLimited(retryAfter: 20)
        let start = now.addingTimeInterval(30)
        var clock = start
        let makeWorker = {
            ReviewSessionRepository(assignmentRepository: MockAssignmentRepository(),
                reviewRepository: remote, persistenceManager: store, now: { clock },
                offlineStudyAvailability: .enabled)
        }

        let deadline = try await makeWorker().syncOfflineReviewBacklog()
        clock = start.addingTimeInterval(10)
        let persistedDeadline = try await makeWorker().syncOfflineReviewBacklog()
        XCTAssertEqual(deadline, start.addingTimeInterval(20))
        XCTAssertEqual(persistedDeadline, deadline)
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions().first?.syncStatus, .waiting)

        clock = start.addingTimeInterval(21)
        _ = try await makeWorker().syncOfflineReviewBacklog()
        XCTAssertEqual(remote.submitReviewCallCount, 2)
        XCTAssertEqual(remote.lastSubmittedCreatedAt, completion.payload.createdAt)
    }

    func backlogRepository(_ store: PersistenceManager, _ remote: MockReviewRepository) -> ReviewSessionRepository {
        ReviewSessionRepository(assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote, persistenceManager: store, now: { self.now.addingTimeInterval(30) },
            offlineStudyAvailability: .enabled)
    }

    func saveOfflineCompletion(in store: PersistenceManager, assignmentID: Int = 1) throws -> OfflineReviewCompletion {
        try store.saveUserOrThrow(.mock())
        let pending = pending(complete: true, assignmentID: assignmentID)
        let original = session(complete: true, assignmentID: assignmentID)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        let answer = try OfflineReviewCompletion(expected: original, pending: pending)
        try store.saveAssignmentsOrThrow([offlineAssignment(for: answer)])
        try store.persistReviewAnswer(
            pendingReview: pending, activeQueueUpserts: [], activeQueueDeletes: [],
            sessionSnapshot: original, offlineStudyAvailability: .enabled
        )
        let feedback = try XCTUnwrap(store.fetchReviewSession())
        return try store.finalizeOfflineReview(pending: pending, expected: feedback, successor: successor)
    }

    func offlineAssignment(
        for completion: OfflineReviewCompletion, due: Date? = nil, revision: Date? = nil, stage: Int? = nil,
        burnedAt: Date? = nil
    ) -> Assignment {
        Assignment(id: completion.interval.assignmentID, object: "assignment", url: "",
            dataUpdatedAt: revision ?? completion.interval.availableAt,
            data: AssignmentData(createdAt: now.addingTimeInterval(-100_000),
                subjectID: completion.interval.subjectID, subjectType: .kanji, srsStage: stage ?? completion.interval.srsStage,
                startedAt: now.addingTimeInterval(-100_000), burnedAt: burnedAt,
                availableAt: due ?? completion.interval.availableAt,
                resurrectedAt: burnedAt.map { $0.addingTimeInterval(100) }))
    }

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

extension ReviewRecoveryPretransportProofTests {
    var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }

    func pending(complete: Bool, assignmentID: Int = 1) -> PendingReviewSnapshot {
        .init(assignmentID: assignmentID, subjectID: 11, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: complete,
              incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now,
              originalAvailableAt: now.addingTimeInterval(-100), originalSRSStage: 1)
    }

    func session(
        complete: Bool, version: Int = ReviewSessionSnapshot.currentVersion, assignmentID: Int = 1
    ) -> ReviewSessionSnapshot {
        let prompt = ReviewSessionQueueEntrySnapshot(
            assignmentID: assignmentID, subjectID: 11, subjectType: "kanji", questionType: complete ? "Reading" : "Meaning",
            readyAtStep: 4, srsStage: 1, availableAt: now.addingTimeInterval(-100),
            unlockedAt: nil, startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
        )
        let progress = ReviewSessionProgressSnapshot(
            assignmentID: assignmentID, subjectID: 11, subjectType: "kanji", incorrectMeaningAnswers: 1,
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
                assignmentID: assignmentID, subjectID: 11, subjectType: "kanji", incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0, meaningCorrect: true, readingCorrect: false,
                hasReadings: true, pendingUpdatedAt: now
            )], stepCount: 4,
            userAnswer: complete ? "いち" : "One", lastAnswerCorrect: true, answerFeedbackHint: nil,
            submissionError: nil, retryAvailableAt: nil, pendingCommitAssignmentID: complete ? assignmentID : nil,
            attemptHistory: [.init(id: UUID(), assignmentID: assignmentID, subjectID: 11, characters: "一",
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
