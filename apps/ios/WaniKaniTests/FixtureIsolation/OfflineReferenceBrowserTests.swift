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
    func actualRootFixtureOpensTheRegisteredLocalReferenceFactory() async throws {
        let runID = "reference-root-\(UUID().uuidString)"
        let runtime = RootAppRuntime.make(arguments: ["WaniKani", "-UITesting", "-FixtureAccount",
            "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
            "-FixtureCachedManifestState", "fresh", "-FixtureOfflineReference", "available"],
            environment: ["WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                          "WANIKANI_UI_TEST_RUN_ID": runID])
        defer { runtime.disposeFixtureState() }
        let reader = try await runtime.offlineReferenceBrowserAccess.open()
        let results = try await reader.search(query: "Image Fixture", locale: Locale(identifier: "en_US_POSIX"), at: Date())
        #expect(results.subjects.map(\.id) == [9_900_001])
        let image = try await reader.subject(id: 9_900_001, at: Date())
        #expect(image?.characters == nil)
        #expect(image?.primaryMeaning == "Image Fixture")
        #expect(runtime.isFixture)
        let token = try #require(runtime.authentication.apiToken)
        #expect(reader.receipt.credentialScope == OfflineReferenceIdentity.digest(token))
    }

    @Test
    func offlineDraftIsSeparateFromOnlineCooldownAndOtherAccounts() throws {
        let suite = "OfflineRecovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let online = SubjectSearchRecoverySnapshot(query: "room", submittedQuery: "room",
            failure: .rateLimited(retryAfter: 60), retryAt: Date().addingTimeInterval(60))
        let original = try JSONEncoder().encode(online)
        defaults.set(original, forKey: "online.A")
        let store = OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.A", registry: "queries",
            priorQueryKey: "online.A")
        #expect(store.load()?.query == "room")
        let local = OfflineReferenceBrowserRecovery(query: "ground", submittedQuery: "ground", selectedSubjectID: 2)
        #expect(store.save(local))
        #expect(store.load() == local)
        #expect(defaults.data(forKey: "online.A") == original)
        #expect(defaults.stringArray(forKey: "queries") == ["offline.A"])
        #expect(OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.B", registry: "queries").load() == nil)
    }

    @Test
    func unknownAndCorruptRecoveryCannotBeRewrittenByAQuerySave() throws {
        let suite = "OfflineRecovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let future = Data("{\"version\":99,\"query\":\"future\",\"submittedQuery\":\"future\"}".utf8)
        let values: [Any] = [future, Data([0, 255]), "unreadable raw value", Data(repeating: 32, count: 40_000)]
        for raw in values {
            defaults.set(raw, forKey: "offline.A")
            let store = OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.A", registry: "queries")
            #expect(store.load() == nil)
            #expect(!store.save(OfflineReferenceBrowserRecovery(query: "new", submittedQuery: "new", selectedSubjectID: nil)))
            if let bytes = raw as? Data { #expect(defaults.data(forKey: "offline.A") == bytes) }
            else { #expect(defaults.string(forKey: "offline.A") == raw as? String) }
            #expect(defaults.object(forKey: "queries") == nil)
        }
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
