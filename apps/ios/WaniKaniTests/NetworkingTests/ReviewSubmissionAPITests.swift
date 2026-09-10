import XCTest
@testable import WaniKaniCore

final class ReviewSubmissionAPITests: XCTestCase {
    private var sut: WaniKaniAPI!
    private var mockClient: MockNetworkClient!

    override func setUp() {
        super.setUp()
        mockClient = MockNetworkClient()
        sut = WaniKaniAPI(networkClient: mockClient, apiToken: "test-token")
    }

    override func tearDown() {
        sut = nil
        mockClient = nil
        super.tearDown()
    }

    func test_submitReview_sendsCorrectPOSTBody() async throws {
        // Given
        mockClient.responses = [makeReviewSubmissionResponse()]
        let expectedCreatedAt = "2026-08-21T14:15:16.123Z"
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let createdAt = try XCTUnwrap(formatter.date(from: expectedCreatedAt))

        // When
        _ = try await sut.submitReview(
            assignmentID: 456,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )

        // Then
        let endpoint = mockClient.capturedEndpoints[0]
        XCTAssertEqual(endpoint.path, "/reviews")
        XCTAssertEqual(endpoint.method, .post)
        XCTAssertEqual(endpoint.headers["Content-Type"], "application/json")
        let body = try XCTUnwrap(endpoint.body)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: body) as? [String: Any]
        )
        let review = try XCTUnwrap(object["review"] as? [String: Any])
        XCTAssertEqual(review["assignment_id"] as? Int, 456)
        XCTAssertEqual(review["incorrect_meaning_answers"] as? Int, 1)
        XCTAssertEqual(review["incorrect_reading_answers"] as? Int, 2)
        XCTAssertEqual(review["created_at"] as? String, expectedCreatedAt)
    }

    func test_submitReview_returnsCorrectReview() async throws {
        // Given
        mockClient.responses = [makeReviewSubmissionResponse()]
        let createdAt = Date(timeIntervalSince1970: 1_777_000_000)

        // When
        let submission = try await sut.submitReview(
            assignmentID: 456,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )

        // Then
        let review = submission.review
        XCTAssertEqual(review.data.assignmentID, 456)
        XCTAssertEqual(review.data.incorrectMeaningAnswers, 1)
        XCTAssertEqual(review.data.incorrectReadingAnswers, 2)
        XCTAssertEqual(submission.updatedAssignment.id, 456)
        XCTAssertEqual(submission.updatedAssignment.data.srsStage, 6)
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
    private func makeReviewSubmissionResponse() -> ReviewSubmissionResponse {
        ReviewSubmissionResponse(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: Date(),
            data: makeTestReviewData(),
            resourcesUpdated: ReviewResourcesUpdated(
                assignment: makeTestAssignment(id: 456, srsStage: 6)
            )
        )
    }
}
