import Foundation
import WaniKaniCore

public final class MockReviewSessionRepository: ReviewSessionRepositoryProtocol, @unchecked Sendable {
    public var mockAssignments: [AssignmentSnapshot] = []
    public var mockReview: Review?
    public var error: Error?
    public var startReviewSessionError: Error?
    public var submitReviewError: Error?
    public var persistReviewAnswerError: Error?
    public var persistReviewUndoError: Error?
    public var countHalfCompletionsError: Error?
    public var beforeHalfCompletionCount: (@Sendable () async -> Void)?
    public var saveReviewSessionError: Error?
    public var beforeSaveReviewSession: (@Sendable () async -> Void)?
    public var saveReviewMutationError: Error?
    public private(set) var saveReviewMutationAttemptedPhases: [ReviewMutationPhase] = []
    public private(set) var prepareReviewMutationCallCount = 0
    public var clearReviewSessionError: Error?
    public var quarantineStaleReviewWorkError: Error?
    public var beforeQuarantineStaleReviewWork: (@Sendable () async -> Void)?
    public var reviewQuarantines: [ReviewRecoveryQuarantine] = []
    public var companionAddedAt: [String: Date] = [:]
    public private(set) var quarantineStaleReviewWorkRequests: [ReviewRecoveryQuarantineRequest] = []
    public private(set) var fetchReviewQuarantinesCallCount = 0
    public var terminateAfterAcceptedFinalization = false
    public var terminateBeforeReviewTransport = false
    public var pendingReviews: [Int: PendingReviewSnapshot] = [:]
    public var studyMaterials: [Int: StudyMaterialSnapshot] = [:]
    public var activeQueueItems: [String: ActiveQueueItemSnapshot] = [:]  // keyed by "\(assignmentID)-\(questionType)"
    public var reviewMutations: [Int: ReviewMutationSnapshot] = [:]
    public var reviewSessionSnapshot: ReviewSessionSnapshot?
    public var mutationSubmissionResults: [ReviewMutationSubmissionResult] = []
    public var mutationReconciliationResults: [ReviewMutationReconciliationResult] = []
    public var submitReviewCalls: [(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date?
    )] = []
    public var startReviewSessionAttemptCount = 0
    public var startReviewSessionCallCount = 0
    public var persistReviewAnswerAttemptCount = 0
    public var persistReviewUndoAttemptCount = 0
    public var acceptedMutationPersistenceFailuresBeforeSuccess = 0
    public private(set) var acceptedMutationPersistenceAttemptCount = 0
    public private(set) var acceptedMutationFinalizationAttemptCount = 0
    public var startReviewSessionDelayNanoseconds: UInt64 = 0
    public var offlineCompletions: [OfflineReviewCompletion] = []
    public var allowsFreshOfflineReview = false

    public func fetchDeferredReviewCutoffs() async throws -> [Int: Date] {
        ReviewRecoveryQuarantine.deferredCutoffs(in: reviewQuarantines)
    }

    public func fetchOfflineReviewCompletions() async throws -> [OfflineReviewCompletion] {
        offlineCompletions
    }

    public func allowFreshReview(afterUnconfirmedOfflineReview id: UUID) async throws -> Bool {
        guard allowsFreshOfflineReview,
              let index = offlineCompletions.firstIndex(where: { $0.id == id && $0.syncStatus == .unconfirmed }) else {
            return false
        }
        offlineCompletions[index] = offlineCompletions[index].transitioning(to: .unconfirmedReviewAvailable)
        return true
    }

    public func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion {
        guard reviewSessionSnapshot == expected, pendingReviews[pending.assignmentID] == pending,
              reviewMutations[pending.assignmentID] == nil else { throw ReviewMutationError.journalMismatch }
        try expected.validateLocalFeedbackRecovery(pending: pending, mutations: [])
        let completion = try OfflineReviewCompletion(expected: expected, pending: pending)
        offlineCompletions.append(completion)
        pendingReviews[pending.assignmentID] = nil
        reviewSessionSnapshot = successor
        return completion
    }

    public init() {}

