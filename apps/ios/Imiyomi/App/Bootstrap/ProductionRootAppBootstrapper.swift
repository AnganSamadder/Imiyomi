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
        let report: (SyncProgress) -> Void = { syncProgress in
            let progressText: String
            switch syncProgress {
            case .starting:
                progressText = "Starting sync..."
            case .syncingUser:
                progressText = "Syncing user profile..."
            case .syncingSubjects(let count):
                progressText = "Syncing subjects (\(count))..."
            case .syncingAssignments(let count):
                progressText = "Syncing assignments (\(count))..."
            case .completed:
                progressText = "Completed."
            case .failed:
                progressText = "Sync failed."
            }

            Task { @MainActor in
                progress(progressText)
            }
        }

        let accountScope = CachedAccountIdentityHasher.hash(apiToken)
        do {
            try await injectedSync(report)
            try recordSuccessfulSync(accountScope)
        } catch {
            recordFailedSync(accountScope, AccountRuntime.safeBootstrapFailure(error))
            throw error
        }
    }
}
