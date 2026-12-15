import XCTest
import SwiftData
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
        let owner = StudyMaterialGuardOwner()
        defer { withExtendedLifetime(owner) {} }
        let networkClient = StudyMaterialGuardClient(
            response: .upsert(makeStudyMaterial(subjectID: 3)), method: .post, held: true
        )
        let repository = makeRepository(networkClient, owner: owner)
        let task = Task {
            try await repository.upsertStudyMaterial(
                subjectID: 3, meaningNote: "Old account", readingNote: nil, meaningSynonyms: []
            )
        }
        await networkClient.waitUntilRequested()
        owner.revision += 1
        await networkClient.release()

        let failure = await caughtError { _ = try await task.value }
        assertInvalidated(failure)
        let persisted = persistenceManager.fetchStudyMaterial(subjectID: 3)
        XCTAssertNil(persisted)
        let endpoint = await networkClient.endpoint
        XCTAssertEqual(endpoint?.method, .post)
    }

    func test_studyMaterialSync_whenAccountGenerationInvalidates_doesNotRepopulateClearedCache() async throws {
        let owner = StudyMaterialGuardOwner()
        defer { withExtendedLifetime(owner) {} }
        let networkClient = StudyMaterialGuardClient(
            response: .collection([makeStudyMaterial(subjectID: 3)]), method: .get, held: true
        )
        let repository = makeRepository(networkClient, owner: owner)
        let task = Task { try await repository.syncStudyMaterials(subjectIDs: [3]) }
        await networkClient.waitUntilRequested()
        owner.revision += 1
        await networkClient.release()

        let failure = await caughtError { try await task.value }
        assertInvalidated(failure)
        let persisted = persistenceManager.fetchStudyMaterial(subjectID: 3)
        XCTAssertNil(persisted)
        let endpoint = await networkClient.endpoint
        XCTAssertEqual(endpoint?.method, .get)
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
            persistenceManager: persistenceManager,
            shouldPersistMutationResult: { true }
        )

        try await repository.syncStudyMaterials(subjectIDs: [3])

        let persisted = try await repository.fetchStudyMaterial(subjectID: 3)
        let unrelated = try await repository.fetchStudyMaterial(subjectID: 4)
        XCTAssertNil(persisted)
        XCTAssertEqual(unrelated?.meaningSynonyms, ["Unrelated synonym"])
        XCTAssertEqual(networkClient.capturedEndpoints.last?.method, .get)
    }

    func test_revokedOwner_cannotReadReplacementAccountCache() async throws {
        let owner = StudyMaterialGuardOwner()
        defer { withExtendedLifetime(owner) {} }
        let client = makeClient(.readHit)
        let old = makeRepository(client, owner: owner)
        try seed(note: "Account A")
        owner.revision += 1
        try persistenceManager.clearAccountData()
        try seed(note: "Account B")

        for subjectID in [3, 4] {
            assertInvalidated(await caughtError { _ = try await old.fetchStudyMaterial(subjectID: subjectID) })
        }
        let fresh = makeRepository(client, owner: owner)
        let value = try await fresh.fetchStudyMaterial(subjectID: 3)
        XCTAssertEqual(value?.meaningNote, "Account B")
        XCTAssertEqual(value?.meaningSynonyms, ["Account B"])
        let missing = try await fresh.fetchStudyMaterial(subjectID: 4)
        XCTAssertNil(missing)
        XCTAssertEqual(try committedNotes(), ["Account B"])
        let requests = await client.requestCount
        XCTAssertEqual(requests, 0)
    }

    func test_revokedOwner_rejectsEveryOperationBeforeRequestAdmission() async throws {
        try seed(note: "Current")
        for operation in StudyMaterialGuardOperation.allCases {
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let client = makeClient(operation)
            let repository = makeRepository(client, owner: owner)
            owner.revision += 1
            assertInvalidated(await caughtError { try await operation.run(repository) })
            let requests = await client.requestCount
            XCTAssertEqual(requests, 0, "Operation: \(operation)")
        }
        XCTAssertEqual(try committedNotes(), ["Current"])
    }

    func test_cancelledTask_rejectsEveryOperationBeforeRequestAdmission() async throws {
        try seed(note: "Current")
        for operation in StudyMaterialGuardOperation.allCases {
            let client = makeClient(operation)
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let repository = makeRepository(client, owner: owner)
            let task = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                try await operation.run(repository)
            }
            let failure = await caughtError { try await task.value }
            XCTAssertTrue(failure is CancellationError, "Operation: \(operation), error: \(failure)")
            let requests = await client.requestCount
            XCTAssertEqual(requests, 0, "Operation: \(operation)")
        }
        XCTAssertEqual(try committedNotes(), ["Current"])
    }

    func test_releasedOwner_rejectsEveryOperation() async {
        for operation in StudyMaterialGuardOperation.allCases {
            var owner: StudyMaterialGuardOwner? = StudyMaterialGuardOwner()
            let client = makeClient(operation)
            let repository = makeRepository(client, owner: owner!)
            owner = nil
            assertInvalidated(await caughtError { try await operation.run(repository) })
            let requests = await client.requestCount
            XCTAssertEqual(requests, 0)
        }
    }

    func test_heldResponse_afterAccountReplacement_cannotOverwriteReplacementRows() async throws {
        for operation in StudyMaterialGuardOperation.requests {
            try persistenceManager.clearAccountData()
            try seed(note: "Account A")
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let client = makeClient(operation, held: true)
            let repository = makeRepository(client, owner: owner)
            let task = Task { try await operation.run(repository) }
            await client.waitUntilRequested()
            owner.revision += 1
            try persistenceManager.clearAccountData()
            try seed(note: "Account B")
            await client.release()

            assertInvalidated(await caughtError { try await task.value })
            XCTAssertEqual(persistenceManager.fetchStudyMaterial(subjectID: 3)?.meaningNote, "Account B")
            XCTAssertEqual(try committedNotes(), ["Account B"])
        }
    }

    func test_heldEmptySync_afterAccountReplacement_cannotDeleteReplacementRows() async throws {
        for operation in StudyMaterialGuardOperation.syncs {
            try persistenceManager.clearAccountData()
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let client = StudyMaterialGuardClient(response: .collection([]), method: .get, held: true)
            let repository = makeRepository(client, owner: owner)
            let task = Task { try await operation.run(repository) }
            await client.waitUntilRequested()
            owner.revision += 1
            try seed(note: "Account B")
            await client.release()

            assertInvalidated(await caughtError { try await task.value })
            XCTAssertEqual(persistenceManager.fetchStudyMaterial(subjectID: 3)?.meaningNote, "Account B")
            XCTAssertEqual(try committedNotes(), ["Account B"])
        }
    }

    func test_heldResponse_ignoringCancellation_cannotPersistOrCompleteSuccessfully() async throws {
        for operation in StudyMaterialGuardOperation.requests {
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let client = makeClient(operation, held: true)
            let repository = makeRepository(client, owner: owner)
            let task = Task { try await operation.run(repository) }
            await client.waitUntilRequested()
            task.cancel()
            await client.release()

            let failure = await caughtError { try await task.value }
            XCTAssertTrue(failure is CancellationError, "Operation: \(operation), error: \(failure)")
            XCTAssertNil(persistenceManager.fetchStudyMaterial(subjectID: 3))
            XCTAssertEqual(try committedNotes(), [])
        }
    }

    func test_heldErrors_afterRevocation_reportAccountInvalidation() async {
        for operation in StudyMaterialGuardOperation.requests {
            for error in wrappedErrors {
                let owner = StudyMaterialGuardOwner()
                defer { withExtendedLifetime(owner) {} }
                let client = StudyMaterialGuardClient(response: .failure(error), method: operation.method, held: true)
                let repository = makeRepository(client, owner: owner)
                let task = Task { try await operation.run(repository) }
                await client.waitUntilRequested()
                owner.revision += 1
                await client.release()
                assertInvalidated(await caughtError { try await task.value })
            }
        }
    }

    func test_heldErrors_afterCancellationAndRevocation_reportCancellationFirst() async {
        for operation in StudyMaterialGuardOperation.requests {
            for revoke in [false, true] {
                let owner = StudyMaterialGuardOwner()
                defer { withExtendedLifetime(owner) {} }
                let client = StudyMaterialGuardClient(
                    response: .failure(wrappedErrors[0]), method: operation.method, held: true
                )
                let repository = makeRepository(client, owner: owner)
                let task = Task { try await operation.run(repository) }
                await client.waitUntilRequested()
                task.cancel()
                if revoke { owner.revision += 1 }
                await client.release()
                let failure = await caughtError { try await task.value }
                XCTAssertTrue(failure is CancellationError, "Operation: \(operation), error: \(failure)")
            }
        }
    }

    func test_currentRequestErrors_preserveTheirExactPayloads() async {
        let errors: [Error] = wrappedErrors + [
            NetworkError.serverError(statusCode: 503),
            NetworkError.requestBlockedByPolicy,
            OfficialReadPaginationError.repeatedPage
        ]
        for operation in StudyMaterialGuardOperation.requests {
            for expected in errors {
                let owner = StudyMaterialGuardOwner()
                defer { withExtendedLifetime(owner) {} }
                let client = StudyMaterialGuardClient(response: .failure(expected), method: operation.method)
                let repository = makeRepository(client, owner: owner)
                let actual = await caughtError { try await operation.run(repository) }
                assertSameError(actual, expected: expected)
            }
        }
    }

    func test_currentSync_preservesNilEmptyAndFilteredIDSemantics() async throws {
        for operation in StudyMaterialGuardOperation.syncs {
            try persistenceManager.clearAccountData()
            try seed(note: "Cached")
            try seed(subjectID: 4, note: "Unrelated")
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let client = StudyMaterialGuardClient(response: .collection([]), method: .get)
            let repository = makeRepository(client, owner: owner)
            try await operation.run(repository)

            let row = try await repository.fetchStudyMaterial(subjectID: 3)
            XCTAssertEqual(row?.meaningNote, operation == .syncFiltered ? nil : "Cached")
            let unrelated = try await repository.fetchStudyMaterial(subjectID: 4)
            XCTAssertEqual(unrelated?.meaningNote, "Unrelated")
            let endpoint = await client.endpoint
            XCTAssertEqual(endpoint?.queryParameters, operation == .syncFiltered ? ["subject_ids": "3"] : [:])
        }
    }

    func test_currentUpsert_preservesResponseFieldsAndRequestBody() async throws {
        let owner = StudyMaterialGuardOwner()
        defer { withExtendedLifetime(owner) {} }
        let material = StudyMaterial(
            id: 99, object: "study_material", url: "https://api.wanikani.com/v2/study_materials/99",
            dataUpdatedAt: Date(timeIntervalSince1970: 123),
            data: StudyMaterialData(createdAt: nil, subjectID: 3, meaningNote: "Returned",
                                    readingNote: nil, meaningSynonyms: ["One", "Two"])
        )
        let client = StudyMaterialGuardClient(response: .upsert(material), method: .post)
        let repository = makeRepository(client, owner: owner)
        let saved = try await repository.upsertStudyMaterial(
            subjectID: 3, meaningNote: "Sent", readingNote: nil, meaningSynonyms: ["Input"]
        )
        XCTAssertEqual(saved.subjectID, 3)
        XCTAssertEqual(saved.meaningNote, "Returned")
        XCTAssertNil(saved.readingNote)
        XCTAssertEqual(saved.meaningSynonyms, ["One", "Two"])
        XCTAssertEqual(saved.updatedAt, material.dataUpdatedAt)
        XCTAssertEqual(try committedNotes(), ["Returned"])
        let offlineSynonyms = try await repository.fetchOfflineReviewSynonyms()
        XCTAssertEqual(offlineSynonyms, [3: ["One", "Two"]])
        let endpoint = await client.endpoint
        let body = try XCTUnwrap(endpoint?.body)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: [String: Any]])
        let request = try XCTUnwrap(json["study_material"])
        XCTAssertEqual(request["subject_id"] as? Int, 3)
        XCTAssertEqual(request["meaning_note"] as? String, "Sent")
        XCTAssertTrue(request["reading_note"] is NSNull)
        XCTAssertEqual(request["meaning_synonyms"] as? [String], ["Input"])
        XCTAssertEqual(endpoint?.headers["Content-Type"], "application/json")
    }

    func test_storeFailure_escapesWithoutSuccessfulCompletion() async {
        for operation in StudyMaterialGuardOperation.requests {
            let store = makeStore { _ in throw StudyMaterialGuardFailure.save }
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let repository = makeRepository(makeClient(operation), owner: owner, store: store)
            let failure = await caughtError { try await operation.run(repository) }
            XCTAssertEqual(failure as? StudyMaterialGuardFailure, .save)
            // Ordinary writers currently leave pending changes on failure. Recovery is a separate correction.
        }
    }

    func test_cancellationDuringCommittedSave_rejectsCompletionWithoutClaimingRollback() async throws {
        for operation in StudyMaterialGuardOperation.requests {
            let store = makeStore { context in
                try context.save()
                withUnsafeCurrentTask { $0?.cancel() }
            }
            let owner = StudyMaterialGuardOwner()
            defer { withExtendedLifetime(owner) {} }
            let repository = makeRepository(makeClient(operation), owner: owner, store: store)
            let task = Task { try await operation.run(repository) }
            let failure = await caughtError { try await task.value }
            XCTAssertTrue(failure is CancellationError, "Operation: \(operation), error: \(failure)")
            let rows = try ModelContext(store.container).fetch(FetchDescriptor<PersistentStudyMaterial>())
            XCTAssertEqual(rows.map(\.meaningNote), ["Old account"])
        }
    }

    private var wrappedErrors: [Error] {
        [NetworkError.unknown(NSError(domain: "StudyMaterialGuard", code: 71)),
         NetworkError.decodingFailed(DecodingError.dataCorrupted(.init(
            codingPath: [], debugDescription: "synthetic malformed material",
            underlyingError: NSError(domain: "StudyMaterialDecode", code: 72)
         ))) ]
    }

    private func makeRepository(
        _ client: NetworkClient, owner: StudyMaterialGuardOwner, store: PersistenceManager? = nil
    ) -> StudyMaterialRepository {
        let revision = owner.revision
        return StudyMaterialRepository(
            api: WaniKaniAPI(networkClient: client, apiToken: "fixture-token"),
            persistenceManager: store ?? persistenceManager,
            shouldPersistMutationResult: { [weak owner] in owner?.revision == revision }
        )
    }

    private func makeClient(_ operation: StudyMaterialGuardOperation, held: Bool = false) -> StudyMaterialGuardClient {
        let material = makeStudyMaterial(subjectID: 3)
        return StudyMaterialGuardClient(
            response: operation == .upsert ? .upsert(material) : .collection([material]),
            method: operation.method, held: held
        )
    }

    private func makeStore(_ save: @escaping @MainActor (ModelContext) throws -> Void) -> PersistenceManager {
        PersistenceManager(inMemory: true,
                           recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
                           saveChanges: save)
    }

    private func seed(subjectID: Int = 3, note: String) throws {
        try persistenceManager.saveStudyMaterialSnapshot(StudyMaterialSnapshot(
            subjectID: subjectID, meaningNote: note, readingNote: nil,
            meaningSynonyms: [note], updatedAt: Date(timeIntervalSince1970: 1)
        ))
    }

    private func committedNotes() throws -> [String] {
        try ModelContext(persistenceManager.container).fetch(FetchDescriptor<PersistentStudyMaterial>())
            .compactMap(\.meaningNote).sorted()
    }

    private func caughtError(
        file: StaticString = #filePath, line: UInt = #line, _ body: () async throws -> Void
    ) async -> Error {
        do {
            try await body()
            XCTFail("Expected operation to fail", file: file, line: line)
            return StudyMaterialGuardFailure.expectedFailure
        } catch { return error }
    }

    private func assertInvalidated(_ error: Error, file: StaticString = #filePath, line: UInt = #line) {
        guard case StudyMaterialRepository.MutationPersistenceError.invalidatedAccountGeneration = error else {
            return XCTFail("Expected invalidated account generation, got \(error)", file: file, line: line)
        }
    }

    private func assertSameError(_ actual: Error, expected: Error, file: StaticString = #filePath, line: UInt = #line) {
        switch expected {
        case NetworkError.unknown(let expectedPayload):
            guard case NetworkError.unknown(let payload) = actual else {
                return XCTFail("Unknown wrapper changed: \(actual)", file: file, line: line)
            }
            XCTAssertEqual((payload as NSError).domain, (expectedPayload as NSError).domain, file: file, line: line)
            XCTAssertEqual((payload as NSError).code, (expectedPayload as NSError).code, file: file, line: line)
        case NetworkError.decodingFailed:
            guard case NetworkError.decodingFailed(let payload) = actual,
                  case DecodingError.dataCorrupted(let context) = payload else {
                return XCTFail("Decoding wrapper changed: \(actual)", file: file, line: line)
            }
            XCTAssertEqual(context.debugDescription, "synthetic malformed material", file: file, line: line)
            XCTAssertTrue(context.codingPath.isEmpty, file: file, line: line)
            let underlying = context.underlyingError.map { $0 as NSError }
            XCTAssertEqual(underlying?.domain, "StudyMaterialDecode", file: file, line: line)
            XCTAssertEqual(underlying?.code, 72, file: file, line: line)
        case let expected as NetworkError:
            XCTAssertEqual(actual as? NetworkError, expected, file: file, line: line)
        case let expected as OfficialReadPaginationError:
            XCTAssertEqual(actual as? OfficialReadPaginationError, expected, file: file, line: line)
        default:
            XCTFail("Missing exact error assertion", file: file, line: line)
        }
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

@MainActor
private final class StudyMaterialGuardOwner {
    var revision = 0
}

private enum StudyMaterialGuardOperation: CaseIterable {
    case readHit, readMiss, syncFiltered, syncAll, syncEmpty, upsert

    static let syncs: [Self] = [.syncFiltered, .syncAll, .syncEmpty]
    static let requests: [Self] = syncs + [.upsert]
    var method: HTTPMethod { self == .upsert ? .post : .get }

    @MainActor
    func run(_ repository: StudyMaterialRepository) async throws {
        switch self {
        case .readHit: _ = try await repository.fetchStudyMaterial(subjectID: 3)
        case .readMiss: _ = try await repository.fetchStudyMaterial(subjectID: 4)
        case .syncFiltered: try await repository.syncStudyMaterials(subjectIDs: [3])
        case .syncAll: try await repository.syncStudyMaterials(subjectIDs: nil)
        case .syncEmpty: try await repository.syncStudyMaterials(subjectIDs: [])
        case .upsert:
            _ = try await repository.upsertStudyMaterial(
                subjectID: 3, meaningNote: "Old account", readingNote: nil, meaningSynonyms: []
            )
        }
    }
}

private enum StudyMaterialGuardFailure: Error, Equatable {
    case expectedFailure, unexpectedRequest, responseType, save
}

// Mutable response/gate state belongs to this actor. No transport fallback exists.
// A held request deliberately returns or throws even when its task was cancelled.
private actor StudyMaterialGuardClient: NetworkClient {
    enum Response {
        case collection([StudyMaterial]), upsert(StudyMaterial), failure(Error)
    }

    private let response: Response
    private let method: HTTPMethod
    private let held: Bool
    private var gate: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var reachedTargetRequest = false
    private(set) var requestCount = 0
    private(set) var endpoint: Endpoint?

    init(response: Response, method: HTTPMethod, held: Bool = false) {
        self.response = response
        self.method = method
        self.held = held
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        requestCount += 1
        // Upsert now resolves the resource before the held mutation under test.
        // Keep the original gate on the write so these tests still exercise
        // account revocation/cancellation after a request may have been sent.
        if method == .post, endpoint.method == .get {
            guard requestCount == 1, endpoint.path == "/study_materials",
                  endpoint.queryParameters == ["subject_ids": "3"],
                  endpoint.headers["Authorization"] == "Bearer fixture-token" else {
                throw StudyMaterialGuardFailure.unexpectedRequest
            }
            let empty = CollectionEnvelope<StudyMaterial>(
                object: "collection", url: "https://api.wanikani.com/v2/study_materials",
                pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
                totalCount: 0, dataUpdatedAt: nil, data: []
            )
            guard let typed = empty as? T else { throw StudyMaterialGuardFailure.responseType }
            return typed
        }
        self.endpoint = endpoint
        reachedTargetRequest = true
        // Wake the observer even for an unexpected request, so it can inspect the failure.
        observer?.resume()
        observer = nil
        guard requestCount == (method == .post ? 2 : 1),
              endpoint.path == "/study_materials", endpoint.method == method,
              endpoint.headers["Authorization"] == "Bearer fixture-token",
              method == .post ? endpoint.body != nil : endpoint.body == nil else {
            throw StudyMaterialGuardFailure.unexpectedRequest
        }
        let result: Result<T, Error>
        switch response {
        case .collection(let materials):
            let value = CollectionEnvelope(
                object: "collection", url: "https://api.wanikani.com/v2/study_materials",
                pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
                totalCount: materials.count, dataUpdatedAt: nil, data: materials
            )
            guard let typed = value as? T else { throw StudyMaterialGuardFailure.responseType }
            result = .success(typed)
        case .upsert(let material):
            guard let typed = material as? T else { throw StudyMaterialGuardFailure.responseType }
            result = .success(typed)
        case .failure(let error): result = .failure(error)
        }
        if held { await withCheckedContinuation { gate = $0 } }
        return try result.get()
    }

    func waitUntilRequested() async {
        if reachedTargetRequest { return }
        await withCheckedContinuation { observer = $0 }
    }

    func release() {
        gate?.resume()
        gate = nil
    }
}
