import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct SubjectAdjacentHeldRootTests {
    @Test("Held adjacent failure uses the root release control and survives reconstruction")
    func test_adjacentHeld503_rootRelease_retriesAndReconstructsWithoutRearmingFailure() async throws {
        let runID = "subject-adjacent-held-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let selector = try heldSelector()
        let runtime = makeRuntime(runID: runID, selector: selector)
        // Fail before spawning a suspended operation when root adoption is absent.
        let control = try #require(runtime.fixtureManualLoadingController)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let executor = try #require(runtime.fixtureScriptExecutor)
        let isolation = try #require(runtime.fixtureIsolation)
        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load()
        try #require(catalog.state == .loaded)
        let subjects = catalog.subjects
        let room = try #require(subjects.first { $0.id == 301 })
        let kitchen = try #require(subjects.first { $0.id == 307 })
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        let counts = try #require(dashboard.forecast)
        #expect(try await executor.consumedAttemptCount(for: selector) == 0)

        let detail = container.makeSubjectDetailViewModel(subjectID: room.id)
        try await withOperation({ await detail.load() }) { operation in
            try await waitForHeld(executor, selector: selector)
            #expect(detail.state == .loaded)
            #expect(detail.subject == room)
            #expect(detail.previousSubject == nil)
            #expect(detail.nextSubject == nil)
            #expect(detail.adjacentContentError == nil)
            #expect(try await executor.consumedAttemptCount(for: selector) == 0)
            #expect(operation.finished == false)
            await control.releaseHeldLoads()
            try await waitUntil { operation.finished }
        }
        #expect(detail.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
        #expect(try await executor.consumedAttemptCount(for: selector) == 1)
        let material = detail.studyMaterial
        let patterns = detail.usagePatterns
        let assignment = detail.assignment
        let statistics = detail.reviewStatistic
        let freshness = detail.lastSyncDate

        try await withOperation({ await detail.retryAdjacentContent() }) { operation in
            try await waitForHeld(executor, selector: selector)
            #expect(detail.subject == room)
            #expect(detail.nextSubject == nil)
            #expect(detail.adjacentContentError == nil)
            #expect(operation.finished == false)
            #expect(try await executor.consumedAttemptCount(for: selector) == 1)
            await control.releaseHeldLoads()
            try await waitUntil { operation.finished }
        }
        #expect(detail.nextSubject == kitchen)
        #expect(detail.adjacentContentError == nil)
        #expect(try await executor.consumedAttemptCount(for: selector) == 2)
        #expect(detail.studyMaterial == material)
        #expect(detail.usagePatterns == patterns)
        #expect(detail.assignment == assignment)
        #expect(detail.reviewStatistic == statistics)
        #expect(detail.lastSyncDate == freshness)
        #expect(detail.relatedContentError == nil)
        #expect(detail.studyMaterialError == nil)
        #expect(detail.usagePatternsError == nil)
        #expect(detail.progressError == nil)
        #expect(detail.statisticsError == nil)
        await catalog.load()
        await dashboard.refresh()
        #expect(catalog.subjects == subjects)
        #expect(dashboard.forecast?.availableLessonsCount == counts.availableLessonsCount)
        #expect(dashboard.forecast?.availableReviewsCount == counts.availableReviewsCount)
        expectIsolated(isolation)

        // All old tasks have drained. Preserve durable attempts, changing only root admission.
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeRuntime(runID: runID, selector: selector)
        let restoredControl = try #require(restored.fixtureManualLoadingController)
        let restoredContainer = try #require(restored.container as? UITestDashboardAppContainer)
        let restoredExecutor = try #require(restored.fixtureScriptExecutor)
        let restoredIsolation = try #require(restored.fixtureIsolation)
        let restoredDetail = restoredContainer.makeSubjectDetailViewModel(subjectID: room.id)
        #expect(try await restoredExecutor.consumedAttemptCount(for: selector) == 2)
        try await withOperation({ await restoredDetail.load() }) { operation in
            try await waitForHeld(restoredExecutor, selector: selector)
            #expect(restoredDetail.subject == room)
            #expect(restoredDetail.nextSubject == nil)
            #expect(restoredDetail.adjacentContentError == nil)
            #expect(operation.finished == false)
            #expect(try await restoredExecutor.consumedAttemptCount(for: selector) == 2)
            await restoredControl.releaseHeldLoads()
            try await waitUntil { operation.finished }
        }
        #expect(restoredDetail.state == .loaded)
        #expect(restoredDetail.nextSubject == kitchen)
        #expect(restoredDetail.adjacentContentError == nil)
        #expect(try await restoredExecutor.consumedAttemptCount(for: selector) == 3)
        expectIsolated(restoredIsolation)
    }

    @Test("Adjacent manual release does not release an unrelated Settings load")
    func test_adjacentHeldRead_rootRelease_leavesSettingsGateHeld() async throws {
        let runID = "subject-adjacent-held-settings-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let selector = try heldSelector()
        let runtime = makeRuntime(
            runID: runID, selector: selector, extraArguments: ["-FixtureSettingsLoadHold"]
        )
        let control = try #require(runtime.fixtureManualLoadingController)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let executor = try #require(runtime.fixtureScriptExecutor)
        let isolation = try #require(runtime.fixtureIsolation)
        let settingsGate = try #require(container.settingsLoadGate)
        let settings = container.makeSettingsHubViewModel()
        let detail = container.makeSubjectDetailViewModel(subjectID: 301)

        try await withOperation({ await settings.load() }) { settingsOperation in
            try await waitUntil { settings.loadState == .loading }
            try await withOperation({ await detail.load() }) { adjacentOperation in
                try await waitForHeld(executor, selector: selector)
                await control.releaseHeldLoads()
                try await waitUntil { adjacentOperation.finished }
            }
            #expect(detail.subject?.id == 301)
            #expect(detail.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
            #expect(try await executor.consumedAttemptCount(for: selector) == 1)
            #expect(settings.loadState == .loading)
            #expect(settingsOperation.finished == false)
            // Complete a second adjacent attempt while Settings must remain suspended.
            try await withOperation({ await detail.retryAdjacentContent() }) { adjacentOperation in
                try await waitForHeld(executor, selector: selector)
                await control.releaseHeldLoads()
                try await waitUntil { adjacentOperation.finished }
            }
            #expect(detail.nextSubject?.id == 307)
            #expect(settings.loadState == .loading)
            #expect(settingsOperation.finished == false)
            await settingsGate.release()
            try await waitUntil { settingsOperation.finished }
            #expect(settings.isLoaded)
        }
        expectIsolated(isolation)
    }

    private func heldSelector() throws -> HermeticFixtureScriptSelector {
        let scripts = HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.subjectDetailAdjacent]
        let candidate = scripts?.first {
            $0.phase == .initial && $0.gate == .heldUntilReleased &&
                $0.outcome == .failsOnce(.serverUnavailable(statusCode: 503))
        }
        let script = try #require(candidate)
        let selector = HermeticFixtureScriptSelector.read(surface: .subjectDetailAdjacent, script: script)
        #expect(selector.stateKey.storageIdentifier ==
            "read.subjectDetailAdjacent.initial.heldUntilReleased.fail-once-server-503.noPriorData")
        return selector
    }

    private func makeRuntime(
        runID: String,
        selector: HermeticFixtureScriptSelector,
        extraArguments: [String] = []
    ) -> RootAppRuntime {
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel",
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureManualLoadingControl"
        ] + extraArguments
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID,
            "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        return RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                #expect(accountID == FixtureAccountScenario.activeMidLevel.rawValue)
                return try .testingFixtureProcess(
                    arguments: arguments, environment: environment,
                    boundaryIsActive: true, accountID: accountID
                )
            },
            makeProductionRuntime: {
                preconditionFailure("Held adjacent root contracts must not construct production dependencies.")
            }
        )
    }

    private func waitForHeld(
        _ executor: HermeticFixtureScriptExecutor,
        selector: HermeticFixtureScriptSelector
    ) async throws {
        try await waitUntil { try await executor.waitingExecutionCount(for: selector) == 1 }
    }

    /// Observe a public seam with a monotonic deadline, not a sleep-based ordering guess.
    private func waitUntil(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ condition: @MainActor () async throws -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while clock.now < deadline {
            if try await condition() { return }
            try Task.checkCancellation()
            await Task.yield()
        }
        let satisfied = try await condition()
        try #require(satisfied, "Timed out waiting for a fixture lifecycle boundary.", sourceLocation: sourceLocation)
    }

    private func expectIsolated(
        _ isolation: FixtureIsolationBoundary,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(isolation.snapshot().externalRequests.isEmpty, sourceLocation: sourceLocation)
        #expect(isolation.snapshot().records.isEmpty, sourceLocation: sourceLocation)
    }

    /// Cancel and drain even when a requirement throws; cancellation releases executor waiters.
    private func withOperation(
        _ action: @escaping @MainActor () async -> Void,
        body: (Operation) async throws -> Void
    ) async throws {
        let operation = Operation()
        let task = Task { @MainActor in
            defer { operation.finished = true }
            await action()
        }
        do {
            try await body(operation)
        } catch {
            task.cancel()
            await task.value
            throw error
        }
        task.cancel()
        await task.value
    }

    private final class Operation {
        var finished = false
    }
}
