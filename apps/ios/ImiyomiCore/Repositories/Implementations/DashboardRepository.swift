import Foundation

@MainActor
public final class DashboardRepository: DashboardRepositoryProtocol {
    private let summaryRepository: SummaryRepositoryProtocol
    private let persistenceManager: PersistenceManager
    private let preferencesManager: PreferencesManager?

    public init(
        summaryRepository: SummaryRepositoryProtocol,
        persistenceManager: PersistenceManager,
        preferencesManager: PreferencesManager? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.dashboardRepository)
        self.summaryRepository = summaryRepository
        self.persistenceManager = persistenceManager
        self.preferencesManager = preferencesManager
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
        let user = persistenceManager.fetchUser()
        let currentLevel = user?.level
        let expectedKanjiIDs: Set<Int>? = persistenceManager.levelKanjiCatalog.flatMap { coverage in
            guard coverage.syncDate == preferencesManager?.lastSyncDate else { return nil }
            return coverage.catalog.ids(for: user?.id, level: currentLevel)
        }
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
            hiddenSubjectIDs: hiddenSubjectIDs,
            expectedKanjiIDs: expectedKanjiIDs
        )
    }
}
