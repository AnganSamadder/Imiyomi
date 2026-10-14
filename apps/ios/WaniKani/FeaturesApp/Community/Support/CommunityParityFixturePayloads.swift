import Foundation
import WaniKaniCore

/// Deterministic, credential-free Community data for manual parity scenarios.
///
/// The payload intentionally contains more than five related topics, more than
/// twelve valid anchor candidates, rejected links, and one URL that Foundation
/// cannot construct. It never instantiates production authentication or transport.
enum CommunityParityFixturePayloads {
    enum RelatedParticipantProfile: Sendable {
        case baseline
        case synthetic
    }

    static let topicID = 9_001
    static let relatedTopicIDs = Array(9_101...9_107)
    private static let syntheticRelatedParticipants: [[CommunityTopicParticipant]] = [
        [
            .init(userID: 941_101, username: "SYNTHETIC-first"),
            .init(userID: 941_102, username: "SYNTHETIC-latest", isLatestPoster: true),
            .init(userID: 941_103, username: "SYNTHETIC-third")
        ],
        [
            .init(userID: 941_201, username: "SYNTHETIC-unknown-first"),
            .init(userID: 941_202, username: "SYNTHETIC-unknown-second")
        ],
        [],
        (1...7).map { offset in
            .init(
                userID: 941_400 + offset,
                username: "SYNTHETIC-overflow-\(offset)",
                isLatestPoster: offset == 7 ? true : nil
            )
        },
        [
            .init(
                userID: 941_501,
                username: "SYNTHETIC-long-identity",
                displayName: "SYNTHETIC Long Display Identity\nSecond Line With Additional Words"
            )
        ],
        [], []
    ]

    private static func relatedParticipants(
        at index: Int,
        profile: RelatedParticipantProfile
    ) -> [CommunityTopicParticipant] {
        switch profile {
        case .baseline: []
        case .synthetic: syntheticRelatedParticipants[index]
        }
    }

    // Synthetic values, not reconstructed abbreviated website counts.
    static let relatedViewCounts: [Int?] = [382, 0, nil, -3, 12_700, 1_500, 1_300]
    // Synthetic status combinations exercise responsive metadata, not live rows.
    static let relatedStatusFlags: [(pinned: Bool, closed: Bool, solved: Bool)] = [
        (true, true, true), (false, true, false), (false, false, true),
        (false, false, false), (true, false, false), (false, false, false),
        (false, true, true)
    ]
    static let allPostIDs = Array(8_001...8_006)
    static let topReplyPostIDs = [8_001, 8_005, 8_003]
    static let fixtureNow = Date(timeIntervalSince1970: 1_777_128_000)

    static let boundedLinksHTML = """
    <h2>Native rich content fixture</h2>
    <p>Hello <strong>reader</strong> <span class="mention">@fixture-user</span>
      <img class="emoji" alt=":sparkles:" src="/images/emoji/sparkles.png"></p>
    <blockquote>Fixture content is parsed locally and never executes HTML.</blockquote>
    <ul>
      <li>Semantic heading and paragraph</li>
      <li>Nested list<ul><li>Stable child item</li></ul></li>
    </ul>
    <details><summary>Fixture code <a href="/t/fixture-summary-guide/7004">Summary guide</a></summary>
      <pre><code>let safe = true
    print(safe)</code></pre>
      <details open><summary>Nested notes <a href="/t/fixture-nested-guide/7005">Nested guide</a></summary>
        <p>Nested disclosure content remains owned by the inner control.</p>
      </details>
    </details>
    <img data-fixture-symbol="doc.text.image" alt="Local fixture diagram">
    <img src="https://cdn.example.org/remote.png" alt="Remote image placeholder">
    <poll>Unsupported fixture poll</poll>
    <p>
      <a href="/t/fixture-related-1/7001/2">Related reply</a>
      <a href="/c/wanikani/10">WaniKani category</a>
      <a href="/u/fixture-user">fixture-user</a>
      <a href="/latest">Community home</a>
      <a href="https://knowledge.wanikani.com/getting-started/">Knowledge guide</a>
      <a href="/t/fixture-related-1/9101/2">Related topic reply 2</a>
      <a href="https://[broken">Malformed URL</a>
      <a href="http://community.wanikani.com/t/insecure/7002">Unsafe HTTP</a>
      <a href="https://wanikani.com.attacker.example/path">Deceptive Host</a>
      <a href="javascript:alert(1)">Script URL</a>
      <a href="https://fixture:secret@community.wanikani.com/t/private/7003">Credentialed URL</a>
      <a href="/t/fixture-related-2/7002">Second related topic</a>
      <a href="/c/feedback/11">Feedback category</a>
      <a href="https://www.tofugu.com/japanese/">Tofugu guide</a>
      <a href="https://example.org/beyond-bound">Beyond Bound</a>
    </p>
    """

