import Combine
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
            access: OfflineReferenceBrowserAccess(
                open: {
                    reads += 1
                    return reader
                }, validate: { _ in }),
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
        let runtime = RootAppRuntime.make(
            arguments: [
                "WaniKani", "-UITesting", "-FixtureAccount",
                "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
                "-FixtureCachedManifestState", "fresh", "-FixtureOfflineReference", "available"
            ],
            environment: [
                "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                "WANIKANI_UI_TEST_RUN_ID": runID
            ])
        defer { runtime.disposeFixtureState() }
        let reader = try await runtime.offlineReferenceBrowserAccess.open()
        let results = try await reader.search(
            query: "Image Fixture", locale: Locale(identifier: "en_US_POSIX"), at: Date())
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

    @Test(arguments: ["reconnect", "warmOffline"])
    func scriptedConnectivityUsesTheActualRootBootstrapAndPublishedReader(selection: String) async throws {
        let runtime = RootAppRuntime.make(
            arguments: [
                "WaniKani", "-UITesting", "-FixtureAccount",
                "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
                "-FixtureCachedManifestState", "fresh", "-FixtureOfflineReference", selection
            ],
            environment: [
                "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                "WANIKANI_UI_TEST_RUN_ID": "reference-connectivity-\(UUID().uuidString)"
            ])
        defer { runtime.disposeFixtureState() }
        let token = try #require(runtime.authentication.apiToken)
        for attempt in 1...2 {
            let succeeds = selection == "reconnect" ? attempt == 2 : attempt == 1
            do {
                try await runtime.bootstrapper.bootstrap(apiToken: token) { _ in }
                #expect(succeeds)
            } catch {
                #expect(!succeeds)
                #expect(error as? NetworkError == .noConnection)
            }
            let reader = try await runtime.offlineReferenceBrowserAccess.open()
            let image = try await reader.subject(id: 9_900_001, at: Date())
            #expect(image?.primaryMeaning == "Image Fixture")
        }
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test
    func restoredDraftRetainsSubmittedResultsAndSelectedSubject() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let recovery = OfflineReferenceBrowserRecovery(
            query: "cliff draft", submittedQuery: "ground", selectedSubjectID: 2)
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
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
        defer {
            first.dispose()
            second.dispose()
        }
        let readerA = try await first.publish()
        let readerB = try await second.publish(token: "synthetic-browser-token-b")
        let held = BrowserHeldSearch(readerA)
        var selected: any OfflineReferenceReading = held
        var scope = "scope-a"
        var revision = 0
        var saved: [(String, String)] = []
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { selected }, validate: { _ in },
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
        defer {
            subscription.cancel()
            events.continuation.finish()
        }
        clock.set(end.addingTimeInterval(1))
        await gate.release()
        var expired = false
        for await state in events.stream where state == .unavailable(.expired) {
            do {
                expired = true
                break
            }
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
            access: OfflineReferenceBrowserAccess(
                open: { throw OfflineReferenceError.unavailable },
                validate: { _ in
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
        guard case .unavailable = model.state else {
            Issue.record("Revoked reference stayed visible")
            return
        }
        #expect(
            model.state == .unavailable(.verificationRequired),
            "Revocation must never permit the older preview offered for a missing download")
        #expect(!model.allowsLegacyPreview)
        #expect(model.receipt == nil)
        #expect(model.search == nil)
        #expect(model.path.isEmpty)
        #expect(model.snapshot(id: 2) == nil)
    }
}

