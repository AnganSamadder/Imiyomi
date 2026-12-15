import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureEmptyQueueEnvelopeLossTests {
    @Test
    func test_snapshot_admittedEmptyAccountLosesEnvelope_refusesWithoutReseeding() async throws {
        let runID = "empty-envelope-loss-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: [
                "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", FixtureAccountScenario.emptyQueues.rawValue
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Envelope-loss contracts must never construct production.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        // Current legacy empty composition fails here, before fault injection.
        let admittedStore = try #require(container.accountProjection)
        _ = try await admittedStore.snapshot()
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let projectionKey = "FixtureAccount.confirmedProjection.v1"
        var remainingDomain = try #require(defaults.persistentDomain(forName: suite))
        let admittedBytes = try #require(remainingDomain.removeValue(forKey: projectionKey) as? Data)
        try #require(admittedBytes.isEmpty == false)

        // The only injected loss is this UUID namespace's admitted envelope.
        defaults.removeObject(forKey: projectionKey)
        let afterLoss = defaults.persistentDomain(forName: suite) ?? [:]
        try #require(NSDictionary(dictionary: afterLoss).isEqual(NSDictionary(dictionary: remainingDomain)))
        try #require(defaults.object(forKey: projectionKey) == nil)

        do {
            _ = try await admittedStore.snapshot()
            Issue.record("An admitted empty account must not replenish its seed after envelope loss.")
        } catch {
            // Preserve the real rejection reason when root schedules execution.
            print("Admitted empty-account envelope loss rejected: \(error)")
        }

        let afterRead = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(afterRead.keys) == Set(remainingDomain.keys))
        #expect(NSDictionary(dictionary: afterRead).isEqual(NSDictionary(dictionary: remainingDomain)))
        #expect(defaults.object(forKey: projectionKey) == nil)
        #expect(container.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }
}