    static func topicDetail(
        filter: CommunityTopicPostFilter = .all,
        relatedParticipantProfile: RelatedParticipantProfile = .baseline
    ) -> CommunityTopicDetail {
        let relatedTopics = relatedTopicIDs.enumerated().map { index, id in
            CommunityTopic(
                id: id,
                title: "Fixture related topic \(index + 1)",
                postsCount: index + 2,
                slug: "fixture-related-\(index + 1)",
                categoryID: 1,
                isPinned: relatedStatusFlags[index].pinned,
                isClosed: relatedStatusFlags[index].closed,
                isSolved: relatedStatusFlags[index].solved,
                lastPostedAt: fixtureNow.addingTimeInterval(TimeInterval(-index * 3_600)),
                viewCount: relatedViewCounts[index],
                participants: relatedParticipants(at: index, profile: relatedParticipantProfile)
            )
        }
        let topic = CommunityTopic(
            id: topicID,
            title: "Fixture navigation and links",
            postsCount: allPostIDs.count,
            slug: "fixture-navigation-and-links",
            categoryID: 10
        )
        let allPosts = allPostIDs.enumerated().map { index, id in
            CommunityPost(
                id: id,
                cookedHTML: index == 0
                    ? boundedLinksHTML
                    : "<p>Deterministic Community fixture reply \(index + 1).</p>",
                authorUsername: index == 0 ? "fixture-author" : "fixture-replier-\(index)",
                postNumber: index + 1,
                authorDisplayName: index == 0 ? "Fixture Author" : "Fixture Replier \(index)",
                replyCount: max(5 - index, 0),
                likeCount: index * 2,
                linkCount: index == 0 ? 17 : 0,
                canLike: false,
                isLiked: false,
                canBookmark: false,
                isBookmarked: false,
                canEdit: false
            )
        }
        let selectedIDs = filter == .topReplies ? topReplyPostIDs : allPostIDs
        let postsByID = Dictionary(uniqueKeysWithValues: allPosts.map { ($0.id, $0) })
        return CommunityTopicDetail(
            topic: topic,
            posts: selectedIDs.compactMap { postsByID[$0] },
            orderedPostIDs: selectedIDs,
            canReply: false,
            canEditMetadata: false,
            relatedTopics: relatedTopics
        )
    }

