import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewPromptOrderTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectRelationsRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: [ReviewPromptOrder.readingFirst, .meaningFirst])
    func pairsRespectSubjectPriorityAndWrapUp(order: ReviewPromptOrder) async throws {
        configure(Array(repeating: .kanji, count: 11))
        let sut = makeSession(order, shuffle: true, priority: .lowerLevelsFirst)
        await sut.load()
        await sut.setWrapUpEnabled(true)
        let first: ReviewSessionViewModel.QuestionType = order == .readingFirst ? .reading : .meaning
        for index in 0..<10 {
            let id = 111 - index
            try #require(sut.currentSubject?.id == id)
            #expect(sut.prompt?.questionType == first)
            try await answer(sut)
            #expect(sut.wrapUpRemainingCount == 10 - index)
            #expect(sut.currentSubject?.id == id)
            #expect(sut.prompt?.questionType == first.opposite)
            try await answer(sut)
            #expect(sut.wrapUpRemainingCount == 9 - index)
        }
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == 10)
        #expect(sut.currentSubject?.id == 101)
        #expect(sut.prompt?.questionType == first)
        #expect(sut.remainingQuestionCount == 2)
    }

    @Test(arguments: [false, true])
    func missedSideWaitsFiveQuestionsThenFinishesOnce(missedSecond: Bool) async throws {
        configure([.kanji] + Array(repeating: .radical, count: 5))
        let sut = makeSession(.readingFirst)
        await sut.load()
        if missedSecond { try await answer(sut) }
        try await answer(sut, correct: false)
        #expect(Set(repository.activeQueueItems.keys) == ["1-Meaning", "1-Reading"])
        for id in 102...106 {
            try #require(sut.currentSubject?.id == id)
            try await answer(sut)
        }
        #expect(sut.currentSubject?.id == 101)
        #expect(sut.prompt?.questionType == (missedSecond ? .meaning : .reading))
        if !missedSecond { try await answer(sut) }
        #expect(sut.prompt?.questionType == .meaning)
        try await answer(sut)
        #expect(sut.state == .complete)
        #expect(repository.activeQueueItems.isEmpty)
        #expect(repository.submitReviewCalls.count == 6)
        #expect(repository.submitReviewCalls.last?.incorrectReadingAnswers == (missedSecond ? 0 : 1))
        #expect(repository.submitReviewCalls.last?.incorrectMeaningAnswers == (missedSecond ? 1 : 0))
    }

    @Test
    func shortRetryRefreshesBothSidesWithoutFillerOrDuplicates() async throws {
        configure([.vocabulary])
        let sut = makeSession(.meaningFirst)
        await sut.load()
        for _ in 0..<2 {
            try #require(sut.prompt?.questionType == .meaning)
            try await answer(sut, correct: false)
            #expect(sut.remainingQuestionCount == 2)
        }
        try await answer(sut)
        #expect(sut.prompt?.questionType == .reading)
        try await answer(sut)
        #expect(sut.state == .complete)
        #expect(repository.submitReviewCalls.first?.incorrectMeaningAnswers == 2)
    }

    @Test(arguments: [false, true])
    func halfReviewsAndSingleQuestionsDoNotInventSides(meaningDone: Bool) async throws {
        configure([.kanji, .kanaVocabulary, .radical])
        repository.pendingReviews[1] = PendingReviewSnapshot(
            assignmentID: 1, subjectID: 101, subjectType: "kanji", hasReadings: true,
            meaningCompleted: meaningDone, readingCompleted: !meaningDone,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
        )
        let sut = makeSession(meaningDone ? .meaningFirst : .readingFirst)
        await sut.load()
        #expect(sut.remainingQuestionCount == 3)
        #expect(sut.prompt?.questionType == (meaningDone ? .reading : .meaning))
        try await answer(sut)
        for id in [102, 103] {
            #expect(sut.currentSubject?.id == id)
            #expect(sut.prompt?.questionType == .meaning)
            try await answer(sut)
        }
        #expect(sut.state == .complete)
        #expect(repository.submitReviewCalls.map(\.assignmentId) == [1, 2, 3])
    }

    @Test
    func prefetchPicksUpSettingsOnlyBeforeFirstUse() async throws {
        configure([.kanji, .kanji])
        let settings = MockStudySettingsRepository(settings: preferences(.spaced))
        let sut = makeSession(.spaced, settings: settings)
        await sut.prefetchIfNeeded()
        try #require(repository.reviewSessionSnapshot == nil)
        await settings.saveStudySettings(preferences(.readingFirst))
        await sut.refreshFeedbackPreferences()
        #expect(sut.prompt?.questionType == .reading)
        #expect(sut.remainingQuestionCount == 4)
        sut.userAnswer = "に"
        await settings.saveStudySettings(preferences(.spaced))
        await sut.refreshFeedbackPreferences()
        #expect(sut.userAnswer == "に")
        try await answer(sut)
        #expect(sut.currentSubject?.id == 101)
        #expect(sut.prompt?.questionType == .meaning)
        #expect(repository.startReviewSessionCallCount == 1)
    }

    @Test(arguments: [ReviewPromptOrder.readingFirst, .meaningFirst])
    func changingPrefetchedOrderExchangesOnlyTheTwoSides(order: ReviewPromptOrder) async throws {
        let initial: ReviewPromptOrder = order == .readingFirst ? .meaningFirst : .readingFirst
        let reference = ReviewPromptOrderTests()
        reference.configure([.kanji, .kanji])
        await reference.makeSession(initial, shuffle: true).load()
        let original = try #require(reference.repository.reviewSessionSnapshot)
        let first = try #require(original.currentItem)
        var expected = original.unseenQueue
        let index = try #require(expected.firstIndex { $0.assignmentID == first.assignmentID })
        let companion = expected[index]
        expected[index] = first

        configure([.kanji, .kanji])
        let settings = MockStudySettingsRepository(settings: preferences(initial))
        let sut = makeSession(initial, shuffle: true, settings: settings)
        await sut.prefetchIfNeeded()
        await settings.saveStudySettings(preferences(order))
        await sut.refreshFeedbackPreferences()
        await sut.persistVisibleSessionFromView()
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.currentItem == companion)
        #expect(saved.unseenQueue == expected)
        #expect(saved.queueRandomState == original.queueRandomState)
        #expect(repository.startReviewSessionCallCount == 1)

        try await answer(sut, advance: false)
        let resumed = try await relaunch()
        await resumed.undo()
        #expect(repository.reviewSessionSnapshot?.currentItem == companion)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == expected)
        let preferred: ReviewSessionViewModel.QuestionType = order == .readingFirst ? .reading : .meaning
        for _ in 0..<2 {
            let subjectID = try #require(resumed.currentSubject?.id)
            #expect(resumed.prompt?.questionType == preferred)
            try await answer(resumed)
            #expect(resumed.currentSubject?.id == subjectID)
            #expect(resumed.prompt?.questionType == preferred.opposite)
            try await answer(resumed)
        }
        #expect(resumed.state == .complete)
        #expect(repository.submitReviewCalls.map(\.assignmentId).sorted() == [1, 2])
        #expect(repository.pendingReviews.isEmpty)
    }

    @Test
    func savedPrefetchRejectsALateChangeEvenWithAnEmptyDraft() async throws {
        configure([.kanji, .kanji])
        let settings = MockStudySettingsRepository(settings: preferences(.meaningFirst))
        let sut = makeSession(.meaningFirst, settings: settings)
        await sut.prefetchIfNeeded()
        await sut.persistVisibleSessionFromView()
        let original = try #require(repository.reviewSessionSnapshot)
        await settings.saveStudySettings(preferences(.readingFirst))
        await sut.refreshFeedbackPreferences()
        await sut.persistVisibleSessionFromView()
        #expect(repository.reviewSessionSnapshot == original)
        #expect(sut.prompt?.questionType == .meaning)
    }

    @Test
    func legacySessionRemainsSpacedEvenAfterOptingIn() async throws {
        configure([.kanji, .kanji])
        let original = makeSession(.spaced)
        await original.load()
        let saved = try #require(repository.reviewSessionSnapshot)
        let data = try JSONEncoder().encode(saved)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["reviewPromptOrder"] == nil)
        let resumed = try await relaunch()
        #expect(resumed.prompt == original.prompt)
        try await answer(resumed)
        #expect(resumed.currentSubject?.id == 102)
    }

    @Test
    func retryDrawsMatchAcrossRepeatedRelaunches() async throws {
        let uninterrupted = try await retrySequence(relaunchEachTime: false)
        let resumed = try await ReviewPromptOrderTests().retrySequence(relaunchEachTime: true)
        #expect(resumed == uninterrupted)
    }

    private func retrySequence(relaunchEachTime: Bool) async throws -> [ReviewSessionPromptKeySnapshot] {
        configure(Array(repeating: .kanji, count: 12))
        var sut = makeSession(.readingFirst, shuffle: true)
        await sut.load()
        var sequence: [ReviewSessionPromptKeySnapshot] = []
        for index in 0..<20 {
            let key = try #require(repository.reviewSessionSnapshot?.currentItem?.key)
            sequence.append(key)
            try await answer(sut, correct: index >= 6, advance: false)
            if relaunchEachTime { sut = try await relaunch() }
            await sut.next()
        }
        return sequence
    }

    @Test
    func undoAndRelaunchRestoreThePairAndRandomDraws() async throws {
        configure(Array(repeating: .kanji, count: 8))
        let sut = makeSession(.readingFirst, shuffle: true)
        await sut.load()
        try await answer(sut, correct: false)
        let first = try #require(repository.reviewSessionSnapshot)
        try await answer(sut, advance: false)
        let resumed = try await relaunch()
        await resumed.undo()
        #expect(repository.reviewSessionSnapshot?.currentItem == first.currentItem)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == first.unseenQueue)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == first.queueRandomState)
        try await answer(resumed, advance: false)
        let feedback = try await relaunch()
        await feedback.next()
        #expect(feedback.currentSubject?.id == first.currentItem?.subjectID)
        #expect(feedback.prompt?.questionType == .meaning)
        try await answer(feedback, advance: false)
        let completed = try await relaunch()
        await completed.undo()
        #expect(completed.prompt?.questionType == .meaning)
        #expect(repository.reviewSessionSnapshot?.reviewPromptOrder == .readingFirst)
        try await answer(completed)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(completed.prompt?.questionType == .reading)
    }

    @Test
    func closingAccountBetweenSidesCannotServeTheOldCompanion() async throws {
        configure([.kanji, .kanji])
        let original = makeSession(.readingFirst)
        await original.load()
        try await answer(original, advance: false)
        let saved = try #require(repository.reviewSessionSnapshot)
        _ = await original.cancelAndDrainAccountEffects()
        await original.next()
        #expect(repository.reviewSessionSnapshot == saved)

        let other = ReviewPromptOrderTests()
        other.configure([.kanji, .kanji])
        let replacement = other.makeSession(.spaced)
        await replacement.load()
        #expect(replacement.remainingQuestionCount == 4)
        try await other.answer(replacement)
        #expect(replacement.currentSubject?.id == 102)
        #expect(repository.reviewSessionSnapshot == saved)
    }

    @Test
    func failedWriteCannotAdvanceOrLeaveACompanionAfterExit() async throws {
        configure([.kanji, .kanji])
        let sut = makeSession(.readingFirst)
        await sut.load()
        repository.persistReviewAnswerError = NetworkError.noConnection
        sut.userAnswer = "にち"
        await sut.submitCurrentAnswer()
        await sut.next()
        #expect(sut.phase == .answering)
        #expect(sut.submissionError != nil)
        #expect(sut.remainingQuestionCount == 4)
        #expect(repository.pendingReviews.isEmpty)
        await sut.returnToToday()
        #expect(repository.reviewSessionSnapshot == nil)
        repository.persistReviewAnswerError = nil
        repository.mockAssignments.removeFirst()
        await sut.load()
        #expect(sut.currentSubject?.id == 102)
        #expect(sut.prompt?.questionType == .reading)
        #expect(sut.remainingQuestionCount == 2)
    }

    @Test
    func settingAsideAnUncertainSubmissionKeepsOnlyTheNextPair() async throws {
        configure([.kanji, .kanji])
        let sut = makeSession(.readingFirst)
        await sut.load()
        try await answer(sut)
        repository.submitReviewError = NetworkError.noConnection
        try await answer(sut)
        try #require(sut.canContinuePastUnconfirmedReview)
        await sut.continuePastUnconfirmedReview()
        #expect(sut.currentSubject?.id == 102)
        #expect(sut.prompt?.questionType == .reading)
        #expect(sut.remainingQuestionCount == 2)
        #expect(repository.submitReviewCalls.count == 1)
        let resumed = try await relaunch()
        try await answer(resumed)
        #expect(resumed.currentSubject?.id == 102)
        #expect(resumed.prompt?.questionType == .meaning)
    }

    @Test
    func finishPendingOnlyIgnoresUnseenPairs() async throws {
        configure([.kanji, .kanji])
        let sut = makeSession(.readingFirst)
        await sut.load()
        try await answer(sut)
        await sut.setTimerModeEnabled(true)
        #expect(sut.remainingQuestionCount == 1)
        #expect(sut.prompt?.questionType == .meaning)
        try await answer(sut)
        #expect(sut.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.map(\.assignmentId) == [1])
    }

    private func relaunch() async throws -> ReviewSessionViewModel {
        let saved = try #require(repository.reviewSessionSnapshot)
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONEncoder().encode(saved)
        )
        let resumed = makeSession(.meaningFirst)
        await resumed.load()
        try #require(resumed.state == .ready)
        return resumed
    }

    private func preferences(
        _ order: ReviewPromptOrder, priority: ReviewPresentationOrder = .shuffled
    ) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 5, reviewPresentationOrder: priority,
            reviewPromptOrder: order, undoButtonEnabled: true, lastSyncDate: nil
        )
    }

    private func makeSession(
        _ order: ReviewPromptOrder, shuffle: Bool = false,
        priority: ReviewPresentationOrder = .shuffled, settings: MockStudySettingsRepository? = nil
    ) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: subjects, studyMaterialRepository: MockStudyMaterialRepository(),
            settingsRepository: settings ?? MockStudySettingsRepository(settings: preferences(order, priority: priority)),
            shufflesInitialQueue: shuffle, queueRandomSeed: shuffle ? 17 : 99, now: { now }
        )
    }

    private func answer(
        _ sut: ReviewSessionViewModel, correct: Bool = true, advance: Bool = true
    ) async throws {
        try #require(sut.phase == .answering)
        let id = try #require(sut.currentSubject?.id)
        let reading = sut.prompt?.questionType == .reading
        sut.userAnswer = reading ? (correct ? "にち" : "ばなな") : (correct ? "Sun" : "wrong")
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        try #require(sut.lastAnswerCorrect == correct)
        let pending = try #require(repository.pendingReviews[id - 100])
        repository.mockReview = Review(
            id: pending.assignmentID, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: pending.updatedAt, assignmentID: pending.assignmentID, subjectID: id,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers
            )
        )
        if advance { await sut.next() }
    }

    private func configure(_ types: [SubjectType]) {
        repository.mockAssignments = types.enumerated().map { offset, type in
            let id = offset + 1
            let hasReadings = type == .kanji || type == .vocabulary
            subjects.subjectsByID[id + 100] = SubjectSnapshot(
                id: id + 100, object: type.rawValue, characters: "日", slug: "sun-\(id)", level: 60 - id,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: hasReadings ? [ReadingSnapshot(
                    reading: "にち", primary: true, acceptedAnswer: true, type: type == .kanji ? "onyomi" : nil
                )] : []
            )
            return AssignmentSnapshot(
                id: id, subjectID: id + 100, subjectType: type, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
    }
}
