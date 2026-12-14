import XCTest
import Testing
@testable import WaniKaniCore

final class ReviewTests: XCTestCase {

    private var decoder: JSONDecoder!

    override func setUp() {
        super.setUp()
        decoder = .wanikaniDecoder()
    }

    func test_review_decodesFromJSON() throws {
        let json = """
        {
            "id": 67890,
            "object": "review",
            "url": "https://api.wanikani.com/v2/reviews/67890",
            "data_updated_at": "2023-10-27T15:45:00.000Z",
            "data": {
                "created_at": "2023-10-27T15:45:00.000Z",
                "assignment_id": 12345,
                "subject_id": 440,
                "spaced_repetition_system_id": 1,
                "starting_srs_stage": 4,
                "ending_srs_stage": 5,
                "incorrect_meaning_answers": 0,
                "incorrect_reading_answers": 1
            }
        }
        """.data(using: .utf8)!

        let review = try decoder.decode(Review.self, from: json)

        XCTAssertEqual(review.id, 67890)
        XCTAssertEqual(review.data.assignmentID, 12345)
        XCTAssertEqual(review.data.subjectID, 440)
        XCTAssertEqual(review.data.startingSRSStage, 4)
        XCTAssertEqual(review.data.endingSRSStage, 5)
        XCTAssertTrue(review.data.didLevelUp)
        XCTAssertFalse(review.data.didLevelDown)
    }

    func test_reviewSubmission_decodesUpdatedAssignment() throws {
        let json = """
        {
            "id": 0,
            "object": "review",
            "url": "https://api.wanikani.com/v2/reviews/0",
            "data_updated_at": "2023-10-27T15:45:00.000Z",
            "data": {
                "created_at": "2023-10-27T15:45:00.000Z",
                "assignment_id": 12345,
                "subject_id": 440,
                "spaced_repetition_system_id": 1,
                "starting_srs_stage": 4,
                "ending_srs_stage": 5,
                "incorrect_meaning_answers": 0,
                "incorrect_reading_answers": 0
            },
            "resources_updated": {
                "assignment": {
                    "id": 12345,
                    "object": "assignment",
                    "url": "https://api.wanikani.com/v2/assignments/12345",
                    "data_updated_at": "2023-10-27T15:45:00.000Z",
                    "data": {
                        "created_at": "2023-01-01T00:00:00.000Z",
                        "subject_id": 440,
                        "subject_type": "kanji",
                        "srs_stage": 5,
                        "unlocked_at": "2023-01-01T00:00:00.000Z",
                        "started_at": "2023-01-01T00:00:00.000Z",
                        "passed_at": null,
                        "burned_at": null,
                        "available_at": "2023-10-28T00:00:00.000Z",
                        "resurrected_at": null,
                        "hidden": false
                    }
                }
            }
        }
        """.data(using: .utf8)!

        let response = try decoder.decode(ReviewSubmissionResponse.self, from: json)

        XCTAssertEqual(response.submission.review.data.assignmentID, 12345)
        XCTAssertEqual(response.submission.updatedAssignment.id, 12345)
        XCTAssertEqual(response.submission.updatedAssignment.data.srsStage, 5)
    }

    func test_reviewData_isCorrect_whenNoIncorrectAnswers() {
        let data = ReviewData(
            createdAt: Date(),
            assignmentID: 1,
            subjectID: 1,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 4,
            endingSRSStage: 5,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )

        XCTAssertTrue(data.isCorrect)
        XCTAssertEqual(data.totalIncorrect, 0)
    }

    func test_reviewData_isNotCorrect_whenHasIncorrectAnswers() {
        let data = ReviewData(
            createdAt: Date(),
            assignmentID: 1,
            subjectID: 1,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 4,
            endingSRSStage: 3,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2
        )

        XCTAssertFalse(data.isCorrect)
        XCTAssertEqual(data.totalIncorrect, 3)
        XCTAssertTrue(data.didLevelDown)
    }
}

struct ReviewWireTimestampTests {
    @Test(arguments: [0.123456, 0.123987, 0.999789, 0.000123])
    func test_wireTimestamp_fractionalFrozenDate_acceptsExactEncodedEcho(fraction: Double) throws {
        let date = Date(timeIntervalSince1970: 1_790_000_000 + fraction)
        let payload = makePayload(createdAt: date)
        let body = try WaniKaniAPI.reviewRequestBody(for: payload)
        let timestamp = try requestTimestamp(body)
        let accepted = try decodeAccepted(responseJSON(createdAt: timestamp))
        try #require(accepted.review.data.createdAt != payload.createdAt)

        #expect(accepted.review.id == 0)
        #expect(accepted.isCoherent(with: payload))
        // WaniKani's response format uses six fractional digits.
        let microsecondEcho = try decodeAccepted(responseJSON(
            createdAt: String(timestamp.dropLast()) + "000Z"
        ))
        #expect(microsecondEcho.isCoherent(with: payload))
        #expect(payload.createdAt == date)
        #expect(try WaniKaniAPI.reviewRequestBody(for: payload) == body)
        let restored = try JSONDecoder().decode(
            ReviewMutationPayload.self, from: JSONEncoder().encode(payload)
        )
        #expect(restored == payload)
        #expect(try WaniKaniAPI.reviewRequestBody(for: restored) == body)
    }