    public func startReviewSession() async throws -> [AssignmentSnapshot] {
        startReviewSessionAttemptCount += 1
        if let error = startReviewSessionError ?? error { throw error }
        startReviewSessionCallCount += 1
        if startReviewSessionDelayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: startReviewSessionDelayNanoseconds)
        }
        return mockAssignments
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) async throws -> Review {
        if let error = error { throw error }
        submitReviewCalls.append((
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: nil
        ))
        if let submitReviewError { throw submitReviewError }
        guard let mockReview = mockReview else {
            throw NSError(domain: "MockReviewSessionRepository", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mock review not set"])
        }
        return mockReview
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> Review {
        if let error { throw error }
        submitReviewCalls.append((
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        ))
        if let submitReviewError { throw submitReviewError }
        guard let mockReview else {
            throw NSError(domain: "MockReviewSessionRepository", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mock review not set"])
        }
        return mockReview
    }

    public func fetchPendingReviews() async throws -> [PendingReviewSnapshot] {
        if let error = error { throw error }
        return Array(pendingReviews.values)
    }

    public func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        if let error = error { throw error }
        pendingReviews[pending.assignmentID] = pending
    }

    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws {
        persistReviewAnswerAttemptCount += 1
        if let error = error ?? persistReviewAnswerError { throw error }

        var nextPendingReviews = pendingReviews
        var nextActiveQueueItems = activeQueueItems
        nextPendingReviews[pendingReview.assignmentID] = pendingReview
        for item in activeQueueUpserts {
            nextActiveQueueItems["\(item.assignmentID)-\(item.questionType)"] = item
        }
        for item in activeQueueDeletes {
            nextActiveQueueItems.removeValue(forKey: "\(item.assignmentID)-\(item.questionType)")
        }
        pendingReviews = nextPendingReviews
        activeQueueItems = nextActiveQueueItems
    }

    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        persistReviewAnswerAttemptCount += 1
        if let error = error ?? persistReviewAnswerError { throw error }

        var nextPendingReviews = pendingReviews
        var nextActiveQueueItems = activeQueueItems
        nextPendingReviews[pendingReview.assignmentID] = pendingReview
        for item in activeQueueUpserts {
            nextActiveQueueItems["\(item.assignmentID)-\(item.questionType)"] = item
        }
        for item in activeQueueDeletes {
            nextActiveQueueItems.removeValue(forKey: "\(item.assignmentID)-\(item.questionType)")
        }
        pendingReviews = nextPendingReviews
        activeQueueItems = nextActiveQueueItems
        if let sessionSnapshot {
            reviewSessionSnapshot = sessionSnapshot
        }
    }

    public func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        persistReviewUndoAttemptCount += 1
        if let error = error ?? persistReviewUndoError { throw error }

        var nextPendingReviews = pendingReviews
        var nextActiveQueueItems = activeQueueItems
        var nextReviewMutations = reviewMutations
        if let preparedMutationToDelete {
            guard preparedMutationToDelete.phase == .prepared else {
                throw ReviewMutationError.postForbidden(preparedMutationToDelete.phase)
            }
            guard nextReviewMutations[preparedMutationToDelete.payload.assignmentID] == preparedMutationToDelete else {
                throw ReviewMutationError.journalMismatch
            }
            nextReviewMutations.removeValue(forKey: preparedMutationToDelete.payload.assignmentID)
        }
        switch pendingProgress {
        case .upsert(let pendingReview):
            nextPendingReviews[pendingReview.assignmentID] = pendingReview
        case .delete(let assignmentID):
            nextPendingReviews.removeValue(forKey: assignmentID)
        }
        for item in activeQueueUpserts {
            nextActiveQueueItems["\(item.assignmentID)-\(item.questionType)"] = item
        }
        for item in activeQueueDeletes {
            nextActiveQueueItems.removeValue(forKey: "\(item.assignmentID)-\(item.questionType)")
        }

        pendingReviews = nextPendingReviews
        activeQueueItems = nextActiveQueueItems
        reviewMutations = nextReviewMutations
        reviewSessionSnapshot = sessionSnapshot
    }

    public func deletePendingReview(assignmentId: Int) async throws {
        if let error = error { throw error }
        pendingReviews.removeValue(forKey: assignmentId)
    }

    public func countHalfCompletions() async throws -> Int {
        await beforeHalfCompletionCount?()
        if let countHalfCompletionsError { throw countHalfCompletionsError }
        if let error = error { throw error }
        return pendingReviews.values.filter(\.isHalfComplete).count
    }

    public func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        if let error = error { throw error }
        pendingReviews = pendingReviews.filter { validAssignmentIDs.contains($0.key) }
    }

    public func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        if let error = error { throw error }
        return studyMaterials[subjectID]
    }

    public func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] {
        if let error = error { throw error }
        return Array(activeQueueItems.values)
    }

    public func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        if let error = error { throw error }
        let key = "\(item.assignmentID)-\(item.questionType)"
        activeQueueItems[key] = item
    }

    public func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        if let error = error { throw error }
        activeQueueItems.removeValue(forKey: "\(assignmentID)-\(questionType)")
    }

    public func clearActiveQueue() async throws {
        if let error = error { throw error }
        activeQueueItems.removeAll()
    }

    public func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        if let error = error { throw error }
        activeQueueItems = activeQueueItems.filter { key, _ in
            let parts = key.split(separator: "-", maxSplits: 1)
            guard let idStr = parts.first, let id = Int(idStr) else { return false }
            return validAssignmentIDs.contains(id)
        }
    }

    public func prepareReviewMutation(
        _ payload: ReviewMutationPayload
    ) async throws -> ReviewMutationSnapshot {
        prepareReviewMutationCallCount += 1
        if let existing = reviewMutations[payload.assignmentID] {
            guard existing.payload == payload else {
                throw ReviewMutationError.postForbidden(existing.phase)
            }
            return existing
        }
        let mutation = ReviewMutationSnapshot.prepared(payload, updatedAt: payload.createdAt)
        reviewMutations[payload.assignmentID] = mutation
        return mutation
    }

    public func submitReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationSubmissionResult {
        guard let durable = reviewMutations[mutation.payload.assignmentID] else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable.payload == mutation.payload, durable.phase == mutation.phase else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .prepared || durable.phase == .retryable else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }
        if terminateBeforeReviewTransport {
            terminateBeforeReviewTransport = false
            throw CancellationError()
        }
        if !mutationSubmissionResults.isEmpty {
            submitReviewCalls.append((
                assignmentId: durable.payload.assignmentID,
                incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                createdAt: durable.payload.createdAt
            ))
            let result = mutationSubmissionResults.removeFirst()
            switch result {
            case .accepted(let saved):
                guard saved.payload == durable.payload,
                      saved.phase == .accepted,
                      let acceptedResult = saved.acceptedResult,
                      acceptedResult.isCoherent(with: durable.payload) else {
                    let uncertain = durable.transitioning(
                        to: .reconciliationRequired,
                        statusMessage: "Fixture accepted resources did not match the frozen Review request.",
                        updatedAt: durable.updatedAt
                    )
                    reviewMutations[durable.payload.assignmentID] = uncertain
                    return .reconciliationRequired(uncertain)
                }
                try? persistMutationForTesting(saved)
            case .retryable(let saved), .reconciliationRequired(let saved):
                reviewMutations[saved.payload.assignmentID] = saved
            }
            return result
        }

        let outbound = durable.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Waiting for Review response",
            updatedAt: durable.updatedAt
        )
        reviewMutations[durable.payload.assignmentID] = outbound
        do {
            let review = try await submitReview(
                assignmentId: durable.payload.assignmentID,
                incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                createdAt: durable.payload.createdAt
            )
            let acceptedResult = ReviewMutationAcceptedResult(
                review: review,
                updatedAssignment: nil
            )
            guard acceptedResult.isCoherent(with: durable.payload) else {
                let uncertain = outbound.transitioning(
                    to: .reconciliationRequired,
                    statusMessage: "Fixture accepted resources did not match the frozen Review request.",
                    updatedAt: durable.updatedAt
                )
                reviewMutations[durable.payload.assignmentID] = uncertain
                return .reconciliationRequired(uncertain)
            }
            let accepted = outbound.transitioning(
                to: .accepted,
                acceptedResult: acceptedResult,
                updatedAt: durable.updatedAt
            )
            try? persistMutationForTesting(accepted)
            return .accepted(accepted)
        } catch {
            if case let NetworkError.rateLimited(seconds) = error {
                let retryable = outbound.transitioning(
                    to: .retryable,
                    statusMessage: error.localizedDescription,
                    retryAvailableAt: durable.updatedAt.addingTimeInterval(TimeInterval(max(1, seconds))),
                    updatedAt: durable.updatedAt
                )
                reviewMutations[durable.payload.assignmentID] = retryable
                return .retryable(retryable)
            }
            let ambiguous = outbound.transitioning(
                to: .reconciliationRequired,
                statusMessage: error.localizedDescription,
                retryAvailableAt: nil,
                updatedAt: durable.updatedAt
            )
            reviewMutations[durable.payload.assignmentID] = ambiguous
            return .reconciliationRequired(ambiguous)
        }
    }

    public func reconcileReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationReconciliationResult {
        guard let durable = reviewMutations[mutation.payload.assignmentID] else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .reconciliationRequired else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }
        guard !mutationReconciliationResults.isEmpty else {
            let unknown = durable.transitioning(
                to: .reconciliationRequired,
                statusMessage: "Review status unavailable",
                updatedAt: durable.updatedAt
            )
            reviewMutations[mutation.payload.assignmentID] = unknown
            return .unknown(unknown)
        }
        let result = mutationReconciliationResults.removeFirst()
        switch result {
        case .accepted(let saved):
            guard saved.payload == durable.payload,
                  saved.phase == .accepted,
                  let acceptedResult = saved.acceptedResult,
                  acceptedResult.isCoherent(with: durable.payload) else {
                return .unknown(durable)
            }
            reviewMutations[saved.payload.assignmentID] = saved
        case .notAccepted(let saved), .unknown(let saved):
            reviewMutations[saved.payload.assignmentID] = saved
        }
        return result
    }

    public func finalizeAcceptedReviewMutation(_ mutation: ReviewMutationSnapshot) async throws {
        try await finalizeAcceptedReviewMutation(mutation, sessionSnapshot: nil)
    }

    public func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try await finalizeAcceptedReviewMutation(
            mutation,
            sessionSnapshot: Optional(sessionSnapshot)
        )
    }

    private func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        acceptedMutationFinalizationAttemptCount += 1
        guard mutation.phase == .accepted else {
            throw ReviewMutationError.postForbidden(mutation.phase)
        }
        guard let durable = reviewMutations[mutation.payload.assignmentID] else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        pendingReviews.removeValue(forKey: mutation.payload.assignmentID)
        reviewMutations.removeValue(forKey: mutation.payload.assignmentID)
        if let sessionSnapshot {
            reviewSessionSnapshot = sessionSnapshot
        }
        if terminateAfterAcceptedFinalization {
            terminateAfterAcceptedFinalization = false
            throw CancellationError()
        }
    }

    public func fetchReviewMutation(assignmentID: Int) async throws -> ReviewMutationSnapshot? {
        reviewMutations[assignmentID]
    }

    public func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] {
        Array(reviewMutations.values)
    }

    public func saveReviewMutation(_ snapshot: ReviewMutationSnapshot) async throws {
        saveReviewMutationAttemptedPhases.append(snapshot.phase)
        if let saveReviewMutationError { throw saveReviewMutationError }
        try persistMutationForTesting(snapshot)
    }

    public func fetchReviewSession() async throws -> ReviewSessionSnapshot? {
        reviewSessionSnapshot
    }

    public func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        await beforeSaveReviewSession?()
        if let saveReviewSessionError { throw saveReviewSessionError }
        reviewSessionSnapshot = snapshot
    }

    public func clearReviewSession() async throws {
        if let clearReviewSessionError { throw clearReviewSessionError }
        reviewSessionSnapshot = nil
    }

    public func quarantineStaleReviewWork(_ request: ReviewRecoveryQuarantineRequest) async throws {
        try Task.checkCancellation()
        quarantineStaleReviewWorkRequests.append(request)
        await beforeQuarantineStaleReviewWork?()
        try Task.checkCancellation()
        if let error = error ?? quarantineStaleReviewWorkError { throw error }
        try request.validateDurableEvidence(
            session: reviewSessionSnapshot, pendingReviews: Array(pendingReviews.values),
            mutations: Array(reviewMutations.values), activeQueue: Array(activeQueueItems.values)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let original = try reviewSessionSnapshot.map {
            ReviewRecoverySessionEvidence(
                version: $0.version, snapshotData: try encoder.encode($0), updatedAt: $0.savedAt
            )
        }
        let archive = try ReviewRecoveryQuarantine(
            request: request, originalSession: original,
            pendingReviews: pendingReviews.values.map(ReviewRecoveryPendingEvidence.init),
            mutations: reviewMutations.values.map {
                ReviewRecoveryMutationEvidence(
                    assignmentID: $0.payload.assignmentID, version: $0.version,
                    payloadData: try encoder.encode($0.payload), phase: $0.phase.rawValue,
                    acceptedResultData: try $0.acceptedResult.map { try encoder.encode($0) },
                    statusMessage: $0.statusMessage, retryAvailableAt: $0.retryAvailableAt, updatedAt: $0.updatedAt
                )
            },
            companionQueue: activeQueueItems.map { key, item in
                ReviewRecoveryCompanionEvidence(
                    id: key, assignmentID: item.assignmentID, subjectID: item.subjectID,
                    subjectType: item.subjectType, questionType: item.questionType,
                    addedAt: companionAddedAt[key] ?? .distantPast
                )
            }
        )
        let selected = request.selectedAssignmentIDs
        // All fallible work completes before publishing any in-memory change.
        let nextPending = pendingReviews.filter { !selected.contains($0.key) }
        var nextMutations = reviewMutations.filter { !selected.contains($0.key) }
        if let retained = request.retainedPretransportMutation {
            nextMutations[retained.payload.assignmentID] = retained
        }
        let nextActive = activeQueueItems.filter { !selected.contains($0.value.assignmentID) }
        pendingReviews = nextPending
        reviewMutations = nextMutations
        activeQueueItems = nextActive
        companionAddedAt = companionAddedAt.filter { nextActive[$0.key] != nil }
        reviewSessionSnapshot = request.successorSession
        reviewQuarantines.append(archive)
    }

    public func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine] {
        fetchReviewQuarantinesCallCount += 1
        if let error { throw error }
        return reviewQuarantines
    }

    private func persistMutationForTesting(_ snapshot: ReviewMutationSnapshot) throws {
        if snapshot.phase == .accepted,
           snapshot.acceptedResult?.isCoherent(with: snapshot.payload) != true {
            throw ReviewMutationError.journalMismatch
        }
        if snapshot.phase == .accepted,
           acceptedMutationPersistenceAttemptCount < acceptedMutationPersistenceFailuresBeforeSuccess {
            acceptedMutationPersistenceAttemptCount += 1
            throw NSError(
                domain: "MockReviewSessionRepository",
                code: 81,
                userInfo: [NSLocalizedDescriptionKey: "Accepted marker storage unavailable."]
            )
        }
        if snapshot.phase == .accepted {
            acceptedMutationPersistenceAttemptCount += 1
        }
        reviewMutations[snapshot.payload.assignmentID] = snapshot
    }
}

