import Foundation

@MainActor
public final class ExtraStudyRepository: ExtraStudyRepositoryProtocol {
    private let persistenceManager: PersistenceManager

    public init(persistenceManager: PersistenceManager) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.extraStudyRepository)
        self.persistenceManager = persistenceManager
    }

    public func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        let assignments = persistenceManager.fetchAssignmentSnapshots().filter { !$0.hidden }
        let recentLessonIDs = assignments
            .filter { $0.startedAt != nil && (1...4).contains($0.srsStage) }
            .map(\.subjectID)
        let burnedIDs = assignments
            .filter { $0.srsStage == 9 }
            .map(\.subjectID)
        let mistakeWindow: RecentMistakeWindow
        do {
            mistakeWindow = try persistenceManager.fetchRecentMistakeWindowChecked(
                since: now.addingTimeInterval(-24 * 60 * 60)
            )
        } catch {
            throw ExtraStudyReadError.persistenceUnavailable
        }

        return ExtraStudySnapshot(
            recentLessons: sortedSubjects(ids: recentLessonIDs),
            recentMistakes: sortedSubjects(ids: mistakeWindow.subjectIDs),
            burnedItems: sortedSubjects(ids: burnedIDs),
            recentMistakesValidUntil: mistakeWindow.validUntil
        )
    }

    private func sortedSubjects(ids: [Int]) -> [SubjectSnapshot] {
        let idsInOrder = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        let access = persistenceManager.subjectAccess
        let subjects = persistenceManager.fetchSubjectSnapshots(ids: ids).filter { access.allows($0.level) }
        return subjects.sorted { lhs, rhs in
            let lhsOrder = idsInOrder[lhs.id] ?? .max
            let rhsOrder = idsInOrder[rhs.id] ?? .max
            if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
            if lhs.level != rhs.level { return lhs.level < rhs.level }
            return lhs.slug.localizedCaseInsensitiveCompare(rhs.slug) == .orderedAscending
        }
    }
}
