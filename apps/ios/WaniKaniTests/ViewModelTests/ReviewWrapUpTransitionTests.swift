import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewWrapUpTransitionTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func finalReviewReturnsToTodayWithCompletionInsteadOfAcceptedFeedback() async throws {
        configureSubjects(count: 1)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        try await answerAndAccept(sut, assignmentID: 1)

        #expect(sut.navigateToTab == .dashboard)
        #expect(sut.state == .complete)
        #expect(sut.prompt == nil)
        #expect(sut.remainingQuestionCount == 0)
        #expect(sut.completionSummary.subjectsReviewed == 1)
        #expect(repository.submitReviewCalls.count == 1)
        let restored = makeSUT()
        await restored.load()
        #expect(restored.state == .complete)
        #expect(restored.prompt == nil)
        #expect(restored.completionSummary.subjectsReviewed == 1)
        #expect(repository.submitReviewCalls.count == 1)
    }

    @Test
    func tenReviewBoundaryPreservesTheNextTwoUnansweredItemsAcrossRelaunch() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        try #require(sut.wrapUpRemainingCount == 10)
        for assignmentID in 1...10 {
            try await answerAndAccept(sut, assignmentID: assignmentID)
        }

        #expect(sut.navigateToTab == .dashboard)
        #expect(sut.state == .ready)
        #expect(sut.phase == .answering)
        #expect(sut.currentSubject?.id == 111)
        #expect(sut.userAnswer.isEmpty)
        #expect(sut.remainingQuestionCount == 2)
        #expect(sut.completionSummary.answers == 10)
        #expect(repository.submitReviewCalls.map(\.assignmentId) == Array(1...10))

        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.currentItem?.assignmentID == 11)
        #expect(saved.unseenQueue.map(\.assignmentID) == [12])
        let restored = makeSUT()
        await restored.load()
        #expect(restored.phase == .answering)
        #expect(restored.currentSubject?.id == 111)
        #expect(restored.remainingQuestionCount == 2)
        #expect(restored.completionSummary.answers == 10)
        #expect(repository.submitReviewCalls.count == 10)
    }

    @Test
    func interruptionAfterAcceptedFinalizationConsumesExitMarkerWithoutResubmission() async throws {
        configureSubjects(count: 1)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        repository.terminateAfterAcceptedFinalization = true
        try await answerAndAccept(sut, assignmentID: 1)
        let interrupted = try #require(repository.reviewSessionSnapshot)
        try #require(interrupted.isWrapUpEnabled)
        try #require(interrupted.wrapUpRemainingCount == 0)
        try #require(interrupted.phase == "feedback")
        #expect(repository.reviewMutations.isEmpty)

        let restored = makeSUT()
        await restored.load()
        #expect(restored.state == .complete)
        #expect(restored.prompt == nil)
        #expect(restored.navigateToTab == .dashboard)
        #expect(restored.isWrapUpEnabled == false)
        #expect(restored.completionSummary.subjectsReviewed == 1)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.reviewSessionSnapshot?.state == "complete")
        #expect(repository.reviewSessionSnapshot?.currentItem == nil)
    }

    private func answerAndAccept(_ sut: ReviewSessionViewModel, assignmentID: Int) async throws {
        try #require(sut.state == .ready)
        try #require(sut.phase == .answering)
        try #require(sut.currentSubject?.id == assignmentID + 100)
        repository.mockReview = Review(
            id: assignmentID, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: assignmentID, subjectID: assignmentID + 100,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        try #require(sut.lastAnswerCorrect == true)
        await sut.next()
    }

    private func makeSUT() -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjects,
            subjectRelationsRepository: relations,
            studyMaterialRepository: materials,
            shufflesInitialQueue: false,
            now: { now }
        )
    }

    private func configureSubjects(count: Int) {
        repository.mockAssignments = (1...count).map { id in
            let subject = SubjectSnapshot(
                id: id + 100, object: "radical", characters: "日", slug: "sun-\(id)", level: 1,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: []
            )
            subjects.subjectsByID[subject.id] = subject
            relations.subjectsByID[subject.id] = subject
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: .radical, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now,
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
    }
}
