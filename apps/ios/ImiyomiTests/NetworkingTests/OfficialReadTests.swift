import XCTest
@testable import WaniKaniCore

// Run in the existing OS network-deny child lane without fixture selectors.
final class OfficialReadTests: XCTestCase {
    private var sut: WaniKaniAPI!
    private var mockClient: OfficialReadMockClient!

    override func setUp() {
        super.setUp()
        mockClient = OfficialReadMockClient()
        sut = WaniKaniAPI(networkClient: mockClient, apiToken: "test-token")
    }

    override func tearDown() {
        sut = nil
        mockClient = nil
        super.tearDown()
    }

    func test_getSummary_returnsCorrectSummary() async throws {
        // Given
        let expectedSummary = makeTestSummary()
        mockClient.responses = [expectedSummary]

        // When
        let summary = try await sut.getSummary()

        // Then
        XCTAssertEqual(summary.object, "report")
        XCTAssertEqual(summary.data.lessons.count, 1)
        XCTAssertEqual(summary.data.reviews.count, 1)
    }

    func test_getSummary_callsCorrectEndpoint() async throws {
        // Given
        mockClient.responses = [makeTestSummary()]

        // When
        _ = try await sut.getSummary()

        // Then
        XCTAssertEqual(mockClient.capturedEndpoints[0].path, "/summary")
    }

    func test_getAssignments_paginatesCorrectly() async throws {
        // Given
        let page1 = makeAssignmentCollectionEnvelope(
            assignments: [makeTestAssignment(id: 100)],
            nextURL: "https://api.wanikani.com/v2/assignments?page_after_id=100"
        )
        let page2 = makeAssignmentCollectionEnvelope(
            assignments: [makeTestAssignment(id: 101)],
            nextURL: nil
        )
        mockClient.responses = [page1, page2]

        // When
        let assignments = try await sut.getAssignments()

        // Then
        XCTAssertEqual(assignments.count, 2)
        XCTAssertEqual(assignments[0].id, 100)
        XCTAssertEqual(assignments[1].id, 101)
    }

    func test_getAssignments_withSubjectIDsFilter_sendsCorrectQueryParameter() async throws {
        // Given
        let page = makeAssignmentCollectionEnvelope(assignments: [], nextURL: nil)
        mockClient.responses = [page]

        // When
        _ = try await sut.getAssignments(subjectIDs: [1, 2, 3])

        // Then
        let queryParams = mockClient.capturedEndpoints[0].queryParameters
        XCTAssertEqual(queryParams["subject_ids"], "1,2,3")
    }

    func test_getAssignments_withDateFilters_sendsCorrectQueryParameters() async throws {
        // Given
        let page = makeAssignmentCollectionEnvelope(assignments: [], nextURL: nil)
        mockClient.responses = [page]
        let testDate = Date(timeIntervalSince1970: 1700000000)

        // When
        _ = try await sut.getAssignments(availableBefore: testDate, availableAfter: testDate)

        // Then
        let queryParams = mockClient.capturedEndpoints[0].queryParameters
        XCTAssertNotNil(queryParams["available_before"])
        XCTAssertNotNil(queryParams["available_after"])
    }

    func test_getReviews_paginatesAndPreservesUpdatedAfterFilter() async throws {
        let updatedAfter = Date(timeIntervalSince1970: 1_700_000_000)
        let page1 = makeReviewCollectionEnvelope(
            reviews: [makeTestReview(id: 21)],
            nextURL: "https://api.wanikani.com/v2/reviews?page_after_id=21"
        )
        let page2 = makeReviewCollectionEnvelope(
            reviews: [makeTestReview(id: 22)],
            nextURL: nil
        )
        mockClient.responses = [page1, page2]

        let reviews = try await sut.getReviews(updatedAfter: updatedAfter)

        XCTAssertEqual(reviews.map(\.id), [21, 22])
        XCTAssertEqual(mockClient.capturedEndpoints.map(\.path), ["/reviews", "/reviews"])
        XCTAssertNotNil(mockClient.capturedEndpoints[0].queryParameters["updated_after"])
        XCTAssertEqual(mockClient.capturedEndpoints[1].queryParameters["page_after_id"], "21")
    }

    func test_getStudyMaterials_withSubjectIDsFilter_sendsCorrectQueryParameter() async throws {
        let page = CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 1,
            dataUpdatedAt: nil,
            data: [makeTestStudyMaterial(id: 1, subjectID: 42)]
        )
        mockClient.responses = [page]

        let materials = try await sut.getStudyMaterials(subjectIDs: [42])

        XCTAssertEqual(materials.count, 1)
        XCTAssertEqual(mockClient.capturedEndpoints[0].queryParameters["subject_ids"], "42")
    }

    private func makeTestSummary() -> Summary {
        Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [LessonSummary(availableAt: Date(), subjectIDs: [1, 2, 3])],
                reviews: [ReviewSummary(availableAt: Date(), subjectIDs: [4, 5, 6])],
                nextReviewsAt: Date()
            )
        )
    }

    private func makeTestAssignment(id: Int, srsStage: Int = 5) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(id)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(),
                subjectID: 1,
                subjectType: .radical,
                srsStage: srsStage,
                availableAt: Date()
            )
        )
    }

    private func makeAssignmentCollectionEnvelope(assignments: [Assignment], nextURL: String?) -> CollectionEnvelope<Assignment> {
        CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/assignments",
            pages: CollectionPage(perPage: 500, nextURL: nextURL, previousURL: nil),
            totalCount: assignments.count,
            dataUpdatedAt: nil,
            data: assignments
        )
    }

    private func makeTestReviewData() -> ReviewData {
        ReviewData(
            createdAt: Date(),
            assignmentID: 456,
            subjectID: 1,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 5,
            endingSRSStage: 6,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2
        )
    }

    private func makeTestReview(id: Int) -> Review {
        Review(
            id: id,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/\(id)",
            dataUpdatedAt: Date(),
            data: makeTestReviewData()
        )
    }

    private func makeReviewCollectionEnvelope(reviews: [Review], nextURL: String?) -> CollectionEnvelope<Review> {
        CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/reviews",
            pages: CollectionPage(perPage: 500, nextURL: nextURL, previousURL: nil),
            totalCount: reviews.count,
            dataUpdatedAt: nil,
            data: reviews
        )
    }

    private func makeTestStudyMaterial(id: Int, subjectID: Int) -> StudyMaterial {
        StudyMaterial(
            id: id,
            object: "study_material",
            url: "https://api.wanikani.com/v2/study_materials/\(id)",
            dataUpdatedAt: Date(),
            data: StudyMaterialData(
                createdAt: Date(),
                subjectID: subjectID,
                meaningNote: nil,
                readingNote: nil,
                meaningSynonyms: []
            )
        )
    }
}

private final class OfficialReadMockClient: NetworkClient, @unchecked Sendable {
    public var responses: [Any] = []
    public var capturedEndpoints: [Endpoint] = []
    private var callIndex = 0

    public init() {}

    public func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        capturedEndpoints.append(endpoint)

        guard callIndex < responses.count else {
            throw NSError(domain: "OfficialReadMockClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "No more responses configured"])
        }

        let response = responses[callIndex]
        callIndex += 1

        if let error = response as? Error {
            throw error
        }

        guard let typedResponse = response as? T else {
            throw NSError(domain: "OfficialReadMockClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Type mismatch. Expected \(T.self), got \(type(of: response))"])
        }

        return typedResponse
    }
}
