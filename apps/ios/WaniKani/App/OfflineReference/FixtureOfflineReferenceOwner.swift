import Foundation
import WaniKaniCore

enum FixtureOfflineReferenceSelection: String, CaseIterable {
    case absent, available, corrupt, expired, partial, reconnect, warmOffline

    static func resolve(_ arguments: [String], strictDefault: Bool) throws -> Self {
        let indexes = arguments.indices.filter { arguments[$0] == "-FixtureOfflineReference" }
        guard indexes.count <= 1 else { throw OfflineReferenceError.corrupt }
        guard let index = indexes.first else { return strictDefault ? .available : .absent }
        guard arguments.indices.contains(index + 1), let selection = Self(rawValue: arguments[index + 1]) else {
            throw OfflineReferenceError.corrupt
        }
        return selection
    }
}

/// Synthetic run-scoped artifacts only. Ordinary fixture construction never
/// contacts a service or promotes the preview into a production generation.
@MainActor
final class FixtureOfflineReferenceOwner {
    let store: OfflineReferenceStore
    private let directory: URL
    private let selection: FixtureOfflineReferenceSelection
    private let defaults: UserDefaults
    private let sources: [SubjectSnapshot]
    private let userID: String
    private var preparation: Task<Void, Error>?

    init(
        runID: String, selection: FixtureOfflineReferenceSelection,
        defaults: UserDefaults, subjects: [SubjectSnapshot]
    ) {
        directory = Self.directory(runID: runID)
        store = OfflineReferenceStore(directory: directory)
        self.selection = selection
        self.defaults = defaults
        sources = subjects
        userID = "synthetic-reference-user.\(runID)"
    }

    static func directory(runID: String) -> URL {
        precondition(
            !runID.isEmpty
                && runID.utf8.allSatisfy {
                    (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
                        || [45, 46, 95].contains($0)
                })
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("WaniKani.OfflineReference.Fixture.\(runID)", isDirectory: true)
    }

    func revoke() throws { try store.authority.revoke() }

    func makeAccess(
        authentication: AppAuthenticationSession,
        policy: @escaping @MainActor () -> CachedContinuationPolicy,
        navigationScope: @escaping @MainActor () -> String?
    ) -> OfflineReferenceBrowserAccess {
        let validate: @MainActor (OfflineReferenceReceipt?) throws -> Void = { [self] receipt in
            guard authentication.isAuthenticated, let token = authentication.apiToken,
                authentication.transactionFailure == nil
            else { throw OfflineReferenceError.accountChanged }
            let currentPolicy = policy()
            guard currentPolicy.isEligible else {
                if currentPolicy.state == .pendingMutation { throw OfflineReferenceError.pendingMutations }
                throw OfflineReferenceError.accessDenied
            }
            try store.authority.validateLegacyPreviewAdmission(
                credentialScope: OfflineReferenceIdentity.digest(token), at: Date())
            if let receipt {
                guard receipt.credentialScope == OfflineReferenceIdentity.digest(token),
                    receipt.evidence.access.userIdentityHash == OfflineReferenceIdentity.digest(userID)
                else {
                    throw OfflineReferenceError.accountChanged
                }
            }
        }
        let recovery: @MainActor () -> OfflineReferenceRecoveryStore? = { [self] in
            guard authentication.isAuthenticated, let scope = navigationScope() else { return nil }
            return OfflineReferenceRecoveryStore(
                defaults: defaults,
                key: "WaniKani.Fixture.OfflineReference.SearchRecovery.v1.\(scope)",
                registry: "WaniKani.Fixture.OfflineReference.SearchRecoveryKeys.v1",
                priorQueryKey: AppContainer.fixtureSubjectSearchRecoveryKey)
        }
        return OfflineReferenceBrowserAccess(
            open: { [self] in
                try validate(nil)
                guard let token = authentication.apiToken else { throw OfflineReferenceError.accountChanged }
                let revision = authentication.accountRevision
                try await prepare(
                    token: token,
                    current: {
                        authentication.accountRevision == revision && authentication.apiToken == token
                            && authentication.isAuthenticated && authentication.transactionFailure == nil
                    })
                let reader = try await store.open(
                    credentialScope: OfflineReferenceIdentity.digest(token),
                    userIdentityHash: OfflineReferenceIdentity.digest(userID), at: Date())
                guard revision == authentication.accountRevision else { throw OfflineReferenceError.accountChanged }
                try validate(reader.receipt)
                return reader
            }, validate: validate,
            loadRecovery: { query in recovery()?.load(preferredSubmittedQuery: query) },
            saveRecovery: { value in _ = recovery()?.save(value) }
        )
    }

    func nextScriptedBootstrapOutcome() -> Bool? {
        guard selection == .reconnect || selection == .warmOffline else { return nil }
        let key = "WaniKani.Fixture.OfflineReference.BootstrapAttempt.v1"
        let attempt = defaults.integer(forKey: key) + 1
        defaults.set(attempt, forKey: key)
        return selection == .reconnect ? attempt > 1 : attempt == 1
    }

    func refreshAfterVerifiedFixtureBootstrap(token: String, current: @escaping @MainActor () -> Bool) async throws {
        try await prepare(token: token, current: current, force: true)
    }

    private func prepare(token: String, current: @escaping @MainActor () -> Bool, force: Bool = false) async throws {
        guard selection != .absent else { throw OfflineReferenceError.unavailable }
        if let preparation {
            try await preparation.value
            return
        }
        let scope = OfflineReferenceIdentity.digest(token)
        let seedKey = "WaniKani.Fixture.OfflineReference.Seeded.v1.\(scope)"
        if !force, defaults.bool(forKey: seedKey) { return }
        let task = Task { @MainActor [self] in
            guard current() else { throw OfflineReferenceError.accountChanged }
            let now = Date()
            let observedAt = selection == .expired ? now.addingTimeInterval(-120) : now
            let subscription =
                selection == .expired
                ? Subscription(
                    active: true, type: .recurring, maxLevelGranted: 60,
                    periodEndsAt: now.addingTimeInterval(-60))
                : Subscription(active: true, type: .lifetime, maxLevelGranted: 60)
            let user = User(
                id: userID, username: "Synthetic reference", level: 1, profileURL: "",
                startedAt: observedAt, subscription: subscription,
                preferences: Preferences(
                    defaultVoiceActorID: 1, lessonsAutoplayAudio: false,
                    lessonsBatchSize: 5, lessonsPresentationOrder: "ascending_level_then_subject",
                    reviewsAutoplayAudio: false, reviewsDisplaySRSIndicator: false,
                    extraStudyAutoplayAudio: false, reviewsPresentationOrder: "shuffled"))
            let snapshots = selection == .partial ? Array(sources.prefix(1)) : sources
            let source = FixtureOfflineReferenceSubjects.values(snapshots, now: observedAt)
            let attempt = try store.authority.begin(credentialScope: scope)
            try store.authority.observeAccess(
                OfflineReferenceAccess(user: user, observedAt: observedAt), attempt: attempt)
            try store.authority.completeResetScan([], attempt: attempt)
            let receipt = try await store.publish(
                attempt: attempt, evidence: store.authority.evidence(for: attempt),
                subjects: source, sourceStartedAt: observedAt, completedAt: observedAt)
            guard current() else { throw OfflineReferenceError.accountChanged }
            if selection == .corrupt {
                try Data([0, 255]).write(
                    to: directory.appendingPathComponent(
                        "\(receipt.generationID.uuidString).reference.json"), options: .atomic)
            }
            defaults.set(true, forKey: seedKey)
        }
        preparation = task
        defer { preparation = nil }
        try await task.value
    }
}
