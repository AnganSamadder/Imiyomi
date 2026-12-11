import Foundation
import Testing
@testable import WaniKaniCore

// These tests exercise guarded production constructors. Route this suite only
// through the verified external OS network-deny child. The finite client below
// has no URLSession, socket, fallback loader or process-global handler.
struct SubjectSearchRepositoryTests {
    @Test func firstSubmissionReadsEveryPageAndLaterSubmissionsReuseCompleteCorpus() async throws {
        let client = SearchPageClient(steps: [
            .init(query: [:], data: try SubjectSearchTestData.page([1], next: next)),
            .init(query: ["page_after_id": "1"], data: try SubjectSearchTestData.page([2]))
        ])
        let repository = makeRepository(client)
        #expect(try await repository.searchSubjectResults(query: " ").totalCount == 0)
        #expect(await client.requestCount == 0)
        let first = try await repository.searchSubjectResults(query: "room")
        #expect(first.subjects.map(\.id) == [1, 2] && first.totalCount == 2)
        let second = try await repository.searchSubjectResults(query: "へや")
        #expect(second.subjects.map(\.id) == [1, 2])
        #expect(await client.requestCount == 2)
    }

    @Test func failedSecondPageDoesNotPublishOrCachePartialCorpus() async throws {
        let client = SearchPageClient(steps: [
            .init(query: [:], data: try SubjectSearchTestData.page([1], next: next)),
            .init(query: ["page_after_id": "1"], error: .noConnection),
            .init(query: [:], data: try SubjectSearchTestData.page([2]))
        ])
        let repository = makeRepository(client)
        await #expect(throws: NetworkError.noConnection) { try await repository.searchSubjectResults(query: "room") }
        let retried = try await repository.searchSubjectResults(query: "room")
        #expect(retried.subjects.map(\.id) == [2] && retried.totalCount == 1)
        #expect(await client.requestCount == 3)
    }

    @Test func duplicateIDsRejectCorpusAndNextSubmitStartsFresh() async throws {
        let client = SearchPageClient(steps: [
            .init(query: [:], data: try SubjectSearchTestData.page([1], next: next)),
            .init(query: ["page_after_id": "1"], data: try SubjectSearchTestData.page([1])),
            .init(query: [:], data: try SubjectSearchTestData.page([2]))
        ])
        let repository = makeRepository(client)
        await #expect(throws: SubjectSearchReadError.duplicateSubjectID) {
            try await repository.searchSubjectResults(query: "room")
        }
        #expect(try await repository.searchSubjects(query: "room").map(\.id) == [2])
        #expect(await client.requestCount == 3)
    }

    @Test func cancelledFinalReadCannotBecomeAReusableCorpus() async throws {
        let client = SearchPageClient(steps: [
            .init(query: [:], data: try SubjectSearchTestData.page([1]), cancel: true),
            .init(query: [:], data: try SubjectSearchTestData.page([2]))
        ])
        let repository = makeRepository(client)
        let cancelled = Task { try await repository.searchSubjectResults(query: "room") }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(try await repository.searchSubjects(query: "room").map(\.id) == [2])
        #expect(await client.requestCount == 2)
    }

    @Test func emptyCompleteCorpusIsCachedAsASuccessfulRead() async throws {
        let client = SearchPageClient(steps: [.init(query: [:], data: try SubjectSearchTestData.page([]))])
        let repository = makeRepository(client)
        #expect(try await repository.searchSubjectResults(query: "room").totalCount == 0)
        #expect(try await repository.searchSubjectResults(query: "noun").totalCount == 0)
        #expect(await client.requestCount == 1)
    }

    private var next: String { "https://api.wanikani.com/v2/subjects?page_after_id=1" }
    private func makeRepository(_ client: SearchPageClient) -> SubjectSearchRepository {
        SubjectSearchRepository(api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-search-token"))
    }
}

private actor SearchPageClient: NetworkClient {
    struct Step: Sendable {
        let query: [String: String]
        var data: Data? = nil
        var error: NetworkError? = nil
        var cancel = false
    }
    let steps: [Step]
    private(set) var requestCount = 0
    init(steps: [Step]) { self.steps = steps }
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard requestCount < steps.count, endpoint.path == "/subjects", endpoint.method == .get,
              endpoint.body == nil,
              endpoint.headers == ["Authorization": "Bearer synthetic-search-token", "Wanikani-Revision": "20170710"]
        else { throw FixtureError.unexpectedRequest }
        let step = steps[requestCount]
        guard endpoint.queryParameters == step.query else { throw FixtureError.unexpectedRequest }
        requestCount += 1
        if let error = step.error { throw error }
        guard let data = step.data else { throw FixtureError.missingResponse }
        let decoded = try SubjectSearchTestData.decoder().decode(T.self, from: data)
        if step.cancel { withUnsafeCurrentTask { $0?.cancel() } }
        return decoded
    }
    private enum FixtureError: Error { case unexpectedRequest, missingResponse }
}
