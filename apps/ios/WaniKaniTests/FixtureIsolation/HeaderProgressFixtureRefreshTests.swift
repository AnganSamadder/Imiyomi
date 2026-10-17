import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct HeaderProgressFixtureRefreshTests {
    @Test
    func correctPercentageProbeRefreshAdvancesSyncAndActivityWithoutAccountProjection() async throws {
        let runID = "header-progress-refresh-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        // Match StudyHeaderUITests' probe launch, including its reset selector.
        let runtime = RootAppRuntime.make(
            arguments: [
                "-UITesting", "-darkModeEnabled", "NO",
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
                "-FixtureProgressCorrectPercentage"
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID,
                "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("The header refresh probe must not construct production dependencies.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        #expect(container.accountProjection == nil, "This dedicated probe must not adopt a fixed account sync date")
        let model = container.makeProgressOverviewViewModel()
        await model.loadForRouteEntry()
        let initial = try #require(model.snapshot)
        #expect(initial.lastSyncDate == UITestDashboardFixture.now.addingTimeInterval(-300))
        #expect(initial.summary(for: .allTime).completed == 32)

        await model.loadForRouteEntry()

        let refreshed = try #require(model.snapshot)
        #expect(model.state == .loaded)
        #expect(model.errorMessage == nil)
        #expect(refreshed.lastSyncDate == UITestDashboardFixture.now)
        #expect(refreshed.summary(for: .allTime).completed == 33)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }
}
