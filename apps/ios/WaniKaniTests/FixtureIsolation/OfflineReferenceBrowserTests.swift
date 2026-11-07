import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct OfflineReferenceBrowserTests {
    @Test
    func submittedSearchAndBackUseOnlyThePinnedLocalGeneration() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        var reads = 0
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reads += 1; return reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        let search = try #require(model.search)
        search.updateQuery("ground")
        #expect(search.results.isEmpty)
        #expect(reads == 1)
        await model.submit()
        #expect(search.results.map(\.id) == [2])
        await model.select(id: 2)
        #expect(model.path == [2])
        #expect(model.snapshot(id: 2)?.primaryMeaning == "Ground")
        model.path = []
        model.pathDidChange()
        #expect(search.query == "ground")
        #expect(search.results.map(\.id) == [2])
        #expect(fixture.navigation.state?.presentedSubject == nil)
        #expect(reads == 1)
    }

    @Test
    func revalidationClearsDisplayedDefinitionsAfterAuthorityRevocation() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        await model.select(id: 2)
        try fixture.store.authority.revoke()
        await model.revalidate()
        guard case .unavailable = model.state else { Issue.record("Revoked reference stayed visible"); return }
        #expect(model.receipt == nil)
        #expect(model.search == nil)
        #expect(model.path.isEmpty)
        #expect(model.snapshot(id: 2) == nil)
    }
}

@MainActor
private struct BrowserFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Browser-\(UUID().uuidString)")
    let navigation = SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
    let store: OfflineReferenceStore
    init() throws { store = OfflineReferenceStore(directory: directory) }
    func dispose() { try? FileManager.default.removeItem(at: directory) }
    func publish() async throws -> OfflineReferenceReader {
        let now = Date()
        let scope = OfflineReferenceIdentity.digest("synthetic-browser-token")
        let base = User.mock()
        let user = User(id: base.id, username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: false, type: .free, maxLevelGranted: 3), preferences: base.preferences)
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let source = SubjectData(id: 2, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(RadicalData(createdAt: now, level: 1, slug: "ground", documentURL: "", characters: "一",
                characterImages: [], meanings: [Meaning(meaning: "Ground", primary: true, acceptedAnswer: true)],
                auxiliaryMeanings: [], amalgamationSubjectIDs: [], meaningMnemonic: "Synthetic", lessonPosition: 1,
                spacedRepetitionSystemID: 1)))
        try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: [source], sourceStartedAt: now, completedAt: now)
        return try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: Date())
    }
}
