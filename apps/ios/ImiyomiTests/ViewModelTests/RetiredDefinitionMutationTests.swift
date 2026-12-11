import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class RetiredDefinitionMutationTests: XCTestCase {
    func test_retirementDuringPendingPersistenceKeepsExactUnsentEditRetryable() async throws {
        let fixture = try makeFixture()
        let started = expectation(description: "Pending ledger save held")
        let held = RetiredDefinitionHeldMutationStore(base: fixture.store, heldPhase: .pending, started: started)
        let writer = RetiredDefinitionMutationWriter()
        let detail = fixture.makeDetail(store: held, writer: writer)
        let presentation = try fixture.presentation(for: detail)
        let loaded = await detail.loadStudyMaterialEditor()
        XCTAssertTrue(loaded)
        let save = Task { await fixture.save(detail) }
        await fulfillment(of: [started], timeout: 1)

        presentation.retire()
        await held.release()
        await save.value

        assertRetired(detail)
        let attempts = await writer.attempts
        XCTAssertTrue(attempts.isEmpty)
        let transaction = try await fixture.store.loadTransaction()
        XCTAssertEqual(transaction, .init(attempt: fixture.expectedAttempt, phase: .offline))
        let ordinary = fixture.makeDetail(writer: writer)
        let reopened = await ordinary.loadStudyMaterialEditor()
        XCTAssertTrue(reopened)
        XCTAssertEqual(ordinary.studyMaterialMutationState, .offline(fixture.expectedAttempt))
        XCTAssertTrue(ordinary.canRetryStudyMaterialMutation)
        XCTAssertTrue(ordinary.canCancelStudyMaterialMutation)
        await ordinary.retryStudyMaterialMutation()
        let retried = await writer.attempts
        XCTAssertEqual(retried, [fixture.expectedAttempt])
        XCTAssertEqual(ordinary.studyMaterialMutationState, .succeeded(fixture.expectedAttempt))
        let remaining = try await fixture.store.loadTransaction()
        XCTAssertNil(remaining)
    }

    func test_retirementDuringPendingPersistenceKeepsExactUnsentEditCancellable() async throws {
        let fixture = try makeFixture()
        let started = expectation(description: "Pending ledger save held")
        let held = RetiredDefinitionHeldMutationStore(base: fixture.store, heldPhase: .pending, started: started)
        let writer = RetiredDefinitionMutationWriter()
        let detail = fixture.makeDetail(store: held, writer: writer)
        let presentation = try fixture.presentation(for: detail)
        _ = await detail.loadStudyMaterialEditor()
        let save = Task { await fixture.save(detail) }
        await fulfillment(of: [started], timeout: 1)
        presentation.retire()
        await held.release()
        await save.value

        let ordinary = fixture.makeDetail(writer: writer)
        _ = await ordinary.loadStudyMaterialEditor()
        XCTAssertEqual(ordinary.frozenStudyMaterialPayload, fixture.expectedAttempt.payload)
        XCTAssertTrue(ordinary.canCancelStudyMaterialMutation)
        await ordinary.cancelStudyMaterialMutation()
        XCTAssertEqual(ordinary.studyMaterialMutationState, .idle)
        let remaining = try await fixture.store.loadTransaction()
        let attempts = await writer.attempts
        XCTAssertNil(remaining)
        XCTAssertTrue(attempts.isEmpty)
        assertRetired(detail)
    }

    func test_writerProvesRequestNotSentAfterRetirementAndOrdinaryDetailCanRetryThenCancel() async throws {
        let fixture = try makeFixture()
        let writer = RetiredDefinitionMutationWriter(
            started: expectation(description: "Writer held"), failure: .requestNotSent
        )
        let detail = try await retireDuringWriter(fixture, writer: writer)
        let transaction = try await fixture.store.loadTransaction()
        XCTAssertEqual(transaction, .init(attempt: fixture.expectedAttempt, phase: .offline))
        let ordinary = fixture.makeDetail(writer: writer)
        _ = await ordinary.loadStudyMaterialEditor()
        XCTAssertTrue(ordinary.canRetryStudyMaterialMutation)
        XCTAssertTrue(ordinary.canCancelStudyMaterialMutation)
        await ordinary.retryStudyMaterialMutation()
        let attempts = await writer.attempts
        XCTAssertEqual(attempts, [fixture.expectedAttempt, fixture.expectedAttempt])
        XCTAssertEqual(ordinary.studyMaterialMutationState, .offline(fixture.expectedAttempt))
        await ordinary.cancelStudyMaterialMutation()
        let remaining = try await fixture.store.loadTransaction()
        XCTAssertNil(remaining)
        assertRetired(detail)
    }

    func test_definiteRejectionAfterRetirementRemainsSafelyRetryable() async throws {
        let failures: [SubjectStudyMaterialMutationError] = [.rejected(statusCode: 422), .unauthorized]
        for failure in failures {
            let fixture = try makeFixture()
            let writer = RetiredDefinitionMutationWriter(
                started: expectation(description: "Rejected writer held"), failure: failure
            )
            let detail = try await retireDuringWriter(fixture, writer: writer)
            let stored = try await fixture.store.loadTransaction()
            let transaction = try XCTUnwrap(stored)
            XCTAssertEqual(transaction.attempt, fixture.expectedAttempt)
            guard case .retryable = transaction.phase else { return XCTFail("Definite rejection must permit recovery") }
            let retryWriter = RetiredDefinitionMutationWriter()
            let ordinary = fixture.makeDetail(writer: retryWriter)
            _ = await ordinary.loadStudyMaterialEditor()
            XCTAssertTrue(ordinary.canRetryStudyMaterialMutation)
            XCTAssertTrue(ordinary.canCancelStudyMaterialMutation)
            await ordinary.retryStudyMaterialMutation()
            let attempts = await retryWriter.attempts
            XCTAssertEqual(attempts, [fixture.expectedAttempt])
            XCTAssertEqual(ordinary.studyMaterialMutationState, .succeeded(fixture.expectedAttempt))
            assertRetired(detail)
        }
    }

    func test_rateLimitAfterRetirementKeepsDeadlineAndSafeCancellation() async throws {
        let fixture = try makeFixture()
        let writer = RetiredDefinitionMutationWriter(
            started: expectation(description: "Rate-limited writer held"), failure: .rateLimited(retryAfter: 30)
        )
        let detail = try await retireDuringWriter(fixture, writer: writer)
        let retryAt = RetiredMutationClock.now.addingTimeInterval(30)
        let transaction = try await fixture.store.loadTransaction()
        XCTAssertEqual(transaction, .init(attempt: fixture.expectedAttempt, phase: .rateLimited(retryAt: retryAt)))
        let ordinary = fixture.makeDetail(writer: writer)
        _ = await ordinary.loadStudyMaterialEditor()
        XCTAssertFalse(ordinary.canRetryStudyMaterialMutation)
        XCTAssertTrue(ordinary.canRetryStudyMaterialMutation(at: retryAt))
        await ordinary.retryStudyMaterialMutation()
        let attempts = await writer.attempts
        XCTAssertEqual(attempts, [fixture.expectedAttempt])
        XCTAssertTrue(ordinary.canCancelStudyMaterialMutation)
        await ordinary.cancelStudyMaterialMutation()
        let remaining = try await fixture.store.loadTransaction()
        XCTAssertNil(remaining)
        assertRetired(detail)
    }

    func test_acceptanceAfterRetirementIsDurableWithoutPublishingOrReposting() async throws {
        let fixture = try makeFixture()
        let writer = RetiredDefinitionMutationWriter(started: expectation(description: "Accepted writer held"))
        let detail = try await retireDuringWriter(fixture, writer: writer)
        let result = SubjectStudyMaterialMutationResult(
            payload: fixture.expectedAttempt.payload, updatedAt: RetiredMutationClock.now
        )
        let transaction = try await fixture.store.loadTransaction()
        XCTAssertEqual(transaction, .init(attempt: fixture.expectedAttempt, phase: .accepted(result)))
        let ordinary = fixture.makeDetail(writer: writer)
        _ = await ordinary.loadStudyMaterialEditor()
        XCTAssertEqual(ordinary.studyMaterial, result.snapshot)
        XCTAssertEqual(ordinary.studyMaterialMutationState, .succeeded(fixture.expectedAttempt))
        await ordinary.retryStudyMaterialMutation()
        let attempts = await writer.attempts
        let remaining = try await fixture.store.loadTransaction()
        XCTAssertEqual(attempts, [fixture.expectedAttempt])
        XCTAssertNil(remaining)
        assertRetired(detail)
    }
}

