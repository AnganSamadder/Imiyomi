import XCTest
@testable import WaniKaniCore

private actor LessonDeleteCompletionProbe {
    private(set) var isComplete = false

    func markComplete() {
        isComplete = true
    }
}

final class HermeticFixtureLessonInitialSessionScriptTests: XCTestCase {
    private var fixtureSuiteNames: [String] = []

    override func tearDown() {
        for suiteName in fixtureSuiteNames {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        fixtureSuiteNames.removeAll()
        super.tearDown()
    }

    func test_initialSaveFailsOnce_crashWindowRequiresExactPostInsertAcknowledgement()
        async throws
    {
        let capability = try makeCapability(runID: "wave89-lesson-crash-window")
        let script = HermeticFixtureLessonInitialSessionScript.initialSaveFailsOnce
        let firstExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )

        let failed = try await execute(script, on: firstExecutor, capability: capability)
        XCTAssertEqual(failed.terminal, .initialSaveFailed)
        XCTAssertFalse(failed.permitsPickerDismissal)
        XCTAssertFalse(failed.permitsInitialContentLoad)
        XCTAssertNil(failed.sessionToPersist)
        XCTAssertNil(failed.confirmedPersistedSession)

        let prepared = try await execute(script, on: firstExecutor, capability: capability)
        XCTAssertEqual(prepared.terminal, .awaitingDurableConfirmation)
        XCTAssertEqual(prepared.sessionToPersist, prepared.state.session)
        XCTAssertNil(prepared.confirmedPersistedSession)
        XCTAssertFalse(prepared.permitsPickerDismissal)
        XCTAssertFalse(prepared.permitsInitialContentLoad)
        XCTAssertEqual(
            prepared.consumption,
            .init(
                attemptCount: 2,
                failureConsumed: true,
                confirmationPending: true,
                sessionPersisted: false,
                logicalPersistenceCount: 0
            )
        )

        let relaunched = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let recoveredPending = try await execute(
            script,
            on: relaunched,
            capability: capability
        )
        XCTAssertEqual(recoveredPending.terminal, .awaitingDurableConfirmation)
        XCTAssertEqual(recoveredPending.state, prepared.state)
        XCTAssertEqual(recoveredPending.consumption, prepared.consumption)
        XCTAssertFalse(recoveredPending.permitsPickerDismissal)

        let missingBeforeInsert = try await store.reload(
            contentVersion: recoveredPending.contentVersion
        )
        XCTAssertNil(missingBeforeInsert)
        let reloaded = try await store.insertAndReload(
            XCTUnwrap(recoveredPending.sessionToPersist),
            contentVersion: recoveredPending.contentVersion
        )
        let confirmed = try await relaunched.acknowledgeLessonInitialSessionPersistence(
            script,
            expectedScope: capability.scope,
            capability: .createInitialSession,
            proof: reloaded.proof
        )
        XCTAssertEqual(confirmed.terminal, .persisted)
        XCTAssertTrue(confirmed.permitsPickerDismissal)
        XCTAssertTrue(confirmed.permitsInitialContentLoad)
        XCTAssertEqual(confirmed.confirmedPersistedSession, reloaded.session)
        XCTAssertNil(confirmed.sessionToPersist)
        XCTAssertEqual(
            confirmed.consumption,
            .init(
                attemptCount: 3,
                failureConsumed: true,
                confirmationPending: false,
                sessionPersisted: true,
                logicalPersistenceCount: 1
            )
        )
    }

