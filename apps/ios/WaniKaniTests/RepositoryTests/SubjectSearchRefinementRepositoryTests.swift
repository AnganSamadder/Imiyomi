import XCTest
@testable import WaniKaniCore

@MainActor
final class SubjectSearchRefinementRepositoryTests: XCTestCase {
    private var persistenceManager: PersistenceManager!
    private var sut: SubjectBrowserRepository!
    private var defaultsSuiteName: String!
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaultsSuiteName = "SubjectSearchRefinement-\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: defaultsSuiteName)!
        persistenceManager = PersistenceManager(inMemory: true)
        sut = SubjectBrowserRepository(persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: RepositoryReadMockClient(), apiToken: "synthetic-search-token"),
            preferencesManager: PreferencesManager(userDefaults: userDefaults), isCurrentAccount: { true })
    }

    override func tearDown() {
        sut = nil
        persistenceManager = nil
        userDefaults.removePersistentDomain(forName: defaultsSuiteName)
        userDefaults = nil
        defaultsSuiteName = nil
        super.tearDown()
    }

    func test_searchRefinementReadsCompleteCommittedCatalogBeforeCapping() async throws {
        let earlier = try (10...510).map { try SubjectSearchTestData.decoded($0, object: "radical") }
        let desired = try SubjectSearchTestData.decoded(999, object: "vocabulary")
        try persistenceManager.saveSubjectsOrThrow(earlier + [desired])
        let result = try await sut.searchSubjectResults(query: "room",
            filter: SubjectSearchFilter(type: .vocabulary, level: 3))
        XCTAssertEqual(result.subjects.map(\.id), [999])
        XCTAssertEqual(result.totalCount, 1)
        let empty = try await sut.searchSubjectResults(query: "room",
            filter: SubjectSearchFilter(type: .vocabulary, level: 2))
        XCTAssertEqual(empty.totalCount, 0)
    }

    func test_failedSearchCacheReadDoesNotBecomeEmptyOrStartNetworkFallback() async {
        let client = RepositoryReadMockClient()
        let repository = SubjectBrowserRepository(persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"),
            preferencesManager: PreferencesManager(userDefaults: userDefaults), isCurrentAccount: { true },
            readSearch: { _, _ in throw SearchReadFailure.storage })
        do {
            _ = try await repository.searchSubjectResults(query: "room")
            XCTFail("Storage failure must remain a failure.")
        } catch { XCTAssertEqual(error as? SearchReadFailure, .storage) }
        XCTAssertTrue(client.capturedEndpoints.isEmpty)
    }

    func test_retiredSearchAccountCannotReadOrDownloadEvenAnEmptyCache() async {
        let client = RepositoryReadMockClient()
        let repository = SubjectBrowserRepository(persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"),
            isCurrentAccount: { false })
        do {
            _ = try await repository.searchSubjectResults(query: "room")
            XCTFail("A retired account cannot search.")
        } catch { XCTAssertEqual(error as? SubjectRepositoryError, .accountChanged) }
        XCTAssertTrue(client.capturedEndpoints.isEmpty)
    }

    func test_accountRetiredDuringCatalogDownloadCannotRepopulateTheStore() async throws {
        let emptyStore = PersistenceManager(inMemory: true)
        let client = HeldSearchCatalogClient()
        let owner = SearchReadOwner()
        let repository = SubjectBrowserRepository(persistenceManager: emptyStore,
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"),
            isCurrentAccount: { owner.isCurrent })
        let read = Task { try await repository.searchSubjectResults(query: "room") }
        try await client.waitForRequest()
        owner.isCurrent = false
        await client.finish(try SubjectSearchTestData.page([99]))
        do {
            _ = try await read.value
            XCTFail("A retired download cannot save or publish.")
        } catch { XCTAssertEqual(error as? SubjectRepositoryError, .accountChanged) }
        XCTAssertTrue(emptyStore.fetchSubjectSnapshots().isEmpty)
    }

}

private enum SearchReadFailure: Error { case storage, requestDidNotStart, unexpectedRequest }

@MainActor
private final class SearchReadOwner { var isCurrent = true }

private actor HeldSearchCatalogClient: NetworkClient {
    private var continuation: CheckedContinuation<Data, Never>?

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.path == "/subjects", endpoint.method == .get, endpoint.body == nil else {
            throw SearchReadFailure.unexpectedRequest
        }
        let data = await withCheckedContinuation { continuation = $0 }
        return try SubjectSearchTestData.decoder().decode(T.self, from: data)
    }

    func waitForRequest() async throws {
        for _ in 0..<1_000 {
            if continuation != nil { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw SearchReadFailure.requestDidNotStart
    }

    func finish(_ data: Data) { continuation?.resume(returning: data); continuation = nil }
}
