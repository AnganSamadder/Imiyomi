import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewSessionFilterTests {
    private let repository = MockReviewSessionRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func countsWholeAssignmentsWithInclusiveBoundsAndKanaVocabulary() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        #expect(setup.available == 6)
        #expect(model.remainingQuestionCount == 9)
        #expect(setup.levels == [1, 4, 7])
        #expect(setup.matchingCount == 6)
        setup.filter = .init(minimumLevel: 4, maximumLevel: 7)
        #expect(setup.matchingCount == 4)
        setup.filter = .init(kind: .vocabulary, maximumLevel: 4)
        #expect(setup.matchingCount == 1)
        setup.filter.maximumLevel = 7
        #expect(setup.matchingCount == 2)
        setup.filter = .init(minimumLevel: 7, maximumLevel: 4)
        #expect(setup.matchingCount == 0)
    }

    @Test
    func liveSideSwapsSurviveFilteringAndClearingEvenWhenTheFirstSubjectIsExcluded() throws {
        var setup = ReviewSessionSetup(prompts: [
            .init(assignmentID: 1, type: .kanji, level: 1, hasReadings: true),
            .init(assignmentID: 2, type: .kanji, level: 4, hasReadings: true),
            .init(assignmentID: 3, type: .kanji, level: 4, hasReadings: true)
        ])
        let meaning = (1...3).map { ReviewSessionPromptKeySnapshot(assignmentID: $0, questionType: "Meaning") }
        let reading = (1...3).map { ReviewSessionPromptKeySnapshot(assignmentID: $0, questionType: "Reading") }
        // The first subject swapped sides after prefetch. The live order also
        // places assignment 3 before 2, so the one-subject limit must select 3.
        let live = [reading[0], meaning[2], meaning[1], meaning[0], reading[1], reading[2]]
        setup.filter = .init(kind: .kanji, minimumLevel: 4)
        let limited = try #require(setup.selection(from: live, count: 1, assignmentID: \.assignmentID))
        #expect(limited.prompts == [meaning[2], reading[2]])
        var swapped = limited.prompts
        swapped.swapAt(0, 1)
        let restored = ReviewSessionSetup.restoring(limited.excluded, into: swapped)
        setup.filter = .init()
        let full = try #require(setup.selection(from: restored, count: 3, assignmentID: \.assignmentID))
        #expect(full.prompts == [reading[0], reading[2], meaning[1], meaning[0], reading[1], meaning[2]])
        #expect(full.excluded.isEmpty)
    }

    @Test(arguments: [false, true])
    func preferredReplacementSideLeavesInterveningPromptsInPlace(readingFirst: Bool) throws {
        var setup = ReviewSessionSetup(prompts: (1...5).map {
            .init(assignmentID: $0, type: .kanji, level: $0, hasReadings: true)
        })
        let first = readingFirst ? "Meaning" : "Reading"
        let preferred = readingFirst ? "Reading" : "Meaning"
        let front = (1...5).map { ReviewSessionPromptKeySnapshot(assignmentID: $0, questionType: first) }
        let back = (1...5).reversed().map { ReviewSessionPromptKeySnapshot(assignmentID: $0, questionType: preferred) }
        let source = front + back
        setup.filter.minimumLevel = 2
        let selected = try #require(setup.selection(from: source, count: 4, assignmentID: \.assignmentID))
        var live = selected.prompts
        let placed = ReviewSessionSetup.placeFirst(in: &live) { $0 == back[3] }
        try #require(placed)
        #expect(live.first == back[3])
        #expect(live.last == front[1])
        #expect(live.dropFirst().dropLast() == selected.prompts.dropFirst().dropLast())
        let reversed = ReviewSessionSetup.placeFirst(in: &live) { $0 == front[1] }
        try #require(reversed)
        #expect(ReviewSessionSetup.restoring(selected.excluded, into: live) == source)
    }

    @Test
    func clearingAnUngradedDraftCannotTransferItsCorrectionToAnotherSubject() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        let original = model.currentSubject
        model.userAnswer = "にち"
        await model.submitCurrentAnswer()
        try #require(model.answerCorrection == .questionKind)
        model.userAnswer = ""
        #expect(model.reviewSessionSetup == nil)
        setup.filter.kind = .radicals
        let applied = await model.applySessionSize(2, to: setup)
        #expect(applied == false)
        #expect(model.currentSubject == original)
        #expect(model.answerCorrection == .questionKind)
        #expect(repository.persistReviewAnswerAttemptCount == 0)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func equalCountChoicesSurviveReopeningWithoutChangingMembership() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        setup.filter.kind = .kanji
        let applied = await model.applySessionSize(2, to: setup)
        try #require(applied)
        let filtered = try #require(repository.reviewSessionSnapshot)
        for choice in [ReviewSessionSetup.Choice.custom, .all, .fiveMinutes, .custom] {
            setup.choice = choice
            let changed = await model.applySessionSize(2, to: setup)
            try #require(changed)
            setup = try #require(model.reviewSessionSetup)
            #expect(setup.choice == choice)
            #expect(repository.reviewSessionSnapshot == filtered)
        }
        setup.filter = .init()
        #expect(setup.choice == .custom)
        let stored = try #require(model.sessionSize?.selected)
        let manual = try #require(setup.counts(customCount: String(stored)).selected)
        #expect(manual == 2)
        let cleared = await model.applySessionSize(manual, to: setup)
        try #require(cleared)
        #expect(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) == [1, 2])
    }

    @Test
    func paceChangesOnACappedQueueStayLocalToTheFreshSetup() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        setup.choice = .fiveMinutes
        setup.filter.kind = .kanji
        let applied = await model.applySessionSize(setup.fiveMinuteCount, to: setup)
        try #require(applied)
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.sessionSize?.selected == 2)

        // Both paces fit the same two kanji, so this change needs no queue write.
        repository.saveReviewSessionError = NetworkError.noConnection
        setup.pace = .thirtySeconds
        let changed = await model.applySessionSize(setup.fiveMinuteCount, to: setup)
        try #require(changed)
        var reopened = try #require(model.reviewSessionSetup)
        #expect(reopened.pace == .thirtySeconds)
        #expect(repository.reviewSessionSnapshot == saved)
        reopened.filter = .init()
        #expect(reopened.fiveMinuteCount == 5)
        reopened.pace = .tenSeconds
        let failed = await model.applySessionSize(reopened.fiveMinuteCount, to: reopened)
        #expect(failed == false)
        #expect(model.reviewSessionSetup?.pace == .thirtySeconds)
        #expect(model.reviewSessionSetup?.filter.kind == .kanji)
        #expect(repository.reviewSessionSnapshot == saved)

        repository.saveReviewSessionError = nil
        await model.load(restoreSavedSession: false)
        #expect(model.reviewSessionSetup?.pace == .fifteenSeconds)
        #expect(model.reviewSessionSetup?.choice == .all)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func prefetchedQueueCanChangeMembershipAtTheSameSizeAndRestoreEveryPair() async throws {
        let model = makeModel()
        await model.prefetchIfNeeded()
        var setup = try #require(model.reviewSessionSetup)
        #expect(repository.reviewSessionSnapshot == nil)
        let vocabulary = ReviewSessionFilter(kind: .vocabulary)
        let radicals = ReviewSessionFilter(kind: .radicals)
        let kanji = ReviewSessionFilter(kind: .kanji)
        let all = ReviewSessionFilter()
        let fullIDs = [1, 1, 2, 3, 3, 4, 5, 5, 6]
        for (filter, ids) in [
            (vocabulary, [3, 3, 4]), (radicals, [2, 6]), (all, fullIDs),
            (kanji, [1, 1, 5, 5]), (vocabulary, [3, 3, 4]), (all, fullIDs)
        ] {
            setup.filter = filter
            let count = Set(ids).count
            #expect(setup.matchingCount == count)
            let applied = await model.applySessionSize(count, to: setup)
            try #require(applied)
            let snapshot = try #require(repository.reviewSessionSnapshot)
            let first = try #require(snapshot.currentItem)
            let prompts = [first] + snapshot.unseenQueue
            #expect(prompts.map(\.assignmentID) == ids)
            #expect(Set(prompts.map(\.key)).count == ids.count)
            #expect(model.currentSubject?.id == first.subjectID)
            #expect(model.reviewSessionSetup?.filter == filter)
            if filter == all {
                #expect(snapshot.sessionSize == nil)
            } else {
                #expect(snapshot.sessionSize == ReviewSessionSizeSnapshot(selected: count, available: 6))
            }
            #expect(model.remainingQuestionCount == ids.count)
        }
        #expect(repository.startReviewSessionCallCount == 1)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func customLimitUsesTheFirstMatchingSubjectsInTheOriginalShuffle() async throws {
        let model = makeModel(shuffle: true)
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        let full = try #require(repository.reviewSessionSnapshot)
        let first = try #require(full.currentItem)
        let prompts = [first] + full.unseenQueue
        var expected: [Int] = []
        for item in prompts where [2, 3, 4, 5].contains(item.assignmentID) && !expected.contains(item.assignmentID) {
            expected.append(item.assignmentID)
        }
        setup.filter = .init(minimumLevel: 4)
        let applied = await model.applySessionSize(3, to: setup)
        try #require(applied)
        let saved = try #require(repository.reviewSessionSnapshot)
        let selected = try #require(saved.currentItem)
        #expect([selected] + saved.unseenQueue == prompts.filter { expected.prefix(3).contains($0.assignmentID) })
        #expect(saved.queueRandomState == full.queueRandomState)
        #expect(saved.sessionSize == ReviewSessionSizeSnapshot(selected: 3, available: 6))
        setup.filter = .init()
        let reset = await model.applySessionSize(6, to: setup)
        try #require(reset)
        #expect(repository.reviewSessionSnapshot == full)
    }

    @Test
    func invalidSelectionFailedSaveAndClosedAccountPreserveThePriorBatch() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        let radicals = ReviewSessionFilter(kind: .radicals)
        setup.filter = radicals
        let applied = await model.applySessionSize(2, to: setup)
        try #require(applied)
        let previous = try #require(repository.reviewSessionSnapshot)
        let prompt = model.prompt
        let impossible = ReviewSessionFilter(kind: .radicals, minimumLevel: 7)
        setup.filter = impossible
        let empty = await model.applySessionSize(1, to: setup)
        setup.filter = radicals
        let oversized = await model.applySessionSize(3, to: setup)
        #expect(empty == false)
        #expect(oversized == false)
        repository.saveReviewSessionError = NetworkError.noConnection
        setup.choice = .custom
        setup.filter = .init(kind: .kanji)
        let failed = await model.applySessionSize(2, to: setup)
        #expect(failed == false)
        #expect(model.sessionPersistenceNotice != nil)
        #expect(model.prompt == prompt)
        #expect(model.currentSubject?.id == 102)
        #expect(model.reviewSessionSetup?.filter == radicals)
        #expect(model.reviewSessionSetup?.choice == .all)
        #expect(model.remainingQuestionCount == 2)
        repository.saveReviewSessionError = nil
        _ = await model.cancelAndDrainAccountEffects()
        let closed = await model.applySessionSize(1, to: setup)
        #expect(closed == false)
        #expect(repository.reviewSessionSnapshot == previous)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func relaunchUndoAndPartialReviewStayInsideFilteredWrapUp() async throws {
        let model = makeModel()
        await model.load()
        var setup = try #require(model.reviewSessionSetup)
        setup.filter = .init(kind: .kanji, minimumLevel: 7)
        let applied = await model.applySessionSize(1, to: setup)
        try #require(applied)
        await model.setWrapUpEnabled(true)
        let original = try #require(repository.reviewSessionSnapshot)
        #expect(original.wrapUpAssignmentIDs == [5])
        model.userAnswer = "wrong"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == false)
        let retry = try #require(repository.reviewSessionSnapshot)
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONEncoder().encode(retry)
        )
        let restored = makeModel()
        await restored.load()
        await restored.undo()
        #expect(repository.reviewSessionSnapshot?.currentItem == original.currentItem)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == original.unseenQueue)
        #expect(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs == [5])
        restored.userAnswer = "Sun"
        await restored.submitCurrentAnswer()
        try #require(restored.lastAnswerCorrect == true)
        await restored.next()
        let partial = makeModel()
        await partial.load()
        #expect(partial.remainingQuestionCount == 1)
        #expect(partial.currentSubject?.id == 105)
        #expect(partial.prompt?.questionType == .reading)
        #expect(partial.wrapUpRemainingCount == 1)
        await partial.setWrapUpEnabled(false)
        #expect(partial.reviewSessionSetup == nil)
        #expect(repository.pendingReviews[5]?.isHalfComplete == true)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    private func makeModel(shuffle: Bool = false) -> ReviewSessionViewModel {
        let items: [(SubjectType, Int)] = [
            (.kanji, 1), (.radical, 4), (.vocabulary, 4), (.kanaVocabulary, 7), (.kanji, 7), (.radical, 1)
        ]
        repository.mockAssignments = items.enumerated().map { index, item in
            let id = index + 1
            let (type, level) = item
            let subject = SubjectSnapshot(
                id: 100 + id, object: type.rawValue, characters: "日", slug: "sun-\(id)", level: level,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: type == .kanji || type == .vocabulary
                    ? [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")] : []
            )
            relations.subjectsByID[subject.id] = subject
            materials.offlineSynonyms[subject.id] = []
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: type, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        return ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: relations, studyMaterialRepository: materials,
            shufflesInitialQueue: shuffle, queueRandomSeed: 42, now: { now }
        )
    }
}
