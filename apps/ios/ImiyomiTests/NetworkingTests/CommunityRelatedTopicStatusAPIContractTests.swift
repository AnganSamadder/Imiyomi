#if !STRICT_FIXTURE_AUDIT
import Foundation
import Testing
@testable import WaniKaniCore

// Actual DTO through both public fetch paths; no app root or default auth store.
@Suite(.serialized)
struct CommunityRelatedTopicStatusAPIContractTests {
    @Test("Actual Related collection preserves public status/order and explicit legacy fallback")
    func test_fetchTopic_realRelatedAndLegacyCollections_preservesSelectionStatusAndOrder() async throws {
        let cases: [(String, String?, String, [CommunityTopic])] = [
            ("public Related", relatedRows, "[]", expectedRelated),
            ("both populated", relatedRows, suggestedRows, expectedRelated),
            ("explicit empty Related", "[]", suggestedRows, []),
            ("absent Related", nil, suggestedRows, expectedSuggested),
            ("null Related", "null", suggestedRows, expectedSuggested)
        ]
        for kind in ClientKind.allCases {
            for (name, related, suggested, expected) in cases {
                RelatedStatusTransport.state.configure(data: payload(related: related, suggested: suggested))
                let session = makeSession()
                defer { session.invalidateAndCancel() }
                let client = try makeClient(kind: kind, session: session)

                let detail = try await client.fetchTopic(id: 940_001)

                #expect(detail.topic.id == 940_001)
                #expect(detail.posts.map(\.cookedHTML) == ["<p>SYNTHETIC body</p>"])
                #expect(detail.relatedTopics == expected, "\(kind): \(name)")
                verifySingleCredentialFreeGET()
            }
        }
    }

