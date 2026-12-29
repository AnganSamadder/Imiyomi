import SwiftData
import XCTest
@testable import WaniKaniCore

// Reuse the network-denying host and the same complete answer/Undo evidence as online recovery.
extension ReviewRecoveryPretransportProofTests {
    func test_inconsistentOfflineHistoryCannotReplayOrReleaseAfterRestoration() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let corruptions: [(String, (inout [[String: Any]]) -> Void)] = [
            ("stamped final answer", { $0[2]["endingSRSStage"] = 2 }),
            ("stamped earlier answer", { $0[0]["startingSRSStage"] = 1 }),
            ("duplicate earlier ID", { $0[0]["id"] = $0[1]["id"] }),
            ("different assignment", { $0[0]["assignmentID"] = 999 }),
            ("different subject", { $0[0]["subjectID"] = 999 }),
            ("unknown prompt", { $0[0]["questionType"] = "Unknown" }),
            ("later attempt", { $0[0]["timestamp"] = self.now.addingTimeInterval(1).timeIntervalSinceReferenceDate }),
            ("unrecorded reading error", { $0[0]["questionType"] = "Reading" })
        ]
        var originals: [(String, PersistentReviewSession, Data)] = []
        for status in [OfflineReviewSyncStatus.waiting, .unconfirmed] {
            for (name, corrupt) in corruptions {
                let saved = try saveOfflineCompletion(in: store, assignmentID: originals.count + 1)
                let row = try restoreOfflineHistory(saved, in: store, status: status, edit: corrupt)
                originals.append((name, row, row.snapshotData))
            }
        }
        // An account lookup would throw, even before checking an assignment or sending an answer.
        remote.currentUserError = NetworkError.noConnection
        let worker = backlogRepository(store, remote)
        let visible = try await worker.fetchOfflineReviewCompletions()
        XCTAssertEqual(visible.count, originals.count)
        _ = try await worker.syncOfflineReviewBacklog()
        for (name, row, bytes) in originals {
            let original = try JSONDecoder().decode(OfflineReviewCompletion.self, from: bytes)
            let projected = try XCTUnwrap(visible.first { $0.id == original.id })
            try await assertOfflineWorkBlocked(original, projected: projected, store: store, worker: worker, name: name)
            XCTAssertEqual(row.snapshotData, bytes, name)
        }
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_impossibleOfflineSubjectHistoryCannotSendOrCheckAndKeepsUncertaintyReserved() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let row = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first {
            $0.id == "offline-review.\(saved.id.uuidString)"
        })
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: row.snapshotData) as? [String: Any])
        var interval = try XCTUnwrap(json["interval"] as? [String: Any])
        var payload = try XCTUnwrap(json["payload"] as? [String: Any])
        var attempt = try XCTUnwrap((json["attempts"] as? [[String: Any]])?.last)
        let remote = MockReviewRepository()
        remote.currentUserError = NetworkError.noConnection
        let worker = backlogRepository(store, remote)
        for kind in ["radical", "kana_vocabulary", "unknown"] {
            interval["subjectType"] = kind
            payload["subjectType"] = kind
            json["interval"] = interval
            for (question, errors) in [("Reading", 0), ("Meaning", 1), ("Meaning", 0)] {
                attempt["questionType"] = question
                payload["incorrectReadingAnswers"] = errors
                json["attempts"] = [attempt]
                json["payload"] = payload
                for status in [OfflineReviewSyncStatus.waiting, .unconfirmed] {
                    json["savedSyncStatus"] = status.rawValue
                    let bytes = try JSONSerialization.data(withJSONObject: json)
                    row.snapshotData = bytes
                    try store.save()
                    let original = try JSONDecoder().decode(OfflineReviewCompletion.self, from: bytes)
                    let visible = try await worker.fetchOfflineReviewCompletions()
                    let projected = try XCTUnwrap(visible.first)
                    let label = "\(kind) \(question) \(errors) \(status)"
                    if kind != "unknown", question == "Meaning", errors == 0 {
                        XCTAssertEqual(projected, original, label)
                        XCTAssertEqual(worker.canCheckSavedReview(projected), status == .unconfirmed, label)
                        continue
                    }
                    _ = try await worker.syncOfflineReviewBacklog()
                    try await assertOfflineWorkBlocked(
                        original, projected: projected, store: store, worker: worker, name: label
                    )
                    XCTAssertEqual(row.snapshotData, bytes, label)
                }
            }
        }
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    private func assertOfflineWorkBlocked(
        _ original: OfflineReviewCompletion, projected: OfflineReviewCompletion,
        store: PersistenceManager, worker: ReviewSessionRepository, name: String
    ) async throws {
        XCTAssertFalse(worker.canCheckSavedReview(original), name)
        XCTAssertFalse(projected.canCheckUnconfirmedReview(requiresAssignmentRevision: false), name)
        if original.syncStatus == .waiting {
            XCTAssertEqual(projected, original.transitioning(to: .needsReview), name)
            XCTAssertNil(try store.claimOfflineReview(original), name)
        } else {
            XCTAssertEqual(projected, original, name)
            XCTAssertTrue(projected.syncStatus.reservesOriginalInterval, name)
            let released = try await worker.allowFreshReview(afterUnconfirmedOfflineReview: original.id)
            XCTAssertFalse(released, name)
        }
    }

    func test_restoredOfflineHistoryWithEarlierMistakeSyncsOnce() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let row = try restoreOfflineHistory(saved, in: store, status: .waiting)
        let restored = try JSONDecoder().decode(OfflineReviewCompletion.self, from: row.snapshotData)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: saved)
        remote.mockSubmission = offlineReceipt(for: saved)
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [restored.transitioning(to: .synced)])
        XCTAssertEqual(remote.checkedAssignmentIDs, [saved.interval.assignmentID])
        XCTAssertEqual(remote.submitReviewCallCount, 1)
    }

    func test_ownerlessUnconfirmedHistoryStaysReservedWithoutCheckingOrSending() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = try saveOfflineCompletion(in: store)
        let row = try restoreOfflineHistory(saved, in: store, status: .unconfirmed, ownerless: true)
        let bytes = row.snapshotData
        let remote = MockReviewRepository()
        remote.currentUserError = NetworkError.noConnection
        let worker = backlogRepository(store, remote)
        _ = try await worker.syncOfflineReviewBacklog()
        let released = try await worker.allowFreshReview(afterUnconfirmedOfflineReview: saved.id)
        let visible = try await worker.fetchOfflineReviewCompletions()
        XCTAssertFalse(released)
        XCTAssertEqual(visible.map(\.syncStatus), [.unconfirmed])
        let inherited = try XCTUnwrap(visible.first)
        XCTAssertFalse(worker.canCheckSavedReview(inherited))
        XCTAssertTrue(inherited.syncStatus.reservesOriginalInterval)
        XCTAssertEqual(row.snapshotData, bytes)
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_unconfirmedCheckRequiresTheOriginalAssignmentRevision() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        remote.currentUserError = NetworkError.noConnection
        let saved = try saveOfflineCompletion(in: store)
        let row = try restoreOfflineHistory(saved, in: store, status: .unconfirmed)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: row.snapshotData) as? [String: Any])
        for revision in [nil, now.addingTimeInterval(1).timeIntervalSinceReferenceDate] {
            json["assignmentRevision"] = revision
            let bytes = try JSONSerialization.data(withJSONObject: json)
            row.snapshotData = bytes
            try store.save()
            let restarted = backlogRepository(store, remote)
            let visible = try await restarted.fetchOfflineReviewCompletions()
            let record = try XCTUnwrap(visible.first)
            XCTAssertEqual(record.syncStatus, .unconfirmed)
            XCTAssertFalse(restarted.canCheckSavedReview(record))
            let released = try await restarted.allowFreshReview(afterUnconfirmedOfflineReview: record.id)
            XCTAssertFalse(released)
            XCTAssertEqual(row.snapshotData, bytes)
        }
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    private func restoreOfflineHistory(
        _ saved: OfflineReviewCompletion, in store: PersistenceManager, status: OfflineReviewSyncStatus,
        ownerless: Bool = false, edit: (inout [[String: Any]]) -> Void = { _ in }
    ) throws -> PersistentReviewSession {
        let row = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first {
            $0.id == "offline-review.\(saved.id.uuidString)"
        })
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: row.snapshotData) as? [String: Any])
        let final = try XCTUnwrap((json["attempts"] as? [[String: Any]])?.last)
        var meaning = final
        meaning["id"] = UUID().uuidString
        meaning["questionType"] = "Meaning"
        meaning["timestamp"] = now.addingTimeInterval(-1).timeIntervalSinceReferenceDate
        meaning["userAnswer"] = "One"
        var mistake = meaning
        mistake["id"] = UUID().uuidString
        mistake["timestamp"] = now.addingTimeInterval(-2).timeIntervalSinceReferenceDate
        mistake["userAnswer"] = "Two"
        mistake["wasCorrect"] = false
        var attempts = [mistake, meaning, final]
        edit(&attempts)
        json["attempts"] = attempts
        json["savedSyncStatus"] = status.rawValue
        if ownerless { json.removeValue(forKey: "replayOwnerID") }
        row.snapshotData = try JSONSerialization.data(withJSONObject: json)
        try store.save()
        return row
    }

    func test_enabledDrainLeavesInheritedAnswersUntouchedAndSendsOnlyFreshWork() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        var originals: [(PersistentReviewSession, Data)] = []
        for id in 1...5 {
            let record = try saveOfflineCompletion(in: store, assignmentID: id)
            let row = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first {
                $0.id == "offline-review.\(record.id.uuidString)"
            })
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: row.snapshotData) as? [String: Any])
            // Original shape, revision-only, explicit retry, missing status, and a post-answer revision.
            if id <= 3 { json.removeValue(forKey: "replayOwnerID") }
            if [1, 2, 4].contains(id) { json.removeValue(forKey: "savedSyncStatus") }
            if id == 1 { json.removeValue(forKey: "assignmentRevision") }
            if id == 3 { json["retryAt"] = now.addingTimeInterval(600).timeIntervalSinceReferenceDate }
            if id == 5 { json["assignmentRevision"] = now.addingTimeInterval(10).timeIntervalSinceReferenceDate }
            let bytes = try JSONSerialization.data(withJSONObject: json)
            row.snapshotData = bytes
            try store.save()
            let inherited = try JSONDecoder().decode(OfflineReviewCompletion.self, from: bytes)
            XCTAssertNil(try store.claimOfflineReview(inherited))
            originals.append((row, bytes))
            remote.currentAssignments[id] = offlineAssignment(for: record)
        }
        remote.currentUserError = NetworkError.noConnection
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        remote.currentUserError = nil

        let fresh = try saveOfflineCompletion(in: store, assignmentID: 6)
        remote.currentAssignments[6] = offlineAssignment(for: fresh)
        remote.mockSubmission = offlineReceipt(for: fresh)
        let worker = backlogRepository(store, remote)
        let deadline = try await worker.syncOfflineReviewBacklog()
        let visible = try await worker.fetchOfflineReviewCompletions()
        XCTAssertNil(deadline)
        XCTAssertEqual(visible.filter { $0.syncStatus == .needsReview }.count, 5)
        XCTAssertEqual(visible.filter { $0.syncStatus == .synced }.map(\.id), [fresh.id])
        XCTAssertEqual(remote.checkedAssignmentIDs, [6])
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
        let worker = backlogRepository(store, remote)
        try await worker.persistReviewAnswer(
            pendingReview: answer, activeQueueUpserts: [], activeQueueDeletes: [], sessionSnapshot: original
        )
        let feedback = try XCTUnwrap(store.fetchReviewSession())
        let saved = try await worker.finalizeOfflineReview(pending: answer, expected: feedback, successor: successor)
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
        try await worker.persistReviewAnswer(
            pendingReview: answer, activeQueueUpserts: [], activeQueueDeletes: [], sessionSnapshot: original
        )
        try await worker.saveReviewSession(original)
        let feedback = try XCTUnwrap(store.fetchReviewSession())
        let saved = try await worker.finalizeOfflineReview(pending: answer, expected: feedback, successor: successor)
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
        let onlineOnly = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: remote, persistenceManager: store
        )
        let onlineSavedWork = try await onlineOnly.fetchOfflineReviewCompletions()
        XCTAssertTrue(onlineSavedWork.isEmpty)
        XCTAssertEqual(remote.checkedAssignmentIDs, [saved.interval.assignmentID])
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved])
    }

    func test_restoredFeedbackCannotBorrowTheRevisionFromALaterRefresh() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let answer = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        let record = try OfflineReviewCompletion(expected: original, pending: answer)
        let before = offlineAssignment(for: record)
        let after = offlineAssignment(for: record, revision: now.addingTimeInterval(10))
        try store.saveUserOrThrow(remote.currentUser)
        try store.saveAssignmentsOrThrow([before])
        let worker = backlogRepository(store, remote)
        try await worker.persistReviewAnswer(
            pendingReview: answer, activeQueueUpserts: [], activeQueueDeletes: [], sessionSnapshot: original
        )
        try store.saveAssignmentsOrThrow([after])
        // Feedback gets saved again after grading and when the view is restored.
        try await worker.saveReviewSession(original)
        let restarted = backlogRepository(store, remote)
        let restored = try await restarted.fetchReviewSession()
        let saved = try await restarted.finalizeOfflineReview(
            pending: answer, expected: XCTUnwrap(restored), successor: successor
        )
        XCTAssertEqual(saved.assignmentRevision, before.dataUpdatedAt)
        remote.currentAssignment = after
        remote.mockSubmission = offlineReceipt(for: saved)
        _ = try await restarted.syncOfflineReviewBacklog()
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        XCTAssertEqual(try store.fetchOfflineReviewCompletions(), [saved.transitioning(to: .needsReview)])
        XCTAssertEqual(store.fetchAssignment(id: before.id)?.serverRevision, after.dataUpdatedAt)
    }

    func test_inheritedCompleteFeedbackCannotBeAdmittedByAMatchingCache() async throws {
        let store = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let answer = pending(complete: true)
        let original = session(complete: true)
        let successor = try changing(original, fields: [
            "pendingCommitAssignmentID": NSNull(), "undo": NSNull(), "canUndo": false
        ])
        let matching = offlineAssignment(for: try OfflineReviewCompletion(expected: original, pending: answer))
        try store.saveUserOrThrow(remote.currentUser)
        try store.saveAssignmentsOrThrow([matching])
        // An online-only session has no permission to replay its completed feedback.
        try store.persistReviewAnswer(
            pendingReview: answer, activeQueueUpserts: [], activeQueueDeletes: [], sessionSnapshot: original
        )
        let worker = backlogRepository(store, remote)
        try await worker.saveReviewSession(original)
        let saved = try await worker.finalizeOfflineReview(pending: answer, expected: original, successor: successor)
        remote.currentAssignment = matching
        _ = try await worker.syncOfflineReviewBacklog()
        XCTAssertEqual(saved.syncStatus, .needsReview)
        XCTAssertEqual(saved.attempts, original.attemptHistory)
        XCTAssertTrue(remote.checkedAssignmentIDs.isEmpty)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    func test_secondAnswerArrivingDuringLookupPreventsTheFirstSend() async throws {
        let store = PersistenceManager(inMemory: true)
        let first = try saveOfflineCompletion(in: store)
        let remote = MockReviewRepository()
        remote.currentAssignment = offlineAssignment(for: first)
        remote.mockSubmission = offlineReceipt(for: first)
        remote.onAssignmentLookup = { _ in
            let second = try self.saveOfflineCompletion(in: store)
            XCTAssertNotEqual(second.id, first.id)
            XCTAssertEqual(second.interval, first.interval)
        }
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        remote.onAssignmentLookup = nil
        _ = try await backlogRepository(store, remote).syncOfflineReviewBacklog()
        XCTAssertEqual(remote.checkedAssignmentIDs, [first.interval.assignmentID])
        XCTAssertEqual(remote.submitReviewCallCount, 0)
        let rows = try store.fetchOfflineReviewCompletions()
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows.allSatisfy { $0.syncStatus == .waiting })
        XCTAssertTrue(try store.fetchRetainedReviewActivityChecked().isEmpty)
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
        let retained = try await restarted.fetchOfflineReviewCompletions()
        let record = try XCTUnwrap(retained.first)
        XCTAssertTrue(restarted.canCheckSavedReview(record))
        let onlineOnly = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: remote, persistenceManager: store
        )
        XCTAssertFalse(onlineOnly.canCheckSavedReview(record))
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
