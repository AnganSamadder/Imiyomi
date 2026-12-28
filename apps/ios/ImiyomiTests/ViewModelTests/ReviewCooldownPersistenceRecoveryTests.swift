import XCTest
import WaniKaniCore
@testable import WaniKani

extension ReviewCooldownIntervalRecoveryTests {
    func test_localFinalizationFailureKeepsCooldownInFallbackSnapshotAndRelaunch() async throws {
        try await assertFinalizationFailureKeepsDeadline(
            NSError(domain: "SyntheticFinalizationStorage", code: 1)
        )
    }

    func test_shorterRateLimitDuringLocalFinalizationCannotShortenOriginalCooldown() async throws {
        try await assertFinalizationFailureKeepsDeadline(NetworkError.rateLimited(retryAfter: 5))
    }

    private func assertFinalizationFailureKeepsDeadline(_ error: Error) async throws {
        var clock = answeredAt
        let context = try await acceptedCooldownContext(wrapUp: false, now: { clock })
        let repository = FailOnceAcceptedFinalizationRepository(backing: context.repository, error: error)
        let restored = context.makeViewModel(now: { clock }, repository: repository)
        await restored.load()
        let requestsBefore = context.repository.startReviewSessionAttemptCount
        let pendingBefore = context.repository.pendingReviews
        let mutationsBefore = context.repository.reviewMutations
        clock = answeredAt.addingTimeInterval(1)

        await restored.retrySubmission()

        let attempts = await repository.finalizationAttempts
        XCTAssertEqual(attempts, 1)
        let fallback = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        XCTAssertEqual(fallback.retryAvailableAt, answeredAt.addingTimeInterval(30))
        XCTAssertEqual(fallback.pendingCommitAssignmentID, context.first.id)
        XCTAssertEqual(context.repository.pendingReviews, pendingBefore)
        XCTAssertEqual(context.repository.reviewMutations, mutationsBefore)
        clock = answeredAt.addingTimeInterval(29)
        let relaunched = context.makeViewModel(now: { clock }, repository: repository)
        await relaunched.load()
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore)
        XCTAssertFalse(relaunched.canRetryLoad(at: clock))
        XCTAssertEqual(relaunched.pendingSubmissionSecondsRemaining(at: clock), 0)
        XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(context.repository.reviewSessionSnapshot, fallback)

        // The failed local transaction remains explicitly retryable during the cooldown.
        await relaunched.retrySubmission()
        XCTAssertNil(context.repository.reviewMutations[context.first.id])
        XCTAssertEqual(context.repository.reviewSessionSnapshot?.retryAvailableAt, answeredAt.addingTimeInterval(30))
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore)
        XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
    }
}

private actor FailOnceAcceptedFinalizationRepository: ReviewSessionRepositoryProtocol {
    let backing: MockReviewSessionRepository
    private var error: Error?
    private(set) var finalizationAttempts = 0

    init(backing: MockReviewSessionRepository, error: Error) {
        self.backing = backing
        self.error = error
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] { try await backing.startReviewSession() }
    func submitReview(
        assignmentId: Int, incorrectMeaningAnswers: Int, incorrectReadingAnswers: Int
    ) async throws -> Review {
        try await backing.submitReview(
            assignmentId: assignmentId, incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers
        )
    }
    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { try await backing.fetchPendingReviews() }
    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        try await backing.upsertPendingReview(pending)
    }
    func deletePendingReview(assignmentId: Int) async throws {
        try await backing.deletePendingReview(assignmentId: assignmentId)
    }
    func countHalfCompletions() async throws -> Int { try await backing.countHalfCompletions() }
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        try await backing.prunePendingReviews(validAssignmentIDs: validAssignmentIDs)
    }
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try await backing.fetchStudyMaterial(subjectID: subjectID)
    }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { try await backing.fetchActiveQueueItems() }
    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        try await backing.upsertActiveQueueItem(item)
    }
    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        try await backing.deleteActiveQueueItem(assignmentID: assignmentID, questionType: questionType)
    }
    func clearActiveQueue() async throws { try await backing.clearActiveQueue() }
    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        try await backing.pruneActiveQueue(validAssignmentIDs: validAssignmentIDs)
    }
    func fetchReviewMutation(assignmentID: Int) async throws -> ReviewMutationSnapshot? {
        try await backing.fetchReviewMutation(assignmentID: assignmentID)
    }
    func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] { try await backing.fetchReviewMutations() }
    func fetchReviewSession() async throws -> ReviewSessionSnapshot? { try await backing.fetchReviewSession() }
    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        try await backing.saveReviewSession(snapshot)
    }
    func clearReviewSession() async throws { try await backing.clearReviewSession() }
    func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot, sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        finalizationAttempts += 1
        if let error {
            self.error = nil
            throw error
        }
        try await backing.finalizeAcceptedReviewMutation(mutation, sessionSnapshot: sessionSnapshot)
    }
}

extension ReviewCooldownIntervalRecoveryTests {
    func test_missingUnansweredQueuedAssignmentBlocksDraftRestoration() async throws {
        let context = makeContext(now: { self.answeredAt })
        await context.viewModel.load()
        context.viewModel.userAnswer = "retained draft"
        await context.viewModel.persistVisibleSessionFromView()
        let frozen = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        context.repository.mockAssignments = [context.first]
        let restored = context.makeViewModel(now: { self.answeredAt })

        await restored.load()

        assertIntervalFailure(restored)
        await restored.persistVisibleSessionFromView()
        XCTAssertEqual(context.repository.reviewSessionSnapshot, frozen)
        XCTAssertTrue(context.repository.pendingReviews.isEmpty)
        XCTAssertTrue(context.repository.submitReviewCalls.isEmpty)
    }

