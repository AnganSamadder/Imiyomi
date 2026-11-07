import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct BrowserFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Browser-\(UUID().uuidString)")
    let navigation = SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
    let store: OfflineReferenceStore
    init() throws { store = OfflineReferenceStore(directory: directory) }
    func dispose() { try? FileManager.default.removeItem(at: directory) }
    func publish(
        expiresAt: Date? = nil, token: String = "synthetic-browser-token"
    ) async throws -> OfflineReferenceReader {
        let now = Date()
        let scope = OfflineReferenceIdentity.digest(token)
        let base = User.mock()
        let user = User(
            id: base.id, username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(
                active: expiresAt != nil, type: expiresAt == nil ? .free : .recurring,
                maxLevelGranted: 3, periodEndsAt: expiresAt), preferences: base.preferences)
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let source = SubjectData(
            id: 2, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(
                RadicalData(
                    createdAt: now, level: 1, slug: "ground", documentURL: "", characters: "一",
                    characterImages: [], meanings: [Meaning(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [], amalgamationSubjectIDs: [3, 999], meaningMnemonic: "Synthetic",
                    lessonPosition: 1,
                    spacedRepetitionSystemID: 1)))
        let related = SubjectData(
            id: 3, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(
                RadicalData(
                    createdAt: now, level: 1, slug: "cliff", documentURL: "", characters: "厂",
                    characterImages: [], meanings: [Meaning(meaning: "Cliff", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [], amalgamationSubjectIDs: [], meaningMnemonic: "Synthetic", lessonPosition: 2,
                    spacedRepetitionSystemID: 1)))
        try await store.publish(
            attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: [source, related], sourceStartedAt: now, completedAt: now)
        return try await store.open(
            credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: Date())
    }
}

final class BrowserClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ value: Date) { self.value = value }
    func read() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func set(_ value: Date) {
        lock.lock()
        defer { lock.unlock() }
        self.value = value
    }
}

actor BrowserExpirationGate {
    private var started = false
    private var entered: CheckedContinuation<Void, Never>?
    private var continuation: CheckedContinuation<Void, Never>?
    func wait() async {
        started = true
        entered?.resume()
        entered = nil
        await withCheckedContinuation { continuation = $0 }
    }
    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { entered = $0 }
    }
    func release() {
        continuation?.resume()
        continuation = nil
    }
}

actor BrowserHeldSearch: OfflineReferenceReading {
    nonisolated let receipt: OfflineReferenceReceipt
    private let base: OfflineReferenceReader
    private let gate = BrowserExpirationGate()
    init(_ base: OfflineReferenceReader) {
        self.base = base
        receipt = base.receipt
    }
    func validateAccess(at now: Date) async throws { try await base.validateAccess(at: now) }
    func subject(id: Int, at now: Date) async throws -> SubjectSnapshot? { try await base.subject(id: id, at: now) }
    func subjects(ids: [Int], at now: Date) async throws -> [SubjectSnapshot] {
        try await base.subjects(ids: ids, at: now)
    }
    func search(query: String, locale: Locale, at now: Date) async throws -> SubjectSearchResults {
        await gate.wait()
        return try await base.search(query: query, locale: locale, at: now)
    }
    func waitUntilStarted() async { await gate.waitUntilStarted() }
    func release() async { await gate.release() }
}

@MainActor
struct OfflineReferenceFactoryTests {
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

    @Test(arguments: ["absent", "corrupt", "expired", "partial", "pendingMutation"])
    func actualRootReportsDownloadCoverageOrPreciseRefusal(selection: String) async throws {
        let pending = selection == "pendingMutation"
        let runtime = RootAppRuntime.make(arguments: ["WaniKani", "-UITesting", "-FixtureAccount",
            "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
            "-FixtureCachedManifestState", pending ? "pendingMutation" : "fresh",
            "-FixtureOfflineReference", pending ? "available" : selection],
            environment: ["WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                          "WANIKANI_UI_TEST_RUN_ID": "reference-admission-\(UUID().uuidString)"])
        defer { runtime.disposeFixtureState() }
        let model = OfflineReferenceBrowserModel(access: runtime.offlineReferenceBrowserAccess,
            accountScope: runtime.subjectNavigationAccountScope,
            accountRevision: { runtime.authentication.accountRevision },
            navigation: runtime.subjectNavigationCoordinator)
        await model.open()
        switch selection {
        case "absent":
            #expect(model.state == .unavailable(.notDownloaded))
            #expect(model.allowsLegacyPreview)
        case "corrupt": #expect(model.state == .unavailable(.unreadable))
        case "expired": #expect(model.state == .unavailable(.expired))
        case "pendingMutation": #expect(model.state == .unavailable(.pendingWork))
        default:
            #expect(model.state == .ready)
            #expect(model.receipt?.downloadedSubjectCount == 2)
        }
        if selection != "partial" {
            #expect(model.search == nil)
            #expect(model.receipt == nil)
        }
        if selection != "absent" { #expect(!model.allowsLegacyPreview) }
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        #expect(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
    }

    @Test
    func canonicalFixtureDefinitionsSatisfyThePublishedGenerationContract() throws {
        let runtime = RootAppRuntime.make(arguments: ["WaniKani", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"],
            environment: ["WANIKANI_NETWORK_DENY_ALL": "1",
                          "WANIKANI_UI_TEST_RUN_ID": "reference-canonical-\(UUID().uuidString)"])
        defer { runtime.disposeFixtureState() }
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let now = Date()
        let base = User.mock()
        let user = User(id: "synthetic-reference", username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: true, type: .lifetime, maxLevelGranted: 60),
            preferences: base.preferences)
        let access = try OfflineReferenceAccess(user: user, observedAt: now)
        let source = FixtureOfflineReferenceSubjects.values(container.browserSubjects, now: now)
        #expect(!source.isEmpty)
        #expect(Set(source.map(\.id)).count == source.count)
        for value in source {
            do { _ = try OfflineReferenceGeneration.project([value], access: access) } catch {
                Issue.record("Synthetic reference row \(value.id) (\(value.object)) is invalid: \(error)")
            }
        }
        _ = try OfflineReferenceGeneration.project(source, access: access)
    }

}
