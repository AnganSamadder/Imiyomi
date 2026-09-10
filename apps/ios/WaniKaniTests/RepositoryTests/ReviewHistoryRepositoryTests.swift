import XCTest
import Testing
@testable import WaniKaniCore

@MainActor
final class ReviewHistoryRepositoryTests: XCTestCase {
    private var sut: ReviewHistoryRepository!
    private var persistence: PersistenceManager!

    override func setUp() {
        super.setUp()
        persistence = PersistenceManager(inMemory: true)
        sut = ReviewHistoryRepository(persistenceManager: persistence)
    }

    override func tearDown() {
        sut = nil
        persistence = nil
        super.tearDown()
    }

    func test_fetchDailyReviewCounts_groupsByStartOfDay() async throws {
        let calendar = Calendar.current
        let day1 = calendar.startOfDay(for: Date())
        let day2 = calendar.date(byAdding: .day, value: 1, to: day1)!

        let reviews = [
            makeReview(id: 10, assignmentID: 200, subjectID: 300, createdAt: calendar.date(byAdding: .hour, value: 1, to: day1)!),
            makeReview(id: 11, assignmentID: 201, subjectID: 301, createdAt: calendar.date(byAdding: .hour, value: 10, to: day1)!),
            makeReview(id: 12, assignmentID: 202, subjectID: 302, createdAt: calendar.date(byAdding: .hour, value: 2, to: day2)!)
        ]
        try persistence.saveReviews(reviews)

        let counts = try await sut.fetchDailyReviewCounts(from: day1, to: calendar.date(byAdding: .hour, value: 23, to: day2)!)

        XCTAssertEqual(counts[day1], 2)
        XCTAssertEqual(counts[day2], 1)
    }

    func test_fetchSRSStageCounts_aggregatesVisibleAssignmentsByOfficialGroups() async throws {
        persistence.saveAssignments([
            makeAssignment(id: 1, stage: 1),
            makeAssignment(id: 2, stage: 4),
            makeAssignment(id: 3, stage: 5),
            makeAssignment(id: 4, stage: 6),
            makeAssignment(id: 5, stage: 7),
            makeAssignment(id: 6, stage: 8),
            makeAssignment(id: 7, stage: 9),
            makeAssignment(id: 8, stage: 9, hidden: true)
        ])

        let counts = try await sut.fetchSRSStageCounts()

        XCTAssertEqual(
            counts,
            SRSStageCounts(apprentice: 2, guru: 2, master: 1, enlightened: 1, burned: 1)
        )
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
