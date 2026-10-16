import XCTest
import Testing
import SwiftData
@testable import WaniKaniCore

// Audited real constructors run only in the existing probed OS network-deny lane.
@MainActor
final class SubjectRepositoryTests: XCTestCase {
    func test_cancelledCacheAndEmptyReadsFailWithoutAnAPI() async throws {
        for seeded in [false, true] {
            let environment = SubjectGuardEnvironment()
            if seeded { try environment.store.saveSubjectsOrThrow([guardSubject(populated: true)]) }
            let repository = environment.repository()
            for mode in SubjectGuardRead.allCases {
                let task = Task { try await mode.read(repository) }
                task.cancel() // This MainActor turn has not yielded to the task yet.
                let failure = await caughtError { _ = try await task.value }
                XCTAssertTrue(failure is CancellationError, "\(mode), seeded: \(seeded)")
            }
        }
    }

    func test_staleSingleNeverSwallowsCancellationShapedTransportErrors() async throws {
        let errors: [Error] = [
            CancellationError(), URLError(.cancelled),
            NetworkError.unknown(CancellationError()), NetworkError.unknown(URLError(.cancelled))
        ]
        for expected in errors {
            let environment = SubjectGuardEnvironment()
            try environment.store.saveSubjectsOrThrow([guardSubject()])
            let client = SubjectGuardClient(responses: [expected])
            let repository = environment.repository(client: client)
            let savesBefore = environment.saves.count

            let failure = await caughtError { _ = try await repository.fetchSubject(id: 1) }

            XCTAssertTrue(failure is CancellationError)
            XCTAssertEqual(environment.saves.count, savesBefore)
            XCTAssertEqual(try environment.committedMeanings(), ["Original"])
            let requests = await client.queries()
            XCTAssertEqual(requests, [["ids": "1"]])
        }
    }

    func test_requiredSaveFailureCannotBecomeSuccessfulCachedFallback() async throws {
        for mode in [SubjectGuardRead.single, .batch] {
            for seedCache in [false, true] {
                for wrapsDecodeError in [false, true] {
                    let environment = SubjectGuardEnvironment()
                    if seedCache { try environment.store.saveSubjectsOrThrow([guardSubject()]) }
                    let payload = NSError(domain: "SubjectGuard.requiredSave", code: 73)
                    let expected = wrapsDecodeError
                        ? NetworkError.decodingFailed(payload) : NetworkError.unknown(payload)
                    environment.saves.error = expected
                    let client = SubjectGuardClient(responses: [guardPage([try guardSubject(meaning: "Fetched")])])
                    let repository = environment.repository(client: client)

                    let failure = await caughtError { _ = try await mode.read(repository) }

                    assertWrappedError(failure, decode: wrapsDecodeError, domain: payload.domain, code: payload.code)
                    XCTAssertEqual(try environment.committedMeanings(), seedCache ? ["Original"] : [])
                    XCTAssertFalse(environment.store.context.hasChanges)
                }
            }
        }
    }

    func test_currentCacheAndNilAPIReadsPreserveResults() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([guardSubject(populated: true)])
        let client = SubjectGuardClient(responses: [])
        let repository = environment.repository(client: client)
        let single = try await repository.fetchSubject(id: 1)
        let batch = try await repository.fetchSubjects(ids: [1, 1])
        let empty = try await repository.fetchSubjects(ids: [])
        XCTAssertEqual(single?.primaryMeaning, "Original")
        XCTAssertEqual(batch.map(\.id), [1])
        XCTAssertTrue(empty.isEmpty)
        let requests = await client.queries()
        XCTAssertTrue(requests.isEmpty)

