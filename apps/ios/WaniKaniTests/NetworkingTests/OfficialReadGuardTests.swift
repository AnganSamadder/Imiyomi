import XCTest
@testable import WaniKaniCore

// Run in the existing OS network-deny child lane without fixture selectors.
final class OfficialReadGuardTests: XCTestCase {
    func test_collectionsPreserveFiltersHeadersAndPagination() async throws {
        for kind in ReadKind.allCases {
            let client = ReadGuardClient(responses: [
                kind.page(next: "https://api.wanikani.com/v2\(kind.path)?page_after_id=2"),
                kind.page(next: nil)
            ])
            try await kind.read(api(client))
            XCTAssertEqual(client.requests.count, 2)
            XCTAssertEqual(client.requests.first?.queryParameters, kind.filters)
            XCTAssertEqual(client.requests.last?.queryParameters, ["page_after_id": "2"])
            for request in client.requests {
                XCTAssertEqual(request.path, kind.path)
                XCTAssertEqual(request.method, .get)
                XCTAssertNil(request.body)
                XCTAssertEqual(request.headers, [
                    "Authorization": "Bearer synthetic-official-read-token",
                    "Wanikani-Revision": "20170710"
                ])
            }
        }
    }

    func test_collectionsRejectInvalidNextURLsBeforeAnotherRequest() async throws {
        for kind in ReadKind.allCases {
            let base = "https://api.wanikani.com/v2\(kind.path)"
            let invalid = [
                "not a URL", "/v2\(kind.path)?page_after_id=2",
                "http://api.wanikani.com/v2\(kind.path)?page_after_id=2",
                "https://unexpected.invalid/v2\(kind.path)?page_after_id=2",
                "https://api.wanikani.com:444/v2\(kind.path)?page_after_id=2",
                "https://user@api.wanikani.com/v2\(kind.path)?page_after_id=2",
                "https://api.wanikani.com/v2/user?page_after_id=2",
                "\(base)/../user?page_after_id=2",
                "https://api.wanikani.com/v2%2F\(kind.path.dropFirst())?page_after_id=2",
                "\(base)?page_after_id=2#fragment", base,
                "\(base)?page_after_id=", "\(base)?page_after_id", "\(base)?=2",
                "\(base)?page_after_id=2&page_after_id=3"
            ]
            for next in invalid {
                let client = ReadGuardClient(responses: [kind.page(next: next)])
                do {
                    try await kind.read(api(client))
                    XCTFail("Accepted invalid next URL for \(kind.path): \(next)")
                } catch {
                    XCTAssertEqual(error as? OfficialReadPaginationError, .invalidNextURL)
                }
                XCTAssertEqual(client.requests.count, 1)
            }
        }
    }

    func test_collectionsRejectEquivalentRepeatedRequests() async throws {
        for kind in ReadKind.allCases {
            let client = ReadGuardClient(responses: [
                kind.page(next: "https://api.wanikani.com/v2\(kind.path)?page_after_id=2&key=value"),
                kind.page(next: "https://api.wanikani.com:443/v2\(kind.path)?key=%76alue&page_after_id=2")
            ])
            do {
                try await kind.read(api(client))
                XCTFail("Repeated page accepted")
            } catch {
                XCTAssertEqual(error as? OfficialReadPaginationError, .repeatedPage)
            }
            XCTAssertEqual(client.requests.count, 2)
        }
    }

    func test_collectionsRejectReturnToFirstFilteredRequest() async throws {
        for kind in ReadKind.allCases {
            var components = URLComponents(string: "https://api.wanikani.com/v2\(kind.path)")!
            components.queryItems = kind.filters.sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
            let client = ReadGuardClient(responses: [kind.page(next: components.string)])
            do {
                try await kind.read(api(client))
                XCTFail("First page repeated")
            } catch {
                XCTAssertEqual(error as? OfficialReadPaginationError, .repeatedPage)
            }
            XCTAssertEqual(client.requests.count, 1)
        }
    }

