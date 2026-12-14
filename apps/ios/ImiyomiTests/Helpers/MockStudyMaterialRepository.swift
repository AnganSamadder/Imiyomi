import Foundation
import WaniKaniCore

public final class MockStudyMaterialRepository: StudyMaterialRepositoryProtocol, @unchecked Sendable {
    public var offlineSynonyms: [Int: [String]] = [:]

    public func fetchOfflineReviewSynonyms() async throws -> [Int: [String]] { offlineSynonyms }
    public var materialsBySubjectID: [Int: StudyMaterialSnapshot] = [:]
    public var materialOnSync: StudyMaterialSnapshot?
    public var beforeUpsert: (@Sendable () async -> Void)?
    public var error: Error?
    public var syncCallCount = 0
    public var fetchedSubjectIDs: [Int] = []
    public var upsertedSubjectIDs: [Int] = []

    public init() {}

    public func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        if let error = error { throw error }
        syncCallCount += 1
        if let materialOnSync, subjectIDs?.contains(materialOnSync.subjectID) != false {
            materialsBySubjectID[materialOnSync.subjectID] = materialOnSync
        }
    }

    public func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        if let error = error { throw error }
        fetchedSubjectIDs.append(subjectID)
        return materialsBySubjectID[subjectID]
    }

    public func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        if let error = error { throw error }
        if let beforeUpsert { await beforeUpsert() }
        upsertedSubjectIDs.append(subjectID)
        let snapshot = StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date()
        )
        materialsBySubjectID[subjectID] = snapshot
        return snapshot
    }
}