    static func topicDetailJSON(
        filter: CommunityTopicPostFilter = .all,
        relatedParticipantProfile: RelatedParticipantProfile = .baseline
    ) throws -> Data {
        let relatedTopics: [[String: Any]] = relatedTopicIDs.enumerated().map { index, id in
            var row: [String: Any] = [
                "id": id,
                "slug": "fixture-related-\(index + 1)",
                "title": "Fixture related topic \(index + 1)",
                "posts_count": index + 2,
                "category_id": 1,
                "pinned": relatedStatusFlags[index].pinned,
                "closed": relatedStatusFlags[index].closed,
                "has_accepted_answer": relatedStatusFlags[index].solved,
                "last_posted_at": ISO8601DateFormatter().string(
                    from: fixtureNow.addingTimeInterval(TimeInterval(-index * 3_600))
                )
            ]
            if let views = relatedViewCounts[index] { row["views"] = views }
            if case .synthetic = relatedParticipantProfile {
                row["posters"] = relatedParticipants(at: index, profile: relatedParticipantProfile).map { participant in
                    var user: [String: Any] = [
                        "id": participant.userID,
                        "username": participant.username
                    ]
                    if let name = participant.displayName { user["name"] = name }
                    var poster: [String: Any] = [
                        "user": user,
                        "extras": NSNull()
                    ]
                    if participant.isLatestPoster == true { poster["extras"] = "latest single" }
                    return poster
                }
            }
            return row
        }
        let selectedIDs = filter == .topReplies ? topReplyPostIDs : allPostIDs
        let posts = selectedIDs.compactMap { id -> [String: Any]? in
            guard let index = allPostIDs.firstIndex(of: id) else { return nil }
            return [
                "id": id,
                "cooked": index == 0
                    ? boundedLinksHTML
                    : "<p>Deterministic Community fixture reply \(index + 1).</p>",
                "username": index == 0 ? "fixture-author" : "fixture-replier-\(index)",
                "post_number": index + 1
            ]
        }
        let payload: [String: Any] = [
            "id": topicID,
            "slug": "fixture-navigation-and-links",
            "title": "Fixture navigation and links",
            "posts_count": allPostIDs.count,
            "post_stream": [
                "stream": selectedIDs,
                "posts": posts
            ],
            "suggested_topics": [],
            "related_topics": relatedTopics
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    }
}

/// One exact, read-only fixture request owned by the Community feature.
///
/// Root fixture composition supplies a closed plan keyed by these values. A request
/// that changes period, category, continuation, normalized search fields, or page
/// cannot consume another request's result.
enum CommunityReadFixtureRequest: Hashable, Sendable {
    case latest(
        categoryID: Int?,
        continuation: CommunityPageContinuation?
    )
    case top(
        period: CommunityTopPeriod,
        categoryID: Int?,
        continuation: CommunityPageContinuation?
    )
    case search(request: CommunityAdvancedSearchRequest, page: Int)
}

enum CommunityReadFixtureResponse: Hashable, Sendable {
    case topicPage(CommunityTopicPage)
    case searchPage(CommunitySearchPage)
}

enum CommunityReadFixtureFailure: Hashable, Sendable {
    case signedOut
    case offline
    case serverError(statusCode: Int)
    case rateLimited(retryAfter: Int)
    case permissionDenied
    case unavailable
    case malformed
}

enum CommunityReadFixtureStep: Hashable, Sendable {
    case succeed(CommunityReadFixtureResponse)
    case fail(CommunityReadFixtureFailure)
    case holdThenSucceed(CommunityReadFixtureResponse)
    case holdThenFail(CommunityReadFixtureFailure)
}

enum CommunityReadFixtureResponseKind: String, Equatable, Sendable {
    case topicPage
    case searchPage
}

enum CommunityReadFixtureScriptError: Error, Equatable, Sendable {
    case unexpectedRequest(CommunityReadFixtureRequest)
    case responseMismatch(
        request: CommunityReadFixtureRequest,
        expected: CommunityReadFixtureResponseKind
    )
    case invalidServerStatus(request: CommunityReadFixtureRequest, statusCode: Int)
    case invalidRetryAfter(request: CommunityReadFixtureRequest, retryAfter: Int)
}

protocol CommunityReadFixtureScriptProtocol: Sendable {
    func handles(_ request: CommunityReadFixtureRequest) async -> Bool
    func execute(
        _ request: CommunityReadFixtureRequest
    ) async throws -> CommunityReadFixtureResponse
}

extension CommunityReadFixtureScriptProtocol {
    func handles(_: CommunityReadFixtureRequest) async -> Bool { true }
}

/// A deterministic, transport-free Community feed/Search script.
///
/// A sequence such as `fail(.serverError(statusCode: 503)), succeed(...)` models
/// fail-once recovery. Held steps remain suspended until `release(_:)` receives the
/// same exact request identity. Cancellation removes and resumes only that waiter.
/// This reference implementation is process-local; root can inject a durable
/// `CommunityReadFixtureScriptProtocol` adapter backed by its run/account executor.
actor CommunityReadFixtureScript: CommunityReadFixtureScriptProtocol {
    private struct HeldWaiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct HeldObservationWaiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Never>
    }

