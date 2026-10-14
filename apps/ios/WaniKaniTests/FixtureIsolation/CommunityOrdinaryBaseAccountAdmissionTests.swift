import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct CommunityOrdinaryBaseAccountAdmissionTests {
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"

    @Test("Ordinary Community modes preserve one WaniKani base and separate local Community authority",
          arguments: [FixtureAccountScenario.communityLoaded, .communitySignedOut])
    func test_communityOrdinaryBase_rootReaders_preserveAccountAndCommunityBoundaries(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "community-base-readers-\(scenario.rawValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try makeRoot(scenario: scenario, runID: runID)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection,
            "Ordinary Community roots must admit the checked WaniKani base before metadata writers.")
        let profile = try #require(container.studyProfile)
        let account = try await projection.snapshot()
        #expect(container.fixtureScenario == scenario)
        #expect(profile.accountKind == scenario.rawValue)
        #expect(profile.studyDate == container.clock.date)
        #expect(profile.calendar.timeZone == .gmt)
        #expect(account.currentLevel == 4)
        #expect(account.assignments.map(\.id) == Array(10...35) + [42, 43, 44])
        #expect(account.reviews.count == 32)
        #expect(account.lastFullSyncDate == profile.studyDate.addingTimeInterval(-300))
        let statistics = try await projection.accountAndReviewStatistics()
        #expect(statistics.statistics?.isEmpty == true,
            "Review events do not supply lifetime statistics.")

        let today = container.makeDashboardViewModel()
        let progress = container.makeProgressOverviewViewModel()
        await today.load()
        await progress.load()
        try #require(today.state == .loaded && progress.state == .loaded)
        #expect(today.forecast?.availableLessonsCount == 3)
        #expect(today.forecast?.availableReviewsCount == 12)
        let snapshot = try #require(progress.snapshot)
        #expect(snapshot.subjects == account.subjects)
        #expect(snapshot.assignments == account.assignments)
        #expect(snapshot.accountStartedAt == nil)
        #expect(snapshot.hasReviewStatisticHistory == false)
        #expect(snapshot.criticalItems.isEmpty)
        #expect(snapshot.periodSummaries[.allTime]?.completed == account.reviews.count)
        #expect(snapshot.referenceDate == profile.studyDate)
        #expect(snapshot.lastSyncDate == account.lastFullSyncDate)

        let reference = try #require(account.subjects.first { $0.id == 302 })
        #expect(reference.catalogState == .locked)
        let detail = container.makeSubjectDetailViewModel(subjectID: reference.id)
        await detail.load()
        try #require(detail.state == .loaded)
        #expect(detail.subject == reference)
        #expect(detail.assignment == nil)
        #expect(detail.reviewStatistic == nil)
        #expect(detail.statisticsError == nil)
        let lessons = try await container.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
        let reviews = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        #expect(lessons.map { [$0.assignmentID, $0.subject.id] }
            == [[42, 100], [43, 101], [44, 102]])
        #expect(reviews.map { [$0.id, $0.subjectID] } == (10...21).map { [$0, $0] })
        #expect(reviews.allSatisfy { account.assignments.contains($0) })

        let categories = try await container.makeCommunityRepository().fetchCategories()
        #expect(categories.isEmpty == false, "Both modes retain local public Community reads.")
        let session = container.makeCommunitySessionViewModel()
        await session.load()
        #expect(session.boundaryAvailability == .fixtureReviewOnly)
        #expect(session.state == (scenario == .communitySignedOut ? .signedOut : .credentialStored))
        #expect(runtime.authentication.isAuthenticated,
            "Community signed-out state must not sign out the WaniKani fixture account.")
        if scenario == .communitySignedOut {
            await #expect(throws: DiscourseError.unauthorized) {
                try await container.makeFixtureCommunityMutationRepository().createReply(
                    topicId: 1_003, raw: "Synthetic signed-out refusal."
                )
            }
        }
        container.handleCommunityAuthorizationBoundary(.minimumNativeParity)
        #expect(container.isolation.snapshot().events.filter {
            $0.kind == .communityAuthorizationBoundaryDenied
        }.count == 1)
        #expect(try await projection.snapshot() == account)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(container.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
    }

    @Test("Ordinary Community reconstruction preserves publication and drafts and refuses metadata-only domains",
          arguments: [FixtureAccountScenario.communityLoaded, .communitySignedOut])
    func test_communityOrdinaryBase_reconstruction_preservesStateAndDiagnosticIdentity(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "community-base-restore-\(scenario.rawValue)-\(UUID().uuidString)"
        let priorRunID = "community-base-prior-\(scenario.rawValue)-\(UUID().uuidString)"
        let diagnosticRunID = "community-base-diagnostic-\(scenario.rawValue)-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: priorRunID)
            RootAppRuntime.disposeFixtureState(runID: diagnosticRunID)
        }

        let priorSuite = "WaniKani.Fixtures.Account.\(priorRunID)"
        let priorDefaults = try #require(UserDefaults(suiteName: priorSuite))
        let clockKey = "\(AppContainer.fixtureSubjectStudyMaterialMutationKey).clockWallTimeAnchor"
        priorDefaults.set(UITestDashboardFixture.now, forKey: clockKey)
        let preserved = try #require(priorDefaults.persistentDomain(forName: priorSuite))
        let refusedIsolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: scenario.legacyScenario, fixtureScenario: scenario,
                isolation: refusedIsolation, fixtureRunID: priorRunID,
                arguments: arguments(for: scenario),
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("A metadata-only prior Community domain must be refused before account metadata writes.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Existing diagnostic bytes are not evidence of fresh-account admission.
        } catch {
            Issue.record("Expected accountAdmissionUnavailable, received \(error).")
        }
        #expect(NSDictionary(dictionary: priorDefaults.persistentDomain(forName: priorSuite) ?? [:])
            .isEqual(NSDictionary(dictionary: preserved)))
        #expect(priorDefaults.object(forKey: projectionKey) == nil)
        #expect(refusedIsolation.snapshot().externalRequests.isEmpty)

        let diagnostic = try makeRoot(
            scenario: scenario, runID: diagnosticRunID,
            extraArguments: ["-UITestScenario", UITestScenario.reviewVocabulary.rawValue]
        )
        let diagnosticContainer = try #require(diagnostic.container as? UITestDashboardAppContainer)
        #expect(diagnosticContainer.accountProjection == nil)
        #expect(diagnosticContainer.reviewFixture?.assignment.id == 52)
        #expect(diagnosticContainer.reviewFixture?.subject.id == 301)
        #expect(diagnosticContainer.fixtureScenario == scenario)
        #expect(diagnosticContainer.isolation.snapshot().externalRequests.isEmpty)

        let firstRuntime = try makeRoot(scenario: scenario, runID: runID)
        let first = try #require(firstRuntime.container as? UITestDashboardAppContainer)
        let projection = try #require(first.accountProjection)
        let profile = try #require(first.studyProfile)
        let before = try await projection.snapshot()
        let lessonRepository = first.makeFixtureLessonSessionRepository()
        try await lessonRepository.completeLesson(assignmentID: 42, startedAt: profile.studyDate)
        let confirmed = try await projection.snapshot()
        #expect(confirmed.assignments.first { $0.id == 42 }?.srsStage == 1)
        #expect(confirmed.assignments.first { $0.id == 42 }?.startedAt == profile.studyDate)
        #expect(confirmed.reviews == before.reviews)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let draft = CommunityReplyDraft(topicID: 1_003, replyToPostNumber: 1,
                                        raw: "Synthetic base-account restoration draft.")
        let draftStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults, key: AppContainer.fixtureCommunityReplyDraftKey
        )
        #expect(await draftStore.saveDraft(draft) == .stored)
        let accountBytes = try #require(defaults.data(forKey: projectionKey))
        let draftBytes = try #require(defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey))
        let receiptBytes = try #require(defaults.data(forKey: "LessonSession.acceptedStarts.v1"))

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restoredRuntime = try makeRoot(scenario: scenario, runID: runID)
        let restored = try #require(restoredRuntime.container as? UITestDashboardAppContainer)
        let restoredProjection = try #require(restored.accountProjection)
        #expect(try await restoredProjection.snapshot() == confirmed)
        #expect(restored.studyProfile == profile)
        let restoredDraftStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults, key: AppContainer.fixtureCommunityReplyDraftKey
        )
        #expect(await restoredDraftStore.draft(for: draft.topicID) == draft)
        let restoredLessons = try await restored.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
        #expect(restoredLessons.map(\.assignmentID) == [43, 44])
        let today = restored.makeDashboardViewModel()
        await today.load()
        #expect(today.forecast?.availableLessonsCount == 2)
        #expect(today.forecast?.availableReviewsCount == 12)
        #expect(defaults.data(forKey: projectionKey) == accountBytes)
        #expect(defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey) == draftBytes)
        #expect(defaults.data(forKey: "LessonSession.acceptedStarts.v1") == receiptBytes)
        #expect(first.isolation.snapshot().records.filter {
            $0.kind == .lessonCompletion && $0.result == .succeeded
        }.count == 1)
        #expect(restored.isolation.snapshot().records.isEmpty)
        #expect(first.isolation.snapshot().externalRequests.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    private func arguments(for scenario: FixtureAccountScenario) -> [String] {
        ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
         "-FixtureAccountScenario", scenario.rawValue]
    }

    private func makeRoot(
        scenario: FixtureAccountScenario, runID: String, extraArguments: [String] = []
    ) throws -> RootAppRuntime {
        let launchArguments = arguments(for: scenario) + extraArguments
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        try #require(NetworkRequestPolicy.resolved(arguments: launchArguments, environment: environment) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: launchArguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Community base-account tests must never construct production dependencies.")
            }
        )
        try #require(runtime.isFixture)
        return runtime
    }
}
