import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewStudyClockBoundaryTests {
    @Test(arguments: [false, true])
    func frozenStudyTimestampSurvivesOperationalCooldownAndRestoration(usesStudyClock: Bool) async throws {
        var studyDate = Date(timeIntervalSince1970: 1_736_956_800)
        var operationalDate = studyDate.addingTimeInterval(365 * 24 * 60 * 60)
        let gradedAt = usesStudyClock ? studyDate : operationalDate
        let repository = MockReviewSessionRepository()
        let subjects = MockSubjectDetailRepository()
        let relations = MockSubjectRelationsRepository()
        let materials = MockStudyMaterialRepository()
        repository.mockAssignments = [AssignmentSnapshot(
            id: 51, subjectID: 151, subjectType: .radical, srsStage: 1,
            availableAt: studyDate, unlockedAt: studyDate, startedAt: studyDate,
            passedAt: nil, burnedAt: nil, hidden: false
        )]
        let subject = SubjectSnapshot(
            id: 151, object: "radical", characters: "言", slug: "speech", level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        subjects.subjectsByID[151] = subject
        relations.subjectsByID[151] = subject
        let studyClock: (() -> Date)? = usesStudyClock ? { studyDate } : nil
        func makeViewModel() -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: repository,
                subjectDetailRepository: subjects,
                subjectRelationsRepository: relations,
                studyMaterialRepository: materials,
                reviewTTL: 0,
                shufflesInitialQueue: false,
                studyNow: studyClock,
                now: { operationalDate }
            )
        }

        let sut = makeViewModel()
        await sut.load()
        try #require(sut.state == .ready)
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        try #require(sut.lastAnswerCorrect == true)
        let pending = try #require(repository.pendingReviews[51])
        #expect(sut.attemptHistory.first?.timestamp == gradedAt)
        #expect(pending.updatedAt == gradedAt)
        #expect(repository.reviewSessionSnapshot?.savedAt == operationalDate)

        let payload = ReviewMutationPayload(
            assignmentID: 51, subjectID: 151, subjectType: "radical",
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0,
            createdAt: gradedAt
        )
        let deadline = operationalDate.addingTimeInterval(3)
        // Script the operational deadline: the shared mock's automatic error
        // path assumes its preparation date and study date are identical.
        let rateLimited = ReviewMutationSnapshot(
            payload: payload, phase: .retryable, statusMessage: "Rate limited.",
            retryAvailableAt: deadline, updatedAt: operationalDate
        )
        repository.mutationSubmissionResults = [.retryable(rateLimited)]
        await sut.next()
        try #require(repository.submitReviewCalls.count == 1)
        #expect(repository.submitReviewCalls.first?.createdAt == gradedAt)
        #expect(repository.reviewSessionSnapshot?.retryAvailableAt == deadline)
        let queueRequestsBeforeRestore = repository.startReviewSessionAttemptCount

        // A newly injected study date cannot rewrite the persisted attempt or
        // become the clock that decides when a pending request may be retried.
        studyDate = studyDate.addingTimeInterval(24 * 60 * 60)
        let restored = makeViewModel()
        await restored.load()
        guard case .pendingSubmission = restored.state else {
            Issue.record("Expected the saved rate-limited submission to restore.")
            return
        }
        #expect(restored.attemptHistory.first?.timestamp == gradedAt)
        #expect(restored.retrySecondsRemaining(at: operationalDate) == 3)
        #expect(repository.pendingReviews[51] == pending)
        #expect(repository.reviewMutations[51] == rateLimited)
        await restored.retrySubmission()
        #expect(repository.startReviewSessionAttemptCount == queueRequestsBeforeRestore)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.reviewMutations[51] == rateLimited)

        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: gradedAt, assignmentID: 51, subjectID: 151,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
        operationalDate = deadline
        await restored.retrySubmission()

        #expect(restored.state == .complete)
        #expect(repository.submitReviewCalls.count == 2)
        #expect(repository.submitReviewCalls.map(\.createdAt) == [gradedAt, gradedAt])
        #expect(repository.acceptedMutationFinalizationAttemptCount == 1)
        #expect(repository.pendingReviews.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        #expect(restored.completionSummary.subjectsReviewed == 1)
        #expect(restored.completionSummary.answers == 1)
        #expect(restored.attemptHistory.first?.timestamp == gradedAt)
    }
}