    func test_initialSaveFailsOnce_afterConfirmation_relaunchRejectsMissingAndMismatchedBytes()
        async throws
    {
        let capability = try makeCapability(runID: "wave89-lesson-confirmed-relaunch")
        let script = HermeticFixtureLessonInitialSessionScript.initialSaveFailsOnce
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        _ = try await execute(script, on: executor, capability: capability)
        let prepared = try await execute(script, on: executor, capability: capability)
        let exactSession = try XCTUnwrap(prepared.sessionToPersist)
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let stored = try await store.insertAndReload(
            exactSession,
            contentVersion: prepared.contentVersion
        )
        _ = try await executor.acknowledgeLessonInitialSessionPersistence(
            script,
            expectedScope: capability.scope,
            capability: .createInitialSession,
            proof: stored.proof
        )

        let relaunched = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let needsProof = try await execute(script, on: relaunched, capability: capability)
        XCTAssertEqual(needsProof.terminal, .durableConfirmationRequired)
        XCTAssertFalse(needsProof.permitsPickerDismissal)
        XCTAssertFalse(needsProof.permitsInitialContentLoad)

        do {
            _ = try await relaunched.acknowledgeLessonInitialSessionPersistence(
                script,
                expectedScope: capability.scope,
                capability: .createInitialSession,
                proof: nil
            )
            XCTFail("Missing fixture-store bytes must not produce alreadyPersisted.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .lessonInitialSessionDurableConfirmationMissing
            )
        }

        let replayed = try await relaunched.acknowledgeLessonInitialSessionPersistence(
            script,
            expectedScope: capability.scope,
            capability: .createInitialSession,
            proof: stored.proof
        )
        XCTAssertEqual(replayed.terminal, .alreadyPersisted)
        XCTAssertTrue(replayed.permitsPickerDismissal)
        XCTAssertEqual(replayed.consumption.logicalPersistenceCount, 1)

        await store.deleteSession()
        let missingWrongVersionAfterDelete = try await store.reload(
            contentVersion: prepared.contentVersion + 1
        )
        XCTAssertNil(missingWrongVersionAfterDelete)
        let missingAfterDelete = try await store.reload(
            contentVersion: prepared.contentVersion
        )
        XCTAssertNil(missingAfterDelete)
        do {
            _ = try await relaunched.acknowledgeLessonInitialSessionPersistence(
                script,
                expectedScope: capability.scope,
                capability: .createInitialSession,
                proof: stored.proof
            )
            XCTFail("A deleted session must invalidate its previously issued proof.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .lessonFixtureSessionStoreMissing
            )
        }
    }

    func test_successfulControl_preparesThenConfirmsExactRealLessonSnapshot() async throws {
        let capability = try makeCapability(runID: "wave89-lesson-success")
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)

        let prepared = try await execute(
            .successfulControl,
            on: executor,
            capability: capability
        )
        XCTAssertEqual(prepared.terminal, .awaitingDurableConfirmation)
        XCTAssertTrue(HermeticFixtureLessonInitialSessionValidator.isCoherent(prepared.state))
        XCTAssertEqual(prepared.state.queue.map(\.assignmentID), [71_101, 71_102, 71_103])
        XCTAssertFalse(prepared.permitsPickerDismissal)
        let reloadedSession = try XCTUnwrap(prepared.sessionToPersist)
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let stored = try await store.insertAndReload(
            reloadedSession,
            contentVersion: prepared.contentVersion
        )