        let offline = environment.repository()
        let missing = try await offline.fetchSubject(id: 2)
        let mixed = try await offline.fetchSubjects(ids: [2, 1, 2])
        XCTAssertNil(missing)
        XCTAssertEqual(mixed.map(\.id), [1])
    }

    func test_singleRefreshPreservesOriginalSubjectDetailRules() async throws {
        for kind in ["radical", "kanji", "vocabulary", "kana_vocabulary"] {
            for populated in [false, true] {
                let environment = SubjectGuardEnvironment()
                try environment.store.saveSubjectsOrThrow([guardSubject(kind: kind, populated: populated)])
                let client = SubjectGuardClient(responses: [
                    guardPage([try guardSubject(kind: kind, populated: true, meaning: "Fetched")])
                ])
                let result = try await environment.repository(client: client).fetchSubject(id: 1)
                let shouldFetch = kind != "radical" && !populated
                XCTAssertEqual(result?.primaryMeaning, shouldFetch ? "Fetched" : "Original")
                let requests = await client.queries()
                XCTAssertEqual(requests, shouldFetch ? [["ids": "1"]] : [])
            }
        }
    }

    func test_batchFetchOrdersMissingBeforeStaleAndPreservesRequestedProjection() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([
            guardSubject(id: 1), guardSubject(id: 2, populated: true),
            guardSubject(id: 3, kind: "vocabulary"), guardSubject(id: 4, kind: "vocabulary", populated: true),
            guardSubject(id: 5, kind: "kana_vocabulary"), guardSubject(id: 6, kind: "kana_vocabulary", populated: true),
            guardSubject(id: 7, kind: "radical")
        ])
        let client = SubjectGuardClient(responses: [guardPage([
            try guardSubject(id: 5, kind: "kana_vocabulary", populated: true),
            try guardSubject(id: 3, kind: "vocabulary", populated: true),
            try guardSubject(id: 1, populated: true)
        ])])
        let result = try await environment.repository(client: client).fetchSubjects(ids: [2, 1, 4, 3, 6, 5, 7, 99, 1])
        XCTAssertEqual(result.map(\.id), [2, 1, 4, 3, 6, 5, 7])
        let requests = await client.queries()
        XCTAssertEqual(requests, [["ids": "99,1,3,5"]])
    }

    func test_largeBatchUsesSerialHundredIDChunksAndOmitsAbsentRows() async throws {
        let environment = SubjectGuardEnvironment()
        let ids = Array((1...205).reversed())
        let chunks = [Array(ids[0..<100]), Array(ids[100..<200]), Array(ids[200..<205])]
        let pages = try chunks.map { ids in guardPage(try ids.filter { $0 != 1 }.map { try guardSubject(id: $0) }) }
        let client = SubjectGuardClient(responses: pages, holdAt: 1)
        let repository = environment.repository(client: client)
        let task = Task { try await repository.fetchSubjects(ids: ids + [205, 1]) }
        await client.waitUntilHeld()
        let heldQueries = await client.queries()
        XCTAssertEqual(heldQueries.count, 2)
        XCTAssertEqual(environment.saves.count, 1)
        let release = await client.takeRelease()
        try XCTUnwrap(release).resume()
        let result = try await task.value
        XCTAssertEqual(result.map(\.id), ids.filter { $0 != 1 })
        let queries = await client.queries()
        XCTAssertEqual(queries, chunks.map { ["ids": $0.map(String.init).joined(separator: ",")] })
        XCTAssertEqual(environment.saves.count, 3)
    }

    func test_revokedAndReleasedOwnersCannotReadReplacementCache() async throws {
        for hasAPI in [false, true] {
            for populated in [false, true] {
                let environment = SubjectGuardEnvironment()
                let client = SubjectGuardClient(responses: [])
                let repository = environment.repository(client: hasAPI ? client : nil)
                environment.owner.revision += 1
                try environment.store.saveSubjectsOrThrow([guardSubject(populated: populated, meaning: "Replacement")])
                for mode in SubjectGuardRead.allCases {
                    let failure = await caughtError { _ = try await mode.read(repository) }
                    XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
                }
                let failure = await caughtError { _ = try await repository.fetchSubject(id: 99) }
                XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
                let queries = await client.queries()
                XCTAssertTrue(queries.isEmpty)
                XCTAssertEqual(try environment.committedMeanings(), ["Replacement"])
            }
        }
        let environment = SubjectGuardEnvironment()
        var owner: SubjectGuardOwner? = SubjectGuardOwner()
        let revision = try XCTUnwrap(owner).revision
        let repository = SubjectRepository(
            persistenceManager: environment.store,
            isCurrentAccount: { [weak owner] in owner?.revision == revision }
        )
        owner = nil
        let failure = await caughtError { _ = try await repository.fetchSubjects(ids: []) }
        XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
    }

    func test_lateSuccessEmptyResponseAndErrorCannotCrossAccountReplacement() async throws {
        for mode in [SubjectGuardRead.single, .batch] {
            for seeded in [false, true] {
                let responses: [Any] = [
                    guardPage([try guardSubject(meaning: "Old response")]), guardPage([]), NetworkError.noConnection
                ]
                for response in responses {
                    let environment = SubjectGuardEnvironment()
                    if seeded { try environment.store.saveSubjectsOrThrow([guardSubject()]) }
                    let client = SubjectGuardClient(responses: [response], holdAt: 0)
                    let repository = environment.repository(client: client)
                    let task = Task { try await mode.read(repository) }
                    await client.waitUntilHeld()
                    let release = await client.takeRelease()
                    // Resume transport before cleanup without yielding this MainActor turn.
                    // Its write can resume only after the captured account has been revoked.
                    try XCTUnwrap(release).resume()
                    environment.owner.revision += 1
                    try environment.store.clearAccountData()
                    try environment.store.saveSubjectsOrThrow([guardSubject(meaning: "Replacement")])
                    let savesAfterReplacement = environment.saves.count

                    let failure = await caughtError { _ = try await task.value }

                    XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
                    XCTAssertEqual(environment.saves.count, savesAfterReplacement)
                    XCTAssertEqual(try environment.committedMeanings(), ["Replacement"])
                    let queries = await client.queries()
                    XCTAssertEqual(queries, [["ids": "1"]])
                }
            }
        }
    }

    func test_cancelledHeldHydrationCannotWriteOrFallBack() async throws {
        for mode in [SubjectGuardRead.single, .batch] {
            let responses: [Any] = [guardPage([try guardSubject(meaning: "Fetched")]), NetworkError.noConnection]
            for response in responses {
                let environment = SubjectGuardEnvironment()
                try environment.store.saveSubjectsOrThrow([guardSubject()])
                let client = SubjectGuardClient(responses: [response], holdAt: 0)
                let repository = environment.repository(client: client)
                let task = Task { try await mode.read(repository) }
                await client.waitUntilHeld()
                let release = await client.takeRelease()
                task.cancel()
                try XCTUnwrap(release).resume()

                let failure = await caughtError { _ = try await task.value }

                XCTAssertTrue(failure is CancellationError)
                XCTAssertEqual(environment.saves.count, 1)
                XCTAssertEqual(try environment.committedMeanings(), ["Original"])
            }
        }
    }

    func test_ordinaryNetworkFallbackIsConfinedToCurrentStaleSingleReads() async throws {
        let payload = NSError(domain: "SubjectGuard.remote", code: 41)
        let errors: [Error] = [
            NetworkError.noConnection, NetworkError.unauthorized, NetworkError.rateLimited(retryAfter: 30),
            NetworkError.serverError(statusCode: 503), NetworkError.decodingFailed(payload),
            NetworkError.unknown(payload), URLError(.timedOut)
        ]
        for expected in errors {
            for mode in [SubjectGuardRead.single, .batch] {
                for seeded in [false, true] {
                    let environment = SubjectGuardEnvironment()
                    if seeded { try environment.store.saveSubjectsOrThrow([guardSubject()]) }
                    let client = SubjectGuardClient(responses: [expected])
                    let repository = environment.repository(client: client)
                    let savesBefore = environment.saves.count
                    if mode == .single && seeded {
                        let result = try await mode.read(repository)
                        XCTAssertEqual(result.map(\.primaryMeaning), ["Original"])
                    } else {
                        let failure = await caughtError { _ = try await mode.read(repository) }
                        assertSameError(failure, expected: expected)
                    }
                    XCTAssertEqual(environment.saves.count, savesBefore)
                    let queries = await client.queries()
                    XCTAssertEqual(queries, [["ids": "1"]])
                }
            }
        }
    }

    func test_validationAndUnknownAdapterFailuresNeverFallBack() async throws {
        let cases: [(Any, Error)] = [
            (NetworkError.invalidURL, NetworkError.invalidURL),
            (NetworkError.requestBlockedByPolicy, NetworkError.requestBlockedByPolicy),
            (SubjectGuardFailure.unexpectedRequest, SubjectGuardFailure.unexpectedRequest),
            (guardPage([], next: "https://foreign.invalid/v2/subjects?page_after_id=2"), SubjectPaginationError.invalidNextURL),
            (guardPage([], next: "https://api.wanikani.com/v2/subjects?ids=1"), SubjectPaginationError.repeatedPage)
        ]
        for (response, expected) in cases {
            let environment = SubjectGuardEnvironment()
            try environment.store.saveSubjectsOrThrow([guardSubject()])
            let client = SubjectGuardClient(responses: [response])
            let repository = environment.repository(client: client)
            let failure = await caughtError { _ = try await repository.fetchSubject(id: 1) }
            assertSameError(failure, expected: expected)
            XCTAssertEqual(environment.saves.count, 1)
            XCTAssertEqual(try environment.committedMeanings(), ["Original"])
            let queries = await client.queries()
            XCTAssertEqual(queries.count, 1)
        }
    }

    func test_dirtyContextRejectsHydrationWithoutClearingPendingWork() async throws {
        for mode in [SubjectGuardRead.single, .batch] {
            let environment = SubjectGuardEnvironment()
            try environment.store.saveSubjectsOrThrow([guardSubject()])
            let client = SubjectGuardClient(responses: [guardPage([try guardSubject(meaning: "Fetched")])], holdAt: 0)
            let repository = environment.repository(client: client)
            let task = Task { try await mode.read(repository) }
            await client.waitUntilHeld()
            let pending = PersistentMeaning(meaning: "Pending", primary: false, acceptedAnswer: true)
            environment.store.context.insert(pending)
            let release = await client.takeRelease()
            try XCTUnwrap(release).resume()
            let failure = await caughtError { _ = try await task.value }
            XCTAssertEqual(failure as? ReviewAnswerPersistenceError, .dirtyPersistenceContext)
            XCTAssertEqual(environment.saves.count, 1)
            XCTAssertTrue(environment.store.context.hasChanges)
            XCTAssertEqual(pending.meaning, "Pending")
            XCTAssertEqual(try environment.committedMeanings(), ["Original"])
            try environment.store.save()
            XCTAssertEqual(try environment.committedMeanings(), ["Original", "Pending"])
        }
    }

    func test_laterChunkFailuresKeepEarlierCommitsWithoutContinuing() async throws {
        for failsInStore in [false, true] {
            let environment = SubjectGuardEnvironment()
            let expected = NSError(domain: "SubjectGuard.chunk", code: 22)
            if failsInStore {
                environment.saves.error = expected
                environment.saves.failAt = 2
            }
            let firstPage = guardPage(try (1...100).map { try guardSubject(id: $0) })
            let response: Any = failsInStore
                ? guardPage([try guardSubject(id: 101)]) : expected
            let client = SubjectGuardClient(responses: [firstPage, response])
            let repository = environment.repository(client: client)
            let failure = await caughtError { _ = try await repository.fetchSubjects(ids: Array(1...201)) }
            assertSameError(failure, expected: expected)
            let rows = try ModelContext(environment.store.container).fetch(FetchDescriptor<PersistentSubject>())
            XCTAssertEqual(Set(rows.map(\.id)), Set(1...100))
            XCTAssertFalse(environment.store.context.hasChanges)
            let queries = await client.queries()
            XCTAssertEqual(queries.count, 2)
        }
    }

    func test_laterChunkRevocationStopsWritesAndFollowingRequests() async throws {
        let environment = SubjectGuardEnvironment()
        let client = SubjectGuardClient(responses: [
            guardPage(try (1...100).map { try guardSubject(id: $0) }),
            guardPage([try guardSubject(id: 101)])
        ], holdAt: 1)
        let repository = environment.repository(client: client)
        let task = Task { try await repository.fetchSubjects(ids: Array(1...201)) }
        await client.waitUntilHeld()
        XCTAssertEqual(environment.saves.count, 1)
        let release = await client.takeRelease()
        try XCTUnwrap(release).resume()
        environment.owner.revision += 1
        try environment.store.clearAccountData()
        try environment.store.saveSubjectsOrThrow([guardSubject(meaning: "Replacement")])
        let savesAfterReplacement = environment.saves.count
        let failure = await caughtError { _ = try await task.value }
        XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
        XCTAssertEqual(environment.saves.count, savesAfterReplacement)
        XCTAssertEqual(try environment.committedMeanings(), ["Replacement"])
        let queries = await client.queries()
        XCTAssertEqual(queries.count, 2)
    }

    func test_realLessonQueueAndRelatedReadsPreserveReplacementAccount() async throws {
        for readsQueue in [false, true] {
            let environment = SubjectGuardEnvironment()
            try environment.store.saveSubjectsOrThrow([guardSubject()])
            try environment.store.saveAssignmentsOrThrow([Assignment(
                id: 42, object: "assignment", url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: AssignmentData(createdAt: Date(timeIntervalSince1970: 100), subjectID: 1,
                                     subjectType: .kanji, srsStage: 0, unlockedAt: Date(timeIntervalSince1970: 100))
            )])
            let suite = "SubjectRepositoryTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let preferences = PreferencesManager(userDefaults: defaults)
            let coordinator = LessonAssignmentStartCoordinator()
            let client = SubjectGuardClient(responses: [guardPage([try guardSubject(meaning: "Old response")])], holdAt: 0)
            let repository = LessonSessionRepository(
                persistenceManager: environment.store,
                subjectRepository: environment.repository(client: client),
                api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token"),
                preferencesManager: preferences, assignmentStartCoordinator: coordinator,
                assignmentStartAccountScope: "original-synthetic-account"
            )
            let task = Task {
                if readsQueue { _ = try await repository.fetchLessonQueue() }
                else { _ = try await repository.fetchRelatedSubjects(ids: [1]) }
            }
            await client.waitUntilHeld()
            let release = await client.takeRelease()
            try XCTUnwrap(release).resume()
            environment.owner.revision += 1
            coordinator.invalidateAllAccountScopes()
            try environment.store.clearAccountData()
            try environment.store.saveSubjectsOrThrow([guardSubject(meaning: "Replacement")])
            let replacement = LessonSessionSnapshot(
                remainingAssignmentIDs: [84], phase: .studying, questionType: .meaning
            )
            try preferences.saveLessonSession(replacement)
            let savesAfterReplacement = environment.saves.count

            let failure = await caughtError { try await task.value }

            XCTAssertEqual(failure as? SubjectRepositoryError, .accountChanged)
            XCTAssertEqual(environment.saves.count, savesAfterReplacement)
            XCTAssertEqual(try environment.committedMeanings(), ["Replacement"])
            XCTAssertEqual(try preferences.loadLessonSession(), replacement)
        }
    }

    private func assertSameError(_ error: Error, expected: Error, file: StaticString = #filePath, line: UInt = #line) {
        switch expected {
        case NetworkError.unknown(let payload):
            assertWrappedError(error, decode: false, domain: (payload as NSError).domain,
                               code: (payload as NSError).code, file: file, line: line)
        case NetworkError.decodingFailed(let payload):
            assertWrappedError(error, decode: true, domain: (payload as NSError).domain,
                               code: (payload as NSError).code, file: file, line: line)
        case let network as NetworkError:
            XCTAssertEqual(error as? NetworkError, network, file: file, line: line)
        default:
            XCTAssertEqual((error as NSError).domain, (expected as NSError).domain, file: file, line: line)
            XCTAssertEqual((error as NSError).code, (expected as NSError).code, file: file, line: line)
        }
    }

    private func caughtError(
        file: StaticString = #filePath, line: UInt = #line,
        _ operation: () async throws -> Void
    ) async -> Error {
        do {
            try await operation()
            XCTFail("Expected the operation to fail", file: file, line: line)
            return SubjectGuardFailure.expectedFailure
        } catch { return error }
    }

    private func assertWrappedError(
        _ error: Error, decode: Bool, domain: String, code: Int,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let payload: Error
        switch error {
        case NetworkError.unknown(let underlying) where !decode: payload = underlying
        case NetworkError.decodingFailed(let underlying) where decode: payload = underlying
        default:
            XCTFail("Wrong error wrapper: \(error)", file: file, line: line)
            return
        }
        // NetworkError equality ignores these payloads; compare their identity explicitly.
        XCTAssertEqual((payload as NSError).domain, domain, file: file, line: line)
        XCTAssertEqual((payload as NSError).code, code, file: file, line: line)
    }
}

