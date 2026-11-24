import Foundation

public enum OfflineReviewSyncStatus: String, Codable, Sendable {
    case waiting, synced, scheduleChanged, unconfirmed, unconfirmedReviewAvailable, needsReview

    public var reservesOriginalInterval: Bool {
        self == .waiting || self == .unconfirmed || self == .synced || self == .scheduleChanged
    }

    var hadUnconfirmedUpload: Bool { self == .unconfirmed || self == .unconfirmedReviewAvailable }
}

/// Answers stay available in Saved Work after the sync attempt settles.
public struct OfflineReviewCompletion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let interval: ReviewRecoveryIntervalIdentity
    public let payload: ReviewMutationPayload
    public let attempts: [ReviewAttemptSnapshot]
    public let assignmentRevision: Date?
    private var savedSyncStatus: OfflineReviewSyncStatus?
    var retryAt: Date?

    public var syncStatus: OfflineReviewSyncStatus { savedSyncStatus ?? .waiting }

    public func transitioning(to status: OfflineReviewSyncStatus, retryAt: Date? = nil) -> Self {
        var result = self
        result.savedSyncStatus = status
        result.retryAt = retryAt
        return result
    }

    public init(expected: ReviewSessionSnapshot, pending: PendingReviewSnapshot, assignmentRevision: Date? = nil) throws {
        guard let attempt = expected.attemptHistory.last,
              let due = pending.originalAvailableAt, let stage = pending.originalSRSStage,
              expected.currentItem?.availableAt == due, expected.currentItem?.srsStage == stage else {
            throw ReviewMutationError.journalMismatch
        }
        id = attempt.id
        self.assignmentRevision = assignmentRevision
        interval = ReviewRecoveryIntervalIdentity(
            assignmentID: pending.assignmentID, subjectID: pending.subjectID,
            subjectType: pending.subjectType, availableAt: due, srsStage: stage
        )
        payload = ReviewMutationPayload(
            assignmentID: pending.assignmentID, subjectID: pending.subjectID, subjectType: pending.subjectType,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers, createdAt: pending.updatedAt
        )
        let retained = Set(expected.quarantinedAttemptIDs ?? [])
        attempts = expected.attemptHistory.filter {
            $0.assignmentID == pending.assignmentID && $0.endingSRSStage == nil && !retained.contains($0.id)
        }
    }
}