        let confirmed = try await executor.acknowledgeLessonInitialSessionPersistence(
            .successfulControl,
            expectedScope: capability.scope,
            capability: .createInitialSession,
            proof: stored.proof
        )
        XCTAssertEqual(confirmed.terminal, .persisted)
        XCTAssertEqual(confirmed.confirmedPersistedSession, reloadedSession)
        XCTAssertEqual(
            confirmed.consumption,
            .init(
                attemptCount: 2,
                failureConsumed: false,
                confirmationPending: false,
                sessionPersisted: true,
                logicalPersistenceCount: 1
            )
        )
        XCTAssertTrue(prepared.state.queue.allSatisfy { item in
            item.subject.documentURL == nil && item.subject.pronunciationAudios.isEmpty
        })
    }

    func test_initialSaveFailsOnce_concurrentExecutorsAtomicallyFailThenPrepare() async throws {
        let capability = try makeCapability(runID: "wave89-lesson-concurrent")
        let firstExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let secondExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )

        async let first = execute(
            .initialSaveFailsOnce,
            on: firstExecutor,
            capability: capability
        )
        async let second = execute(
            .initialSaveFailsOnce,
            on: secondExecutor,
            capability: capability
        )
        let (firstResult, secondResult) = try await (first, second)
        let results = [firstResult, secondResult]

        XCTAssertEqual(results.filter { $0.terminal == .initialSaveFailed }.count, 1)
        XCTAssertEqual(
            results.filter { $0.terminal == .awaitingDurableConfirmation }.count,
            1
        )
        XCTAssertTrue(results.allSatisfy { !$0.permitsPickerDismissal })
        let status = try await firstExecutor.lessonInitialSessionConsumptionState(
            for: .initialSaveFailsOnce,
            expectedScope: capability.scope
        )
        XCTAssertEqual(status.attemptCount, 2)
        XCTAssertTrue(status.confirmationPending)
        XCTAssertEqual(status.logicalPersistenceCount, 0)
    }

    func test_initialSave_cancelledBeforeStateTransition_consumesNothing() async throws {
        let capability = try makeCapability(runID: "wave89-lesson-cancel")
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)

        let canceled = Task {
            withUnsafeCurrentTask { task in task?.cancel() }
            return try await executor.executeLessonInitialSessionPersistence(
                .initialSaveFailsOnce,
                expectedScope: capability.scope,
                capability: .createInitialSession
            )
        }
        do {
            _ = try await canceled.value
            XCTFail("A canceled persistence preparation must not consume state.")
        } catch is CancellationError {
            // Expected.
        }

        let status = try await executor.lessonInitialSessionConsumptionState(
            for: .initialSaveFailsOnce,
            expectedScope: capability.scope
        )
        XCTAssertEqual(status.attemptCount, 0)
        XCTAssertFalse(status.failureConsumed)
        XCTAssertFalse(status.confirmationPending)
        XCTAssertFalse(status.sessionPersisted)
    }

    func test_initialSave_acknowledgementCancellation_keepsPreparedSnapshotUnconfirmed()
        async throws
    {
        let capability = try makeCapability(runID: "wave89-lesson-ack-cancel")
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        _ = try await execute(
            .initialSaveFailsOnce,
            on: executor,
            capability: capability
        )
        let prepared = try await execute(
            .initialSaveFailsOnce,
            on: executor,
            capability: capability
        )
        let reloadedSession = try XCTUnwrap(prepared.sessionToPersist)
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let proof = try await store.insertAndReload(
            reloadedSession,
            contentVersion: prepared.contentVersion
        ).proof

        let canceled = Task {
            withUnsafeCurrentTask { task in task?.cancel() }
            return try await executor.acknowledgeLessonInitialSessionPersistence(
                .initialSaveFailsOnce,
                expectedScope: capability.scope,
                capability: .createInitialSession,
                proof: proof
            )
        }
        do {
            _ = try await canceled.value
            XCTFail("Canceled acknowledgement must not claim session durability.")
        } catch is CancellationError {
            // Expected.
        }

        let status = try await executor.lessonInitialSessionConsumptionState(
            for: .initialSaveFailsOnce,
            expectedScope: capability.scope
        )
        XCTAssertTrue(status.confirmationPending)
        XCTAssertFalse(status.sessionPersisted)
        XCTAssertEqual(status.logicalPersistenceCount, 0)

        let relaunched = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let confirmed = try await relaunched.acknowledgeLessonInitialSessionPersistence(
            .initialSaveFailsOnce,
            expectedScope: capability.scope,
            capability: .createInitialSession,
            proof: proof
        )
        XCTAssertEqual(confirmed.terminal, .persisted)
        XCTAssertTrue(confirmed.permitsPickerDismissal)
    }

    func test_initialSave_wrongRunAccountOrCapabilityFailsBeforeConsumption() async throws {
        let capability = try makeCapability(
            runID: "wave89-lesson-boundary",
            accountID: "account-a"
        )
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        let wrongScopes = [
            try FixtureAccountScope(
                runID: "wave89-lesson-other-run",
                accountID: "account-a"
            ),
            try FixtureAccountScope(
                runID: "wave89-lesson-boundary",
                accountID: "account-b"
            )
        ]

        for scope in wrongScopes {
            do {
                _ = try await executor.executeLessonInitialSessionPersistence(
                    .initialSaveFailsOnce,
                    expectedScope: scope,
                    capability: .createInitialSession
                )
                XCTFail("A mismatched run/account scope must fail closed.")
            } catch {
                XCTAssertEqual(
                    error as? HermeticFixtureScriptContractError,
                    .fixtureScopeMismatch
                )
            }
        }
        do {
            _ = try await executor.executeLessonInitialSessionPersistence(
                .initialSaveFailsOnce,
                expectedScope: capability.scope,
                capability: .replaceRestoredSession
            )
            XCTFail("A restoration capability must not create an initial session.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .unsupportedLessonInitialSessionCapability("replaceRestoredSession")
            )
        }

        let status = try await executor.lessonInitialSessionConsumptionState(
            for: .initialSaveFailsOnce,
            expectedScope: capability.scope
        )
        XCTAssertEqual(status.attemptCount, 0)
    }

    func test_initialSaveFailsOnce_differentRunsAndAccountsRemainIndependent() async throws {
        let capabilities = [
            try makeCapability(runID: "lesson-run-a", accountID: "account-a"),
            try makeCapability(runID: "lesson-run-b", accountID: "account-a"),
            try makeCapability(runID: "lesson-run-a", accountID: "account-b")
        ]

        for capability in capabilities {
            let executor = HermeticFixtureScriptExecutor.wave85Foundation(
                capability: capability
            )
            let result = try await execute(
                .initialSaveFailsOnce,
                on: executor,
                capability: capability
            )
            XCTAssertEqual(result.terminal, .initialSaveFailed)
            XCTAssertFalse(result.permitsPickerDismissal)
        }
        XCTAssertEqual(Set(fixtureSuiteNames).count, 3)
    }

    func test_lessonSessionStore_insertReloadReconstructionAndDeletion() async throws {
        let capability = try makeCapability(runID: "lesson-store-lifecycle")
        let session = HermeticFixtureLessonInitialSessionScript.successfulControl
            .makeDeterministicState().session
        let firstStore = HermeticFixtureLessonSessionStore(capability: capability)

        let inserted = try await firstStore.insertAndReload(session, contentVersion: 1)
        XCTAssertEqual(inserted.session, session)

        let reconstructedStore = HermeticFixtureLessonSessionStore(capability: capability)
        let reconstructedReload = try await reconstructedStore.reload(contentVersion: 1)
        let reloaded = try XCTUnwrap(reconstructedReload)
        XCTAssertEqual(reloaded.session, session)
        XCTAssertEqual(reloaded.proof, inserted.proof)

        await reconstructedStore.deleteSession()
        let missingAfterDelete = try await firstStore.reload(contentVersion: 1)
        XCTAssertNil(missingAfterDelete)
    }

    func test_lessonSessionStore_rejectsSnapshotAndContentVersionMismatchWithoutOverwrite()
        async throws
    {
        let capability = try makeCapability(runID: "lesson-store-mismatch")
        let state = HermeticFixtureLessonInitialSessionScript.successfulControl
            .makeDeterministicState()
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let original = try await store.insertAndReload(state.session, contentVersion: 1)
        let mismatch = LessonSessionSnapshot(
            remainingAssignmentIDs: Array(state.session.remainingAssignmentIDs.reversed()),
            totalAssignmentCount: state.session.totalAssignmentCount,
            phase: state.session.phase,
            questionType: state.session.questionType,
            currentStudyAssignmentID: state.session.currentStudyAssignmentID
        )

        do {
            _ = try await store.insertAndReload(mismatch, contentVersion: 1)
            XCTFail("An existing fixture session must never be overwritten by other bytes.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .lessonFixtureSessionStoreSnapshotMismatch
            )
        }
        do {
            _ = try await store.reload(contentVersion: 2)
            XCTFail("A different content version must not receive a proof.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .lessonFixtureSessionStoreContentVersionMismatch
            )
        }
        let exactReload = try await store.reload(contentVersion: 1)
        XCTAssertEqual(exactReload?.proof, original.proof)
    }

    func test_lessonSessionProof_wrongAccountCannotAcknowledgePreparedState() async throws {
        let source = try makeCapability(runID: "lesson-proof-scope", accountID: "a")
        let target = try makeCapability(runID: "lesson-proof-scope", accountID: "b")
        let targetExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: target
        )
        let prepared = try await execute(
            .successfulControl,
            on: targetExecutor,
            capability: target
        )
        let sourceStore = HermeticFixtureLessonSessionStore(capability: source)
        let foreign = try await sourceStore.insertAndReload(
            XCTUnwrap(prepared.sessionToPersist),
            contentVersion: prepared.contentVersion
        )

        do {
            _ = try await targetExecutor.acknowledgeLessonInitialSessionPersistence(
                .successfulControl,
                expectedScope: target.scope,
                capability: .createInitialSession,
                proof: foreign.proof
            )
            XCTFail("A proof from another account must fail closed.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .fixtureScopeMismatch
            )
        }
        let targetConsumption = try await targetExecutor
            .lessonInitialSessionConsumptionState(
                for: .successfulControl,
                expectedScope: target.scope
            )
        XCTAssertFalse(
            targetConsumption.sessionPersisted
        )
    }

    func test_lessonSessionStore_cancelledInsertLeavesNoReloadableProof() async throws {
        let capability = try makeCapability(runID: "lesson-store-cancel")
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let session = HermeticFixtureLessonInitialSessionScript.successfulControl
            .makeDeterministicState().session
        let canceled = Task {
            withUnsafeCurrentTask { task in task?.cancel() }
            return try await store.insertAndReload(session, contentVersion: 1)
        }

        do {
            _ = try await canceled.value
            XCTFail("A canceled insert must not issue a proof.")
        } catch is CancellationError {
            // Expected.
        }
        let missingAfterCancellation = try await store.reload(contentVersion: 1)
        XCTAssertNil(missingAfterCancellation)
    }

    func test_acknowledgementTransaction_deleteWaitsUntilPreparedStatePromotion()
        async throws
    {
        let capability = try makeCapability(runID: "lesson-linearizable-delete")
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        let prepared = try await execute(.successfulControl, on: executor, capability: capability)
        let sessionStore = HermeticFixtureLessonSessionStore(capability: capability)
        let stored = try await sessionStore.insertAndReload(
            XCTUnwrap(prepared.sessionToPersist),
            contentVersion: prepared.contentVersion
        )
        let stateStore = UserDefaultsHermeticFixtureScriptStateStore(capability: capability)
        let validationPaused = expectation(description: "proof validated inside transaction")
        let releasePromotion = DispatchSemaphore(value: 0)
        let deletionContended = expectation(
            description: "delete reached the acknowledgement-held fixture lock"
        )
        let deletionCompletion = LessonDeleteCompletionProbe()

        let acknowledgement = Task {
            try await stateStore.acknowledgePreparedPersistence(
                for: .lessonInitialSession(.successfulControl),
                proof: stored.proof,
                lessonSessionStorageKey: sessionStore.storageKey,
                pendingAttemptCount: 1,
                confirmedAttemptCount: 2,
                afterLiveValidation: {
                    validationPaused.fulfill()
                    releasePromotion.wait()
                }
            )
        }
        await fulfillment(of: [validationPaused], timeout: 1)
        let deletion = Task {
            await sessionStore.deleteSession {
                deletionContended.fulfill()
            }
            await deletionCompletion.markComplete()
        }
        await fulfillment(of: [deletionContended], timeout: 1)
        let completedWhilePromotionPaused = await deletionCompletion.isComplete
        XCTAssertFalse(completedWhilePromotionPaused)
        releasePromotion.signal()
        let acknowledgementSucceeded = try await acknowledgement.value
        XCTAssertTrue(acknowledgementSucceeded)
        await deletion.value
        let completedAfterPromotion = await deletionCompletion.isComplete
        XCTAssertTrue(completedAfterPromotion)
        let attemptCount = try await stateStore.attemptCount(
            for: .lessonInitialSession(.successfulControl)
        )
        XCTAssertEqual(attemptCount, 2)
        let missingAfterOrderedDelete = try await sessionStore.reload(
            contentVersion: prepared.contentVersion
        )
        XCTAssertNil(missingAfterOrderedDelete)
    }

    func test_staleProof_afterDeleteAndDifferentVersionReplacement_cannotAdvance()
        async throws
    {
        let capability = try makeCapability(runID: "lesson-stale-proof-replacement")
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        let prepared = try await execute(.successfulControl, on: executor, capability: capability)
        let store = HermeticFixtureLessonSessionStore(capability: capability)
        let old = try await store.insertAndReload(
            XCTUnwrap(prepared.sessionToPersist),
            contentVersion: prepared.contentVersion
        )
        await store.deleteSession()
        let replacement = LessonSessionSnapshot(
            remainingAssignmentIDs: Array(prepared.state.session.remainingAssignmentIDs.reversed()),
            totalAssignmentCount: prepared.state.session.totalAssignmentCount,
            phase: prepared.state.session.phase,
            questionType: prepared.state.session.questionType,
            currentStudyAssignmentID: prepared.state.session.currentStudyAssignmentID
        )
        _ = try await store.insertAndReload(
            replacement,
            contentVersion: prepared.contentVersion + 1
        )

        do {
            _ = try await executor.acknowledgeLessonInitialSessionPersistence(
                .successfulControl,
                expectedScope: capability.scope,
                capability: .createInitialSession,
                proof: old.proof
            )
            XCTFail("A stale proof must not advance after replacement bytes are inserted.")
        } catch {
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .lessonFixtureSessionStoreSnapshotMismatch
            )
        }
        let status = try await executor.lessonInitialSessionConsumptionState(
            for: .successfulControl,
            expectedScope: capability.scope
        )
        XCTAssertTrue(status.confirmationPending)
        XCTAssertFalse(status.sessionPersisted)
    }

    private func execute(
        _ script: HermeticFixtureLessonInitialSessionScript,
        on executor: HermeticFixtureScriptExecutor,
        capability: HermeticFixtureScriptStorageCapability
    ) async throws -> HermeticFixtureLessonInitialSessionExecutionResult {
        try await executor.executeLessonInitialSessionPersistence(
            script,
            expectedScope: capability.scope,
            capability: .createInitialSession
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
