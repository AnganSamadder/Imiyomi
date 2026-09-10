import XCTest
@testable import WaniKaniCore

@MainActor
final class StudyMaterialRepositoryTests: XCTestCase {
    private var persistenceManager: PersistenceManager!

    override func setUp() {
        super.setUp()
        persistenceManager = PersistenceManager(inMemory: true)
    }

    override func tearDown() {
        persistenceManager = nil
        super.tearDown()
    }

    func test_studyMaterialUpsert_whenAccountGenerationInvalidates_doesNotPersistReturnedMutation() async throws {
        let networkClient = RepositoryReadMockClient()
        let material = makeStudyMaterial(subjectID: 3)
        networkClient.responses = [ResourceEnvelope(
            object: material.object,
            url: material.url,
            dataUpdatedAt: material.dataUpdatedAt,
            data: material.data
        )]
        let repository = StudyMaterialRepository(
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            persistenceManager: persistenceManager,
            shouldPersistMutationResult: { false }
        )

        do {
            _ = try await repository.upsertStudyMaterial(
                subjectID: 3,
                meaningNote: "Old account",
                readingNote: nil,
                meaningSynonyms: []
            )
            XCTFail("An invalidated account response must be rejected.")
        } catch is StudyMaterialRepository.MutationPersistenceError {
            // Expected: the API response arrived after account invalidation.
        }

        let persisted = try await repository.fetchStudyMaterial(subjectID: 3)
        XCTAssertNil(persisted)
        XCTAssertEqual(networkClient.capturedEndpoints.last?.method, .post)
    }

    func test_studyMaterialSync_whenAccountGenerationInvalidates_doesNotRepopulateClearedCache() async throws {
        let networkClient = RepositoryReadMockClient()
        let material = makeStudyMaterial(subjectID: 3)
        networkClient.responses = [CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 1,
            dataUpdatedAt: nil,
            data: [material]
        )]
        let repository = StudyMaterialRepository(
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            persistenceManager: persistenceManager,
            shouldPersistMutationResult: { false }
        )

        do {
            try await repository.syncStudyMaterials(subjectIDs: [3])
            XCTFail("An invalidated account sync response must be rejected.")
        } catch is StudyMaterialRepository.MutationPersistenceError {
            // Expected: clearing won the generation race before persistence.
        }

        let persisted = try await repository.fetchStudyMaterial(subjectID: 3)
        XCTAssertNil(persisted)
        XCTAssertEqual(networkClient.capturedEndpoints.last?.method, .get)
    }

    func test_studyMaterialSync_whenFilteredResponseOmitsCachedSubject_removesStaleRow() async throws {
        try persistenceManager.saveStudyMaterialSnapshot(StudyMaterialSnapshot(
            subjectID: 3,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Stale synonym"],
            updatedAt: Date(timeIntervalSince1970: 1)
        ))
        try persistenceManager.saveStudyMaterialSnapshot(StudyMaterialSnapshot(
            subjectID: 4,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Unrelated synonym"],
            updatedAt: Date(timeIntervalSince1970: 1)
        ))
        let networkClient = RepositoryReadMockClient()
        networkClient.responses = [CollectionEnvelope<StudyMaterial>(
            object: "collection",
            url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 0,
            dataUpdatedAt: nil,
            data: []
        )]
        let repository = StudyMaterialRepository(
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            persistenceManager: persistenceManager
        )

        try await repository.syncStudyMaterials(subjectIDs: [3])

        let persisted = try await repository.fetchStudyMaterial(subjectID: 3)
        let unrelated = try await repository.fetchStudyMaterial(subjectID: 4)
        XCTAssertNil(persisted)
        XCTAssertEqual(unrelated?.meaningSynonyms, ["Unrelated synonym"])
        XCTAssertEqual(networkClient.capturedEndpoints.last?.method, .get)
    }

    private func makeStudyMaterial(subjectID: Int) -> StudyMaterial {
        StudyMaterial(
            id: 99,
            object: "study_material",
            url: "https://api.wanikani.com/v2/study_materials/99",
            dataUpdatedAt: Date(timeIntervalSince1970: 2),
            data: StudyMaterialData(
                createdAt: Date(timeIntervalSince1970: 1),
                subjectID: subjectID,
                meaningNote: "Old account",
                readingNote: nil,
                meaningSynonyms: [],
                hidden: false
            )
        )
    }
}
