import Foundation

/// A local completion with no transport history. This record is never a POST journal.
public struct OfflineReviewCompletion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let interval: ReviewRecoveryIntervalIdentity
    public let payload: ReviewMutationPayload
    public let attempts: [ReviewAttemptSnapshot]

    public init(expected: ReviewSessionSnapshot, pending: PendingReviewSnapshot) throws {
        guard let attempt = expected.attemptHistory.last,
              let due = pending.originalAvailableAt, let stage = pending.originalSRSStage,
              expected.currentItem?.availableAt == due, expected.currentItem?.srsStage == stage else {
            throw ReviewMutationError.journalMismatch
        }
        id = attempt.id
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
