import Foundation
import XCTest
@testable import WaniKaniCore

final class CommunityAccountTransitionCleanupParticipantTests: XCTestCase {
    func test_identity_usesCanonicalCommunityAndAuditedManifestIdentity() throws {
        XCTAssertEqual(
            CommunityAccountTransitionCleanupParticipant.identity,
            AccountTransitionParticipantIdentity.accountCommunity
        )
        XCTAssertEqual(
            CommunityAccountTransitionCleanupParticipant.identity,
            AccountTransitionParticipant(id: "account.community", version: 1)
        )
        let canonicalManifest = try AccountTransitionParticipantManifest(
            participants: AccountTransitionParticipantIdentity.auditedCleanupOrder
        )
        XCTAssertEqual(
            AccountTransitionParticipantIdentity.auditedCleanupManifestFingerprint,
            canonicalManifest.fingerprint
        )
    }

    func test_partition_rejectsInvalidDigestOnConstructionAndDecode() throws {
        XCTAssertThrowsError(
            try AccountCommunityPartitionIdentity(
                oldScopeDigest: String(repeating: "a", count: 63),
                closedGeneration: .init(rawValue: 7)
            )
        )
        XCTAssertThrowsError(
            try AccountCommunityPartitionIdentity(
                oldScopeDigest: String(repeating: "A", count: 64),
                closedGeneration: .init(rawValue: 7)
            )
        )

        let invalidDigestData = try JSONSerialization.data(withJSONObject: [
            "oldScopeDigest": String(repeating: "A", count: 64),
            "closedGeneration": ["rawValue": 7]
        ])
        XCTAssertThrowsError(
            try JSONDecoder().decode(
                AccountCommunityPartitionIdentity.self,
                from: invalidDigestData
            )
        )
    }

    func test_manifest_rejectsIncompleteOrDuplicateInventoryAndOrdersDependencies() throws {
        let partition = try makePartition()
        XCTAssertThrowsError(
            try AccountCommunityCleanupManifest(
                partition: partition,
                entries: [.activeRequests]
            )
        ) { error in
            XCTAssertEqual(
                error as? AccountCommunityCleanupManifestError,
                .missingEntryKind(.pendingMutationLedger)
            )
        }

        var duplicate = completeEntries()
        duplicate.append(.activeRequests)
        XCTAssertThrowsError(
            try AccountCommunityCleanupManifest(partition: partition, entries: duplicate)
        ) { error in
            XCTAssertEqual(
                error as? AccountCommunityCleanupManifestError,
                .duplicateEntryKind(.activeRequests)
            )
        }

        XCTAssertEqual(
            try makeManifest().entries,
            [
                .activeRequests,
                .sessionClient,
                .pendingMutationLedger,
                .replyDrafts,
                .topicCreation,
                .editing,
                .searchState,
                .rateLimitCooldowns,
                .paginationRecovery,
                .snapshots
            ]
        )
    }

    func test_cleanup_preparesCanonicalScopeBeforeRemovingOnlyCapturedPartition() async throws {
        let manifest = try makeManifest()
        let unrelatedPartition = try AccountCommunityPartitionIdentity(
            oldScopeDigest: String(repeating: "b", count: 64),
            closedGeneration: .init(rawValue: 8)
        )
        let access = TestCommunityCleanupAccess(
            manifest: manifest,
            unrelatedPartition: unrelatedPartition
        )
        let participant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: access
        )
        let context = canonicalContext

        try await participant.cleanAccountScope(context, recordDirty: rejectStaleDirty)
        let verified = try await participant.verifyAccountScopeIsClean(
            context,
            recordDirty: rejectStaleDirty
        )

        let expectedPreparation = AccountCommunityCleanupPreparation(
            operationID: context.operationID,
            partition: manifest.partition,
            entries: manifest.entries,
            closedGeneration: context.closedGeneration,
            participantManifestFingerprint: context.participantManifestFingerprint
        )
        let preparations = await access.preparations()
        let removedEntries = await access.removedEntries()
        let removedPartitions = await access.removedPartitions()
        let firstRemovalIndex = await access.firstRemovalIndex()
        let unrelatedRemainsPresent = await access.unrelatedPartitionRemainsPresent()

