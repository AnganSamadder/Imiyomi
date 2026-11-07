import Foundation

/// Intercepts every request in this ephemeral session; unknown destinations fail locally.
final class CommunityReaderFactoryURLProtocol: URLProtocol {
    static let state = CommunityReaderFactoryTransportState()

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let (response, data) = try Self.state.response(for: request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class CommunityReaderFactoryTransportState: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private var fails = false

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        recorded = []
        fails = false
    }

    func setFailure(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        fails = value
    }

    func response(for request: URLRequest) throws -> (HTTPURLResponse, Data) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        guard let url = request.url, url.host == "community.example.test",
              request.httpMethod == "GET" else { throw URLError(.unsupportedURL) }
        let payload = try Self.payload(for: url.path)
        guard let response = HTTPURLResponse(
            url: url, statusCode: fails ? 503 : 200, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        ) else { throw URLError(.badServerResponse) }
        return (response, Data(payload.utf8))
    }

    private static func payload(for path: String) throws -> String {
        let topic = #"{"id":42,"slug":"factory-public-topic","title":"Factory public topic","posts_count":1}"#
        switch path {
        case "/categories.json":
            return #"{"category_list":{"categories":[{"id":7,"name":"Public category","slug":"public"}]}}"#
        case "/latest.json":
            return "{\"topic_list\":{\"topics\":[\(topic)]}}"
        case "/search.json":
            return "{\"topics\":[\(topic)]}"
        case "/t/42.json":
            return #"""
            {
              "id": 42,
              "slug": "factory-public-topic",
              "title": "Factory public topic",
              "posts_count": 1,
              "details": {
                "can_create_post": true
              },
              "post_stream": {
                "stream": [
                  301
                ],
                "posts": [
                  {
                    "id": 301,
                    "post_number": 1,
                    "username": "synthetic-reader",
                    "cooked": "<p>Synthetic public content.</p>",
                    "can_bookmark": true,
                    "actions_summary": [
                      {
                        "id": 2,
                        "can_act": true,
                        "count": 1
                      }
                    ]
                  }
                ]
              }
            }
            """#
        default:
            throw URLError(.unsupportedURL)
        }
    }
}
