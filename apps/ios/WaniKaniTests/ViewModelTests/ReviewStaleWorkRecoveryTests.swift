import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewStaleWorkRecoveryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    func test_explicitArchivePreservesOldHalfAndStartsReplacementWithoutReplayingIt() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        first.userAnswer = "unfinished reading"
        await first.persistVisibleSessionFromView()
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        let pending = try XCTUnwrap(repository.pendingReviews[42])
        repository.mockAssignments = [assignment(stage: 5)]
        let recovered = makeSUT(repository)
        await recovered.load()

        XCTAssertEqual(recovered.staleReviewCount, 1)
        XCTAssertEqual(repository.reviewSessionSnapshot, original)
        XCTAssertEqual(repository.pendingReviews[42], pending)
        await recovered.archiveStaleWorkAndReload()

        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.phase, .answering)
        XCTAssertEqual(recovered.remainingQuestionCount, 2)
        XCTAssertEqual(recovered.userAnswer, "")
        XCTAssertFalse(recovered.canUndo)
        XCTAssertNil(repository.pendingReviews[42])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        let archive = try XCTUnwrap(recovered.archivedReviewWork.first)
        XCTAssertEqual(archive.pendingReviews.first?.meaningCompleted, true)
        XCTAssertEqual(archive.pendingReviews.first?.readingCompleted, false)
        let evidence = try XCTUnwrap(archive.originalSession)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: evidence.snapshotData), original)
        await recovered.returnToToday()
        let retainedArchives = try await repository.fetchReviewQuarantines()
        XCTAssertEqual(retainedArchives.count, 1)
    }

    func test_failedArchiveAndChangedEvidenceLeaveDurableWorkUntouched() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "retained draft"
        await first.persistVisibleSessionFromView()
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = []
        let recovered = makeSUT(repository)
        await recovered.load()
        repository.quarantineStaleReviewWorkError = NSError(domain: "Archive", code: 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(repository.reviewSessionSnapshot, original)
        XCTAssertTrue(recovered.archivedReviewWork.isEmpty)
        XCTAssertEqual(recovered.staleReviewCount, 1)
        guard case .failed = recovered.state else { return XCTFail("Archive failure must stay recoverable") }
        repository.quarantineStaleReviewWorkError = nil
        repository.reviewSessionSnapshot = nil
        await recovered.archiveStaleWorkAndReload()
        XCTAssertNil(repository.reviewSessionSnapshot)
        let archivesAfterDrift = try await repository.fetchReviewQuarantines()
        XCTAssertTrue(archivesAfterDrift.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_completePretransportFeedbackCanBeArchivedButNeverSubmittedIntoNewInterval() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        first.userAnswer = "がく"
        await first.submitCurrentAnswer()
        XCTAssertTrue(try XCTUnwrap(repository.pendingReviews[42]).isComplete)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
        repository.mockAssignments = [assignment(stage: 5)]
        let recovered = makeSUT(repository)
        await recovered.load()
        XCTAssertEqual(recovered.staleReviewCount, 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.remainingQuestionCount, 2)
        XCTAssertNil(repository.pendingReviews[42])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        XCTAssertEqual(recovered.archivedReviewWork.first?.pendingReviews.first?.readingCompleted, true)
    }

    private func assignment(stage: Int) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: 42, subjectID: 420, subjectType: .kanji, srsStage: stage,
            availableAt: now.addingTimeInterval(stage == 4 ? -7200 : -3600),
            unlockedAt: now.addingTimeInterval(-10000), startedAt: now.addingTimeInterval(-10000),
            passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    private func makeSUT(_ repository: MockReviewSessionRepository) -> ReviewSessionViewModel {
        let subject = SubjectSnapshot(
            id: 420, object: "kanji", characters: "学", slug: "study", level: 1,
            meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        let details = MockSubjectDetailRepository()
        details.subjectsByID = [420: subject]
        let relations = MockSubjectRelationsRepository()
        relations.subjectsByID = [420: subject]
        return ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: details,
            subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
            reviewTTL: 0, shufflesInitialQueue: false, now: { [now] in now }
        )
    }
}
