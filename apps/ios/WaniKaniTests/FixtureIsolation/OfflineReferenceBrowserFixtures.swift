import Foundation
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct BrowserFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Browser-\(UUID().uuidString)")
    let navigation = SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
    let store: OfflineReferenceStore
    init() throws { store = OfflineReferenceStore(directory: directory) }
    func dispose() { try? FileManager.default.removeItem(at: directory) }
    func publish(expiresAt: Date? = nil, token: String = "synthetic-browser-token") async throws
        -> OfflineReferenceReader
    {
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
