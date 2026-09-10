import Foundation
import Testing
@testable import WaniKaniCore

struct AccountTransitionFixtureIsolationTests {
    @Test("Account transition fixture composes only typed local transition dependencies")
    func coordinatorUsesOnlyTypedLocalFixtureDependencies() async throws {
        let journalDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("wanikani-transition-fixture-\(UUID().uuidString)")
        defer {
            do {
                try FileManager.default.removeItem(at: journalDirectory)
            } catch {
                Issue.record("Could not remove isolated transition journal: \(error)")
            }
        }

        let mutationRecorder = FixtureTransitionMutationRecorder()
        let verificationAuthority = AccountTransitionJournalVerificationAuthority()
        let journal = AccountTransitionJournalStore(
            directory: journalDirectory,
            verificationAuthority: verificationAuthority,
            clockMilliseconds: { 1_000 }
        )
        let leaseController = AccountEffectGenerationLeaseController(
            initialGeneration: .init(rawValue: 41)
        )
        let participants = AccountEffectFamily.allCases.map {
            FixtureTransitionParticipant(family: $0, recorder: mutationRecorder)
        }
        let finalizer = FixtureTransitionFinalizer(recorder: mutationRecorder)
        let coordinator = try AccountTransitionCoordinator(
            journal: journal,
            leaseController: leaseController,
            participants: participants,
            finalizer: finalizer,
            verificationAuthority: verificationAuthority,
            clockMilliseconds: { 1_000 }
        )
        let request = AccountTransitionRequest(
            operationID: UUID(uuidString: "00000000-0000-0000-0000-000000000066")!,
            kind: .replace,
            oldScopeDigest: String(repeating: "6", count: 64),
            stagedCredentialPresent: true,
            createdAtMilliseconds: 1
        )

        let result = try await coordinator.execute(request)

        guard case let .tombstone(tombstone) = result.state else {
            Issue.record("Expected a verified local transition tombstone.")
            return
        }
        #expect(tombstone.operationID == request.operationID)
        #expect(tombstone.kind == .replace)
        #expect(tombstone.oldScopeDigest == request.oldScopeDigest)
        #expect(tombstone.finalCredentialDisposition == .present)
        #expect(
            tombstone.participantManifest.participants
                == participants.map(\.transitionParticipant)
        )

        let expectedParticipantEvents = participants.flatMap {
            [
                "clean:\($0.transitionParticipant.id)",
                "verify:\($0.transitionParticipant.id)"
            ]
        }
        #expect(await mutationRecorder.events() == expectedParticipantEvents + [
            "credential:replace",
            "rebuild:replace",
            "terminal:replace"
        ])

        let leaseSnapshot = await leaseController.snapshot()
        #expect(leaseSnapshot.phase == .drained)
        #expect(leaseSnapshot.closedGeneration == .init(rawValue: 41))
        #expect(leaseSnapshot.activeLeaseCount == 0)
        #expect(leaseSnapshot.dirtyParticipants.isEmpty)
    }
}

private actor FixtureTransitionMutationRecorder {
    private var recordedEvents: [String] = []

    func record(_ event: String) {
        recordedEvents.append(event)
    }

    func events() -> [String] {
        recordedEvents
    }
}

private struct FixtureTransitionParticipant: AccountTransitionCleanupParticipant {
    let transitionParticipant: AccountTransitionParticipant
    private let recorder: FixtureTransitionMutationRecorder

    init(
        family: AccountEffectFamily,
        recorder: FixtureTransitionMutationRecorder
    ) {
        transitionParticipant = AccountTransitionParticipant(
            id: "fixture.account-transition.\(family.rawValue)",
            version: 1
        )
        self.recorder = recorder
    }

    func cleanAccountScope(
        _ context: AccountTransitionCleanupContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws {
        await recorder.record("clean:\(transitionParticipant.id)")
    }

    func verifyAccountScopeIsClean(
        _ context: AccountTransitionCleanupContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> Bool {
        await recorder.record("verify:\(transitionParticipant.id)")
        return true
    }
}

private struct FixtureTransitionFinalizer: AccountTransitionFinalizing {
    private let recorder: FixtureTransitionMutationRecorder

    init(recorder: FixtureTransitionMutationRecorder) {
        self.recorder = recorder
    }

    func applyCredentialDisposition(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> AccountTransitionCredentialDisposition {
        await recorder.record("credential:\(context.kind.rawValue)")
        return context.kind == .replace ? .present : .absent
    }

    func rebuildAccountScope(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws {
        await recorder.record("rebuild:\(context.kind.rawValue)")
    }

    func verifyTerminalState(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> Bool {
        await recorder.record("terminal:\(context.kind.rawValue)")
        return true
    }
}
