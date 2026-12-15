import Foundation
import Testing
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
struct ExtraStudyKanaChartTests {
    @Test("A saved paid queue stays private through failed and successful refreshes until access returns")
    func restrictedPracticeResumesWithOriginalDraftAfterRenewal() async throws {
        let suite = "ExtraStudyAccess.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "practice"
        let store = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
        let source = ExtraStudyKanaRepository()
        source.level = 4
        let first = ExtraStudyViewModel(repository: source, sessionStore: store,
                                       maximumSubjectLevel: { source.maximumLevel })
        await first.load()
        first.start(mode: .recentMistakes)
        first.userAnswer = "roo"
        let original = try #require(defaults.data(forKey: key))
        try #require(store.loadSession()?.queueSubjects?.first?.level == 4)

        source.maximumLevel = 3
        first.recheckSavedAccess()
        #expect(first.currentSubject == nil)
        #expect(first.userAnswer.isEmpty)
        let restored = ExtraStudyViewModel(repository: source, sessionStore: store,
                                          maximumSubjectLevel: { source.maximumLevel })
        for fails in [true, false] {
            source.fails = fails
            await restored.load()
            #expect(restored.sessionPersistenceIssue == .levelUnavailable)
            #expect(!restored.hasResumableSession)
            #expect(restored.currentSubject == nil)
            #expect(restored.savedSessionProjection == nil)
            #expect(await restored.prepareForDirectNavigation(to: .recentMistakes) == .unavailable)
            restored.start(mode: .recentMistakes)
            restored.userAnswer = "late edit"
            #expect(defaults.data(forKey: key) == original)
        }

        source.maximumLevel = 60
        await restored.load()
        #expect(restored.sessionPersistenceIssue == nil)
        #expect(restored.currentSubject?.level == 4)
        #expect(restored.userAnswer == "roo")
        #expect(defaults.data(forKey: key) == original)
    }

    @Test("Returning to practice modes releases a completed session while preserving rollover history")
    func returningToModesReleasesCompletedPractice() async throws {
        let suite = "ExtraStudyCompletion.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "WaniKani.Account.ExtraStudy.Session.v1." + String(repeating: "a", count: 64)
        defaults.set(UserDefaultsExtraStudySessionStore.accountScopedKeys(for: key),
                     forKey: "WaniKani.Account.ExtraStudy.SessionKeys.v1")
        let store = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
        let preferences = PreferencesManager(userDefaults: defaults)
        let sut = ExtraStudyViewModel(repository: ExtraStudyKanaRepository(), sessionStore: store)
        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "room"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        let owner = try #require(sut.beginKanaChart())
        sut.appendKana("へや", owner: owner)
        #expect(preferences.hasUnfinishedStudy)
        try #require(sut.closeKanaChart(owner: owner))
        sut.submitAnswer()
        sut.continueAfterFeedback()
        try #require(store.loadSession()?.phase == .completed)
        #expect(preferences.hasUnfinishedStudy)

        await sut.returnToModes()
        try #require(store.loadSession()?.phase == .rollover)
        #expect(!preferences.hasUnfinishedStudy)
        let relaunched = ExtraStudyViewModel(repository: ExtraStudyKanaRepository(), sessionStore: store)
        await relaunched.load()
        #expect(!relaunched.hasResumableSession)
        #expect(store.loadSession()?.phase == .rollover)
        relaunched.start(mode: .recentMistakes)
        #expect(preferences.hasUnfinishedStudy)
    }

    @Test("Chart edits persist the Reading draft without grading or changing its queue")
    func editsPersistWithoutGrading() async throws {
        let repository = ExtraStudyKanaRepository()
        let store = ExtraStudyKanaStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await sut.load()
        sut.start(mode: .recentMistakes)
        #expect(sut.beginKanaChart() == nil)
        sut.userAnswer = "room"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        let owner = try #require(sut.beginKanaChart())
        let before = try #require(store.session)

        sut.userAnswer = "he"
        sut.appendKana("や", owner: owner)
        #expect(sut.userAnswer == "へや")
        sut.deleteLastKana(owner: owner)
        #expect(sut.userAnswer == "へ")
        #expect(sut.feedback == .none)
        #expect(sut.completedQuestionCount == 1)
        #expect(sut.completedSubjectCount == 0)
        #expect(store.session?.queueSubjectIDs == before.queueSubjectIDs)
        #expect(store.session?.currentIndex == before.currentIndex)
        #expect(store.session?.userAnswer == "へ")
        #expect(repository.fetchCount == 1)

        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()
        #expect(restored.userAnswer == "へ")
        #expect(restored.questionType == .reading)
        #expect(restored.feedback == .none)
        #expect(restored.completedQuestionCount == 1)
        #expect(restored.kanaChartOwner == nil)
        restored.appendKana("あ", owner: owner)
        #expect(restored.userAnswer == "へ")
    }