extension RetiredDefinitionMutationTests {
    func test_uncertainWriterOutcomeAfterRetirementCannotRetryOrCancelAgainstUnchangedServerData() async throws {
        let failures: [SubjectStudyMaterialMutationError] = [.responseLost, .server(statusCode: 500), .invalidResponse]
        for failure in failures {
            let fixture = try makeFixture()
            let writer = RetiredDefinitionMutationWriter(
                started: expectation(description: "Uncertain writer held"), failure: failure
            )
            let detail = try await retireDuringWriter(fixture, writer: writer)
            let transaction = try await fixture.store.loadTransaction()
            XCTAssertEqual(transaction, .init(attempt: fixture.expectedAttempt, phase: .ambiguous))
            let ordinary = fixture.makeDetail(writer: writer)
            _ = await ordinary.loadStudyMaterialEditor()
            await ordinary.reconcileStudyMaterialMutation()
            XCTAssertEqual(ordinary.studyMaterialMutationState, .ambiguous(fixture.expectedAttempt))
            XCTAssertFalse(ordinary.canRetryStudyMaterialMutation)
            XCTAssertFalse(ordinary.canCancelStudyMaterialMutation)
            await ordinary.retryStudyMaterialMutation()
            await ordinary.cancelStudyMaterialMutation()
            let attempts = await writer.attempts
            let remaining = try await fixture.store.loadTransaction()
            XCTAssertEqual(attempts, [fixture.expectedAttempt])
            XCTAssertEqual(remaining, transaction)
            assertRetired(detail)
        }
    }

