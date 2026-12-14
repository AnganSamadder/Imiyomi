@MainActor
public final class SubjectProgressRepository: SubjectProgressRepositoryProtocol {
    private let persistenceManager: PersistenceManager

    public init(persistenceManager: PersistenceManager) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectProgressRepository)
        self.persistenceManager = persistenceManager
    }

    public func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        persistenceManager.fetchAssignmentSnapshots().first {
            $0.subjectID == subjectID && !$0.hidden
        }
    }
}
