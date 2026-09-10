import Foundation

@MainActor
public final class DashboardRepository: DashboardRepositoryProtocol {
    private let summaryRepository: SummaryRepositoryProtocol
    private let persistenceManager: PersistenceManager

    public init(
        summaryRepository: SummaryRepositoryProtocol,
        persistenceManager: PersistenceManager
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.dashboardRepository)
        self.summaryRepository = summaryRepository
        self.persistenceManager = persistenceManager
    }

    public func fetchDashboardSummary() async throws -> Summary {
        try await summaryRepository.fetchSummary()
    }

    public func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] {
        persistenceManager.fetchAssignmentSnapshots()
    }

    public func fetchDashboardProgress(now: Date) async throws -> DashboardProgressSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let previousDay = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let currentLevel = persistenceManager.fetchUser()?.level
        let subjects = currentLevel.map { persistenceManager.fetchSubjectSnapshots(level: $0) } ?? []
        let assignments = persistenceManager.fetchAssignmentSnapshots()
        let dailyReviewCounts = persistenceManager.fetchDailyReviewCounts(from: previousDay, to: now)

        return DashboardProgressSnapshot(
            currentLevel: currentLevel,
            currentLevelSubjects: subjects,
            assignments: assignments,
            dailyReviewCounts: dailyReviewCounts,
            now: now,
            calendar: calendar
        )
    }
}
