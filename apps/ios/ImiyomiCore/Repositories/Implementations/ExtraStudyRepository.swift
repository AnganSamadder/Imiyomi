import Foundation

@MainActor
public final class ExtraStudyRepository: ExtraStudyRepositoryProtocol {
    private let persistenceManager: PersistenceManager
    private var studyAccountID: String?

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

        // An old practice repository must never adopt a replacement account's learned items.
        if studyAccountID == nil { studyAccountID = persistenceManager.subjectAccess.accountID }
        return ExtraStudySnapshot(
            recentLessons: sortedSubjects(ids: recentLessonIDs),
            recentMistakes: sortedSubjects(ids: mistakeWindow.subjectIDs),
            burnedItems: sortedSubjects(ids: burnedIDs),
            recentMistakesValidUntil: mistakeWindow.validUntil
        )
    }

    public func findMixUp(
        _ query: ExtraStudyMixUp, in snapshot: ExtraStudySnapshot
    ) async throws -> ExtraStudyMixUp.Result {
        let access = persistenceManager.subjectAccess
        guard let studyAccountID, access.accountID == studyAccountID, access.allows(query.prompt.level) else {
            throw ExtraStudyReadError.persistenceUnavailable
        }
        let reader = ExtraStudyMixUpReader(container: persistenceManager.container)
        let result = try await reader.find(query, access: access)
        try Task.checkCancellation()
        guard persistenceManager.subjectAccess == access else { throw ExtraStudyReadError.persistenceUnavailable }
        return result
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
