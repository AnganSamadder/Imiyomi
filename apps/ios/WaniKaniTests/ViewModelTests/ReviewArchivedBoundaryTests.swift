import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewArchivedBoundaryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    func test_archivingLastOutstandingBatchMemberReturnsToTodayWithoutStudyingOutsideBatch() async throws {
        let (repository, _) = try await finalizedFeedback(wrapUp: true)
        let recovered = makeSUT(repository)
        await recovered.load()
        XCTAssertEqual(recovered.staleReviewCount, 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.navigateToTab, .dashboard)
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
        XCTAssertTrue(repository.pendingReviews.isEmpty)
        XCTAssertFalse(recovered.isWrapUpEnabled)
    }

    func test_newIntervalCannotRewritePriorAcceptedHistoryForUnselectedAssignment() async throws {
        let (repository, oldIDs) = try await finalizedFeedback(wrapUp: false)
        let recovered = makeSUT(repository)
        await recovered.load()
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.phase, .feedback)
        await recovered.next()
        for _ in 0..<10 where recovered.state == .ready {
            recovered.userAnswer = recovered.prompt?.questionType == .meaning ? "Study" : "がく"
            await recovered.submitCurrentAnswer()
            if let pending = repository.pendingReviews.values.first(where: \.isComplete) {
                repository.mockReview = review(pending, starting: pending.originalSRSStage ?? 4)
            }
            await recovered.next()
        }
        XCTAssertEqual(repository.submitReviewCalls.filter { $0.assignmentId == 42 }.count, 2)
        let originalAttempts = recovered.attemptHistory.filter { oldIDs.contains($0.id) }
        XCTAssertEqual(originalAttempts.count, 2)
        XCTAssertTrue(originalAttempts.allSatisfy { $0.startingSRSStage == 4 && $0.endingSRSStage == 5 })
        let replacementAttempts = recovered.attemptHistory.filter { $0.assignmentID == 42 && !oldIDs.contains($0.id) }
        XCTAssertEqual(replacementAttempts.count, 2)
        XCTAssertTrue(replacementAttempts.allSatisfy { $0.startingSRSStage == 5 && $0.endingSRSStage == 6 })
    }

    private func finalizedFeedback(wrapUp: Bool) async throws -> (MockReviewSessionRepository, Set<UUID>) {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(42, stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        first.userAnswer = "がく"
        await first.submitCurrentAnswer()
        repository.mockReview = review(try XCTUnwrap(repository.pendingReviews[42]), starting: 4)
        repository.terminateAfterAcceptedFinalization = true
        await first.next()
        let saved = try XCTUnwrap(repository.reviewSessionSnapshot)
        XCTAssertEqual(saved.state, "ready")
        XCTAssertNil(saved.pendingCommitAssignmentID)
        let neighborEntries = [43, 44].flatMap { id in
            ["Meaning", "Reading"].map { question in
                ReviewSessionQueueEntrySnapshot(
                    assignmentID: id, subjectID: id * 10, subjectType: "kanji", questionType: question,
                    readyAtStep: Int.min, srsStage: 4, availableAt: now.addingTimeInterval(-7200),
                    unlockedAt: nil, startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
                )
            }
        }
        let progress = [43, 44].map { id in
            ReviewSessionProgressSnapshot(
                assignmentID: id, subjectID: id * 10, subjectType: "kanji", incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0, meaningCorrect: false, readingCorrect: false, hasReadings: true
            )
        }
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        fields["unseenQueue"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(neighborEntries))
        fields["sessionItems"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(progress))
        fields["isWrapUpEnabled"] = wrapUp
        fields["wrapUpRemainingCount"] = wrapUp ? 1 : 0
        fields["wrapUpAssignmentIDs"] = wrapUp ? [42, 43] : NSNull()
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: fields)
        )
        repository.mockAssignments = [assignment(42, stage: 5), assignment(43, stage: 5), assignment(44, stage: 4)]
        return (repository, Set(saved.attemptHistory.map(\.id)))
    }

    private func assignment(_ id: Int, stage: Int) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: id * 10, subjectType: .kanji, srsStage: stage,
            availableAt: now.addingTimeInterval(stage == 4 ? -7200 : -3600), unlockedAt: nil,
            startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    private func review(_ pending: PendingReviewSnapshot, starting: Int) -> Review {
        Review(id: pending.assignmentID, object: "review", url: "", dataUpdatedAt: nil, data: ReviewData(
            createdAt: pending.updatedAt, assignmentID: pending.assignmentID, subjectID: pending.subjectID,
            spacedRepetitionSystemID: 1, startingSRSStage: starting, endingSRSStage: starting + 1,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers
        ))
    }

    private func makeSUT(_ repository: MockReviewSessionRepository) -> ReviewSessionViewModel {
        let subjects = [420, 430, 440].map { id in SubjectSnapshot(
            id: id, object: "kanji", characters: "学", slug: "study", level: 1,
            meanings: [.init(meaning: "Study", primary: true, acceptedAnswer: true)],
            readings: [.init(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
        ) }
        let details = MockSubjectDetailRepository()
        details.subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        let relations = MockSubjectRelationsRepository()
        relations.subjectsByID = details.subjectsByID
        return ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: details,
            subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
            reviewTTL: 0, shufflesInitialQueue: false, now: { [now] in now }
        )
    }
}