    func test_collectionsHonorCancellationBeforeAndAfterRequests() async throws {
        for kind in ReadKind.allCases {
            for cancelBefore in [true, false] {
                let client = ReadGuardClient(
                    responses: [kind.page(next: nil)], cancelBeforeReturning: !cancelBefore
                )
                let sut = api(client)
                let operation = Task {
                    if cancelBefore { withUnsafeCurrentTask { $0?.cancel() } }
                    try await kind.read(sut)
                }
                do {
                    try await operation.value
                    XCTFail("Cancelled read returned successfully")
                } catch {
                    XCTAssertTrue(error is CancellationError)
                }
                XCTAssertEqual(client.requests.count, cancelBefore ? 0 : 1)
            }
        }
    }

    func test_collectionFailureDoesNotReturnPartialSuccess() async throws {
        for kind in ReadKind.allCases {
            let expected = NSError(domain: "SyntheticReadFailure", code: 7)
            let client = ReadGuardClient(responses: [
                kind.page(next: "https://api.wanikani.com/v2\(kind.path)?page_after_id=2"), expected
            ])
            do {
                try await kind.read(api(client))
                XCTFail("Second page failure was swallowed")
            } catch {
                XCTAssertEqual(error as NSError, expected)
            }
            XCTAssertEqual(client.requests.count, 2)
        }
    }

    func test_singleAssignmentPreservesSourceResourceMapping() async throws {
        let data = AssignmentData(
            createdAt: Date(timeIntervalSince1970: 1), subjectID: 40,
            subjectType: .kanji, srsStage: 5
        )
        let envelope = ResourceEnvelope(
            object: "assignment", url: "https://api.wanikani.com/v2/assignments/42",
            dataUpdatedAt: Date(timeIntervalSince1970: 2), data: data
        )
        let client = ReadGuardClient(responses: [envelope])
        let assignment = try await api(client).getAssignment(id: 42)
        XCTAssertEqual(assignment.id, 42)
        XCTAssertEqual(assignment.data, data)
        XCTAssertEqual(assignment.object, "assignment")
        XCTAssertEqual(assignment.url, "")
        XCTAssertEqual(assignment.dataUpdatedAt, envelope.dataUpdatedAt)
        XCTAssertEqual(client.requests.first?.path, "/assignments/42")
        XCTAssertEqual(client.requests.first?.method, .get)
        XCTAssertNil(client.requests.first?.body)
    }

    func test_statisticsAndProgressionsReturnTypedValues() async throws {
        let date = Date(timeIntervalSince1970: 1)
        let statistic = ReviewStatistic(
            id: 1, object: "review_statistic", url: "", dataUpdatedAt: nil,
            data: ReviewStatisticData(
                createdAt: date, subjectID: 40, subjectType: .kanji,
                meaningCorrect: 8, meaningIncorrect: 2, meaningMaxStreak: 4, meaningCurrentStreak: 1,
                readingCorrect: 9, readingIncorrect: 1, readingMaxStreak: 5, readingCurrentStreak: 3,
                percentageCorrect: 85, hidden: false
            )
        )
        let progression = LevelProgression(
            id: 2, object: "level_progression", url: "", dataUpdatedAt: nil,
            data: LevelProgressionData(
                createdAt: date, level: 4, unlockedAt: date, startedAt: date,
                passedAt: nil, completedAt: nil, abandonedAt: nil
            )
        )
        func page<T: Decodable>(_ values: [T]) -> CollectionEnvelope<T> {
            CollectionEnvelope(
                object: "collection", url: "", pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
                totalCount: values.count, dataUpdatedAt: nil, data: values
            )
        }
        let client = ReadGuardClient(responses: [page([statistic]), page([progression])])
        let sut = api(client)
        let statistics = try await sut.getReviewStatistics()
        let progressions = try await sut.getLevelProgressions()
        XCTAssertEqual(statistics, [statistic])
        XCTAssertEqual(progressions, [progression])
    }

