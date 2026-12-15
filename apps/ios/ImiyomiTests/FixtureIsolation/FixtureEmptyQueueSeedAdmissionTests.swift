import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureEmptyQueueSeedAdmissionTests {
    enum PreservedNamespace: String, CaseIterable, Sendable {
        case unrelatedValues
        case corruptProjection
    }

    @Test(arguments: PreservedNamespace.allCases)
    func test_makeValidatedContainer_preservedEmptyQueueNamespace_refusesBeforeAnyWrite(
        _ preservedNamespace: PreservedNamespace
    ) throws {
        let runID = "empty-seed-admission-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        try #require(defaults.persistentDomain(forName: suite)?.isEmpty != false)

        let sentinelBytes = Data([0xFF, 0x00, 0x5A, 0x81, 0x17])
        let dataKey: String
        let preserved: [String: Any]
        switch preservedNamespace {
        case .unrelatedValues:
            dataKey = "AdmissionContract.unrelatedData"
            preserved = [
                dataKey: sentinelBytes,
                "AdmissionContract.unrelatedString": "Synthetic preserved namespace",
                "AdmissionContract.unrelatedDate": Date(timeIntervalSince1970: 1_736_956_500)
            ]
        case .corruptProjection:
            // Compatibility setup only; do not decode private projection envelopes.
            dataKey = "FixtureAccount.confirmedProjection.v1"
            preserved = [dataKey: sentinelBytes]
        }
        defaults.setPersistentDomain(preserved, forName: suite)
        let before = try #require(defaults.persistentDomain(forName: suite))
        try #require(NSDictionary(dictionary: before).isEqual(NSDictionary(dictionary: preserved)))
        try #require(Set(before.keys) == Set(preserved.keys))
        try #require(defaults.data(forKey: dataKey) == sentinelBytes)
        let isolation = FixtureIsolationBoundary()

        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel,
                fixtureScenario: .emptyQueues,
                isolation: isolation,
                fixtureRunID: runID,
                arguments: [
                    "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                    "-FixtureAccountScenario", FixtureAccountScenario.emptyQueues.rawValue
                ],
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Preserved empty-queue account data must reject admission before constructor writes.")
        } catch {
            // Preserve the actual reason in run output without depending on a future
            // admission-error type. All input and namespace data is synthetic.
            print("Empty-queue admission rejected \(preservedNamespace.rawValue): \(error)")
        }

        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(defaults.data(forKey: dataKey) == sentinelBytes)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
    }
}
