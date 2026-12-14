import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureEmptyQueuesAgreementTests {
    @Test("Empty current Review queues agree across Summary, Today and assignments after refresh and relaunch")
    func emptyQueuesRetainZeroDueAgreementAcrossRootReaders() async throws {
        let runID = "empty-queues-agreement-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                            "-FixtureAccountScenario", FixtureAccountScenario.emptyQueues.rawValue],
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                              "WANIKANI_NETWORK_DENY_ALL": "1"],
                makeProductionRuntime: {
                    preconditionFailure("Empty-queue agreement must never construct production dependencies.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            let summaryDueIDs = container.summary.data.reviews
                .filter { $0.availableAt <= container.clock.date }
                .flatMap(\.subjectIDs)
            try #require(summaryDueIDs.isEmpty)
            let today = container.makeDashboardViewModel()
            let reviewRepository = container.makeFixtureReviewSessionRepository()

            for read in 0...1 {
                if read == 0 {
                    await today.load()
                } else {
                    await today.refresh()
                }
                try #require(today.state == .loaded)
                #expect(today.refreshErrorMessage == nil)
                let summaryForecast = try #require(today.forecast)
                let assignmentForecast = try #require(today.assignmentForecast)
                let reviewQueue = try await reviewRepository.startReviewSession()
                #expect(summaryForecast.availableReviewsCount == summaryDueIDs.count)
                #expect(assignmentForecast.availableNowCount == summaryDueIDs.count,
                        "An empty current queue must not advertise due assignments in Today's forecast.")
                #expect(reviewQueue.count == summaryDueIDs.count)
            }

            let reviews = container.makeReviewsViewModel()
            await reviews.load()
            #expect(reviews.state == .empty)
            #expect(container.isolation.snapshot().records.filter {
                [.lessonCompletion, .reviewSubmission].contains($0.kind)
            }.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }
}