    private var plan: [CommunityReadFixtureRequest: [CommunityReadFixtureStep]]
    private var observed: [CommunityReadFixtureRequest] = []
    private var heldWaiters: [CommunityReadFixtureRequest: [HeldWaiter]] = [:]
    private var heldObservationWaiters:
        [CommunityReadFixtureRequest: [HeldObservationWaiter]] = [:]

    init(plan: [CommunityReadFixtureRequest: [CommunityReadFixtureStep]]) {
        self.plan = plan
    }

    func execute(
        _ request: CommunityReadFixtureRequest
    ) async throws -> CommunityReadFixtureResponse {
        record(request)
        guard var steps = plan[request], !steps.isEmpty else {
            throw CommunityReadFixtureScriptError.unexpectedRequest(request)
        }
        let step = steps.removeFirst()
        plan[request] = steps

        switch step {
        case .succeed(let response):
            return response
        case .fail(let failure):
            throw try failureError(failure, request: request)
        case .holdThenSucceed(let response):
            try await waitForRelease(request)
            return response
        case .holdThenFail(let failure):
            try await waitForRelease(request)
            throw try failureError(failure, request: request)
        }
    }

    func observedRequests() -> [CommunityReadFixtureRequest] {
        observed
    }

    func pendingHeldObservationCount(for request: CommunityReadFixtureRequest) -> Int {
        heldObservationWaiters[request]?.count ?? 0
    }

    func waitUntilHeld(_ request: CommunityReadFixtureRequest) async {
        if heldWaiters[request]?.isEmpty == false { return }
        let observerID = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                if heldWaiters[request]?.isEmpty == false {
                    continuation.resume()
                    return
                }
                heldObservationWaiters[request, default: []].append(
                    HeldObservationWaiter(id: observerID, continuation: continuation)
                )
            }
        } onCancel: {
            Task { await self.cancelHeldObservationWaiter(observerID, request: request) }
        }
    }

    @discardableResult
    func release(_ request: CommunityReadFixtureRequest) -> Bool {
        guard let waiters = heldWaiters.removeValue(forKey: request), !waiters.isEmpty else {
            return false
        }
        waiters.forEach { $0.continuation.resume() }
        return true
    }

    private func record(_ request: CommunityReadFixtureRequest) {
        observed.append(request)
    }

    private func waitForRelease(_ request: CommunityReadFixtureRequest) async throws {
        let waiterID = UUID()
        try Task.checkCancellation()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                heldWaiters[request, default: []].append(
                    HeldWaiter(id: waiterID, continuation: continuation)
                )
                let observers = heldObservationWaiters.removeValue(forKey: request) ?? []
                observers.forEach { $0.continuation.resume() }
            }
        } onCancel: {
            Task { await self.cancelHeldWaiter(waiterID, request: request) }
        }
        try Task.checkCancellation()
    }

    private func cancelHeldWaiter(
        _ waiterID: UUID,
        request: CommunityReadFixtureRequest
    ) {
        guard var waiters = heldWaiters[request],
              let index = waiters.firstIndex(where: { $0.id == waiterID }) else { return }
        let waiter = waiters.remove(at: index)
        heldWaiters[request] = waiters.isEmpty ? nil : waiters
        waiter.continuation.resume()
    }

    private func cancelHeldObservationWaiter(
        _ waiterID: UUID,
        request: CommunityReadFixtureRequest
    ) {
        guard var waiters = heldObservationWaiters[request],
              let index = waiters.firstIndex(where: { $0.id == waiterID }) else { return }
        let waiter = waiters.remove(at: index)
        heldObservationWaiters[request] = waiters.isEmpty ? nil : waiters
        waiter.continuation.resume()
    }

    private func failureError(
        _ failure: CommunityReadFixtureFailure,
        request: CommunityReadFixtureRequest
    ) throws -> DiscourseError {
        switch failure {
        case .signedOut:
            return .unauthorized
        case .offline:
            return .transport
        case .serverError(let statusCode):
            guard (500...599).contains(statusCode) else {
                throw CommunityReadFixtureScriptError.invalidServerStatus(
                    request: request,
                    statusCode: statusCode
                )
            }
            return .server(statusCode: statusCode)
        case .rateLimited(let retryAfter):
            guard retryAfter > 0 else {
                throw CommunityReadFixtureScriptError.invalidRetryAfter(
                    request: request,
                    retryAfter: retryAfter
                )
            }
            return .rateLimited(retryAfter: retryAfter)
        case .permissionDenied:
            return .permissionDenied
        case .unavailable:
            return .server(statusCode: 404)
        case .malformed:
            return .decodeFailure
        }
    }
}

