import XCTest
@testable import WaniKaniCore

@MainActor
final class ExtraStudyRepositoryTests: XCTestCase {
    private var persistence: PersistenceManager!
    private var sut: ExtraStudyRepository!

    override func setUp() {
        super.setUp()
        persistence = PersistenceManager(inMemory: true)
        sut = ExtraStudyRepository(persistenceManager: persistence)
    }

    override func tearDown() {
        sut = nil
        persistence = nil
        super.tearDown()
    }

    func test_fetchExtraStudy_appliesOfficialQueueRules() async throws {
        let now = Date(timeIntervalSince1970: 1_723_046_400)
        persistence.saveSubjects([
            makeSubject(id: 100, characters: "部屋", meaning: "Room"),
            makeSubject(id: 101, characters: "大", meaning: "Big"),
            makeSubject(id: 102, characters: "入る", meaning: "Enter")
        ])
        persistence.saveAssignments([
            makeAssignment(id: 1, subjectID: 100, stage: 2, startedAt: now.addingTimeInterval(-86_400)),
            makeAssignment(id: 2, subjectID: 101, stage: 5, startedAt: now.addingTimeInterval(-172_800)),
            makeAssignment(id: 3, subjectID: 102, stage: 9, startedAt: now.addingTimeInterval(-300_000), burnedAt: now)
        ])
        try persistence.saveReviews([
            makeReview(id: 1, subjectID: 100, createdAt: now.addingTimeInterval(-7_200), incorrect: 1),
            makeReview(id: 2, subjectID: 101, createdAt: now.addingTimeInterval(-10_800), incorrect: 1),
            makeReview(id: 3, subjectID: 101, createdAt: now.addingTimeInterval(-3_600), incorrect: 0),
            makeReview(id: 4, subjectID: 102, createdAt: now.addingTimeInterval(-90_000), incorrect: 2)
        ])

        let snapshot = try await sut.fetchExtraStudy(now: now)

        XCTAssertEqual(snapshot.recentLessons.map(\.id), [100])
        XCTAssertEqual(snapshot.recentMistakes.map(\.id), [100])
        XCTAssertEqual(snapshot.burnedItems.map(\.id), [102])
        XCTAssertEqual(
            snapshot.recentMistakesValidUntil,
            now.addingTimeInterval(-7_200 + (24 * 60 * 60))
        )
    }

    func test_fetchRecentMistakeWindowChecked_whenReviewFetchFails_throwsInsteadOfReturningEmpty() {
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { _ in
                throw RecentMistakeReadTestError.unavailable
            }
        )

        XCTAssertThrowsError(
            try persistence.fetchRecentMistakeWindowChecked(since: .distantPast)
        ) { error in
            XCTAssertEqual(error as? RecentMistakeReadTestError, .unavailable)
        }
    }

    func test_fetchExtraStudy_whenRecentMistakeReadFails_throwsPersistenceUnavailable() async {
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { _ in
                throw RecentMistakeReadTestError.unavailable
            }
        )
        let sut = ExtraStudyRepository(persistenceManager: persistence)

        do {
            _ = try await sut.fetchExtraStudy(now: Date(timeIntervalSince1970: 1_723_046_400))
            XCTFail("A failed Review-store read must not return an empty Recent Mistakes queue.")
        } catch {
            XCTAssertEqual(error as? ExtraStudyReadError, .persistenceUnavailable)
        }
    }

    func test_fetchExtraStudy_whenReviewStoreIsReadableAndEmpty_returnsOnlyRecentMistakesEmpty() async throws {
        let now = Date(timeIntervalSince1970: 1_723_046_400)
        persistence.saveSubjects([
            makeSubject(id: 100, characters: "部屋", meaning: "Room")
        ])
        persistence.saveAssignments([
            makeAssignment(
                id: 1,
                subjectID: 100,
                stage: 2,
                startedAt: now.addingTimeInterval(-3_600)
            )
        ])

        let snapshot = try await sut.fetchExtraStudy(now: now)

        XCTAssertEqual(snapshot.recentLessons.map(\.id), [100])
        XCTAssertTrue(snapshot.recentMistakes.isEmpty)
        XCTAssertNil(snapshot.recentMistakesValidUntil)
    }

    private func makeSubject(id: Int, characters: String, meaning: String) -> SubjectData {
        SubjectData(
            id: id,
            object: "vocabulary",
            url: "https://api.wanikani.com/v2/subjects/\(id)",
            dataUpdatedAt: nil,
            data: .vocabulary(
                VocabularyData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 1,
                    slug: characters,
                    documentURL: "https://www.wanikani.com/vocabulary/\(characters)",
                    characters: characters,
                    meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    readings: [Reading(reading: "よみ", primary: true, acceptedAnswer: true)],
                    partsOfSpeech: ["noun"],
                    componentSubjectIDs: [],
                    meaningMnemonic: "Remember \(meaning).",
                    readingMnemonic: "Remember よみ.",
                    contextSentences: [],
                    pronunciationAudios: [],
                    lessonPosition: 0,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeAssignment(
        id: Int,
        subjectID: Int,
        stage: Int,
        startedAt: Date?,
        burnedAt: Date? = nil
    ) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(id)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                subjectID: subjectID,
                subjectType: .vocabulary,
                srsStage: stage,
                unlockedAt: Date(timeIntervalSince1970: 1_700_000_000),
                startedAt: startedAt,
                burnedAt: burnedAt
            )
        )
    }

    private func makeReview(id: Int, subjectID: Int, createdAt: Date, incorrect: Int) -> Review {
        Review(
            id: id,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/\(id)",
            dataUpdatedAt: createdAt,
            data: ReviewData(
                createdAt: createdAt,
                assignmentID: id,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: incorrect == 0 ? 2 : 1,
                incorrectMeaningAnswers: incorrect,
                incorrectReadingAnswers: 0
            )
        )
    }
}

private enum RecentMistakeReadTestError: Error, Equatable {
    case unavailable
}