@MainActor
struct SubjectCachedReadingContextTests {
    @Test
    func idFilteredCacheQueryReturnsOnlyRequestedRowsAndPreservesRepositoryOrder() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([
            guardSubject(id: 1), guardSubject(id: 2), guardSubject(id: 3)
        ])

        let snapshots = try environment.store.fetchCachedSubjectSnapshots(ids: [3, 1, 3, 99])
        #expect(snapshots.map(\.id).sorted() == [1, 3])
        #expect(try environment.store.fetchCachedSubjectSnapshots(ids: []).isEmpty)
        #expect(try environment.store.fetchCachedSubjectSnapshots(ids: [99]).isEmpty)
        let ordered = try await environment.repository().fetchCachedSubjects(ids: [3, 1, 3, 99])
        #expect(ordered.map(\.id) == [3, 1])
    }

    @Test
    func staleAndMissingCachedContextNeverHydratesOrCallsTheAPI() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([guardSubject()])
        let client = SubjectGuardClient(responses: [])
        let repository = environment.repository(client: client)

        let result = try await repository.fetchCachedSubjects(ids: [2, 1, 1])

        #expect(result.map(\.id) == [1])
        #expect(result.first?.primaryMeaning == "Original")
        let requests = await client.queries()
        #expect(requests.isEmpty)
    }

    @Test
    func revokedOwnerCannotReadCachedContext() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([guardSubject()])
        let repository = environment.repository()
        environment.owner.revision += 1

        await #expect(throws: SubjectRepositoryError.accountChanged) {
            try await repository.fetchCachedSubjects(ids: [1])
        }
    }

    @Test
    func cancelledCachedContextReadCannotReturnSubjects() async throws {
        let environment = SubjectGuardEnvironment()
        try environment.store.saveSubjectsOrThrow([guardSubject()])
        let repository = environment.repository()
        let operation = Task { try await repository.fetchCachedSubjects(ids: [1]) }
        operation.cancel()

        await #expect(throws: CancellationError.self) {
            try await operation.value
        }
    }
}

