import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct CriticalItemsPracticeTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Use the existing critical cutoff and order, and distinguish misses on each side")
    func missedSides() {
        let items = snapshot(
            subjects: [subject(1), subject(2), subject(3)],
            assignments: [assignment(1), assignment(2), assignment(3)],
            statistics: [
                statistic(1, percent: 74, meaning: 1, reading: 2),
                statistic(2, percent: 25, meaning: 3, reading: 0),
                statistic(3, percent: 75, meaning: 3, reading: 2)
            ]
        ).criticalItems
        #expect(items.map(\.id) == [2, 1])
        var quiz = CriticalItemsPractice(items: items, maximumLevel: 1)
        quiz.start(includeSingleMisses: false)
        #expect(quiz.questions.map(\.kind) == [.meaning, .reading])
        #expect(quiz.questions.map(\.misses) == [3, 2])
        #expect(quiz.questions.map(\.percentage) == [25, 74])
        quiz.start(includeSingleMisses: true)
        #expect(quiz.questions.map(\.misses) == [3, 1, 2])
    }

    @Test("Locked, hidden, unstarted, mismatched and inaccessible records never produce prompts")
    func assignmentBoundary() {
        var locked = subject(5)
        locked.catalogState = .locked
        let items = snapshot(
            subjects: [subject(1), subject(2), subject(3), subject(4), locked, subject(6, level: 4), subject(7)],
            assignments: [
                assignment(2, hidden: true), assignment(3, started: false), assignment(4, type: .kanji),
                assignment(5), assignment(6), assignment(7)
            ],
            statistics: (1...8).map { statistic($0, hidden: $0 == 7) }
        ).criticalItems
        #expect(items.map(\.id) == [1, 2, 3, 4, 5, 6])
        #expect(CriticalItemsPractice(items: items, maximumLevel: 3).candidates.isEmpty)
        let allowed = CriticalItemsPractice(items: items, maximumLevel: 4)
        #expect(allowed.candidates.map(\.subject.id) == [6, 6])
        let missing = snapshot(subjects: [subject(1)], assignments: [assignment(1)], statistics: [])
        #expect(!missing.hasReviewStatisticHistory)
        #expect(CriticalItemsPractice(items: missing.criticalItems, maximumLevel: 60).candidates.isEmpty)
    }

    @Test("A hidden subject cannot enter practice through a visible assignment and statistic")
    func hiddenSubject() {
        let snapshot = ProgressSnapshot(
            currentLevel: 1, accountStartedAt: nil, subjects: [subject(1), subject(2)],
            assignments: [assignment(1), assignment(2)], retainedReviewActivity: [],
            reviewStatistics: [statistic(1), statistic(2)], lastSyncDate: nil, now: now,
            hiddenSubjectIDs: [1]
        )
        #expect(snapshot.criticalItems.map(\.id) == [1, 2])
        let quiz = CriticalItemsPractice(items: snapshot.criticalItems, maximumLevel: 1)
        #expect(quiz.candidates.map(\.subject.id) == [2, 2])
    }

    @Test("Shared glyphs identify which reading to give in the heading and focused answer field")
    func sharedGlyphReadings() {
        let items = snapshot(
            subjects: [
                subject(1, text: "山", meaning: "Mountain", reading: "さん", type: .kanji),
                subject(2, text: "山", meaning: "Mountain", reading: "やま")
            ],
            assignments: [assignment(1, type: .kanji), assignment(2)],
            statistics: [statistic(1, meaning: 0, type: .kanji), statistic(2, meaning: 0)]
        ).criticalItems
        var quiz = CriticalItemsPractice(items: items, maximumLevel: 1)
        quiz.start(includeSingleMisses: false)
        #expect(quiz.current?.title == "Kanji Reading")
        #expect(quiz.current?.answerFieldLabel == "Kanji Reading for 山")
        quiz.answer = "san"
        quiz.submit()
        #expect(quiz.feedback == .correct)
        quiz.advance()
        #expect(quiz.current?.title == "Vocabulary Reading")
        #expect(quiz.current?.answerFieldLabel == "Vocabulary Reading for 山")
        quiz.answer = "san"
        quiz.submit()
        #expect(quiz.feedback == .incorrect(expected: "やま"))
        quiz.advance()
        quiz.answer = "yama"
        quiz.submit()
        #expect(quiz.feedback == .correct)
    }

    @Test("Practice only answerable sides and fall back to single misses without inventing statistics")
    func incompleteRecords() {
        let items = snapshot(
            subjects: [
                subject(1, text: nil), subject(2, meaning: " ", reading: ""),
                subject(3, reading: "invalid!"), subject(4, type: .kanaVocabulary)
            ],
            assignments: [assignment(1), assignment(2), assignment(3), assignment(4, type: .kanaVocabulary)],
            statistics: [
                statistic(1), statistic(2), statistic(3, meaning: 1),
                statistic(4, meaning: 1, type: .kanaVocabulary)
            ]
        ).criticalItems
        var quiz = CriticalItemsPractice(items: items + items, maximumLevel: 3)
        #expect(!quiz.hasRepeatedMisses)
        quiz.start(includeSingleMisses: false)
        #expect(quiz.questions.map(\.subject.id) == [3, 4])
        #expect(quiz.questions.map(\.kind) == [.meaning, .meaning])
    }

    @Test("Guidance and incorrect answers retry in place, and the next round uses the remaining questions")
    func retriesAndRounds() {
        let ids = Array(1...6)
        let items = snapshot(
            subjects: ids.map { subject($0) }, assignments: ids.map { assignment($0) },
            statistics: ids.map { statistic($0) }
        ).criticalItems
        var quiz = CriticalItemsPractice(items: items, maximumLevel: 3)
        quiz.start(includeSingleMisses: false)
        #expect(quiz.questions.count == 10)
        quiz.answer = " "
        quiz.submit()
        #expect(quiz.feedback == .none)
        quiz.answer = "house"
        quiz.submit()
        #expect(quiz.feedback == .incorrect(expected: "Room"))
        quiz.advance()
        #expect(quiz.index == 0 && quiz.answer.isEmpty)
        quiz.answer = "chamber"
        quiz.submit()
        #expect(quiz.feedback == .correct)
        quiz.advance()
        quiz.answer = RomajiKanaConverter.convert("house", targetScript: .hiragana)
        quiz.submit()
        #expect(quiz.feedback == .guidance(.useReadingNotMeaning))
        quiz.advance()
        quiz.answer = "123"
        quiz.submit()
        #expect(quiz.feedback == .guidance(.useKanaOnly))
        quiz.advance()
        #expect(quiz.index == 1 && quiz.current?.kind == .reading)
        for index in 1..<10 {
            quiz.answer = index.isMultiple(of: 2) ? "room" : "heya"
            quiz.submit()
            #expect(quiz.feedback == .correct)
            quiz.advance()
        }
        #expect(quiz.current == nil)
        quiz.nextRound()
        #expect(quiz.questions.map(\.subject.id) == [6, 6])
        #expect(quiz.remaining.isEmpty)
    }

    private func snapshot(
        subjects: [SubjectSnapshot], assignments: [AssignmentSnapshot], statistics: [ReviewStatisticData]
    ) -> ProgressSnapshot {
        ProgressSnapshot(currentLevel: 4, accountStartedAt: nil, subjects: subjects,
                         assignments: assignments, reviews: [], reviewStatistics: statistics, lastSyncDate: nil, now: now)
    }

    private func subject(
        _ id: Int, level: Int = 1, text: String? = "部屋", meaning: String = "Room",
        reading: String = "へや", type: SubjectType = .vocabulary
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: type.rawValue, characters: text, slug: "room", level: level,
            meanings: [.init(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: [.init(reading: reading, primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [.init(meaning: "Chamber", type: "whitelist"), .init(meaning: "House", type: "blacklist")]
        )
    }

    private func assignment(
        _ id: Int, hidden: Bool = false, started: Bool = true, type: SubjectType = .vocabulary
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(id: id, subjectID: id, subjectType: type, srsStage: 2,
                           availableAt: nil, unlockedAt: now, startedAt: started ? now : nil,
                           passedAt: nil, burnedAt: nil, hidden: hidden)
    }

    private func statistic(
        _ id: Int, percent: Int = 50, meaning: Int = 2, reading: Int = 2,
        type: SubjectType = .vocabulary, hidden: Bool = false
    ) -> ReviewStatisticData {
        ReviewStatisticData(
            createdAt: now, subjectID: id, subjectType: type, meaningCorrect: 2, meaningIncorrect: meaning,
            meaningMaxStreak: 1, meaningCurrentStreak: 0, readingCorrect: 2, readingIncorrect: reading,
            readingMaxStreak: 1, readingCurrentStreak: 0, percentageCorrect: percent, hidden: hidden
        )
    }
}

extension CriticalItemsPracticeTests {
    @MainActor
    @Test("Practice from the ordinary Progress account leaves Extra Study, review recovery and account data intact")
    func independentPracticeAndRelaunch() async throws {
        let runID = "critical-practice-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                         "-FixtureAccountScenario", "criticalItems"]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        func makeContainer() throws -> UITestDashboardAppContainer {
            let runtime = RootAppRuntime.make(
                arguments: arguments, environment: environment,
                makeProductionRuntime: { preconditionFailure("Practice requires the isolated fixture.") }
            )
            return try #require(runtime.container as? UITestDashboardAppContainer)
        }

        let container = try makeContainer()
        let account = try #require(container.accountProjection)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        let items = progress.items(for: .critical)
        let room = try #require(items.first?.subject)
        try #require(room.id == 301)
        let saved = ExtraStudySessionSnapshot(
            phase: .active, modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [room.id], queueSubjects: [ExtraStudySessionSubject(subject: room)],
            currentIndex: 0, questionType: .meaning, feedback: .none, userAnswer: "roo",
            completedQuestionCount: 0, completedSubjectCount: 0
        )
        let store = container.makeFixtureExtraStudySessionStore()
        try #require(store.saveSessionState(saved) == .saved)
        try await container.makeFixtureReviewSessionRepository().saveReviewSession(.empty())
        let before = try await account.snapshot()
        let recovery = try #require(try await account.reviewStateData())
        let isolation = container.isolation.snapshot()
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let domain = try #require(defaults.persistentDomain(forName: suite))

        var quiz = progress.makeCriticalItemsPractice()
        quiz.start(includeSingleMisses: false)
        try #require(quiz.questions.map(\.misses) == [29, 29])
        for answer in ["house", "room", "heya"] {
            quiz.answer = answer
            quiz.submit()
            quiz.advance()
        }
        #expect(quiz.index == 2 && quiz.current == nil)
        #expect(try await account.snapshot() == before)
        #expect(store.loadSession() == saved)
        #expect(container.isolation.snapshot() == isolation)
        #expect(isolation.externalRequests.isEmpty)
        let after = try #require(defaults.persistentDomain(forName: suite))
        #expect(NSDictionary(dictionary: domain).isEqual(NSDictionary(dictionary: after)))

        // Relaunch with a new, unfinished practice draft. Only the pre-existing work should survive.
        quiz.start(includeSingleMisses: false)
        quiz.answer = "unfinished"
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = try makeContainer()
        let restoredProgress = restored.makeProgressOverviewViewModel()
        await restoredProgress.load()
        #expect(restoredProgress.snapshot == progress.snapshot)
        let fresh = restoredProgress.makeCriticalItemsPractice()
        #expect(fresh.candidates == quiz.candidates)
        #expect(fresh.current == nil && fresh.answer.isEmpty)
        #expect(try await restored.accountProjection?.reviewStateData() == recovery)
        #expect(restored.makeFixtureExtraStudySessionStore().loadSession() == saved)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }
}
