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

    @Test
    func togglingFromWrongFeedbackPreservesQueueHistoryUndoAndCountdown() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let sut = makeSUT(seed: 31, shuffle: true)
        await sut.load()
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        let before = try #require(repository.reviewSessionSnapshot)
        for enabled in [true, false, true] {
            await sut.setWrapUpEnabled(enabled)
            let after = try #require(repository.reviewSessionSnapshot)
            #expect(after.currentItem == before.currentItem)
            #expect(after.unseenQueue == before.unseenQueue)
            #expect(after.activeQueue == before.activeQueue)
            #expect(after.readyOrder == before.readyOrder)
            #expect(after.delayedOrder == before.delayedOrder)
            #expect(after.queueRandomState == before.queueRandomState)
            #expect(after.stepCount == before.stepCount)
            #expect(after.userAnswer == before.userAnswer)
            #expect(after.attemptHistory == before.attemptHistory)
            #expect(after.undo == before.undo)
            #expect(sut.canUndo)
            #expect(sut.phase == .feedback)
        }
        let restored = makeSUT()
        await restored.load()
        #expect(restored.isWrapUpEnabled)
        #expect(restored.wrapUpRemainingCount == 1)
        await restored.undo()
        #expect(restored.attemptHistory.isEmpty)
        #expect(restored.currentSubject?.id == before.currentItem?.subjectID)
        #expect(restored.phase == .answering)
    }

    @Test
    func wrongAnswerKeepsFiveInterveningQuestionsInsideFreshBatch() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT(seed: 8, shuffle: true)
        await sut.load()
        await sut.setWrapUpEnabled(true)
        let mistakenID = try #require(sut.currentSubject?.id)
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        await sut.next()
        for _ in 0..<5 {
            #expect(sut.currentSubject?.id != mistakenID)
            try await answerCorrectlyAndAdvance(sut)
        }
        for _ in 0..<10 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 10)
        #expect(repository.pendingReviews.isEmpty)
        #expect(repository.submitReviewCalls.first(where: {
            $0.assignmentId == mistakenID - 100
        })?.incorrectMeaningAnswers == 1)
    }

    @Test
    func consumedDashboardRequestCanBeIssuedByTheNextBatch() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        for _ in 0..<10 { try await answerCorrectlyAndAdvance(sut) }
        #expect(sut.consumeNavigationRequest() == .dashboard)
        #expect(sut.navigateToTab == nil)
        #expect(sut.consumeNavigationRequest() == nil)
        await sut.setWrapUpEnabled(true)
        for _ in 0..<2 { try await answerCorrectlyAndAdvance(sut) }
        #expect(sut.consumeNavigationRequest() == .dashboard)
        #expect(repository.submitReviewCalls.count == 12)
        #expect(sut.state == .complete)
    }

    @Test
    func lostResponsePreservesBatchAndBlocksSecondPostAcrossRelaunch() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        repository.submitReviewError = URLError(.timedOut)
        try await answerCorrectlyAndAdvance(sut)
        let mutation = try #require(repository.reviewMutations[1])
        #expect(mutation.phase == .reconciliationRequired)
        #expect(sut.wrapUpRemainingCount == 10)
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.wrapUpAssignmentIDs?.count == 10)
        let restored = makeSUT()
        await restored.load()
        await restored.next()
        await restored.checkSubmissionStatus()
        #expect(repository.submitReviewCalls.count == 1)
        #expect(restored.wrapUpRemainingCount == 10)
        #expect(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs == saved.wrapUpAssignmentIDs)
        #expect(repository.pendingReviews[1] != nil)
        #expect(restored.navigateToTab == nil)
    }

}

