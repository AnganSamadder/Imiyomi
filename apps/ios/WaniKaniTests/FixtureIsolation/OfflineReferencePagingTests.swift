import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct OfflineReferencePagingTests {
    @Test(arguments: ["pending", "revoked", "expired", "account"])
    func heldPageCannotPublishAfterAdmissionChanges(_ reason: String) async throws {
        let fixture = PagingReferenceFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let held = HeldReferencePage(reader)
        var pending = false
        var revision = 0
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { held }, validate: { receipt in
                if pending { throw OfflineReferenceError.pendingMutations }
                if let receipt { try fixture.store.authority.validate(receipt, at: fixture.clock.read()) }
            }), accountScope: { "synthetic-paging-scope" }, accountRevision: { revision },
            navigation: fixture.navigation, now: fixture.clock.read)
        defer { model.suspend() }
        await model.open()
        let search = try #require(model.search)
        search.updateQuery("Fixture")
        await model.submit()
        #expect(search.results.count == 100)
        let task = Task { await search.loadNextPage() }
        try await held.waitUntilHeld()
        switch reason {
        case "pending": pending = true
        case "revoked": try fixture.store.authority.revoke()
        case "expired": fixture.clock.set(fixture.now.addingTimeInterval(60))
        default: revision += 1
        }
        await held.release()
        await task.value
        #expect(model.search == nil)
        #expect(model.receipt == nil)
        #expect(model.path.isEmpty)
        #expect(search.pageInfo?.offset == 0)
    }

    @Test
    func sameEpochPublicationKeepsHeldPagesAndDefinitionBackCoherent() async throws {
        let fixture = PagingReferenceFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { receipt in
                if let receipt { try fixture.store.authority.validate(receipt, at: fixture.clock.read()) }
            }), accountScope: { "synthetic-paging-scope" }, accountRevision: { 0 },
            navigation: fixture.navigation, now: fixture.clock.read)
        defer { model.suspend() }
        await model.open()
        let search = try #require(model.search)
        search.updateQuery("Fixture")
        await model.submit()
        let receipt = try #require(model.receipt)
        let newer = try await fixture.publish()
        #expect(newer.receipt.generationID != receipt.generationID)
        for _ in 0..<5 { await search.loadNextPage() }
        #expect(search.results.count == 100)
        #expect(search.results.first?.id == 9_180)
        #expect(search.pageInfo?.offset == 500)
        #expect(model.receipt == receipt)
        await model.select(id: 9_180)
        #expect(model.snapshot(id: 9_180)?.primaryMeaning == "Fixture 9180")
        model.path = []
        model.pathDidChange()
        #expect(search.pageInfo?.offset == 500)
        #expect(search.results.first?.id == 9_180)
    }
}

@MainActor
private struct PagingReferenceFixture {
    let now: Date
    let clock: BrowserClock
    let directory: URL
    let store: OfflineReferenceStore
    let navigation = SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
    init() {
        let instant = Date()
        now = instant
        clock = BrowserClock(instant)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("PagingReference-\(UUID().uuidString)")
        directory = path
        store = OfflineReferenceStore(directory: path)
    }
    func dispose() { try? FileManager.default.removeItem(at: directory) }
    func publish() async throws -> OfflineReferenceReader {
        let scope = OfflineReferenceIdentity.digest("synthetic-paging-token")
        let base = User.mock()
        let user = User(id: "synthetic-paging-user", username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: true, type: .recurring, maxLevelGranted: 60,
                periodEndsAt: now.addingTimeInterval(60)), preferences: base.preferences)
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let subjects = HermeticHighWorkloadSubjectCatalog.subjects
            + HermeticHighWorkloadSubjectCatalog.lessonSubjects + HermeticHighWorkloadSubjectCatalog.referenceSubjects
        try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: FixtureOfflineReferenceSubjects.values(subjects, now: now),
            sourceStartedAt: now, completedAt: now)
        return try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
    }
}

private actor HeldReferencePage: OfflineReferenceReading {
    nonisolated let receipt: OfflineReferenceReceipt
    private let base: OfflineReferenceReader
    private var held: CheckedContinuation<Void, Never>?
    init(_ base: OfflineReferenceReader) { self.base = base; receipt = base.receipt }
    func validateAccess(at now: Date) async throws { try await base.validateAccess(at: now) }
    func subject(id: Int, at now: Date) async throws -> SubjectSnapshot? { try await base.subject(id: id, at: now) }
    func subjects(ids: [Int], at now: Date) async throws -> [SubjectSnapshot] {
        try await base.subjects(ids: ids, at: now)
    }
    func search(query: String, locale: Locale, at now: Date) async throws -> SubjectSearchResults {
        try await base.search(query: query, locale: locale, at: now)
    }
    func searchPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                    after cursor: SubjectSearchCursor?, at now: Date) async throws -> SubjectSearchResults {
        let result = try await base.searchPage(query: query, filter: filter, locale: locale, after: cursor, at: now)
        if cursor != nil { await withCheckedContinuation { held = $0 } }
        return result // The wrapper must recheck access even after a completed local read.
    }
    func waitUntilHeld() async throws {
        for _ in 0..<1_000 {
            if held != nil { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw URLError(.timedOut)
    }
    func release() { held?.resume(); held = nil }
}