    func test_accountInvalidationDuringRetiredBookkeepingCannotChangeEitherScopedLedger() async throws {
        let fixture = try makeFixture()
        let bookkeeping = expectation(description: "Offline bookkeeping held")
        let held = RetiredDefinitionHeldMutationStore(base: fixture.store, heldPhase: .offline, started: bookkeeping)
        let writerStarted = expectation(description: "Writer held")
        let writer = RetiredDefinitionMutationWriter(started: writerStarted, failure: .requestNotSent)
        let detail = fixture.makeDetail(store: held, writer: writer)
        let presentation = try fixture.presentation(for: detail)
        _ = await detail.loadStudyMaterialEditor()
        let save = Task { await fixture.save(detail) }
        await fulfillment(of: [writerStarted], timeout: 1)
        presentation.retire()
        await writer.release()
        await fulfillment(of: [bookkeeping], timeout: 1)
        let priorData = try XCTUnwrap(fixture.defaults.data(forKey: RetiredDefinitionMutationFixture.key))
        let replacement = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: fixture.defaults, key: "account-B.subject-202"
        )
        let replacementTransaction = SubjectStudyMaterialMutationTransaction(
            attempt: .init(
                id: "replacement", payload: fixture.expectedAttempt.payload, createdAt: RetiredMutationClock.now
            ),
            phase: .ambiguous
        )
        try await replacement.saveTransaction(replacementTransaction)
        fixture.generation.invalidate()
        await held.release()
        await save.value

