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
        let subjects = currentLevel.map { persistenceManager.fetchSubjectRows(level: $0) } ?? []
        let assignments = persistenceManager.fetchAssignmentSnapshots()
        let retainedActivity = try persistenceManager.fetchRetainedReviewActivityChecked()
        var dailyReviewCounts: [Date: Int] = [:]
        for activity in retainedActivity {
            guard activity.completedAt >= previousDay, activity.completedAt <= now else { continue }
            let day = calendar.startOfDay(for: activity.completedAt)
            dailyReviewCounts[day, default: 0] += 1
        }

        return DashboardProgressSnapshot(
            currentLevel: currentLevel,
            currentLevelSubjects: subjects.map { SubjectSnapshot(from: $0) },
            assignments: assignments,
            dailyReviewCounts: dailyReviewCounts,
            now: now,
            calendar: calendar,
            hiddenSubjectIDs: Set(subjects.compactMap { $0.hiddenAt == nil ? nil : $0.id })
        )
    }
}
