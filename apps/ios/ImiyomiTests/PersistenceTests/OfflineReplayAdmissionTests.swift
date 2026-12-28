import SwiftData
import XCTest
@testable import WaniKaniCore

// Reuse the network-denying host and the same complete answer/Undo evidence as online recovery.
extension ReviewRecoveryPretransportProofTests {
    func test_enabledDrainLeavesInheritedAnswersUntouchedAndSendsOnlyFreshWork() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        var originals: [(PersistentReviewSession, Data)] = []
        for id in 1...4 {
            let record = try saveOfflineCompletion(in: store, assignmentID: id)
            let row = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first {
                $0.id == "offline-review.\(record.id.uuidString)"
            })
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: row.snapshotData) as? [String: Any])
            // Original shape, revision-only, explicit retry, and a partially written status.
            if id != 4 { json.removeValue(forKey: "replayOwnerID") }
            if id != 3 { json.removeValue(forKey: "savedSyncStatus") }
            if id == 1 { json.removeValue(forKey: "assignmentRevision") }
            if id == 3 { json["retryAt"] = now.addingTimeInterval(600).timeIntervalSinceReferenceDate }
            let bytes = try JSONSerialization.data(withJSONObject: json)
            row.snapshotData = bytes
            try store.save()
            originals.append((row, bytes))
            remote.currentAssignments[id] = offlineAssignment(for: record)
        }
        remote.currentUserError = NetworkError.noConnection
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        remote.currentUserError = nil

        let fresh = try saveOfflineCompletion(in: store, assignmentID: 5)
        remote.currentAssignments[5] = offlineAssignment(for: fresh)
        remote.mockSubmission = offlineReceipt(for: fresh)
        let worker = backlogRepository(store, remote)
        let deadline = try await worker.syncOfflineReviewBacklog()
        let visible = try await worker.fetchOfflineReviewCompletions()
        XCTAssertNil(deadline)
        XCTAssertEqual(visible.filter { $0.syncStatus == .needsReview }.count, 4)
        XCTAssertEqual(visible.filter { $0.syncStatus == .synced }.map(\.id), [fresh.id])
        XCTAssertEqual(remote.checkedAssignmentIDs, [5])
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        for (row, bytes) in originals { XCTAssertEqual(row.snapshotData, bytes) }
    }

    func test_laterRefreshCannotAuthorizeAnAnswerSavedWithoutARevision() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let answer = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        try store.saveUserOrThrow(remote.currentUser)
        try store.upsertPendingReview(answer)
        try store.saveReviewSession(original)
        let saved = try await backlogRepository(store, remote).finalizeOfflineReview(
            pending: answer, expected: original, successor: successor
        )
        let refreshed = offlineAssignment(for: saved)
        try store.saveAssignmentsOrThrow([refreshed])
        remote.currentAssignment = refreshed
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        XCTAssertEqual(saved.syncStatus, .needsReview)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved])
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)

        // A stale restored session with the same final attempt must not overwrite the original row.
        try store.upsertPendingReview(answer)
        try store.saveReviewSession(original)
        XCTAssertThrowsError(try store.finalizeOfflineReview(pending: answer, expected: original, successor: successor)) {
            XCTAssertEqual($0 as? ReviewMutationError, .journalMismatch)
        }
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved])
        XCTAssertEqual(try store.fetchPendingReviewsChecked(), [answer])
        XCTAssertEqual(try store.fetchReviewSession(), original)
    }

    func test_disconnectBeforeSendAndOverlappingDrainKeepOneFrozenAnswer() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let worker = backlogRepository(store, remote)
        let answer = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        try store.saveUserOrThrow(remote.currentUser)
        let assignment = offlineAssignment(for: try OfflineReviewCompletion(expected: original, pending: answer))
        try store.saveAssignmentsOrThrow([assignment])
        try store.upsertPendingReview(answer)
        try store.saveReviewSession(original)
        let saved = try await worker.finalizeOfflineReview(pending: answer, expected: original, successor: successor)
        remote.currentAssignment = assignment
        var reachable = true
        remote.onAssignmentLookup = { _ in reachable = false }
        _ = try await worker.syncOfflineReviewBacklog(while: { reachable })
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved])
        XCTAssertEqual(remote.submitReviewCallCount, 0)

        let otherRemote = MockReviewRepository()
        otherRemote.currentAssignment = assignment
        otherRemote.mockSubmission = offlineReceipt(for: saved)
        let other = backlogRepository(store, otherRemote)
        remote.onAssignmentLookup = { _ in _ = try await other.syncOfflineReviewBacklog() }
        remote.mockSubmission = offlineReceipt(for: saved)
        _ = try await worker.syncOfflineReviewBacklog()
        XCTAssertTrue(otherRemote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(remote.lastSubmittedCreatedAt, answer.updatedAt)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved.transitioning(to: .synced)])
    }

    func test_accountReplacementDuringLookupCannotAdoptTheOldQueue() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: saved)
        let replacement = User.mock(id: "replacement")
        remote.onAssignmentLookup = { _ in try store.saveUserOrThrow(replacement) }
        do {
            _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
            XCTFail("The original worker should have been cancelled")
        } catch is CancellationError {}
        remote.onAssignmentLookup = nil
        remote.currentUser = replacement
        let restarted = backlogRepository(store, remote)
        _ = try await restarted.syncOfflineReviewBacklog()
        let visible = try await restarted.fetchOfflineReviewCompletions()
        XCTAssertTrue(visible.isEmpty)
        XCTAssertEqual(remote.checkedAssignmentIDs, [saved.interval.assignmentID])
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved])
    }

    func test_lostReceiptCannotReleaseAgainstDifferentUserOrRevisedInterval() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: saved)
        remote.error = NetworkError.noConnection
        do {
            _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
            XCTFail("The receipt was lost")
        } catch NetworkError.noConnection {}
        remote.error = nil
        let restarted = backlogRepository(store, remote)
        remote.currentUser = .mock(id: "different-owner")
        let wrongOwner = try await restarted.allowFreshReview(afterUnconfirmedOfflineReview: saved.id)
        XCTAssertFalse(wrongOwner)
        XCTAssertEqual(remote.checkedAssignmentIDs.count, 1)
        remote.currentUser = .mock()
        remote.currentAssignment = offlineAssignment(for: saved, revision: now)
        let revised = try await restarted.allowFreshReview(afterUnconfirmedOfflineReview: saved.id)
        XCTAssertFalse(revised)
        _ = try await restarted.syncOfflineReviewBacklog()
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved.transitioning(to: .unconfirmed)])
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)
    }

    func test_rejectedIntervalBlocksAnotherSavedAnswerEvenAfterRelaunch() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: saved)
        remote.error = NetworkError.unknown(NSError(domain: "NetworkClient", code: 409))
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved.transitioning(to: .needsReview)])
        remote.error = nil
        let duplicate = try saveOfflineCompletion(in: store)
        remote.mockSubmission = offlineReceipt(for: duplicate)
        let restarted = backlogRepository(store, remote)
        _ = try await restarted.syncOfflineReviewBacklog()
        let visible = try await restarted.fetchOfflineReviewCompletions()
        XCTAssertEqual(Set(visible.map(\.id)), [saved.id, duplicate.id])
        XCTAssertTrue(visible.allSatisfy { $0.syncStatus == .needsReview })
        XCTAssertEqual(remote.submitReviewCallCount, 1)
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)
    }
}
