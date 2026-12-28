import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewSessionSizeTests {
    private let repository = MockReviewSessionRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: ReviewPresentationOrder.allCases)
    func selectionRetainsPriorityShufflePairedSidesAndRandomState(order: ReviewPresentationOrder) async throws {
        configure(30)
        let model = makeModel(order: order, shuffle: true)
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let full = try #require(repository.reviewSessionSnapshot)
        let current = try #require(full.currentItem)
        #expect(setup.available == 30)
        #expect(full.sessionSize == nil)
        #expect(model.remainingQuestionCount == 60)

        for count in [10, 25, 3, 30] {
            let applied = await model.applySessionSize(count, to: setup)
            try #require(applied)
            let saved = try #require(repository.reviewSessionSnapshot)
            var expected = [Int]()
            for item in [current] + full.unseenQueue where !expected.contains(item.assignmentID) {
                expected.append(item.assignmentID)
            }
            let selected = Set(expected.prefix(count))
            #expect(Set(saved.sessionItems.map(\.assignmentID)) == selected)
            #expect(saved.currentItem == current)
            #expect(saved.unseenQueue == full.unseenQueue.filter { selected.contains($0.assignmentID) })
            #expect(saved.queueRandomState == full.queueRandomState)
            #expect(model.remainingQuestionCount == count * 2)
            #expect(saved.attemptHistory.isEmpty)
            #expect(model.completionSummary.subjectsReviewed == 0)
        }
        #expect(repository.reviewSessionSnapshot == full)
        #expect(repository.startReviewSessionCallCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test(arguments: [false, true])
    func resizingAfterAPrefetchedSideSwapKeepsBothQuestions(readingFirst: Bool) async throws {
        let current = readingFirst ? "Reading" : "Meaning"
        let companion = readingFirst ? "Meaning" : "Reading"
        let restored = ReviewSessionSetup.restoring([0: "Other meaning", 2: "Other reading"], into: [companion])
        #expect([current] + restored == [current, "Other meaning", companion, "Other reading"])

        configure(2)
        let model = makeModel(shuffle: readingFirst, seed: 4)
        await model.prefetchIfNeeded()
        let setup = try #require(model.reviewSessionSetup)
        for size in [1, 2, 1] {
            let applied = await model.applySessionSize(size, to: setup)
            try #require(applied)
            let snapshot = try #require(repository.reviewSessionSnapshot)
            let first = try #require(snapshot.currentItem)
            #expect(first.questionType == current)
            let remaining = snapshot.unseenQueue.filter { $0.assignmentID == first.assignmentID }
            #expect(remaining.map(\.questionType) == [companion])
            #expect(model.remainingQuestionCount == size * 2)
        }
        model.userAnswer = readingFirst ? "にち" : "Sun"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == true)
        let resumed = makeModel()
        await resumed.load()
        await resumed.undo()
        #expect(resumed.prompt?.questionType.rawValue == current)
        #expect(resumed.remainingQuestionCount == 2)
        try await answerAndAdvance(resumed)
        #expect(resumed.prompt?.questionType.rawValue == companion)
        try await answerAndAdvance(resumed)
        #expect(resumed.state == .complete)
        #expect(repository.submitReviewCalls.map(\.assignmentId) == [1])
        #expect(repository.pendingReviews.isEmpty)
    }

    @Test(arguments: [1, 11])
    func wrapUpRefreshesOnlyWhenTheLimitedSessionIsExhausted(limit: Int) async throws {
        configure(12)
        let model = makeModel()
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let applied = await model.applySessionSize(limit, to: setup)
        try #require(applied)
        await model.setWrapUpEnabled(true)
        for _ in 0..<(2 * min(10, limit)) { try await answerAndAdvance(model) }
        #expect(model.consumeNavigationRequest() == .dashboard)
        #expect(repository.pendingReviews.isEmpty)
        let submitted = repository.submitReviewCalls.map(\.assignmentId)
        #expect(submitted.sorted() == Array(1...min(10, limit)))
        repository.mockAssignments.removeAll { submitted.contains($0.id) }
        if limit == 1 {
            try #require(model.shouldLoadOnAppearance)
            #expect(repository.reviewSessionSnapshot == nil)
            await model.load()
            #expect(model.reviewSessionSetup?.available == 11)
            #expect(model.remainingQuestionCount == 22)
        } else {
            #expect(model.shouldLoadOnAppearance == false)
            #expect(model.remainingQuestionCount == 2)
            #expect(model.currentSubject?.id == 111)
            #expect(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) == [11])
        }
    }

    @Test
    func completingOneLeavesEveryOtherAssignmentDueOnReentry() async throws {
        configure(4)
        let model = makeModel()
        await model.prefetchIfNeeded()
        #expect(repository.reviewSessionSnapshot == nil)
        let setup = try #require(model.reviewSessionSetup)
        let applied = await model.applySessionSize(1, to: setup)
        try #require(applied)
        #expect(model.remainingQuestionCount == 2)
        await model.setWrapUpEnabled(true)
        #expect(model.wrapUpRemainingCount == 1)
        await model.setWrapUpEnabled(false)
        #expect(model.remainingQuestionCount == 2)

        model.userAnswer = "Sun"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == true)
        await model.next()
        #expect(repository.submitReviewCalls.isEmpty)
        let resumed = makeModel()
        await resumed.load()
        #expect(resumed.reviewSessionSetup == nil)
        #expect(resumed.sessionSize?.selected == 1)
        #expect(resumed.sessionSize?.available == 4)
        #expect(resumed.remainingQuestionCount == 1)
        try await answerAndAdvance(resumed)
        #expect(resumed.state == .complete)
        #expect(resumed.completionSummary.subjectsReviewed == 1)
        #expect(resumed.completionSummary.answers == 2)
        #expect(repository.submitReviewCalls.map { $0.assignmentId } == [1])
        #expect(repository.pendingReviews.isEmpty)
        #expect(repository.activeQueueItems.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.reviewQuarantines.isEmpty)
        #expect(repository.mockAssignments.map(\.id) == [1, 2, 3, 4])

        // Model the repository's next due read after the one accepted assignment.
        repository.mockAssignments.removeAll { $0.id == 1 }
        await resumed.returnToToday()
        #expect(resumed.shouldLoadOnAppearance)
        await resumed.load()
        #expect(resumed.sessionSize == nil)
        #expect(resumed.remainingQuestionCount == 6)
        #expect(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) == [2, 3, 4])
        #expect(resumed.completionSummary.answers == 0)
    }

    @Test
    func relaunchUndoAndWrapUpKeepRetriesInsideTheSelectedBatch() async throws {
        configure(16)
        let model = makeModel()
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let applied = await model.applySessionSize(12, to: setup)
        try #require(applied)
        await model.setWrapUpEnabled(true)
        let original = try #require(repository.reviewSessionSnapshot)
        #expect(original.wrapUpAssignmentIDs == Array(1...10))
        model.userAnswer = "wrong"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == false)
        let failed = try #require(repository.reviewSessionSnapshot)
        #expect(Set(failed.activeQueue.map(\.assignmentID)) == [1])
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONEncoder().encode(failed)
        )
        configure(17)
        let restored = makeModel()
        await restored.load()
        await restored.undo()
        let undone = try #require(repository.reviewSessionSnapshot)
        #expect(undone.currentItem == original.currentItem)
        #expect(undone.unseenQueue == original.unseenQueue)
        #expect(undone.queueRandomState == original.queueRandomState)
        #expect(undone.wrapUpAssignmentIDs == original.wrapUpAssignmentIDs)
        #expect(undone.sessionSize == original.sessionSize)
        #expect(undone.sessionItems.map(\.assignmentID) == original.sessionItems.map(\.assignmentID))
        #expect(undone.sessionItems.first?.incorrectMeaningAnswers == 0)
        #expect(undone.attemptHistory.isEmpty)
        #expect(restored.reviewSessionSetup == nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test(arguments: [1, 2])
    func staleRecoveryDoesNotBackfillFromOutsideTheSession(limit: Int) async throws {
        configure(5)
        let model = makeModel()
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let applied = await model.applySessionSize(limit, to: setup)
        try #require(applied)
        let original = try #require(repository.reviewSessionSnapshot)
        repository.mockAssignments.removeAll { $0.id == 1 }
        let restored = makeModel()
        await restored.load()
        try #require(restored.staleReviewCount == 1)
        await restored.archiveStaleWorkAndReload()
        if limit == 1 {
            #expect(restored.state == .empty)
            #expect(restored.remainingQuestionCount == 0)
            #expect(restored.completionSummary.subjectsReviewed == 0)
            await restored.returnToToday()
            #expect(restored.shouldLoadOnAppearance)
        } else {
            #expect(restored.shouldLoadOnAppearance == false)
            #expect(restored.remainingQuestionCount == 2)
            #expect(restored.currentSubject?.id == 102)
            #expect(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) == [2])
            #expect(repository.reviewSessionSnapshot?.sessionSize == original.sessionSize)
        }
        #expect(repository.quarantineStaleReviewWorkRequests.first?.expectedSession == original)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test(arguments: [false, true])
    func archivingLastChangedIntervalAllowsTabReentryOnlyAfterClear(clearFails: Bool) async throws {
        configure(3)
        let model = makeModel()
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let applied = await model.applySessionSize(1, to: setup)
        try #require(applied)
        let original = try #require(repository.reviewSessionSnapshot)
        repository.mockAssignments[0] = AssignmentSnapshot(
            id: 1, subjectID: 101, subjectType: .kanji, srsStage: 2,
            availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
        )
        let restored = makeModel()
        await restored.load()
        try #require(restored.staleReviewCount == 1)
        if clearFails { repository.clearReviewSessionError = NetworkError.noConnection }
        await restored.archiveStaleWorkAndReload()
        try #require(restored.state == .empty)
        #expect(restored.sessionSize == original.sessionSize)
        #expect(restored.remainingQuestionCount == 0)
        #expect(restored.navigateToTab == nil)
        #expect(restored.shouldLoadOnAppearance == !clearFails)
        let attempts = repository.startReviewSessionAttemptCount

        // A tab switch flushes the view without calling returnToToday(). A
        // successful clear must not depend on a second write during that flush.
        repository.clearReviewSessionError = NetworkError.noConnection
        await restored.persistVisibleSessionFromView()
        repository.clearReviewSessionError = nil
        if clearFails {
            #expect(restored.shouldLoadOnAppearance == false)
            #expect(restored.sessionPersistenceNotice != nil)
            let successor = try #require(repository.reviewSessionSnapshot)
            #expect(successor == repository.quarantineStaleReviewWorkRequests.first?.successorSession)
            await restored.returnToToday()
            #expect(restored.consumeNavigationRequest() == .dashboard)
        }
        #expect(restored.sessionPersistenceNotice == nil)
        try #require(restored.shouldLoadOnAppearance)
        #expect(repository.reviewSessionSnapshot == nil)
        #expect(repository.startReviewSessionAttemptCount == attempts)
        await restored.load()
        #expect(repository.startReviewSessionAttemptCount == attempts + 1)
        #expect(restored.state == .ready)
        #expect(restored.shouldLoadOnAppearance == false)
        #expect(restored.sessionSize == nil)
        #expect(restored.reviewSessionSetup?.available == 3)
        #expect(restored.remainingQuestionCount == 6)
        #expect(repository.reviewSessionSnapshot?.currentItem?.srsStage == 2)
        #expect(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) == [1, 2, 3])
        #expect(repository.reviewQuarantines.count == 1)
        let evidence = try #require(repository.reviewQuarantines.first?.originalSession)
        #expect(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: evidence.snapshotData) == original)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func failedSaveInvalidCountsAndStaleSheetKeepTheOriginalQueue() async throws {
        configure(3)
        let model = makeModel()
        await model.load()
        let setup = try #require(model.reviewSessionSetup)
        let full = try #require(repository.reviewSessionSnapshot)
        for count in [0, -1, 4] {
            let applied = await model.applySessionSize(count, to: setup)
            #expect(applied == false)
        }
        repository.saveReviewSessionError = NetworkError.noConnection
        let saved = await model.applySessionSize(1, to: setup)
        #expect(saved == false)
        #expect(repository.reviewSessionSnapshot == full)
        #expect(model.sessionSize == nil)
        #expect(model.remainingQuestionCount == 6)
        #expect(model.sessionPersistenceNotice != nil)
        repository.saveReviewSessionError = nil
        configure(2)
        await model.load(restoreSavedSession: false)
        let outdated = await model.applySessionSize(1, to: setup)
        #expect(outdated == false)
        #expect(model.remainingQuestionCount == 4)
        #expect(model.reviewSessionSetup?.available == 2)
    }

    @Test
    func emptySingleAndPartiallyAnsweredQueuesKeepTheirExistingPaths() async throws {
        let empty = makeModel()
        await empty.load()
        #expect(empty.state == .empty)
        #expect(empty.reviewSessionSetup == nil)
        #expect(empty.shouldLoadOnAppearance == false)

        configure(1)
        let single = makeModel()
        await single.load()
        #expect(single.remainingQuestionCount == 2)
        #expect(single.reviewSessionSetup == nil)
        single.userAnswer = "Sun"
        await single.submitCurrentAnswer()
        try #require(repository.pendingReviews[1]?.isHalfComplete == true)

        // A pending half may predate a recoverable full-session snapshot.
        repository.reviewSessionSnapshot = nil
        configure(4)
        let interrupted = makeModel()
        await interrupted.load()
        #expect(interrupted.reviewSessionSetup == nil)
        #expect(interrupted.pendingHalfCompletionCount == 1)
        #expect(interrupted.remainingQuestionCount == 7)
        #expect(repository.pendingReviews[1]?.isHalfComplete == true)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func aDraftSavedFullSessionRetryOrOfflineQueueCannotBeResized() async throws {
        configure(3)
        let full = makeModel()
        await full.load()
        let setup = try #require(full.reviewSessionSetup)
        full.userAnswer = "draft"
        await full.persistVisibleSessionFromView()
        let changed = await full.applySessionSize(1, to: setup)
        #expect(changed == false)
        let restored = makeModel()
        await restored.load()
        #expect(restored.userAnswer == "draft")
        restored.userAnswer = ""
        #expect(restored.reviewSessionSetup == nil)
        #expect(restored.remainingQuestionCount == 6)

        repository.reviewSessionSnapshot = nil
        repository.activeQueueItems["3-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: 3, subjectID: 103, subjectType: "kanji", questionType: "Meaning"
        )
        let retry = makeModel()
        await retry.load()
        #expect(retry.reviewSessionSetup == nil)
        #expect(retry.remainingQuestionCount == 6)
        repository.reviewSessionSnapshot = nil
        repository.activeQueueItems = [:]
        let offline = makeModel()
        offline.setOfflineReviewAuthorization { 60 }
        await offline.load()
        #expect(offline.remainingQuestionCount == 6)
        #expect(offline.reviewSessionSetup == nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    private func answerAndAdvance(_ model: ReviewSessionViewModel) async throws {
        let current = try #require(repository.reviewSessionSnapshot?.currentItem)
        model.userAnswer = model.prompt?.questionType == .reading ? "にち" : "Sun"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == true)
        let pending = try #require(repository.pendingReviews[current.assignmentID])
        if pending.isComplete {
            repository.mockReview = Review(
                id: pending.assignmentID, object: "review", url: "", dataUpdatedAt: nil,
                data: ReviewData(
                    createdAt: pending.updatedAt, assignmentID: pending.assignmentID, subjectID: pending.subjectID,
                    spacedRepetitionSystemID: 1, startingSRSStage: current.srsStage, endingSRSStage: current.srsStage + 1,
                    incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
                )
            )
        }
        await model.next()
    }

    private func configure(_ count: Int) {
        repository.mockAssignments = (1...count).map { id in
            let subject = SubjectSnapshot(
                id: id + 100, object: "kanji", characters: "日", slug: "sun-\(id)", level: 5 - id % 5,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")]
            )
            relations.subjectsByID[subject.id] = subject
            materials.offlineSynonyms[subject.id] = []
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: .kanji, srsStage: (id - 1) % 8 + 1,
                availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
    }

    private func makeModel(
        order: ReviewPresentationOrder = .shuffled, shuffle: Bool = false, seed: UInt64 = 42
    ) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: relations, studyMaterialRepository: materials,
            settingsRepository: MockStudySettingsRepository(settings: .init(
                autoplayAudio: false, lessonBatchSize: 5, reviewPresentationOrder: order,
                undoButtonEnabled: true, lastSyncDate: nil
            )),
            shufflesInitialQueue: shuffle, queueRandomSeed: seed, offlineStudyAvailability: .enabled, now: { now }
        )
    }
}
