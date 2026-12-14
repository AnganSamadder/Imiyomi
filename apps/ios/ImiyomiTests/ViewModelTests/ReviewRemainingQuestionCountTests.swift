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

    @Test(arguments: [ReviewSessionViewModel.QuestionType.meaning, .reading])
    func questionKindGuidanceSurvivesRelaunchWithoutRegrading(
        requested: ReviewSessionViewModel.QuestionType
    ) async throws {
        configureSubject(hasReadings: true)
        let reading = requested == .reading
        let pending = PendingReviewSnapshot(
            assignmentID: 51, subjectID: 151, subjectType: "kanji", hasReadings: true,
            meaningCompleted: reading, readingCompleted: !reading,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
        )
        repository.pendingReviews[51] = pending
        let original = makeSUT()
        await original.load()
        try #require(original.prompt?.questionType == requested)
        let draft = answer(for: requested.opposite)
        original.userAnswer = draft
        await original.submitCurrentAnswer()

        let legacy = reading
            ? "WaniKani is looking for the reading, not the meaning. Try the reading again."
            : "WaniKani is looking for the meaning, not the reading. Try the meaning again."
        let message = reading ? "That’s the meaning. Try the Japanese reading."
            : "That’s the reading. Try the English meaning."
        let practice: ExtraStudyRetryGuidance = reading ? .useReadingNotMeaning : .useMeaningNotReading
        #expect(practice.message == message)
        #expect(original.answerFeedbackText == message)
        try #require(repository.reviewSessionSnapshot?.answerFeedbackHint == legacy)

        let restored = makeSUT()
        await restored.load()
        #expect(restored.prompt == original.prompt)
        #expect(restored.answerCorrection == .questionKind)
        #expect(restored.answerFeedbackText == message)
        #expect(restored.userAnswer == draft)
        #expect(restored.phase == .answering)
        #expect(restored.attemptHistory.isEmpty)
        #expect(repository.pendingReviews[51] == pending)
        #expect(repository.persistReviewAnswerAttemptCount == 0)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test func forgivenMeaningTypoPreservesCorrectFeedbackAcrossRelaunchAndUndo() async throws {
        configureSubject(hasReadings: false)
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "suun"
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.answerFeedbackHint == "Your spelling was a bit off. Check the meaning to make sure you are correct.")
        #expect(sut.answerCorrection == nil)
        #expect(sut.answerFeedbackText == sut.answerFeedbackHint)
        #expect(sut.remainingQuestionCount == 0)
        #expect(sut.completionSummary.correct == 1)
        #expect(sut.completionSummary.incorrect == 0)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.phase == .feedback)
        #expect(restored.lastAnswerCorrect == true)
        #expect(restored.answerFeedbackHint == sut.answerFeedbackHint)
        #expect(restored.completionSummary.incorrect == 0)
        await restored.undo()
        #expect(restored.phase == .answering)
        #expect(restored.completionSummary.answers == 0)
        #expect(restored.remainingQuestionCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test(arguments: ["ところ", "トコロ", "tokoro", "しよ", "cおvえr", "しょr"])
    func readingCorrectionPreservesQueueMistakesWrapUpAndRelaunch(answer: String) async throws {
        configureSubject(hasReadings: true)
        let subject = SubjectSnapshot(
            id: 151, object: "kanji", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [
                ReadingSnapshot(reading: "しょ", primary: true, acceptedAnswer: true, type: "onyomi"),
                ReadingSnapshot(reading: "ところ", primary: false, acceptedAnswer: false, type: "kunyomi")
            ]
        )
        subjects.subjectsByID[151] = subject
        relations.subjectsByID[151] = subject
        repository.pendingReviews[51] = PendingReviewSnapshot(
            assignmentID: 51, subjectID: 151, subjectType: "kanji", hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
        )
        let sut = makeSUT()
        await sut.load()
        try #require(sut.prompt?.questionType == .reading)
        await sut.setWrapUpEnabled(true)
        let beforeQueue = repository.activeQueueItems
        let beforePending = repository.pendingReviews[51]
        sut.userAnswer = answer
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .answering)
        #expect(sut.lastAnswerCorrect == nil)
        #expect(sut.answerCorrection == .retryGuidance)
        #expect(!sut.canUndo)
        #expect(sut.remainingQuestionCount == 1)
        #expect(sut.wrapUpRemainingCount == 1)
        #expect(sut.completionSummary.answers == 0)
        #expect(repository.activeQueueItems == beforeQueue)
        #expect(repository.pendingReviews[51] == beforePending)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT()
        await restored.load()
        #expect(restored.phase == .answering)
        #expect(restored.answerCorrection == .retryGuidance)
        #expect(restored.userAnswer == answer)
        #expect(restored.wrapUpRemainingCount == 1)
        restored.userAnswer = "しょ"
        await restored.submitCurrentAnswer()
        #expect(restored.lastAnswerCorrect == true)
        #expect(restored.completionSummary.incorrect == 0)
    }

    @Test
    func feedbackVisibilityRefreshPreservesTheGradedQuestionAndQueue() async throws {
        configureSubject(hasReadings: false)
        let settings = MockStudySettingsRepository(settings: StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil
        ))
        let sut = makeSUT(settings: settings)
        await sut.load()
        #expect(sut.shouldShowCorrectAnswer)
        sut.userAnswer = "banana"
        await sut.submitCurrentAnswer()
        let before = repository.reviewSessionSnapshot
        await settings.saveStudySettings(StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true,
            reviewCorrectAnswerVisible: false, lastSyncDate: nil
        ))
        await sut.refreshFeedbackPreferences()
        #expect(sut.shouldShowCorrectAnswer == false)
        #expect(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == false)
        #expect(repository.reviewSessionSnapshot == before)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT(settings: settings)
        await restored.load()
        #expect(restored.shouldShowCorrectAnswer == false)
    }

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

    @Test(arguments: [ReviewSessionViewModel.QuestionType.meaning, .reading])
    func completedPairedRetryDropsCompanionBeforeAcceptanceAndRelaunch(
        previouslyCorrect: ReviewSessionViewModel.QuestionType
    ) async throws {
        let sut = try await loadPairedRetry(previouslyCorrect: previouslyCorrect)
        sut.userAnswer = answer(for: previouslyCorrect.opposite)
        await sut.submitCurrentAnswer()

        try #require(sut.phase == .feedback)
        #expect(sut.remainingQuestionCount == 0)
        #expect(repository.activeQueueItems.isEmpty)
        #expect(repository.reviewSessionSnapshot?.activeQueue.isEmpty == true)
        #expect(repository.reviewSessionSnapshot?.readyOrder.isEmpty == true)
        #expect(repository.reviewSessionSnapshot?.delayedOrder?.isEmpty == true)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.phase == .feedback)
        #expect(restored.remainingQuestionCount == 0)

        await restored.next()

        #expect(restored.state == .complete)
        #expect(restored.prompt == nil)
        #expect(restored.remainingQuestionCount == 0)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.submitReviewCalls.first?.incorrectMeaningAnswers
            == (previouslyCorrect == .reading ? 1 : 0))
        #expect(repository.submitReviewCalls.first?.incorrectReadingAnswers
            == (previouslyCorrect == .meaning ? 1 : 0))
        let completed = makeSUT()
        await completed.load()
        #expect(completed.state == .complete)
        #expect(completed.prompt == nil)
        #expect(repository.submitReviewCalls.count == 1)
    }

    @Test(arguments: [ReviewSessionViewModel.QuestionType.meaning, .reading])
    func undoOfCompletedPairedRetryRestoresExactCompanionAcrossRelaunch(
        previouslyCorrect: ReviewSessionViewModel.QuestionType
    ) async throws {
        let sut = try await loadPairedRetry(previouslyCorrect: previouslyCorrect)
        let before = try #require(repository.reviewSessionSnapshot)
        let beforeActive = repository.activeQueueItems
        let beforePending = repository.pendingReviews[51]
        sut.userAnswer = answer(for: previouslyCorrect.opposite)
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(repository.activeQueueItems.isEmpty)
        let restored = makeSUT()
        await restored.load()

        await restored.undo()

        try #require(restored.phase == .answering)
        #expect(restored.prompt?.questionType == previouslyCorrect.opposite)
        #expect(repository.activeQueueItems == beforeActive)
        #expect(repository.pendingReviews[51] == beforePending)
        let undone = try #require(repository.reviewSessionSnapshot)
        #expect(undone.activeQueue == before.activeQueue)
        #expect(undone.readyOrder == before.readyOrder)
        #expect(undone.delayedOrder == before.delayedOrder)
        #expect(undone.pendingCommitAssignmentID == nil)
        #expect(repository.submitReviewCalls.isEmpty)
        let resumed = makeSUT()
        await resumed.load()
        try #require(resumed.phase == .answering)
        #expect(resumed.prompt?.questionType == previouslyCorrect.opposite)
        #expect(resumed.remainingQuestionCount == 2)
        resumed.userAnswer = answer(for: previouslyCorrect.opposite)
        await resumed.submitCurrentAnswer()
        #expect(repository.activeQueueItems.isEmpty)
        await resumed.next()
        #expect(resumed.state == .complete)
        #expect(repository.submitReviewCalls.count == 1)
    }

    @Test(arguments: [ReviewSessionViewModel.QuestionType.meaning, .reading])
    func failedPairedCompletionWritePreservesCompanionAndProgressAcrossRelaunch(
        previouslyCorrect: ReviewSessionViewModel.QuestionType
    ) async throws {
        let sut = try await loadPairedRetry(previouslyCorrect: previouslyCorrect)
        let before = try #require(repository.reviewSessionSnapshot)
        let beforeActive = repository.activeQueueItems
        let beforePending = repository.pendingReviews[51]
        repository.persistReviewAnswerError = NSError(domain: "SyntheticAnswerWriteFailure", code: 1)
        sut.userAnswer = answer(for: previouslyCorrect.opposite)

        await sut.submitCurrentAnswer()

        #expect(sut.phase == .answering)
        #expect(sut.lastAnswerCorrect == nil)
        #expect(sut.remainingQuestionCount == 2)
        #expect(repository.activeQueueItems == beforeActive)
        #expect(repository.pendingReviews[51] == beforePending)
        let failed = try #require(repository.reviewSessionSnapshot)
        #expect(failed.activeQueue == before.activeQueue)
        #expect(failed.readyOrder == before.readyOrder)
        #expect(failed.delayedOrder == before.delayedOrder)
        #expect(failed.pendingCommitAssignmentID == nil)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT()
        await restored.load()
        try #require(restored.phase == .answering)
        #expect(restored.prompt?.questionType == previouslyCorrect.opposite)
        #expect(restored.remainingQuestionCount == 2)
        repository.persistReviewAnswerError = nil

        await restored.submitCurrentAnswer()
        #expect(repository.activeQueueItems.isEmpty)
        await restored.next()
        #expect(restored.state == .complete)
        #expect(repository.submitReviewCalls.count == 1)
    }

    @Test(arguments: ["こく", "コク", "koku"])
    func vocabularyKanjiReadingWarningPreservesGradingQueueAndRelaunch(answer: String) async throws {
        configureCountryVocabulary()
        let sut = makeSUT()
        await sut.load()
        try #require(sut.prompt?.questionType == .reading)
        await sut.setWrapUpEnabled(true)
        let beforeQueue = repository.activeQueueItems
        let beforePending = repository.pendingReviews[51]
        let beforeReads = relations.fetchSubjectDetailsCalls
        #expect(relations.fetchCachedSubjectDetailsCalls == [[501]])
        sut.userAnswer = answer

        await sut.submitCurrentAnswer()

        #expect(sut.phase == .answering)
        #expect(sut.lastAnswerCorrect == nil)
        #expect(sut.answerCorrection == .retryGuidance)
        #expect(sut.answerFeedbackHint == "That is a kanji reading. This question asks for the vocabulary reading. Try again.")
        #expect(sut.userAnswer == answer)
        #expect(sut.remainingQuestionCount == 1)
        #expect(sut.wrapUpRemainingCount == 1)
        #expect(sut.completionSummary.answers == 0)
        #expect(repository.activeQueueItems == beforeQueue)
        #expect(repository.pendingReviews[51] == beforePending)
        #expect(repository.persistReviewAnswerAttemptCount == 0)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(relations.fetchSubjectDetailsCalls == beforeReads)
        #expect(relations.fetchCachedSubjectDetailsCalls == [[501]])

        let restored = makeSUT()
        await restored.load()
        #expect(restored.phase == .answering)
        #expect(restored.answerCorrection == .retryGuidance)
        #expect(restored.userAnswer == answer)
        restored.userAnswer = "くに"
        await restored.submitCurrentAnswer()
        #expect(restored.lastAnswerCorrect == true)
        #expect(restored.completionSummary.incorrect == 0)
    }

    @Test(arguments: [false, true])
    func unavailableKanjiContextPreservesOrdinaryIncorrectGrading(cacheFailure: Bool) async throws {
        configureCountryVocabulary()
        if cacheFailure {
            relations.cachedReadError = NetworkError.noConnection
        } else {
            relations.subjectsByID[501] = nil
        }
        let sut = makeSUT()
        await sut.load()
        try #require(sut.state == .ready)
        sut.userAnswer = "こく"
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == false)
        #expect(sut.completionSummary.incorrect == 1)
        #expect(repository.pendingReviews[51]?.incorrectReadingAnswers == 1)
        #expect(relations.fetchCachedSubjectDetailsCalls == [[501]])
        #expect(relations.fetchSubjectDetailsCalls == [[151]])
    }

    @Test
    func compoundPartialReadingDoesNotPrefetchContextOrReceiveAWarning() async throws {
        configureCountryVocabulary(characters: "中国", reading: "ちゅうごく")
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "こく"
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == false)
        #expect(sut.answerCorrection == nil)
        #expect(relations.fetchCachedSubjectDetailsCalls.isEmpty)
    }

    private func configureCountryVocabulary(characters: String = "国", reading: String = "くに") {
        configureSubject(hasReadings: true)
        repository.mockAssignments = [AssignmentSnapshot(
            id: 51, subjectID: 151, subjectType: .vocabulary, srsStage: 1,
            availableAt: now, unlockedAt: now, startedAt: now,
            passedAt: nil, burnedAt: nil, hidden: false
        )]
        let subject = SubjectSnapshot(
            id: 151, object: "vocabulary", characters: characters, slug: "country", level: 6,
            meanings: [MeaningSnapshot(meaning: "Country", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: reading, primary: true, acceptedAnswer: true)],
            componentSubjectIDs: [501]
        )
        subjects.subjectsByID[151] = subject
        relations.subjectsByID[151] = subject
        relations.subjectsByID[501] = SubjectSnapshot(
            id: 501, object: "kanji", characters: "国", slug: "country-kanji", level: 6,
            meanings: [], readings: [ReadingSnapshot(reading: "こく", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        repository.pendingReviews[51] = PendingReviewSnapshot(
            assignmentID: 51, subjectID: 151, subjectType: "vocabulary", hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
        )
    }

    private func loadPairedRetry(
        previouslyCorrect: ReviewSessionViewModel.QuestionType
    ) async throws -> ReviewSessionViewModel {
        configureSubject(hasReadings: true)
        repository.pendingReviews[51] = PendingReviewSnapshot(
            assignmentID: 51, subjectID: 151, subjectType: "kanji", hasReadings: true,
            meaningCompleted: previouslyCorrect == .meaning,
            readingCompleted: previouslyCorrect == .reading,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
        )
        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now, assignmentID: 51, subjectID: 151,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: previouslyCorrect == .reading ? 1 : 0,
                incorrectReadingAnswers: previouslyCorrect == .meaning ? 1 : 0
            )
        )
        let sut = makeSUT()
        await sut.load()
        try #require(sut.prompt?.questionType == previouslyCorrect.opposite)
        sut.userAnswer = "banana"
        await sut.submitCurrentAnswer()
        try #require(sut.lastAnswerCorrect == false)
        try #require(repository.activeQueueItems.count == 2)
        await sut.next()
        try #require(sut.phase == .answering)
        try #require(sut.prompt?.questionType == previouslyCorrect.opposite)
        return sut
    }

    private func answer(for questionType: ReviewSessionViewModel.QuestionType) -> String {
        questionType == .meaning ? "Sun" : "にち"
    }

    private func makeSUT(settings: MockStudySettingsRepository? = nil) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjects,
            subjectRelationsRepository: relations,
            studyMaterialRepository: materials,
            settingsRepository: settings,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            // These completion tests need the failed side before its companion.
            queueRandomSeed: 2,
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