    func test_atomicAcceptedFinalizationKeepsCooldownAcrossInterruptionAndRelaunch() async throws {
        var clock = answeredAt
        let context = try await acceptedCooldownContext(wrapUp: false, now: { clock })
        context.repository.terminateAfterAcceptedFinalization = true
        let restored = context.makeViewModel(now: { clock })
        await restored.load()
        let requestsBefore = context.repository.startReviewSessionAttemptCount
        XCTAssertEqual(restored.pendingSubmissionSecondsRemaining(at: clock), 0)

        await restored.retrySubmission()

        let finalized = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        XCTAssertEqual(finalized.retryAvailableAt, answeredAt.addingTimeInterval(30))
        XCTAssertNil(finalized.pendingCommitAssignmentID)
        XCTAssertFalse(finalized.canUndo)
        XCTAssertTrue(context.repository.reviewMutations.isEmpty)
        let relaunched = context.makeViewModel(now: { clock })
        await relaunched.load()
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore)
        XCTAssertFalse(relaunched.canRetryLoad(at: clock))
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(context.repository.reviewSessionSnapshot, finalized)
        clock = answeredAt.addingTimeInterval(31)
        // Accepted current feedback is historical, but its unfinished queue is actionable.
        context.repository.mockAssignments = [moved(context.second)]
        await relaunched.retryLoad()
        assertIntervalFailure(relaunched)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore + 1)
        XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
    }

    func test_acceptedWrapUpBoundaryKeepsCooldownForNextQueueAcrossRelaunch() async throws {
        var clock = answeredAt
        let context = try await acceptedCooldownContext(wrapUp: true, now: { clock })
        // A fresh Wrap Up selects both subjects. Model a saved batch with only the
        // accepted radical selected, keeping the kanji in the next queue.
        let saved = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        XCTAssertEqual(saved.wrapUpAssignmentIDs, [context.first.id, context.second.id])
        XCTAssertEqual(saved.wrapUpRemainingCount, 2)
        XCTAssertEqual(saved.pendingCommitAssignmentID, context.first.id)
        let data = try JSONEncoder().encode(saved)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields["wrapUpAssignmentIDs"] = [context.first.id]
        fields["wrapUpRemainingCount"] = 1
        context.repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: fields)
        )

        let requestsBefore = context.repository.startReviewSessionAttemptCount
        let restored = context.makeViewModel(now: { clock })
        await restored.load()
        XCTAssertTrue(restored.isWrapUpEnabled)
        XCTAssertEqual(restored.wrapUpRemainingCount, 1)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore)
        XCTAssertEqual(restored.pendingSubmissionSecondsRemaining(at: clock), 0)

        await restored.retrySubmission()

        XCTAssertEqual(restored.navigateToTab, .dashboard)
        XCTAssertFalse(restored.isWrapUpEnabled)
        XCTAssertEqual(restored.currentSubject?.id, context.second.subjectID)
        let boundary = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        XCTAssertEqual(boundary.retryAvailableAt, answeredAt.addingTimeInterval(30))
        XCTAssertEqual(boundary.phase, "answering")
        XCTAssertEqual(boundary.currentItem?.assignmentID, context.second.id)
        XCTAssertTrue(context.repository.reviewMutations.isEmpty)
        let relaunched = context.makeViewModel(now: { clock })
        await relaunched.load()
        await relaunched.retryLoad()
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore)
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(context.repository.reviewSessionSnapshot, boundary)
        clock = answeredAt.addingTimeInterval(31)
        context.repository.mockAssignments = [context.second]
        await relaunched.retryLoad()
        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertEqual(relaunched.currentSubject?.id, context.second.subjectID)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, requestsBefore + 1)
        XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
    }

    func test_missingAcceptedOrUncertainAssignmentStillRestoresJournalRecovery() async throws {
        for phase in [ReviewMutationPhase.accepted, .reconciliationRequired] {
            let context = try await acceptedCooldownContext(wrapUp: false, now: { self.answeredAt })
            let accepted = try XCTUnwrap(context.repository.reviewMutations[context.first.id])
            context.repository.reviewMutations[context.first.id] = accepted.transitioning(
                to: phase, acceptedResult: phase == .accepted ? accepted.acceptedResult : nil,
                updatedAt: answeredAt
            )
            context.repository.mockAssignments = [context.second]
            let restored = context.makeViewModel(now: { self.answeredAt.addingTimeInterval(31) })

            await restored.load()

            if phase == .accepted {
                guard case .pendingSubmission = restored.state else {
                    return XCTFail("Missing accepted assignments must allow local finishing")
                }
            } else {
                guard case .reconciliationRequired = restored.state else {
                    return XCTFail("Missing uncertain assignments must retain non-POSTable recovery")
                }
            }
            XCTAssertNotNil(context.repository.pendingReviews[context.first.id])
            XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
        }
    }

    func acceptedCooldownContext(wrapUp: Bool, now: @escaping () -> Date) async throws -> Context {
        let context = makeContext(now: now)
        context.repository.submitReviewError = NetworkError.rateLimited(retryAfter: 30)
        await context.viewModel.load()
        context.viewModel.userAnswer = "Speech"
        await context.viewModel.submitCurrentAnswer()
        if wrapUp { await context.viewModel.setWrapUpEnabled(true) }
        await context.viewModel.next()
        let retryable = try XCTUnwrap(context.repository.reviewMutations[context.first.id])
        context.repository.reviewMutations[context.first.id] = retryable.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(review: review(context.first), updatedAssignment: nil),
            updatedAt: answeredAt
        )
        return context
    }
}
