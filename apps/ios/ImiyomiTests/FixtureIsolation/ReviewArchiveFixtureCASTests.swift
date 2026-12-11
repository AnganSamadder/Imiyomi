import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewArchiveFixtureCASTests: XCTestCase {
    func test_changedReviewEvidenceRejectsReplacementWithoutChangingAccountOrNewerWork() async throws {
        let (runID, projection) = try makeProjection()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let original = try await projection.reviewStateData()
        let account = try await projection.snapshot()
        let newer = Data("newer saved work".utf8)
        try await projection.saveReviewStateData(newer)
        do {
            try await projection.replaceReviewStateData(Data("stale replacement".utf8), expected: original)
            XCTFail("Changed evidence must reject the archive replacement")
        } catch {
            XCTAssertEqual(error as? ReviewRecoveryQuarantineError, .evidenceChanged)
        }
        let saved = try await projection.reviewStateData()
        let retainedAccount = try await projection.snapshot()
        XCTAssertEqual(saved, newer)
        XCTAssertEqual(retainedAccount, account)
    }

    func test_matchingReviewReplacementPreservesUnrelatedAccountEnvelope() async throws {
        let (runID, projection) = try makeProjection()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let original = try await projection.reviewStateData()
        let account = try await projection.snapshot()
        let replacement = Data("atomic archive and successor envelope".utf8)
        try await projection.replaceReviewStateData(replacement, expected: original)
        let saved = try await projection.reviewStateData()
        let retainedAccount = try await projection.snapshot()
        XCTAssertEqual(saved, replacement)
        XCTAssertEqual(retainedAccount, account)
    }

    private func makeProjection() throws -> (String, UITestFixtureAccountProjectionStore) {
        let runID = "review-archive-cas-\(UUID().uuidString)"
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: { preconditionFailure("Archive CAS tests require synthetic storage") }
        )
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        return (runID, try XCTUnwrap(container.accountProjection))
    }
}
