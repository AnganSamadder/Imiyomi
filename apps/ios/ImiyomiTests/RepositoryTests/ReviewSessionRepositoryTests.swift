import XCTest
import Testing
import SwiftData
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

@MainActor
struct ReviewQueueReadPreservationTests {
    @Test("A failed production assignment read preserves Review recovery and can be retried")
    func assignmentReadFailurePropagatesWithoutChangingRecovery() async throws {
        var failAssignmentRead = false
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            assignmentFetcher: { context, descriptor in
                if failAssignmentRead { throw AssignmentReadFailure.unavailable }
                return try context.fetch(descriptor)
            }
        )
        let remote = MockReviewRepository()
        let repository = ReviewSessionRepository(
            assignmentRepository: AssignmentRepository(persistenceManager: persistence),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let completedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let assignment = Assignment(
            id: 42,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/42",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: completedAt,
                subjectID: 420,
                subjectType: .kanji,
                srsStage: 1,
                unlockedAt: completedAt,
                startedAt: completedAt,
                availableAt: completedAt
            )
        )
        try persistence.saveAssignmentsOrThrow([assignment])
        let pending = PendingReviewSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: completedAt
        )
        let active = ActiveQueueItemSnapshot(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            questionType: "Reading"
        )
        let session = ReviewSessionSnapshot.empty()
        try await repository.persistReviewAnswer(
            pendingReview: pending,
            activeQueueUpserts: [active],
            activeQueueDeletes: [],
            sessionSnapshot: session
        )

        failAssignmentRead = true
        await #expect(throws: AssignmentReadFailure.unavailable) {
            _ = try await repository.startReviewSession()
        }
        #expect(try await repository.fetchPendingReviews() == [pending])
        #expect(try await repository.fetchActiveQueueItems() == [active])
        #expect(try await repository.fetchReviewSession() == session)
        #expect(remote.submitReviewCallCount == 0)

        failAssignmentRead = false
        let retryQueue = try await repository.startReviewSession()
        #expect(retryQueue.map(\.id) == [assignment.id])
        #expect(try await repository.fetchPendingReviews() == [pending])
        #expect(try await repository.fetchActiveQueueItems() == [active])
        #expect(try await repository.fetchReviewSession() == session)
        #expect(remote.submitReviewCallCount == 0)
    }

    private enum AssignmentReadFailure: Error, Equatable {
        case unavailable
    }
}
