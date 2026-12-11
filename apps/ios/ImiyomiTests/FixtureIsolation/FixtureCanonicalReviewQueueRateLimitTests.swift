import Foundation
import os
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct FixtureCanonicalReviewQueueRateLimitTests {
    @Test
    func test_rateLimited_queueStart_restoresDeadlineThenRetriesOnceWithoutAccountMutation() async throws {
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "rateLimited"
        ]
        let runID = "canonical-review-queue-429-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(
            arguments: arguments, environment: environment
        ) == .denyAll)
        let studyDate = Date(timeIntervalSince1970: 1_736_956_800)
        let operationalStart = Date(timeIntervalSince1970: 1_800_000_000)
        let deadline = operationalStart.addingTimeInterval(3)
        let operationalClock = OSAllocatedUnfairLock<Date>(initialState: operationalStart)
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let dueIDs = [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21]
        var productionConstructionCount = 0

        @MainActor
        func makeAdmittedRoot(sourceLocation: SourceLocation = #_sourceLocation) async throws -> UITestDashboardAppContainer {
            let runtime = RootAppRuntime.make(
                arguments: arguments, environment: environment,
                fixtureReviewOperationalClock: { operationalClock.withLock { $0 } },
                makeProductionRuntime: {
                    productionConstructionCount += 1
                    preconditionFailure("Ordinary Review queue recovery must not construct production dependencies.")
                }
            )
            try #require(runtime.isFixture, sourceLocation: sourceLocation)
            let container = try #require(runtime.container as? UITestDashboardAppContainer, sourceLocation: sourceLocation)
            // Require ordinary canonical admission before consuming any queue failure.
            let profile = try #require(container.studyProfile, sourceLocation: sourceLocation)
            try #require(profile.accountKind == "rateLimited", sourceLocation: sourceLocation)
            try #require(profile.studyDate == studyDate, sourceLocation: sourceLocation)
            try #require(profile.calendar.identifier == .gregorian, sourceLocation: sourceLocation)
            try #require(profile.calendar.timeZone == .gmt, sourceLocation: sourceLocation)
            try #require(container.clock.date == studyDate, sourceLocation: sourceLocation)
            try #require(container.declaredAccountLevel == 4, sourceLocation: sourceLocation)
            try #require(container.accountProjection != nil, sourceLocation: sourceLocation)
            // Exercise startup rather than bypassing a permanently failing
            // fixture bootstrap by calling the Review factory directly.
            try await runtime.bootstrapper.bootstrap(apiToken: "fixture-bootstrap", progress: { _ in })
            return container
        }

        let first = try await makeAdmittedRoot()
        let firstStore = try #require(first.accountProjection)
        let before = try await firstStore.snapshot()
        try #require(before.currentLevel == 4)
        try #require(before.subjects.count == 51)
        try #require(before.assignments.count == 29)
        try #require(before.reviews.count == 32)
        try #require(before.lastFullSyncDate == studyDate.addingTimeInterval(-300))
        let dueAssignments = before.assignments.filter { dueIDs.contains($0.id) }.sorted { $0.id < $1.id }
        try #require(dueAssignments.map(\.id) == dueIDs)
        try #require(dueAssignments.map(\.subjectID) == dueIDs)
        try #require(dueAssignments.map(\.srsStage) == [2, 2, 2, 2, 5, 5, 5, 5, 5, 5, 5, 5])
        try await expectUnchangedReaders(first, account: before, studyDate: studyDate)
        #expect(await first.reviewQueueAttemptCount() == 0)

        let firstRepository = first.makeFixtureReviewSessionRepository()
        let model = first.makeReviewsViewModel()
        await model.load()
        try #require(await first.reviewQueueAttemptCount() == 1)
        #expect(model.state == .failed("Rate limited. Try again in 3 seconds."))
        #expect(model.retryAvailableAt == deadline)
        #expect(model.loadUnavailableReason == nil)
        #expect(model.canRetryLoad(at: operationalStart) == false)
        #expect(model.attemptHistory.isEmpty)
        let initialSession = try await firstRepository.fetchReviewSession()
        let cooldown = try #require(initialSession)
        #expect(cooldown.retryAvailableAt == deadline)
        #expect(cooldown.currentItem == nil && cooldown.currentPromptSource == nil)
        #expect(cooldown.unseenQueue.isEmpty && cooldown.activeQueue.isEmpty)
        #expect(cooldown.sessionItems.isEmpty && cooldown.attemptHistory.isEmpty)
        #expect(cooldown.userAnswer.isEmpty && cooldown.pendingCommitAssignmentID == nil)
        try await expectNoReviewMutation(first)
        try await expectUnchangedReaders(first, account: before, studyDate: studyDate)

        await model.retryLoad()
        #expect(await first.reviewQueueAttemptCount() == 1)
        let afterImmediateRetry = try await firstRepository.fetchReviewSession()
        #expect(afterImmediateRetry == cooldown)

        let beforeDeadline = operationalStart.addingTimeInterval(2)
        operationalClock.withLock { $0 = beforeDeadline }
        await model.retryLoad()
        #expect(await first.reviewQueueAttemptCount() == 1)
        #expect(model.retryAvailableAt == deadline)
        let afterEarlyRetry = try await firstRepository.fetchReviewSession()
        #expect(afterEarlyRetry == cooldown)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restoredRoot = try await makeAdmittedRoot()
        let restoredRepository = restoredRoot.makeFixtureReviewSessionRepository()
        let restored = restoredRoot.makeReviewsViewModel()
        await restored.load()
        #expect(await restoredRoot.reviewQueueAttemptCount() == 0)
        #expect(restored.retryAvailableAt == deadline)
        #expect(restored.canRetryLoad(at: beforeDeadline) == false)
        #expect(restored.attemptHistory.isEmpty)
        let afterRelaunch = try await restoredRepository.fetchReviewSession()
        #expect(afterRelaunch == cooldown)
        await restored.retryLoad()
        #expect(await restoredRoot.reviewQueueAttemptCount() == 0)
        let afterRestoredEarlyRetry = try await restoredRepository.fetchReviewSession()
        #expect(afterRestoredEarlyRetry == cooldown)
        try await expectNoReviewMutation(restoredRoot)
        try await expectUnchangedReaders(restoredRoot, account: before, studyDate: studyDate)

        operationalClock.withLock { $0 = deadline }
        #expect(restored.canRetryLoad(at: deadline))
        await restored.retryLoad()
        try #require(await restoredRoot.reviewQueueAttemptCount() == 1)
        try #require(restored.state == .ready && restored.phase == .answering)
        #expect(restored.retryAvailableAt == nil)
        #expect(restored.sessionPersistenceNotice == nil)
        #expect(restored.attemptHistory.isEmpty)
        try await expectReadyQueue(restoredRepository, dueIDs: dueIDs)
        try await expectNoReviewMutation(restoredRoot)
        try await expectUnchangedReaders(restoredRoot, account: before, studyDate: studyDate)
        #expect(await restoredRoot.reviewQueueAttemptCount() == 1)
        #expect(await first.reviewQueueAttemptCount() == 1)

        // A successful retry must not re-arm the same account's simulated 429.
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let finalRoot = try await makeAdmittedRoot()
        let finalModel = finalRoot.makeReviewsViewModel()
        await finalModel.load()
        try #require(await finalRoot.reviewQueueAttemptCount() == 1)
        try #require(finalModel.state == .ready && finalModel.phase == .answering)
        #expect(finalModel.retryAvailableAt == nil)
        #expect(finalModel.attemptHistory.isEmpty)
        try await expectReadyQueue(finalRoot.makeFixtureReviewSessionRepository(), dueIDs: dueIDs)
        try await expectNoReviewMutation(finalRoot)
        try await expectUnchangedReaders(finalRoot, account: before, studyDate: studyDate)
        #expect(await finalRoot.reviewQueueAttemptCount() == 1)
        #expect(defaults.data(forKey: "ReviewSession.acceptedSubmissions.v1") == nil)
        #expect(defaults.object(forKey: "ReviewSession.submittedAssignmentIDs") == nil)
        #expect(productionConstructionCount == 0)

        let audits = [first, restoredRoot, finalRoot].map { $0.isolation.snapshot() }
        #expect(audits.allSatisfy { $0.externalRequests.isEmpty })
        // Normal queue loading records harmless pruning even when nothing exists.
        #expect(audits.flatMap(\.records).allSatisfy {
            ($0.kind == .pendingReviewPrune || $0.kind == .activeReviewQueuePrune)
                && $0.result == .succeeded && $0.payload["removed"] == "false"
        })
    }

    private func expectReadyQueue(
        _ repository: UITestReviewSessionRepository, dueIDs: [Int],
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let saved = try await repository.fetchReviewSession()
        let session = try #require(saved, sourceLocation: sourceLocation)
        #expect(session.state == "ready", sourceLocation: sourceLocation)
        #expect(session.retryAvailableAt == nil, sourceLocation: sourceLocation)
        #expect(session.attemptHistory.isEmpty && session.userAnswer.isEmpty, sourceLocation: sourceLocation)
        let items = session.sessionItems.sorted { $0.assignmentID < $1.assignmentID }
        try #require(items.count == 12, sourceLocation: sourceLocation)
        #expect(items.map(\.assignmentID) == dueIDs, sourceLocation: sourceLocation)
        #expect(items.map(\.subjectID) == dueIDs, sourceLocation: sourceLocation)
        #expect(items.allSatisfy {
            $0.meaningCorrect == false && $0.readingCorrect == false
                && $0.incorrectMeaningAnswers == 0 && $0.incorrectReadingAnswers == 0
                && $0.pendingUpdatedAt == nil
        }, sourceLocation: sourceLocation)
    }

    private func expectNoReviewMutation(
        _ container: UITestDashboardAppContainer, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let repository = container.makeFixtureReviewSessionRepository()
        let pending = try await repository.fetchPendingReviews()
        let mutations = try await repository.fetchReviewMutations()
        let active = try await repository.fetchActiveQueueItems()
        let accepted = await repository.acceptedReviewAssignmentIDs()
        #expect(pending.isEmpty && mutations.isEmpty && active.isEmpty && accepted.isEmpty, sourceLocation: sourceLocation)
        #expect(container.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty, sourceLocation: sourceLocation)
    }

    private func expectUnchangedReaders(
        _ container: UITestDashboardAppContainer,
        account: HermeticFixtureAccountProjection, studyDate: Date,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let store = try #require(container.accountProjection, sourceLocation: sourceLocation)
        let today = container.makeDashboardViewModel()
        await today.load()
        await today.refresh()
        try #require(today.state == .loaded, sourceLocation: sourceLocation)
        #expect(today.forecast?.availableLessonsCount == 3, sourceLocation: sourceLocation)
        #expect(today.forecast?.availableReviewsCount == 12, sourceLocation: sourceLocation)
        #expect(today.progress?.srsStageCounts == SRSStageCounts(
            apprentice: 10, guru: 12, master: 3, enlightened: 1, burned: 0
        ), sourceLocation: sourceLocation)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        await progress.refresh()
        try #require(progress.state == .loaded, sourceLocation: sourceLocation)
        let snapshot = try #require(progress.snapshot, sourceLocation: sourceLocation)
        #expect(snapshot.assignments == account.assignments, sourceLocation: sourceLocation)
        #expect(snapshot.lastSyncDate == studyDate.addingTimeInterval(-300), sourceLocation: sourceLocation)
        let afterReads = try await store.snapshot()
        #expect(afterReads == account, sourceLocation: sourceLocation)
    }
}
