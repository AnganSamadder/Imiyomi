import Foundation
import Combine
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
        let isolation = try #require(runtime.fixtureIsolation)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
        #expect(runtime.authentication.logout() == .signedOut)
        do {
            _ = try await reader.subject(id: 9_900_001, at: Date())
            Issue.record("Root account cleanup left its old reader admitted")
        } catch { #expect(error as? OfflineReferenceError == .unavailable) }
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
    func restoredDraftRetainsSubmittedResultsAndSelectedSubject() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let recovery = OfflineReferenceBrowserRecovery(query: "cliff draft", submittedQuery: "ground", selectedSubjectID: 2)
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }, loadRecovery: { recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        #expect(model.search?.query == "cliff draft")
        #expect(model.search?.submittedQuery == "ground")
        #expect(model.search?.results.map(\.id) == [2])
        #expect(model.path == [2])
        model.suspend()
        await model.open()
        #expect(model.search?.query == "cliff draft")
        #expect(model.search?.results.map(\.id) == [2])
        #expect(model.path == [2])
    }

    @Test
    func relatedLookupUsesOnlySavedDefinitionsAndBackKeepsTheSearchOwner() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        model.search?.updateQuery("ground")
        await model.submit()
        await model.select(id: 2)
        #expect(Set(model.relatedSnapshots.keys) == [3])
        await model.select(id: 3)
        #expect(model.path == [2, 3])
        model.path.removeLast()
        model.pathDidChange()
        #expect(model.path == [2])
        #expect(model.search?.submittedQuery == "ground")
        await model.select(id: 999)
        #expect(model.path == [2])
        #expect(model.navigationMessage != nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func heldSearchCannotPublishOrSaveIntoAReplacementAccount() async throws {
        let first = try BrowserFixture()
        let second = try BrowserFixture()
        defer { first.dispose(); second.dispose() }
        let readerA = try await first.publish()
        let readerB = try await second.publish(token: "synthetic-browser-token-b")
        let held = BrowserHeldSearch(readerA)
        var selected: any OfflineReferenceReading = held
        var scope = "scope-a"
        var revision = 0
        var saved: [(String, String)] = []
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { selected }, validate: { _ in },
                saveRecovery: { value in saved.append((scope, value.query)) }),
            accountScope: { scope }, accountRevision: { revision }, navigation: first.navigation
        )
        await model.open()
        let oldSearch = try #require(model.search)
        oldSearch.updateQuery("ground")
        let pending = Task { await model.submit() }
        await held.waitUntilStarted()
        scope = "scope-b"
        revision += 1
        model.invalidateAccount()
        selected = readerB
        await model.open()
        await held.release()
        await pending.value
        #expect(model.state == .ready)
        #expect(model.receipt == readerB.receipt)
        #expect(model.search !== oldSearch)
        #expect(model.search?.query == "")
        #expect(model.path.isEmpty)
        #expect(!saved.contains { $0.0 == "scope-b" && $0.1 == "ground" })
    }

    @Test(.timeLimit(.minutes(1)))
    func foregroundLeaseExpiryClearsAlreadyDisplayedContent() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let end = Date().addingTimeInterval(600)
        let reader = try await fixture.publish(expiresAt: end)
        let clock = BrowserClock(reader.receipt.completedAt)
        let gate = BrowserExpirationGate()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation,
            now: { clock.read() }, expirationWait: { _ in await gate.wait() }
        )
        await model.open()
        await gate.waitUntilStarted()
        await model.select(id: 2)
        #expect(model.snapshot(id: 2) != nil)
        let events = AsyncStream<OfflineReferenceBrowserModel.State>.makeStream()
        let subscription = model.$state.sink { events.continuation.yield($0) }
        defer { subscription.cancel(); events.continuation.finish() }
        clock.set(end.addingTimeInterval(1))
        await gate.release()
        var expired = false
        for await state in events.stream {
            if state == .unavailable(.expired) { expired = true; break }
        }
        #expect(expired)
        #expect(model.path.isEmpty)
        #expect(model.search == nil)
        #expect(model.receipt == nil)
        #expect(model.snapshot(id: 2) == nil)
    }

    @Test
    func missingDownloadShowsLegacyPreviewOnlyWhileAdmissionStillAllowsIt() async {
        var admitted = true
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { throw OfflineReferenceError.unavailable }, validate: { _ in
                guard admitted else { throw OfflineReferenceError.accessDenied }
            }), accountScope: { "synthetic-scope" }, accountRevision: { 0 },
            navigation: SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
        )
        await model.open()
        #expect(model.state == .unavailable(.notDownloaded))
        #expect(model.allowsLegacyPreview)
        admitted = false
        await model.revalidate()
        #expect(model.state == .unavailable(.verificationRequired))
        #expect(!model.allowsLegacyPreview)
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
        #expect(model.state == .unavailable(.verificationRequired),
            "Revocation must never permit the older preview offered for a missing download")
        #expect(!model.allowsLegacyPreview)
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
    func publish(expiresAt: Date? = nil, token: String = "synthetic-browser-token") async throws -> OfflineReferenceReader {
        let now = Date()
        let scope = OfflineReferenceIdentity.digest(token)
        let base = User.mock()
        let user = User(id: base.id, username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: expiresAt != nil, type: expiresAt == nil ? .free : .recurring,
                maxLevelGranted: 3, periodEndsAt: expiresAt), preferences: base.preferences)
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let source = SubjectData(id: 2, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(RadicalData(createdAt: now, level: 1, slug: "ground", documentURL: "", characters: "一",
                characterImages: [], meanings: [Meaning(meaning: "Ground", primary: true, acceptedAnswer: true)],
                auxiliaryMeanings: [], amalgamationSubjectIDs: [3, 999], meaningMnemonic: "Synthetic", lessonPosition: 1,
                spacedRepetitionSystemID: 1)))
        let related = SubjectData(id: 3, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(RadicalData(createdAt: now, level: 1, slug: "cliff", documentURL: "", characters: "厂",
                characterImages: [], meanings: [Meaning(meaning: "Cliff", primary: true, acceptedAnswer: true)],
                auxiliaryMeanings: [], amalgamationSubjectIDs: [], meaningMnemonic: "Synthetic", lessonPosition: 2,
                spacedRepetitionSystemID: 1)))
        try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: [source, related], sourceStartedAt: now, completedAt: now)
        return try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: Date())
    }
}

