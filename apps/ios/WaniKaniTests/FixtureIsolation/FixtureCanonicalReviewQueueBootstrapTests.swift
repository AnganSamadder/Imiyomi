import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct FixtureCanonicalReviewQueueBootstrapTests {
    @Test
    func test_legacyReviewRateLimitedRoot_bootstrapPreserves429WithoutCanonicalAdmission() async throws {
        let runID = "legacy-review-bootstrap-429-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-UITesting", "-UITestScenario", "reviewRateLimited",
            "-FixtureAccountAuthenticated"
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(
            arguments: arguments, environment: environment
        ) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Legacy fixture bootstrap must not construct production dependencies.")
            }
        )
        try #require(runtime.isFixture)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        try #require(container.studyProfile == nil)
        try #require(runtime.fixtureAuthenticationState == .loaded)
        try #require(runtime.bootstrapper is FixtureRootAppBootstrapper)
        var progressMessages: [String] = []

        do {
            try await runtime.bootstrapper.bootstrap(apiToken: "fixture-bootstrap-sentinel") {
                progressMessages.append($0)
            }
            Issue.record("The legacy Review rate-limit root must retain its real bootstrap 429.")
        } catch NetworkError.rateLimited(let retryAfter) {
            #expect(retryAfter == 3)
        } catch {
            Issue.record("Expected the legacy bootstrap 429, received \(error).")
        }

        #expect(container.studyProfile == nil)
        #expect(progressMessages.isEmpty)
        #expect(await container.reviewQueueAttemptCount() == 0)
        let isolation = try #require(runtime.fixtureIsolation)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
    }
}
