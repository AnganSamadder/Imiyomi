import XCTest
@testable import WaniKaniCore

final class HermeticFixtureReviewRecoveryScriptTests: XCTestCase {
    private var fixtureSuiteNames: [String] = []

    override func tearDown() {
        for suiteName in fixtureSuiteNames {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        fixtureSuiteNames.removeAll()
        super.tearDown()
    }

    func test_validAcceptedCooldownPairWithOrphan_failsClosedBeforeEveryAction() throws {
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let state = script.makeDeterministicState()
        let acceptedAssignmentID = try XCTUnwrap(state.session.pendingCommitAssignmentID)
        let acceptedPending = try XCTUnwrap(state.pendingReviews[acceptedAssignmentID])
        let acceptedMutation = try XCTUnwrap(state.mutations[acceptedAssignmentID])
        let orphanAssignmentID = try XCTUnwrap(
            state.mutations.keys.first(where: { state.pendingReviews[$0] == nil })
        )

        XCTAssertTrue(acceptedPending.isComplete)
        XCTAssertEqual(acceptedMutation.phase, .accepted)
        XCTAssertTrue(
            try XCTUnwrap(acceptedMutation.acceptedResult)
                .isCoherent(with: acceptedMutation.payload)
        )
        XCTAssertGreaterThan(
            try XCTUnwrap(state.session.retryAvailableAt),
            state.referenceDate
        )
        XCTAssertEqual(
            HermeticFixtureReviewRecoveryValidator.actionGate(for: state),
            .failClosed(.invalidJournal(assignmentID: orphanAssignmentID))
        )

        let positiveControl = HermeticFixtureReviewRecoveryState(
            referenceDate: state.referenceDate,
            pendingReviews: state.pendingReviews,
            mutations: [acceptedAssignmentID: acceptedMutation],
            session: state.session
        )
        XCTAssertEqual(
            HermeticFixtureReviewRecoveryValidator.actionGate(for: positiveControl),
            .permitted([.finishOnDevice]),
            "A cooldown cannot block accepted local finalization when the journal is complete."
        )
    }

    func test_validAcceptedCooldownPairWithPendingOnlyOrphan_failsClosed() throws {
        let state = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
            .makeDeterministicState()
        let acceptedAssignmentID = try XCTUnwrap(state.session.pendingCommitAssignmentID)
        let acceptedPending = try XCTUnwrap(state.pendingReviews[acceptedAssignmentID])
        let acceptedMutation = try XCTUnwrap(state.mutations[acceptedAssignmentID])
        let pendingOnlyAssignmentID = 41_216
        let pendingOnly = PendingReviewSnapshot(
            assignmentID: pendingOnlyAssignmentID,
            subjectID: acceptedPending.subjectID,
            subjectType: acceptedPending.subjectType,
            hasReadings: acceptedPending.hasReadings,
            meaningCompleted: true,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: acceptedPending.updatedAt.addingTimeInterval(2)
        )

        let pendingOnlyOrphanState = HermeticFixtureReviewRecoveryState(
            referenceDate: state.referenceDate,
            pendingReviews: [
                acceptedAssignmentID: acceptedPending,
                pendingOnlyAssignmentID: pendingOnly
            ],
            mutations: [acceptedAssignmentID: acceptedMutation],
            session: state.session
        )

        XCTAssertEqual(
            HermeticFixtureReviewRecoveryValidator.actionGate(
                for: pendingOnlyOrphanState
            ),
            .failClosed(.invalidJournal(assignmentID: pendingOnlyAssignmentID))
        )
    }

    func test_executeReviewRecovery_consumesOnceAndSurvivesExecutorReconstruction() async throws {
        let capability = try makeCapability(runID: "wave89-review-relaunch")
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)

        let initial = try await executor.reviewRecoveryConsumptionState(for: script)
        let first = try await executor.executeReviewRecovery(script)
        let afterFirst = try await executor.reviewRecoveryConsumptionState(for: script)
        let relaunched = HermeticFixtureScriptExecutor.wave85Foundation(capability: capability)
        let second = try await relaunched.executeReviewRecovery(script)

        XCTAssertEqual(initial, .init(consumed: 0, remaining: 1))
        XCTAssertTrue(first.newlyConsumed)
        XCTAssertEqual(
            first.actionGate,
            .failClosed(.invalidJournal(assignmentID: 41_215))
        )
        XCTAssertEqual(first.consumption, .init(consumed: 1, remaining: 0))
        XCTAssertEqual(afterFirst, .init(consumed: 1, remaining: 0))
        XCTAssertFalse(second.newlyConsumed)
        XCTAssertEqual(second.state, first.state)
        XCTAssertEqual(second.actionGate, first.actionGate)
        XCTAssertEqual(second.consumption, .init(consumed: 1, remaining: 0))
    }

