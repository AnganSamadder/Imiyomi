import Foundation
import Darwin
import XCTest
@testable import WaniKaniCore

final class DurableAccountCommunityCleanupAccessTests: XCTestCase {
    func test_prepare_reconstructionReadsExactDurableMarkerWithoutContentOrCredentials() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let firstRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let storageRoot = storageRoot(under: directory)
        try seedEntries(manifest.entries, in: manifest.partition, under: storageRoot)
        let prepared = try await firstRuntime.prepareCommunityCleanup(preparation)
        XCTAssertEqual(prepared, .prepared(preparation))

        let reconstructedRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let reconstructedPreparation = try await reconstructedRuntime
            .communityCleanupPreparationState(for: preparation)
        XCTAssertEqual(reconstructedPreparation, .prepared(preparation))

        let markerURL = try DurableAccountCommunityCleanupAccess.preparationMarkerURL(
            for: manifest.partition,
            under: storageRoot
        )
        let marker = try Data(contentsOf: markerURL)
        let markerText = try XCTUnwrap(String(data: marker, encoding: .utf8))
        XCTAssertFalse(markerText.localizedCaseInsensitiveContains("token"))
        XCTAssertFalse(markerText.contains("community-content-must-not-enter-receipt"))
        XCTAssertEqual(try topLevelJSONKeys(in: marker), ["checksum", "payload", "version"])
    }

    func test_prepare_interruptedBeforeAtomicPublication_failsClosedThenRetries() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let fault = OneShotCommunityCleanupFault(boundary: .preparationPublication)
        let interruptedRuntime = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in try fault.inject(boundary) }
        )
        try seedEntries(
            manifest.entries,
            in: manifest.partition,
            under: storageRoot(under: directory)
        )

        do {
            _ = try await interruptedRuntime.prepareCommunityCleanup(preparation)
            XCTFail("Publication interruption must surface before cleanup is authorized.")
        } catch DurableAccountCommunityCleanupAccessError.injectedFailure {
            // The synchronized temporary file is not an authorization marker.
        }

        let reconstructedRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let interruptedPreparation = try await reconstructedRuntime
            .communityCleanupPreparationState(for: preparation)
        XCTAssertEqual(interruptedPreparation, .ambiguous)
        let preservedEntry = try await reconstructedRuntime.communityEntryState(
            manifest.entries[0],
            in: manifest.partition
        )
        XCTAssertEqual(preservedEntry, .present)

        let retriedPreparation = try await reconstructedRuntime
            .prepareCommunityCleanup(preparation)
        XCTAssertEqual(retriedPreparation, .prepared(preparation))
    }

    func test_prepare_interruptedBeforeDirectorySync_reconstructionMustRepairSyncAndReadback()
        async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let firstFault = OneShotCommunityCleanupFault(
            boundary: .preparationDirectorySynchronization
        )
        let firstRuntime = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in try firstFault.inject(boundary) }
        )
        do {
            _ = try await firstRuntime.prepareCommunityCleanup(preparation)
            XCTFail("The first directory-sync interruption must surface.")
        } catch DurableAccountCommunityCleanupAccessError.injectedFailure {}

        let verifierAfterFirstFailure = try makeAccess(
            trustedParent: directory,
            manifest: manifest
        )
        let firstVerifierState = try await verifierAfterFirstFailure
            .communityCleanupPreparationState(for: preparation)
        XCTAssertEqual(firstVerifierState, .ambiguous)
        let firstParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: verifierAfterFirstFailure
        )
        let firstParticipantVerified = try await firstParticipant.verifyAccountScopeIsClean(
            makeCleanupContext(for: manifest),
            recordDirty: { _ in }
        )
        XCTAssertFalse(firstParticipantVerified)

        let retryFault = OneShotCommunityCleanupFault(
            boundary: .preparationDirectorySynchronization
        )
        let reconstructedRuntime = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in try retryFault.inject(boundary) }
        )
        do {
            _ = try await reconstructedRuntime.prepareCommunityCleanup(preparation)
            XCTFail("Retry must repair directory synchronization before acknowledging the marker.")
        } catch DurableAccountCommunityCleanupAccessError.injectedFailure {}

        let verifierAfterRetryFailure = try makeAccess(
            trustedParent: directory,
            manifest: manifest
        )
        let retryVerifierState = try await verifierAfterRetryFailure
            .communityCleanupPreparationState(for: preparation)
        XCTAssertEqual(retryVerifierState, .ambiguous)

        let finalRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let repaired = try await finalRuntime.prepareCommunityCleanup(preparation)
        XCTAssertEqual(repaired, .prepared(preparation))
    }

    func test_remove_reconstructionResumesPartialCleanupAndPreservesUnrelatedPartition() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let unrelatedPartition = try AccountCommunityPartitionIdentity(
            oldScopeDigest: String(repeating: "b", count: 64),
            closedGeneration: .init(rawValue: 18)
        )
        let firstRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let storageRoot = storageRoot(under: directory)
        try seedEntries(manifest.entries, in: manifest.partition, under: storageRoot)
        try seedEntries(manifest.entries, in: unrelatedPartition, under: storageRoot)
        _ = try await firstRuntime.prepareCommunityCleanup(preparation)
        try await firstRuntime.removeCommunityEntry(
            manifest.entries[0],
            in: manifest.partition,
            preparedBy: preparation
        )

        let reconstructedRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        for entry in manifest.entries {
            try await reconstructedRuntime.removeCommunityEntry(
                entry,
                in: manifest.partition,
                preparedBy: preparation
            )
        }
        for entry in manifest.entries {
            let capturedState = try await reconstructedRuntime.communityEntryState(
                entry,
                in: manifest.partition
            )
            XCTAssertEqual(capturedState, .absent)
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: try DurableAccountCommunityCleanupAccess.entryURL(
                        for: entry,
                        in: unrelatedPartition,
                        under: storageRoot
                    ).path
                )
            )
        }
    }

    func test_remove_interruptedBeforeDirectorySync_absentRetryRepairsSyncAndReadback()
        async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let entry = manifest.entries[0]
        let preparedRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        try seedEntries(
            [entry],
            in: manifest.partition,
            under: storageRoot(under: directory)
        )
        _ = try await preparedRuntime.prepareCommunityCleanup(preparation)

        let firstFault = OneShotCommunityCleanupFault(
            boundary: .entryDirectorySynchronization(entry)
        )
        let firstRemovalRuntime = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in try firstFault.inject(boundary) }
        )
        do {
            try await firstRemovalRuntime.removeCommunityEntry(
                entry,
                in: manifest.partition,
                preparedBy: preparation
            )
            XCTFail("The first entry-directory sync interruption must surface.")
        } catch DurableAccountCommunityCleanupAccessError.injectedFailure {}

        let verifierAfterFirstFailure = try makeAccess(
            trustedParent: directory,
            manifest: manifest
        )
        let firstVerifierState = try await verifierAfterFirstFailure.communityEntryState(
            entry,
            in: manifest.partition
        )
        XCTAssertEqual(firstVerifierState, .ambiguous)
        let firstParticipant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: verifierAfterFirstFailure
        )
        let firstParticipantVerified = try await firstParticipant.verifyAccountScopeIsClean(
            makeCleanupContext(for: manifest),
            recordDirty: { _ in }
        )
        XCTAssertFalse(firstParticipantVerified)

        let retryFault = OneShotCommunityCleanupFault(
            boundary: .entryDirectorySynchronization(entry)
        )
        let reconstructedRuntime = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in try retryFault.inject(boundary) }
        )
        do {
            try await reconstructedRuntime.removeCommunityEntry(
                entry,
                in: manifest.partition,
                preparedBy: preparation
            )
            XCTFail("An absent retry must repair directory synchronization before success.")
        } catch DurableAccountCommunityCleanupAccessError.injectedFailure {}

        let verifierAfterRetryFailure = try makeAccess(
            trustedParent: directory,
            manifest: manifest
        )
        let retryVerifierState = try await verifierAfterRetryFailure.communityEntryState(
            entry,
            in: manifest.partition
        )
        XCTAssertEqual(retryVerifierState, .ambiguous)

        let finalRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        try await finalRuntime.removeCommunityEntry(
            entry,
            in: manifest.partition,
            preparedBy: preparation
        )
        let state = try await finalRuntime.communityEntryState(entry, in: manifest.partition)
        XCTAssertEqual(state, .absent)
    }

    func test_init_rejectsSymlinkAtEveryAppOwnedAncestor() throws {
        for linkedComponentIndex in 0 ..< 2 {
            let parent = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: parent) }
            let root = storageRoot(under: parent)
            let firstComponent = root.deletingLastPathComponent()
            let linkedComponent = linkedComponentIndex == 0 ? firstComponent : root
            if linkedComponentIndex == 1 {
                try FileManager.default.createDirectory(
                    at: firstComponent,
                    withIntermediateDirectories: false
                )
            }
            let externalTarget = parent.appendingPathComponent(
                "external-\(linkedComponentIndex)",
                isDirectory: true
            )
            try FileManager.default.createDirectory(
                at: externalTarget,
                withIntermediateDirectories: false
            )
            try FileManager.default.createSymbolicLink(
                at: linkedComponent,
                withDestinationURL: externalTarget
            )

            XCTAssertThrowsError(
                try makeAccess(trustedParent: parent, manifest: makeManifest())
            ) { error in
                XCTAssertEqual(
                    error as? DurableAccountCommunityCleanupAccessError,
                    .invalidFilesystemState
                )
            }
        }
    }

    func test_prepare_rejectsSymlinkPartitionWithoutTraversingIt() async throws {
        let parent = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let access = try makeAccess(trustedParent: parent, manifest: manifest)
        let storageRoot = storageRoot(under: parent)
        let partition = try DurableAccountCommunityCleanupAccess.partitionDirectoryURL(
            for: manifest.partition,
            under: storageRoot
        )
        let externalTarget = parent.appendingPathComponent(
            "external-partition",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: externalTarget,
            withIntermediateDirectories: false
        )
        try FileManager.default.createSymbolicLink(
            at: partition,
            withDestinationURL: externalTarget
        )

        do {
            _ = try await access.prepareCommunityCleanup(preparation)
            XCTFail("A symlink cannot become the captured cleanup partition.")
        } catch DurableAccountCommunityCleanupAccessError.invalidFilesystemState {}
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: externalTarget.path), [])
    }

    func test_rootPathReplacement_afterInitialization_staysBoundToOriginalDirectory()
        async throws {
        let parent = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let access = try makeAccess(trustedParent: parent, manifest: manifest)
        let root = storageRoot(under: parent)
        try seedEntries(manifest.entries, in: manifest.partition, under: root)
        let movedRoot = root.deletingLastPathComponent().appendingPathComponent(
            "original-community-state",
            isDirectory: true
        )
        try FileManager.default.moveItem(at: root, to: movedRoot)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        try seedEntries(manifest.entries, in: manifest.partition, under: root)

        _ = try await access.prepareCommunityCleanup(preparation)
        let entry = manifest.entries[0]
        try await access.removeCommunityEntry(
            entry,
            in: manifest.partition,
            preparedBy: preparation
        )

        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: try DurableAccountCommunityCleanupAccess.entryURL(
                    for: entry,
                    in: manifest.partition,
                    under: movedRoot
                ).path
            )
        )
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: try DurableAccountCommunityCleanupAccess.entryURL(
                    for: entry,
                    in: manifest.partition,
                    under: root
                ).path
            )
        )
    }

    func test_partitionPathReplacement_afterDescriptorAcquisition_doesNotTouchReplacement()
        async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let entry = manifest.entries[0]
        let prepared = try makeAccess(trustedParent: directory, manifest: manifest)
        let storageRoot = storageRoot(under: directory)
        try seedEntries([entry], in: manifest.partition, under: storageRoot)
        _ = try await prepared.prepareCommunityCleanup(preparation)
        let partitionURL = try DurableAccountCommunityCleanupAccess.partitionDirectoryURL(
            for: manifest.partition,
            under: storageRoot
        )
        let movedPartitionURL = storageRoot.appendingPathComponent(
            "original-partition",
            isDirectory: true
        )
        let replacement = OneShotCommunityCleanupReplacement {
            try FileManager.default.moveItem(at: partitionURL, to: movedPartitionURL)
            try FileManager.default.createDirectory(
                at: partitionURL,
                withIntermediateDirectories: false
            )
            let replacementEntry = try DurableAccountCommunityCleanupAccess.entryURL(
                for: entry,
                in: manifest.partition,
                under: storageRoot
            )
            try FileManager.default.createDirectory(
                at: replacementEntry,
                withIntermediateDirectories: false
            )
        }
        let access = try makeAccess(
            trustedParent: directory,
            manifest: manifest,
            faultInjector: { @Sendable boundary in
                guard boundary == .entryPartitionAcquired(entry) else { return }
                try replacement.run()
            }
        )

        try await access.removeCommunityEntry(
            entry,
            in: manifest.partition,
            preparedBy: preparation
        )

        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: movedPartitionURL.appendingPathComponent(
                    DurableAccountCommunityCleanupAccess.filename(for: entry),
                    isDirectory: true
                ).path
            )
        )
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: try DurableAccountCommunityCleanupAccess.entryURL(
                    for: entry,
                    in: manifest.partition,
                    under: storageRoot
                ).path
            )
        )
    }

    func test_verifier_partitionReplacedAcrossPublicCalls_staysBoundToOriginalState()
        async throws {
        let parent = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let storageRoot = storageRoot(under: parent)
        let prepared = try makeAccess(trustedParent: parent, manifest: manifest)
        try seedEntries(manifest.entries, in: manifest.partition, under: storageRoot)
        _ = try await prepared.prepareCommunityCleanup(preparation)

        let verifier = try makeAccess(trustedParent: parent, manifest: manifest)
        let preparationState = try await verifier.communityCleanupPreparationState(
            for: preparation
        )
        XCTAssertEqual(preparationState, .prepared(preparation))

        let partition = try DurableAccountCommunityCleanupAccess.partitionDirectoryURL(
            for: manifest.partition,
            under: storageRoot
        )
        let movedPartition = storageRoot.appendingPathComponent(
            "bound-original-partition",
            isDirectory: true
        )
        try FileManager.default.moveItem(at: partition, to: movedPartition)
        try FileManager.default.createDirectory(
            at: partition,
            withIntermediateDirectories: false
        )
        let replacementMarker = partition.appendingPathComponent(
            "cleanup-preparation.json",
            isDirectory: false
        )
        try FileManager.default.copyItem(
            at: movedPartition.appendingPathComponent(
                "cleanup-preparation.json",
                isDirectory: false
            ),
            to: replacementMarker
        )
        let replacementPreparationProof = try DurableAccountCommunityCleanupAccess
            .testingPreparationDurabilityURL(
                for: manifest.partition,
                under: storageRoot
            )
        try createHardLink(from: replacementMarker, to: replacementPreparationProof)
        for entry in manifest.entries {
            let absenceProof = try DurableAccountCommunityCleanupAccess
                .testingAbsenceDurabilityURL(
                    for: entry,
                    in: manifest.partition,
                    under: storageRoot
                )
            try createHardLink(from: replacementMarker, to: absenceProof)
        }

        let entry = manifest.entries[0]
        let stateAfterReplacement = try await verifier.communityEntryState(
            entry,
            in: manifest.partition
        )
        XCTAssertEqual(stateAfterReplacement, .present)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: movedPartition.appendingPathComponent(
                    DurableAccountCommunityCleanupAccess.filename(for: entry),
                    isDirectory: true
                ).path
            )
        )
        let participant = CommunityAccountTransitionCleanupParticipant(
            capturedManifest: manifest,
            communityAccess: verifier
        )
        let replacementVerified = try await participant.verifyAccountScopeIsClean(
            makeCleanupContext(for: manifest),
            recordDirty: { _ in }
        )
        XCTAssertFalse(replacementVerified)
    }

    func test_remove_rejectsMismatchedPartitionOrPreparation() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let access = try makeAccess(trustedParent: directory, manifest: manifest)
        try seedEntries(
            manifest.entries,
            in: manifest.partition,
            under: storageRoot(under: directory)
        )
        _ = try await access.prepareCommunityCleanup(preparation)
        let unrelatedPartition = try AccountCommunityPartitionIdentity(
            oldScopeDigest: String(repeating: "b", count: 64),
            closedGeneration: .init(rawValue: 18)
        )

        for attempt in [
            { try await access.removeCommunityEntry(
                manifest.entries[0],
                in: unrelatedPartition,
                preparedBy: preparation
            ) },
            { try await access.removeCommunityEntry(
                .snapshots,
                in: manifest.partition,
                preparedBy: AccountCommunityCleanupPreparation(
                    operationID: UUID(),
                    partition: manifest.partition,
                    entries: manifest.entries,
                    closedGeneration: manifest.partition.closedGeneration,
                    participantManifestFingerprint: preparation.participantManifestFingerprint
                )
            ) }
        ] {
            do {
                try await attempt()
                XCTFail("Only the exact captured partition and preparation may remove entries.")
            } catch DurableAccountCommunityCleanupAccessError.authorizationMismatch {
                // Expected fail-closed authorization rejection.
            }
        }

        let preservedState = try await access.communityEntryState(
            manifest.entries[0],
            in: manifest.partition
        )
        XCTAssertEqual(preservedState, .present)
    }

    func test_corruptOrNoncanonicalMarkerAndSymlinkEntry_failClosed() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = try makeManifest()
        let preparation = makePreparation(for: manifest)
        let access = try makeAccess(trustedParent: directory, manifest: manifest)
        let storageRoot = storageRoot(under: directory)
        try seedEntries(manifest.entries, in: manifest.partition, under: storageRoot)
        _ = try await access.prepareCommunityCleanup(preparation)
        let markerURL = try DurableAccountCommunityCleanupAccess.preparationMarkerURL(
            for: manifest.partition,
            under: storageRoot
        )
        try Data("{\"token\":\"must-not-be-accepted\"}".utf8).write(to: markerURL)

        let reconstructedRuntime = try makeAccess(trustedParent: directory, manifest: manifest)
        let corruptPreparation = try await reconstructedRuntime
            .communityCleanupPreparationState(for: preparation)
        XCTAssertEqual(corruptPreparation, .ambiguous)
        do {
            try await reconstructedRuntime.removeCommunityEntry(
                manifest.entries[0],
                in: manifest.partition,
                preparedBy: preparation
            )
            XCTFail("Corrupt preparation state must not authorize removal.")
        } catch DurableAccountCommunityCleanupAccessError.preparationAmbiguous {
            // Expected fail-closed corruption handling.
        }

        let entryURL = try DurableAccountCommunityCleanupAccess.entryURL(
            for: manifest.entries[0],
            in: manifest.partition,
            under: storageRoot
        )
        try FileManager.default.removeItem(at: entryURL)
        let externalTarget = directory.appendingPathComponent("external-target", isDirectory: true)
        try FileManager.default.createDirectory(at: externalTarget, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: entryURL, withDestinationURL: externalTarget)
        let symlinkState = try await reconstructedRuntime.communityEntryState(
            manifest.entries[0],
            in: manifest.partition
        )
        XCTAssertEqual(symlinkState, .ambiguous)
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalTarget.path))
    }

    private func makeManifest() throws -> AccountCommunityCleanupManifest {
        try AccountCommunityCleanupManifest(
            partition: AccountCommunityPartitionIdentity(
                oldScopeDigest: String(repeating: "a", count: 64),
                closedGeneration: .init(rawValue: 17)
            ),
            entries: Array(AccountCommunityCleanupEntryKind.allCases.reversed())
        )
    }

    private func makePreparation(
        for manifest: AccountCommunityCleanupManifest
    ) -> AccountCommunityCleanupPreparation {
        AccountCommunityCleanupPreparation(
            operationID: UUID(uuidString: "17000000-0000-0000-0000-000000000017")!,
            partition: manifest.partition,
            entries: manifest.entries,
            closedGeneration: manifest.partition.closedGeneration,
            participantManifestFingerprint:
                AccountTransitionParticipantIdentity.auditedCleanupManifestFingerprint
        )
    }

    private func makeCleanupContext(
        for manifest: AccountCommunityCleanupManifest
    ) -> AccountTransitionCleanupContext {
        AccountTransitionCleanupContext(
            operationID: UUID(uuidString: "17000000-0000-0000-0000-000000000017")!,
            kind: .signOut,
            oldScopeDigest: manifest.partition.oldScopeDigest,
            closedGeneration: manifest.partition.closedGeneration,
            participantManifestFingerprint:
                AccountTransitionParticipantIdentity.auditedCleanupManifestFingerprint
        )
    }

    private func seedEntries(
        _ entries: [AccountCommunityCleanupEntryKind],
        in partition: AccountCommunityPartitionIdentity,
        under directory: URL
    ) throws {
        for entry in entries {
            let entryURL = try DurableAccountCommunityCleanupAccess.entryURL(
                for: entry,
                in: partition,
                under: directory
            )
            try FileManager.default.createDirectory(
                at: entryURL,
                withIntermediateDirectories: true
            )
            try Data("community-content-must-not-enter-receipt".utf8).write(
                to: entryURL.appendingPathComponent("state.bin")
            )
        }
    }

    private func makeAccess(
        trustedParent: URL,
        manifest: AccountCommunityCleanupManifest,
        faultInjector: @escaping DurableAccountCommunityCleanupFaultInjector = { _ in }
    ) throws -> DurableAccountCommunityCleanupAccess {
        let descriptor = Darwin.open(
            trustedParent.path,
            O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        )
        guard descriptor >= 0 else {
            throw DurableAccountCommunityCleanupAccessError.invalidRootDirectory
        }
        defer { Darwin.close(descriptor) }
        return try DurableAccountCommunityCleanupAccess(
            testingTrustedParentDescriptor: descriptor,
            capturedManifest: manifest,
            faultInjector: faultInjector
        )
    }

    private func storageRoot(under trustedParent: URL) -> URL {
        DurableAccountCommunityCleanupAccess.testingStorageRootURL(
            under: trustedParent
        )
    }

    private func createHardLink(from source: URL, to destination: URL) throws {
        guard Darwin.link(source.path, destination.path) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let unresolvedDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("community-cleanup-access-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: unresolvedDirectory,
            withIntermediateDirectories: true
        )
        guard let canonicalPath = Darwin.realpath(unresolvedDirectory.path, nil) else {
            throw DurableAccountCommunityCleanupAccessError.invalidRootDirectory
        }
        defer { Darwin.free(canonicalPath) }
        return URL(fileURLWithPath: String(cString: canonicalPath), isDirectory: true)
    }

    private func topLevelJSONKeys(in data: Data) throws -> Set<String> {
        let object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        return Set(object.keys)
    }
}

private final class OneShotCommunityCleanupFault: @unchecked Sendable {
    private let lock = NSLock()
    private let boundary: DurableAccountCommunityCleanupBoundary
    private var pending = true

    init(boundary: DurableAccountCommunityCleanupBoundary) {
        self.boundary = boundary
    }

    func inject(_ observed: DurableAccountCommunityCleanupBoundary) throws {
        lock.lock()
        defer { lock.unlock() }
        guard pending, observed == boundary else { return }
        pending = false
        throw DurableAccountCommunityCleanupAccessError.injectedFailure
    }
}

private final class OneShotCommunityCleanupReplacement: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = true
    private let operation: () throws -> Void

    init(operation: @escaping () throws -> Void) {
        self.operation = operation
    }

    func run() throws {
        lock.lock()
        defer { lock.unlock() }
        guard pending else { return }
        pending = false
        try operation()
    }
}
