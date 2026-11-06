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

    @Test
    func relatedReplayBothPresentersShareLessonDefinitionsAndKeepPracticeLocal() async throws {
        let runID = "lesson-related-replay-\(UUID().uuidString)"
        let ordinaryRunID = "\(runID)-ordinary"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: ordinaryRunID)
        }
        let container = try makeContainer(account: .activeMidLevel, runID: runID, relatedReplay: true)
        let ordinary = try makeContainer(account: .activeMidLevel, runID: ordinaryRunID)
        let projection = try #require(container.accountProjection)
        let originalAccount = try await projection.snapshot()
        let ordinaryProjection = try #require(ordinary.accountProjection)
        #expect(originalAccount == (try await ordinaryProjection.snapshot()))
        #expect(container.usesCanonicalCommonNamedAccount)
        #expect(container.studyProfile == ordinary.studyProfile)
        #expect(container.lessonQueue == ordinary.lessonQueue)
        #expect(container.lessonRelatedSubjects == ordinary.lessonRelatedSubjects)

        // Retain a real unfinished ordinary lesson across both replay presenters.
        let lessons = container.makeLessonsViewModel()
        await lessons.load()
        try #require(lessons.state == .studying)
        await lessons.showNextStudySubject()
        try #require(lessons.currentSubject?.id == 101)
        let repository = container.makeFixtureLessonSessionRepository()
        let originalSession = try #require(try await repository.loadPersistedLessonSession())
        let originalQueue = try await repository.fetchAvailableLessonQueue()
        let originalAllowance = try await repository.fetchDailyLessonAllowance()
        let originalAcceptedIDs = await container.makeFixtureReviewSessionRepository().acceptedReviewAssignmentIDs()
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let protectedState = protectedStudyState(defaults)

        let originalMutations = container.isolation.snapshot().records
        #expect(originalMutations.map(\.kind) == [.lessonSessionSave, .lessonSessionSave])
        let practice = container.makeExtraStudyViewModel()
        let todayRequest = try await loadRelatedReplayRequest(container: container, practice: practice)
        let extraStudyRequest = try completeRelatedReplayPractice(practice)
        #expect(extraStudyRequest == todayRequest)

        try await checkRelatedReplayDefinitions(requests: [todayRequest, extraStudyRequest], container: container)

        #expect(try await projection.snapshot() == originalAccount)
        #expect(try await repository.loadPersistedLessonSession() == originalSession)
        #expect(try await repository.fetchAvailableLessonQueue() == originalQueue)
        #expect(try await repository.fetchDailyLessonAllowance() == originalAllowance)
        let finalAcceptedIDs = await container.makeFixtureReviewSessionRepository().acceptedReviewAssignmentIDs()
        #expect(finalAcceptedIDs == originalAcceptedIDs)
        #expect(protectedStudyState(defaults).isEqual(protectedState))
        #expect(container.isolation.snapshot().records == originalMutations)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(ordinary.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test(arguments: [
        "-UITestScenario", "-FixtureExtraStudyMultiSubject", "-FixtureReviewSingleRadical",
        "-FixtureLessonRelatedReplay"
    ])
    func relatedReplayRefusesMixedSelectorsBeforeWritingAccountState(_ selector: String) throws {
        let runID = "lesson-related-replay-refusal-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(Data([0, 17, 255]), forKey: "preserved-state")
        let before = defaults.persistentDomain(forName: suite) ?? [:]
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel, fixtureRunID: runID,
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                            "-FixtureAccountScenario", "activeMidLevel", "-FixtureLessonRelatedReplay", selector],
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Related replay must refuse mixed selectors before canonical account admission.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
        } catch {
            Issue.record("Expected accountAdmissionUnavailable, received \(error).")
        }
        #expect(NSDictionary(dictionary: defaults.persistentDomain(forName: suite) ?? [:])
            .isEqual(NSDictionary(dictionary: before)))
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

    private func loadRelatedReplayRequest(
        container: UITestDashboardAppContainer, practice: ExtraStudyViewModel
    ) async throws -> LessonContentReplayRequest {
        let today = container.makeDashboardViewModel()
        await today.load()
        await practice.load()
        try #require(today.state == .loaded)
        try #require(practice.state == .loaded)
        let todayRequest = try #require(today.recentMistakesContentReplayRequest)
        let subjects = container.lessonQueue.map(\.subject)
        #expect(todayRequest.orderedSubjectIDs == [100, 101, 102])
        #expect(todayRequest.orderedSubjects == subjects)
        #expect(practice.snapshot.recentMistakes == subjects)
        let account = try #require(container.accountProjection)
        let ordinaryEligibility = HermeticExtraStudyEligibility.snapshot(
            account: try await account.snapshot(),
            studyDate: container.clock.date,
            callerNow: container.clock.date
        )
        #expect(ordinaryEligibility.recentMistakes.map(\.id) == [10, 18, 26])
        #expect(practice.snapshot.recentLessons == ordinaryEligibility.recentLessons)
        #expect(practice.snapshot.burnedItems == ordinaryEligibility.burnedItems)
        #expect(practice.completedLessonReplaySeed == nil)

        return todayRequest
    }

    private func checkRelatedReplayDefinitions(
        requests: [LessonContentReplayRequest], container: UITestDashboardAppContainer
    ) async throws {
        let subjects = container.lessonQueue.map(\.subject)
        let repository = container.makeFixtureLessonSessionRepository()
        let expectedComponents: [Int: [Int]] = [100: [], 101: [202, 203], 102: [204, 101]]
        let expectedExamples: [Int: [Int]] = [100: [201], 101: [102], 102: []]
        for request in requests {
            let replay = container.makeLessonContentReplayViewModel(request: request)
            await replay.load()
            try #require(replay.isContentReplay)
            try #require(replay.state == .studying)
            for subject in subjects {
                #expect(replay.currentSubject == subject)
                #expect(subject.componentSubjectIDs == expectedComponents[subject.id])
                #expect(subject.amalgamationSubjectIDs == expectedExamples[subject.id])
                let targetIDs = subject.componentSubjectIDs + subject.amalgamationSubjectIDs
                let targets = try await repository.fetchRelatedSubjects(ids: targetIDs)
                #expect(Set(targets.map(\.id)) == Set(targetIDs))
                for target in targets {
                    let detail = container.makeSubjectDetailViewModel(subjectID: target.id)
                    await detail.load(includesAdjacentSubjects: false)
                    try #require(detail.state == .loaded)
                    let resolved = try #require(detail.subject)
                    // Canonical assignment badges are projected by the detail
                    // catalog; all definition content must match the lesson reader.
                    var expected = target
                    expected.catalogState = resolved.catalogState
                    #expect(resolved == expected)
                    #expect(detail.componentSubjects.map(\.id) == target.componentSubjectIDs)
                    #expect(detail.amalgamationSubjects.map(\.id) == target.amalgamationSubjectIDs)
                }
                if subject.id != 102 { await replay.showNextStudySubject() }
            }
            await replay.showPreviousStudySubject()
            #expect(replay.currentSubject?.id == 101)
            await replay.showNextStudySubject()
            #expect(replay.currentSubject?.id == 102)
            replay.finishContentReplay()
            #expect(replay.state == .complete)
        }

    }

    private struct RelatedReplayAnswer {
        let subjectID: Int
        let questionType: ExtraStudyViewModel.QuestionType
        let value: String
    }

    private func completeRelatedReplayPractice(
        _ practice: ExtraStudyViewModel
    ) throws -> LessonContentReplayRequest {
        practice.start(mode: .recentMistakes)
        // The UI uses extra-study-answer and extra-study-primary-action twice per
        // answer (Check, then Continue). No review/lesson submission is needed.
        let answers: [RelatedReplayAnswer] = [
            .init(subjectID: 100, questionType: .meaning, value: "ground"),
            .init(subjectID: 101, questionType: .meaning, value: "school"),
            .init(subjectID: 101, questionType: .reading, value: "こう"),
            .init(subjectID: 102, questionType: .meaning, value: "school"),
            .init(subjectID: 102, questionType: .reading, value: "がっこう")
        ]
        for answer in answers {
            try #require(practice.isStudying)
            #expect(practice.currentSubject?.id == answer.subjectID)
            #expect(practice.questionType == answer.questionType)
            practice.userAnswer = answer.value
            practice.submitAnswer()
            try #require(practice.feedback == .correct)
            practice.continueAfterFeedback()
        }
        try #require(practice.completedMode == .recentMistakes)
        #expect(practice.completedQuestionCount == 5)
        let seed = try #require(practice.completedLessonReplaySeed)
        let extraStudyRequest = LessonContentReplayRequest(
            orderedSubjectIDs: seed.orderedSubjectIDs, subjects: seed.subjects
        )
        return extraStudyRequest
    }

    private func makeContainer(
        account: Account, runID: String, relatedReplay: Bool = false
    ) throws -> UITestDashboardAppContainer {
        let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                         "-FixtureAccountScenario", account.rawValue]
            + (relatedReplay ? ["-FixtureLessonRelatedReplay"] : [])
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        try #require(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Extra Study account contracts must not construct production dependencies.")
            }
        )
        #expect(runtime.isFixture)
        #expect(runtime.initialLessonContentReplayRequest == nil)
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }

    private func protectedStudyState(_ defaults: UserDefaults) -> NSDictionary {
        NSDictionary(dictionary: defaults.dictionaryRepresentation().filter { key, _ in
            key.hasPrefix("FixtureAccount.") || key.hasPrefix("LessonSession.")
                || key.hasPrefix("ReviewSession.")
        })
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
