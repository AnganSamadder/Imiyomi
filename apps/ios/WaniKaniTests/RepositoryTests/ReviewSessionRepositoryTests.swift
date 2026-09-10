import XCTest
import Testing
@testable import WaniKaniCore

@MainActor
final class ReviewSessionRepositoryTests: XCTestCase {
    private var persistence: PersistenceManager!

    override func setUp() {
        super.setUp()
        persistence = PersistenceManager(inMemory: true)
    }

    override func tearDown() {
        persistence = nil
        super.tearDown()
    }

    func test_submitReview_persistsUpdatedAssignmentAndEachLocalActivity() async throws {
        let assignmentRepository = MockAssignmentRepository()
        let reviewRepository = MockReviewRepository()
        let now = Date()
        let updatedAssignment = makeAssignment(id: 10, stage: 6)
        reviewRepository.mockSubmission = ReviewSubmission(
            review: makeReview(id: 0, assignmentID: 10, subjectID: 100, createdAt: now),
            updatedAssignment: updatedAssignment
        )
        let repository = ReviewSessionRepository(
            assignmentRepository: assignmentRepository,
            reviewRepository: reviewRepository,
            persistenceManager: persistence
        )

        _ = try await repository.submitReview(
            assignmentId: 10,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: now
        )
        _ = try await repository.submitReview(
            assignmentId: 10,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: now
        )

        XCTAssertEqual(persistence.fetchAssignmentSnapshot(id: 10)?.srsStage, 6)
        let counts = persistence.fetchDailyReviewCounts(
            from: Calendar.current.startOfDay(for: now),
            to: now.addingTimeInterval(1)
        )
        XCTAssertEqual(counts[Calendar.current.startOfDay(for: now)], 2)
    }

    func test_submitReview_whenLocalJournalFailsAfterRemoteAcceptance_returnsRemoteSuccessWithoutRetry() async throws {
        let assignmentRepository = MockAssignmentRepository()
        let reviewRepository = MockReviewRepository()
        let now = Date()
        let remoteReview = makeReview(id: 0, assignmentID: 10, subjectID: 100, createdAt: now)
        reviewRepository.mockSubmission = ReviewSubmission(
            review: remoteReview,
            updatedAssignment: makeAssignment(id: 10, stage: 6)
        )
        let repository = ReviewSessionRepository(
            assignmentRepository: assignmentRepository,
            reviewRepository: reviewRepository,
            persistenceManager: persistence,
            persistSubmission: { _ in
                throw LocalJournalFailure.outOfSpace
            }
        )

        let returnedReview = try await repository.submitReview(
            assignmentId: 10,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            createdAt: now
        )

        XCTAssertEqual(returnedReview.id, remoteReview.id)
        XCTAssertEqual(reviewRepository.submitReviewCallCount, 1)
        XCTAssertEqual(reviewRepository.lastSubmittedCreatedAt, now)
    }
    private func makeReview(id: Int, assignmentID: Int, subjectID: Int, createdAt: Date) -> Review {
        Review(
            id: id,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/\(id)",
            dataUpdatedAt: createdAt,
            data: ReviewData(
                createdAt: createdAt,
                assignmentID: assignmentID,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
    }

    private enum LocalJournalFailure: Error {
        case outOfSpace
    }

    private func makeAssignment(id: Int, stage: Int, hidden: Bool = false) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(id)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                subjectID: id,
                subjectType: .kanji,
                srsStage: stage,
                unlockedAt: Date(timeIntervalSince1970: 1_700_000_000),
                startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                hidden: hidden
            )
        )
    }

}
