#if !STRICT_FIXTURE_AUDIT
import Foundation
import Testing
@testable import WaniKaniCore

// Actual GET-only client, outside app fixture roots; all transport is injected.
@Suite(.serialized)
struct CommunityRelatedTopicViewsAPIContractTests {
    @Test("Topic GET preserves supplied related Views and server row identity/order")
    func test_fetchTopic_relatedViews_preservesOptionalRawCountsAndOrder() async throws {
        RelatedViewsTransport.state.configure(data: payload)
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let client = DiscourseReadAPIClient(
            baseURL: try #require(URL(string: "https://community-related-views.invalid")),
            session: session, requestPolicy: .allowAll
        )

        let detail = try await client.fetchTopic(id: 940_001)

        #expect(detail.topic.id == 940_001)
        #expect(detail.posts.map(\.cookedHTML) == ["<p>SYNTHETIC body</p>"])
        #expect(detail.relatedTopics.map(\.id) == [940_021, 940_022, 940_023, 940_024, 940_025])
        #expect(detail.relatedTopics.map(\.viewCount) == [382, 0, nil, nil, -3])
        #expect(detail.relatedTopics.map(\.postsCount) == [4, 165, 23, 7, 24])
        #expect(detail.relatedTopics.map(\.slug) == ["synthetic-one", "synthetic-two", nil, nil, nil])
        #expect(detail.relatedTopics.first?.categoryID == 7)
        #expect(detail.relatedTopics.first?.lastPostedAt == Date(timeIntervalSince1970: 1_700_000_000))
        verifySingleCredentialFreeGET()
    }

    @Test("Malformed related Views rejects the topic payload instead of fabricating a count")
    func test_fetchTopic_wrongTypeRelatedViews_rejectsWholePayload() async throws {
        let malformed = String(decoding: payload, as: UTF8.self)
            .replacingOccurrences(of: "\"views\":382", with: "\"views\":\"382\"")
        RelatedViewsTransport.state.configure(data: Data(malformed.utf8))
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let client = DiscourseReadAPIClient(
            baseURL: try #require(URL(string: "https://community-related-views.invalid")),
            session: session, requestPolicy: .allowAll
        )

        await #expect(throws: DiscourseError.decodeFailure) {
            try await client.fetchTopic(id: 940_001)
        }
        verifySingleCredentialFreeGET()
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RelatedViewsTransport.self]
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    private func verifySingleCredentialFreeGET(sourceLocation: SourceLocation = #_sourceLocation) {
        let capture = RelatedViewsTransport.state.snapshot()
        #expect(capture.requests.count == 1, sourceLocation: sourceLocation)
        #expect(capture.unexpectedRequests.isEmpty, sourceLocation: sourceLocation)
    }

    private var payload: Data {
        Data(#"""
        {"id":940001,"title":"SYNTHETIC topic","posts_count":1,
         "post_stream":{"stream":[940011],"posts":[
          {"id":940011,"cooked":"<p>SYNTHETIC body</p>","username":"SYNTHETIC-author","post_number":1}
         ]},"suggested_topics":[
          {"id":940021,"title":"SYNTHETIC one","posts_count":4,"views":382,
           "slug":"synthetic-one","category_id":7,"last_posted_at":"2023-11-14T22:13:20Z"},
          {"id":940022,"title":"SYNTHETIC two","posts_count":165,"views":0,"slug":"synthetic-two"},
          {"id":940023,"title":"SYNTHETIC missing","posts_count":23},
          {"id":940024,"title":"SYNTHETIC null","posts_count":7,"views":null},
          {"id":940025,"title":"SYNTHETIC negative","posts_count":24,"views":-3}
         ]}
        """#.utf8)
    }
}

// URLProtocol callbacks are synchronous. All shared access is lock-protected;
// this serialized suite owns configuration, and each awaited fetch finishes first.
private final class RelatedViewsTransportState: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private var requests: [URLRequest] = []
    private var unexpectedRequests: [URLRequest] = []

    func configure(data: Data) {
        lock.lock()
        defer { lock.unlock() }
        self.data = data
        requests = []
        unexpectedRequests = []
    }

    func record(_ request: URLRequest, isExpected: Bool) -> Data {
        lock.lock()
        defer { lock.unlock() }
        requests.append(request)
        if !isExpected { unexpectedRequests.append(request) }
        return data
    }

    func snapshot() -> (requests: [URLRequest], unexpectedRequests: [URLRequest]) {
        lock.lock()
        defer { lock.unlock() }
        return (requests, unexpectedRequests)
    }
}

private final class RelatedViewsTransport: URLProtocol {
    static let state = RelatedViewsTransportState()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let isExpected = request.url?.absoluteString
            == "https://community-related-views.invalid/t/940001.json"
            && request.httpMethod == "GET"
            && request.httpBody == nil && request.httpBodyStream == nil
            && request.value(forHTTPHeaderField: "Authorization") == nil
            && request.value(forHTTPHeaderField: "Cookie") == nil
            && request.value(forHTTPHeaderField: "User-Api-Key") == nil
            && request.value(forHTTPHeaderField: "Api-Key") == nil
            && request.value(forHTTPHeaderField: "Api-Username") == nil
        let data = Self.state.record(request, isExpected: isExpected)
        guard isExpected, let url = request.url,
              let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
