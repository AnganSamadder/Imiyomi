import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewSessionPaceTests {
    @Test
    func paceUsesFourMinutesForWholeSubjectsAfterFiltering() {
        let singles = (1...25).map {
            ReviewSessionSetup.Subject(assignmentID: $0, type: .radical, level: $0 <= 2 ? 1 : 2, hasReadings: false)
        }
        let pairs = (26...40).map {
            ReviewSessionSetup.Subject(assignmentID: $0, type: .kanji, level: 1, hasReadings: true)
        }
        var setup = ReviewSessionSetup(prompts: singles + pairs + pairs)
        setup.choice = .fiveMinutes
        #expect(setup.pace == .fifteenSeconds)
        let cases: [(ReviewSessionPace, Int, Int)] = [
            (.tenSeconds, 24, 13), (.fifteenSeconds, 16, 9), (.thirtySeconds, 8, 5)
        ]
        for (pace, questions, mixedCount) in cases {
            setup.pace = pace
            setup.filter = .init(kind: .radicals)
            #expect(setup.counts(customCount: "").selected == questions)
            setup.filter = .init(kind: .kanji)
            #expect(setup.counts(customCount: "").selected == questions / 2)
            // The first two subjects need one question each. Every other match needs both sides.
            setup.filter = .init(maximumLevel: 1)
            #expect(setup.counts(customCount: "").selected == mixedCount)
        }
    }

    @Test
    func neverPadsShortQueuesOrCountsTheSameSubjectTwice() {
        let single = ReviewSessionSetup.Subject(assignmentID: 1, type: .radical, level: 1, hasReadings: false)
        let paired = ReviewSessionSetup.Subject(assignmentID: 2, type: .kanji, level: 1, hasReadings: true)
        #expect(ReviewSessionSetup(prompts: []).fiveMinuteCount == 0)
        #expect(ReviewSessionSetup(prompts: [paired, paired]).fiveMinuteCount == 1)
        #expect(ReviewSessionSetup(prompts: [single, paired, paired]).fiveMinuteCount == 2)
    }

    @Test
    func reservesLaterSidesWithoutSkippingAnExpensiveSubject() {
        let pairs = (1...9).map {
            ReviewSessionSetup.Subject(assignmentID: $0, type: .vocabulary, level: $0, hasReadings: true)
        }
        let singles = (10...11).map {
            ReviewSessionSetup.Subject(assignmentID: $0, type: .kanaVocabulary, level: 4, hasReadings: false)
        }
        // Seven pairs and a single leave one question. The next pair won't
        // fit, even though a later single would. Filtering changes that prefix.
        var prompts = pairs
        prompts.insert(singles[0], at: 7)
        prompts.append(singles[1])
        var setup = ReviewSessionSetup(prompts: prompts + pairs)
        #expect(setup.fiveMinuteCount == 8)
        setup.filter = .init(kind: .vocabulary, maximumLevel: 7)
        #expect(setup.fiveMinuteCount == 9)
        setup.filter.minimumLevel = 7
        #expect(setup.fiveMinuteCount == 1)
        setup.filter.kind = .kanji
        #expect(setup.fiveMinuteCount == 0)
        #expect(ReviewSessionSetup(prompts: pairs + pairs).fiveMinuteCount == 8)
    }

    @Test
    func clearingFiltersDistinguishesManualAllAndEstimatedCounts() {
        let subjects = (1...12).map {
            ReviewSessionSetup.Subject(assignmentID: $0, type: .kanji, level: $0 <= 4 ? 4 : 1, hasReadings: true)
        }
        let choices: [(ReviewSessionSetup.Choice, Int)] = [(.custom, 4), (.all, 12), (.fiveMinutes, 8)]
        for (choice, expected) in choices {
            var setup = ReviewSessionSetup(prompts: subjects + subjects)
            setup.filter = .init(minimumLevel: 4)
            setup.choice = choice
            let custom = choice == .custom ? "4" : ""
            #expect(setup.counts(customCount: custom).selected == 4)
            setup.filter = .init()
            #expect(setup.counts(customCount: custom).selected == expected)
            setup.filter.kind = .radicals
            #expect(setup.counts(customCount: custom).selected == nil)
        }
    }

    @Test
    func refreshedPrefetchKeepsWholeSubjectsThroughPauseAndResize() async throws {
        let repository = MockReviewSessionRepository()
        let relations = MockSubjectRelationsRepository()
        var now = Date(timeIntervalSince1970: 1_790_000_000)
        let assignments = (1...12).map { id in
            let type: SubjectType = id == 1 ? .radical : (id == 2 ? .kanaVocabulary : .kanji)
            let subject = SubjectSnapshot(
                id: id + 100, object: type.rawValue, characters: "日", slug: "sun-\(id)", level: id <= 2 ? 1 : 2,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: type == .kanji
                    ? [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")]
                    : []
            )
            relations.subjectsByID[subject.id] = subject
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: type, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        let model = ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
            settingsRepository: MockStudySettingsRepository(settings: .init(
                autoplayAudio: false, lessonBatchSize: 5, reviewPresentationOrder: .lowerLevelsFirst,
                undoButtonEnabled: true, lastSyncDate: nil
            )),
            shufflesInitialQueue: false, now: { now }
        )
        repository.mockAssignments = Array(assignments.dropFirst(2))
        await model.prefetchIfNeeded()
        let prefetched = try #require(model.reviewSessionSetup)
        #expect(prefetched.fiveMinuteCount == 8)
        #expect(repository.reviewSessionSnapshot == nil)

        // Two new meaning-only subjects arrive last, but lower-level priority
        // puts them first. Sizing in repository order would give eight, not nine.
        repository.mockAssignments.append(contentsOf: assignments.prefix(2))
        await model.load()
        let stale = await model.applySessionSize(prefetched.fiveMinuteCount, to: prefetched)
        #expect(stale == false)
        let full = try #require(repository.reviewSessionSnapshot)
        #expect(full.sessionSize == nil)
        #expect(model.remainingQuestionCount == 22)
        let setup = try #require(model.reviewSessionSetup)
        #expect(setup.fiveMinuteCount == 9)
        let resized = await model.applySessionSize(1, to: setup)
        try #require(resized)
        #expect(model.remainingQuestionCount == 1)

        now.addTimeInterval(3_600)
        await model.persistVisibleSessionFromView()
        var reopened = try #require(model.reviewSessionSetup)
        #expect(reopened.fiveMinuteCount == 9)
        reopened.choice = .fiveMinutes
        let applied = await model.applySessionSize(reopened.fiveMinuteCount, to: reopened)
        try #require(applied)
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.currentItem == full.currentItem)
        #expect(saved.unseenQueue == full.unseenQueue.filter { $0.assignmentID <= 9 })
        let current = try #require(saved.currentItem)
        let questions = Dictionary(grouping: [current] + saved.unseenQueue, by: \.assignmentID)
        #expect(Set(questions.keys) == Set(1...9))
        for id in 1...9 {
            let expected = id <= 2 ? ["Meaning"] : ["Meaning", "Reading"]
            #expect(questions[id]?.map(\.questionType).sorted() == expected)
        }
        #expect(saved.queueRandomState == full.queueRandomState)
        #expect(saved.timerModeEnabled == false)
        #expect(saved.isWrapUpEnabled == false)
        #expect(model.remainingQuestionCount == 16)
        var filtered = try #require(model.reviewSessionSetup)
        #expect(filtered.choice == .fiveMinutes)
        filtered.filter.kind = .kanji
        #expect(filtered.fiveMinuteCount == 8)
        let limited = await model.applySessionSize(filtered.fiveMinuteCount, to: filtered)
        try #require(limited)
        let kanji = try #require(repository.reviewSessionSnapshot)
        let first = try #require(kanji.currentItem)
        let expected = full.unseenQueue.filter { (3...10).contains($0.assignmentID) }
        #expect([first] + kanji.unseenQueue == expected)
        #expect(kanji.queueRandomState == full.queueRandomState)

        // Changing to a manual eight must stick even when the queue is identical.
        filtered.choice = .custom
        let manual = await model.applySessionSize(8, to: filtered)
        try #require(manual)
        #expect(model.reviewSessionSetup?.choice == .custom)
        #expect(repository.reviewSessionSnapshot == kanji)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.pendingReviews.isEmpty)
    }
}