    func test_executeReviewRecovery_concurrentExecutorsIssueExactlyOneSeed() async throws {
        let capability = try makeCapability(runID: "wave89-review-concurrent")
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let firstExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )
        let secondExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability
        )

        async let first = firstExecutor.executeReviewRecovery(script)
        async let second = secondExecutor.executeReviewRecovery(script)
        let (firstResult, secondResult) = try await (first, second)
        let results = [firstResult, secondResult]

        XCTAssertEqual(results.filter(\.newlyConsumed).count, 1)
        XCTAssertEqual(results.filter { !$0.newlyConsumed }.count, 1)
        XCTAssertEqual(firstResult.state, secondResult.state)
        let status = try await firstExecutor.reviewRecoveryConsumptionState(for: script)
        XCTAssertEqual(status, .init(consumed: 1, remaining: 0))
    }

    func test_executeReviewRecovery_isolatesDifferentRunsAndAccounts() async throws {
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let runAAccountA = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try makeCapability(runID: "wave89-run-a", accountID: "account-a")
        )
        let runBAccountA = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try makeCapability(runID: "wave89-run-b", accountID: "account-a")
        )
        let runAAccountB = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try makeCapability(runID: "wave89-run-a", accountID: "account-b")
        )

        let firstRunAAccountA = try await runAAccountA.executeReviewRecovery(script)
        let firstRunBAccountA = try await runBAccountA.executeReviewRecovery(script)
        let firstRunAAccountB = try await runAAccountB.executeReviewRecovery(script)
        let secondRunAAccountA = try await runAAccountA.executeReviewRecovery(script)

        XCTAssertTrue(firstRunAAccountA.newlyConsumed)
        XCTAssertTrue(firstRunBAccountA.newlyConsumed)
        XCTAssertTrue(firstRunAAccountB.newlyConsumed)
        XCTAssertFalse(secondRunAAccountA.newlyConsumed)
        XCTAssertEqual(firstRunAAccountA.state, secondRunAAccountA.state)
        XCTAssertEqual(
            Set(fixtureSuiteNames).count,
            3,
            "Each run-and-account pair must use a distinct fixture namespace."
        )
    }

    func test_acceptedFinalizationWriteFailure_failsOnceThenPersistsIdempotentlyAcrossRelaunch()
        async throws
    {
        let capability = try makeCapability(runID: "wave128-finalization-relaunch")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let script = HermeticFixtureReviewLifecycleScript
            .acceptedFinalizationWriteFailsOnce
        let request = try makeAcceptedFinalizationRequest()
        let assignmentID = try XCTUnwrap(request.journal.session.pendingCommitAssignmentID)
        let mutation = try XCTUnwrap(request.journal.mutations[assignmentID])
        let firstExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )

        let first = try await firstExecutor.executeReviewAcceptedFinalization(
            script,
            request: request
        )
        let reboundRequest = try shiftingCompletionTime(request, by: 1)
        do {
            _ = try await firstExecutor.executeReviewAcceptedFinalization(
                script,
                request: reboundRequest
            )
            XCTFail("The fail-once state must stay bound to its frozen Review payload.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .durableBindingMismatch)
        }
        let recordsAfterRejectedRebinding = await recorder.records()
        XCTAssertEqual(recordsAfterRejectedRebinding.count, 1)
        let relaunchedExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let advancedClockRequest = advancingFinalSessionSavedAt(
            evolvingFailedLocalWrite(
                in: advancingReferenceDate(request, by: 60)
            ),
            by: 30
        )
        XCTAssertNotEqual(
            advancedClockRequest.journal.referenceDate,
            request.journal.referenceDate
        )
        XCTAssertNotEqual(
            advancedClockRequest.finalSession.savedAt,
            request.finalSession.savedAt
        )
        let second = try await relaunchedExecutor.executeReviewAcceptedFinalization(
            script,
            request: advancedClockRequest
        )
        let third = try await relaunchedExecutor.executeReviewAcceptedFinalization(
            script,
            request: advancedClockRequest
        )

        XCTAssertEqual(first.terminal, .writeFailedLocally)
        XCTAssertEqual(first.attemptCount, 1)
        XCTAssertEqual(first.recoveryAction, .finishOnDevice)
        XCTAssertEqual(second.terminal, .persisted)
        XCTAssertEqual(second.attemptCount, 2)
        XCTAssertNil(second.recoveryAction)
        XCTAssertEqual(third.terminal, .alreadyPersisted)
        XCTAssertEqual(third.attemptCount, 2)
        XCTAssertNil(third.recoveryAction)
        let records = await recorder.records()
        XCTAssertEqual(
            records.map(\.operation),
            [
                .acceptedFinalizationPersistence,
                .acceptedFinalizationPersistence,
                .acceptedFinalizationPersistence
            ]
        )
        XCTAssertEqual(
            records.compactMap(\.assignmentID),
            Array(repeating: assignmentID, count: 3)
        )
        XCTAssertEqual(
            records.compactMap(\.createdAt),
            Array(repeating: mutation.payload.createdAt, count: 3),
            "Every retry must preserve REVIEW-041's frozen completion time."
        )

        let otherAccountCapability = try makeCapability(
            runID: "wave128-finalization-relaunch",
            accountID: "other-account"
        )
        let otherAccountExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: otherAccountCapability
        )
        let otherAccountFirst = try await otherAccountExecutor
            .executeReviewAcceptedFinalization(script, request: request)
        XCTAssertEqual(otherAccountFirst.terminal, .writeFailedLocally)
        XCTAssertEqual(otherAccountFirst.attemptCount, 1)
        let otherRunCapability = try makeCapability(
            runID: "wave128-finalization-other-run"
        )
        let otherRunExecutor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: otherRunCapability
        )
        let otherRunFirst = try await otherRunExecutor
            .executeReviewAcceptedFinalization(script, request: request)
        XCTAssertEqual(otherRunFirst.terminal, .writeFailedLocally)
        XCTAssertEqual(otherRunFirst.attemptCount, 1)

        let forbidden = URLRequest(url: try XCTUnwrap(
            URL(string: "https://api.wanikani.com/v2/reviews")
        ))
        XCTAssertThrowsError(
            try HermeticFixtureReviewLifecycleIsolation.networkRequestPolicy.validate(
                forbidden,
                arguments: ["-FixtureAccount"],
                environment: [:]
            )
        ) { error in
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }
    }

    func test_acceptedFinalizationRequest_whenAnyJournalRowIsInvalid_failsBeforeConsumptionOrRecord()
        async throws
    {
        let validRequest = try makeAcceptedFinalizationRequest()
        let assignmentID = try XCTUnwrap(
            validRequest.journal.session.pendingCommitAssignmentID
        )
        let pending = try XCTUnwrap(validRequest.journal.pendingReviews[assignmentID])
        let mismatchedPending = PendingReviewSnapshot(
            assignmentID: pending.assignmentID + 1,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType,
            hasReadings: pending.hasReadings,
            meaningCompleted: pending.meaningCompleted,
            readingCompleted: pending.readingCompleted,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            updatedAt: pending.updatedAt
        )
        var mismatchedPendingRows = validRequest.journal.pendingReviews
        mismatchedPendingRows[assignmentID] = mismatchedPending
        let mismatchedPair = HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: validRequest.journal.referenceDate,
                pendingReviews: mismatchedPendingRows,
                mutations: validRequest.journal.mutations,
                session: validRequest.journal.session
            ),
            finalSession: validRequest.finalSession
        )
        var pendingOnlyRows = validRequest.journal.pendingReviews
        pendingOnlyRows[pending.assignmentID + 1] = mismatchedPending
        let pendingOnlyOrphan = HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: validRequest.journal.referenceDate,
                pendingReviews: pendingOnlyRows,
                mutations: validRequest.journal.mutations,
                session: validRequest.journal.session
            ),
            finalSession: validRequest.finalSession
        )
        let mutationOrphan = HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryScript
                .acceptedCooldownPairWithOrphanJournal
                .makeDeterministicState(),
            finalSession: validRequest.finalSession
        )
        let crossWiredV2Session = try crossWiringFinalSessionBundle(in: validRequest)

        for (index, invalidRequest) in [
            mismatchedPair,
            pendingOnlyOrphan,
            mutationOrphan,
            crossWiredV2Session
        ].enumerated() {
            let capability = try makeCapability(
                runID: "wave128-finalization-invalid-\(index)"
            )
            let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
            let executor = HermeticFixtureScriptExecutor.wave85Foundation(
                capability: capability,
                reviewLifecycleMutationRecorder: recorder
            )
            do {
                _ = try await executor.executeReviewAcceptedFinalization(
                    .acceptedFinalizationWriteFailsOnce,
                    request: invalidRequest
                )
                XCTFail("Every orphan or mismatch in the complete journal must fail closed.")
            } catch let error as HermeticFixtureReviewLifecycleContractError {
                XCTAssertEqual(error, .acceptedFinalizationJournalMismatch)
            }
            let records = await recorder.records()
            let consumption = try await executor.reviewLifecycleConsumptionState(
                for: .acceptedFinalizationWriteFailsOnce
            )
            XCTAssertEqual(records, [])
            XCTAssertEqual(consumption.attemptCount, 0)
        }
    }

    func test_reviewLifecycleDurableDecode_whenV2SessionBundleIsCrossWired_quarantinesState()
        async throws
    {
        let capability = try makeCapability(runID: "wave128-finalization-durable-crosswire")
        let invalidRequest = try crossWiringFinalSessionBundle(
            in: makeAcceptedFinalizationRequest()
        )
        let encoded = try JSONEncoder().encode(
            HermeticFixtureReviewAcceptedFinalizationBinding(
                request: invalidRequest
            )
        )
        XCTAssertNoThrow(
            try JSONDecoder().decode(
                HermeticFixtureReviewAcceptedFinalizationBinding.self,
                from: encoded
            ),
            "The fixture must be syntactically decodable before semantic validation rejects it."
        )
        let stateStore = HermeticFixtureReviewLifecycleStateStore(capability: capability)
        try await stateStore.persistUnvalidatedAcceptedFinalizationForTesting(
            invalidRequest
        )
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )

        do {
            _ = try await executor.reviewLifecycleConsumptionState(
                for: .acceptedFinalizationWriteFailsOnce
            )
            XCTFail("A cross-wired durable v2 session must be quarantined on decode.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
        let records = await recorder.records()
        XCTAssertEqual(records, [])
    }

    func test_reviewLifecycleDurableDecode_whenRetiredV2StateExists_quarantinesWithoutConsumption()
        async throws
    {
        let capability = try makeCapability(runID: "wave130-finalization-retired-v2")
        let stateStore = HermeticFixtureReviewLifecycleStateStore(capability: capability)
        await stateStore.persistLegacyV2StateForTesting(Data("retired-v2".utf8))
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )

        do {
            _ = try await executor.reviewLifecycleConsumptionState(
                for: .acceptedFinalizationWriteFailsOnce
            )
            XCTFail("Retired v2 fixture state must never be read as a v3 transaction.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
        let records = await recorder.records()
        XCTAssertEqual(records, [])
    }

    func test_acceptedFinalizationBinding_whenAcceptedResultIsSwapped_rejectsWithoutAdvancing()
        async throws
    {
        let capability = try makeCapability(runID: "wave128-finalization-result-swap")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let request = try makeAcceptedFinalizationRequest()
        _ = try await executor.executeReviewAcceptedFinalization(
            .acceptedFinalizationWriteFailsOnce,
            request: request
        )

        do {
            _ = try await executor.executeReviewAcceptedFinalization(
                .acceptedFinalizationWriteFailsOnce,
                request: try swappingAcceptedResult(in: request)
            )
            XCTFail("A different coherent accepted result must not inherit consumed state.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .durableBindingMismatch)
        }
        let records = await recorder.records()
        let consumption = try await executor.reviewLifecycleConsumptionState(
            for: .acceptedFinalizationWriteFailsOnce
        )
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(consumption.attemptCount, 1)
    }

    func test_acceptedFinalizationRequest_whenPostFinalSessionIsCrossWired_rejectsBeforeAdvancing()
        async throws
    {
        let capability = try makeCapability(runID: "wave130-finalization-post-crosswire")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let request = try makeAcceptedFinalizationRequest()
        let invalid = HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: request.journal,
            finalSession: try crossWiringBundle(in: request.finalSession)
        )

        do {
            _ = try await executor.executeReviewAcceptedFinalization(
                .acceptedFinalizationWriteFailsOnce,
                request: invalid
            )
            XCTFail("A cross-wired post-finalization session must fail before consumption.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .acceptedFinalizationSessionMismatch)
        }
        let records = await recorder.records()
        XCTAssertEqual(records, [])
        let consumption = try await executor.reviewLifecycleConsumptionState(
            for: .acceptedFinalizationWriteFailsOnce
        )
        XCTAssertEqual(consumption.attemptCount, 0)
    }

    func test_acceptedFinalizationRequest_whenCompletePostStateIsCrossWired_rejectsBeforeFirstAttempt()
        async throws
    {
        let capability = try makeCapability(runID: "wave130-finalization-first-crosswire")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let request = try makeAcceptedFinalizationRequest()

        do {
            _ = try await executor.executeReviewAcceptedFinalization(
                .acceptedFinalizationWriteFailsOnce,
                request: swappingFinalSession(in: request)
            )
            XCTFail("A valid but cross-wired post-state must fail before attempt one.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .acceptedFinalizationSessionMismatch)
        }
        let records = await recorder.records()
        XCTAssertEqual(records, [])
        let consumption = try await executor.reviewLifecycleConsumptionState(
            for: .acceptedFinalizationWriteFailsOnce
        )
        XCTAssertEqual(consumption.attemptCount, 0)
    }

    func test_acceptedFinalizationCompletion_whenJournalIsRemoved_acceptsOnlyExactTerminalSession()
        throws
    {
        let request = try makeAcceptedFinalizationRequest()
        let terminal = HermeticFixtureReviewRecoveryState(
            referenceDate: request.journal.referenceDate.addingTimeInterval(60),
            pendingReviews: [:],
            mutations: [:],
            session: request.finalSession
        )

        XCTAssertNoThrow(
            try HermeticFixtureReviewLifecycleRequestValidator
                .validateAcceptedFinalizationCompletion(
                    seed: request.journal,
                    current: terminal
                )
        )

        let retainedJournal = HermeticFixtureReviewRecoveryState(
            referenceDate: terminal.referenceDate,
            pendingReviews: request.journal.pendingReviews,
            mutations: request.journal.mutations,
            session: request.finalSession
        )
        XCTAssertThrowsError(
            try HermeticFixtureReviewLifecycleRequestValidator
                .validateAcceptedFinalizationCompletion(
                    seed: request.journal,
                    current: retainedJournal
                )
        ) { error in
            XCTAssertEqual(
                error as? HermeticFixtureReviewLifecycleContractError,
                .acceptedFinalizationJournalMismatch
            )
        }

        let crossWired = HermeticFixtureReviewRecoveryState(
            referenceDate: terminal.referenceDate,
            pendingReviews: [:],
            mutations: [:],
            session: swappingFinalSession(in: request).finalSession
        )
        XCTAssertThrowsError(
            try HermeticFixtureReviewLifecycleRequestValidator
                .validateAcceptedFinalizationCompletion(
                    seed: request.journal,
                    current: crossWired
                )
        ) { error in
            XCTAssertEqual(
                error as? HermeticFixtureReviewLifecycleContractError,
                .acceptedFinalizationSessionMismatch
            )
        }
    }

    func test_acceptedFinalizationBinding_whenFinalSessionIsSwapped_rejectsWithoutAdvancing()
        async throws
    {
        let capability = try makeCapability(runID: "wave128-finalization-session-swap")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let request = try makeAcceptedFinalizationRequest()
        _ = try await executor.executeReviewAcceptedFinalization(
            .acceptedFinalizationWriteFailsOnce,
            request: request
        )

        do {
            _ = try await executor.executeReviewAcceptedFinalization(
                .acceptedFinalizationWriteFailsOnce,
                request: swappingFinalSession(in: request)
            )
            XCTFail("A different final session must not inherit consumed state.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .acceptedFinalizationSessionMismatch)
        }
        let records = await recorder.records()
        let consumption = try await executor.reviewLifecycleConsumptionState(
            for: .acceptedFinalizationWriteFailsOnce
        )
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(consumption.attemptCount, 1)
    }

    func test_acceptedFinalizationBinding_whenEvolvedRecoveryStateIsInvalid_rejectsBeforeSecondAttempt()
        async throws
    {
        let capability = try makeCapability(runID: "wave130-finalization-invalid-evolution")
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: capability,
            reviewLifecycleMutationRecorder: recorder
        )
        let request = try makeAcceptedFinalizationRequest()
        _ = try await executor.executeReviewAcceptedFinalization(
            .acceptedFinalizationWriteFailsOnce,
            request: request
        )
        let crossWiredSession = try crossWiringBundle(in: request.journal.session)
        let invalid = replacingRecoverySession(in: request, with: crossWiredSession)

        do {
            _ = try await executor.executeReviewAcceptedFinalization(
                .acceptedFinalizationWriteFailsOnce,
                request: invalid
            )
            XCTFail("An invalid evolved recovery snapshot must fail before attempt two.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(error, .acceptedFinalizationJournalMismatch)
        }
        let records = await recorder.records()
        let consumption = try await executor.reviewLifecycleConsumptionState(
            for: .acceptedFinalizationWriteFailsOnce
        )
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(consumption.attemptCount, 1)
    }

    func test_generationTransitionBinding_withoutRootOwnedProof_remainsUnavailable()
        async throws
    {
        let recorder = HermeticFixtureReviewLifecycleMutationRecorder()
        let executor = HermeticFixtureScriptExecutor.wave85Foundation(
            capability: try makeCapability(runID: "wave128-generation-unavailable"),
            reviewLifecycleMutationRecorder: recorder
        )

        XCTAssertTrue(
            HermeticFixtureScriptCatalog.wave85Foundation.reviewLifecycleScripts
                .contains(.generationTransitionRequiresExactBinding)
        )
        do {
            _ = try await executor.reviewLifecycleConsumptionState(
                for: .generationTransitionRequiresExactBinding
            )
            XCTFail("No generation script may be consumed without root-owned proof authority.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(
                error,
                .unsupportedOperation(
                    script: .generationTransitionRequiresExactBinding,
                    operation: .generationTransitionBinding
                )
            )
        }
        let records = await recorder.records()
        XCTAssertEqual(records, [])
    }

    private func makeAcceptedFinalizationRequest()
        throws -> HermeticFixtureReviewAcceptedFinalizationRequest
    {
        let state = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
            .makeDeterministicState()
        let assignmentID = try XCTUnwrap(state.session.pendingCommitAssignmentID)
        let pending = try XCTUnwrap(state.pendingReviews[assignmentID])
        let mutation = try XCTUnwrap(state.mutations[assignmentID])
        return HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: state.referenceDate,
                pendingReviews: [assignmentID: pending],
                mutations: [assignmentID: mutation],
                session: state.session
            ),
            finalSession: try makeFinalSession(
                recoverySession: state.session,
                mutation: mutation
            )
        )
    }

    private func shiftingCompletionTime(
        _ request: HermeticFixtureReviewAcceptedFinalizationRequest,
        by interval: TimeInterval
    ) throws -> HermeticFixtureReviewAcceptedFinalizationRequest {
        let assignmentID = try XCTUnwrap(request.journal.session.pendingCommitAssignmentID)
        let pending = try XCTUnwrap(request.journal.pendingReviews[assignmentID])
        let mutation = try XCTUnwrap(request.journal.mutations[assignmentID])
        let completedAt = mutation.payload.createdAt.addingTimeInterval(interval)
        let shiftedPending = PendingReviewSnapshot(
            assignmentID: pending.assignmentID,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType,
            hasReadings: pending.hasReadings,
            meaningCompleted: pending.meaningCompleted,
            readingCompleted: pending.readingCompleted,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            updatedAt: completedAt
        )
        let payload = ReviewMutationPayload(
            assignmentID: pending.assignmentID,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            createdAt: completedAt
        )
        let oldReview = try XCTUnwrap(mutation.acceptedResult?.review)
        let oldData = oldReview.data
        let shiftedReview = Review(
            id: oldReview.id,
            object: oldReview.object,
            url: oldReview.url,
            dataUpdatedAt: completedAt,
            data: ReviewData(
                createdAt: completedAt,
                assignmentID: oldData.assignmentID,
                subjectID: oldData.subjectID,
                spacedRepetitionSystemID: oldData.spacedRepetitionSystemID,
                startingSRSStage: oldData.startingSRSStage,
                endingSRSStage: oldData.endingSRSStage,
                incorrectMeaningAnswers: oldData.incorrectMeaningAnswers,
                incorrectReadingAnswers: oldData.incorrectReadingAnswers
            )
        )
        let shiftedMutation = ReviewMutationSnapshot(
            payload: payload,
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: shiftedReview,
                updatedAssignment: nil
            ),
            statusMessage: mutation.statusMessage,
            updatedAt: completedAt
        )
        return HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: request.journal.referenceDate,
                pendingReviews: [assignmentID: shiftedPending],
                mutations: [assignmentID: shiftedMutation],
                session: request.journal.session
            ),
            finalSession: request.finalSession
        )
    }

    private func advancingReferenceDate(
        _ request: HermeticFixtureReviewAcceptedFinalizationRequest,
        by interval: TimeInterval
    ) -> HermeticFixtureReviewAcceptedFinalizationRequest {
        HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: request.journal.referenceDate.addingTimeInterval(interval),
                pendingReviews: request.journal.pendingReviews,
                mutations: request.journal.mutations,
                session: request.journal.session
            ),
            finalSession: request.finalSession
        )
    }

    private func advancingFinalSessionSavedAt(
        _ request: HermeticFixtureReviewAcceptedFinalizationRequest,
        by interval: TimeInterval
    ) -> HermeticFixtureReviewAcceptedFinalizationRequest {
        HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: request.journal,
            finalSession: copyingSession(
                request.finalSession,
                stateMessage: request.finalSession.stateMessage,
                localResourceBundle: request.finalSession.localResourceBundle,
                savedAt: request.finalSession.savedAt.addingTimeInterval(interval)
            )
        )
    }

    private func evolvingFailedLocalWrite(
        in request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) -> HermeticFixtureReviewAcceptedFinalizationRequest {
        let session = request.journal.session
        return replacingRecoverySession(
            in: request,
            with: copyingSession(
                session,
                stateMessage: "Retry local completion; the review will not be sent again.",
                submissionError: "Local storage was temporarily unavailable.",
                retryAvailableAt: nil,
                localResourceBundle: session.localResourceBundle,
                savedAt: session.savedAt.addingTimeInterval(2)
            )
        )
    }

    private func swappingAcceptedResult(
        in request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) throws -> HermeticFixtureReviewAcceptedFinalizationRequest {
        let assignmentID = try XCTUnwrap(request.journal.session.pendingCommitAssignmentID)
        let mutation = try XCTUnwrap(request.journal.mutations[assignmentID])
        let accepted = try XCTUnwrap(mutation.acceptedResult)
        let originalReview = accepted.review
        let swappedReview = Review(
            id: originalReview.id + 1,
            object: originalReview.object,
            url: "fixture://reviews/accepted-result-swap",
            dataUpdatedAt: originalReview.dataUpdatedAt,
            data: originalReview.data
        )
        let swappedMutation = ReviewMutationSnapshot(
            version: mutation.version,
            payload: mutation.payload,
            phase: mutation.phase,
            acceptedResult: ReviewMutationAcceptedResult(
                review: swappedReview,
                updatedAssignment: accepted.updatedAssignment
            ),
            statusMessage: mutation.statusMessage,
            retryAvailableAt: mutation.retryAvailableAt,
            updatedAt: mutation.updatedAt
        )
        var mutations = request.journal.mutations
        mutations[assignmentID] = swappedMutation
        return HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: request.journal.referenceDate,
                pendingReviews: request.journal.pendingReviews,
                mutations: mutations,
                session: request.journal.session
            ),
            finalSession: request.finalSession
        )
    }

    private func swappingFinalSession(
        in request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) -> HermeticFixtureReviewAcceptedFinalizationRequest {
        let session = request.finalSession
        let swappedSession = copyingSession(
            session,
            stateMessage: "Different accepted-finalization snapshot.",
            localResourceBundle: session.localResourceBundle
        )
        return HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: request.journal,
            finalSession: swappedSession
        )
    }

    private func crossWiringFinalSessionBundle(
        in request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) throws -> HermeticFixtureReviewAcceptedFinalizationRequest {
        let session = request.journal.session
        let swappedSession = try crossWiringBundle(in: session)
        return replacingRecoverySession(in: request, with: swappedSession)
    }

    private func crossWiringBundle(
        in session: ReviewSessionSnapshot
    ) throws -> ReviewSessionSnapshot {
        let subject = try XCTUnwrap(session.localResourceBundle?.subjects.first)
        let crossWiredSubject = SubjectSnapshot(
            id: subject.id + 1,
            object: subject.object,
            characters: subject.characters,
            characterImages: subject.characterImages,
            slug: subject.slug,
            level: subject.level,
            lessonPosition: subject.lessonPosition,
            documentURL: subject.documentURL,
            meanings: subject.meanings,
            readings: subject.readings,
            meaningMnemonic: subject.meaningMnemonic,
            meaningHint: subject.meaningHint,
            readingMnemonic: subject.readingMnemonic,
            readingHint: subject.readingHint,
            auxiliaryMeanings: subject.auxiliaryMeanings,
            contextSentences: subject.contextSentences,
            pronunciationAudios: subject.pronunciationAudios,
            componentSubjectIDs: subject.componentSubjectIDs,
            amalgamationSubjectIDs: subject.amalgamationSubjectIDs,
            visuallySimilarSubjectIDs: subject.visuallySimilarSubjectIDs,
            partsOfSpeech: subject.partsOfSpeech,
            catalogState: subject.catalogState
        )
        return copyingSession(
            session,
            stateMessage: session.stateMessage,
            localResourceBundle: ReviewSessionLocalResourceBundle(
                subjects: [crossWiredSubject]
            )
        )
    }

    private func copyingSession(
        _ session: ReviewSessionSnapshot,
        stateMessage: String?,
        submissionError: String? = nil,
        retryAvailableAt: Date? = nil,
        localResourceBundle: ReviewSessionLocalResourceBundle?,
        savedAt: Date? = nil
    ) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: session.version,
            state: session.state,
            stateMessage: stateMessage,
            phase: session.phase,
            queuePolicy: session.queuePolicy,
            currentItem: session.currentItem,
            currentPromptSource: session.currentPromptSource,
            unseenQueue: session.unseenQueue,
            activeQueue: session.activeQueue,
            readyOrder: session.readyOrder,
            delayedOrder: session.delayedOrder,
            sessionItems: session.sessionItems,
            stepCount: session.stepCount,
            userAnswer: session.userAnswer,
            lastAnswerCorrect: session.lastAnswerCorrect,
            answerFeedbackHint: session.answerFeedbackHint,
            submissionError: submissionError ?? session.submissionError,
            retryAvailableAt: retryAvailableAt ?? session.retryAvailableAt,
            pendingCommitAssignmentID: session.pendingCommitAssignmentID,
            attemptHistory: session.attemptHistory,
            undo: session.undo,
            canUndo: session.canUndo,
            isRetryingUndoPersistence: session.isRetryingUndoPersistence,
            isWrapUpEnabled: session.isWrapUpEnabled,
            wrapUpRemainingCount: session.wrapUpRemainingCount,
            timerModeEnabled: session.timerModeEnabled,
            pendingHalfCompletionCount: session.pendingHalfCompletionCount,
            pronunciationRandomOffset: session.pronunciationRandomOffset,
            localResourceBundle: localResourceBundle,
            savedAt: savedAt ?? session.savedAt
        )
    }

    private func replacingRecoverySession(
        in request: HermeticFixtureReviewAcceptedFinalizationRequest,
        with session: ReviewSessionSnapshot
    ) -> HermeticFixtureReviewAcceptedFinalizationRequest {
        HermeticFixtureReviewAcceptedFinalizationRequest(
            journal: HermeticFixtureReviewRecoveryState(
                referenceDate: request.journal.referenceDate,
                pendingReviews: request.journal.pendingReviews,
                mutations: request.journal.mutations,
                session: session
            ),
            finalSession: request.finalSession
        )
    }

    private func makeFinalSession(
        recoverySession: ReviewSessionSnapshot,
        mutation: ReviewMutationSnapshot
    ) throws -> ReviewSessionSnapshot {
        let review = try XCTUnwrap(mutation.acceptedResult?.review)
        let projectedHistory = recoverySession.attemptHistory.map { attempt in
            guard attempt.assignmentID == mutation.payload.assignmentID else { return attempt }
            return ReviewAttemptSnapshot(
                id: attempt.id,
                assignmentID: attempt.assignmentID,
                subjectID: attempt.subjectID,
                characters: attempt.characters,
                subjectMeaning: attempt.subjectMeaning,
                questionType: attempt.questionType,
                userAnswer: attempt.userAnswer,
                wasCorrect: attempt.wasCorrect,
                timestamp: attempt.timestamp,
                startingSRSStage: review.data.startingSRSStage,
                endingSRSStage: review.data.endingSRSStage
            )
        }
        guard projectedHistory.contains(where: {
            $0.assignmentID == mutation.payload.assignmentID
        }) else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationSessionMismatch
        }
        return ReviewSessionSnapshot(
            version: recoverySession.version,
            state: "ready",
            stateMessage: nil,
            phase: recoverySession.phase,
            queuePolicy: recoverySession.queuePolicy,
            currentItem: recoverySession.currentItem,
            currentPromptSource: recoverySession.currentPromptSource,
            unseenQueue: recoverySession.unseenQueue,
            activeQueue: recoverySession.activeQueue,
            readyOrder: recoverySession.readyOrder,
            delayedOrder: recoverySession.delayedOrder,
            sessionItems: recoverySession.sessionItems,
            stepCount: recoverySession.stepCount,
            userAnswer: recoverySession.userAnswer,
            lastAnswerCorrect: recoverySession.lastAnswerCorrect,
            answerFeedbackHint: recoverySession.answerFeedbackHint,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: projectedHistory,
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: recoverySession.isWrapUpEnabled,
            wrapUpRemainingCount: recoverySession.wrapUpRemainingCount,
            timerModeEnabled: recoverySession.timerModeEnabled,
            pendingHalfCompletionCount: recoverySession.pendingHalfCompletionCount,
            pronunciationRandomOffset: recoverySession.pronunciationRandomOffset,
            localResourceBundle: recoverySession.localResourceBundle,
            savedAt: recoverySession.savedAt.addingTimeInterval(1)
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