    @Test("Dismissed and previous-attempt chart callbacks cannot edit the same Reading question")
    func oldOwnersStayRevoked() async throws {
        let sut = ExtraStudyViewModel(repository: ExtraStudyKanaRepository())
        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "room"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        let dismissedOwner = try #require(sut.beginKanaChart())
        #expect(sut.closeKanaChart(owner: dismissedOwner))
        sut.appendKana("あ", owner: dismissedOwner)
        #expect(sut.userAnswer.isEmpty)

        let previousAttempt = try #require(sut.beginKanaChart())
        sut.userAnswer = "いぬ"
        sut.submitAnswer()
        try #require(sut.feedback == .incorrect(expected: "へや"))
        #expect(sut.kanaChartOwner == nil)
        #expect(sut.beginKanaChart() == nil)
        sut.continueAfterFeedback()
        let currentOwner = try #require(sut.beginKanaChart())
        sut.appendKana("へ", owner: currentOwner)
        sut.appendKana("あ", owner: previousAttempt)
        sut.deleteLastKana(owner: previousAttempt)
        #expect(sut.userAnswer == "へ")

        sut.requestEndSession()
        sut.cancelEndSession()
        sut.appendKana("や", owner: currentOwner)
        #expect(sut.userAnswer == "へ")
        #expect(sut.kanaChartOwner == nil)
    }

    @Test("A failed chart draft save revokes its owner even after persistence retry")
    func persistenceFailureDoesNotReviveOwner() async throws {
        let store = ExtraStudyKanaStore()
        let sut = ExtraStudyViewModel(repository: ExtraStudyKanaRepository(), sessionStore: store)
        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "room"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        let owner = try #require(sut.beginKanaChart())
        sut.appendKana("へ", owner: owner)
        store.failNextSave = true
        sut.appendKana("や", owner: owner)
        #expect(sut.sessionPersistenceIssue == .writeFailed)
        #expect(sut.kanaChartOwner == nil)
        #expect(store.session?.userAnswer == "へ")
        sut.deleteLastKana(owner: owner)
        #expect(sut.userAnswer == "へや")
        #expect(sut.beginKanaChart() == nil)

        sut.retrySessionPersistence()
        #expect(sut.sessionPersistenceIssue == nil)
        #expect(store.session?.userAnswer == "へや")
        sut.appendKana("あ", owner: owner)
        sut.deleteLastKana(owner: owner)
        #expect(sut.userAnswer == "へや")
        #expect(sut.feedback == .none)
        let freshOwner = try #require(sut.beginKanaChart())
        sut.deleteLastKana(owner: freshOwner)
        #expect(sut.userAnswer == "へ")
        #expect(store.session?.userAnswer == "へ")
    }
}

@MainActor
private final class ExtraStudyKanaRepository: ExtraStudyRepositoryProtocol, @unchecked Sendable {
    private(set) var fetchCount = 0
    var maximumLevel = 60
    var level = 1
    var fails = false

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        fetchCount += 1
        if fails { throw ExtraStudyReadError.persistenceUnavailable }
        if level > maximumLevel { return .empty }
        return ExtraStudySnapshot(recentLessons: [], recentMistakes: [
            SubjectSnapshot(
                id: 4_103, object: "vocabulary", characters: "部屋", slug: "room", level: level,
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
            )
        ], burnedItems: [])
    }
}

@MainActor
private final class ExtraStudyKanaStore: ExtraStudySessionStoring {
    private(set) var session: ExtraStudySessionSnapshot?
    var failNextSave = false

    func loadSession() -> ExtraStudySessionSnapshot? { session }
    func saveSession(_ session: ExtraStudySessionSnapshot) { self.session = session }
    func clearSession() { session = nil }

    func saveSessionState(_ session: ExtraStudySessionSnapshot) -> ExtraStudySessionStoreSaveState {
        if failNextSave {
            failNextSave = false
            return .failed
        }
        saveSession(session)
        return .saved
    }
}
