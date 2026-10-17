import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewWrapUpBatchTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func freshBatchFinishesTenWholeSubjectsWithoutStartingTheRest() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let sut = makeSUT(seed: 29, shuffle: true)
        await sut.load()
        let before = try #require(repository.reviewSessionSnapshot)
        sut.userAnswer = "typed draft"
        await sut.setWrapUpEnabled(true)
        #expect(sut.userAnswer == "typed draft")
        #expect(repository.reviewSessionSnapshot?.unseenQueue == before.unseenQueue)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == before.queueRandomState)
        for _ in 0..<24 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 10)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)).count == 10)
        #expect(repository.pendingReviews.isEmpty, "A whole-subject batch must leave no half-reviews")
        #expect(sut.remainingQuestionCount == 4)
        #expect(sut.state == .ready)
    }

    @Test
    func enablingWithStartedWorkFinishesItAndPreservesCurrentPrompt() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let sut = makeSUT()
        await sut.load()
        try await answerCorrectlyAndAdvance(sut)
        let current = try #require(repository.reviewSessionSnapshot?.currentItem)
        sut.userAnswer = "retained input"
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 2)
        #expect(repository.reviewSessionSnapshot?.currentItem == current)
        #expect(sut.userAnswer == "retained input")
        for _ in 0..<8 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 2)
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.remainingQuestionCount == 20)
    }

    @Test
    func restoredRadicalMistakeCountsAsStartedWorkEvenWithoutAHalfCompletion() async throws {
        configureSubjects(count: 12)
        repository.pendingReviews[1] = PendingReviewSnapshot(
            assignmentID: 1, subjectID: 101, subjectType: "radical", hasReadings: false,
            meaningCompleted: false, readingCompleted: false,
            incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now
        )
        repository.activeQueueItems["1-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: 1, subjectID: 101, subjectType: "radical", questionType: "Meaning"
        )
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 2)
        #expect(sut.pendingHalfCompletionCount == 0)
        for _ in 0..<4 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)) == Set([1, 2]))
        #expect(repository.submitReviewCalls.first(where: { $0.assignmentId == 1 })?.incorrectMeaningAnswers == 1)
    }

    private func makeSUT(
        seed: UInt64 = 0, shuffle: Bool = false, ttl: Int = 5
    ) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjects,
            subjectRelationsRepository: relations,
            studyMaterialRepository: materials,
            reviewTTL: ttl,
            shufflesInitialQueue: shuffle,
            queueRandomSeed: seed,
            now: { now }
        )
    }

    private func answerCorrectlyAndAdvance(_ sut: ReviewSessionViewModel) async throws {
        try #require(sut.state == .ready)
        try #require(sut.phase == .answering)
        let subject = try #require(sut.currentSubject)
        let question = try #require(sut.prompt?.questionType)
        sut.userAnswer = question == .meaning ? "Sun" : "にち"
        await sut.submitCurrentAnswer()
        try #require(sut.lastAnswerCorrect == true)
        if let pending = repository.pendingReviews[subject.id - 100] {
            repository.mockReview = Review(
                id: pending.assignmentID, object: "review", url: "", dataUpdatedAt: nil,
                data: ReviewData(
                    createdAt: pending.updatedAt, assignmentID: pending.assignmentID,
                    subjectID: subject.id, spacedRepetitionSystemID: 1,
                    startingSRSStage: 1, endingSRSStage: 2,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                    incorrectReadingAnswers: pending.incorrectReadingAnswers
                )
            )
        }
        await sut.next()
    }

    private func configureSubjects(count: Int, hasReadings: Bool = false) {
        repository.mockAssignments = (1...count).map { id in
            let subject = SubjectSnapshot(
                id: id + 100, object: hasReadings ? "kanji" : "radical",
                characters: "日", slug: "sun-\(id)", level: 1,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: hasReadings
                    ? [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")]
                    : []
            )
            subjects.subjectsByID[subject.id] = subject
            relations.subjectsByID[subject.id] = subject
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: hasReadings ? .kanji : .radical,
                srsStage: 1, availableAt: now, unlockedAt: now, startedAt: now,
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
    }
}
