import Foundation
import WaniKaniCore

/// One sample visit owns its queue progress, feedback and submission journal.
@MainActor
final class SampleReviewRepository: ReviewSessionRepositoryProtocol {
    private let store: SampleAccountStore
    private var pending: [Int: PendingReviewSnapshot] = [:]
    private var activeQueue: [ActiveQueueItemSnapshot] = []
    private var session: ReviewSessionSnapshot?
    private var mutation: ReviewMutationSnapshot?

    init(store: SampleAccountStore) {
        self.store = store
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        store.reviewAssignments
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try await store.fetchStudyMaterial(subjectID: subjectID)
    }

    func fetchReviewSession() async throws -> ReviewSessionSnapshot? { session }
    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws { session = snapshot }
    func clearReviewSession() async throws { session = nil }
    func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine] { [] }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { Array(pending.values) }

    func countHalfCompletions() async throws -> Int {
        pending.values.filter(\.isHalfComplete).count
    }

    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        self.pending[pending.assignmentID] = pending
    }

    func deletePendingReview(assignmentId: Int) async throws {
        pending[assignmentId] = nil
    }

    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        pending = pending.filter { validAssignmentIDs.contains($0.key) }
    }

    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { activeQueue }

    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        updateQueue(upserts: [item], deletes: [])
    }

    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        removePrompt(assignmentID: assignmentID, questionType: questionType)
    }

    private func removePrompt(assignmentID: Int, questionType: String) {
        activeQueue.removeAll { $0.assignmentID == assignmentID && $0.questionType == questionType }
    }

    func clearActiveQueue() async throws { activeQueue.removeAll() }

    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        activeQueue.removeAll { !validAssignmentIDs.contains($0.assignmentID) }
    }

    private func updateQueue(upserts: [ActiveQueueItemSnapshot], deletes: [ActiveQueueItemSnapshot]) {
        for item in upserts {
            removePrompt(assignmentID: item.assignmentID, questionType: item.questionType)
            activeQueue.append(item)
        }
        for item in deletes {
            removePrompt(assignmentID: item.assignmentID, questionType: item.questionType)
        }
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        try Task.checkCancellation()
        guard mutation == nil, let sessionSnapshot,
              sessionSnapshot.currentItem?.assignmentID == pendingReview.assignmentID else {
            throw ReviewMutationError.journalMismatch
        }
        pending[pendingReview.assignmentID] = pendingReview
        updateQueue(upserts: activeQueueUpserts, deletes: activeQueueDeletes)
        session = sessionSnapshot
    }

    func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try Task.checkCancellation()
        guard mutation == preparedMutationToDelete, mutation == nil || mutation?.phase == .prepared else {
            throw ReviewMutationError.journalMismatch
        }
        switch pendingProgress {
        case .upsert(let previous): pending[previous.assignmentID] = previous
        case .delete(let assignmentID): pending[assignmentID] = nil
        }
        updateQueue(upserts: activeQueueUpserts, deletes: activeQueueDeletes)
        mutation = nil
        session = sessionSnapshot
    }

    func fetchReviewMutation(assignmentID: Int) async throws -> ReviewMutationSnapshot? {
        mutation?.payload.assignmentID == assignmentID ? mutation : nil
    }

    func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] {
        mutation.map { [$0] } ?? []
    }

    private func completion(
        for payload: ReviewMutationPayload
    ) throws -> (progress: PendingReviewSnapshot, assignment: AssignmentSnapshot) {
        guard let progress = pending[payload.assignmentID], progress.isComplete,
              progress.subjectID == payload.subjectID, progress.subjectType == payload.subjectType,
              progress.incorrectMeaningAnswers == payload.incorrectMeaningAnswers,
              progress.incorrectReadingAnswers == payload.incorrectReadingAnswers,
              progress.updatedAt == payload.createdAt,
              let assignment = store.reviewAssignments.first(where: { $0.id == payload.assignmentID }),
              assignment.subjectID == payload.subjectID, assignment.subjectType.rawValue == payload.subjectType,
              assignment.availableAt == progress.originalAvailableAt,
              assignment.srsStage == progress.originalSRSStage else {
            throw ReviewMutationError.journalMismatch
        }
        return (progress, assignment)
    }

    func prepareReviewMutation(_ payload: ReviewMutationPayload) async throws -> ReviewMutationSnapshot {
        try Task.checkCancellation()
        let progress = try completion(for: payload).progress
        if let mutation {
            guard mutation.payload == payload else { throw ReviewMutationError.journalMismatch }
            return mutation
        }
        guard let session else { throw ReviewMutationError.journalMismatch }
        try session.validateLocalFeedbackRecovery(pending: progress, mutations: [])
        let prepared = ReviewMutationSnapshot.prepared(payload, updatedAt: Date())
        mutation = prepared
        return prepared
    }

    func submitReviewMutation(_ mutation: ReviewMutationSnapshot) async throws -> ReviewMutationSubmissionResult {
        try Task.checkCancellation()
        guard mutation == self.mutation, mutation.phase == .prepared else {
            throw ReviewMutationError.journalMismatch
        }
        let payload = mutation.payload
        let assignment = try completion(for: payload).assignment
        // The next interval exists only for this visit to the sample.
        let perfect = payload.incorrectMeaningAnswers == 0 && payload.incorrectReadingAnswers == 0
        let review = Review(
            id: assignment.id, object: "review", url: "", dataUpdatedAt: payload.createdAt,
            data: ReviewData(
                createdAt: payload.createdAt, assignmentID: assignment.id, subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1, startingSRSStage: assignment.srsStage,
                endingSRSStage: perfect ? min(9, assignment.srsStage + 1) : assignment.srsStage,
                incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: payload.incorrectReadingAnswers
            )
        )
        let result = ReviewMutationAcceptedResult(review: review, updatedAssignment: nil)
        guard result.isCoherent(with: payload) else { throw ReviewMutationError.journalMismatch }
        let accepted = mutation.transitioning(to: .accepted, acceptedResult: result, updatedAt: Date())
        self.mutation = accepted
        return .accepted(accepted)
    }

    func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot, sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try Task.checkCancellation()
        let payload = mutation.payload
        guard mutation == self.mutation, mutation.phase == .accepted,
              let result = mutation.acceptedResult, result.isCoherent(with: payload),
              let last = sessionSnapshot.attemptHistory.last,
              last.assignmentID == payload.assignmentID, last.subjectID == payload.subjectID,
              last.timestamp == payload.createdAt, last.endingSRSStage == result.review.data.endingSRSStage,
              sessionSnapshot.pendingCommitAssignmentID == nil,
              sessionSnapshot.undo == nil, !sessionSnapshot.canUndo else {
            throw ReviewMutationError.journalMismatch
        }
        _ = try completion(for: payload)
        try store.finishReview(result.review.data)
        pending[payload.assignmentID] = nil
        activeQueue.removeAll { $0.assignmentID == payload.assignmentID }
        self.mutation = nil
        session = sessionSnapshot
    }

    // The sample supports only the view model's journaled, local completion path.
    func submitReview(
        assignmentId: Int, incorrectMeaningAnswers: Int, incorrectReadingAnswers: Int
    ) async throws -> Review {
        throw ReviewMutationError.journalUnsupported
    }
}
