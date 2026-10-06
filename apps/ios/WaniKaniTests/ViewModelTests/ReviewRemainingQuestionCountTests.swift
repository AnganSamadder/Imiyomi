import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewRemainingQuestionCountTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func radicalWrongFeedbackCountsOnlyTheRetryAndRestoresIt() async throws {
        configureSubject(hasReadings: false)
        let sut = makeSUT()
        await sut.load()
        try #require(sut.state == .ready)
        #expect(sut.remainingQuestionCount == 1)

        sut.userAnswer = "banana"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == false)
        #expect(sut.remainingCount == 2)
        #expect(sut.remainingQuestionCount == 1)

        let restored = makeSUT()
        await restored.load()
        try #require(restored.state == .ready)
        try #require(restored.phase == .feedback)
        #expect(restored.remainingQuestionCount == 1)
        await restored.next()
        #expect(restored.phase == .answering)
        #expect(restored.remainingQuestionCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func radicalCorrectFeedbackHasNoUnansweredQuestionBeforeOrAfterAcceptance() async throws {
        configureSubject(hasReadings: false)
        let sut = makeSUT()
        await sut.load()
        try #require(sut.state == .ready)
        await sut.setWrapUpEnabled(true)

        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.remainingCount == 1)
        #expect(sut.remainingQuestionCount == 0)
        #expect(sut.wrapUpRemainingCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)

        await sut.next()
        #expect(sut.remainingQuestionCount == 0)
        #expect(sut.wrapUpRemainingCount == 0)
        #expect(repository.submitReviewCalls.count == 1)
    }

    @Test
    func pairedRetryCountsEachUnansweredSideOnceAndUndoRestoresThePrompt() async throws {
        configureSubject(hasReadings: true)
        let sut = makeSUT()
        await sut.load()
        try #require(sut.state == .ready)
        #expect(sut.remainingQuestionCount == 2)

        sut.userAnswer = "banana"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.remainingCount == 3)
        #expect(sut.remainingQuestionCount == 2)
        await sut.undo()
        try #require(sut.phase == .answering)
        #expect(sut.remainingQuestionCount == 2)

        sut.userAnswer = "banana"
        await sut.submitCurrentAnswer()
        await sut.next()
        try #require(sut.phase == .answering)
        #expect(sut.remainingQuestionCount == 2)
        let prompt = try #require(sut.prompt)
        sut.userAnswer = prompt.questionType == .meaning ? "Sun" : "にち"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.remainingQuestionCount == 1)
        await sut.next()
        #expect(sut.phase == .answering)
        #expect(sut.remainingQuestionCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    private func makeSUT() -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjects,
            subjectRelationsRepository: relations,
            studyMaterialRepository: materials,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
    }

    private func configureSubject(hasReadings: Bool) {
        repository.mockAssignments = [AssignmentSnapshot(
            id: 51, subjectID: 151, subjectType: hasReadings ? .kanji : .radical,
            srsStage: 1, availableAt: now, unlockedAt: now, startedAt: now,
            passedAt: nil, burnedAt: nil, hidden: false
        )]
        let subject = SubjectSnapshot(
            id: 151, object: hasReadings ? "kanji" : "radical", characters: "日",
            slug: "sun", level: 1,
            meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
            readings: hasReadings
                ? [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")]
                : []
        )
        subjects.subjectsByID[151] = subject
        relations.subjectsByID[151] = subject
        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 51, subjectID: 151,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
    }
}
