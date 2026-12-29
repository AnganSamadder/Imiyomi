import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct OfflineLibraryTests {
    @Test
    func onlineOnlyBootstrapAdmitsLocalLookupAndRetiresItOnLogout() async throws {
        let runtime = makeRuntime(manifest: "stale")
        defer { runtime.disposeFixtureState() }
        let token = try #require(runtime.authentication.apiToken)
        let failure: RootBootstrapFailure
        do {
            try await runtime.bootstrapper.bootstrap(apiToken: token) { _ in }
            Issue.record("Expected the offline bootstrap to fail")
            return
        } catch {
            _ = runtime.bootstrapStatus.recordFailure(error)
            failure = RootSyncStatus.failure(for: error)
        }
        let offer = try #require(OfflineLibraryOffer(runtime: runtime, failure: failure))
        #expect(Date().timeIntervalSince(offer.lastSync) > CachedContinuationEvaluator.staleInterval)
        #expect(!runtime.bootstrapStatus.continuedWithCachedData)
        #expect(offer.admit(in: runtime) != nil)
        #expect(runtime.bootstrapStatus.continuedWithCachedData)
        #expect(runtime.offlineStudyAvailability == .onlineOnly)
        #expect(!runtime.permitsOfflineReviews)

        let browser = OfflineReferenceBrowserModel(
            access: runtime.offlineReferenceBrowserAccess, accountScope: runtime.subjectNavigationAccountScope,
            accountRevision: { runtime.authentication.accountRevision }, navigation: runtime.subjectNavigationCoordinator
        )
        await browser.open()
        let search = try #require(browser.search)
        search.updateQuery("Image Fixture")
        await browser.submit()
        #expect(search.results.map(\.id) == [9_900_001])
        await browser.select(id: 9_900_001)
        let definition = try #require(browser.snapshot(id: 9_900_001))
        #expect(definition.primaryMeaning == "Image Fixture")
        #expect(definition.characterImages.isEmpty && definition.pronunciationAudios.isEmpty)
        #expect(definition.documentURL == nil && definition.catalogState == nil)
        #expect(runtime.reviewEffectCoordinator.activeScope == nil)
        let isolation = try #require(runtime.fixtureIsolation)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)

        #expect(runtime.authentication.logout() == .signedOut)
        await browser.revalidate()
        #expect(browser.search == nil && browser.receipt == nil && browser.path.isEmpty)
        #expect(browser.snapshot(id: 9_900_001) == nil)
        #expect(offer.admit(in: runtime) == nil)
        #expect(OfflineLibraryOffer(runtime: runtime, failure: failure) == nil)
    }

    @Test(arguments: ["missing", "missingTime", "wrongAccount", "partial", "corrupt", "pendingMutation", "unreadable"])
    func invalidSnapshotsNeverOfferAReader(manifest: String) {
        let runtime = makeRuntime(manifest: manifest)
        defer { runtime.disposeFixtureState() }
        let offline = runtime.bootstrapStatus.recordFailure(NetworkError.noConnection)
        #expect(OfflineLibraryOffer(runtime: runtime, failure: offline) == nil)
        #expect(!runtime.bootstrapStatus.continuedWithCachedData)
    }

    @Test
    func supersededFailureAndReplacementInvalidateTheDisplayedOffer() throws {
        let runtime = makeRuntime()
        defer { runtime.disposeFixtureState() }
        let status = runtime.bootstrapStatus
        let offline = status.recordFailure(NetworkError.noConnection)
        let offer = try #require(OfflineLibraryOffer(runtime: runtime, failure: offline))
        let other = makeRuntime()
        defer { other.disposeFixtureState() }
        _ = other.bootstrapStatus.recordFailure(NetworkError.noConnection)
        #expect(other.authentication.accountRevision == offer.revision)
        #expect(offer.admit(in: other) == nil)
        #expect(offer.admit(in: runtime, now: .distantPast) == nil)
        status.clear()
        #expect(offer.admit(in: runtime) == nil)
        for error in [NetworkError.unauthorized, .serverError(statusCode: 403), .rateLimited(retryAfter: 10)] {
            _ = status.recordFailure(error)
            #expect(offer.admit(in: runtime) == nil)
            #expect(OfflineLibraryOffer(runtime: runtime, failure: RootSyncStatus.failure(for: error)) == nil)
        }
        _ = status.recordFailure(NetworkError.noConnection)
        #expect(runtime.authentication.login(apiKey: "synthetic-replacement") == .authenticated(accountChanged: true))
        #expect(offer.admit(in: runtime) == nil)
        #expect(!status.continuedWithCachedData)
    }

    @Test
    func failedCleanupDoesNotReopenAStillAuthenticatedSnapshot() throws {
        let runtime = makeRuntime(extra: ["-FixtureAuthenticationLogoutFailureOnce", "accountClear"])
        defer { runtime.disposeFixtureState() }
        let offline = runtime.bootstrapStatus.recordFailure(NetworkError.noConnection)
        let offer = try #require(OfflineLibraryOffer(runtime: runtime, failure: offline))
        runtime.pendingAuthenticationIntentStore.save(.init(id: UUID(), operation: .signOut))
        #expect(offer.admit(in: runtime) == nil)
        runtime.pendingAuthenticationIntentStore.clear()
        #expect(runtime.authentication.logout() == .failed(.accountClear))
        #expect(runtime.authentication.isAuthenticated)
        #expect(offer.admit(in: runtime) == nil)
        #expect(OfflineLibraryOffer(runtime: runtime, failure: offline) == nil)
    }

    @Test
    func publicationRequiresCurrentUserCredentialAndGrantEvenWithLegacyPreview() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let authority = fixture.store.authority
        let scope = OfflineReferenceIdentity.digest("synthetic-browser-token")
        let base = User.mock()
        func user(id: String, maximum: Int) -> User {
            User(id: id, username: "Synthetic", level: 1, profileURL: "", startedAt: Date(),
                 subscription: Subscription(active: false, type: .free, maxLevelGranted: maximum),
                 preferences: base.preferences)
        }
        let owner = user(id: base.id, maximum: 3)
        #expect(authority.permitsLegacyPreview(credentialScope: scope, at: Date()))
        #expect(throws: OfflineReferenceError.unavailable) {
            try authority.requireDefinitions(scope: scope, user: owner)
        }
        let original = try await fixture.publish()
        try authority.requireDefinitions(scope: scope, user: owner, matching: original.receipt)
        for denied in [nil, user(id: "another-user", maximum: 3), user(id: base.id, maximum: 2)] {
            #expect(throws: OfflineReferenceError.self) {
                try authority.requireDefinitions(scope: scope, user: denied)
            }
        }
        #expect(throws: OfflineReferenceError.accountChanged) {
            try authority.requireDefinitions(
                scope: OfflineReferenceIdentity.digest("different-token"), user: owner
            )
        }
        let attempt = try authority.begin(credentialScope: scope)
        try authority.finishFailure(attempt, allowPrevious: false, at: Date())
        #expect(throws: OfflineReferenceError.unavailable) {
            try authority.requireDefinitions(scope: scope, user: owner)
        }
        let replacement = try await fixture.publish()
        try authority.requireDefinitions(scope: scope, user: owner, matching: replacement.receipt)
        #expect(throws: OfflineReferenceError.accountChanged) {
            try authority.requireDefinitions(scope: scope, user: owner, matching: original.receipt)
        }
    }

    private func makeRuntime(manifest: String = "fresh", extra: [String] = []) -> RootAppRuntime {
        RootAppRuntime.make(
            arguments: [
                "WaniKani", "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "offline", "-FixtureCachedManifestState", manifest,
                "-FixtureOfflineReference", "reconnect", "-FixtureOnlineOnly", "-FixtureOfflineReview"
            ] + extra,
            environment: [
                "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                "WANIKANI_UI_TEST_RUN_ID": "offline-library-\(UUID().uuidString)"
            ]
        )
    }
}
