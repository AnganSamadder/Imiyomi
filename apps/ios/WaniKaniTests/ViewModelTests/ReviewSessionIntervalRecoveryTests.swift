import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewSessionIntervalRecoveryTests: XCTestCase {
    private let answeredAt = Date(timeIntervalSince1970: 1_777_000_000)

    func test_relaunchAfterAssignmentMovesInterval_preservesHalfCompletionWithoutReplayingIt() async throws {
        try await assertMovedIntervalIsBlocked(refreshedStage: 5, keepsSession: true)
    }

    func test_relaunchAfterAvailableAtMovesButStageIsUnchanged_doesNotReplayFrozenAnswers() async throws {
        try await assertMovedIntervalIsBlocked(refreshedStage: 4, keepsSession: true)
    }

    func test_loadWithoutSessionAfterAssignmentMovesInterval_doesNotReplayPendingAnswers() async throws {
        try await assertMovedIntervalIsBlocked(refreshedStage: 4, keepsSession: false)
    }

    func test_legacyHalfCompletionWithLaterAvailableAt_failsWithoutDiscardingProgress() async throws {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        let pending = pendingReview(for: original, complete: false)
        repository.pendingReviews[original.id] = pending
        repository.mockAssignments = [assignment(availableAt: answeredAt.addingTimeInterval(3600))]
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        assertIntervalFailure(viewModel)
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertNil(repository.reviewSessionSnapshot)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_legacyMigrationFailureNeverLeavesPreparedMutation_andRelaunchRemainsNonPostable() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let assignments = MockAssignmentRepository()
        let remote = MockReviewRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        let pending = pendingReview(for: original, complete: true)
        try persistence.upsertPendingReview(pending)
        assignments.mockAssignments = [original]
        var attemptedPhases: [ReviewMutationPhase] = []
        let failingRepository = ReviewSessionRepository(
            assignmentRepository: assignments,
            reviewRepository: remote,
            persistenceManager: persistence,
            persistSubmission: { _ in },
            persistMutation: { mutation in
                attemptedPhases.append(mutation.phase)
                if mutation.phase == .reconciliationRequired {
                    throw NSError(domain: "IntervalRecovery", code: 1)
                }
                try persistence.saveReviewMutation(mutation)
            }
        )
        let first = makeViewModel(repository: failingRepository)

        await first.load()

        XCTAssertEqual(attemptedPhases, [.reconciliationRequired])
        XCTAssertNil(try persistence.fetchReviewMutation(assignmentID: original.id))
        XCTAssertEqual(persistence.fetchPendingReview(assignmentID: original.id), pending)
        XCTAssertEqual(remote.submitReviewCallCount, 0)

        // The next launch must migrate the still-complete legacy row directly
        // to unknown, even if the assignment has since moved to another interval.
        assignments.mockAssignments = [assignment(availableAt: answeredAt.addingTimeInterval(3600))]
        let repository = ReviewSessionRepository(
            assignmentRepository: assignments,
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let relaunched = makeViewModel(repository: repository)
        await relaunched.load()

        guard case .reconciliationRequired = relaunched.state else {
            XCTFail("Legacy transport history must remain uncertain after relaunch")
            return
        }
        let mutation = try XCTUnwrap(try persistence.fetchReviewMutation(assignmentID: original.id))
        XCTAssertEqual(mutation.phase, .reconciliationRequired)
        XCTAssertEqual(mutation.payload.createdAt, pending.updatedAt)
        XCTAssertEqual(persistence.fetchPendingReview(assignmentID: original.id), pending)
        XCTAssertEqual(remote.submitReviewCallCount, 0)
    }

    private func assertMovedIntervalIsBlocked(refreshedStage: Int, keepsSession: Bool) async throws {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        repository.mockAssignments = [original]
        let first = makeViewModel(repository: repository)
        await first.load()
        XCTAssertEqual(first.prompt?.questionType, .meaning)
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        XCTAssertEqual(first.prompt?.questionType, .reading)
        first.userAnswer = "ちがう"
        await first.submitCurrentAnswer()
        let pending = try XCTUnwrap(repository.pendingReviews[original.id])
        XCTAssertTrue(pending.meaningCompleted)
        XCTAssertFalse(pending.readingCompleted)
        XCTAssertEqual(pending.incorrectReadingAnswers, 1)
        let frozenSession = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = [assignment(
            availableAt: answeredAt.addingTimeInterval(3600),
            stage: refreshedStage
        )]
        if !keepsSession { repository.reviewSessionSnapshot = nil }
        let relaunched = makeViewModel(repository: repository)

        await relaunched.load()

        assertIntervalFailure(relaunched)
        relaunched.userAnswer = "がく"
        await relaunched.submitCurrentAnswer()
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertEqual(repository.reviewSessionSnapshot, keepsSession ? frozenSession : nil)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    private func assertIntervalFailure(_ viewModel: ReviewSessionViewModel, file: StaticString = #filePath, line: UInt = #line) {
        guard case .failed(let message) = viewModel.state else {
            XCTFail("A changed interval must block recovery, got \(viewModel.state)", file: file, line: line)
            return
        }
        XCTAssertTrue(message.contains("interval"), file: file, line: line)
        XCTAssertNil(viewModel.prompt, file: file, line: line)
    }

    private func assignment(availableAt: Date, stage: Int = 4) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: 42, subjectID: 420, subjectType: .kanji, srsStage: stage,
            availableAt: availableAt, unlockedAt: answeredAt.addingTimeInterval(-7200),
            startedAt: answeredAt.addingTimeInterval(-7200), passedAt: nil,
            burnedAt: nil, hidden: false
        )
    }

    private func pendingReview(for assignment: AssignmentSnapshot, complete: Bool) -> PendingReviewSnapshot {
        PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue, hasReadings: true,
            meaningCompleted: true, readingCompleted: complete,
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, updatedAt: answeredAt
        )
    }

    private func makeViewModel(repository: any ReviewSessionRepositoryProtocol) -> ReviewSessionViewModel {
        let subject = SubjectSnapshot(
            id: 420, object: "kanji", characters: "学", slug: "study", level: 1,
            meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        let details = MockSubjectDetailRepository()
        details.subjectsByID = [subject.id: subject]
        let relations = MockSubjectRelationsRepository()
        relations.subjectsByID = [subject.id: subject]
        return ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: details,
            subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
            reviewTTL: 0, shufflesInitialQueue: false, now: { [answeredAt] in answeredAt }
        )
    }
}
