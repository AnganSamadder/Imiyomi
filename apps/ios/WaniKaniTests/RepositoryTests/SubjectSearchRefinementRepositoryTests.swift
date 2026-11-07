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

    func test_searchPagingRevalidatesCommittedCatalogAndAssignmentStage() async throws {
        try persistenceManager.saveSubjectsOrThrow(try (1...150).map { try SubjectSearchTestData.decoded($0) })
        func assignment(_ stage: Int) -> Assignment {
            Assignment(id: 101, object: "assignment", url: "", dataUpdatedAt: nil,
                data: AssignmentData(createdAt: Date(timeIntervalSince1970: 100), subjectID: 1,
                    subjectType: .kanji, srsStage: stage, startedAt: Date(timeIntervalSince1970: 100)))
        }
        persistenceManager.saveAssignments([assignment(2)])
        let first = try await sut.searchSubjectPage(query: "room", filter: .all, locale: .current, after: nil)
        XCTAssertEqual(first.subjects.count, 100)
        XCTAssertEqual(first.totalCount, 150)
        let next = try XCTUnwrap(first.pageInfo?.next)
        let second = try await sut.searchSubjectPage(query: "room", filter: .all, locale: .current, after: next)
        XCTAssertEqual(second.subjects.count, 50)
        persistenceManager.saveAssignments([assignment(3)])
        do {
            _ = try await sut.searchSubjectPage(query: "room", filter: .all, locale: .current, after: next)
            XCTFail("A stage change within the same catalog state must retire the frame.")
        } catch { XCTAssertEqual(error as? SubjectSearchPageError, .snapshotChanged) }
        let replacement = try await sut.searchSubjectPage(query: "room", filter: .all, locale: .current, after: nil)
        let replacementNext = try XCTUnwrap(replacement.pageInfo?.next)
        _ = try await sut.searchSubjectResults(query: "room")
        do {
            _ = try await sut.searchSubjectPage(query: "room", filter: .all, locale: .current, after: replacementNext)
            XCTFail("Legacy search must retire paged navigation.")
        } catch { XCTAssertEqual(error as? SubjectSearchPageError, .invalidCursor) }
    }

    func test_pageReadFailureAndEmptyContinuationNeverDownloadCatalog() async throws {
        let client = RepositoryReadMockClient()
        let probe = SearchProjectionProbe()
        let repository = SubjectBrowserRepository(persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"),
            preferencesManager: PreferencesManager(userDefaults: userDefaults), isCurrentAccount: { true },
            readSearch: { _, _ in throw SearchReadFailure.storage }, readProjection: { try await probe.read() })
        let first = try await repository.searchSubjectPage(query: "Fixture", filter: .all, locale: .current, after: nil)
        let next = try XCTUnwrap(first.pageInfo?.next)
        await probe.setFailure(true)
        do {
            _ = try await repository.searchSubjectPage(query: "Fixture", filter: .all, locale: .current, after: next)
            XCTFail("A local read error must remain a failure.")
        } catch { XCTAssertEqual(error as? SearchReadFailure, .storage) }
        await probe.setFailure(false)
        let retry = try await repository.searchSubjectPage(
            query: "Fixture", filter: .all, locale: .current, after: next)
        XCTAssertEqual(retry.pageInfo?.offset, 100)
        await probe.empty()
        do {
            _ = try await repository.searchSubjectPage(query: "Fixture", filter: .all, locale: .current, after: next)
            XCTFail("An emptied cache must retire continuation without downloading.")
        } catch { XCTAssertEqual(error as? SubjectSearchPageError, .snapshotChanged) }
        XCTAssertTrue(client.capturedEndpoints.isEmpty)
    }

    func test_accountRetiredDuringHeldProjectionCannotPublishAPage() async throws {
        let probe = SearchProjectionProbe()
        let owner = SearchReadOwner()
        let client = RepositoryReadMockClient()
        let repository = SubjectBrowserRepository(persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"),
            preferencesManager: PreferencesManager(userDefaults: userDefaults), isCurrentAccount: { owner.isCurrent },
            readSearch: { _, _ in throw SearchReadFailure.storage }, readProjection: { try await probe.read() })
        let first = try await repository.searchSubjectPage(query: "Fixture", filter: .all, locale: .current, after: nil)
        let next = try XCTUnwrap(first.pageInfo?.next)
        await probe.hold()
        let page = Task {
            try await repository.searchSubjectPage(query: "Fixture", filter: .all, locale: .current, after: next)
        }
        try await probe.waitUntilHeld()
        owner.isCurrent = false
        await probe.release()
        do {
            _ = try await page.value
            XCTFail("Retired account published a page.")
        } catch {
            XCTAssertEqual(error as? SubjectRepositoryError, .accountChanged)
        }
        XCTAssertTrue(client.capturedEndpoints.isEmpty)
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

private actor SearchProjectionProbe {
    private var subjects = HermeticHighWorkloadSubjectCatalog.subjects
    private var fails = false
    private var shouldHold = false
    private var held: CheckedContinuation<Void, Never>?
    func read() async throws -> SubjectSearchProjection {
        if fails { throw SearchReadFailure.storage }
        let projection = try SubjectSearchProjection(subjects: subjects)
        if shouldHold { shouldHold = false; await withCheckedContinuation { held = $0 } }
        return projection
    }
    func setFailure(_ value: Bool) { fails = value }
    func empty() { subjects = [] }
    func hold() { shouldHold = true }
    func release() { held?.resume(); held = nil }
    func waitUntilHeld() async throws {
        for _ in 0..<1_000 {
            if held != nil { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw SearchReadFailure.requestDidNotStart
    }
}
