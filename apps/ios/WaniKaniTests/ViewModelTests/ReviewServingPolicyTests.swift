import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewServingPolicyTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func mistakeWaitsForFiveOtherQuestionsWhenWorkIsAvailable() async throws {
        configureSubjects(count: 10)
        let sut = makeSUT()
        await sut.load()
        try await answerCorrectlyAndAdvance(sut)
        let failedSubject = try #require(sut.currentSubject?.id)
        sut.userAnswer = "incorrect"
        await sut.submitCurrentAnswer()
        try #require(sut.lastAnswerCorrect == false)
        await sut.next()

        for interveningQuestion in 1...5 {
            #expect(sut.currentSubject?.id != failedSubject,
                    "Retry arrived before five other questions, at question \(interveningQuestion)")
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(repository.pendingReviews[failedSubject - 100]?.incorrectMeaningAnswers == 1)
        let afterFiveQuestions = try #require(repository.reviewSessionSnapshot)
        let retryKey = ReviewSessionPromptKeySnapshot(
            assignmentID: failedSubject - 100, questionType: "Meaning"
        )
        #expect(afterFiveQuestions.stepCount == 7)
        #expect(afterFiveQuestions.readyOrder.contains(retryKey) ||
                afterFiveQuestions.currentItem?.key == retryKey)
    }

    @Test
    func meaningAndReadingDoNotAppearBackToBackWhenAnotherWordIsAvailable() async throws {
        configureSubjects(count: 2, hasReadings: true)
        let sut = makeSUT()
        await sut.load()
        let firstSubject = try #require(sut.currentSubject?.id)
        try await answerCorrectlyAndAdvance(sut)

        #expect(sut.currentSubject?.id != firstSubject)
        #expect(sut.remainingQuestionCount == 3)
    }

    @Test
    func eligiblePoolsAreMixedFairlyAndReadyRetriesAreNotFIFO() async throws {
        configureSubjects(count: 12)
        for id in 1...6 {
            repository.activeQueueItems["\(id)-Meaning"] = ActiveQueueItemSnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "radical", questionType: "Meaning"
            )
        }
        var activeSelections = 0
        var selectedRetries: Set<Int> = []
        for seed in UInt64(0)..<64 {
            repository.reviewSessionSnapshot = nil
            let sut = makeSUT(seed: seed, ttl: 0)
            await sut.load()
            let current = try #require(repository.reviewSessionSnapshot?.currentItem)
            if repository.reviewSessionSnapshot?.currentPromptSource == "active" {
                activeSelections += 1
                selectedRetries.insert(current.assignmentID)
            }
        }
        #expect((20...44).contains(activeSelections))
        #expect(selectedRetries == Set(1...6))
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func freshQueueIsShuffledBySeedWithoutLosingPrompts() async throws {
        configureSubjects(count: 12, hasReadings: true)
        let first = makeSUT(seed: 1, shuffle: true)
        await first.load()
        let firstSnapshot = try #require(repository.reviewSessionSnapshot)
        repository.reviewSessionSnapshot = nil
        let second = makeSUT(seed: 2, shuffle: true)
        await second.load()
        let secondSnapshot = try #require(repository.reviewSessionSnapshot)
        let firstCurrent = try #require(firstSnapshot.currentItem)
        let secondCurrent = try #require(secondSnapshot.currentItem)
        let firstKeys = [firstCurrent.key] + firstSnapshot.unseenQueue.map(\.key)
        let secondKeys = [secondCurrent.key] + secondSnapshot.unseenQueue.map(\.key)
        #expect(firstKeys != secondKeys)
        #expect(Set(firstKeys) == Set(secondKeys))
        #expect(firstKeys.count == 24)
    }

    @Test(arguments: [false, true])
    func relaunchAndUndoPreserveFutureRandomSelections(undoOnce: Bool) async throws {
        let uninterrupted = try await randomSequence(relaunch: false, undoOnce: undoOnce)
        let resumed = try await randomSequence(relaunch: true, undoOnce: undoOnce)
        #expect(resumed == uninterrupted)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func acceptedReviewKeepsTheRandomStateAcrossFinalizationAndRelaunch() async throws {
        configureSubjects(count: 8)
        let sut = makeSUT(seed: 27, shuffle: true)
        await sut.load()
        let initialState = try #require(repository.reviewSessionSnapshot?.queueRandomState)
        try await answerCorrectlyAndAdvance(sut)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == initialState)
        let saved = try #require(repository.reviewSessionSnapshot)
        let restored = makeSUT(seed: 999, shuffle: true)
        await restored.load()
        #expect(repository.reviewSessionSnapshot?.currentItem == saved.currentItem)
        try await answerCorrectlyAndAdvance(restored)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == initialState)
        #expect(repository.submitReviewCalls.count == 2)
    }

    @Test
    func legacySnapshotWithoutRandomStateKeepsItsQueueAndGetsAStableUpgrade() async throws {
        configureSubjects(count: 8, hasReadings: true)
        let initial = makeSUT(seed: 42, shuffle: true)
        await initial.load()
        let saved = try #require(repository.reviewSessionSnapshot)
        let encoded = try JSONEncoder().encode(saved)
        var json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        json.removeValue(forKey: "queueRandomState")
        let legacy = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
        )
        #expect(legacy.queueRandomState == nil)
        repository.reviewSessionSnapshot = legacy
        let first = makeSUT(seed: 1, shuffle: true)
        await first.load()
        #expect(repository.reviewSessionSnapshot?.currentItem == saved.currentItem)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == saved.unseenQueue)
        try await answerCorrectlyAndAdvance(first)
        let firstNext = try #require(repository.reviewSessionSnapshot)

        repository.pendingReviews = [:]
        repository.activeQueueItems = [:]
        repository.reviewSessionSnapshot = legacy
        let second = makeSUT(seed: 999, shuffle: true)
        await second.load()
        try await answerCorrectlyAndAdvance(second)
        #expect(repository.reviewSessionSnapshot?.currentItem == firstNext.currentItem)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == firstNext.queueRandomState)
        #expect(firstNext.queueRandomState != nil)
    }

    @Test
    func aSingleWordCanFinishEvenWhenThereIsNothingToFillTheRetryGap() async throws {
        configureSubjects(count: 1, hasReadings: true)
        let sut = makeSUT(seed: 5)
        await sut.load()
        sut.userAnswer = "incorrect"
        await sut.submitCurrentAnswer()
        await sut.next()
        try #require(sut.state == .ready)
        for _ in 0..<2 {
            try await answerCorrectlyAndAdvance(sut)
        }
        #expect(sut.state == .complete)
        #expect(sut.remainingQuestionCount == 0)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.submitReviewCalls.first?.incorrectMeaningAnswers == 1)
    }

    private func randomSequence(
        relaunch: Bool, undoOnce: Bool
    ) async throws -> [ReviewSessionPromptKeySnapshot] {
        repository.reviewSessionSnapshot = nil
        repository.pendingReviews = [:]
        repository.activeQueueItems = [:]
        configureSubjects(count: 12, hasReadings: true)
        var sut = makeSUT(seed: 17, shuffle: true)
        await sut.load()
        var sequence: [ReviewSessionPromptKeySnapshot] = []
        for index in 0..<24 {
            let current = try #require(repository.reviewSessionSnapshot?.currentItem)
            sequence.append(current.key)
            let beforeState = repository.reviewSessionSnapshot?.queueRandomState
            let answer = sut.prompt?.questionType == .reading ? "ばなな" : "incorrect"
            sut.userAnswer = answer
            await sut.submitCurrentAnswer()
            try #require(sut.phase == .feedback)
            if undoOnce && index == 7 {
                await sut.undo()
                #expect(repository.reviewSessionSnapshot?.queueRandomState == beforeState)
                sut.userAnswer = answer
                await sut.submitCurrentAnswer()
                try #require(sut.phase == .feedback)
            }
            if relaunch {
                let saved = try #require(repository.reviewSessionSnapshot)
                repository.reviewSessionSnapshot = try JSONDecoder().decode(
                    ReviewSessionSnapshot.self, from: JSONEncoder().encode(saved)
                )
                sut = makeSUT(seed: 999_999, shuffle: true)
                await sut.load()
                try #require(sut.phase == .feedback)
            }
            await sut.next()
            try #require(sut.state == .ready)
        }
        return sequence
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