/// Intercepts Latest, Top, and full-page Search while preserving the existing fixture
/// repository for every other Community read. Root must pass a hermetic base; this
/// adapter never constructs authentication, persistence, singleton, or transport.
struct CommunityReadFixtureRepository:
    CommunityRepositoryProtocol,
    CommunityAdvancedSearchRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol,
    CommunityTopicFilteringRepositoryProtocol,
    Sendable
{
    private let base: any CommunityRepositoryProtocol
    private let script: any CommunityReadFixtureScriptProtocol

    init(
        base: any CommunityRepositoryProtocol,
        script: any CommunityReadFixtureScriptProtocol
    ) {
        self.base = base
        self.script = script
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        try await base.fetchCategories()
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await base.fetchTopics(categoryId: categoryId)
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        let request: CommunityReadFixtureRequest
        switch feed {
        case .latest:
            request = .latest(
                categoryID: categoryId,
                continuation: continuation
            )
        case .top(let period):
            request = .top(
                period: period,
                categoryID: categoryId,
                continuation: continuation
            )
        }
        guard await script.handles(request) else {
            return try await base.fetchTopicPage(
                feed: feed,
                categoryId: categoryId,
                continuation: continuation
            )
        }
        guard case .topicPage(let page) = try await script.execute(request) else {
            throw CommunityReadFixtureScriptError.responseMismatch(
                request: request,
                expected: .topicPage
            )
        }
        return page
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        let results = try await searchCommunity(query: query, scope: .topicsAndPosts)
        guard case .topicsAndPosts(let matches) = results else {
            throw DiscourseError.invalidResponse
        }
        return matches.map(\.topic)
    }

    func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        return try await searchCommunity(
            request: CommunityAdvancedSearchRequest(query: normalizedQuery, scope: scope)
        )
    }

    func searchCommunity(
        request: CommunityAdvancedSearchRequest
    ) async throws -> CommunitySearchResults {
        try await searchCommunityPage(request: request, page: 1).results
    }

    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        let identity = CommunityReadFixtureRequest.search(request: request, page: page)
        guard await script.handles(identity) else {
            guard let paginated = base as? any CommunityPaginatedSearchRepositoryProtocol else {
                throw DiscourseError.invalidResponse
            }
            return try await paginated.searchCommunityPage(request: request, page: page)
        }
        guard case .searchPage(let result) = try await script.execute(identity) else {
            throw CommunityReadFixtureScriptError.responseMismatch(
                request: identity,
                expected: .searchPage
            )
        }
        return result
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await base.fetchTopic(id: id)
    }

    func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        if let filtered = base as? any CommunityTopicFilteringRepositoryProtocol {
            return try await filtered.fetchTopic(id: id, filter: filter)
        }
        guard filter == .all else { throw DiscourseError.invalidResponse }
        return try await base.fetchTopic(id: id)
    }

    func fetchTopicPosts(
        topicID: Int,
        postIDs: [Int]
    ) async throws -> [CommunityPost] {
        try await base.fetchTopicPosts(topicID: topicID, postIDs: postIDs)
    }
}
