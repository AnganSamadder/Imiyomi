import Foundation
import Testing
@testable import WaniKaniCore

// Each session intercepts every request. The adapter has no live-loading path
// or mutable process-wide handler. Keep the external OS network sandbox active.
struct SubjectReadTransportTests {
    @Test func readsOneSubjectThroughTheSourceIDsCollectionContract() async throws {
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(session: session),
                             apiToken: "synthetic-subject-token")
        let subjects = try await api.getAllSubjects(subjectIDs: [42])
        #expect(subjects.map(\.id) == [42])
        let subject = try #require(subjects.first)
        guard case .kanji(let data) = subject.data else {
            Issue.record("Expected typed kanji payload")
            return
        }
        #expect(data.characters == "かな")
        #expect(data.createdAt.timeIntervalSince1970 == 1704067200)
    }

    @Test func readsTwoHTTPPagesInOrder() async throws {
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(session: session),
                             apiToken: "synthetic-subject-token")
        let subjects = try await api.getAllSubjects()
        #expect(subjects.map(\.id) == [1, 2])
    }

    @Test func propagatesHTTPAuthorizationFailure() async throws {
        let session = makeSession(protocolClass: UnauthorizedSubjectProtocol.self)
        defer { session.invalidateAndCancel() }
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(session: session),
                             apiToken: "synthetic-subject-token")
        await #expect(throws: NetworkError.unauthorized) { try await api.getAllSubjects() }
    }

    @Test func adapterRejectsUnexpectedHostsWithoutLiveFallback() async throws {
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let client = URLSessionNetworkClient(
            baseURL: try #require(URL(string: "https://unexpected.invalid/v2")), session: session
        )
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-subject-token")
        await #expect(throws: NetworkError.noConnection) { try await api.getAllSubjects() }
    }

    private func makeSession(protocolClass: AnyClass = SubjectHTTPProtocol.self) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [protocolClass]
        return URLSession(configuration: configuration)
    }
}

private class SubjectHTTPProtocol: URLProtocol {
    class var statusCode: Int { 200 }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url,
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  components.scheme == "https", components.host == "api.wanikani.com",
                  components.port == nil, components.user == nil, components.password == nil,
                  components.path == "/v2/subjects", components.fragment == nil,
                  request.httpMethod == "GET", request.httpBody == nil, request.httpBodyStream == nil,
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-subject-token",
                  request.value(forHTTPHeaderField: "Wanikani-Revision") == "20170710",
                  request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData,
                  request.httpShouldHandleCookies == false else {
                throw URLError(.unsupportedURL)
            }
            var query: [String: String] = [:]
            for item in components.queryItems ?? [] {
                guard let value = item.value, query[item.name] == nil else {
                    throw URLError(.unsupportedURL)
                }
                query[item.name] = value
            }
            let data: Data
            switch query {
            case ["ids": "42"]:
                data = try SubjectReadFixtures.page(ids: [42], next: nil)
            case [:]:
                data = try SubjectReadFixtures.page(ids: [1],
                    next: "https://api.wanikani.com/v2/subjects?page_after_id=1", total: 2)
            case ["page_after_id": "1"]:
                data = try SubjectReadFixtures.page(ids: [2], next: nil, total: 2)
            default:
                throw URLError(.unsupportedURL)
            }
            guard let response = HTTPURLResponse(url: url, statusCode: Self.statusCode,
                                                 httpVersion: nil, headerFields: nil) else {
                throw URLError(.badServerResponse)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class UnauthorizedSubjectProtocol: SubjectHTTPProtocol {
    override class var statusCode: Int { 401 }
}
