import Foundation

public protocol ReviewSessionRepositoryProtocol: Sendable {
    func startReviewSession() async throws -> [AssignmentSnapshot]
    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) async throws -> Review
    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> Review
    func fetchPendingReviews() async throws -> [PendingReviewSnapshot]
    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws
    /// Durably records one graded result and its queue changes before UI advancement.
    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws
    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws
    /// Atomically restores progress, queue state, and the exact post-Undo session.
    func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws
    func deletePendingReview(assignmentId: Int) async throws
    func countHalfCompletions() async throws -> Int
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot?
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot]
    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws
    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws
    func clearActiveQueue() async throws
    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws
    func prepareReviewMutation(_ payload: ReviewMutationPayload) async throws -> ReviewMutationSnapshot
    func submitReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationSubmissionResult
    func reconcileReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationReconciliationResult
    func finalizeAcceptedReviewMutation(_ mutation: ReviewMutationSnapshot) async throws
    func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws
    func fetchReviewMutation(assignmentID: Int) async throws -> ReviewMutationSnapshot?
    func fetchReviewMutations() async throws -> [ReviewMutationSnapshot]
    func saveReviewMutation(_ snapshot: ReviewMutationSnapshot) async throws
    func fetchReviewSession() async throws -> ReviewSessionSnapshot?
    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws
    func clearReviewSession() async throws
    func quarantineStaleReviewWork(_ request: ReviewRecoveryQuarantineRequest) async throws
    func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine]
    func fetchDeferredReviewCutoffs() async throws -> [Int: Date]
    func fetchOfflineReviewCompletions() async throws -> [OfflineReviewCompletion]
    /// For an owner-filtered Saved Work row. Does not perform a lookup or authorize release.
    func canCheckSavedReview(_ record: OfflineReviewCompletion) -> Bool
    /// Returns the earliest instant to resume after a rate limit.
    func syncOfflineReviewBacklog(while canSend: @escaping @MainActor @Sendable () -> Bool) async throws -> Date?
    /// Checks the live interval before releasing an unconfirmed answer for a fresh online review.
    func allowFreshReview(afterUnconfirmedOfflineReview id: UUID) async throws -> Bool
    func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion
}

public extension ReviewSessionRepositoryProtocol {
    /// Compatibility path for repositories that do not yet inspect the completion timestamp.
    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> Review {
        try await submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers
        )
    }

    /// Persists a graded answer before the session exposes feedback or advances.
    /// Conformers must override this method with one storage transaction.
    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws {
        throw ReviewAnswerPersistenceError.atomicBatchUnsupported
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        guard sessionSnapshot == nil else {
            throw ReviewAnswerPersistenceError.atomicBatchUnsupported
        }
        try await persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes
        )
    }

    func persistReviewUndo(
        pendingProgress _: ReviewPendingProgressMutation,
        activeQueueUpserts _: [ActiveQueueItemSnapshot],
        activeQueueDeletes _: [ActiveQueueItemSnapshot],
        preparedMutationToDelete _: ReviewMutationSnapshot?,
        sessionSnapshot _: ReviewSessionSnapshot
    ) async throws {
        throw ReviewAnswerPersistenceError.atomicBatchUnsupported
    }

    /// Missing fixture/storage integration fails before transport rather than
    /// silently weakening duplicate-submission protection.
    func prepareReviewMutation(
        _ payload: ReviewMutationPayload
    ) async throws -> ReviewMutationSnapshot {
        throw ReviewMutationError.journalUnsupported
    }

    func submitReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationSubmissionResult {
        throw ReviewMutationError.journalUnsupported
    }

    func reconcileReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationReconciliationResult {
        throw ReviewMutationError.journalUnsupported
    }

    func finalizeAcceptedReviewMutation(_ mutation: ReviewMutationSnapshot) async throws {
        throw ReviewMutationError.journalUnsupported
    }

    func finalizeAcceptedReviewMutation(
        _: ReviewMutationSnapshot,
        sessionSnapshot _: ReviewSessionSnapshot
    ) async throws {
        throw ReviewAnswerPersistenceError.atomicBatchUnsupported
    }

    func fetchReviewMutation(assignmentID _: Int) async throws -> ReviewMutationSnapshot? { nil }
    func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] { [] }
    func saveReviewMutation(_: ReviewMutationSnapshot) async throws {
        throw ReviewMutationError.journalUnsupported
    }
    func fetchReviewSession() async throws -> ReviewSessionSnapshot? { nil }
    func saveReviewSession(_: ReviewSessionSnapshot) async throws {
        throw ReviewMutationError.journalUnsupported
    }
    func clearReviewSession() async throws {
        throw ReviewMutationError.journalUnsupported
    }
    func quarantineStaleReviewWork(_: ReviewRecoveryQuarantineRequest) async throws {
        throw ReviewRecoveryQuarantineError.unsupported
    }
    func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine] {
        throw ReviewRecoveryQuarantineError.unsupported
    }
    func fetchDeferredReviewCutoffs() async throws -> [Int: Date] { [:] }
    func fetchOfflineReviewCompletions() async throws -> [OfflineReviewCompletion] { [] }
    func canCheckSavedReview(_ record: OfflineReviewCompletion) -> Bool {
        record.canCheckUnconfirmedReview()
    }
    func syncOfflineReviewBacklog() async throws -> Date? { try await syncOfflineReviewBacklog(while: { true }) }
    func syncOfflineReviewBacklog(while canSend: @escaping @MainActor @Sendable () -> Bool) async throws -> Date? { nil }
    func allowFreshReview(afterUnconfirmedOfflineReview id: UUID) async throws -> Bool { false }
    func finalizeOfflineReview(
        pending _: PendingReviewSnapshot, expected _: ReviewSessionSnapshot, successor _: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion {
        throw ReviewAnswerPersistenceError.atomicBatchUnsupported
    }
}

/// A completed review cannot be submitted without its durable completion instant.
public enum ReviewSubmissionTimestampError: LocalizedError, Equatable, Sendable {
    case missingCompletionTime

    public var errorDescription: String? {
        "This completed review is missing its original completion time."
    }
}