@MainActor
private final class SubjectGuardOwner {
    var revision = 0
}

@MainActor
private final class SubjectGuardSaves {
    var count = 0
    var error: Error?
    var failAt: Int?
}

@MainActor
private final class SubjectGuardEnvironment {
    let owner = SubjectGuardOwner()
    let saves = SubjectGuardSaves()
    let store: PersistenceManager

    init() {
        let saves = saves
        store = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { context in
                saves.count += 1
                if let error = saves.error, saves.failAt == nil || saves.failAt == saves.count { throw error }
                try context.save()
            }
        )
        store.context.autosaveEnabled = false
    }

    func repository(client: NetworkClient? = nil) -> SubjectRepository {
        let capturedRevision = owner.revision
        return SubjectRepository(
            persistenceManager: store,
            api: client.map { WaniKaniAPI(networkClient: $0, apiToken: "synthetic-subject-token") },
            isCurrentAccount: { [weak owner] in owner?.revision == capturedRevision }
        )
    }

    func committedMeanings() throws -> [String] {
        try ModelContext(store.container).fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning).sorted()
    }
}

private enum SubjectGuardRead: CaseIterable {
    case single, batch, empty

    @MainActor
    func read(_ repository: SubjectRepository) async throws -> [SubjectSnapshot] {
        switch self {
        case .single: return try await repository.fetchSubject(id: 1).map { [$0] } ?? []
        case .batch: return try await repository.fetchSubjects(ids: [1])
        case .empty: return try await repository.fetchSubjects(ids: [])
        }
    }
}