public actor MockStudySettingsRepository: SettingsRepositoryProtocol {
    public var settings: StudySettingsSnapshot

    public init(settings: StudySettingsSnapshot) {
        self.settings = settings
    }

    public func loadStudySettings() async -> StudySettingsSnapshot {
        settings
    }

    public func saveStudySettings(_ settings: StudySettingsSnapshot) async {
        self.settings = settings
    }
}

public final class MockSubjectDetailRepository: SubjectDetailRepositoryProtocol, @unchecked Sendable {
    public var subjectsByID: [Int: SubjectSnapshot] = [:]
    public var error: Error?
    public var fetchSubjectDetailCalls: [Int] = []

    public init() {}

    public func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        if let error = error { throw error }
        fetchSubjectDetailCalls.append(id)
        return subjectsByID[id]
    }
}

public final class MockSubjectRelationsRepository: SubjectRelationsRepositoryProtocol, @unchecked Sendable {
    public var subjectsByID: [Int: SubjectSnapshot] = [:]
    public var error: Error?
    public var fetchSubjectDetailsCalls: [[Int]] = []
    public var fetchCachedSubjectDetailsCalls: [[Int]] = []
    public var cachedReadError: Error?

    public init() {}

    public func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        if let error = error { throw error }
        fetchSubjectDetailsCalls.append(ids)
        return ids.compactMap { subjectsByID[$0] }
    }

    public func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        fetchCachedSubjectDetailsCalls.append(ids)
        if let error = cachedReadError ?? error { throw error }
        return ids.compactMap { subjectsByID[$0] }
    }
}
