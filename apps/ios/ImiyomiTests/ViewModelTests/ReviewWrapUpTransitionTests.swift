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

    @Test(arguments: [1, 2, 11, 12])
    func finalFeedbackActivationCountsPendingReviewOnceAcrossRelaunchAndUndo(count: Int) async throws {
        configureSubjects(count: count)
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        try #require(repository.reviewSessionSnapshot?.pendingCommitAssignmentID == 1)

        await sut.setWrapUpEnabled(true)

        #expect(sut.isWrapUpEnabled)
        #expect(sut.wrapUpRemainingCount == min(10, count))
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.state == .ready)
        try #require(restored.phase == .feedback)
        #expect(restored.wrapUpRemainingCount == min(10, count))
        #expect(restored.canUndo)

        await restored.undo()

        #expect(restored.phase == .answering)
        #expect(restored.wrapUpRemainingCount == min(10, count))
        #expect(repository.reviewSessionSnapshot?.pendingCommitAssignmentID == nil)
        #expect(repository.submitReviewCalls.isEmpty)
        try await answerAndAccept(restored, assignmentID: 1)
        #expect(restored.wrapUpRemainingCount == min(10, count) - 1)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(restored.navigateToTab == (count == 1 ? .dashboard : nil))
    }

    @Test
    func tenthAcceptedReviewWithFailedRecountRetainsLocalExitAcrossRelaunch() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        for assignmentID in 1...9 {
            try await answerAndAccept(sut, assignmentID: assignmentID)
        }
        repository.countHalfCompletionsError = NSError(domain: "SyntheticRecountFailure", code: 1)

        try await answerAndAccept(sut, assignmentID: 10)

        try #require(sut.isWrapUpEnabled)
        try #require(sut.wrapUpRemainingCount == 0)
        #expect(sut.phase == .feedback)
        #expect(sut.currentSubject?.id == 110)
        #expect(sut.navigateToTab == nil)
        #expect(sut.canUndo == false)
        #expect(sut.sessionPersistenceNotice?.contains("could not be recounted") == true)
        #expect(repository.reviewMutations.isEmpty)
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.pendingCommitAssignmentID == nil)
        #expect(saved.currentItem?.assignmentID == 10)
        #expect(saved.unseenQueue.map(\.assignmentID) == [11, 12])

        await sut.next()
        #expect(sut.currentSubject?.id == 110)
        #expect(repository.submitReviewCalls.count == 10)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.phase == .feedback)
        #expect(restored.isWrapUpEnabled)
        #expect(restored.wrapUpRemainingCount == 0)
        #expect(restored.currentSubject?.id == 110)
        restored.userAnswer = "Sun"
        await restored.submitCurrentAnswer()
        await restored.next()
        #expect(restored.currentSubject?.id == 110)
        #expect(repository.submitReviewCalls.count == 10)

        repository.countHalfCompletionsError = nil
        await restored.next()

        #expect(restored.navigateToTab == .dashboard)
        #expect(restored.isWrapUpEnabled == false)
        #expect(restored.phase == .answering)
        #expect(restored.currentSubject?.id == 111)
        #expect(restored.remainingQuestionCount == 2)
        #expect(restored.completionSummary.subjectsReviewed == 10)
        #expect(repository.submitReviewCalls.count == 10)
        let resumed = makeSUT()
        await resumed.load()
        #expect(resumed.currentSubject?.id == 111)
        #expect(resumed.remainingQuestionCount == 2)
        #expect(repository.submitReviewCalls.count == 10)
    }

    @Test(arguments: ["undo-disabled", "wrong-phase", "transport-state", "meaning-errors",
                      "reading-errors", "timestamp", "subject"])
    func unsubmittedFinalFeedbackRejectsConflictingRecoveryWithoutSending(field: String) async throws {
        configureSubjects(count: 1)
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        let pending = try #require(repository.pendingReviews[1])
        let saved = try #require(repository.reviewSessionSnapshot)
        try #require(repository.reviewMutations.isEmpty)
        if ["undo-disabled", "wrong-phase", "transport-state"].contains(field) {
            let data = try JSONEncoder().encode(saved)
            var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            switch field {
            case "undo-disabled": json["canUndo"] = false
            case "wrong-phase": json["phase"] = "answering"
            default: json["state"] = "pendingSubmission"
            }
            repository.reviewSessionSnapshot = try JSONDecoder().decode(
                ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
            )
        } else {
            repository.pendingReviews[1] = PendingReviewSnapshot(
                assignmentID: pending.assignmentID,
                subjectID: field == "subject" ? pending.subjectID + 1 : pending.subjectID,
                subjectType: pending.subjectType, hasReadings: pending.hasReadings,
                meaningCompleted: pending.meaningCompleted, readingCompleted: pending.readingCompleted,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers + (field == "meaning-errors" ? 1 : 0),
                incorrectReadingAnswers: pending.incorrectReadingAnswers + (field == "reading-errors" ? 1 : 0),
                updatedAt: field == "timestamp" ? pending.updatedAt.addingTimeInterval(1) : pending.updatedAt
            )
        }
        let preservedPending = repository.pendingReviews[1]
        let preservedSession = repository.reviewSessionSnapshot
        let restored = makeSUT()

        await restored.load()
        await restored.next()

        if case .failed = restored.state {} else {
            Issue.record("Conflicting or missing transport recovery must remain blocked")
        }
        #expect(restored.canUndo == false)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.pendingReviews[1] == preservedPending)
        #expect(repository.reviewSessionSnapshot == preservedSession)
    }

    @Test
    func restoredFinalFeedbackRetainsPendingReviewUntilExplicitNext() async throws {
        configureSubjects(count: 2)
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        await sut.setWrapUpEnabled(true)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.state == .ready)
        try #require(restored.phase == .feedback)
        #expect(restored.canUndo)
        #expect(restored.wrapUpRemainingCount == 2)
        #expect(restored.feedbackActionTitle == "Send to WaniKani")
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 1, subjectID: 101,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )

        await restored.next()

        #expect(restored.navigateToTab == nil)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(restored.wrapUpRemainingCount == 1)
        #expect(restored.phase == .answering)
        #expect(restored.currentSubject?.id == 102)
        #expect(repository.pendingReviews[1] == nil)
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
