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

    @Test("Scripted active Subject readers share explicit Burned Part and canonical queues")
    func test_adjacentScript_activeAccount_coheresPartReadersAndHeldRecovery() async throws {
        let runID = "subject-adjacent-active-coherence-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let selector = try heldSelector()
        let runtime = makeRuntime(runID: runID, selector: selector)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let executor = try #require(runtime.fixtureScriptExecutor)
        let control = try #require(runtime.fixtureManualLoadingController)
        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load(level: 1)
        try #require(catalog.state == .loaded)
        let catalogPart = try #require(catalog.subjects.first { $0.id == 302 })
        try #require(catalogPart.object == "kanji" && catalogPart.catalogState == .burned)

        // Reach the reported Detail mismatch before requiring any new account policy.
        // Exit cancels/drains Part; it must not take Room's first release or outcome.
        let part = container.makeSubjectDetailViewModel(subjectID: 302)
        try await withOperation({ await part.load() }) { operation in
            try await waitForHeld(executor, selector: selector)
            try await waitUntil {
                part.assignment != nil && part.isProgressLoading == false
                    && part.isStatisticsLoading == false
            }
            await part.retryStatistics()
            #expect(part.subject == catalogPart)
            #expect(part.reviewStatistic == nil,
                "Part's declared no-history account must not inherit diagnostic 90% accuracy or streaks.")
            let assignment = try #require(part.assignment)
            try #require(assignment.subjectType == .kanji && assignment.srsStage == 9,
                "Catalog Burned Part must not become a vocabulary/Guru I Detail assignment.")
            #expect(assignment == declaredSubjectAssignment(subjectID: 302))
            #expect(part.progressError == nil && part.statisticsError == nil)
            #expect(operation.finished == false)
        }
        #expect(part.isAdjacentContentInterrupted)
        #expect(try await executor.waitingExecutionCount(for: selector) == 0)
        #expect(try await executor.consumedAttemptCount(for: selector) == 0)

        let projection = try #require(container.accountProjection)
        let account = try await projection.snapshot()
        #expect(account.currentLevel == 4)
        #expect(account.assignments.count == 32)
        #expect(account.reviews.contains { $0.subjectID == 302 } == false)
        let statistics = try await projection.accountAndReviewStatistics()
        #expect((statistics.statistics ?? []).contains { $0.subjectID == 302 } == false)
        for subjectID in [301, 302, 307] {
            #expect(account.assignments.first { $0.subjectID == subjectID }
                == declaredSubjectAssignment(subjectID: subjectID))
        }
        let assignmentsBySubject = Dictionary(uniqueKeysWithValues:
            account.assignments.map { ($0.subjectID, $0) })
        for subject in account.subjects {
            #expect(subject.catalogState == (assignmentsBySubject[subject.id]
                .map { SubjectCatalogState(assignment: $0) } ?? .locked))
        }
        #expect(account.subjects.first { $0.id == 303 }?.catalogState == .locked)
        let search = container.makeSubjectSearchViewModel()
        await search.searchImmediately(query: "Part")
        #expect(search.results.first { $0.id == 302 } == catalogPart)

        let progress = container.makeProgressOverviewViewModel()
        let dashboard = container.makeDashboardViewModel()
        await progress.load()
        await dashboard.load()
        try #require(progress.state == .loaded && dashboard.state == .loaded)
        let snapshot = try #require(progress.snapshot)
        let today = try #require(dashboard.progress)
        #expect(snapshot.subjects == account.subjects)
        #expect(snapshot.assignments == account.assignments)
        #expect(snapshot.lastSyncDate == account.lastFullSyncDate)
        #expect(snapshot.hasReviewStatisticHistory == false)
        #expect(snapshot.criticalItems.contains { $0.id == 302 } == false)
        #expect(snapshot.recentlyBurned.first { $0.id == 302 }?.subject == catalogPart)
        #expect(snapshot.periodSummaries[.allTime]?.completed == account.reviews.count)
        #expect(today.srsStageCounts == SRSStageCounts(
            apprentice: snapshot.srsCategories[.apprentice]?.total ?? 0,
            guru: snapshot.srsCategories[.guru]?.total ?? 0,
            master: snapshot.srsCategories[.master]?.total ?? 0,
            enlightened: snapshot.srsCategories[.enlightened]?.total ?? 0,
            burned: snapshot.srsCategories[.burned]?.total ?? 0
        ))
        #expect(today.srsStageCounts == SRSStageCounts(
            apprentice: 10, guru: 14, master: 3, enlightened: 1, burned: 1
        ))
        #expect(dashboard.forecast?.availableLessonsCount == 3)
        #expect(dashboard.forecast?.availableReviewsCount == 12)
        guard case .loaded(let availability) = dashboard.extraStudyState else {
            Issue.record("Today Extra Study must read the admitted scripted account.")
            return
        }
        #expect(availability.burnedItems.map(\.id) == [302])
        #expect(availability.recentMistakes.contains { $0.id == 302 } == false)
        let lessonQueue = try await container.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
        #expect(lessonQueue.map { [$0.assignmentID, $0.subject.id] }
            == [[42, 100], [43, 101], [44, 102]])
        let reviewQueue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        #expect(reviewQueue.map { [$0.id, $0.subjectID] } == (10...21).map { [$0, $0] })
        #expect(reviewQueue.allSatisfy { assignmentsBySubject[$0.subjectID] == $0 })
        #expect(lessonQueue.allSatisfy {
            assignmentsBySubject[$0.subject.id]?.id == $0.assignmentID
        })

        let room = container.makeSubjectDetailViewModel(subjectID: 301)
        try await withOperation({ await room.load() }) { operation in
            try await waitForHeld(executor, selector: selector)
            try await waitUntil {
                room.assignment != nil && room.componentRelatedState.items.count == 2
                    && room.isStudyMaterialLoading == false && room.isUsagePatternsLoading == false
                    && room.isStatisticsLoading == false
            }
            #expect(room.assignment == declaredSubjectAssignment(subjectID: 301))
            #expect(room.componentSubjects.first { $0.id == 302 } == catalogPart)
            #expect(room.componentSubjects.first { $0.id == 303 }?.catalogState == .locked)
            #expect(operation.finished == false)
        }
        #expect(room.isAdjacentContentInterrupted)
        #expect(room.isAdjacentContentLoading == false)
        #expect(room.adjacentContentError == nil)
        #expect(try await executor.consumedAttemptCount(for: selector) == 0)
        await room.load() // Retained-view reappearance must not start another read.
        #expect(room.isAdjacentContentInterrupted)
        #expect(try await executor.waitingExecutionCount(for: selector) == 0)
        let material = room.studyMaterial
        let patterns = room.usagePatterns
        let components = room.componentRelatedState
        try await withOperation({ await room.retryAdjacentContent() }) { operation in
            try await waitForHeld(executor, selector: selector)
            #expect(room.isAdjacentContentLoading && room.isAdjacentContentInterrupted == false)
            await control.releaseHeldLoads()
            try await waitUntil { operation.finished }
        }
        #expect(room.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
        #expect(try await executor.consumedAttemptCount(for: selector) == 1)
        try await withOperation({ await room.retryAdjacentContent() }) { operation in
            try await waitForHeld(executor, selector: selector)
            await control.releaseHeldLoads()
            try await waitUntil { operation.finished }
        }
        #expect(room.nextSubject?.id == 307)
        #expect(room.assignment == declaredSubjectAssignment(subjectID: 301))
        #expect(room.studyMaterial == material && room.usagePatterns == patterns)
        #expect(room.componentRelatedState == components)
        #expect(room.adjacentContentError == nil && room.isAdjacentContentInterrupted == false)
        #expect(try await executor.consumedAttemptCount(for: selector) == 2)
        #expect(try await projection.snapshot() == account)
        expectIsolated(container.isolation)
    }

    @Test("Scripted active account reconstructs without history or failure rearming and refuses revision 1")
    func test_adjacentScript_activeAccount_reconstructsAndRefusesOrdinaryRevision() async throws {
        let runID = "subject-adjacent-active-restoration-\(UUID().uuidString)"
        let ordinaryRunID = "subject-adjacent-active-revision-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: ordinaryRunID)
        }
        let selector = try heldSelector()
        var originalAccount: HermeticFixtureAccountProjection?
        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = makeRuntime(runID: runID, selector: selector)
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            let projection = try #require(container.accountProjection)
            let account = try await projection.snapshot()
            let executor = try #require(runtime.fixtureScriptExecutor)
            let control = try #require(runtime.fixtureManualLoadingController)
            if reconstruction == 0 {
                originalAccount = account
            } else {
                #expect(account == originalAccount)
            }
            #expect(account.assignments.first { $0.subjectID == 302 }
                == declaredSubjectAssignment(subjectID: 302))
            #expect(account.reviews.contains { $0.subjectID == 302 } == false)
            let statistics = try await projection.accountAndReviewStatistics()
            #expect((statistics.statistics ?? []).contains { $0.subjectID == 302 } == false)
            let expectedAttempts = reconstruction == 0 ? 0 : 2
            #expect(try await executor.consumedAttemptCount(for: selector) == expectedAttempts)

            let part = container.makeSubjectDetailViewModel(subjectID: 302)
            try await withOperation({ await part.load() }) { _ in
                try await waitForHeld(executor, selector: selector)
                try await waitUntil {
                    part.assignment != nil && part.isProgressLoading == false
                        && part.isStatisticsLoading == false
                }
                await part.retryStatistics()
                #expect(part.assignment == declaredSubjectAssignment(subjectID: 302))
                #expect(part.subject?.catalogState == .burned && part.reviewStatistic == nil)
            }
            #expect(try await executor.consumedAttemptCount(for: selector) == expectedAttempts)
            let room = container.makeSubjectDetailViewModel(subjectID: 301)
            try await withOperation({ await room.load() }) { operation in
                try await waitForHeld(executor, selector: selector)
                await control.releaseHeldLoads()
                try await waitUntil { operation.finished }
            }
            if reconstruction == 0 {
                #expect(room.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
                try await withOperation({ await room.retryAdjacentContent() }) { operation in
                    try await waitForHeld(executor, selector: selector)
                    await control.releaseHeldLoads()
                    try await waitUntil { operation.finished }
                }
            }
            #expect(room.nextSubject?.id == 307 && room.adjacentContentError == nil)
            #expect(try await executor.consumedAttemptCount(for: selector) == (reconstruction == 0 ? 2 : 3))
            #expect(try await projection.snapshot() == account)
            let lessons = try await container.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
            let reviews = try await container.makeFixtureReviewSessionRepository().startReviewSession()
            #expect(lessons.map { [$0.assignmentID, $0.subject.id] } == [[42, 100], [43, 101], [44, 102]])
            #expect(reviews.map { [$0.id, $0.subjectID] } == (10...21).map { [$0, $0] })
            expectIsolated(container.isolation)
        }

        // Establish revision 1 using its existing root, never by forging envelope bytes.
        let ordinaryArguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"]
        let ordinaryEnvironment = ["WANIKANI_UI_TEST_RUN_ID": ordinaryRunID,
            "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1"]
        let ordinary = RootAppRuntime.make(
            arguments: ordinaryArguments, environment: ordinaryEnvironment,
            makeProductionRuntime: {
                preconditionFailure("Revision refusal must not construct production dependencies.")
            }
        )
        let ordinaryContainer = try #require(ordinary.container as? UITestDashboardAppContainer)
        let ordinaryProjection = try #require(ordinaryContainer.accountProjection)
        let ordinaryAccount = try await ordinaryProjection.snapshot()
        #expect(ordinaryAccount.assignments.count == 29)
        #expect(ordinaryAccount.assignments.contains { $0.subjectID == 302 } == false)
        let suiteName = "WaniKani.Fixtures.Account.\(ordinaryRunID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let preservedDomain = try #require(defaults.persistentDomain(forName: suiteName))
        let selectedArguments = ordinaryArguments + [FixtureScriptLaunchSelection.argument,
            selector.stateKey.storageIdentifier, "-FixtureManualLoadingControl"]
        let resolvedSelection = try FixtureScriptLaunchSelection.resolve(arguments: selectedArguments)
        let selection = try #require(resolvedSelection)
        let selectedExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try .testingFixtureProcess(arguments: selectedArguments,
                environment: ordinaryEnvironment, boundaryIsActive: true, accountID: "activeMidLevel")
        )
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel,
                isolation: ordinaryContainer.isolation, fixtureRunID: ordinaryRunID,
                arguments: selectedArguments, fixtureScriptSelection: selection,
                fixtureScriptExecutor: selectedExecutor, audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("The scripted revision-2 account must refuse the preserved ordinary revision-1 domain.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Existing checked admission must refuse before fixture metadata writers.
        }
        #expect(NSDictionary(dictionary: defaults.persistentDomain(forName: suiteName) ?? [:])
            .isEqual(NSDictionary(dictionary: preservedDomain)))
        #expect(try await ordinaryProjection.snapshot() == ordinaryAccount)
        #expect(try await selectedExecutor.consumedAttemptCount(for: selector) == 0)
        expectIsolated(ordinaryContainer.isolation)
    }

    private func declaredSubjectAssignment(subjectID: Int) -> AssignmentSnapshot {
        let studyDate = UITestDashboardFixture.now
        let isPart = subjectID == 302
        return AssignmentSnapshot(
            id: 2_000 + subjectID, subjectID: subjectID,
            subjectType: isPart ? .kanji : .vocabulary, srsStage: isPart ? 9 : 5,
            availableAt: isPart ? nil : studyDate.addingTimeInterval(subjectID == 301 ? 4 * 3_600 : 8 * 3_600),
            unlockedAt: studyDate.addingTimeInterval(-14 * 86_400),
            startedAt: studyDate.addingTimeInterval(-12 * 86_400),
            passedAt: studyDate.addingTimeInterval(-10 * 86_400),
            burnedAt: isPart ? studyDate.addingTimeInterval(-2 * 86_400) : nil, hidden: false
        )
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
