import Foundation

/// Combines synchronized account data, retained activity, and supported statistics.
@MainActor
public final class ProgressRepository: ProgressRepositoryProtocol {
    private let api: WaniKaniAPI
    private let persistenceManager: PersistenceManager
    private let preferencesManager: PreferencesManager

    public init(
        api: WaniKaniAPI,
        persistenceManager: PersistenceManager,
        preferencesManager: PreferencesManager? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.progressRepository)
        self.api = api
        self.persistenceManager = persistenceManager
        self.preferencesManager = preferencesManager ?? PreferencesManager()
    }

    public func fetchProgress(now: Date) async throws -> ProgressSnapshot {
        let statistics = try await api.getReviewStatistics()
        try Task.checkCancellation()
        return try await persistenceManager.fetchProgressSnapshot(
            reviewStatistics: statistics.map(\.data), lastSyncDate: preferencesManager.lastSyncDate, now: now
        )
    }
}
