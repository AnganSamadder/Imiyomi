import Foundation
import WaniKaniCore

/// A failed sync may offer a lookup, never a study session. Keep only
/// presentation data until the user chooses to open the local reader.
struct OfflineLibraryOffer: Equatable {
    private let scope: String
    let revision: Int
    let lastSync: Date
    let recovery: CachedContinuationRecoveryPresentation

    @MainActor
    init?(runtime: RootAppRuntime, failure: RootBootstrapFailure, now: Date = Date()) {
        guard failure.kind == .offline, !failure.offersTokenEntry,
              let policy = Self.currentPolicy(in: runtime, now: now),
              let lastSync = policy.lastSyncDate,
              let scope = runtime.subjectNavigationAccountScope(), !scope.isEmpty else { return nil }
        self.scope = scope
        revision = runtime.authentication.accountRevision
        self.lastSync = lastSync
        recovery = CachedContinuationRecoveryPresentation(policy: policy, referenceDate: now)
    }

    @MainActor
    func admit(in runtime: RootAppRuntime, now: Date = Date()) -> CachedReadOnlyAccountSnapshot? {
        guard runtime.authentication.accountRevision == revision,
              let policy = Self.currentPolicy(in: runtime, now: now),
              runtime.subjectNavigationAccountScope() == scope,
              runtime.bootstrapStatus.recordCachedContinuation(policy: policy) else { return nil }
        return policy.snapshot
    }

    @MainActor
    private static func currentPolicy(in runtime: RootAppRuntime, now: Date) -> CachedContinuationPolicy? {
        let auth = runtime.authentication
        guard runtime.bootstrapStatus.lastFailure?.kind == .offline,
              runtime.pendingAuthenticationIntentStore.load() == nil,
              auth.isAuthenticated, !auth.needsAccountRecovery, auth.transactionFailure == nil else { return nil }
        let policy = runtime.cachedContinuationPolicy()
        guard policy.isEligible, let sync = policy.lastSyncDate,
              sync > .distantPast, sync <= now else { return nil }
        return policy
    }
}

extension OfflineReferenceAuthority {
    /// A names-only manifest carries no subject grants. Require a published
    /// download for this credential and user, within the retained user's cap.
    func requireDefinitions(
        scope: String, user: User?, now: Date = Date(), matching held: OfflineReferenceReceipt? = nil
    ) throws {
        guard let user else { throw OfflineReferenceError.accessDenied }
        let access = try OfflineReferenceAccess(user: user, observedAt: now)
        let receipt = try definitionReceipt(
            credentialScope: scope, userIdentityHash: access.userIdentityHash, at: now, matching: held
        )
        guard receipt.evidence.access.maximumLevel <= access.maximumLevel else {
            throw OfflineReferenceError.accessDenied
        }
    }
}
