import XCTest

@testable import WaniKaniCore

final class AccountResetReadTests: XCTestCase {
    func test_rawResetSchemaPreservesNullableConfirmationAndSameLevelReset() throws {
        let raw = Data(
            """
            {"id":10,"object":"reset","data":{"created_at":"2026-10-01T00:00:00.123456Z",
            "original_level":10,"target_level":10,"confirmed_at":null}}
            """.utf8)
        let value = try JSONDecoder.wanikaniDecoder().decode(AccountReset.self, from: raw)
        XCTAssertEqual(value.id, 10)
        XCTAssertEqual(value.data.originalLevel, value.data.targetLevel)
        XCTAssertNil(value.data.confirmedAt)
        XCTAssertEqual(value.data.createdAt.timeIntervalSince1970, 1_790_812_800.123456, accuracy: 0.001)
    }

    func test_resetPagesUseExactAuthenticatedReadAndObserveBeforeLaterFailure() async throws {
        let client = MockNetworkClient()
        client.responses = [
            page([reset(10)], next: "https://api.wanikani.com/v2/resets?page_after_id=10"),
            NetworkError.serverError(statusCode: 503),
        ]
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
        var observed: [Int] = []
        do {
            _ = try await api.getResets { observed += $0.map(\.id) }
            XCTFail("A later failed page must not complete a reset scan")
        } catch { XCTAssertEqual(error as? NetworkError, .serverError(statusCode: 503)) }
        XCTAssertEqual(observed, [10])
        XCTAssertEqual(client.capturedEndpoints.map(\.path), ["/resets", "/resets"])
        XCTAssertEqual(client.capturedEndpoints.last?.queryParameters, ["page_after_id": "10"])
        for endpoint in client.capturedEndpoints {
            XCTAssertEqual(endpoint.method, .get)
            XCTAssertNil(endpoint.body)
            XCTAssertEqual(endpoint.headers["Authorization"], "Bearer synthetic-token")
            XCTAssertEqual(endpoint.headers["Wanikani-Revision"], "20170710")
        }
    }

    func test_completeResetScanKeepsAnExistingPendingIDThatBecomesConfirmed() async throws {
        let client = MockNetworkClient()
        let pending = reset(10, confirmed: false)
        let confirmed = reset(10)
        client.responses = [page([pending]), page([confirmed])]
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
        let first = try await api.getResets()
        let second = try await api.getResets()
        XCTAssertEqual(first.first?.id, second.first?.id)
        XCTAssertNil(first.first?.data.confirmedAt)
        XCTAssertNotNil(second.first?.data.confirmedAt)
        XCTAssertTrue(client.capturedEndpoints.allSatisfy { $0.queryParameters.isEmpty })
    }

    func test_hostileResetContinuationsAreRejectedBeforeAnotherRequest() async throws {
        for next in [
            "https://evil.invalid/v2/resets?page=2", "http://api.wanikani.com/v2/resets?page=2",
            "https://api.wanikani.com/v2/subjects?page=2",
            "https://secret@api.wanikani.com/v2/resets?page=2",
            "https://api.wanikani.com/v2/resets?page=2&page=3",
        ] {
            let client = MockNetworkClient()
            client.responses = [page([], next: next)]
            let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
            do {
                _ = try await api.getResets()
                XCTFail("Unsafe continuation was accepted")
            } catch { XCTAssertEqual(error as? OfficialReadPaginationError, .invalidNextURL) }
            XCTAssertEqual(client.capturedEndpoints.count, 1)
        }
    }

    func test_observationFailureStopsBeforeNextResetPage() async throws {
        let client = MockNetworkClient()
        client.responses = [page([reset(10)], next: "https://api.wanikani.com/v2/resets?page_after_id=10")]
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
        do {
            _ = try await api.getResets { _ in throw AccountResetReadError.invalidResponse }
            XCTFail("Failed durable observation must stop pagination")
        } catch { XCTAssertEqual(error as? AccountResetReadError, .invalidResponse) }
        XCTAssertEqual(client.capturedEndpoints.count, 1)
    }

    func test_repeatedResetPageAndDuplicateRecordAreRejected() async throws {
        let next = "https://api.wanikani.com/v2/resets?page_after_id=10"
        let client = MockNetworkClient()
        client.responses = [page([reset(10)], next: next), page([reset(11)], next: next)]
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
        do {
            _ = try await api.getResets()
            XCTFail("Repeated page was accepted")
        } catch { XCTAssertEqual(error as? OfficialReadPaginationError, .repeatedPage) }
        XCTAssertEqual(client.capturedEndpoints.count, 2)
        let duplicateClient = MockNetworkClient()
        duplicateClient.responses = [page([reset(10), reset(10)])]
        do {
            _ = try await WaniKaniAPI(networkClient: duplicateClient, apiToken: "synthetic-token").getResets()
            XCTFail("Duplicate reset identities must not certify a complete scan")
        } catch { XCTAssertEqual(error as? AccountResetReadError, .invalidResponse) }
    }

    private func reset(_ id: Int, confirmed: Bool = true) -> AccountReset {
        AccountReset(
            id: id, object: "reset",
            data: .init(
                createdAt: Date(timeIntervalSince1970: 100), originalLevel: 10, targetLevel: 10,
                confirmedAt: confirmed ? Date(timeIntervalSince1970: 200) : nil
            ))
    }

    private func page(_ resets: [AccountReset], next: String? = nil) -> CollectionEnvelope<AccountReset> {
        CollectionEnvelope(
            object: "collection", url: "https://api.wanikani.com/v2/resets",
            pages: CollectionPage(perPage: 500, nextURL: next, previousURL: nil), totalCount: resets.count,
            dataUpdatedAt: nil, data: resets)
    }
}
