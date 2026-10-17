import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct DashboardRecoveryDelayPolicyTests {
    enum Configuration: CaseIterable, Sendable {
        case defaultRecovery
        case extendedRecovery
        case loadingWithoutRecovery

        var arguments: [String] {
            switch self {
            case .defaultRecovery:
                ["-UITestDashboardRecovery"]
            case .extendedRecovery:
                ["-UITestDashboardRecovery", "-FixtureDashboardRecoveryExtendedRefresh"]
            case .loadingWithoutRecovery:
                ["-FixtureDashboardLoading", "-FixtureDashboardRecoveryExtendedRefresh"]
            }
        }

        var expectedSummaryDelays: [UInt64] {
            self == .extendedRecovery
                ? [8_000_000_000, 8_000_000_000, 16_000_000_000, 8_000_000_000]
                : [8_000_000_000, 8_000_000_000, 8_000_000_000, 8_000_000_000]
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: Configuration.allCases)
    func actualDashboardAdapterSelectsDelayFromStartupFlags(configuration: Configuration) async throws {
        let runID = "dashboard-delay-policy-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(runID: runID, arguments: configuration.arguments)
        let recovery = try #require(container.dashboardRecoveryState)
        let model = container.makeDashboardViewModel()

        for attempt in 1...4 {
            let owner = Task { await model.load() }
            defer { owner.cancel() }
            let entered = try await waitForEntries(attempt * 3, in: recovery)
            let wasFetching = model.isFetching
            // Observe the actual adapter's selected sleep, then cancel rather than waiting 8/16 seconds.
            owner.cancel()
            await owner.value
            try #require(entered, "All three repository endpoints must enter their real fixture wait")
            #expect(wasFetching)
            #expect(model.isFetching == false)
            let entries = await recovery.requestEntries
            #expect(entries.count == attempt * 3)
            let latest = Array(entries.suffix(3))
            #expect(latest.filter { $0.request == .summary }.count == 1)
            #expect(latest.filter { $0.request == .assignments }.count == 1)
            #expect(latest.filter { $0.request == .progress }.count == 1)
            #expect(latest.filter { $0.request != .summary }.allSatisfy {
                $0.delayNanoseconds == 8_000_000_000
            })
        }

        let entries = await recovery.requestEntries
        #expect(entries.filter { $0.request == .summary }.map(\.delayNanoseconds)
            == configuration.expectedSummaryDelays)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test
    func extendedFlagAloneDoesNotCreateRecoveryState() throws {
        let runID = "dashboard-delay-no-recovery-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(
            runID: runID, arguments: ["-FixtureDashboardRecoveryExtendedRefresh"]
        )
        #expect(container.dashboardRecoveryState == nil)
    }

    @Test(arguments: UITestDashboardRecoveryState.Request.allCases)
    func firstFailureIsSharedAcrossEndpointIdentities(
        first: UITestDashboardRecoveryState.Request
    ) async throws {
        let recovery = UITestDashboardRecoveryState(
            delayNanoseconds: 0, failureKind: .offline, failureRequestIndex: 1,
            extendsThirdSummaryRequest: true
        )
        await #expect(throws: NetworkError.noConnection) {
            try await recovery.beforeRequest(first)
        }
        for endpoint in UITestDashboardRecoveryState.Request.allCases where endpoint != first {
            try await recovery.beforeRequest(endpoint)
        }
        let entries = await recovery.requestEntries
        #expect(entries.count == 3)
        #expect(entries.allSatisfy { $0.delayNanoseconds == 0 })
    }

    private func makeContainer(runID: String, arguments: [String]) throws -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: [
                "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
            ] + arguments,
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID,
                "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Dashboard delay policy must use isolated fixture dependencies.")
            }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }

    private func waitForEntries(
        _ count: Int, in recovery: UITestDashboardRecoveryState
    ) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while clock.now < deadline {
            if await recovery.requestEntries.count >= count { return true }
            try await Task.sleep(for: .milliseconds(5))
        }
        return await recovery.requestEntries.count >= count
    }
}
