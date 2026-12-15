public protocol StudyMaterialRepositoryProtocol: Sendable {
    func fetchOfflineReviewSynonyms() async throws -> [Int: [String]]
    func syncStudyMaterials(subjectIDs: [Int]?) async throws
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot?
    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot
}

public extension StudyMaterialRepositoryProtocol {
    func fetchOfflineReviewSynonyms() async throws -> [Int: [String]] { [:] }
}
