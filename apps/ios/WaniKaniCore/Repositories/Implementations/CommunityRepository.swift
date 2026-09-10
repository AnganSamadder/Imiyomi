import Foundation

/// Optional read-only repository capability for typed Community advanced search.
public protocol CommunityAdvancedSearchRepositoryProtocol: Sendable {
    func searchCommunity(
        request: CommunityAdvancedSearchRequest
    ) async throws -> CommunitySearchResults
}

public struct CommunityRepository:
    CommunityRepositoryProtocol,
    CommunityAdvancedSearchRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol,
    CommunityTopicFilteringRepositoryProtocol
{
    private let apiClient: DiscourseReadAPIClientProtocol

    public init(apiClient: DiscourseReadAPIClientProtocol) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.communityRepository)
        self.apiClient = apiClient
    }

    public func fetchCategories() async throws -> [CommunityCategory] {
        try await apiClient.fetchCategories()
    }

    public func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await apiClient.fetchTopics(categoryId: categoryId)
    }

    public func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        try await apiClient.fetchTopicPage(
            feed: feed,
            categoryId: categoryId,
            continuation: continuation
        )
    }

    public func searchTopics(query: String) async throws -> [CommunityTopic] {
        try await apiClient.searchTopics(query: query)
    }

    /// Searches one exact public Community result family.
    public func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        try await apiClient.searchCommunity(query: query, scope: scope)
    }

    /// Searches with one exact normalized advanced-search request.
    public func searchCommunity(
        request: CommunityAdvancedSearchRequest
    ) async throws -> CommunitySearchResults {
        try await apiClient.searchCommunity(request: request)
    }

    /// Searches one exact full-page result set while preserving Discourse continuation metadata.
    public func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        if let paginatedClient = apiClient as? any DiscoursePaginatedSearchAPIClientProtocol {
            return try await paginatedClient.searchCommunityPage(request: request, page: page)
        }
        guard page == 1 else { throw DiscourseError.invalidResponse }
        return CommunitySearchPage(
            results: try await apiClient.searchCommunity(request: request),
            page: 1,
            hasMoreResults: false
        )
    }

    public func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await apiClient.fetchTopic(id: id)
    }

    /// Fetches the ordinary or server-ranked post projection for one topic.
    public func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        try await apiClient.fetchTopic(id: id, filter: filter)
    }

    /// Fetches a bounded set of posts omitted from a previously loaded topic detail.
    public func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        try await apiClient.fetchTopicPosts(topicID: topicID, postIDs: postIDs)
    }
}

/// A separately constructed Community mutation facade. Production read
/// factories intentionally never create this type.
public struct CommunityMutationRepository: CommunityMutationRepositoryProtocol {
    private let actionService: CommunityActionServiceProtocol

    public init(actionService: CommunityActionServiceProtocol) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .communityMutationRepository
        )
        self.actionService = actionService
    }

    public func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        try await actionService.createTopic(title: title, raw: raw, categoryId: categoryId)
    }

    public func createReply(topicId: Int, raw: String) async throws {
        try await actionService.createReply(topicId: topicId, raw: raw)
    }

    public func createReply(topicId: Int, replyToPostNumber: Int, raw: String) async throws {
        try await actionService.createReply(
            topicId: topicId,
            replyToPostNumber: replyToPostNumber,
            raw: raw
        )
    }

    public func editPost(postId: Int, raw: String) async throws {
        try await actionService.editPost(postId: postId, raw: raw)
    }

    public func likePost(postId: Int) async throws {
        try await actionService.likePost(postId: postId)
    }

    public func unlikePost(postId: Int) async throws {
        try await actionService.unlikePost(postId: postId)
    }

    public func bookmarkPost(postId: Int) async throws {
        try await actionService.bookmarkPost(postId: postId)
    }

    public func createBookmark(postId: Int) async throws -> CommunityBookmark {
        try await actionService.createBookmark(postId: postId)
    }

    public func deleteBookmark(bookmarkId: Int) async throws {
        try await actionService.deleteBookmark(bookmarkId: bookmarkId)
    }

    // Discourse does not currently expose an idempotency-key parameter. These
    // explicit methods intentionally preserve the feature's stable local identity
    // at the durable pending/reconciliation layer instead of silently inheriting a
    // protocol default that could erase exact destination semantics.
    public func createReply(
        topicId: Int,
        replyToPostNumber: Int,
        raw: String,
        localMutationID _: String
    ) async throws {
        try await actionService.createReply(
            topicId: topicId,
            replyToPostNumber: replyToPostNumber,
            raw: raw
        )
    }

    public func likePost(postId: Int, localMutationID _: String) async throws {
        try await actionService.likePost(postId: postId)
    }

    public func unlikePost(postId: Int, localMutationID _: String) async throws {
        try await actionService.unlikePost(postId: postId)
    }

    public func createBookmark(
        postId: Int,
        localMutationID _: String
    ) async throws -> CommunityBookmark {
        try await actionService.createBookmark(postId: postId)
    }

    public func deleteBookmark(bookmarkId: Int, localMutationID _: String) async throws {
        try await actionService.deleteBookmark(bookmarkId: bookmarkId)
    }
}
