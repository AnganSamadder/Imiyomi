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
        let rows = currentLevel.map { persistenceManager.fetchSubjectRows(level: $0) } ?? []
        var hiddenSubjectIDs = Set<Int>()
        let subjects = rows.map { subject in
            if subject.hiddenAt != nil { hiddenSubjectIDs.insert(subject.id) }
            return SubjectSnapshot(from: subject)
        }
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
            currentLevelSubjects: subjects,
            assignments: assignments,
            dailyReviewCounts: dailyReviewCounts,
            now: now,
            calendar: calendar,
            hiddenSubjectIDs: hiddenSubjectIDs
        )
    }
}
