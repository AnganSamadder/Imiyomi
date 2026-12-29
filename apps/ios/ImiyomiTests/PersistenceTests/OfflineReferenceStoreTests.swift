import XCTest

@testable import WaniKaniCore

final class OfflineReferenceStoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var scope: String { OfflineReferenceIdentity.digest("synthetic-token-a") }
    private var userHash: String { OfflineReferenceIdentity.digest("synthetic-user-a") }

    func test_earlierObservedExpiryRevokesOldAndHeldReferenceBeforeLaterFailure() async throws {
        for priorExpiry in [nil, now.addingTimeInterval(120)] {
            let directory = temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let store = OfflineReferenceStore(directory: directory)
            _ = try await publish(store, user: user(expiresAt: priorExpiry))
            let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
            let attempt = try store.authority.begin(credentialScope: scope)
            let restricted = user(expiresAt: now.addingTimeInterval(60))
            try store.authority.observeAccess(
                OfflineReferenceAccess(user: restricted, observedAt: now), attempt: attempt)
            try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
            let reconstructed = OfflineReferenceStore(directory: directory)
            XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
            await expectFailure { try await held.subject(id: 1, at: self.now.addingTimeInterval(61)) }
        }
    }

    func test_firstOrdinaryAuthorityFailureRetainsOnlyLegacyPreviewUntilAccessIsObserved() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        XCTAssertTrue(store.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        let attempt = try store.authority.begin(credentialScope: scope)
        XCTAssertFalse(store.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
        let reconstructed = OfflineReferenceStore(directory: directory)
        XCTAssertTrue(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        await expectFailure(.unavailable) { try await reconstructed.open(
            credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
        ) }
        let observed = try prepare(reconstructed)
        try reconstructed.authority.finishFailure(observed, allowPrevious: true, at: now)
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
    }

    func test_missingGenerationRefusesPreciselyWithoutCreatingAStore() async {
        let directory = temporaryDirectory()
        let store = OfflineReferenceStore(directory: directory)
        await expectFailure(.unavailable) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func test_completedGenerationIsImmutableAndOrdinaryFailureRetainsItsDate() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let first = try await publish(store, subjects: [subject(1, meaning: "First")])
        let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let second = try await publish(store, subjects: [subject(1, meaning: "Second")])
        XCTAssertNotEqual(first.generationID, second.generationID)
        let old = try await held.subject(id: 1, at: now)
        XCTAssertEqual(old?.primaryMeaning, "First")
        let reader = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let current = try await reader.subject(id: 1, at: now)
        XCTAssertEqual(current?.primaryMeaning, "Second")
        let originalBytes = try Data(contentsOf: directory.appendingPathComponent(second.filename))
        let attempt = try prepare(store)
        try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
        let reopened = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        XCTAssertEqual(reopened.receipt, second)
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(second.filename)), originalBytes)
    }

    func test_interruptedAuthorityCheckRefusesAcrossReconstruction() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let first = try await publish(store)
        _ = try store.authority.begin(credentialScope: scope)
        let reconstructed = OfflineReferenceStore(
            files: LocalOfflineReferenceFiles(directory: directory), processIdentity: UUID()
        )
        await expectFailure(.busy) {
            try await reconstructed.open(credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now)
        }
        let recovery = try prepare(reconstructed)
        try reconstructed.authority.finishFailure(recovery, allowPrevious: true, at: now)
        await expectFailure {
            try await reconstructed.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent(first.filename).path))
    }

    func test_confirmedResetDeniesOldPointerAndHeldReaderEvenAfterPointerRollback() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let first = try await publish(store)
        let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let oldPointer = try Data(contentsOf: directory.appendingPathComponent("authority-v1.json"))
        let attempt = try prepare(store)
        let reset = AccountReset(
            id: 10, object: "reset",
            data: .init(
                createdAt: now, originalLevel: 10, targetLevel: 10, confirmedAt: now
            ))
        try store.authority.observeResetPage([reset], attempt: attempt)
        try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
        await expectFailure { try await held.subject(id: 1, at: self.now) }
        try oldPointer.write(to: directory.appendingPathComponent("authority-v1.json"), options: .atomic)
        await expectFailure(.accessDenied) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent(first.filename).path))
    }

    func test_wrongAccountRestrictionAndFailedDenialWriteNeverReuseOldContent() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let faults = ReferenceFaultFiles(directory: directory)
        let store = OfflineReferenceStore(files: faults)
        _ = try await publish(store)
        await expectFailure(.accountChanged) {
            try await store.open(
                credentialScope: OfflineReferenceIdentity.digest("other-token"), userIdentityHash: self.userHash,
                at: self.now
            )
        }
        await expectFailure(.accountChanged) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: OfflineReferenceIdentity.digest("other-user"),
                at: self.now
            )
        }
        let attempt = try prepare(store)
        faults.failNextWrite(containing: ".revoked")
        XCTAssertThrowsError(
            try store.authority.observeAccess(
                OfflineReferenceAccess(user: user(maximumLevel: 2), observedAt: now), attempt: attempt
            ))
        let reconstructed = OfflineReferenceStore(files: faults, processIdentity: UUID())
        await expectFailure(.busy) {
            try await reconstructed.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
    }

    func test_failedPublicationLeavesMarkerAndFailedCleanupCannotExposeOldPermit() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let faults = ReferenceFaultFiles(directory: directory)
        let store = OfflineReferenceStore(files: faults)
        let first = try await publish(store)
        let attempt = try prepare(store)
        let evidence = try store.authority.evidence(for: attempt)
        faults.failNextWrite(containing: "authority-v1.json")
        await expectFailure {
            try await store.publish(
                attempt: attempt, evidence: evidence, subjects: [self.subject(1, meaning: "Partial")],
                sourceStartedAt: self.now, completedAt: self.now
            )
        }
        await expectFailure(.busy) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
        let reader = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        XCTAssertEqual(reader.receipt, first)
        faults.failNextWrite(containing: ".revoked")
        XCTAssertThrowsError(try store.authority.revoke())
        let reconstructed = OfflineReferenceStore(files: faults, processIdentity: UUID())
        await expectFailure(.busy) {
            try await reconstructed.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
    }

    func test_unknownVersionCorruptGenerationAndSymlinkRefuseWithoutFallback() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let receipt = try await publish(store)
        let content = directory.appendingPathComponent(receipt.filename)
        try Data("corrupt definition bytes".utf8).write(to: content)
        await expectFailure(.corrupt) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        let future = Data("{\"version\":99}".utf8)
        let authority = directory.appendingPathComponent("authority-v1.json")
        try future.write(to: authority)
        XCTAssertThrowsError(try store.authority.begin(credentialScope: scope)) {
            XCTAssertEqual($0 as? OfflineReferenceError, .unsupportedVersion)
        }
        XCTAssertEqual(try Data(contentsOf: authority), future)
        try FileManager.default.removeItem(at: authority)
        try FileManager.default.createSymbolicLink(at: authority, withDestinationURL: content)
        await expectFailure(.corrupt) {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
        XCTAssertEqual(try Data(contentsOf: content), Data("corrupt definition bytes".utf8))
    }

    func test_expiryClockRollbackFilteringAndMissingAssetsAreExplicit() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let receipt = try await publish(store, subjects: [subject(1), subject(2, level: 4), subject(3, hidden: true)])
        XCTAssertEqual(receipt.downloadedSubjectCount, 1)
        XCTAssertEqual(receipt.sourceSubjectCount, 3)
        let reader = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let value = try await reader.subject(id: 1, at: now)
        XCTAssertTrue(value?.characterImages.isEmpty == true)
        XCTAssertTrue(value?.pronunciationAudios.isEmpty == true)
        XCTAssertNil(value?.documentURL)
        XCTAssertNil(value?.catalogState)
        let inaccessible = try await reader.subject(id: 2, at: now)
        XCTAssertNil(inaccessible)
        await expectFailure(.clockChanged) { try await reader.subject(id: 1, at: self.now.addingTimeInterval(-1)) }
        _ = try await publish(store, user: user(maximumLevel: 60, expiresAt: now.addingTimeInterval(60)))
        let premium = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        await expectFailure(.expired) { try await premium.subject(id: 1, at: self.now.addingTimeInterval(60)) }
    }

}

