import XCTest
import SwiftData
@testable import WaniKaniCore

// Real constructors require the existing probed OS network-deny lane.
@MainActor
final class SyncManagerTests: XCTestCase {
    func test_cancelledUserResponseCannotRepopulateStore() async throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.autosaveEnabled = false
        let client = HeldSyncUserClient(user: .mock())
        let suite = "SyncManagerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sync = SyncManager(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"),
            persistence: persistence,
            preferences: PreferencesManager(userDefaults: defaults)
        )
        let task = Task { try await sync.syncUser() }
        await client.waitUntilRequested()
        task.cancel()
        await client.release()

        do {
            try await task.value
            XCTFail("Cancelled sync must reject a response even when transport ignores cancellation")
        } catch is CancellationError {
            // The cancellation fence, rather than transport cooperation, rejects it.
        }
        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentUser>()), 0)
    }

    func test_emptyFullSubjectSyncCommitsCatalogDeletion() async throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.autosaveEnabled = false
        persistence.context.insert(PersistentSubject(from: syncTestSubject()))
        try persistence.save()
        let client = RepositoryReadMockClient()
        client.responses = [CollectionEnvelope<SubjectData>(
            object: "collection", url: "https://api.wanikani.com/v2/subjects",
            pages: CollectionPage(perPage: 1000, nextURL: nil, previousURL: nil),
            totalCount: 0, dataUpdatedAt: nil, data: []
        )]
        let suite = "SyncManagerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sync = SyncManager(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"),
            persistence: persistence,
            preferences: PreferencesManager(userDefaults: defaults)
        )

        try await sync.syncSubjects()

        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), 0)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), 0)
        XCTAssertFalse(persistence.context.hasChanges, "Empty replacement must commit its deletion")
    }
}

// All mutable gate state is actor-owned. Requests deliberately ignore cancellation.
private actor HeldSyncUserClient: NetworkClient {
    let user: User
    private var requested = false
    private var requestObserver: CheckedContinuation<Void, Never>?
    private var responseGate: CheckedContinuation<Void, Never>?

    init(user: User) { self.user = user }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        requested = true
        requestObserver?.resume()
        requestObserver = nil
        await withCheckedContinuation { responseGate = $0 }
        let envelope = ResourceEnvelope(
            object: "user", url: "https://api.wanikani.com/v2/user",
            dataUpdatedAt: nil, data: user
        )
        guard let response = envelope as? T else {
            throw NSError(domain: "HeldSyncUserClient", code: 1)
        }
        return response
    }

    func waitUntilRequested() async {
        if requested { return }
        await withCheckedContinuation { requestObserver = $0 }
    }

    func release() {
        responseGate?.resume()
        responseGate = nil
    }
}

func syncTestSubject() -> SubjectData {
    SubjectData(
        id: 2, object: "radical", url: "https://api.wanikani.com/v2/subjects/2",
        dataUpdatedAt: nil,
        data: .radical(RadicalData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000), level: 1,
            slug: "ground", documentURL: "https://www.wanikani.com/radicals/ground",
            characters: "一", characterImages: [],
            meanings: [Meaning(meaning: "Ground", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [], amalgamationSubjectIDs: [],
            meaningMnemonic: "Ground.", lessonPosition: 1, spacedRepetitionSystemID: 1
        ))
    )
}
