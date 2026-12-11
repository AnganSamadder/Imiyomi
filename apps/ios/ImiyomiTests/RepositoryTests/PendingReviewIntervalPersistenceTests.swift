import XCTest
@testable import WaniKaniCore

/// Run in a normal unit host: the fixture host denies even in-memory production
/// persistence construction through ProductionDependencyConstructionAudit.
@MainActor
final class PendingReviewIntervalPersistenceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        XCTAssertTrue(URLProtocol.registerClass(PendingReviewStorageNetworkDeny.self))
    }

    override func tearDown() {
        URLProtocol.unregisterClass(PendingReviewStorageNetworkDeny.self)
        super.tearDown()
    }

    func test_pendingPersistenceRoundTrip_preservesIntervalOnInsertAndUpdate_andReadsLegacyNil() throws {
        let persistence = PersistenceManager(inMemory: true)
        let answeredAt = Date(timeIntervalSince1970: 1_777_000_000)
        let availableAt = answeredAt.addingTimeInterval(-3600)
        let legacy = PendingReviewSnapshot(
            assignmentID: 42, subjectID: 420, subjectType: "kanji", hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, updatedAt: answeredAt
        )
        try persistence.upsertPendingReview(legacy)
        XCTAssertEqual(persistence.fetchPendingReview(assignmentID: 42), legacy)
        let pending = PendingReviewSnapshot(
            assignmentID: 42, subjectID: 420, subjectType: "kanji", hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, updatedAt: answeredAt,
            originalAvailableAt: availableAt, originalSRSStage: 4
        )
        try persistence.upsertPendingReview(pending)
        XCTAssertEqual(persistence.fetchPendingReview(assignmentID: 42), pending)
        try persistence.deletePendingReview(assignmentID: 42)
        try persistence.upsertPendingReview(pending)
        XCTAssertEqual(persistence.fetchPendingReview(assignmentID: 42), pending)
    }
}

private final class PendingReviewStorageNetworkDeny: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        XCTFail("Storage verification attempted an external network request.")
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}