    func test_singleReadsHonorCancellationBeforeAndAfterRequests() async throws {
        let summary = Summary(
            object: "report", url: "", dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
        let assignment = ResourceEnvelope(
            object: "assignment", url: "", dataUpdatedAt: nil,
            data: AssignmentData(createdAt: Date(timeIntervalSince1970: 1), subjectID: 1, subjectType: .kanji, srsStage: 1)
        )
        for isSummary in [true, false] {
            for cancelBefore in [true, false] {
                let response: Any = isSummary ? summary : assignment
                let client = ReadGuardClient(responses: [response], cancelBeforeReturning: !cancelBefore)
                let sut = api(client)
                let operation = Task {
                    if cancelBefore { withUnsafeCurrentTask { $0?.cancel() } }
                    if isSummary { _ = try await sut.getSummary() }
                    else { _ = try await sut.getAssignment(id: 1) }
                }
                do {
                    try await operation.value
                    XCTFail("Cancelled single read returned successfully")
                } catch {
                    XCTAssertTrue(error is CancellationError)
                }
                XCTAssertEqual(client.requests.count, cancelBefore ? 0 : 1)
            }
        }
    }

    private func api(_ client: ReadGuardClient) -> WaniKaniAPI {
        WaniKaniAPI(networkClient: client, apiToken: "synthetic-official-read-token")
    }
}

private enum ReadKind: CaseIterable {
    case assignments, reviews, statistics, progressions, materials
    var path: String {
        switch self {
        case .assignments: "/assignments"
        case .reviews: "/reviews"
        case .statistics: "/review_statistics"
        case .progressions: "/level_progressions"
        case .materials: "/study_materials"
        }
    }
    var filters: [String: String] {
        let date = "2024-01-01T00:00:00Z"
        return switch self {
        case .assignments:
            ["subject_ids": "1,2", "available_before": date, "available_after": date, "updated_after": date]
        case .reviews, .progressions: ["updated_after": date]
        case .statistics: ["subject_ids": "1,2", "subject_types": "kanji,kana_vocabulary", "updated_after": date]
        case .materials: ["subject_ids": "1,2"]
        }
    }
    func read(_ api: WaniKaniAPI) async throws {
        let date = Date(timeIntervalSince1970: 1704067200)
        switch self {
        case .assignments:
            _ = try await api.getAssignments(subjectIDs: [1, 2], availableBefore: date, availableAfter: date, updatedAfter: date)
        case .reviews: _ = try await api.getReviews(updatedAfter: date)
        case .statistics:
            _ = try await api.getReviewStatistics(subjectIDs: [1, 2], subjectTypes: [.kanji, .kanaVocabulary], updatedAfter: date)
        case .progressions: _ = try await api.getLevelProgressions(updatedAfter: date)
        case .materials: _ = try await api.getStudyMaterials(subjectIDs: [1, 2])
        }
    }
    func page(next: String?) -> Any {
        func envelope<T: Decodable>(_ type: T.Type) -> CollectionEnvelope<T> {
            CollectionEnvelope(
                object: "collection", url: "https://api.wanikani.com/v2\(path)",
                pages: CollectionPage(perPage: 500, nextURL: next, previousURL: nil),
                totalCount: 0, dataUpdatedAt: nil, data: []
            )
        }
        switch self {
        case .assignments: return envelope(Assignment.self)
        case .reviews: return envelope(Review.self)
        case .statistics: return envelope(ReviewStatistic.self)
        case .progressions: return envelope(LevelProgression.self)
        case .materials: return envelope(StudyMaterial.self)
        }
    }
}

private final class ReadGuardClient: NetworkClient, @unchecked Sendable {
    let responses: [Any]
    let cancelBeforeReturning: Bool
    var requests: [Endpoint] = []
    init(responses: [Any], cancelBeforeReturning: Bool = false) {
        self.responses = responses
        self.cancelBeforeReturning = cancelBeforeReturning
    }
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard requests.count < responses.count else { throw ReadGuardError.unexpectedRequest }
        let response = responses[requests.count]
        requests.append(endpoint)
        if let error = response as? Error { throw error }
        guard let result = response as? T else { throw ReadGuardError.typeMismatch }
        if cancelBeforeReturning { withUnsafeCurrentTask { $0?.cancel() } }
        return result
    }
}
private enum ReadGuardError: Error { case unexpectedRequest, typeMismatch }
