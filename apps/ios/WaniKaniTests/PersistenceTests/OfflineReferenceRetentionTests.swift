import XCTest
@testable import WaniKaniCore

final class OfflineReferenceRetentionTests: XCTestCase {
    func test_publicationRetainsCurrentAndPreviousPayloadsWhileHeldReaderKeepsPinnedData() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReferenceRetention-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-retention-token")
        let base = User.mock()
        let user = User(id: base.id, username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: false, type: .free, maxLevelGranted: 3), preferences: base.preferences)
        var receipts: [OfflineReferenceReceipt] = []
        var held: OfflineReferenceReader?
        let preserved = directory.appendingPathComponent("owner-note.txt")
        for index in 1...4 {
            let attempt = try store.authority.begin(credentialScope: scope)
            try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
            try store.authority.completeResetScan([], attempt: attempt)
            let receipt = try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt),
                subjects: [syncTestSubject(meaning: "Generation \(index)")], sourceStartedAt: now, completedAt: now)
            receipts.append(receipt)
            if index == 1 {
                held = try await store.open(credentialScope: scope,
                    userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
                try Data("preserve unrelated entry".utf8).write(to: preserved)
            }
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".reference.json") }.sorted()
        XCTAssertEqual(files, receipts.suffix(2).map(\.filename).sorted())
        XCTAssertEqual(try String(contentsOf: preserved, encoding: .utf8), "preserve unrelated entry")
        let pinned = try await held?.subject(id: 2, at: now)
        XCTAssertEqual(pinned?.primaryMeaning, "Generation 1")
        let current = try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        let latest = try await current.subject(id: 2, at: now)
        XCTAssertEqual(latest?.primaryMeaning, "Generation 4")
    }
}
