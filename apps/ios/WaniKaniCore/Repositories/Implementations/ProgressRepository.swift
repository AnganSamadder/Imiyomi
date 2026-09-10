import Foundation

/// Combines synchronized account data with the official read-only review APIs.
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
        let reviews = try await api.getReviews()
        let statistics = try await api.getReviewStatistics()
        try persistenceManager.saveReviews(reviews)

        let user = persistenceManager.fetchUser()
        return ProgressSnapshot(
            currentLevel: user?.level,
            accountStartedAt: user?.startedAt,
            subjects: persistenceManager.fetchSubjectSnapshots(),
            assignments: persistenceManager.fetchAssignmentSnapshots(),
            reviews: reviews.map(\.data),
            reviewStatistics: statistics.map(\.data),
            lastSyncDate: preferencesManager.lastSyncDate,
            now: now
        )
    }
}
