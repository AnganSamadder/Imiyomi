import XCTest
@testable import WaniKaniCore

@MainActor
final class ReviewRecoveryQuarantineMockTests: XCTestCase {
    func test_mockArchivePreservesUnselectedRecovery_andNeverSubmits() async throws {
        let repository = MockReviewSessionRepository()
        let pending = half(1)
        let unaffected = half(2)
        let unknown = ReviewMutationSnapshot(
            payload: .init(assignmentID: 3, subjectID: 13, subjectType: "kanji",
                           incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: .distantPast),
            phase: .reconciliationRequired, updatedAt: .distantPast
        )
        repository.pendingReviews = [1: pending, 2: unaffected]
        repository.reviewMutations = [3: unknown]
        repository.reviewSessionSnapshot = .empty()
        let request = try request(repository)

        try await repository.quarantineStaleReviewWork(request)

        XCTAssertEqual(repository.pendingReviews, [2: unaffected])
        XCTAssertEqual(repository.reviewMutations, [3: unknown])
        XCTAssertEqual(repository.reviewSessionSnapshot, request.successorSession)
        XCTAssertEqual(repository.reviewQuarantines.count, 1)
        XCTAssertEqual(repository.quarantineStaleReviewWorkRequests.count, 1)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        try await repository.clearReviewSession()
        let archives = try await repository.fetchReviewQuarantines()
        XCTAssertEqual(archives.count, 1)
        XCTAssertEqual(archives.first?.pendingReviews.map(\.assignmentID).sorted(), [1, 2])
    }

    func test_mockInjectedFailureAndEvidenceDriftLeaveAllStateIntact() async throws {
        let repository = MockReviewSessionRepository()
        repository.pendingReviews = [1: half(1)]
        repository.reviewSessionSnapshot = .empty()
        let request = try request(repository)
        repository.quarantineStaleReviewWorkError = Failure.injected
        do {
            try await repository.quarantineStaleReviewWork(request)
            XCTFail("Expected injected failure")
        } catch is Failure {}
        XCTAssertEqual(repository.pendingReviews, [1: half(1)])
        XCTAssertEqual(repository.reviewSessionSnapshot, request.expectedSession)
        XCTAssertTrue(repository.reviewQuarantines.isEmpty)
        repository.quarantineStaleReviewWorkError = nil
        repository.pendingReviews[2] = half(2)
        do {
            try await repository.quarantineStaleReviewWork(request)
            XCTFail("Expected durable evidence drift")
        } catch let error as ReviewRecoveryQuarantineError {
            XCTAssertEqual(error, .evidenceChanged)
        }
        XCTAssertEqual(repository.pendingReviews.count, 2)
        XCTAssertTrue(repository.reviewQuarantines.isEmpty)
    }

    func test_protocolDefaultsThrowUnsupported() async throws {
        let repository = MockReviewSessionRepository()
        repository.pendingReviews = [1: half(1)]
        let request = try request(repository)
        let legacy = LegacyQuarantineRepository()
        do {
            try await legacy.quarantineStaleReviewWork(request)
            XCTFail("Expected unsupported atomic quarantine")
        } catch let error as ReviewRecoveryQuarantineError {
            XCTAssertEqual(error, .unsupported)
        }
        do {
            _ = try await legacy.fetchReviewQuarantines()
            XCTFail("Expected unsupported archive read")
        } catch let error as ReviewRecoveryQuarantineError {
            XCTAssertEqual(error, .unsupported)
        }
    }

    private func half(_ id: Int) -> PendingReviewSnapshot {
        .init(assignmentID: id, subjectID: id + 10, subjectType: "kanji", hasReadings: true,
              meaningCompleted: true, readingCompleted: false,
              incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: .distantPast)
    }

    private func request(_ repository: MockReviewSessionRepository) throws -> ReviewRecoveryQuarantineRequest {
        let pending = Array(repository.pendingReviews.values)
        return try .init(
            expectedSession: repository.reviewSessionSnapshot, expectedPendingReviews: pending,
            expectedMutations: Array(repository.reviewMutations.values),
            expectedActiveQueue: Array(repository.activeQueueItems.values),
            selections: [.init(assignmentID: 1, observedReplacement: nil)],
            reason: "Changed interval", quarantinedAt: .distantPast,
            successorSession: repository.reviewSessionSnapshot.map {
                ReviewRecoveryQuarantineRequest.successor(
                    from: $0, removing: [1], pendingReviews: pending, savedAt: .distantPast
                )
            }
        )
    }

    private enum Failure: Error { case injected }
}

/// A conformer written before the new API must never fall back to a sequence of deletes.
private struct LegacyQuarantineRepository: ReviewSessionRepositoryProtocol {
    func startReviewSession() async throws -> [AssignmentSnapshot] { throw UnexpectedCall.mutation }
    func submitReview(
        assignmentId: Int, incorrectMeaningAnswers: Int, incorrectReadingAnswers: Int
    ) async throws -> Review { throw UnexpectedCall.mutation }
    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { throw UnexpectedCall.mutation }
    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws { throw UnexpectedCall.mutation }
    func deletePendingReview(assignmentId: Int) async throws { throw UnexpectedCall.mutation }
    func countHalfCompletions() async throws -> Int { throw UnexpectedCall.mutation }
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws { throw UnexpectedCall.mutation }
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? { throw UnexpectedCall.mutation }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { throw UnexpectedCall.mutation }
    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws { throw UnexpectedCall.mutation }
    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws { throw UnexpectedCall.mutation }
    func clearActiveQueue() async throws { throw UnexpectedCall.mutation }
    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws { throw UnexpectedCall.mutation }
    private enum UnexpectedCall: Error { case mutation }
}
