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
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        let pending = pendingReview(for: original, complete: true)
        repository.pendingReviews[original.id] = pending
        repository.mockAssignments = [original]
        repository.saveReviewMutationError = NSError(domain: "IntervalRecovery", code: 1)
        let first = makeViewModel(repository: repository)

        await first.load()

        XCTAssertEqual(repository.saveReviewMutationAttemptedPhases, [.reconciliationRequired])
        XCTAssertEqual(repository.prepareReviewMutationCallCount, 0)
        XCTAssertNil(repository.reviewMutations[original.id])
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)

        // The next launch must migrate the still-complete legacy row directly
        // to unknown, even if the assignment has since moved to another interval.
        repository.saveReviewMutationError = nil
        repository.mockAssignments = [assignment(availableAt: answeredAt.addingTimeInterval(3600))]
        let relaunched = makeViewModel(repository: repository)
        await relaunched.load()

        guard case .reconciliationRequired = relaunched.state else {
            XCTFail("Legacy transport history must remain uncertain after relaunch")
            return
        }
        let mutation = try XCTUnwrap(repository.reviewMutations[original.id])
        XCTAssertEqual(mutation.phase, .reconciliationRequired)
        XCTAssertEqual(mutation.payload.createdAt, pending.updatedAt)
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertEqual(
            repository.saveReviewMutationAttemptedPhases, [.reconciliationRequired, .reconciliationRequired]
        )
        XCTAssertEqual(repository.prepareReviewMutationCallCount, 0)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_sameIntervalRelaunchAndUndo_preserveOriginalIdentityAndErrorCounts() async throws {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        repository.mockAssignments = [original]
        let first = makeViewModel(repository: repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        let halfComplete = try XCTUnwrap(repository.pendingReviews[original.id])
        XCTAssertEqual(halfComplete.originalAvailableAt, original.availableAt)
        XCTAssertEqual(halfComplete.originalSRSStage, original.srsStage)
        first.userAnswer = "ちがう"
        await first.submitCurrentAnswer()
        let withMistake = try XCTUnwrap(repository.pendingReviews[original.id])
        let relaunched = makeViewModel(repository: repository)

        await relaunched.load()

        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertEqual(relaunched.phase, .feedback)
        XCTAssertEqual(repository.pendingReviews[original.id], withMistake)
        await relaunched.undo()
        XCTAssertEqual(repository.pendingReviews[original.id], halfComplete)
        XCTAssertEqual(relaunched.prompt?.questionType, .reading)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_explicitIntervalRejectsChangedAvailableAtEvenBeforeLastAnswerTime() async throws {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        repository.mockAssignments = [original]
        let first = makeViewModel(repository: repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        let pending = try XCTUnwrap(repository.pendingReviews[original.id])
        repository.reviewSessionSnapshot = nil
        repository.mockAssignments = [assignment(availableAt: answeredAt.addingTimeInterval(-1800))]
        let relaunched = makeViewModel(repository: repository)

        await relaunched.load()

        assertIntervalFailure(relaunched)
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_legacyHalfCompletionCurrentIntervalPredatesAnswer_restoresCompatibleProgress() async {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        repository.mockAssignments = [original]
        let pending = pendingReview(for: original, complete: false)
        repository.pendingReviews[original.id] = pending
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .ready)
        XCTAssertEqual(viewModel.prompt?.questionType, .reading)
        XCTAssertEqual(repository.pendingReviews[original.id], pending)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_pendingFixtureCodableRoundTrip_preservesExplicitInterval_andDecodesLegacy() throws {
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        let pending = PendingReviewSnapshot(
            assignmentID: original.id, subjectID: original.subjectID,
            subjectType: original.subjectType.rawValue, hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, updatedAt: answeredAt,
            originalAvailableAt: original.availableAt, originalSRSStage: original.srsStage
        )
        let row = HermeticFixtureReviewPendingJournalRow(key: original.id, snapshot: pending)
        let encoded = try JSONEncoder().encode(row)
        let decoded = try JSONDecoder().decode(HermeticFixtureReviewPendingJournalRow.self, from: encoded)
        XCTAssertEqual(decoded.snapshot, pending)
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyJSON.removeValue(forKey: "originalAvailableAt")
        legacyJSON.removeValue(forKey: "originalSRSStage")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyJSON)
        let legacy = try JSONDecoder().decode(HermeticFixtureReviewPendingJournalRow.self, from: legacyData)
        XCTAssertNil(legacy.snapshot.originalAvailableAt)
        XCTAssertNil(legacy.snapshot.originalSRSStage)
        XCTAssertEqual(legacy.snapshot, pendingReview(for: original, complete: false))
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

    private func assertIntervalFailure(
        _ viewModel: ReviewSessionViewModel, file: StaticString = #filePath, line: UInt = #line
    ) {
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

extension ReviewSessionIntervalRecoveryTests {
    func test_missingUnansweredDraftBlocksRecoveryBeforePruningOrGrading() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(availableAt: answeredAt.addingTimeInterval(-3600))]
        let first = makeViewModel(repository: repository)
        await first.load()
        first.userAnswer = "retained draft"
        await first.persistVisibleSessionFromView()
        let frozen = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = []
        repository.activeQueueItems["999-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: 999, subjectID: 9990, subjectType: "radical", questionType: "Meaning"
        )
        let activeBefore = repository.activeQueueItems
        let relaunched = makeViewModel(repository: repository)

        await relaunched.load()

        assertIntervalFailure(relaunched)
        relaunched.userAnswer = "Study"
        await relaunched.submitCurrentAnswer()
        await relaunched.next()
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(repository.reviewSessionSnapshot, frozen)
        XCTAssertEqual(repository.activeQueueItems, activeBefore)
        XCTAssertTrue(repository.pendingReviews.isEmpty)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_missingAssignmentWithUnfinishedSidePreservesFeedbackAndUndo() async throws {
        let repository = MockReviewSessionRepository()
        let original = assignment(availableAt: answeredAt.addingTimeInterval(-3600))
        repository.mockAssignments = [original]
        let first = makeViewModel(repository: repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        let frozen = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = []
        let pendingBefore = repository.pendingReviews
        let relaunched = makeViewModel(repository: repository)

        await relaunched.load()

        assertIntervalFailure(relaunched)
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(repository.reviewSessionSnapshot, frozen)
        XCTAssertEqual(repository.pendingReviews, pendingBefore)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }
}