extension OfflineReferenceStoreTests {
    func test_legacyMigrationCannotOutliveNewAuthorityOrCleanup() throws {
        for change in ["access", "reset", "cleanup", "replacement", "interruption", "corrupt", "future"] {
            let directory = temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let store = OfflineReferenceStore(directory: directory)
            let first = try store.authority.begin(credentialScope: scope)
            try store.authority.finishFailure(first, allowPrevious: true, at: now)
            XCTAssertTrue(store.authority.permitsLegacyPreview(credentialScope: scope, at: now), change)
            switch change {
            case "access":
                let attempt = try store.authority.begin(credentialScope: scope)
                try store.authority.observeAccess(
                    OfflineReferenceAccess(user: user(), observedAt: now), attempt: attempt)
                try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
            case "reset":
                let attempt = try store.authority.begin(credentialScope: scope)
                let reset = AccountReset(id: 1, object: "reset", data: .init(
                    createdAt: now, originalLevel: 10, targetLevel: 10, confirmedAt: now))
                try store.authority.observeResetPage([reset], attempt: attempt)
                try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
            case "cleanup": try store.authority.revoke()
            case "replacement":
                let attempt = try store.authority.begin(credentialScope: OfflineReferenceIdentity.digest("replacement"))
                try store.authority.finishFailure(attempt, allowPrevious: true, at: now)
            case "interruption": _ = try store.authority.begin(credentialScope: scope)
            default:
                let bytes = change == "corrupt" ? Data([0, 255]) : Data("{\"version\":99}".utf8)
                try bytes.write(to: directory.appendingPathComponent("authority-v1.json"), options: .atomic)
            }
            let reconstructed = OfflineReferenceStore(directory: directory)
            XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now), change)
        }
    }

    func test_cleanupBeforeFirstReferenceAttemptDurablyClosesLegacyMigration() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        try store.authority.revoke()
        let reconstructed = OfflineReferenceStore(directory: directory)
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        let attempt = try reconstructed.authority.begin(credentialScope: scope)
        try reconstructed.authority.finishFailure(attempt, allowPrevious: true, at: now)
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
    }

    func test_overlappingAttemptAndChangedPostflightEvidenceCannotPublish() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let attempt = try prepare(store)
        let evidence = try store.authority.evidence(for: attempt)
        XCTAssertThrowsError(try store.authority.begin(credentialScope: scope)) {
            XCTAssertEqual($0 as? OfflineReferenceError, .busy)
        }
        let prepared = try await store.preparePublication(
            attempt: attempt, evidence: evidence, subjects: [subject(1)],
            sourceStartedAt: now, completedAt: now
        )
        try store.authority.observeAccess(
            OfflineReferenceAccess(user: user(maximumLevel: 2), observedAt: now), attempt: attempt)
        await expectFailure(.evidenceChanged) { try await store.publish(prepared) }
        await expectFailure(.evidenceChanged) {
            try await store.publish(
                attempt: attempt, evidence: evidence, subjects: [self.subject(1)],
                sourceStartedAt: self.now, completedAt: self.now
            )
        }
        XCTAssertFalse(store.authority.permitsLegacyPreview(credentialScope: scope, at: now))
    }

    func test_clockRollbackCannotResetThePublicationFloorAfterRevocation() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        _ = try await publish(store)
        try store.authority.revoke()
        let attempt = try prepare(store)
        let evidence = try store.authority.evidence(for: attempt)
        await expectFailure(.clockChanged) {
            try await store.publish(
                attempt: attempt, evidence: evidence, subjects: [self.subject(1)],
                sourceStartedAt: self.now.addingTimeInterval(-11), completedAt: self.now.addingTimeInterval(-10)
            )
        }
    }

    func test_corruptAuthorityCanBeRevokedWithoutRestoringAnOlderPointer() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        _ = try await publish(store)
        let pointer = directory.appendingPathComponent("authority-v1.json")
        let original = try Data(contentsOf: pointer)
        let corrupt = Data("corrupt authority".utf8)
        try corrupt.write(to: pointer)
        XCTAssertNoThrow(try store.authority.revoke(), "Corrupt reference metadata must not trap local sign-out")
        XCTAssertEqual(try Data(contentsOf: pointer), corrupt, "Preserve unreadable evidence")
        _ = try await publish(store)
        try original.write(to: pointer, options: .atomic)
        await expectFailure {
            try await store.open(
                credentialScope: self.scope, userIdentityHash: self.userHash, at: self.now
            )
        }
    }

    func test_pagingPinsHeldGenerationAndRefusesForeignReaderOrRevokedAuthority() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        _ = try await publish(store, subjects: (1...620).map { subject($0) })
        let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let first = try await held.searchPage(query: "Ground", at: now)
        let next = try XCTUnwrap(first.pageInfo?.next)
        // Pinned pages survive content edits and additions while every old
        // ID is still authorized. Removing an ID retires the old reader.
        _ = try await publish(store, subjects: (1...621).map { subject($0, meaning: "Updated") })
        let second = try await held.searchPage(query: "Ground", after: next, at: now)
        XCTAssertEqual(second.pageInfo?.offset, 100)
        XCTAssertEqual(second.subjects.map(\.id), Array(101...200))
        XCTAssertEqual(second.subjects.first?.primaryMeaning, "Ground")
        let fresh = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let updated = try await fresh.searchPage(query: "Ground", at: now)
        XCTAssertEqual(updated.subjects.first?.primaryMeaning, "Updated")
        do {
            _ = try await fresh.searchPage(query: "Ground", after: next, at: now)
            XCTFail("An old reader's cursor cannot navigate a newer publication.")
        } catch { XCTAssertEqual(error as? SubjectSearchPageError, .invalidCursor) }
        try store.authority.revoke()
        await expectFailure { try await held.searchPage(query: "Ground", after: next, at: self.now) }
    }

    func test_pageContinuationRefusesExpiredAccessAndClockRollback() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        _ = try await publish(store, subjects: (1...120).map { subject($0) },
            user: user(maximumLevel: 60, expiresAt: now.addingTimeInterval(60)))
        let reader = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let first = try await reader.searchPage(query: "Ground", at: now)
        let next = try XCTUnwrap(first.pageInfo?.next)
        await expectFailure(.clockChanged) {
            try await reader.searchPage(query: "Ground", after: next, at: self.now.addingTimeInterval(-1))
        }
        await expectFailure(.expired) {
            try await reader.searchPage(query: "Ground", after: next, at: self.now.addingTimeInterval(60))
        }
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("OfflineReferenceTests-\(UUID().uuidString)")
    }

    private func user(maximumLevel: Int = 3, expiresAt: Date? = nil) -> User {
        let value = User.mock(id: "synthetic-user-a")
        return User(
            id: value.id, username: "synthetic", level: 10, profileURL: "", startedAt: now,
            subscription: Subscription(
                active: expiresAt != nil, type: expiresAt == nil ? .free : .recurring,
                maxLevelGranted: maximumLevel, periodEndsAt: expiresAt), preferences: value.preferences)
    }

    private func subject(_ id: Int, level: Int = 1, meaning: String = "Ground", hidden: Bool = false) -> SubjectData {
        SubjectData(
            id: id, object: "radical", url: "https://api.wanikani.com/v2/subjects/\(id)", dataUpdatedAt: now,
            data: .radical(
                RadicalData(
                    createdAt: now, level: level, slug: "ground-\(id)", hiddenAt: hidden ? now : nil,
                    documentURL: "https://www.wanikani.com/radicals/ground", characters: "一", characterImages: [],
                    meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)], auxiliaryMeanings: [],
                    amalgamationSubjectIDs: [], meaningMnemonic: "Synthetic mnemonic", lessonPosition: id,
                    spacedRepetitionSystemID: 1)))
    }

    private func prepare(_ store: OfflineReferenceStore, user: User? = nil) throws -> OfflineReferenceAttempt {
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(
            OfflineReferenceAccess(user: user ?? self.user(), observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        return attempt
    }

    @discardableResult
    private func publish(_ store: OfflineReferenceStore, subjects: [SubjectData]? = nil, user: User? = nil)
        async throws -> OfflineReferenceReceipt {
        let attempt = try prepare(store, user: user)
        return try await store.publish(
            attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: subjects ?? [subject(1)], sourceStartedAt: now.addingTimeInterval(-1), completedAt: now)
    }

    private func expectFailure<T>(
        _ expected: OfflineReferenceError? = nil, operation: () async throws -> T,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await operation()
            XCTFail("Expected refusal", file: file, line: line)
        } catch {
            if let expected { XCTAssertEqual(error as? OfflineReferenceError, expected, file: file, line: line) }
        }
    }
}
