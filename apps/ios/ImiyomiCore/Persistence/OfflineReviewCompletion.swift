import Foundation

public enum OfflineReviewSyncStatus: String, Codable, Sendable {
    case waiting, synced, scheduleChanged, unconfirmed, unconfirmedReviewAvailable, needsReview

    public var reservesOriginalInterval: Bool {
        self == .waiting || self == .unconfirmed || self == .synced || self == .scheduleChanged
    }
}

/// Answers stay available in Saved Work after the sync attempt settles.
public struct OfflineReviewCompletion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let interval: ReviewRecoveryIntervalIdentity
    public let payload: ReviewMutationPayload
    public let attempts: [ReviewAttemptSnapshot]
    public let assignmentRevision: Date?
    // Only newly finalized answers carry replay authority. Never infer it from a due date or retry.
    private let replayOwnerID: String?
    private var savedSyncStatus: OfflineReviewSyncStatus?
    var retryAt: Date?

    public var syncStatus: OfflineReviewSyncStatus { savedSyncStatus ?? .waiting }

    /// Project Saved Work for an enabled session without rewriting historical evidence.
    public static func forOfflineSync(_ records: [Self], ownerID: String?) -> [Self] {
        let intervals = Dictionary(grouping: records, by: \.interval)
        return records.compactMap { record in
            if let owner = record.replayOwnerID, owner != ownerID { return nil }
            guard record.syncStatus == .waiting else { return record }
            // A second answer for the same interval is ambiguous, even after a rejection.
            guard record.belongsTo(ownerID), record.savedSyncStatus == .waiting,
                  intervals[record.interval]?.count == 1,
                  let attempt = record.attempts.last, attempt.id == record.id, attempt.wasCorrect,
                  attempt.assignmentID == record.payload.assignmentID, attempt.subjectID == record.payload.subjectID,
                  attempt.timestamp == record.payload.createdAt else {
                return record.transitioning(to: .needsReview)
            }
            return record
        }
    }

    public func belongsTo(_ ownerID: String?) -> Bool {
        guard let ownerID, !ownerID.isEmpty else { return false }
        return replayOwnerID == ownerID
    }

    public func matches(_ assignment: AssignmentSnapshot) -> Bool {
        assignment.id == interval.assignmentID && assignment.subjectID == interval.subjectID &&
            assignment.subjectType.rawValue == interval.subjectType && assignment.availableAt == interval.availableAt &&
            assignment.srsStage == interval.srsStage && (1...8).contains(assignment.srsStage) &&
            assignment.availableAt != nil && !assignment.hidden && assignment.startedAt != nil &&
            payload.assignmentID == interval.assignmentID && payload.subjectID == interval.subjectID &&
            payload.subjectType == interval.subjectType
    }

    public func transitioning(to status: OfflineReviewSyncStatus, retryAt: Date? = nil) -> Self {
        var result = self
        result.savedSyncStatus = status
        result.retryAt = retryAt
        return result
    }

    public init(
        expected: ReviewSessionSnapshot, pending: PendingReviewSnapshot,
        assignmentRevision: Date? = nil, replayOwnerID: String? = nil
    ) throws {
        guard let attempt = expected.attemptHistory.last,
              let due = pending.originalAvailableAt, let stage = pending.originalSRSStage,
              expected.currentItem?.availableAt == due, expected.currentItem?.srsStage == stage else {
            throw ReviewMutationError.journalMismatch
        }
        id = attempt.id
        self.assignmentRevision = assignmentRevision
        self.replayOwnerID = replayOwnerID
        savedSyncStatus = .waiting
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