private enum SubjectGuardFailure: Error {
    case expectedFailure, unexpectedRequest, missingResponse, responseType
}

// All mutable response/gate state belongs to this actor. It has no URLSession or
// other transport fallback and deliberately ignores cancellation while held.
private actor SubjectGuardClient: NetworkClient {
    private let responses: [Any]
    private let holdAt: Int?
    private var requests: [[String: String]] = []
    private var gate: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var held = false

    init(responses: [Any], holdAt: Int? = nil) {
        self.responses = responses
        self.holdAt = holdAt
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.path == "/subjects", endpoint.method == .get,
              endpoint.body == nil,
              endpoint.headers["Authorization"] == "Bearer synthetic-subject-token" else {
            throw SubjectGuardFailure.unexpectedRequest
        }
        let index = requests.count
        requests.append(endpoint.queryParameters)
        if index == holdAt {
            held = true
            observer?.resume()
            observer = nil
            await withCheckedContinuation { gate = $0 }
        }
        guard index < responses.count else { throw SubjectGuardFailure.missingResponse }
        if let error = responses[index] as? Error { throw error }
        guard let response = responses[index] as? T else { throw SubjectGuardFailure.responseType }
        return response
    }

    func waitUntilHeld() async {
        if held { return }
        await withCheckedContinuation { observer = $0 }
    }

    func takeRelease() -> CheckedContinuation<Void, Never>? {
        defer { gate = nil }
        return gate
    }

    func queries() -> [[String: String]] { requests }
}

