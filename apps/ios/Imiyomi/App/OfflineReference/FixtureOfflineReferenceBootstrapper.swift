import Foundation
import WaniKaniCore

/// Explicit controlled transport outcomes for warm/reconnect UI acceptance.
@MainActor
struct FixtureOfflineReferenceBootstrapper: RootAppBootstrapping {
    let base: any RootAppBootstrapping
    let owner: FixtureOfflineReferenceOwner
    let authentication: AppAuthenticationSession

    func bootstrap(apiToken: String, progress: @escaping @MainActor (String) -> Void) async throws {
        guard let succeeds = owner.nextScriptedBootstrapOutcome() else {
            try await base.bootstrap(apiToken: apiToken, progress: progress)
            return
        }
        try Task.checkCancellation()
        guard succeeds else { throw NetworkError.noConnection }
        let revision = authentication.accountRevision
        let current = {
            authentication.isAuthenticated && authentication.accountRevision == revision
                && authentication.apiToken == apiToken && authentication.transactionFailure == nil
        }
        guard current() else { throw OfflineReferenceError.accountChanged }
        progress("Preparing verified fixture definitions...")
        try await owner.refreshAfterVerifiedFixtureBootstrap(token: apiToken, current: current)
        try Task.checkCancellation()
        guard current() else { throw OfflineReferenceError.accountChanged }
    }
}
