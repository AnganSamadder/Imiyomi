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
