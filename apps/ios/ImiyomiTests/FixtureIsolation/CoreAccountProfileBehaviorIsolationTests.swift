import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct CoreAccountProfileBehaviorIsolationTests {
    private final class ProductionBuildCounter {
        var value = 0
    }

    private struct Context {
        let runID: String
        let runtime: RootAppRuntime
        let container: UITestDashboardAppContainer
        let isolation: FixtureIsolationBoundary
        let productionBuildCounter: ProductionBuildCounter
    }

    @Test("New-user factories route empty account state without production dependencies")
    func newUserRoutesEmptyAccountFactoriesHermetically() async throws {
        let context = try makeContext(.newUser)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let dashboard = context.container.makeDashboardViewModel()
        let progress = context.container.makeProgressOverviewViewModel()
        let settings = context.container.makeSettingsHubViewModel()

        await dashboard.load()
        await progress.load()
        await settings.load()

        let forecast = try #require(dashboard.forecast)
        let snapshot = try #require(progress.snapshot)
        #expect(forecast.availableLessonsCount == 0)
        #expect(forecast.availableReviewsCount == 0)
        #expect(snapshot.subjects.isEmpty)
        #expect(snapshot.assignments.isEmpty)
        #expect(settings.accessInformation?.state == .free)
        assertHermetic(context)
    }

    @Test("High-workload factories route exact queue pressure without transport")
    func highWorkloadRoutesDashboardLessonsAndReviewsHermetically() async throws {
        let context = try makeContext(.highWorkload)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let dashboard = context.container.makeDashboardViewModel()
        let lessons = context.container.makeLessonsViewModel()
        let reviews = context.container.makeReviewsViewModel()

        await dashboard.load()
        await lessons.prefetchIfNeeded()
        await reviews.prefetchIfNeeded()

        let forecast = try #require(dashboard.forecast)
        #expect(forecast.availableLessonsCount == 80)
        #expect(forecast.availableReviewsCount == 200)
        #expect(forecast.reviewWorkloadAtHorizon == 240)
        #expect(lessons.state == .studying)
        #expect(lessons.currentSubject != nil)
        #expect(reviews.state == .ready)
        #expect(reviews.prompt != nil)
        assertHermetic(context)
    }

    @Test("Today alone permits a token change, but a saved review draft blocks it")
    func todayPrefetchDoesNotBlockReplacementBeforeStudyStarts() async throws {
        let context = try makeContext(.highWorkload)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let auth = context.runtime.authentication
        let dashboard = context.container.makeDashboardViewModel()
        let lessons = context.container.makeLessonsViewModel()
        let reviews = context.container.makeReviewsViewModel()
        let replacement = "fixture-replacement"
        try #require(auth.loginDisposition(for: replacement) == .confirmReplacement)

        await dashboard.load()
        async let readyLessons: Void = lessons.prefetchIfNeeded()
        async let readyReviews: Void = reviews.prefetchIfNeeded()
        _ = await (readyLessons, readyReviews)
        try #require(lessons.state == .studying && reviews.state == .ready)
        #expect(auth.loginDisposition(for: replacement) == .confirmReplacement)

        reviews.userAnswer = "draft"
        await reviews.persistVisibleSessionFromView()
        let repository = context.container.makeFixtureReviewSessionRepository()
        let saved = try await repository.fetchReviewSession()
        try #require(saved?.userAnswer == "draft")
        #expect(auth.loginDisposition(for: replacement) == .unfinishedWork)
        let afterInspection = try await repository.fetchReviewSession()
        #expect(afterInspection == saved)
        assertHermetic(context)
    }

    @Test("Token admission preserves an unreadable fixture projection")
    func damagedProjectionBlocksReplacementWithoutReseeding() throws {
        let context = try makeContext(.highWorkload)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(context.runID)"))
        let key = "FixtureAccount.confirmedProjection.v1"
        let damaged = Data([0xff, 0])
        defaults.set(damaged, forKey: key)

        #expect(context.runtime.authentication.loginDisposition(for: "fixture-replacement") == .unfinishedWork)
        #expect(defaults.data(forKey: key) == damaged)
        #expect(context.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Empty-queue factories route loaded dashboard and explicit empty study states")
    func emptyQueuesRouteExplicitEmptyStatesHermetically() async throws {
        let context = try makeContext(.emptyQueues)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let dashboard = context.container.makeDashboardViewModel()
        let lessons = context.container.makeLessonsViewModel()
        let reviews = context.container.makeReviewsViewModel()

        await dashboard.load()
        await lessons.prefetchIfNeeded()
        await reviews.prefetchIfNeeded()

        let forecast = try #require(dashboard.forecast)
        #expect(dashboard.state == .loaded)
        #expect(forecast.availableLessonsCount == 0)
        #expect(forecast.availableReviewsCount == 0)
        #expect(lessons.state == .empty)
        #expect(reviews.state == .empty)
        assertHermetic(context)
    }

    @Test("Lesson profile routes a real Lesson study state without production dependencies")
    func lessonsRoutesStudyFactoryHermetically() async throws {
        let context = try makeContext(.lessons)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let lessons = context.container.makeLessonsViewModel()

        await lessons.prefetchIfNeeded()

        #expect(lessons.state == .studying)
        #expect(lessons.currentSubject?.id == 302)
        #expect(lessons.currentSubject?.primaryMeaning == "Part")
        assertHermetic(context)
    }

    @Test("Review profile routes a real paired Review prompt without transport")
    func reviewsRoutesPairedPromptFactoryHermetically() async throws {
        let context = try makeContext(.reviews)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let reviews = context.container.makeReviewsViewModel()

        await reviews.prefetchIfNeeded()

        #expect(reviews.state == .ready)
        #expect(reviews.prompt != nil)
        #expect(reviews.currentSubject != nil)
        assertHermetic(context)
    }

    @Test("Burned-subject factories route burned catalog and Extra Study data locally")
    func burnedSubjectsRouteCatalogAndExtraStudyFactoriesHermetically() async throws {
        let context = try makeContext(.burnedSubjects)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let catalog = context.container.makeSubjectCatalogViewModel()
        let extraStudy = context.container.makeExtraStudyViewModel()

        await catalog.load()
        await extraStudy.load(now: UITestDashboardFixture.now)

        #expect(catalog.state == .loaded)
        #expect(catalog.subjects.contains { $0.catalogState == .burned })
        #expect(extraStudy.state == .loaded)
        #expect(extraStudy.count(for: .burnedItems) > 0)
        assertHermetic(context)
    }

    @Test("Critical-item profile routes weak-item Progress output without transport")
    func criticalItemsRouteProgressFactoryHermetically() async throws {
        let context = try makeContext(.criticalItems)
        defer { RootAppRuntime.disposeFixtureState(runID: context.runID) }
        let progress = context.container.makeProgressOverviewViewModel()

        await progress.load()

        let snapshot = try #require(progress.snapshot)
        #expect(progress.state == .loaded)
        #expect(snapshot.criticalItems.isEmpty == false)
        #expect(snapshot.criticalItems.first?.percentageCorrect == 42)
        assertHermetic(context)
    }

    private func makeContext(_ scenario: FixtureAccountScenario) throws -> Context {
        let runID = "wave117b-\(scenario.rawValue)-\(UUID().uuidString)"
        let counter = ProductionBuildCounter()
        let runtime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount",
                "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario",
                scenario.rawValue
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                counter.value += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                )
            }
        )
        return Context(
            runID: runID,
            runtime: runtime,
            container: try #require(runtime.container as? UITestDashboardAppContainer),
            isolation: try #require(runtime.fixtureIsolation),
            productionBuildCounter: counter
        )
    }

    private func assertHermetic(_ context: Context) {
        let communityRepository = context.container.makeCommunityRepository()
        let reviewPresentation = context.container.makeReviewPresentationDependencies()
        let externalClient = context.container.makeExternalEffectsNetworkClient()

        #expect(context.productionBuildCounter.value == 0)
        #expect(context.runtime.isFixture)
        #expect(context.runtime.authentication.apiToken == "fixture-account-token")
        #expect(context.container.runtimeDependencyMode == .fixture(runID: context.runID))
        #expect(((context.container as Any) is AppContainer) == false)
        #expect(
            ((context.runtime.pendingAuthenticationIntentStore as Any)
                is UserDefaultsPendingAuthIntentStore) == false
        )
        #expect(communityRepository is FixtureCommunityRepository)
        #expect(((communityRepository as Any) is CommunityRepository) == false)
        #expect(
            ((reviewPresentation.enrichmentProvider as Any)
                is LinguisticEnrichmentManager) == false
        )
        #expect(externalClient is DenyAllFixtureNetworkClient)
        #expect(((externalClient as Any) is URLSessionNetworkClient) == false)
        #expect(context.isolation.snapshot().externalRequests.isEmpty)
    }
}