private func guardPage(_ subjects: [SubjectData], next: String? = nil) -> CollectionEnvelope<SubjectData> {
    CollectionEnvelope(
        object: "collection", url: "https://api.wanikani.com/v2/subjects",
        pages: CollectionPage(perPage: 100, nextURL: next, previousURL: nil),
        totalCount: subjects.count, dataUpdatedAt: nil, data: subjects
    )
}

private func guardSubject(
    id: Int = 1, kind: String = "kanji", populated: Bool = false, meaning: String = "Original"
) throws -> SubjectData {
    let data: [String: Any] = [
        "id": id, "object": kind, "url": "https://api.wanikani.com/v2/subjects/\(id)",
        "data": [
            "created_at": "2026-01-01T00:00:00Z", "level": 1, "slug": "subject-\(id)",
            "document_url": "https://www.wanikani.com/\(kind)/subject-\(id)", "characters": "一",
            "meanings": [["meaning": meaning, "primary": true, "accepted_answer": true]],
            "readings": [], "auxiliary_meanings": [], "character_images": [],
            "component_subject_ids": populated ? [500] : [], "amalgamation_subject_ids": [],
            "visually_similar_subject_ids": [], "meaning_mnemonic": populated ? "Detail" : "",
            "reading_mnemonic": "", "parts_of_speech": populated ? ["noun"] : [],
            "context_sentences": [], "pronunciation_audios": [],
            "lesson_position": id, "spaced_repetition_system_id": 1
        ]
    ]
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(SubjectData.self, from: JSONSerialization.data(withJSONObject: data))
}
