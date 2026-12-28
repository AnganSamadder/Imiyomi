import Foundation

@MainActor
public final class ReviewSessionRepository: ReviewSessionRepositoryProtocol {
    private let assignmentRepository: AssignmentRepositoryProtocol
    private let reviewRepository: ReviewRepositoryProtocol
    private let persistenceManager: PersistenceManager
    private let persistSubmission: (ReviewSubmission) throws -> Void
    private let persistMutation: (ReviewMutationSnapshot) throws -> Void
    private let now: () -> Date
    private let offlineStudyAvailability: OfflineStudyAvailability
    private let isCurrentAccount: @MainActor () -> Bool
    private let sessionEncoder = ReviewSessionEncoder()

    public init(
        assignmentRepository: AssignmentRepositoryProtocol,
        reviewRepository: ReviewRepositoryProtocol,
        persistenceManager: PersistenceManager,
        now: @escaping () -> Date = Date.init,
        offlineStudyAvailability: OfflineStudyAvailability = .production,
        isCurrentAccount: @escaping @MainActor () -> Bool = { true }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewSessionRepository)
        self.assignmentRepository = assignmentRepository
        self.reviewRepository = reviewRepository
        self.persistenceManager = persistenceManager
        self.now = now
        self.offlineStudyAvailability = offlineStudyAvailability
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
        offlineStudyAvailability = .production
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
        try persistenceManager.requireStudyAccess(assignmentIDs: [assignmentId])
        let submission = try await submitOnlineReview(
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

    // Offline sync shares the transport but handles authorization in its own ledger.
    private func submitOnlineReview(
        assignmentId: Int, incorrectMeaningAnswers: Int, incorrectReadingAnswers: Int, createdAt: Date
    ) async throws -> ReviewSubmission {
        do {
            return try await reviewRepository.submitReview(
                assignmentId: assignmentId, incorrectMeaningAnswers: incorrectMeaningAnswers,
                incorrectReadingAnswers: incorrectReadingAnswers, createdAt: createdAt
            )
        } catch where NetworkError.isForbidden(error) {
            throw WaniKaniAccessDenial.submitReview
        }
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
        if offlineStudyAvailability == .enabled { try checkOfflineSyncOwner() }
        try persistenceManager.persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            sessionSnapshot: sessionSnapshot,
            offlineStudyAvailability: offlineStudyAvailability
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
        guard persistenceManager.sendingOfflineAssignmentID != payload.assignmentID else {
            throw ReviewMutationError.postForbidden(.reconciliationRequired)
        }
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
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw CancellationError() }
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

        try persistenceManager.requireStudyAccess(subjectIDs: [durable.payload.subjectID])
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
            submission = try await submitOnlineReview(
                assignmentId: durable.payload.assignmentID,
                incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                createdAt: durable.payload.createdAt
            )
        } catch WaniKaniAccessDenial.submitReview {
            try Task.checkCancellation()
            guard isCurrentAccount() else { throw CancellationError() }
            let persisted = try persistenceManager.fetchReviewMutation(assignmentID: durable.payload.assignmentID)
            guard persisted == outbound else {
                throw ReviewMutationError.journalMismatch
            }
            let denied = outbound.transitioning(
                to: .retryable,
                statusMessage: WaniKaniAccessDenial.submitReview.localizedDescription,
                updatedAt: now()
            )
            try persistMutation(denied)
            return .retryable(denied)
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
        let assignment: Assignment
        do {
            assignment = try await reviewRepository.fetchCurrentAssignment(id: id)
        } catch where NetworkError.isForbidden(error) {
            try Task.checkCancellation()
            guard isCurrentAccount() else { throw CancellationError() }
            throw WaniKaniAccessDenial.checkReview
        }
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
        try checkOfflineSyncOwner()
        let records = try persistenceManager.fetchOfflineReviewCompletions()
        guard !records.isEmpty else { return [] }
        return OfflineReviewCompletion.savedWork(
            records, ownerID: try persistenceManager.offlineReviewOwnerID(), syncEnabled: offlineStudyAvailability == .enabled
        )
    }

    public func syncOfflineReviewBacklog(while canSend: @escaping @MainActor @Sendable () -> Bool) async throws -> Date? {
        guard offlineStudyAvailability == .enabled, canSend(),
              !persistenceManager.isSyncingOfflineBacklog else { return nil }
        persistenceManager.isSyncingOfflineBacklog = true
        defer { persistenceManager.isSyncingOfflineBacklog = false }
        let records = try await fetchOfflineReviewCompletions()
        let queued = records.filter { $0.syncStatus == .waiting }.sorted {
            ($0.payload.createdAt, $0.id.uuidString) < ($1.payload.createdAt, $1.id.uuidString)
        }
        guard let first = queued.first, canSend() else { return nil }
        try checkOfflineSyncOwner(of: first)
        if let deadline = queued.compactMap(\.retryAt).max(), deadline > now() { return deadline }

        let user: User
        do {
            user = try await reviewRepository.fetchCurrentReviewUser()
        } catch NetworkError.rateLimited(let seconds) {
            return try pauseOfflineSync(first, for: seconds)
        }
        try checkOfflineSyncOwner(of: first)
        guard first.belongsTo(user.id) else { throw CancellationError() }
        guard !user.isOnVacation else { return nil }

        for record in queued {
            try checkOfflineSyncOwner(of: record)
            guard canSend() else { break }
            if user.subscription.maxLevelGranted < 60 {
                guard let subject = persistenceManager.fetchSubjectSnapshot(id: record.interval.subjectID),
                      subject.level <= user.subscription.maxLevelGranted else { continue }
            }
            if try hasOnlineReviewWork(record.interval.assignmentID) { continue }
            do {
                if let deadline = try await syncOfflineReview(record, canSend: canSend) { return deadline }
            } catch NetworkError.rateLimited(let seconds) {
                return try pauseOfflineSync(record, for: seconds)
            }
        }
        return nil
    }

