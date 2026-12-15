import XCTest
@testable import WaniKaniCore

private actor NonCancellingTestStartGate {
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { continuation = $0 }
    }

    func isWaiting() -> Bool {
        continuation != nil
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

final class HermeticFixtureScriptExecutionTests: XCTestCase {
    private var fixtureSuiteNames: [String] = []

    override func tearDown() {
        for suiteName in fixtureSuiteNames {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        fixtureSuiteNames.removeAll()
        super.tearDown()
    }

    func test_resolve_rejectsSurfaceScriptPairsOutsideClosedCatalog() async throws {
        let executor = try makeExecutor(runID: "wave86-closed-world")
        let unsupportedRead = try HermeticFixtureReadScript(
            phase: .refresh,
            gate: .immediate,
            outcome: .succeeds,
            dataPolicy: .retainLoadedData
        )
        let unsupportedValidation = try HermeticFixtureValidationScript(
            gate: .immediate,
            outcome: .failsOnce(.offline, then: .rejected)
        )

        do {
            _ = try await executor.resolve(.read(
                surface: .dashboardPriority,
                script: unsupportedRead
            ))
            XCTFail("Dashboard priority must not accept an unlisted refresh capability.")
        } catch let error as HermeticFixtureScriptContractError {
            guard case .unsupportedSelector = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }

        do {
            _ = try await executor.resolve(.validation(
                surface: .authenticationToken,
                script: unsupportedValidation
            ))
            XCTFail("Authentication must not accept a completion-only terminal result.")
        } catch let error as HermeticFixtureScriptContractError {
            guard case .unsupportedSelector = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_executeRead_preservesRetainedDataMetadataAcrossFailOnceRecovery() async throws {
        let executor = try makeExecutor(runID: "wave86-retained-read")
        let script = try HermeticFixtureReadScript(
            phase: .refresh,
            gate: .immediate,
            outcome: .failsOnce(.serverUnavailable(statusCode: 503)),
            dataPolicy: .retainLoadedData
        )
        let selector = HermeticFixtureScriptSelector.read(surface: .progress, script: script)

        let resolved = try await executor.resolve(selector)
        guard case .read(let read) = resolved else {
            return XCTFail("Expected a typed read resolution.")
        }
        XCTAssertEqual(read.dataPolicy, .retainLoadedData)

        let first = try await executor.executeRead(surface: .progress, script: script)
        let second = try await executor.executeRead(surface: .progress, script: script)
        XCTAssertEqual(first, HermeticFixtureReadExecutionResult(
            attempt: 1,
            terminal: .failed(.serverUnavailable(statusCode: 503)),
            dataPolicy: .retainLoadedData
        ))
        XCTAssertEqual(second, HermeticFixtureReadExecutionResult(
            attempt: 2,
            terminal: .succeeded,
            dataPolicy: .retainLoadedData
        ))
    }

    func test_heldRead_requiresExplicitReleaseBeforeConsumingAttempt() async throws {
        let executor = try makeExecutor(runID: "wave86-held-read")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .heldUntilReleased,
            outcome: .failsOnce(.offline),
            dataPolicy: .noPriorData
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .dashboardPriority,
            script: script
        )
        let execution = Task {
            try await executor.executeRead(surface: .dashboardPriority, script: script)
        }

        for _ in 0..<100 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        let waitingCount = try await executor.waitingExecutionCount(for: selector)
        let consumedCount = try await executor.consumedAttemptCount(for: selector)
        let releaseResult = try await executor.release(selector)
        XCTAssertEqual(waitingCount, 1)
        XCTAssertEqual(consumedCount, 0)
        XCTAssertEqual(releaseResult, .resumedWaitingExecution)

        let result = try await execution.value
        XCTAssertEqual(result.attempt, 1)
        XCTAssertEqual(result.terminal, .failed(.offline))
    }

    func test_cancelledHeldRead_doesNotConsumeAttemptOrLeaveWaiter() async throws {
        let executor = try makeExecutor(runID: "wave86-cancelled-read")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .heldUntilReleased,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .lessonStudyMaterial,
            script: script
        )
        let execution = Task {
            try await executor.executeRead(surface: .lessonStudyMaterial, script: script)
        }

        for _ in 0..<100 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        execution.cancel()
        do {
            _ = try await execution.value
            XCTFail("A cancelled held execution must not continue.")
        } catch is CancellationError {
            // Expected.
        }

        let waitingCount = try await executor.waitingExecutionCount(for: selector)
        let consumedCount = try await executor.consumedAttemptCount(for: selector)
        let releaseResult = try await executor.release(selector)
        XCTAssertEqual(waitingCount, 0)
        XCTAssertEqual(consumedCount, 0)
        XCTAssertEqual(releaseResult, .armedNextExecution)
        let resumed = try await executor.executeRead(
            surface: .lessonStudyMaterial,
            script: script
        )
        XCTAssertEqual(resumed.attempt, 1)
    }

    func test_release_armsOnlyOneFutureHeldExecution() async throws {
        let executor = try makeExecutor(runID: "wave86-single-release")
        let script = HermeticFixtureGenericMutationScript(
            capability: .communityReply,
            behavior: .holdFirstRequest
        )
        let selector = HermeticFixtureScriptSelector.genericMutation(script)

        let firstRelease = try await executor.release(selector)
        XCTAssertEqual(firstRelease, .armedNextExecution)
        do {
            _ = try await executor.release(selector)
            XCTFail("A second release must not silently authorize another mutation.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(
                error,
                .releaseAlreadyArmed(selector.stateKey.storageIdentifier)
            )
        }

        let result = try await executor.executeGenericMutation(script)
        XCTAssertEqual(result.attempt, 1)
        XCTAssertEqual(result.capability, .communityReply)
        XCTAssertEqual(result.terminal, .accepted)

        let second = try await executor.executeGenericMutation(script)
        XCTAssertEqual(second.attempt, 2)
        XCTAssertEqual(second.terminal, .accepted)
    }

    func test_preArmedCancellation_preservesPermitAndConsumesNoAttempt() async throws {
        let executor = try makeExecutor(runID: "wave86-prearmed-cancel")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .heldUntilReleased,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityTopic,
            script: script
        )
        let initialRelease = try await executor.release(selector)
        XCTAssertEqual(initialRelease, .armedNextExecution)

        let startGate = NonCancellingTestStartGate()
        let execution = Task {
            await startGate.wait()
            return try await executor.executeRead(surface: .communityTopic, script: script)
        }
        for _ in 0..<100 {
            if await startGate.isWaiting() { break }
            await Task.yield()
        }
        execution.cancel()
        await startGate.release()
        do {
            _ = try await execution.value
            XCTFail("Canceled work must not consume a pre-armed release.")
        } catch is CancellationError {
            // Expected.
        }

        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 0)
        do {
            _ = try await executor.release(selector)
            XCTFail("Cancellation must restore the already-armed permit.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(
                error,
                .releaseAlreadyArmed(selector.stateKey.storageIdentifier)
            )
        }
        let resumed = try await executor.executeRead(surface: .communityTopic, script: script)
        XCTAssertEqual(resumed.attempt, 1)
    }

    func test_releaseCancelRace_neverConsumesAttemptWithoutCompletion() async throws {
        let executor = try makeExecutor(runID: "wave86-release-cancel-race")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .heldUntilReleased,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityTopicPagination,
            script: script
        )
        let execution = Task {
            try await executor.executeRead(
                surface: .communityTopicPagination,
                script: script
            )
        }
        for _ in 0..<100 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }

        let releaseTask = Task { try await executor.release(selector) }
        execution.cancel()
        _ = try await releaseTask.value

        var completed = false
        do {
            _ = try await execution.value
            completed = true
        } catch is CancellationError {
            completed = false
        }
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        if completed {
            XCTAssertEqual(attemptCount, 1)
        } else {
            XCTAssertEqual(attemptCount, 0)
            do {
                _ = try await executor.release(selector)
                XCTFail("A canceled released waiter must restore its permit.")
            } catch let error as HermeticFixtureScriptContractError {
                XCTAssertEqual(
                    error,
                    .releaseAlreadyArmed(selector.stateKey.storageIdentifier)
                )
            }
        }
    }

    func test_concurrentHoldFirstRequests_reserveOnlyOneWaiter() async throws {
        let executor = try makeExecutor(runID: "wave86-concurrent-hold-first")
        let script = HermeticFixtureGenericMutationScript(
            capability: .communityBookmark,
            behavior: .holdFirstRequest
        )
        let selector = HermeticFixtureScriptSelector.genericMutation(script)
        let first = Task { try await executor.executeGenericMutation(script) }
        let second = Task { try await executor.executeGenericMutation(script) }

        for _ in 0..<100 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        let waitingCount = try await executor.waitingExecutionCount(for: selector)
        XCTAssertEqual(waitingCount, 1)
        _ = try await executor.release(selector)

        var successCount = 0
        var reservationErrorCount = 0
        for task in [first, second] {
            do {
                let result = try await task.value
                XCTAssertEqual(result.terminal, .accepted)
                successCount += 1
            } catch let error as HermeticFixtureScriptContractError {
                guard case .firstRequestHoldAlreadyReserved = error else {
                    return XCTFail("Unexpected contract error: \(error)")
                }
                reservationErrorCount += 1
            }
        }
        XCTAssertEqual(successCount, 1)
        XCTAssertEqual(reservationErrorCount, 1)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 1)
    }

    func test_executeValidation_preservesRejectedAndUnknownTerminalResults() async throws {
        let executor = try makeExecutor(runID: "wave86-validation-terminal")
        let rejected = try HermeticFixtureValidationScript(
            gate: .immediate,
            outcome: .failsOnce(.serverUnavailable(statusCode: 503), then: .rejected)
        )
        let unknown = try HermeticFixtureValidationScript(
            gate: .immediate,
            outcome: .failsOnce(.rateLimited(retryAfterSeconds: 3), then: .unknown)
        )

        let rejectedFirst = try await executor.executeValidation(
            surface: .lessonCompletionStatus,
            script: rejected
        )
        let rejectedSecond = try await executor.executeValidation(
            surface: .lessonCompletionStatus,
            script: rejected
        )
        let unknownFirst = try await executor.executeValidation(
            surface: .lessonCompletionStatus,
            script: unknown
        )
        let unknownSecond = try await executor.executeValidation(
            surface: .lessonCompletionStatus,
            script: unknown
        )

        XCTAssertEqual(
            rejectedFirst.terminal,
            .failed(.serverUnavailable(statusCode: 503))
        )
        XCTAssertEqual(rejectedSecond.terminal, .resolved(.rejected))
        XCTAssertEqual(
            unknownFirst.terminal,
            .failed(.rateLimited(retryAfterSeconds: 3))
        )
        XCTAssertEqual(unknownSecond.terminal, .resolved(.unknown))
    }

    func test_failOnceConsumption_survivesExecutorReconstruction() async throws {
        let capability = try makeCapability(runID: "wave86-relaunch")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .immediate,
            outcome: .failsOnce(.offline),
            dataPolicy: .noPriorData
        )
        let firstExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let first = try await firstExecutor.executeRead(
            surface: .communitySearch,
            script: script
        )

        let relaunchedExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let relaunched = try await relaunchedExecutor.executeRead(
            surface: .communitySearch,
            script: script
        )

        XCTAssertEqual(first.attempt, 1)
        XCTAssertEqual(first.terminal, .failed(.offline))
        XCTAssertEqual(relaunched.attempt, 2)
        XCTAssertEqual(relaunched.terminal, .succeeded)
    }

    func test_genericMutation_attemptsRemainCapabilitySpecific() async throws {
        let executor = try makeExecutor(runID: "wave86-mutation-capability")
        let reply = HermeticFixtureGenericMutationScript(
            capability: .communityReply,
            behavior: .offlineOnce
        )
        let like = HermeticFixtureGenericMutationScript(
            capability: .communityLike,
            behavior: .offlineOnce
        )

        let replyFirst = try await executor.executeGenericMutation(reply)
        let likeFirst = try await executor.executeGenericMutation(like)
        let replySecond = try await executor.executeGenericMutation(reply)

        XCTAssertEqual(replyFirst.capability, .communityReply)
        XCTAssertEqual(replyFirst.terminal, .offline)
        XCTAssertEqual(likeFirst.capability, .communityLike)
        XCTAssertEqual(likeFirst.attempt, 1)
        XCTAssertEqual(likeFirst.terminal, .offline)
        XCTAssertEqual(replySecond.attempt, 2)
        XCTAssertEqual(replySecond.terminal, .accepted)
    }

    func test_responseLostMutation_requiresReadVerificationAndForbidsRedispatch() async throws {
        let executor = try makeExecutor(runID: "wave86-response-lost-verification")
        let script = HermeticFixtureGenericMutationScript(
            capability: .communityReply,
            behavior: .responseLostNotAcceptedOnce
        )
        let selector = HermeticFixtureScriptSelector.genericMutation(script)

        let dispatch = try await executor.executeGenericMutation(script)
        XCTAssertEqual(dispatch.attempt, 1)
        XCTAssertEqual(dispatch.terminal, .responseLost)
        do {
            _ = try await executor.executeGenericMutation(script)
            XCTFail("A lost response must never make a second dispatch appear accepted.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(
                error,
                .repeatedResponseLostDispatchForbidden(selector.stateKey.storageIdentifier)
            )
        }

        let verification = try await executor.verifyGenericMutationNotAccepted(script)
        XCTAssertEqual(verification.capability, .communityReply)
        XCTAssertEqual(verification.operation, .verifyNotAccepted)
        XCTAssertEqual(verification.dispatchAttempt, 1)
        XCTAssertEqual(verification.terminal, .notAccepted)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 1)
    }

    func test_immediateScript_rejectsReleaseWithoutConsumingAttempt() async throws {
        let executor = try makeExecutor(runID: "wave86-immediate-release")
        let script = try HermeticFixtureReadScript(
            phase: .initial,
            gate: .immediate,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .progress,
            script: script
        )

        do {
            _ = try await executor.release(selector)
            XCTFail("Immediate work cannot accept a release permit.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(
                error,
                .releaseRequiresHeldSelector(selector.stateKey.storageIdentifier)
            )
        }
        let consumedCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(consumedCount, 0)
    }

    func test_lessonQueueRead_closedCatalogPreservesEveryRateLimitMetadataBoundary() async throws {
        let executor = try makeExecutor(runID: "wave117-lesson-queue-rate-limits")
        let cases: [(HermeticFixtureLessonQueueReadScript, Int)] = [
            (.rateLimitedPositiveOnce, 3),
            (.rateLimitedZeroOnce, 0),
            (.rateLimitedNegativeOnce, -1),
            (.rateLimitedOversizedOnce, Int.max)
        ]

        for (script, retryAfterSeconds) in cases {
            let first = try await executor.executeLessonQueueRead(script)
            let second = try await executor.executeLessonQueueRead(script)

            XCTAssertEqual(first.attempt, 1)
            XCTAssertEqual(
                first.terminal,
                .rateLimited(retryAfterSeconds: retryAfterSeconds)
            )
            XCTAssertEqual(second.attempt, 2)
            XCTAssertEqual(second.terminal, .succeeded)
        }
    }

    func test_lessonQueueRead_offlineAndServerFailuresRecoverWithoutTransport() async throws {
        let executor = try makeExecutor(runID: "wave117-lesson-queue-failures")
        let cases: [(
            HermeticFixtureLessonQueueReadScript,
            HermeticFixtureLessonQueueReadTerminal
        )] = [
            (.offlineOnce, .offline),
            (.server503Once, .serverUnavailable(statusCode: 503))
        ]

        for (script, expectedFailure) in cases {
            let failed = try await executor.executeLessonQueueRead(script)
            XCTAssertEqual(failed.terminal, expectedFailure)
            let recovered = try await executor.executeLessonQueueRead(script)
            XCTAssertEqual(recovered.terminal, .succeeded)
        }
    }

    func test_lessonQueueRead_failOnceConsumptionSurvivesReconstruction() async throws {
        let runID = "wave117-lesson-queue-durable-once"
        let first = try makeExecutor(runID: runID)
        let failed = try await first.executeLessonQueueRead(.server503Once)
        XCTAssertEqual(failed.terminal, .serverUnavailable(statusCode: 503))

        let relaunched = try makeExecutor(runID: runID)
        let recovered = try await relaunched.executeLessonQueueRead(.server503Once)
        XCTAssertEqual(recovered.attempt, 2)
        XCTAssertEqual(recovered.terminal, .succeeded)
    }

    func test_lessonQueueRead_repeatedFailureThenSuccessIsDurablePerRunAndAccount() async throws {
        let first = try makeExecutor(runID: "wave117-lesson-queue-repeat")

        let firstFailure = try await first.executeLessonQueueRead(.offlineTwice)
        XCTAssertEqual(firstFailure.terminal, .offline)
        let secondFailure = try await first.executeLessonQueueRead(.offlineTwice)
        XCTAssertEqual(secondFailure.terminal, .offline)

        let relaunched = try makeExecutor(runID: "wave117-lesson-queue-repeat")
        let recovered = try await relaunched.executeLessonQueueRead(.offlineTwice)
        XCTAssertEqual(recovered.attempt, 3)
        XCTAssertEqual(recovered.terminal, .succeeded)

        let otherAccount = try makeExecutor(
            runID: "wave117-lesson-queue-repeat",
            accountID: "new-user"
        )
        let isolated = try await otherAccount.executeLessonQueueRead(.offlineTwice)
        XCTAssertEqual(isolated.attempt, 1)
        XCTAssertEqual(isolated.terminal, .offline)
    }

    func test_lessonQueueRead_heldSuccessRequiresExplicitReleaseBeforeConsumption() async throws {
        let executor = try makeExecutor(runID: "wave117-lesson-queue-held")
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(.heldSuccess)
        let execution = Task { try await executor.executeLessonQueueRead(.heldSuccess) }

        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        let waitingCount = try await executor.waitingExecutionCount(for: selector)
        XCTAssertEqual(waitingCount, 1)
        let consumedCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(consumedCount, 0)
        let releaseResult = try await executor.release(selector)
        XCTAssertEqual(releaseResult, .resumedWaitingExecution)

        let result = try await execution.value
        XCTAssertEqual(result.attempt, 1)
        XCTAssertEqual(result.terminal, .succeeded)
    }

    func test_lessonQueueRead_heldFailuresPublishExactTerminalOnlyAfterRelease() async throws {
        let executor = try makeExecutor(runID: "wave117-lesson-queue-held-failures")
        let cases: [(
            HermeticFixtureLessonQueueReadScript,
            HermeticFixtureLessonQueueReadTerminal
        )] = [
            (.heldOfflineOnce, .offline),
            (.heldServer503Once, .serverUnavailable(statusCode: 503)),
            (.heldRateLimitedPositiveOnce, .rateLimited(retryAfterSeconds: 3)),
            (.heldRateLimitedZeroOnce, .rateLimited(retryAfterSeconds: 0)),
            (.heldRateLimitedNegativeOnce, .rateLimited(retryAfterSeconds: -1)),
            (.heldRateLimitedOversizedOnce, .rateLimited(retryAfterSeconds: Int.max))
        ]

        for (script, expectedTerminal) in cases {
            let selector = HermeticFixtureScriptSelector.lessonQueueRead(script)
            let execution = Task { try await executor.executeLessonQueueRead(script) }
            for _ in 0..<1_000 {
                if try await executor.waitingExecutionCount(for: selector) == 1 { break }
                await Task.yield()
            }

            let waitingCount = try await executor.waitingExecutionCount(for: selector)
            XCTAssertEqual(waitingCount, 1)
            let consumedCount = try await executor.consumedAttemptCount(for: selector)
            XCTAssertEqual(consumedCount, 0)
            let releaseResult = try await executor.release(selector)
            XCTAssertEqual(releaseResult, .resumedWaitingExecution)
            let result = try await execution.value
            XCTAssertEqual(result.attempt, 1)
            XCTAssertEqual(result.terminal, expectedTerminal)
        }
    }

    func test_lessonQueueRead_cancelledHeldFailureConsumesNoAttemptOrWaiter() async throws {
        let executor = try makeExecutor(runID: "wave117-lesson-queue-cancel")
        let script = HermeticFixtureLessonQueueReadScript.heldServer503Once
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(script)
        let execution = Task { try await executor.executeLessonQueueRead(script) }

        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        execution.cancel()
        do {
            _ = try await execution.value
            XCTFail("A cancelled held Lesson queue read must not continue.")
        } catch is CancellationError {
            // Expected.
        }

        let waitingCount = try await executor.waitingExecutionCount(for: selector)
        XCTAssertEqual(waitingCount, 0)
        let consumedCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(consumedCount, 0)
        let releaseResult = try await executor.release(selector)
        XCTAssertEqual(releaseResult, .armedNextExecution)
        let resumed = try await executor.executeLessonQueueRead(script)
        XCTAssertEqual(resumed.attempt, 1)
        XCTAssertEqual(resumed.terminal, .serverUnavailable(statusCode: 503))
    }

    private func makeExecutor(
        runID: String,
        accountID: String = "active"
    ) throws -> HermeticFixtureScriptExecutor {
        HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try makeCapability(runID: runID, accountID: accountID)
        )
    }

    private func makeCapability(
        runID: String,
        accountID: String = "active"
    ) throws -> HermeticFixtureScriptStorageCapability {
        let capability = try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: ["-FixtureAccount"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            boundaryIsActive: true,
            accountID: accountID
        )
        fixtureSuiteNames.append(capability.suiteName)
        return capability
    }
}
