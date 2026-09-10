import Foundation

@MainActor
public final class StudyMaterialRepository: StudyMaterialRepositoryProtocol {
    public enum MutationPersistenceError: Error, Sendable {
        case invalidatedAccountGeneration
    }

    private let api: WaniKaniAPI
    private let persistenceManager: PersistenceManager
    private let shouldPersistMutationResult: @MainActor @Sendable () -> Bool

    public init(
        api: WaniKaniAPI,
        persistenceManager: PersistenceManager,
        shouldPersistMutationResult: @escaping @MainActor @Sendable () -> Bool = { true }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.studyMaterialRepository)
        self.api = api
        self.persistenceManager = persistenceManager
        self.shouldPersistMutationResult = shouldPersistMutationResult
    }

    public func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        let materials = try await api.getStudyMaterials(subjectIDs: subjectIDs)
        guard shouldPersistMutationResult() else {
            throw MutationPersistenceError.invalidatedAccountGeneration
        }
        if let subjectIDs {
            try persistenceManager.replaceStudyMaterials(
                materials,
                forRequestedSubjectIDs: subjectIDs
            )
        } else {
            try persistenceManager.saveStudyMaterials(materials)
        }
    }

    public func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        persistenceManager.fetchStudyMaterial(subjectID: subjectID)
    }

    public func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        let saved = try await api.upsertStudyMaterial(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms
        )
        let snapshot = StudyMaterialSnapshot(
            subjectID: saved.data.subjectID,
            meaningNote: saved.data.meaningNote,
            readingNote: saved.data.readingNote,
            meaningSynonyms: saved.data.meaningSynonyms,
            updatedAt: saved.dataUpdatedAt ?? Date()
        )
        guard shouldPersistMutationResult() else {
            throw MutationPersistenceError.invalidatedAccountGeneration
        }
        try persistenceManager.saveStudyMaterialSnapshot(snapshot)
        return snapshot
    }
}