    private func checkOfflineSyncOwner(of record: OfflineReviewCompletion? = nil) throws {
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw CancellationError() }
        if let record, !record.belongsTo(try persistenceManager.offlineReviewOwnerID()) {
            throw CancellationError()
        }
    }

    private func pauseOfflineSync(_ record: OfflineReviewCompletion, for seconds: Int) throws -> Date {
        try checkOfflineSyncOwner(of: record)
        let deadline = now().addingTimeInterval(TimeInterval(max(1, seconds)))
        try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: .waiting, retryAt: deadline))
        return deadline
    }

    private func hasOnlineReviewWork(_ id: Int) throws -> Bool {
        try persistenceManager.fetchReviewMutation(assignmentID: id) != nil ||
            persistenceManager.fetchPendingReviewChecked(assignmentID: id) != nil
    }

    private func syncOfflineReview(
        _ record: OfflineReviewCompletion, canSend: @MainActor () -> Bool
    ) async throws -> Date? {
        let id = record.interval.assignmentID
        let assignment: Assignment
        do {
            assignment = try await reviewRepository.fetchCurrentAssignment(id: id)
        } catch let error where offlineSyncHTTPStatus(error) == 404 {
            try checkOfflineSyncOwner(of: record)
            try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: .scheduleChanged))
            return nil
        }
        try checkOfflineSyncOwner(of: record)
        guard assignment.id == id, assignment.data.subjectID == record.interval.subjectID,
              assignment.data.subjectType.rawValue == record.interval.subjectType,
              record.payload.assignmentID == id, record.payload.subjectID == record.interval.subjectID,
              record.payload.subjectType == record.interval.subjectType else {
            try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: .needsReview))
            return nil
        }
        if let cached = try newerCachedAssignment(than: assignment) {
            let status: OfflineReviewSyncStatus = cached.hidden || cached.availableAt != record.interval.availableAt ||
                cached.srsStage != record.interval.srsStage ? .scheduleChanged : .needsReview
            try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: status))
            return nil
        }
        guard let due = assignment.data.availableAt, matchesActiveInterval(assignment, record.interval) else {
            try persistenceManager.updateOfflineReview(
                record, to: record.transitioning(to: .scheduleChanged), observedAssignment: assignment
            )
            return nil
        }
        let payload = record.payload
        let wireTime = ReviewRequestTimestamp.wireDate(from: payload.createdAt)
        guard let revision = record.assignmentRevision, assignment.dataUpdatedAt == revision,
              payload.incorrectMeaningAnswers >= 0, payload.incorrectReadingAnswers >= 0,
              let wireTime, due < wireTime, wireTime < now() else {
            try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: .needsReview))
            return nil
        }
        // There is no suspension between this last local check and marking the send.
        guard canSend(), try !hasOnlineReviewWork(id) else { return nil }
        guard let outbound = try persistenceManager.claimOfflineReview(record) else { return nil }
        persistenceManager.sendingOfflineAssignmentID = id
        defer { persistenceManager.sendingOfflineAssignmentID = nil }

        let receipt: ReviewSubmission
        do {
            receipt = try await reviewRepository.submitReview(
                assignmentId: id, incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: payload.incorrectReadingAnswers, createdAt: payload.createdAt
            )
        } catch {
            try checkOfflineSyncOwner(of: record)
            if case NetworkError.rateLimited(let seconds) = error {
                return try pauseOfflineSync(outbound, for: seconds)
            }
            if (error as? NetworkError) == .unauthorized || offlineSyncHTTPStatus(error) == 403 {
                try persistenceManager.updateOfflineReview(outbound, to: record)
                throw error
            }
            if [404, 409, 422].contains(offlineSyncHTTPStatus(error) ?? 0) {
                try persistenceManager.updateOfflineReview(outbound, to: record.transitioning(to: .needsReview))
                return nil
            }
            if let error = error as? NetworkError, error == .noConnection || error.isServerError { throw error }
            return nil
        }
        try checkOfflineSyncOwner(of: record)
        let accepted = ReviewMutationAcceptedResult(review: receipt.review, updatedAssignment: receipt.updatedAssignment)
        guard accepted.isCoherent(with: payload), receipt.review.data.startingSRSStage == record.interval.srsStage else {
            return nil
        }
        let synced = record.transitioning(to: .synced)
        do {
            try persistenceManager.updateOfflineReview(outbound, to: synced, receipt: receipt)
        } catch {
            // Retry only the local transaction with the already confirmed receipt.
            try persistenceManager.updateOfflineReview(outbound, to: synced, receipt: receipt)
        }
        return nil
    }

    private func matchesActiveInterval(_ assignment: Assignment, _ interval: ReviewRecoveryIntervalIdentity) -> Bool {
        assignment.id == interval.assignmentID && assignment.data.subjectID == interval.subjectID &&
            assignment.data.subjectType.rawValue == interval.subjectType && !assignment.data.hidden &&
            assignment.data.startedAt != nil && (1...8).contains(assignment.data.srsStage) &&
            assignment.data.availableAt != nil && assignment.data.availableAt == interval.availableAt &&
            assignment.data.srsStage == interval.srsStage
    }

    private func newerCachedAssignment(than assignment: Assignment) throws -> PersistentAssignment? {
        guard let cached = try persistenceManager.fetchAssignmentChecked(id: assignment.id),
              let revision = cached.serverRevision,
              assignment.dataUpdatedAt.map({ $0 < revision }) ?? true else { return nil }
        return cached
    }

    public nonisolated func canCheckSavedReview(_ record: OfflineReviewCompletion) -> Bool {
        offlineStudyAvailability == .enabled && record.canCheckUnconfirmedReview()
    }

    public func allowFreshReview(afterUnconfirmedOfflineReview id: UUID) async throws -> Bool {
        guard offlineStudyAvailability == .enabled else { return false }
        try checkOfflineSyncOwner()
        guard let record = try persistenceManager.fetchOfflineReviewCompletion(id: id),
              canCheckSavedReview(record), let revision = record.assignmentRevision,
              record.belongsTo(try persistenceManager.offlineReviewOwnerID()),
              persistenceManager.sendingOfflineAssignmentID != record.interval.assignmentID else { return false }
        let user = try await reviewRepository.fetchCurrentReviewUser()
        try checkOfflineSyncOwner(of: record)
        guard record.belongsTo(user.id), !user.isOnVacation else { return false }
        let assignment: Assignment
        do {
            assignment = try await reviewRepository.fetchCurrentAssignment(id: record.interval.assignmentID)
        } catch let error where offlineSyncHTTPStatus(error) == 404 {
            return false
        }
        try checkOfflineSyncOwner(of: record)
        guard assignment.id == record.interval.assignmentID,
              assignment.data.subjectID == record.interval.subjectID,
              assignment.data.subjectType.rawValue == record.interval.subjectType,
              assignment.dataUpdatedAt != nil, try newerCachedAssignment(than: assignment) == nil else { return false }
        guard assignment.dataUpdatedAt == revision, matchesActiveInterval(assignment, record.interval),
              assignment.data.availableAt.map({ $0 < now() }) == true else {
            try persistenceManager.updateOfflineReview(record, to: record, observedAssignment: assignment)
            return false
        }
        try persistenceManager.updateOfflineReview(record, to: record.transitioning(to: .unconfirmedReviewAvailable),
                                                   observedAssignment: assignment)
        return true
    }

    private func offlineSyncHTTPStatus(_ error: Error) -> Int? {
        guard case NetworkError.unknown(let underlying) = error, (underlying as NSError).domain == "NetworkClient" else {
            return nil
        }
        return (underlying as NSError).code
    }

    public func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion {
        guard offlineStudyAvailability == .enabled else { throw OfflineReferenceError.unavailable }
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw CancellationError() }
        return try persistenceManager.finalizeOfflineReview(pending: pending, expected: expected, successor: successor)
    }

    public func fetchReviewSession() async throws -> ReviewSessionSnapshot? {
        let session = try persistenceManager.fetchReviewSession()
        if let session {
            // Cooldown recovery can serve saved subjects without reading the catalog,
            // even while an earlier answer awaits local completion.
            let access = persistenceManager.subjectAccess
            if let subjects = session.localResourceBundle?.subjects,
               subjects.contains(where: { !access.allows($0.level) }) {
                throw StudyLevelUnavailable()
            }
            var queued = session.unseenQueue.map(\.subjectID) + session.activeQueue.map(\.subjectID)
            if let item = session.currentItem { queued.append(item.subjectID) }
            try persistenceManager.requireStudyAccess(subjectIDs: queued)
        }
        return session
    }

    public func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        var snapshot = snapshot
        if offlineStudyAvailability == .enabled, snapshot.pendingCommitAssignmentID != nil {
            try checkOfflineSyncOwner()
            snapshot = snapshot.retainingOfflineEvidence(from: try persistenceManager.fetchReviewSession())
        }
        let encoded = try await sessionEncoder.encode(snapshot)
        try Task.checkCancellation()
        if offlineStudyAvailability == .enabled { try checkOfflineSyncOwner() }
        try persistenceManager.saveEncodedReviewSession(encoded)
    }

    public func clearReviewSession() async throws {
        try persistenceManager.clearReviewSession()
    }
}