        XCTAssertEqual(preparations, [expectedPreparation])
        XCTAssertEqual(removedEntries, manifest.entries)
        XCTAssertEqual(
            removedPartitions,
            Array(repeating: manifest.partition, count: manifest.entries.count)
        )
        XCTAssertEqual(firstRemovalIndex, 2)
        XCTAssertTrue(verified)
        XCTAssertTrue(unrelatedRemainsPresent)
    }

    func test_cleanup_rejectsMissingOrMismatchedOldScopeBeforeAccess() async throws {
        let manifest = try makeManifest()
        let contexts: [(AccountTransitionCleanupContext, CommunityAccountTransitionCleanupError)] = [
            (
                makeContext(
                    oldScopeDigest: nil,
                    fingerprint: canonicalFingerprint
                ),
                .missingOldScopeDigest
            ),
            (
                makeContext(
                    oldScopeDigest: String(repeating: "b", count: 64),
                    fingerprint: canonicalFingerprint
                ),
                .partitionIdentityMismatch
            )
        ]

        for (context, expectedError) in contexts {
            let access = TestCommunityCleanupAccess(manifest: manifest)
            let participant = CommunityAccountTransitionCleanupParticipant(
                capturedManifest: manifest,
                communityAccess: access
            )
            do {
                try await participant.cleanAccountScope(context, recordDirty: rejectStaleDirty)
                XCTFail("Invalid journal scope must fail before Community access.")
            } catch let error as CommunityAccountTransitionCleanupError {
                XCTAssertEqual(error, expectedError)
            }
            let accessCount = await access.accessCount()
            XCTAssertEqual(accessCount, 0)
        }

        let wrongGenerationPartition = try AccountCommunityPartitionIdentity(
            oldScopeDigest: oldScopeDigest,
            closedGeneration: .init(rawValue: 8)
        )
        let wrongGenerationManifest = try AccountCommunityCleanupManifest(
            partition: wrongGenerationPartition,
            entries: completeEntries()
        )
        let wrongGenerationAccess = TestCommunityCleanupAccess(
            manifest: wrongGenerationManifest
        )
        let wrongGenerationParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: wrongGenerationManifest,
            communityAccess: wrongGenerationAccess
        )
        do {
            try await wrongGenerationParticipant.cleanAccountScope(
                canonicalContext,
                recordDirty: rejectStaleDirty
            )
            XCTFail("A caller-selected generation must fail before Community access.")
        } catch let error as CommunityAccountTransitionCleanupError {
            XCTAssertEqual(error, .partitionIdentityMismatch)
        }
        let wrongGenerationAccessCount = await wrongGenerationAccess.accessCount()
        XCTAssertEqual(wrongGenerationAccessCount, 0)
    }

    func test_cleanup_rejectsReducedOrReorderedManifestBeforeAccess() async throws {
        let manifest = try makeManifest()
        let reduced = try AccountTransitionParticipantManifest(
            participants: Array(AccountTransitionParticipantIdentity.auditedCleanupOrder.dropLast())
        )
        let reordered = try AccountTransitionParticipantManifest(
            participants: Array(
                AccountTransitionParticipantIdentity.auditedCleanupOrder.reversed()
            )
        )

        for fingerprint in [reduced.fingerprint, reordered.fingerprint] {
            let access = TestCommunityCleanupAccess(manifest: manifest)
            let participant = CommunityAccountTransitionCleanupParticipant(
                capturedManifest: manifest,
                communityAccess: access
            )
            do {
                try await participant.cleanAccountScope(
                    makeContext(oldScopeDigest: oldScopeDigest, fingerprint: fingerprint),
                    recordDirty: rejectStaleDirty
                )
                XCTFail("Only the canonical ten-participant manifest may authorize cleanup.")
            } catch let error as CommunityAccountTransitionCleanupError {
                XCTAssertEqual(error, .participantManifestFingerprintMismatch)
            }
            let accessCount = await access.accessCount()
            XCTAssertEqual(accessCount, 0)
        }
    }

    func test_canonicalCoordinator_executesRealCommunityParticipantInAuditedOrder() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let access = TestCommunityCleanupAccess(manifest: manifest)
        let harness = try makeCoordinatorHarness(
            participantIdentities: AccountTransitionParticipantIdentity.auditedCleanupOrder,
            communityManifest: manifest,
            access: access,
            directory: directory
        )

        let result = try await harness.coordinator.execute(harness.request)

        guard case .tombstone(let tombstone) = result.state else {
            return XCTFail("Canonical coordinator execution must reach a tombstone.")
        }
        let removedEntries = await access.removedEntries()
        XCTAssertEqual(
            tombstone.participantManifest.participants,
            AccountTransitionParticipantIdentity.auditedCleanupOrder
        )
        XCTAssertEqual(removedEntries, manifest.entries)
    }

    func test_noncanonicalCoordinatorManifest_failsBeforeRealCommunityAccess() async throws {
        let manifest = try makeManifest()
        let identitySets = [
            Array(AccountTransitionParticipantIdentity.auditedCleanupOrder.dropLast()),
            Array(AccountTransitionParticipantIdentity.auditedCleanupOrder.reversed())
        ]

        for identities in identitySets {
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let access = TestCommunityCleanupAccess(manifest: manifest)
            let harness = try makeCoordinatorHarness(
                participantIdentities: identities,
                communityManifest: manifest,
                access: access,
                directory: directory
            )

            do {
                _ = try await harness.coordinator.execute(harness.request)
                XCTFail("A noncanonical coordinator manifest must fail at Community cleanup.")
            } catch let error as CommunityAccountTransitionCleanupError {
                XCTAssertEqual(error, .participantManifestFingerprintMismatch)
            }
            let accessCount = await access.accessCount()
            XCTAssertEqual(accessCount, 0)
        }
    }

    func test_cleanup_rejectsAmbiguousMismatchedOrLostPreparationBeforeRemoval() async throws {
        let manifest = try makeManifest()
        let wrongPartition = try AccountCommunityPartitionIdentity(
            oldScopeDigest: String(repeating: "b", count: 64),
            closedGeneration: .init(rawValue: 8)
        )
        let mismatchedPreparation = AccountCommunityCleanupPreparation(
            operationID: canonicalContext.operationID,
            partition: wrongPartition,
            entries: manifest.entries,
            closedGeneration: canonicalContext.closedGeneration,
            participantManifestFingerprint: canonicalFingerprint
        )
        let cases: [TestCommunityCleanupAccess.PreparationBehavior] = [
            .ambiguous,
            .mismatched(mismatchedPreparation),
            .exactButLost
        ]

        for behavior in cases {
            let access = TestCommunityCleanupAccess(
                manifest: manifest,
                preparationBehavior: behavior
            )
            let participant = CommunityAccountTransitionCleanupParticipant(
                capturedManifest: manifest,
                communityAccess: access
            )
            do {
                try await participant.cleanAccountScope(
                    canonicalContext,
                    recordDirty: rejectStaleDirty
                )
                XCTFail("Unproven preparation must fail before removal.")
            } catch is CommunityAccountTransitionCleanupError {
                // Exact error differs between ambiguous/lost and mismatched acknowledgement.
            }
            let removedEntries = await access.removedEntries()
            XCTAssertEqual(removedEntries, [])
        }
    }

    func test_cleanup_afterPartialFailure_retriesIdempotently() async throws {
        let manifest = try makeManifest()
        let failedEntry = manifest.entries[1]
        let access = TestCommunityCleanupAccess(
            manifest: manifest,
            failRemovalOnceFor: failedEntry
        )
        let participant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: access
        )

        do {
            try await participant.cleanAccountScope(
                canonicalContext,
                recordDirty: rejectStaleDirty
            )
            XCTFail("Expected the first cleanup pass to fail.")
        } catch TestCommunityCleanupAccessError.removalFailed {
            // Re-preparing and re-removing the exact typed entry is idempotent.
        }
        try await participant.cleanAccountScope(
            canonicalContext,
            recordDirty: rejectStaleDirty
        )

        let preparations = await access.preparations()
        let removedEntries = await access.removedEntries()
        let verified = try await participant.verifyAccountScopeIsClean(
            canonicalContext,
            recordDirty: rejectStaleDirty
        )
        XCTAssertEqual(preparations.count, 2)
        XCTAssertEqual(
            removedEntries,
            [manifest.entries[0], failedEntry] + manifest.entries
        )
        XCTAssertTrue(verified)
    }

    func test_verification_rejectsMissingAmbiguousOrUnreadableState() async throws {
        let manifest = try makeManifest()
        let noPreparationAccess = TestCommunityCleanupAccess(manifest: manifest)
        let noPreparationParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: noPreparationAccess
        )
        let noPreparationVerified = try await noPreparationParticipant
            .verifyAccountScopeIsClean(canonicalContext, recordDirty: rejectStaleDirty)
        XCTAssertFalse(noPreparationVerified)

        let ambiguousEntry = manifest.entries[0]
        let ambiguousAccess = TestCommunityCleanupAccess(
            manifest: manifest,
            stateAfterRemoval: [ambiguousEntry: .ambiguous]
        )
        let ambiguousParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: ambiguousAccess
        )
        try await ambiguousParticipant.cleanAccountScope(
            canonicalContext,
            recordDirty: rejectStaleDirty
        )
        let ambiguousVerified = try await ambiguousParticipant.verifyAccountScopeIsClean(
            canonicalContext,
            recordDirty: rejectStaleDirty
        )
        XCTAssertFalse(ambiguousVerified)

        let unreadableAccess = TestCommunityCleanupAccess(
            manifest: manifest,
            failReadFor: ambiguousEntry
        )
        let unreadableParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: unreadableAccess
        )
        try await unreadableParticipant.cleanAccountScope(
            canonicalContext,
            recordDirty: rejectStaleDirty
        )
        do {
            _ = try await unreadableParticipant.verifyAccountScopeIsClean(
                canonicalContext,
                recordDirty: rejectStaleDirty
            )
            XCTFail("Unreadable Community state must not verify clean.")
        } catch TestCommunityCleanupAccessError.readFailed {
            // Expected fail-closed behavior.
        }
    }

    private var oldScopeDigest: String { String(repeating: "a", count: 64) }

    private var canonicalFingerprint: String {
        AccountTransitionParticipantIdentity.auditedCleanupManifestFingerprint
    }

    private var canonicalContext: AccountTransitionCleanupContext {
        makeContext(oldScopeDigest: oldScopeDigest, fingerprint: canonicalFingerprint)
    }

    private func makeContext(
        oldScopeDigest: String?,
        fingerprint: String
    ) -> AccountTransitionCleanupContext {
        AccountTransitionCleanupContext(
            operationID: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            kind: .signOut,
            oldScopeDigest: oldScopeDigest,
            closedGeneration: .init(rawValue: 7),
            participantManifestFingerprint: fingerprint
        )
    }

    private func makePartition() throws -> AccountCommunityPartitionIdentity {
        try AccountCommunityPartitionIdentity(
            oldScopeDigest: oldScopeDigest,
            closedGeneration: .init(rawValue: 7)
        )
    }

    private func makeManifest() throws -> AccountCommunityCleanupManifest {
        try AccountCommunityCleanupManifest(
            partition: makePartition(),
            entries: completeEntries()
        )
    }

    private func makeCoordinatorHarness(
        participantIdentities: [AccountTransitionParticipant],
        communityManifest: AccountCommunityCleanupManifest,
        access: TestCommunityCleanupAccess,
        directory: URL
    ) throws -> CommunityCoordinatorHarness {
        let authority = AccountTransitionJournalVerificationAuthority()
        let journal = AccountTransitionJournalStore(
            directory: directory,
            verificationAuthority: authority
        )
        let leaseController = AccountEffectGenerationLeaseController(
            initialGeneration: .init(rawValue: 7)
        )
        let community = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: communityManifest,
            communityAccess: access
        )
        var participants: [any AccountTransitionCleanupParticipant] = []
        for identity in participantIdentities {
            if identity == CommunityAccountTransitionCleanupParticipant.identity {
                participants.append(community)
            } else {
                participants.append(CommunityCoordinatorPeerParticipant(identity: identity))
            }
        }
        let coordinator = try AccountTransitionCoordinator(
            journal: journal,
            leaseController: leaseController,
            participants: participants,
            finalizer: CommunityCoordinatorFinalizer(),
            verificationAuthority: authority,
            clockMilliseconds: { 100 }
        )
        return CommunityCoordinatorHarness(
            coordinator: coordinator,
            request: AccountTransitionRequest(
                operationID: UUID(uuidString: "CCCCCCCC-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
                kind: .signOut,
                oldScopeDigest: oldScopeDigest,
                stagedCredentialPresent: false,
                createdAtMilliseconds: 1
            )
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("community-transition-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }

    private func completeEntries() -> [AccountCommunityCleanupEntryKind] {
        [
            .snapshots,
            .paginationRecovery,
            .rateLimitCooldowns,
            .searchState,
            .replyDrafts,
            .topicCreation,
            .editing,
            .pendingMutationLedger,
            .sessionClient,
            .activeRequests
        ]
    }

    private var rejectStaleDirty: (AccountTransitionParticipant) async throws -> Void {
        { participant in
            XCTFail("Ordinary Community cleanup must not publish a stale effect: \(participant)")
        }
    }
}

private struct CommunityCoordinatorHarness {
    let coordinator: AccountTransitionCoordinator
    let request: AccountTransitionRequest
}

private struct CommunityCoordinatorPeerParticipant: AccountTransitionCleanupParticipant {
    let transitionParticipant: AccountTransitionParticipant

    init(identity: AccountTransitionParticipant) {
        transitionParticipant = identity
    }

    func cleanAccountScope(
        _ context: AccountTransitionCleanupContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws {}

    func verifyAccountScopeIsClean(
        _ context: AccountTransitionCleanupContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> Bool { true }
}

private struct CommunityCoordinatorFinalizer: AccountTransitionFinalizing {
    func applyCredentialDisposition(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> AccountTransitionCredentialDisposition {
        context.kind == .signOut ? .absent : .present
    }

    func rebuildAccountScope(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws {}

    func verifyTerminalState(
        _ context: AccountTransitionFinalizationContext,
        recordDirty: (AccountTransitionParticipant) async throws -> Void
    ) async throws -> Bool { true }
}

private enum TestCommunityCleanupAccessError: Error {
    case removalFailed
    case readFailed
    case removalWithoutExactPreparation
}

private actor TestCommunityCleanupAccess: AccountCommunityCleanupAccess {
    enum PreparationBehavior: Sendable {
        case exact
        case ambiguous
        case mismatched(AccountCommunityCleanupPreparation)
        case exactButLost
    }

    private enum Operation: Equatable {
        case prepare(AccountCommunityPartitionIdentity)
        case readPreparation(AccountCommunityPartitionIdentity)
        case remove(AccountCommunityCleanupEntryKind, AccountCommunityPartitionIdentity)
        case readEntry(AccountCommunityCleanupEntryKind, AccountCommunityPartitionIdentity)
    }

    private struct EntryKey: Hashable {
        let entry: AccountCommunityCleanupEntryKind
        let partition: AccountCommunityPartitionIdentity
    }

    private let preparationBehavior: PreparationBehavior
    private let manifest: AccountCommunityCleanupManifest
    private var prepared: Set<AccountCommunityCleanupPreparation> = []
    private var states: [EntryKey: AccountCommunityCleanupEntryState]
    private let stateAfterRemoval: [AccountCommunityCleanupEntryKind: AccountCommunityCleanupEntryState]
    private var remainingRemovalFailure: AccountCommunityCleanupEntryKind?
    private let failReadFor: AccountCommunityCleanupEntryKind?
    private var preparationLog: [AccountCommunityCleanupPreparation] = []
    private var removalLog: [(AccountCommunityCleanupEntryKind, AccountCommunityPartitionIdentity)] = []
    private var operations: [Operation] = []
    private let unrelatedPartition: AccountCommunityPartitionIdentity?

    init(
        manifest: AccountCommunityCleanupManifest,
        unrelatedPartition: AccountCommunityPartitionIdentity? = nil,
        preparationBehavior: PreparationBehavior = .exact,
        failRemovalOnceFor: AccountCommunityCleanupEntryKind? = nil,
        stateAfterRemoval: [AccountCommunityCleanupEntryKind: AccountCommunityCleanupEntryState] = [:],
        failReadFor: AccountCommunityCleanupEntryKind? = nil
    ) {
        self.manifest = manifest
        self.unrelatedPartition = unrelatedPartition
        self.preparationBehavior = preparationBehavior
        remainingRemovalFailure = failRemovalOnceFor
        self.stateAfterRemoval = stateAfterRemoval
        self.failReadFor = failReadFor
        var initial: [EntryKey: AccountCommunityCleanupEntryState] = [:]
        for entry in manifest.entries {
            initial[EntryKey(entry: entry, partition: manifest.partition)] = .present
            if let unrelatedPartition {
                initial[EntryKey(entry: entry, partition: unrelatedPartition)] = .present
            }
        }
        states = initial
    }

    func prepareCommunityCleanup(
        _ preparation: AccountCommunityCleanupPreparation
    ) async throws -> AccountCommunityCleanupPreparationState {
        operations.append(.prepare(preparation.partition))
        preparationLog.append(preparation)
        switch preparationBehavior {
        case .exact:
            prepared.insert(preparation)
            return .prepared(preparation)
        case .ambiguous:
            return .ambiguous
        case .mismatched(let acknowledged):
            return .prepared(acknowledged)
        case .exactButLost:
            return .prepared(preparation)
        }
    }

    func communityCleanupPreparationState(
        for preparation: AccountCommunityCleanupPreparation
    ) async throws -> AccountCommunityCleanupPreparationState {
        operations.append(.readPreparation(preparation.partition))
        return prepared.contains(preparation) ? .prepared(preparation) : .ambiguous
    }

    func removeCommunityEntry(
        _ entry: AccountCommunityCleanupEntryKind,
        in partition: AccountCommunityPartitionIdentity,
        preparedBy preparation: AccountCommunityCleanupPreparation
    ) async throws {
        operations.append(.remove(entry, partition))
        removalLog.append((entry, partition))
        guard prepared.contains(preparation),
              preparation.partition == partition,
              preparation.entries.contains(entry) else {
            throw TestCommunityCleanupAccessError.removalWithoutExactPreparation
        }
        if remainingRemovalFailure == entry {
            remainingRemovalFailure = nil
            throw TestCommunityCleanupAccessError.removalFailed
        }
        states[EntryKey(entry: entry, partition: partition)] = stateAfterRemoval[entry] ?? .absent
    }

    func communityEntryState(
        _ entry: AccountCommunityCleanupEntryKind,
        in partition: AccountCommunityPartitionIdentity
    ) async throws -> AccountCommunityCleanupEntryState {
        operations.append(.readEntry(entry, partition))
        if failReadFor == entry {
            throw TestCommunityCleanupAccessError.readFailed
        }
        return states[EntryKey(entry: entry, partition: partition)] ?? .ambiguous
    }

    func accessCount() -> Int { operations.count }
    func preparations() -> [AccountCommunityCleanupPreparation] { preparationLog }
    func removedEntries() -> [AccountCommunityCleanupEntryKind] { removalLog.map(\.0) }
    func removedPartitions() -> [AccountCommunityPartitionIdentity] { removalLog.map(\.1) }

    func firstRemovalIndex() -> Int? {
        operations.firstIndex { operation in
            if case .remove = operation { return true }
            return false
        }
    }

    func unrelatedPartitionRemainsPresent() -> Bool {
        guard let unrelatedPartition else { return true }
        return manifest.entries.allSatisfy {
            states[EntryKey(entry: $0, partition: unrelatedPartition)] == .present
        }
    }
}
