import XCTest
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
        SubjectRepository(
            persistenceManager: store,
            api: client.map { WaniKaniAPI(networkClient: $0, apiToken: "synthetic-subject-token") }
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
