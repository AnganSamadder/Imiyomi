import Foundation
import XCTest
@testable import WaniKaniCore

@MainActor
final class SummaryReadTests: XCTestCase {
    func testRepositoryReadsSummaryWithCapturedCredentialAndDecodesBuckets() async throws {
        let session = makeSession(SummaryLoadingProtocol.self)
        defer { session.invalidateAndCancel() }
        let repository = SummaryRepository(api: WaniKaniAPI(
            networkClient: URLSessionNetworkClient(session: session), apiToken: "synthetic-summary-token"
        ))
        let result = try await repository.fetchSummary()
        XCTAssertEqual(result.object, "report")
        XCTAssertEqual(result.data.lessons.first?.subjectIDs, [1, 2])
        XCTAssertEqual(result.data.reviews.first?.subjectIDs, [3])
        XCTAssertEqual(result.data.lessons.first?.availableAt.timeIntervalSince1970, 1704067200.125)
        XCTAssertEqual(result.data.nextReviewsAt?.timeIntervalSince1970, 1704070800)
    }

    func testSummaryDenialOccursBeforeURLLoading() async {
        let session = makeSession(ForbiddenSummaryLoadingProtocol.self)
        defer { session.invalidateAndCancel() }
        let repository = SummaryRepository(api: WaniKaniAPI(
            networkClient: URLSessionNetworkClient(session: session, requestPolicy: .denyAll),
            apiToken: "synthetic-summary-token"
        ))
        do {
            _ = try await repository.fetchSummary()
            XCTFail("Denied summary request succeeded")
        } catch {
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }
    }

    private func makeSession(_ protocolClass: URLProtocol.Type) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [protocolClass]
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }
}

/// Immutable test-only response; every request is intercepted, with no live fallback.
private class SummaryLoadingProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard request.url?.absoluteString == "https://api.wanikani.com/v2/summary",
              request.httpMethod == "GET", request.httpBody == nil, request.httpBodyStream == nil,
              request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-summary-token",
              request.value(forHTTPHeaderField: "Wanikani-Revision") == "20170710",
              request.httpShouldHandleCookies == false,
              request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData,
              let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let data = Data(#"""
        {"object":"report","url":"https://api.wanikani.com/v2/summary","data_updated_at":null,
         "data":{"lessons":[{"available_at":"2024-01-01T00:00:00.125Z","subject_ids":[1,2]}],
         "reviews":[{"available_at":"2024-01-01T01:00:00Z","subject_ids":[3]}],
         "next_reviews_at":"2024-01-01T01:00:00Z"}}
        """#.utf8)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class ForbiddenSummaryLoadingProtocol: SummaryLoadingProtocol, @unchecked Sendable {
    override func startLoading() {
        XCTFail("Denied summary request started URL loading")
        client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
    }
}