    @Test
    func test_wireTimestamp_exactRawFixtureDate_remainsCoherent() throws {
        let payload = makePayload(createdAt: Date(timeIntervalSince1970: 1_790_000_000.123456))
        let wireResult = try decodeAccepted(responseJSON(
            createdAt: requestTimestamp(WaniKaniAPI.reviewRequestBody(for: payload))
        ))
        let rawResult = replacingReviewDate(wireResult, with: payload.createdAt)
        #expect(rawResult.isCoherent(with: payload))
    }

    @Test(arguments: [-0.0001, 0.0001, 0.001, 1.0])
    func test_wireTimestamp_nearbyReturnedDate_isRejected(offset: Double) throws {
        let payload = makePayload(createdAt: Date(timeIntervalSince1970: 1_790_000_000.123456))
        let wireResult = try decodeAccepted(responseJSON(
            createdAt: requestTimestamp(WaniKaniAPI.reviewRequestBody(for: payload))
        ))
        let mismatched = replacingReviewDate(
            wireResult, with: wireResult.review.data.createdAt.addingTimeInterval(offset)
        )
        if abs(offset) < 0.0005 {
            let nearbyPayload = makePayload(createdAt: mismatched.review.data.createdAt)
            #expect(try requestTimestamp(WaniKaniAPI.reviewRequestBody(for: nearbyPayload))
                == requestTimestamp(WaniKaniAPI.reviewRequestBody(for: payload)))
        }
        #expect(mismatched.isCoherent(with: payload) == false)
    }

    @Test(arguments: ["assignment_id", "subject_id", "incorrect_meaning_answers",
                      "incorrect_reading_answers", "updated.id", "updated.subject_id",
                      "updated.subject_type"])
    func test_wireTimestamp_encodedEchoWithWrongResources_isRejected(field: String) throws {
        let payload = makePayload(createdAt: Date(timeIntervalSince1970: 1_790_000_000.123456))
        var json = try responseJSON(
            createdAt: requestTimestamp(WaniKaniAPI.reviewRequestBody(for: payload))
        )
        if field.hasPrefix("updated.") {
            var resources = try #require(json["resources_updated"] as? [String: Any])
            var assignment = try #require(resources["assignment"] as? [String: Any])
            if field == "updated.id" {
                assignment["id"] = payload.assignmentID + 1
            } else {
                var data = try #require(assignment["data"] as? [String: Any])
                if field == "updated.subject_id" {
                    data["subject_id"] = payload.subjectID + 1
                } else {
                    data["subject_type"] = "vocabulary"
                }
                assignment["data"] = data
            }
            resources["assignment"] = assignment
            json["resources_updated"] = resources
        } else {
            var data = try #require(json["data"] as? [String: Any])
            data[field] = try #require(data[field] as? Int) + 1
            json["data"] = data
        }
        #expect(try decodeAccepted(json).isCoherent(with: payload) == false)
    }

    private func makePayload(createdAt: Date) -> ReviewMutationPayload {
        ReviewMutationPayload(
            assignmentID: 42, subjectID: 420, subjectType: "kanji",
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, createdAt: createdAt
        )
    }

    private func requestTimestamp(_ body: Data) throws -> String {
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let review = try #require(json["review"] as? [String: Any])
        return try #require(review["created_at"] as? String)
    }

    private func responseJSON(createdAt: String) -> [String: Any] {
        [
            "id": 0, "object": "review", "url": "https://api.wanikani.com/v2/reviews/0",
            "data_updated_at": createdAt,
            "data": [
                "created_at": createdAt, "assignment_id": 42, "subject_id": 420,
                "spaced_repetition_system_id": 1, "starting_srs_stage": 4, "ending_srs_stage": 3,
                "incorrect_meaning_answers": 2, "incorrect_reading_answers": 1
            ],
            "resources_updated": [
                "assignment": [
                    "id": 42, "object": "assignment",
                    "url": "https://api.wanikani.com/v2/assignments/42",
                    "data_updated_at": createdAt,
                    "data": [
                        "created_at": "2026-01-01T00:00:00.000000Z", "subject_id": 420,
                        "subject_type": "kanji", "srs_stage": 3, "hidden": false
                    ]
                ]
            ]
        ]
    }

    private func decodeAccepted(_ json: [String: Any]) throws -> ReviewMutationAcceptedResult {
        let response = try JSONDecoder.wanikaniDecoder().decode(
            ReviewSubmissionResponse.self, from: JSONSerialization.data(withJSONObject: json)
        )
        return ReviewMutationAcceptedResult(
            review: response.submission.review, updatedAssignment: response.submission.updatedAssignment
        )
    }

    private func replacingReviewDate(
        _ result: ReviewMutationAcceptedResult, with date: Date
    ) -> ReviewMutationAcceptedResult {
        let original = result.review
        let data = original.data
        let review = Review(
            id: original.id, object: original.object, url: original.url,
            dataUpdatedAt: original.dataUpdatedAt,
            data: ReviewData(
                createdAt: date, assignmentID: data.assignmentID, subjectID: data.subjectID,
                spacedRepetitionSystemID: data.spacedRepetitionSystemID,
                startingSRSStage: data.startingSRSStage, endingSRSStage: data.endingSRSStage,
                incorrectMeaningAnswers: data.incorrectMeaningAnswers,
                incorrectReadingAnswers: data.incorrectReadingAnswers
            )
        )
        return ReviewMutationAcceptedResult(review: review, updatedAssignment: result.updatedAssignment)
    }
}
