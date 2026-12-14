import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureCriticalStatisticsAdmissionTests {
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"

    @Test(arguments: [false, true])
    func test_makeValidatedContainer_missingOrUnsupportedCriticalStatistics_refusesWithoutRewriting(
        unsupportedVersion: Bool
    ) async throws {
        let runID = "critical-statistics-admission-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeOrdinaryContainer(runID: runID, scenario: .criticalItems)
        let store = try #require(container.accountProjection,
            "This contract requires native critical account admission before compatibility setup.")
        _ = try await store.snapshot()
        let profile = try #require(container.studyProfile)
        try #require(profile.accountKind == FixtureAccountScenario.criticalItems.rawValue)
        try #require(profile.studyDate == container.clock.date)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let admittedBytes = try #require(defaults.data(forKey: projectionKey))
        let admittedEnvelope = try envelope(from: admittedBytes)
        try #require(admittedEnvelope["seedRevision"] as? Int == 1)
        let statistics = try #require(admittedEnvelope["reviewStatistics"] as? [String: Any])
        try #require(statistics["formatVersion"] as? Int == 1)
        let records = try #require(statistics["records"] as? [[String: Any]])
        let typedRecords = try JSONDecoder().decode([ReviewStatisticData].self,
            from: JSONSerialization.data(withJSONObject: records))
        try #require(typedRecords.map(\.subjectID) == [301])

        // The existing admission compatibility seam changes only the optional
        // payload boundary; account, receipts, profile and revision stay intact.
        var incompatibleEnvelope = admittedEnvelope
        if unsupportedVersion {
            var unsupportedStatistics = statistics
            unsupportedStatistics["formatVersion"] = 2
            incompatibleEnvelope["reviewStatistics"] = unsupportedStatistics
        } else {
            incompatibleEnvelope.removeValue(forKey: "reviewStatistics")
        }
        let incompatibleBytes = try JSONSerialization.data(
            withJSONObject: incompatibleEnvelope, options: [.sortedKeys]
        )
        let decodedIncompatible = try envelope(from: incompatibleBytes)
        try #require(NSDictionary(dictionary: decodedIncompatible.filter {
            $0.key != "reviewStatistics"
        }).isEqual(NSDictionary(dictionary: admittedEnvelope.filter {
            $0.key != "reviewStatistics"
        })))
        if unsupportedVersion {
            let payload = try #require(decodedIncompatible["reviewStatistics"] as? [String: Any])
            try #require(payload["formatVersion"] as? Int == 2)
            try #require(NSDictionary(dictionary: payload.filter { $0.key != "formatVersion" })
                .isEqual(NSDictionary(dictionary: statistics.filter { $0.key != "formatVersion" })))
        } else {
            try #require(decodedIncompatible["reviewStatistics"] == nil)
        }
        defaults.set(incompatibleBytes, forKey: projectionKey)
        defaults.set(Data([0x01, 0x7F, 0x00]), forKey: "statistics-admission-sentinel")
        // Exact byte preservation starts after explicit JSON compatibility setup.
        let before = try #require(defaults.persistentDomain(forName: suite))
        try #require(before[projectionKey] as? Data == incompatibleBytes)
        let admissionIsolation = FixtureIsolationBoundary()

        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .criticalItems,
                isolation: admissionIsolation, fixtureRunID: runID,
                arguments: ordinaryArguments(for: .criticalItems),
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Missing or unsupported critical statistics must reject admission before metadata writes.")
        } catch {
            // This contract requires rejection, not a new product error API.
            print("Critical statistics admission rejected formatVersion \(unsupportedVersion ? "2" : "absent"): \(error)")
        }

        expectPreservedDomain(defaults, suite: suite, before: before, bytes: incompatibleBytes)
        for isolation in [container.isolation, admissionIsolation] {
            #expect(isolation.snapshot().records.isEmpty)
            #expect(isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test
    func test_activeAccount_withoutStatistics_restoresAndLoadsWithoutBackfill() async throws {
        let runID = "active-statistics-compatibility-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let first = try makeOrdinaryContainer(runID: runID, scenario: .activeMidLevel)
        let firstStore = try #require(first.accountProjection)
        let account = try await firstStore.snapshot()
        let profile = try #require(first.studyProfile)
        try #require(profile.accountKind == FixtureAccountScenario.activeMidLevel.rawValue)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let admittedBytes = try #require(defaults.data(forKey: projectionKey))
        let admittedEnvelope = try envelope(from: admittedBytes)
        var legacyEnvelope = admittedEnvelope
        legacyEnvelope.removeValue(forKey: "reviewStatistics")
        let legacyBytes = try JSONSerialization.data(withJSONObject: legacyEnvelope, options: [.sortedKeys])
        let decodedLegacy = try envelope(from: legacyBytes)
        try #require(decodedLegacy["reviewStatistics"] == nil)
        try #require(NSDictionary(dictionary: decodedLegacy).isEqual(NSDictionary(dictionary:
            admittedEnvelope.filter { $0.key != "reviewStatistics" })))
        defaults.set(legacyBytes, forKey: projectionKey)
        defaults.set(Data([0x00, 0x7F, 0x01]), forKey: "statistics-compatibility-sentinel")
        let before = try #require(defaults.persistentDomain(forName: suite))
        try #require(before[projectionKey] as? Data == legacyBytes)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = try makeOrdinaryContainer(runID: runID, scenario: .activeMidLevel)
        let restoredStore = try #require(restored.accountProjection)
        #expect(restored.studyProfile == profile)
        expectPreservedDomain(defaults, suite: suite, before: before, bytes: legacyBytes)
        for _ in 0...1 {
            #expect(try await restoredStore.snapshot() == account)
            expectPreservedDomain(defaults, suite: suite, before: before, bytes: legacyBytes)
        }
        for isolation in [first.isolation, restored.isolation] {
            #expect(isolation.snapshot().records.isEmpty)
            #expect(isolation.snapshot().externalRequests.isEmpty)
        }
    }

    private func ordinaryArguments(for scenario: FixtureAccountScenario) -> [String] {
        [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", scenario.rawValue
        ]
    }

    private func makeOrdinaryContainer(
        runID: String, scenario: FixtureAccountScenario,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> UITestDashboardAppContainer {
        let arguments = ordinaryArguments(for: scenario)
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll,
            sourceLocation: sourceLocation)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Statistics admission contracts must never construct production dependencies.")
            }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer,
            sourceLocation: sourceLocation)
    }

    private func envelope(
        from bytes: Data, sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: bytes)
        return try #require(object as? [String: Any],
            sourceLocation: sourceLocation)
    }

    private func expectPreservedDomain(
        _ defaults: UserDefaults, suite: String, before: [String: Any], bytes: Data,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys), sourceLocation: sourceLocation)
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)),
            sourceLocation: sourceLocation)
        #expect(defaults.data(forKey: projectionKey) == bytes, sourceLocation: sourceLocation)
    }
}
