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

    /// Owner filtering also applies when uploads are disabled. Never rewrite historical evidence.
    public static func savedWork(_ records: [Self], ownerID: String?, syncEnabled: Bool) -> [Self] {
        let visible = records.filter { $0.replayOwnerID == nil || $0.belongsTo(ownerID) }
        guard syncEnabled else { return visible }
        let intervals = Dictionary(grouping: records, by: \.interval)
        return visible.map { record in
            // An unconfirmed send still reserves the interval, even if its evidence rules out a status check.
            guard record.syncStatus == .waiting else { return record }
            // A second answer for the same interval is ambiguous, even after a rejection.
            guard intervals[record.interval]?.count == 1, record.canReplay(for: ownerID) else {
                return record.transitioning(to: .needsReview)
            }
            return record
        }
    }

    func canReplay(for ownerID: String?) -> Bool {
        savedSyncStatus == .waiting && belongsTo(ownerID) &&
            (assignmentRevision.map { $0 <= payload.createdAt } ?? true) && hasConsistentAttemptHistory
    }

    /// Local evidence only. The repository filters by owner and rechecks the live interval on demand.
    public func canCheckUnconfirmedReview(requiresAssignmentRevision: Bool = true) -> Bool {
        guard syncStatus == .unconfirmed, replayOwnerID?.isEmpty == false,
              hasConsistentAttemptHistory else { return false }
        guard let assignmentRevision else { return !requiresAssignmentRevision }
        return assignmentRevision <= payload.createdAt
    }

    private var hasConsistentAttemptHistory: Bool {
        guard payload.assignmentID == interval.assignmentID, payload.subjectID == interval.subjectID,
              payload.subjectType == interval.subjectType, let kind = SubjectType(rawValue: interval.subjectType),
              let last = attempts.last, last.id == id, last.wasCorrect,
              last.timestamp == payload.createdAt else { return false }

        let acceptsReadings = kind == .kanji || kind == .vocabulary
        guard acceptsReadings || payload.incorrectReadingAnswers == 0 else { return false }
        var seen = Set<UUID>()
        var meaningErrors = 0
        var readingErrors = 0
        for attempt in attempts {
            guard seen.insert(attempt.id).inserted, attempt.assignmentID == interval.assignmentID,
                  attempt.subjectID == interval.subjectID, attempt.timestamp <= payload.createdAt,
                  attempt.startingSRSStage == nil, attempt.endingSRSStage == nil else { return false }
            switch attempt.questionType {
            case "Meaning": if !attempt.wasCorrect { meaningErrors += 1 }
            case "Reading" where acceptsReadings: if !attempt.wasCorrect { readingErrors += 1 }
            default: return false
            }
        }
        // A restored session may retain only the last part of the review.
        return meaningErrors <= payload.incorrectMeaningAnswers && readingErrors <= payload.incorrectReadingAnswers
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

/// Captured by the graded-answer transaction. A later cache refresh cannot supply missing evidence.
struct OfflineReviewEvidence: Codable, Hashable, Sendable {
    let attemptID: UUID
    let ownerID: String
    let revision: Date?
    let interval: ReviewRecoveryIntervalIdentity
    let payload: ReviewMutationPayload
}

public extension ReviewSessionSnapshot {
    func recordingOfflineEvidence(
        for pending: PendingReviewSnapshot, ownerID: String, revision: Date?
    ) throws -> Self {
        let answer = try OfflineReviewCompletion(expected: self, pending: pending)
        var result = self
        result.offlineReviewEvidence = OfflineReviewEvidence(
            attemptID: answer.id, ownerID: ownerID, revision: revision, interval: answer.interval, payload: answer.payload
        )
        return result
    }

    /// The view rebuilds its feedback snapshot after grading and on restoration.
    func retainingOfflineEvidence(from previous: Self?) -> Self {
        var result = self
        result.offlineReviewEvidence = nil
        if let evidence = previous?.offlineReviewEvidence, evidence.attemptID == attemptHistory.last?.id,
           pendingCommitAssignmentID == evidence.interval.assignmentID {
            result.offlineReviewEvidence = evidence
        }
        return result
    }

    func offlineCompletion(for pending: PendingReviewSnapshot, ownerID: String?) throws -> OfflineReviewCompletion {
        guard let evidence = offlineReviewEvidence else {
            return try OfflineReviewCompletion(expected: self, pending: pending).transitioning(to: .needsReview)
        }
        guard evidence.ownerID == ownerID else { throw CancellationError() }
        let answer = try OfflineReviewCompletion(
            expected: self, pending: pending, assignmentRevision: evidence.revision, replayOwnerID: evidence.ownerID
        )
        guard answer.id == evidence.attemptID, answer.interval == evidence.interval, answer.payload == evidence.payload else {
            throw ReviewMutationError.journalMismatch
        }
        return answer
    }
}
