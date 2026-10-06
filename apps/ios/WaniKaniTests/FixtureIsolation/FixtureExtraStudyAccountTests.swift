import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureExtraStudyAccountTests {
    enum Account: String, CaseIterable, Sendable {
        case activeMidLevel
        case highWorkload

        var recentLessonIDs: [Int] {
            switch self {
            case .activeMidLevel: [10, 11, 12, 13, 22, 23, 27, 30, 31, 34]
            case .highWorkload: Array(1_000...1_239)
            }
        }

        var recentMistakeIDs: [Int] {
            switch self {
            case .activeMidLevel: [10, 18, 26]
            case .highWorkload: [1_000, 1_008, 1_016]
            }
        }

        var practiceQuestionCount: Int { self == .activeMidLevel ? 5 : 3 }
    }

    @Test(arguments: Account.allCases)
    func ordinaryExtraStudyReadsSharedEligibilityAndKeepsPracticeLocal(_ account: Account) async throws {
        let runID = "extra-study-account-\(account.rawValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(account: account, runID: runID)
        let projection = try #require(container.accountProjection)
        let originalAccount = try await projection.snapshot()
        let reviewRepository = container.makeFixtureReviewSessionRepository()
        let originalAcceptedIDs = await reviewRepository.acceptedReviewAssignmentIDs()
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let protectedBytes = accountBytes(defaults)

        let dashboard = container.makeDashboardViewModel()
        let practice = container.makeExtraStudyViewModel()
        await dashboard.load()
        await practice.load()
        try #require(dashboard.state == .loaded)
        try #require(practice.state == .loaded)
        guard case .loaded(let availability) = dashboard.extraStudyState else {
            Issue.record("Today must expose loaded Extra Study availability from the ordinary root.")
            return
        }
        #expect(availability.recentLessons.map(\.id) == account.recentLessonIDs)
        #expect(availability.recentMistakes.map(\.id) == account.recentMistakeIDs)
        #expect(availability.burnedItems.isEmpty)
        #expect(practice.snapshot.recentLessons.map(\.id) == account.recentLessonIDs)
        #expect(practice.snapshot.recentMistakes.map(\.id) == account.recentMistakeIDs)
        #expect(practice.snapshot.burnedItems.isEmpty)
        try #require(practice.snapshot.recentMistakes.map(\.id) == account.recentMistakeIDs)

        practice.start(mode: .recentMistakes)
        try #require(practice.isStudying)
        #expect(practice.currentSubject?.id == account.recentMistakeIDs.first)
        practice.userAnswer = "definitely not an accepted fixture answer"
        practice.submitAnswer()
        guard case .incorrect = practice.feedback else {
            Issue.record("A wrong practice answer must enter retry feedback.")
            return
        }
        #expect(practice.completedQuestionCount == 0)
        let saved = try #require(container.makeFixtureExtraStudySessionStore().loadSession())
        #expect(saved.queueSubjectIDs == account.recentMistakeIDs)
        #expect(saved.queueSubjects?.map(\.id) == account.recentMistakeIDs)
        practice.requestEndSession()
        practice.keepAndExitSession()
        #expect(practice.isSessionPresented == false)
        #expect(try await projection.snapshot() == originalAccount)
        #expect(accountBytes(defaults) == protectedBytes)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = try makeContainer(account: account, runID: runID)
        let resumed = reconstructed.makeExtraStudyViewModel()
        await resumed.load()
        try #require(resumed.state == .loaded)
        try #require(resumed.isStudying)
        #expect(reconstructed.makeFixtureExtraStudySessionStore().loadSession() == saved)
        #expect(resumed.currentSubject?.id == account.recentMistakeIDs.first)
        #expect(resumed.userAnswer == saved.userAnswer)
        #expect(resumed.totalSubjectCount == 3)
        guard case .incorrect = resumed.feedback else {
            Issue.record("The saved wrong-answer feedback must survive root reconstruction.")
            return
        }
        resumed.resumeSession()
        resumed.continueAfterFeedback()
        #expect(resumed.feedback == .none)
        #expect(resumed.currentIndex == 0)

        // Only the three-item Mistakes queue is exercised, never the 240-item cohort.
        for _ in 0..<account.practiceQuestionCount {
            try #require(resumed.isStudying)
            let subject = try #require(resumed.currentSubject)
            resumed.userAnswer = try #require(resumed.questionType == .meaning
                ? subject.acceptedMeanings.first : subject.acceptedReadings.first)
            resumed.submitAnswer()
            try #require(resumed.feedback == .correct)
            resumed.continueAfterFeedback()
        }
        #expect(resumed.completedMode == .recentMistakes)
        #expect(resumed.completedSubjectCount == 3)
        #expect(resumed.completedQuestionCount == account.practiceQuestionCount)
        let completed = try #require(reconstructed.makeFixtureExtraStudySessionStore().loadSession())
        #expect(completed.phase == .completed)
        #expect(completed.queueSubjectIDs == saved.queueSubjectIDs)
        #expect(completed.queueSubjects == saved.queueSubjects)

        let restoredProjection = try #require(reconstructed.accountProjection)
        #expect(try await restoredProjection.snapshot() == originalAccount)
        let restoredReviews = reconstructed.makeFixtureReviewSessionRepository()
        #expect(await restoredReviews.acceptedReviewAssignmentIDs() == originalAcceptedIDs)
        #expect(accountBytes(defaults) == protectedBytes)
        #expect(reconstructed.isolation.snapshot().records.isEmpty)
        #expect(reconstructed.isolation.snapshot().externalRequests.isEmpty)

        let refreshedToday = reconstructed.makeDashboardViewModel()
        await refreshedToday.load()
        guard case .loaded(let refreshedAvailability) = refreshedToday.extraStudyState else {
            Issue.record("Practice completion must leave account availability readable.")
            return
        }
        #expect(refreshedAvailability.recentLessons.map(\.id) == account.recentLessonIDs)
        #expect(refreshedAvailability.recentMistakes.map(\.id) == account.recentMistakeIDs)
        #expect(refreshedAvailability.burnedItems.isEmpty)
        #expect(try await restoredProjection.snapshot() == originalAccount)
        #expect(accountBytes(defaults) == protectedBytes)
        #expect(reconstructed.isolation.snapshot().records.isEmpty)
        #expect(reconstructed.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeContainer(account: Account, runID: String) throws -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", account.rawValue],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: {
                preconditionFailure("Extra Study account contracts must not construct production dependencies.")
            }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }

    private func accountBytes(_ defaults: UserDefaults) -> [String: Data?] {
        let keys = [
            "FixtureAccount.confirmedProjection.v1",
            "LessonSession.completedAssignments",
            "ReviewSession.submittedAssignmentIDs",
            "ReviewSession.acceptedSubmissions.v1",
            "ReviewSession.answerState",
            "ReviewSession.pending",
            "ReviewSession.activeQueue"
        ]
        return Dictionary(uniqueKeysWithValues: keys.map { ($0, defaults.data(forKey: $0)) })
    }
}
