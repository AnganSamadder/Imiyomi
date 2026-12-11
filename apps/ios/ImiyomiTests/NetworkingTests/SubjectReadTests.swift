import Foundation
import Testing
@testable import WaniKaniCore

// These tests construct the guarded production API. Run only in the external
// network-deny sandbox with application fixture selectors removed in that child.
struct SubjectReadTests {
    @Test func preservesFiltersAndReportsEachPage() async throws {
        let client = SubjectPageClient(pages: [
            try SubjectReadFixtures.page(ids: [1], next: "https://api.wanikani.com/v2/subjects?page_after_id=1", total: 2),
            try SubjectReadFixtures.page(ids: [2], next: nil, total: 2)
        ])
        let progress = SubjectPageProgress()
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        let subjects = try await api.getAllSubjects(
            types: [.kanji, .kanaVocabulary], levels: [1, 2],
            updatedAfter: Date(timeIntervalSince1970: 1704067200), subjectIDs: [1, 2]
        ) { subjects, total in
            await progress.append(ids: subjects.map(\.id), total: total)
        }
        #expect(subjects.map(\.id) == [1, 2])
        let requests = await client.requests
        #expect(requests.count == 2)
        #expect(requests.first?.queryParameters == [
            "types": "kanji,kana_vocabulary", "levels": "1,2", "ids": "1,2",
            "updated_after": "2024-01-01T00:00:00Z"
        ])
        #expect(requests.last?.queryParameters == ["page_after_id": "1"])
        #expect(await progress.ids == [[1], [2]])
        #expect(await progress.totals == [1, 2])
    }

    @Test(arguments: [
        "not a URL", "/v2/subjects?page_after_id=1", "http://api.wanikani.com/v2/subjects?page_after_id=1",
        "https://unexpected.invalid/v2/subjects?page_after_id=1",
        "https://api.wanikani.com:444/v2/subjects?page_after_id=1",
        "https://user@api.wanikani.com/v2/subjects?page_after_id=1",
        "https://api.wanikani.com/v2/user?page_after_id=1",
        "https://api.wanikani.com/v2/subjects/../user?page_after_id=1",
        "https://api.wanikani.com/v2/%73ubjects?page_after_id=1",
        "https://api.wanikani.com/v2/subjects?page_after_id=1#fragment",
        "https://api.wanikani.com/v2/subjects", "https://api.wanikani.com/v2/subjects?page_after_id=",
        "https://api.wanikani.com/v2/subjects?page_after_id",
        "https://api.wanikani.com/v2/subjects?=1",
        "https://api.wanikani.com/v2/subjects?page_after_id=1&page_after_id=2"
    ])
    func rejectsInvalidNextPageBeforeMakingAnotherRequest(_ next: String) async throws {
        let client = SubjectPageClient(pages: [try SubjectReadFixtures.page(ids: [1], next: next)])
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        await #expect(throws: SubjectPaginationError.invalidNextURL) {
            try await api.getAllSubjects()
        }
        #expect(await client.requests.count == 1)
    }

    @Test func detectsEquivalentRepeatedPagesDespiteQueryOrderAndEncoding() async throws {
        let client = SubjectPageClient(pages: [
            try SubjectReadFixtures.page(ids: [1], next: "https://api.wanikani.com/v2/subjects?page_after_id=1&types=kanji"),
            try SubjectReadFixtures.page(ids: [2], next: "https://api.wanikani.com:443/v2/subjects?types=%6Banji&page_after_id=1")
        ])
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        await #expect(throws: SubjectPaginationError.repeatedPage) {
            try await api.getAllSubjects()
        }
        #expect(await client.requests.count == 2)
    }

    @Test func detectsReturnToFirstFilteredRequest() async throws {
        let client = SubjectPageClient(pages: [
            try SubjectReadFixtures.page(ids: [1], next: "https://api.wanikani.com/v2/subjects?ids=1")
        ])
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        await #expect(throws: SubjectPaginationError.repeatedPage) {
            try await api.getAllSubjects(subjectIDs: [1])
        }
        #expect(await client.requests.count == 1)
    }

    @Test(arguments: [false, true])
    func cancellationFromProgressFailsTheRead(_ finalPage: Bool) async throws {
        let client = SubjectPageClient(pages: [
            try SubjectReadFixtures.page(ids: [1], next: finalPage ? nil : "https://api.wanikani.com/v2/subjects?page_after_id=1")
        ])
        let progress = SubjectPageProgress()
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        let operation = Task {
            try await api.getAllSubjects { subjects, total in
                await progress.append(ids: subjects.map(\.id), total: total)
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) {
            try await operation.value
        }
        #expect(await client.requests.count == 1)
        #expect(await progress.ids == [[1]])
        #expect(await progress.totals == [1])
    }

    @Test func discardsFinalResponseReturnedAfterCancellation() async throws {
        let client = SubjectPageClient(
            pages: [try SubjectReadFixtures.page(ids: [1], next: nil)],
            cancelBeforeReturning: true
        )
        let progress = SubjectPageProgress()
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        let operation = Task {
            try await api.getAllSubjects { subjects, total in
                await progress.append(ids: subjects.map(\.id), total: total)
            }
        }
        await #expect(throws: CancellationError.self) {
            try await operation.value
        }
        #expect(await client.requests.count == 1)
        #expect(await progress.ids.isEmpty)
        #expect(await progress.totals.isEmpty)
    }
}

private actor SubjectPageProgress {
    var ids: [[Int]] = []
    var totals: [Int] = []
    func append(ids: [Int], total: Int) {
        self.ids.append(ids)
        totals.append(total)
    }
}

private actor SubjectPageClient: NetworkClient {
    let pages: [Data]
    let cancelBeforeReturning: Bool
    var requests: [Endpoint] = []
    init(pages: [Data], cancelBeforeReturning: Bool = false) {
        self.pages = pages
        self.cancelBeforeReturning = cancelBeforeReturning
    }
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.path == "/subjects", endpoint.method == .get, endpoint.body == nil,
              endpoint.headers == ["Authorization": "Bearer synthetic-subject-token", "Wanikani-Revision": "20170710"],
              requests.count < pages.count else {
            throw SubjectFixtureError.unexpectedRequest
        }
        let page = pages[requests.count]
        requests.append(endpoint)
        let decoded = try SubjectReadFixtures.decoder().decode(T.self, from: page)
        if cancelBeforeReturning {
            // Deliberately cancel this request's task yet return its decoded response.
            // Actor isolation does not create a new task, so the API resumes cancelled.
            withUnsafeCurrentTask { $0?.cancel() }
        }
        return decoded
    }
}

private enum SubjectFixtureError: Error { case unexpectedRequest }
