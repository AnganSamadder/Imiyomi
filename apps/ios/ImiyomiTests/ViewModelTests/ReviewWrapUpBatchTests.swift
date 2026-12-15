import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewWrapUpBatchTests {
    let repository = MockReviewSessionRepository()
    let subjects = MockSubjectDetailRepository()
    let relations = MockSubjectRelationsRepository()
    let materials = MockStudyMaterialRepository()
    let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: [0, 1, 4, 9, 10])
    func activationFillsTenIncludingExistingHalfReviews(startedCount: Int) async throws {
        configureSubjects(count: 14, hasReadings: true)
        for id in 1..<(startedCount + 1) {
            repository.pendingReviews[id] = PendingReviewSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "kanji", hasReadings: true,
                meaningCompleted: true, readingCompleted: false,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
        }
        let sut = makeSUT(seed: 29, shuffle: true)
        await sut.load()
        let current = try #require(repository.reviewSessionSnapshot?.currentItem)
        await sut.setWrapUpEnabled(true)
        let selected = Set(try #require(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs))
        #expect(sut.wrapUpRemainingCount == 10)
        #expect(Set(1..<(startedCount + 1)).isSubset(of: selected))
        #expect(selected.contains(current.assignmentID))
        for _ in 0..<24 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
            #expect(sut.wrapUpRemainingCount == 10 - repository.submitReviewCalls.count)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)) == selected)
        #expect(repository.pendingReviews.isEmpty)
    }

    @Test(arguments: [UInt64(0), 1, 8, 31])
    func normalServingNeverOpensAnEleventhUnfinishedSubject(seed: UInt64) async throws {
        configureSubjects(count: 30, hasReadings: true)
        var sut = makeSUT(seed: seed, shuffle: true, ttl: 1000)
        await sut.load()
        for index in 0..<60 {
            sut.userAnswer = sut.prompt?.questionType == .reading ? "ばなな" : "wrong"
            await sut.submitCurrentAnswer()
            await sut.next()
            let snapshot = try #require(repository.reviewSessionSnapshot)
            let open = Set(repository.pendingReviews.keys).union(snapshot.currentItem.map { [$0.assignmentID] } ?? [])
            try #require(open.count <= 10, "Serving must drain started work at capacity")
            if index == 29 {
                sut = makeSUT(seed: 999, shuffle: true, ttl: 1000)
                await sut.load()
            }
        }
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 10)
        for _ in 0..<24 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(repository.submitReviewCalls.count == 10)
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.navigateToTab == .dashboard)
    }

    @Test(arguments: [1, 2, 9, 10, 11], [false, true])
    func shortQueuesCountSubjectsAndStopAtTheAvailableBoundary(count: Int, hasReadings: Bool) async throws {
        configureSubjects(count: count, hasReadings: hasReadings)
        let sut = makeSUT(seed: 8, shuffle: true)
        await sut.load()
        await sut.setWrapUpEnabled(true)
        let target = min(10, count)
        #expect(sut.wrapUpRemainingCount == target)
        for _ in 0..<24 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
            #expect(sut.wrapUpRemainingCount == target - repository.submitReviewCalls.count)
        }
        #expect(repository.submitReviewCalls.count == target)
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.navigateToTab == .dashboard)
        #expect(sut.state == (count <= 10 ? .complete : .ready))
    }

    @Test
    func emptyQueueCannotEnableWrapUp() async {
        let sut = makeSUT()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        #expect(sut.state == .empty)
        #expect(sut.isWrapUpEnabled == false)
        #expect(sut.wrapUpRemainingCount == 0)
    }

    @Test
    func failedModeSaveRollsBackAndCancelReactivationStartsANewTen() async throws {
        configureSubjects(count: 14)
        let sut = makeSUT()
        await sut.load()
        repository.saveReviewSessionError = URLError(.cannotWriteToFile)
        await sut.setWrapUpEnabled(true)
        #expect(sut.isWrapUpEnabled == false)
        #expect(sut.wrapUpRemainingCount == 0)
        repository.saveReviewSessionError = nil
        await sut.setWrapUpEnabled(true)
        for _ in 0..<3 { try await answerCorrectlyAndAdvance(sut) }
        #expect(sut.wrapUpRemainingCount == 7)
        let saved = try #require(repository.reviewSessionSnapshot)
        repository.saveReviewSessionError = URLError(.cannotWriteToFile)
        await sut.setWrapUpEnabled(false)
        #expect(sut.isWrapUpEnabled)
        #expect(sut.wrapUpRemainingCount == 7)
        #expect(repository.reviewSessionSnapshot == saved)
        repository.saveReviewSessionError = nil
        await sut.setWrapUpEnabled(false)
        await sut.setWrapUpEnabled(true)
        #expect(sut.wrapUpRemainingCount == 10)
        #expect(repository.submitReviewCalls.count == 3)
    }

    @Test
    func acceptingReviewsReopensCapacityUntilTheNormalQueueFinishes() async throws {
        configureSubjects(count: 30, hasReadings: true)
        for id in 1...10 {
            repository.pendingReviews[id] = PendingReviewSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "kanji", hasReadings: true,
                meaningCompleted: true, readingCompleted: false,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
            repository.activeQueueItems["\(id)-Reading"] = ActiveQueueItemSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "kanji", questionType: "Reading"
            )
        }
        let sut = makeSUT(seed: 8, shuffle: true, ttl: 1000)
        await sut.load()
        for _ in 0..<60 where sut.state == .ready {
            let current = try #require(repository.reviewSessionSnapshot?.currentItem)
            let open = Set(repository.pendingReviews.keys).union([current.assignmentID])
            #expect(open.count <= 10)
            if current.assignmentID > 10 { #expect(repository.submitReviewCalls.isEmpty == false) }
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.state == .complete)
        #expect(sut.isWrapUpEnabled == false)
        #expect(repository.submitReviewCalls.count == 30)
        #expect(repository.pendingReviews.isEmpty)
    }

    @Test
    func restoredLegacyOverflowKeepsDelayedRetriesAndAllSavedMistakes() async throws {
        configureSubjects(count: 15, hasReadings: true)
        for id in 1...12 {
            repository.pendingReviews[id] = PendingReviewSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "kanji", hasReadings: true,
                meaningCompleted: false, readingCompleted: false,
                incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: now
            )
            for question in ["Meaning", "Reading"] {
                repository.activeQueueItems["\(id)-\(question)"] = ActiveQueueItemSnapshot(
                    assignmentID: id, subjectID: id + 100, subjectType: "kanji", questionType: question
                )
            }
        }
        let initial = makeSUT(seed: 8, shuffle: true, ttl: 1000)
        await initial.load()
        let saved = try #require(repository.reviewSessionSnapshot)
        let restored = makeSUT(seed: 999, shuffle: true, ttl: 1000)
        await restored.load()
        #expect(repository.reviewSessionSnapshot?.queueRandomState == saved.queueRandomState)
        #expect(repository.reviewSessionSnapshot?.currentItem == saved.currentItem)
        await restored.setWrapUpEnabled(true)
        #expect(restored.wrapUpRemainingCount == 12)
        for _ in 0..<28 where restored.navigateToTab == nil {
            try #require((restored.currentSubject?.id ?? 0) <= 112)
            try await answerCorrectlyAndAdvance(restored)
        }
        #expect(restored.navigateToTab == .dashboard)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)) == Set(1...12))
        #expect(repository.submitReviewCalls.allSatisfy { $0.incorrectMeaningAnswers == 1 })
        #expect(repository.pendingReviews.isEmpty)
        #expect(restored.remainingQuestionCount == 6)
    }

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
        #expect(sut.wrapUpRemainingCount == 10)
        #expect(repository.reviewSessionSnapshot?.currentItem == current)
        #expect(sut.userAnswer == "retained input")
        for _ in 0..<24 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 10)
        #expect(repository.pendingReviews.isEmpty)
        #expect(sut.remainingQuestionCount == 4)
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
        #expect(sut.wrapUpRemainingCount == 10)
        #expect(sut.pendingHalfCompletionCount == 0)
        for _ in 0..<12 where sut.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(Set(repository.submitReviewCalls.map(\.assignmentId)) == Set(1...10))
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
        #expect(restored.wrapUpRemainingCount == 10)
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
    func legacyOverflowDrainsWithoutDiscardingPreviouslySavedHalfReviews() async throws {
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
    func oneRemainingSubjectRetriesBothSidesWithoutArtificialFiller() async throws {
        configureSubjects(count: 1, hasReadings: true)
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
        #expect(sut.remainingQuestionCount == 0)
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

    func makeSUT(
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

    func answerCorrectlyAndAdvance(_ sut: ReviewSessionViewModel) async throws {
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

    func configureSubjects(count: Int, hasReadings: Bool = false) {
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
    var held = false
    var released = false
    var continuation: CheckedContinuation<Void, Never>?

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
