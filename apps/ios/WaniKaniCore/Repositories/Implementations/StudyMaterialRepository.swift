import Foundation

@MainActor
public final class StudyMaterialRepository: StudyMaterialRepositoryProtocol {
    public enum MutationPersistenceError: Error, Sendable {
        case invalidatedAccountGeneration
    }

    private let api: WaniKaniAPI
    private let persistenceManager: PersistenceManager
    private let shouldPersistMutationResult: @MainActor @Sendable () -> Bool

    /// Creates an inactive repository for one captured account generation.
    ///
    /// `shouldPersistMutationResult` is required for all operations, including
    /// cached reads and request admission. Capture a fixed owner revision and
    /// return false after revocation or owner release. Construction starts no work.
    public init(
        api: WaniKaniAPI,
        persistenceManager: PersistenceManager,
        shouldPersistMutationResult: @escaping @MainActor @Sendable () -> Bool
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.studyMaterialRepository)
        self.api = api
        self.persistenceManager = persistenceManager
        self.shouldPersistMutationResult = shouldPersistMutationResult
    }

    public func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        try requireCurrentAccount()
        let materials: [StudyMaterial]
        do {
            materials = try await api.getStudyMaterials(subjectIDs: subjectIDs)
        } catch {
            try requireCurrentAccount()
            throw error
        }
        // No suspension separates this check from the existing MainActor write.
        try requireCurrentAccount()
        if let subjectIDs {
            try persistenceManager.replaceStudyMaterials(
                materials,
                forRequestedSubjectIDs: subjectIDs
            )
        } else {
            try persistenceManager.saveStudyMaterials(materials)
        }
        try requireCurrentAccount()
    }

    public func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try requireCurrentAccount()
        let snapshot = persistenceManager.fetchStudyMaterial(subjectID: subjectID)
        try requireCurrentAccount()
        return snapshot
    }

    public func fetchOfflineReviewSynonyms() async throws -> [Int: [String]] {
        try requireCurrentAccount()
        return try persistenceManager.fetchOfflineReviewSynonyms()
    }

    public func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        try requireCurrentAccount()
        let saved: StudyMaterial
        do {
            saved = try await api.upsertStudyMaterial(
                subjectID: subjectID,
                meaningNote: meaningNote,
                readingNote: readingNote,
                meaningSynonyms: meaningSynonyms,
                beforeWrite: { [self] in try await requireCurrentAccount() }
            )
        } catch {
            try requireCurrentAccount()
            throw error
        }
        try requireCurrentAccount()
        let snapshot = StudyMaterialSnapshot(
            subjectID: saved.data.subjectID,
            meaningNote: saved.data.meaningNote,
            readingNote: saved.data.readingNote,
            meaningSynonyms: saved.data.meaningSynonyms,
            updatedAt: saved.dataUpdatedAt ?? Date()
        )
        // The snapshot conversion and write stay in the same checked MainActor turn.
        try persistenceManager.saveStudyMaterialSnapshot(snapshot)
        try requireCurrentAccount()
        return snapshot
    }

    private func requireCurrentAccount() throws {
        try Task.checkCancellation()
        guard shouldPersistMutationResult() else {
            throw MutationPersistenceError.invalidatedAccountGeneration
        }
    }
}
