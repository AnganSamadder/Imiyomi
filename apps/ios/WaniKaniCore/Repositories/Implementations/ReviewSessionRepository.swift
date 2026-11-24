import Foundation

@MainActor
public final class ReviewSessionRepository: ReviewSessionRepositoryProtocol {
    private let assignmentRepository: AssignmentRepositoryProtocol
    private let reviewRepository: ReviewRepositoryProtocol
    private let persistenceManager: PersistenceManager
    private let persistSubmission: (ReviewSubmission) throws -> Void
    private let persistMutation: (ReviewMutationSnapshot) throws -> Void
    private let now: () -> Date
    private let isCurrentAccount: @MainActor () -> Bool
    private let sessionEncoder = ReviewSessionEncoder()

    public init(
        assignmentRepository: AssignmentRepositoryProtocol,
        reviewRepository: ReviewRepositoryProtocol,
        persistenceManager: PersistenceManager,
        now: @escaping () -> Date = Date.init,
        isCurrentAccount: @escaping @MainActor () -> Bool = { true }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewSessionRepository)
        self.assignmentRepository = assignmentRepository
        self.reviewRepository = reviewRepository
        self.persistenceManager = persistenceManager
        self.now = now
        self.isCurrentAccount = isCurrentAccount
        persistSubmission = { submission in
            persistenceManager.saveAssignments([submission.updatedAssignment])
            try persistenceManager.saveSubmittedReview(submission.review)
        }
        persistMutation = persistenceManager.saveReviewMutation
    }

    init(
        assignmentRepository: AssignmentRepositoryProtocol,
        reviewRepository: ReviewRepositoryProtocol,
        persistenceManager: PersistenceManager,
        persistSubmission: @escaping (ReviewSubmission) throws -> Void,
        persistMutation: ((ReviewMutationSnapshot) throws -> Void)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewSessionRepository)
        self.assignmentRepository = assignmentRepository
        self.reviewRepository = reviewRepository
        self.persistenceManager = persistenceManager
        self.persistSubmission = persistSubmission
        self.persistMutation = persistMutation ?? persistenceManager.saveReviewMutation
        self.now = now
        isCurrentAccount = { true }
    }

    public func startReviewSession() async throws -> [AssignmentSnapshot] {
        let assignments = try await assignmentRepository.fetchAssignments(availableBefore: Date())
        return assignments
            .filter { !$0.hidden && $0.isAvailableForReview }
            .sorted { lhs, rhs in
                let lhsDate = lhs.availableAt ?? .distantPast
                let rhsDate = rhs.availableAt ?? .distantPast
                if lhsDate == rhsDate {
                    return lhs.id < rhs.id
                }
                return lhsDate < rhsDate
            }
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) async throws -> Review {
        guard let pending = persistenceManager.fetchPendingReview(assignmentID: assignmentId),
              pending.isComplete else {
            throw ReviewSubmissionTimestampError.missingCompletionTime
        }
        return try await submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: pending.updatedAt
        )
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> Review {
        let submission = try await reviewRepository.submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        )
        do {
            try persistSubmission(submission)
        } catch {
            // The server has already accepted this mutation. Reporting a failure
            // would leave the pending row retryable and could submit it twice.
            SmartLogger.shared.error(
                "Remote review succeeded, but its local activity journal could not be saved; the review will not be resubmitted."
            )
        }
        return submission.review
    }

    public func fetchPendingReviews() async throws -> [PendingReviewSnapshot] {
        try persistenceManager.fetchPendingReviewsChecked()
    }

    public func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        try persistenceManager.upsertPendingReview(pending)
    }

    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws {
        try persistenceManager.persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes
        )
    }

    public func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try persistenceManager.persistReviewUndo(
            pendingProgress: pendingProgress,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            preparedMutationToDelete: preparedMutationToDelete,
            sessionSnapshot: sessionSnapshot
        )
    }

    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        try persistenceManager.persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            sessionSnapshot: sessionSnapshot
        )
    }

    public func deletePendingReview(assignmentId: Int) async throws {
        try persistenceManager.deletePendingReview(assignmentID: assignmentId)
    }

    public func countHalfCompletions() async throws -> Int {
        try persistenceManager.countHalfCompletionsChecked()
    }

    public func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        try persistenceManager.prunePendingReviews(validAssignmentIDs: validAssignmentIDs)
    }

    public func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        persistenceManager.fetchStudyMaterial(subjectID: subjectID)
    }

    public func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] {
        try persistenceManager.fetchActiveQueueItemsChecked()
    }

    public func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        try persistenceManager.upsertActiveQueueItem(
            assignmentID: item.assignmentID,
            subjectID: item.subjectID,
            subjectType: item.subjectType,
            questionType: item.questionType
        )
    }

    public func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        try persistenceManager.deleteActiveQueueItem(assignmentID: assignmentID, questionType: questionType)
    }

    public func clearActiveQueue() async throws {
        try persistenceManager.clearActiveQueue()
    }

    public func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        try persistenceManager.pruneActiveQueue(validAssignmentIDs: validAssignmentIDs)
    }

    public func prepareReviewMutation(
        _ payload: ReviewMutationPayload
    ) async throws -> ReviewMutationSnapshot {
        if let existing = try persistenceManager.fetchReviewMutation(
            assignmentID: payload.assignmentID
        ) {
            guard existing.payload == payload else {
                throw ReviewMutationError.postForbidden(existing.phase)
            }
            return existing
        }
        let mutation = ReviewMutationSnapshot.prepared(payload, updatedAt: now())
        try persistMutation(mutation)
        return mutation
    }

    public func submitReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationSubmissionResult {
        guard mutation.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(mutation.version)
        }
        guard let durable = try persistenceManager.fetchReviewMutation(
            assignmentID: mutation.payload.assignmentID
        ) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable.payload == mutation.payload, durable.phase == mutation.phase else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .prepared || durable.phase == .retryable else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }
        let currentDate = now()
        if let retryAvailableAt = durable.retryAvailableAt, retryAvailableAt > currentDate {
            throw NetworkError.rateLimited(
                retryAfter: max(1, Int(ceil(retryAvailableAt.timeIntervalSince(currentDate))))
            )
        }

        // This non-POSTable phase is committed before transport. Cancellation or
        // process death after this save can only lead to a read/status check.
        var outbound = durable.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Waiting to confirm whether WaniKani accepted this review.",
            updatedAt: now()
        )
        try persistMutation(outbound)

        let submission: ReviewSubmission
        do {
            submission = try await reviewRepository.submitReview(
                assignmentId: durable.payload.assignmentID,
                incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                createdAt: durable.payload.createdAt
            )
        } catch {
            if case let NetworkError.rateLimited(seconds) = error {
                let retryable = outbound.transitioning(
                    to: .retryable,
                    statusMessage: error.localizedDescription,
                    retryAvailableAt: now().addingTimeInterval(TimeInterval(max(1, seconds))),
                    updatedAt: now()
                )
                try persistMutation(retryable)
                return .retryable(retryable)
            }
            outbound = outbound.transitioning(
                to: .reconciliationRequired,
                statusMessage: error.localizedDescription,
                retryAvailableAt: nil,
                updatedAt: now()
            )
            try persistMutation(outbound)
            return .reconciliationRequired(outbound)
        }

        let acceptedResult = ReviewMutationAcceptedResult(
            review: submission.review,
            updatedAssignment: submission.updatedAssignment
        )
        guard acceptedResult.isCoherent(with: durable.payload) else {
            let uncertain = outbound.transitioning(
                to: .reconciliationRequired,
                statusMessage: "WaniKani returned Review resources that did not match the frozen request. The review will not be sent again.",
                updatedAt: now()
            )
            do {
                try persistMutation(uncertain)
                return .reconciliationRequired(uncertain)
            } catch {
                // `outbound` was committed before transport and remains the
                // durable non-POSTable authority if this status refinement fails.
                return .reconciliationRequired(outbound)
            }
        }
        let accepted = outbound.transitioning(
            to: .accepted,
            acceptedResult: acceptedResult,
            statusMessage: nil,
            updatedAt: now()
        )
        // A failed local marker write must not downgrade an authoritative
        // response or make the payload POSTable. The in-memory accepted result
        // can retry only local journaling/finalization while this process lives;
        // the durable pre-POST marker remains conservative after process death.
        try? persistMutation(accepted)
        return .accepted(accepted)
    }

    public func reconcileReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationReconciliationResult {
        guard mutation.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(mutation.version)
        }
        guard let durable = try persistenceManager.fetchReviewMutation(
            assignmentID: mutation.payload.assignmentID
        ) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .reconciliationRequired else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }

        guard isCurrentAccount() else { throw CancellationError() }
        let id = durable.payload.assignmentID
        let originalCache = persistenceManager.fetchAssignmentSnapshot(id: id)
        let assignment = try await reviewRepository.fetchCurrentAssignment(id: id)
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw CancellationError() }
        guard try persistenceManager.fetchReviewMutation(assignmentID: id) == durable,
              assignment.id == id, assignment.data.subjectID == durable.payload.subjectID,
              assignment.data.subjectType.rawValue == durable.payload.subjectType else {
            throw ReviewMutationError.journalMismatch
        }
        let pending = persistenceManager.fetchPendingReview(assignmentID: id)
        let message: String
        if assignment.data.hidden || assignment.data.availableAt == nil ||
            (pending?.originalAvailableAt.map { $0 != assignment.data.availableAt } ?? false) ||
            (pending?.originalSRSStage.map { $0 != assignment.data.srsStage } ?? false) {
            message = "WaniKani’s schedule has changed. This answer’s submission couldn’t be confirmed."
        } else {
            message = "WaniKani couldn’t confirm this answer. You can continue with your other reviews."
        }
        if persistenceManager.fetchAssignmentSnapshot(id: id) == originalCache {
            try persistenceManager.saveAssignmentsOrThrow([assignment])
        }
        // A current assignment is useful for scheduling, never proof of this POST.
        let unknown = durable.transitioning(
            to: .reconciliationRequired,
            statusMessage: message,
            retryAvailableAt: nil,
            updatedAt: now()
        )
        try persistMutation(unknown)
        return .unknown(unknown)
    }

    public func finalizeAcceptedReviewMutation(_ mutation: ReviewMutationSnapshot) async throws {
        try persistenceManager.finalizeAcceptedReviewMutation(mutation)
    }

    public func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try persistenceManager.finalizeAcceptedReviewMutation(
            mutation,
            sessionSnapshot: sessionSnapshot
        )
    }

    public func fetchReviewMutation(
        assignmentID: Int
    ) async throws -> ReviewMutationSnapshot? {
        try persistenceManager.fetchReviewMutation(assignmentID: assignmentID)
    }

    public func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] {
        try persistenceManager.fetchReviewMutations()
    }

    public func saveReviewMutation(_ snapshot: ReviewMutationSnapshot) async throws {
        if snapshot.phase == .accepted,
           snapshot.acceptedResult?.isCoherent(with: snapshot.payload) != true {
            throw ReviewMutationError.journalMismatch
        }
        try persistMutation(snapshot)
    }

    public func quarantineStaleReviewWork(_ request: ReviewRecoveryQuarantineRequest) async throws {
        try Task.checkCancellation()
        try persistenceManager.quarantineStaleReviewWork(request)
    }

    public func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine] {
        try persistenceManager.fetchReviewQuarantines()
    }

    public func fetchDeferredReviewCutoffs() async throws -> [Int: Date] {
        try persistenceManager.fetchDeferredReviewCutoffs()
    }

    public func fetchOfflineReviewCompletions() async throws -> [OfflineReviewCompletion] {
        try persistenceManager.fetchOfflineReviewCompletions()
    }

    public func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion {
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw CancellationError() }
        return try persistenceManager.finalizeOfflineReview(pending: pending, expected: expected, successor: successor)
    }

    public func fetchReviewSession() async throws -> ReviewSessionSnapshot? {
        try persistenceManager.fetchReviewSession()
    }

    public func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        let encoded = try await sessionEncoder.encode(snapshot)
        try Task.checkCancellation()
        try persistenceManager.saveEncodedReviewSession(encoded)
    }

    public func clearReviewSession() async throws {
        try persistenceManager.clearReviewSession()
    }
}