    @Test("Malformed collection or status rejects the whole topic, including an unselected collection")
    func test_fetchTopic_malformedFooterCollectionsOrStatuses_rejectsWholePayload() async throws {
        let malformedRelated = relatedRows.replacingOccurrences(
            of: "\"closed\":true", with: "\"closed\":\"true\""
        )
        let malformedSuggested = suggestedRows.replacingOccurrences(
            of: "\"pinned\":true", with: "\"pinned\":\"true\""
        )
        let cases: [(String, String, String)] = [
            ("wrong-type Related array", "{}", suggestedRows),
            ("wrong-type Suggested array", relatedRows, "{}"),
            ("wrong-type Related status", malformedRelated, "[]"),
            ("wrong-type unselected Suggested status", relatedRows, malformedSuggested)
        ]
        for kind in ClientKind.allCases {
            for (name, related, suggested) in cases {
                RelatedStatusTransport.state.configure(data: payload(related: related, suggested: suggested))
                let session = makeSession()
                defer { session.invalidateAndCancel() }
                let client = try makeClient(kind: kind, session: session)

                await #expect(throws: DiscourseError.decodeFailure, "\(kind): \(name)") {
                    try await client.fetchTopic(id: 940_001)
                }
                verifySingleCredentialFreeGET()
            }
        }
    }

    @Test("Nested footer posters preserve chosen collection, first identity and supplied exact latest tokens")
    func test_fetchTopic_nestedFooterPosters_preservesSourceIdentityAndLatestTokens() async throws {
        let posters = #"""
        [{"description":"Most Recent Poster","extras":null,"user":{"id":940101,"username":"SYNTHETIC-first","name":"SYNTHETIC First","avatar_template":"/synthetic-first/{size}.png"}},
         {"description":"Most Recent Poster","extras":"latestish single","user":{"id":940102,"username":"SYNTHETIC-unknown"}},
         {"description":"Original Poster","extras":null,"user":{"id":940103,"username":"SYNTHETIC-null-extra"}},
         {"description":"Most Recent Poster","user":{"id":940104,"username":"SYNTHETIC-missing-extra"}},
         {"description":"Original Poster","extras":"single\tlatest\n","user":{"id":940101,"username":"SYNTHETIC-overwrite","name":"SYNTHETIC Overwrite","avatar_template":"/synthetic-overwrite/{size}.png"}}]
        """#
        let participants = [
            CommunityTopicParticipant(userID: 940_101, username: "SYNTHETIC-first",
                                      displayName: "SYNTHETIC First",
                                      avatarTemplate: "/synthetic-first/{size}.png", isLatestPoster: true),
            CommunityTopicParticipant(userID: 940_102, username: "SYNTHETIC-unknown"),
            CommunityTopicParticipant(userID: 940_103, username: "SYNTHETIC-null-extra"),
            CommunityTopicParticipant(userID: 940_104, username: "SYNTHETIC-missing-extra")
        ]
        let related = "[" + [
            footerParticipantRow(id: 940_031, posters: posters),
            footerParticipantRow(id: 940_032, posters: "null"),
            footerParticipantRow(id: 940_033, posters: nil)
        ].joined(separator: ",") + "]"
        let suggested = "[" + footerParticipantRow(id: 940_071, posters: #"""
        [{"description":"Original Poster","extras":"latest single","user":{"id":940201,"username":"SYNTHETIC-suggested"}}]
        """#) + "]"
        let expectedRelated = [
            expectedFooterParticipantRow(id: 940_031, participants: participants),
            expectedFooterParticipantRow(id: 940_032),
            expectedFooterParticipantRow(id: 940_033)
        ]
        let expectedSuggested = [expectedFooterParticipantRow(id: 940_071, participants: [
            CommunityTopicParticipant(userID: 940_201, username: "SYNTHETIC-suggested", isLatestPoster: true)
        ])]
        let cases: [(String, String?, [CommunityTopic])] = [
            ("Related owns its posters", related, expectedRelated),
            ("legacy Suggested owns only its posters", nil, expectedSuggested),
            ("explicit empty Related never borrows Suggested posters", "[]", [])
        ]
        for kind in ClientKind.allCases {
            for (name, selectedRelated, expected) in cases {
                RelatedStatusTransport.state.configure(data: payload(related: selectedRelated, suggested: suggested))
                let session = makeSession()
                defer { session.invalidateAndCancel() }
                let client = try makeClient(kind: kind, session: session)

                let detail = try await client.fetchTopic(id: 940_001)

                #expect(detail.relatedTopics == expected, "\(kind): \(name)")
                #expect(detail.posts.map(\.cookedHTML) == ["<p>SYNTHETIC body</p>"])
                verifySingleCredentialFreeGET()
            }
        }
    }

    @Test("Representative malformed nested poster fields reject the whole payload, including unselected Suggested")
    func test_fetchTopic_malformedFooterPosters_rejectsWholePayload() async throws {
        let wrongID = #"[{"user":{"id":"940101","username":"SYNTHETIC-required"}}]"#
        let wrongExtras = #"[{"extras":0,"user":{"id":940101,"username":"SYNTHETIC-optional"}}]"#
        let nullUser = #"[{"user":null}]"#
        let valid = "[" + footerParticipantRow(id: 940_031, posters: #"""
        [{"extras":"latest","user":{"id":940101,"username":"SYNTHETIC-valid"}}]
        """#) + "]"
        let cases: [(String, String, String)] = [
            ("wrong posters array", "[" + footerParticipantRow(id: 940_031, posters: "{}") + "]", "[]"),
            ("wrong required nested ID", "[" + footerParticipantRow(id: 940_031, posters: wrongID) + "]", "[]"),
            ("wrong optional extras", "[" + footerParticipantRow(id: 940_031, posters: wrongExtras) + "]", "[]"),
            ("null required user in unselected Suggested",
             valid, "[" + footerParticipantRow(id: 940_071, posters: nullUser) + "]")
        ]
        for kind in ClientKind.allCases {
            for (name, related, suggested) in cases {
                RelatedStatusTransport.state.configure(data: payload(related: related, suggested: suggested))
                let session = makeSession()
                defer { session.invalidateAndCancel() }
                let client = try makeClient(kind: kind, session: session)

                await #expect(throws: DiscourseError.decodeFailure, "\(kind): \(name)") {
                    try await client.fetchTopic(id: 940_001)
                }
                verifySingleCredentialFreeGET()
            }
        }
    }

    private func footerParticipantRow(id: Int, posters: String?) -> String {
        let postersField = posters.map { ",\"posters\":\($0)" } ?? ""
        return """
        {"id":\(id),"title":"SYNTHETIC footer \(id)","posts_count":4,"category_id":2,"closed":true,"views":0\(postersField)}
        """
    }

    private func expectedFooterParticipantRow(
        id: Int, participants: [CommunityTopicParticipant] = []
    ) -> CommunityTopic {
        CommunityTopic(id: id, title: "SYNTHETIC footer \(id)", postsCount: 4,
                       categoryID: 2, isClosed: true, viewCount: 0, participants: participants)
    }

    private enum ClientKind: CaseIterable {
        case readOnly
        case legacyPublic
    }

    private func makeClient(kind: ClientKind, session: URLSession) throws -> any DiscourseReadAPIClientProtocol {
        let baseURL = try #require(URL(string: "https://community-related-status.invalid"))
        switch kind {
        case .readOnly:
            return DiscourseReadAPIClient(baseURL: baseURL, session: session, requestPolicy: .allowAll)
        case .legacyPublic:
            return DiscourseAPIClient(
                baseURL: baseURL, session: session,
                authStore: CommunityFixtureAuthSessionRecorder(token: nil), requestPolicy: .allowAll
            )
        }
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RelatedStatusTransport.self]
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    private func verifySingleCredentialFreeGET(sourceLocation: SourceLocation = #_sourceLocation) {
        let capture = RelatedStatusTransport.state.snapshot()
        #expect(capture.requests.count == 1, sourceLocation: sourceLocation)
        #expect(capture.unexpectedRequests.isEmpty, sourceLocation: sourceLocation)
    }

    private func payload(related: String?, suggested: String) -> Data {
        let relatedField = related.map { ",\"related_topics\":\($0)" } ?? ""
        return Data("""
        {"id":940001,"title":"SYNTHETIC topic","posts_count":1,
         "post_stream":{"stream":[940011],"posts":[
          {"id":940011,"cooked":"<p>SYNTHETIC body</p>","username":"SYNTHETIC-author","post_number":1}
         ]},"suggested_topics":\(suggested)\(relatedField)}
        """.utf8)
    }

    // Only public IDs/status bits reproduce the admitted receipt. All content/counts
    // are synthetic, not a reconstruction of rounded website Views or raw API data.
    private var relatedRows: String {
        #"""
        [{"id":67575,"title":"SYNTHETIC related one","posts_count":2,"pinned":false,"closed":true,"has_accepted_answer":false,"views":19},
         {"id":20198,"title":"SYNTHETIC related two","posts_count":3,"pinned":false,"closed":true,"has_accepted_answer":false,"views":0},
         {"id":57430,"title":"SYNTHETIC related three","posts_count":4,"pinned":false,"closed":true,"has_accepted_answer":true},
         {"id":30094,"title":"SYNTHETIC related four","posts_count":5,"pinned":false,"closed":true,"has_accepted_answer":false,"views":-3},
         {"id":64332,"title":"SYNTHETIC related five","posts_count":6,"pinned":false,"closed":true,"has_accepted_answer":false,"views":31}]
        """#
    }

    private var expectedRelated: [CommunityTopic] {
        let ids = [67575, 20198, 57430, 30094, 64332]
        let names = ["one", "two", "three", "four", "five"]
        let views: [Int?] = [19, 0, nil, -3, 31]
        return ids.enumerated().map { index, id in
            CommunityTopic(
                id: id, title: "SYNTHETIC related \(names[index])", postsCount: index + 2,
                isClosed: true, isSolved: id == 57430, viewCount: views[index]
            )
        }
    }

    private var suggestedRows: String {
        #"""
        [{"id":940071,"title":"SYNTHETIC suggested supplied","posts_count":7,"pinned":true,"closed":false,"has_accepted_answer":true,"views":5},
         {"id":940072,"title":"SYNTHETIC suggested missing","posts_count":8},
         {"id":940073,"title":"SYNTHETIC suggested null","posts_count":9,"pinned":null,"closed":null,"has_accepted_answer":null}]
        """#
    }

    private var expectedSuggested: [CommunityTopic] {
        [
            CommunityTopic(id: 940_071, title: "SYNTHETIC suggested supplied", postsCount: 7,
                           isPinned: true, isSolved: true, viewCount: 5),
            CommunityTopic(id: 940_072, title: "SYNTHETIC suggested missing", postsCount: 8),
            CommunityTopic(id: 940_073, title: "SYNTHETIC suggested null", postsCount: 9)
        ]
    }
}

// Synchronous URLProtocol callbacks use lock-protected state. Only this serialized
// suite configures it; each fetch is awaited before the next payload is installed.
private final class RelatedStatusTransportState: @unchecked Sendable {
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

private final class RelatedStatusTransport: URLProtocol {
    static let state = RelatedStatusTransportState()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let isExpected = request.url?.absoluteString
            == "https://community-related-status.invalid/t/940001.json"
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
