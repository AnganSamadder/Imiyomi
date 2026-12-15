import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureInitialPassedCreditTests {
    @Test(arguments: [FixtureAccountScenario.activeMidLevel, .emptyQueues])
    func test_initialAccount_guruCredit_agreesWithProgressTotalsAndPassedItems(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "initial-passed-credit-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: [
                "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", scenario.rawValue
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Initial passed-credit contracts must never construct production.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let store = try #require(container.accountProjection)
        let initial = try await store.snapshot()
        let assignments = initial.assignments.filter { !$0.hidden }
        let guruOrBeyond = assignments.filter { $0.srsStage >= 5 }
        try #require(guruOrBeyond.isEmpty == false)
        let missingPassedAssignmentIDs = guruOrBeyond.filter { $0.passedAt == nil }.map(\.id)
        #expect(missingPassedAssignmentIDs.isEmpty,
                "Fresh Guru-or-higher assignments require permanent passed credit.")

        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        try #require(progress.state == .loaded)
        let snapshot = try #require(progress.snapshot)
        #expect(snapshot.subjects == initial.subjects)
        #expect(snapshot.assignments == assignments)
        let passedByAssignments = Set(assignments.filter { $0.passedAt != nil }.map(\.subjectID))
        let passedByItems = Set(snapshot.subjects.filter {
            snapshot.learningState(for: $0.id) == .passed
        }.map(\.id))
        // A regressed Apprentice assignment may retain passedAt and must still
        // count. Current SRS alone is not the expected membership calculation.
        #expect(passedByItems == passedByAssignments)

        for level in snapshot.levels {
            let levelSubjects = snapshot.subjects.filter { $0.level == level.level }
            guard levelSubjects.isEmpty == false else { continue }
            let counts: [(SubjectType, ProgressItemCount)] = [
                (.radical, level.radicals), (.kanji, level.kanji), (.vocabulary, level.vocabulary)
            ]
            for (type, count) in counts {
                let subjects = levelSubjects.filter { $0.object == type.rawValue }
                #expect(count.total == subjects.count)
                #expect(count.completed == subjects.filter { passedByItems.contains($0.id) }.count)
            }
        }
        #expect(try await store.snapshot() == initial)
        #expect(container.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }
}
