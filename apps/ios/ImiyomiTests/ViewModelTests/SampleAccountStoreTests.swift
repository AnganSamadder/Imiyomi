import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class SampleAccountStoreTests: XCTestCase {
    func testLessonQuizUpdatesTodayCatalogAndExtraStudy() async throws {
        let store = SampleAccountStore()
        let today = DashboardHomeViewModel(repository: store, lessonRepository: store, extraStudyRepository: store)
        await today.load()
        XCTAssertEqual(today.lessonsCount, 1)
        XCTAssertEqual(today.reviewsCount, 1)
        let initial = try await store.fetchExtraStudy(now: Date())
        XCTAssertFalse(initial.recentLessons.isEmpty)
        XCTAssertFalse(initial.recentLessons.contains { $0.characters == "川" })

        let lesson = LessonSessionViewModel(repository: store, studyMaterialRepository: store)
        await lesson.loadWhenPresented()
        let river = try XCTUnwrap(lesson.currentSubject)
        XCTAssertEqual(river.characters, "川")
        XCTAssertEqual(river.catalogState, .inLessons)
        _ = await lesson.startQuiz()
        for answer in ["river", "かわ"] {
            lesson.userAnswer = answer
            await lesson.submitCurrentAnswer()
            XCTAssertEqual(lesson.feedback, .correct)
            await lesson.continueAfterCorrectAnswer()
        }
        XCTAssertEqual(lesson.state, .complete)

        await today.refreshAfterConfirmedStudy()
        XCTAssertEqual(today.lessonsCount, 0)
        XCTAssertEqual(today.availableLessonsCount, 0)
        XCTAssertEqual(today.reviewsCount, 1)
        let queue = try await store.fetchLessonQueue()
        XCTAssertTrue(queue.isEmpty)
        let session = try await store.loadPersistedLessonSession()
        XCTAssertNil(session)
        let extra = try await store.fetchExtraStudy(now: Date())
        XCTAssertTrue(extra.recentLessons.contains { $0.id == river.id })
        let detail = try await store.fetchSubjectDetail(id: river.id)
        XCTAssertEqual(detail?.catalogState, .inReviews)
        let progress = try await store.fetchProgress(now: Date())
        XCTAssertEqual(progress.learningState(for: river.id), .inReviews(stage: 1))
    }

    func testOnlyDueReviewCanBeCompletedAndCountsOnce() async throws {
        let store = SampleAccountStore()
        XCTAssertEqual(store.reviewAssignments.count, 1)
        let due = try XCTUnwrap(store.reviewAssignments.first)
        let mountain = try XCTUnwrap(store.subjects.first { $0.id == due.subjectID })
        XCTAssertEqual(mountain.characters, "山")
        XCTAssertEqual(mountain.acceptedMeanings, ["mountain"])
        XCTAssertEqual(mountain.acceptedReadings, ["やま"])
        let lessons = try await store.fetchLessonQueue()
        let lesson = try XCTUnwrap(lessons.first)
        func result(for id: Int) -> ReviewData {
            ReviewData(
                createdAt: Date(), assignmentID: id, subjectID: due.subjectID,
                spacedRepetitionSystemID: 1, startingSRSStage: due.srsStage,
                endingSRSStage: due.srsStage + 1, incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        }
        XCTAssertThrowsError(try store.finishReview(result(for: lesson.assignmentID)))
        XCTAssertEqual(store.reviewAssignments, [due])

        let accepted = result(for: due.id)
        try store.finishReview(accepted)
        XCTAssertThrowsError(try store.finishReview(accepted))
        XCTAssertTrue(store.reviewAssignments.isEmpty)
        let summary = try await store.fetchDashboardSummary()
        XCTAssertEqual(summary.data.availableReviewsCount, 0)
        XCTAssertEqual(summary.data.availableLessonsCount, 1)
        let now = Date()
        let dashboard = try await store.fetchDashboardProgress(now: now)
        let progress = try await store.fetchProgress(now: now)
        XCTAssertEqual(dashboard.reviewsCompletedToday, 1)
        XCTAssertEqual(progress.summary(for: .today).completed, 1)
        XCTAssertEqual(progress.currentSRSStage(for: due.subjectID), due.srsStage + 1)
        XCTAssertEqual(SampleAccountStore().reviewAssignments.map(\.id), [due.id])
    }

    func testSearchUsesLocalReadingsRomajiAndFilters() async {
        let search = SubjectSearchViewModel(repository: SampleAccountStore())
        for query in ["山", "やま", "yama", "Mountain"] {
            await search.searchImmediately(query: query)
            XCTAssertEqual(search.results.compactMap(\.characters), ["山"])
        }
        search.updateFilter(SubjectSearchFilter(type: .kanji))
        await search.searchImmediately(query: "山")
        XCTAssertEqual(search.state, .empty)
    }

    func testStudyEditsSettingsAndResumedLessonsStayInOneStore() async throws {
        let store = SampleAccountStore()
        let queue = try await store.fetchLessonQueue()
        let lesson = try XCTUnwrap(queue.first)
        let subjectID = lesson.subject.id
        let material = try await store.upsertStudyMaterial(
            subjectID: subjectID, meaningNote: "By the bridge", readingNote: nil, meaningSynonyms: ["stream"]
        )
        try await store.syncStudyMaterials(subjectIDs: [subjectID])
        let saved = try await store.fetchStudyMaterial(subjectID: subjectID)
        XCTAssertEqual(saved, material)
        XCTAssertEqual(saved?.meaningNote, "By the bridge")
        let synonyms = try await store.fetchOfflineReviewSynonyms()
        XCTAssertEqual(synonyms[subjectID], ["stream"])
        let settings = StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 3, maximumDailyLessons: 0,
            undoButtonEnabled: false, lastSyncDate: nil
        )
        await store.saveStudySettings(settings)
        let recommended = try await store.fetchLessonQueue()
        let available = try await store.fetchAvailableLessonQueue()
        XCTAssertTrue(recommended.isEmpty)
        XCTAssertEqual(available, queue)

        let session = LessonSessionSnapshot(
            remainingAssignmentIDs: [lesson.assignmentID], phase: .studying, questionType: .meaning
        )
        try await store.persistLessonSession(session)
        let resumed = try await store.fetchLessonQueue()
        XCTAssertEqual(resumed, queue)
        let fresh = SampleAccountStore()
        let otherMaterial = try await fresh.fetchStudyMaterial(subjectID: subjectID)
        let otherSession = try await fresh.loadPersistedLessonSession()
        XCTAssertNil(otherMaterial)
        XCTAssertNil(otherSession)
        XCTAssertGreaterThan(fresh.studySettings.maximumDailyLessons, 0)
        let otherQueue = try await fresh.fetchLessonQueue()
        XCTAssertEqual(otherQueue, queue)
    }
}
