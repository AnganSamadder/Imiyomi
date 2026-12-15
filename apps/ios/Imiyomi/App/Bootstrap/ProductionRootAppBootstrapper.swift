import Foundation
import WaniKaniCore

struct ProductionRootAppBootstrapper: RootAppBootstrapping {
    private let injectedSync: (@escaping (SyncProgress) -> Void) async throws -> Void
    private let recordSuccessfulSync: @MainActor (String) throws -> Void
    private let recordFailedSync: @MainActor (String, RootBootstrapFailure) -> Void

    init(
        performSync: @escaping (@escaping (SyncProgress) -> Void) async throws -> Void,
        recordSuccessfulSync: @escaping @MainActor (String) throws -> Void,
        recordFailedSync: @escaping @MainActor (String, RootBootstrapFailure) -> Void
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.rootRuntime)
        injectedSync = performSync
        self.recordSuccessfulSync = recordSuccessfulSync
        self.recordFailedSync = recordFailedSync
    }

    func bootstrap(
        apiToken: String,
        progress: @escaping @MainActor (String) -> Void
    ) async throws {
        let accountScope = CachedAccountIdentityHasher.hash(apiToken)
        do {
            // Keep callbacks ordered and scoped to this attempt, including cancellation.
            let (updates, reporter) = AsyncStream<SyncProgress>.makeStream()
            async let delivery: Void = RootSyncStatus.display(updates, progress: progress)
            do {
                defer { reporter.finish() }
                try Task.checkCancellation()
                try await injectedSync { reporter.yield($0) }
            }
            await delivery
            try Task.checkCancellation()
            try recordSuccessfulSync(accountScope)
        } catch {
            recordFailedSync(accountScope, AccountRuntime.safeBootstrapFailure(error))
            throw error
        }
    }
}