extension ReviewWrapUpBatchTests {
    @Test(arguments: [ReviewMutationPhase.accepted, .reconciliationRequired, .retryable, .prepared])
    func inferredPendingOutsideSelectedBatchFailsBeforePruningOrPersistence(phase: ReviewMutationPhase) async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        let frozen = try #require(repository.reviewSessionSnapshot)
        try #require(frozen.pendingCommitAssignmentID == nil)
        try #require(frozen.wrapUpAssignmentIDs == Array(1...10))
        let pending = PendingReviewSnapshot(
            assignmentID: 11, subjectID: 111, subjectType: "radical", hasReadings: false,
            meaningCompleted: true, readingCompleted: true,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now,
            originalAvailableAt: now, originalSRSStage: 1
        )
        let review = Review(
            id: 11, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 11, subjectID: 111,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
        repository.pendingReviews[11] = pending
        repository.reviewMutations[11] = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: 11, subjectID: 111, subjectType: "radical",
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: now
            ),
            phase: phase,
            acceptedResult: phase == .accepted
                ? ReviewMutationAcceptedResult(review: review, updatedAssignment: nil) : nil,
            updatedAt: now
        )
        repository.activeQueueItems["999-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: 999, subjectID: 9990, subjectType: "radical", questionType: "Meaning"
        )
        let mutationsBefore = repository.reviewMutations
        let activeBefore = repository.activeQueueItems
        let restored = makeSUT()

        await restored.load()

        if case .failed = restored.state {} else { Issue.record("Inferred pending membership must fail closed") }
        await restored.next()
        await restored.persistVisibleSessionFromView()
        #expect(repository.reviewSessionSnapshot == frozen)
        #expect(repository.pendingReviews[11] == pending)
        #expect(repository.reviewMutations == mutationsBefore)
        #expect(repository.activeQueueItems == activeBefore)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.acceptedMutationFinalizationAttemptCount == 0)
    }

    @Test
    func pendingFeedbackOutsideTheSelectedBatchFailsClosed() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        let valid = try #require(repository.reviewSessionSnapshot)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(valid)) as? [String: Any])
        json["wrapUpAssignmentIDs"] = Array(2...11)
        let damaged = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
        )
        repository.reviewSessionSnapshot = damaged
        let restored = makeSUT()
        await restored.load()
        if case .failed = restored.state {} else { Issue.record("Invalid batch membership must fail closed") }
        await restored.next()
        await restored.persistVisibleSessionFromView()
        #expect(repository.reviewSessionSnapshot == damaged)
        #expect(repository.pendingReviews[1] != nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func counterOnlyLegacyBatchUpgradesWithoutReshufflingOrLosingTheDraft() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let sut = makeSUT(seed: 14, shuffle: true)
        await sut.load()
        sut.userAnswer = "retained draft"
        await sut.setWrapUpEnabled(true)
        let saved = try #require(repository.reviewSessionSnapshot)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        json.removeValue(forKey: "wrapUpAssignmentIDs")
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
        )
        let restored = makeSUT(seed: 999, shuffle: true)
        await restored.load()
        #expect(restored.state == .ready)
        #expect(restored.userAnswer == "retained draft")
        #expect(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs == saved.wrapUpAssignmentIDs)
        #expect(repository.reviewSessionSnapshot?.currentItem == saved.currentItem)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == saved.unseenQueue)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == saved.queueRandomState)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func allStartedSubjectsFinishEvenWhenThereAreMoreThanTen() async throws {
        configureSubjects(count: 18, hasReadings: true)
        for id in 1...15 {
            repository.pendingReviews[id] = PendingReviewSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "kanji", hasReadings: true,
                meaningCompleted: true, readingCompleted: false,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
        }
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 15)
        for _ in 0..<15 { try await answerCorrectlyAndAdvance(sut) }
        #expect(sut.navigateToTab == .dashboard)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)) == Set(1...15))
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.remainingQuestionCount == 6)
    }

    @Test
    func oneStartedSubjectRetriesBothSidesWithoutArtificialFiller() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let sut = makeSUT()
        await sut.load()
        let subjectID = try #require(sut.currentSubject?.id)
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 1)
        await sut.next()
        for _ in 0..<2 {
            #expect(sut.currentSubject?.id == subjectID)
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.remainingQuestionCount == 22)
    }

    @Test
    func modeChangeDuringPostSaveRecountCannotSelectNineRemainingSubjects() async throws {
        configureSubjects(count: 12)
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 1, subjectID: 101,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
        let gate = WrapUpRecountGate()
        repository.beforeHalfCompletionCount = { await gate.hold() }
        let next = Task { await sut.next() }
        let held = await gate.waitUntilHeld()
        #expect(held)
        if held {
            await sut.setWrapUpEnabled(true)
            #expect(sut.isWrapUpEnabled == false)
            #expect(sut.isSubmitting)
        }
        await gate.release()
        await next.value
        repository.beforeHalfCompletionCount = nil
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 10)
        #expect(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs == Array(2...11))
        #expect(repository.submitReviewCalls.count == 1)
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

private actor WrapUpRecountGate {
    private var held = false
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?

    func hold() async {
        guard !released else { return }
        await withCheckedContinuation {
            continuation = $0
            held = true
        }
    }

    func waitUntilHeld() async -> Bool {
        for _ in 0..<200 {
            if held { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}
