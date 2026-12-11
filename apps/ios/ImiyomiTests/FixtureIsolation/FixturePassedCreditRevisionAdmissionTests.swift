import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixturePassedCreditRevisionAdmissionTests {
    @Test(arguments: [FixtureAccountScenario.activeMidLevel, .emptyQueues])
    func test_makeValidatedContainer_legacyPassedCreditRevision_refusesWithoutRewriting(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "passed-revision-admission-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", scenario.rawValue
        ]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Passed-credit revision contracts must never construct production.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let store = try #require(container.accountProjection)
        _ = try await store.snapshot()
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let projectionKey = "FixtureAccount.confirmedProjection.v1"
        let admittedBytes = try #require(defaults.data(forKey: projectionKey))
        let admittedObject = try JSONSerialization.jsonObject(with: admittedBytes)
        let admittedEnvelope = try #require(admittedObject as? [String: Any])

        // Explicit wire-compatibility setup only. Do not change account, receipt,
        // profile or review-state values, and never synthesize passed dates.
        var legacyEnvelope = admittedEnvelope
        if scenario == .activeMidLevel {
            legacyEnvelope.removeValue(forKey: "seedRevision")
        } else {
            legacyEnvelope["seedRevision"] = 1
        }
        let legacyBytes = try JSONSerialization.data(withJSONObject: legacyEnvelope, options: [.sortedKeys])
        let legacyObject = try JSONSerialization.jsonObject(with: legacyBytes)
        let decodedLegacy = try #require(legacyObject as? [String: Any])
        let originalValues = admittedEnvelope.filter { $0.key != "seedRevision" }
        let preservedValues = decodedLegacy.filter { $0.key != "seedRevision" }
        try #require(NSDictionary(dictionary: preservedValues).isEqual(NSDictionary(dictionary: originalValues)))
        if scenario == .activeMidLevel {
            try #require(decodedLegacy["seedRevision"] == nil)
        } else {
            try #require(decodedLegacy["seedRevision"] as? Int == 1)
        }
        defaults.set(legacyBytes, forKey: projectionKey)
        // JSON setup may reorder bytes. Exact preservation starts from this
        // synthetic legacy envelope, not from the original JSON encoding.
        let before = try #require(defaults.persistentDomain(forName: suite))
        try #require(before[projectionKey] as? Data == legacyBytes)
        let admissionIsolation = FixtureIsolationBoundary()

        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: scenario,
                isolation: admissionIsolation, fixtureRunID: runID,
                arguments: arguments, audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("A legacy passed-credit seed revision must refuse admission before constructor writes.")
        } catch {
            print("Passed-credit revision admission rejected \(scenario.rawValue): \(error)")
        }

        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(defaults.data(forKey: projectionKey) == legacyBytes)
        for isolation in [container.isolation, admissionIsolation] {
            #expect(isolation.snapshot().externalRequests.isEmpty)
            #expect(isolation.snapshot().records.filter {
                [.lessonCompletion, .reviewSubmission].contains($0.kind)
            }.isEmpty)
        }
    }
}
