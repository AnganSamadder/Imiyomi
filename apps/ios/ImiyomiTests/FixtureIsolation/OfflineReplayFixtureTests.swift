import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct OfflineReplayFixtureTests {
    @Test
    func onlineWorkPreventsTheFixtureFromClaimingAnOfflineAnswer() async throws {
        let runID = "offline-replay-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "offline", "-FixtureResetPersistentState",
                        "-FixtureOfflineReview", "-FixtureReviewSingleRadical", "-UITestScenario", "reviewSubmissionRetry"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: { preconditionFailure("This test requires an isolated review fixture") }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let model = container.makeReviewsViewModel()
        model.setOfflineReviewAuthorization { 60 }
        await model.load()
        try #require(model.state == .ready)
        model.userAnswer = "Speech"
        await model.submitCurrentAnswer()
        try #require(model.lastAnswerCorrect == true)
        let repository = container.makeFixtureReviewSessionRepository()
        let pending = try await repository.fetchPendingReviews()
        let answer = try #require(pending.first)
        await model.next()
        let saved = try await repository.fetchOfflineReviewCompletions()
        let record = try #require(saved.first)
        try #require(record.syncStatus == .waiting)

        try await repository.upsertPendingReview(answer)
        _ = try await repository.syncOfflineReviewBacklog()
        #expect(try await repository.fetchOfflineReviewCompletions() == saved)
        try await repository.deletePendingReview(assignmentId: answer.assignmentID)
        let mutation = try await repository.prepareReviewMutation(record.payload)
        _ = try await container.makeFixtureReviewSessionRepository().syncOfflineReviewBacklog()
        #expect(try await repository.fetchReviewMutations() == [mutation])
        #expect(try await repository.fetchOfflineReviewCompletions() == saved)
        #expect(container.isolation.snapshot().records.allSatisfy { $0.kind != .reviewSubmission })
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }
}