private final class BrowserClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ value: Date) { self.value = value }
    func read() -> Date { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ value: Date) { lock.lock(); defer { lock.unlock() }; self.value = value }
}

private actor BrowserExpirationGate {
    private var started = false
    private var entered: CheckedContinuation<Void, Never>?
    private var continuation: CheckedContinuation<Void, Never>?
    func wait() async {
        started = true
        entered?.resume(); entered = nil
        await withCheckedContinuation { continuation = $0 }
    }
    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { entered = $0 }
    }
    func release() { continuation?.resume(); continuation = nil }
}

private actor BrowserHeldSearch: OfflineReferenceReading {
    nonisolated let receipt: OfflineReferenceReceipt
    private let base: OfflineReferenceReader
    private let gate = BrowserExpirationGate()
    init(_ base: OfflineReferenceReader) { self.base = base; receipt = base.receipt }
    func validateAccess(at now: Date) async throws { try await base.validateAccess(at: now) }
    func subject(id: Int, at now: Date) async throws -> SubjectSnapshot? { try await base.subject(id: id, at: now) }
    func subjects(ids: [Int], at now: Date) async throws -> [SubjectSnapshot] { try await base.subjects(ids: ids, at: now) }
    func search(query: String, locale: Locale, at now: Date) async throws -> SubjectSearchResults {
        await gate.wait()
        return try await base.search(query: query, locale: locale, at: now)
    }
    func waitUntilStarted() async { await gate.waitUntilStarted() }
    func release() async { await gate.release() }
}
