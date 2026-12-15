import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureExtraStudyAdoptionTests {
    @Test("Ordinary profile adoption retains a complete embedded Extra-only practice cursor")
    func extraOnlySessionSurvivesProfileAdoptionAndRootReconstruction() async throws {
        let runID = "extra-only-adoption-\(UUID().uuidString)"
        let controlRunID = "extra-only-canonical-control-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: controlRunID)
        }
        let control = try makeContainer(runID: controlRunID)
        let controlProjection = try #require(control.accountProjection)
        let canonicalSeed = try await controlProjection.snapshot()
        let originalSubject = try #require(control.browserSubjects.first { $0.id == 301 })
        let expectedReading = try #require(originalSubject.acceptedReadings.first)
        let embedded = ExtraStudySessionSubject(subject: originalSubject)
        let saved = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [301], queueSubjects: [embedded],
            currentIndex: 0, questionType: .reading,
            feedback: .incorrect(expected: expectedReading),
            userAnswer: "保存した読みの下書き",
            completedQuestionCount: 1, completedSubjectCount: 0,
            pronunciationSelectionSeed: 73
        )
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let sessionKey = AppContainer.fixtureExtraStudySessionKey
        let sessionStore = UserDefaultsExtraStudySessionStore(defaults: defaults, key: sessionKey)
        try #require(sessionStore.saveSessionState(saved) == .saved)
        // Only establish the documented compatibility precondition; do not decode
        // the private envelope or treat practice as an account acceptance record.
        try #require(defaults.object(forKey: "FixtureAccount.confirmedProjection.v1") == nil)
        let savedBytes = try #require(defaults.data(forKey: sessionKey))
        let protectedKeys = UserDefaultsExtraStudySessionStore.accountScopedKeys(for: sessionKey)
        try #require(protectedKeys.filter { defaults.object(forKey: $0) != nil } == [sessionKey])
        let lessonIDs = [10, 11, 12, 13, 22, 23, 27, 30, 31, 34]
        let mistakeIDs = [10, 18, 26]

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let container = try makeContainer(runID: runID)
            try #require(container.studyProfile != nil)
            let dashboard = container.makeDashboardViewModel()
            let practice = container.makeExtraStudyViewModel()
            // Extra Study reads first so the adoption path cannot rely on an
            // earlier Progress/Dashboard fetch to initialize the account envelope.
            await practice.load()
            await dashboard.load()
            try #require(practice.state == .loaded)
            try #require(dashboard.state == .loaded)
            guard case .loaded(let availability) = dashboard.extraStudyState else {
                Issue.record("Today must expose ordinary account eligibility while preserving the old practice cursor.")
                return
            }
            #expect(availability.recentLessons.map(\.id) == lessonIDs)
            #expect(availability.recentMistakes.map(\.id) == mistakeIDs)
            #expect(availability.burnedItems.isEmpty)
            #expect(practice.snapshot.recentLessons.map(\.id) == lessonIDs)
            #expect(practice.snapshot.recentMistakes.map(\.id) == mistakeIDs)
            #expect(practice.snapshot.burnedItems.isEmpty)

            #expect(practice.hasResumableSession)
            #expect(practice.hasProtectedLegacySession == false)
            #expect(practice.sessionPersistenceIssue == nil)
            #expect(practice.currentSubject == embedded.subject)
            #expect(practice.currentIndex == saved.currentIndex)
            #expect(practice.questionType == .reading)
            #expect(practice.feedback == .incorrect(expected: expectedReading))
            #expect(practice.userAnswer == saved.userAnswer)
            #expect(practice.completedQuestionCount == saved.completedQuestionCount)
            #expect(practice.completedSubjectCount == saved.completedSubjectCount)
            #expect(practice.totalSubjectCount == 1)
            #expect(practice.pronunciationSelectionSeed == saved.pronunciationSelectionSeed)
            #expect(practice.savedSessionProjection == saved.savedSessionProjection)
            #expect(dashboard.savedExtraStudySession?.mode == .recentMistakes)
            #expect(dashboard.savedExtraStudySession?.progressText == saved.savedSessionProjection?.progressText)
            #expect(container.makeFixtureExtraStudySessionStore().loadSession() == saved)
            #expect(defaults.data(forKey: sessionKey) == savedBytes)
            #expect(protectedKeys.filter { defaults.object(forKey: $0) != nil } == [sessionKey])
            let projection = try #require(container.accountProjection)
            #expect(try await projection.snapshot() == canonicalSeed)
            #expect(container.isolation.snapshot().records.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
        #expect(control.isolation.snapshot().records.isEmpty)
        #expect(control.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeContainer(runID: String) throws -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: {
                preconditionFailure("Extra-only adoption must never construct production dependencies.")
            }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }
}