        XCTAssertEqual(fixture.defaults.data(forKey: RetiredDefinitionMutationFixture.key), priorData)
        let currentReplacement = try await replacement.loadTransaction()
        XCTAssertEqual(currentReplacement, replacementTransaction)
        let phases = await held.savedPhases
        XCTAssertEqual(phases, [.pending, .offline])
        let attempts = await writer.attempts
        XCTAssertEqual(attempts, [fixture.expectedAttempt])
        assertRetired(detail)
    }

    func test_retirementDuringReconciliationPersistsKnownDispositionWithoutPublishing() async throws {
        let fixture = try makeFixture()
        let accepted = SubjectStudyMaterialMutationResult(
            payload: fixture.expectedAttempt.payload, updatedAt: RetiredMutationClock.now
        )
        let outcomes: [SubjectStudyMaterialMutationReconciliation] = [.accepted(accepted), .notAccepted, .unknown]
        for outcome in outcomes {
            try await fixture.store.saveTransaction(.init(attempt: fixture.expectedAttempt, phase: .ambiguous))
            let started = expectation(description: "Reconciliation held")
            let reconciler = RetiredDefinitionMutationReconciler(started: started, result: outcome)
            let writer = RetiredDefinitionMutationWriter()
            let detail = fixture.makeDetail(writer: writer, reconciler: reconciler)
            let presentation = try fixture.presentation(for: detail)
            _ = await detail.loadStudyMaterialEditor()
            let reconcile = Task { await detail.reconcileStudyMaterialMutation() }
            await fulfillment(of: [started], timeout: 1)
            presentation.retire()
            await reconciler.release()
            await reconcile.value

            let stored = try await fixture.store.loadTransaction()
            let transaction = try XCTUnwrap(stored)
            XCTAssertEqual(transaction.attempt, fixture.expectedAttempt)
            switch outcome {
            case .accepted:
                XCTAssertEqual(transaction.phase, .accepted(accepted))
            case .notAccepted:
                guard case .retryable = transaction.phase else {
                    return XCTFail("Confirmed nonacceptance is retryable")
                }
            case .unknown:
                XCTAssertEqual(transaction.phase, .ambiguous)
            }
            let attempts = await writer.attempts
            XCTAssertTrue(attempts.isEmpty)
            assertRetired(detail)
            try await fixture.store.clearTransaction(id: fixture.expectedAttempt.id)
        }
    }

    private func retireDuringWriter(
        _ fixture: RetiredDefinitionMutationFixture, writer: RetiredDefinitionMutationWriter
    ) async throws -> SubjectDetailViewModel {
        let detail = fixture.makeDetail(writer: writer)
        let presentation = try fixture.presentation(for: detail)
        let loaded = await detail.loadStudyMaterialEditor()
        XCTAssertTrue(loaded)
        let save = Task { await fixture.save(detail) }
        let writerStarted = await writer.started
        let started = try XCTUnwrap(writerStarted)
        await fulfillment(of: [started], timeout: 1)
        presentation.retire()
        await writer.release()
        await save.value
        return detail
    }

    private func makeFixture() throws -> RetiredDefinitionMutationFixture {
        let suiteName = "RetiredDefinitionMutationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }
        return RetiredDefinitionMutationFixture(defaults: defaults)
    }

    private func assertRetired(
        _ detail: SubjectDetailViewModel, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(detail.state, .unavailable, file: file, line: line)
        XCTAssertNil(detail.subject, file: file, line: line)
        XCTAssertNil(detail.studyMaterial, file: file, line: line)
        XCTAssertEqual(detail.studyMaterialMutationState, .idle, file: file, line: line)
        XCTAssertNil(detail.studyMaterialError, file: file, line: line)
        XCTAssertFalse(detail.isStudyMaterialSaving, file: file, line: line)
    }
}
