import Foundation

public protocol CommunityRepositoryProtocol: Sendable {
    func fetchCategories() async throws -> [CommunityCategory]
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic]
    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage
    func searchTopics(query: String) async throws -> [CommunityTopic]
    /// Searches one exact public Community result family.
    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail
    /// Fetches a bounded group of omitted posts for an already loaded Community topic.
    func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost]
}

/// A mutation-only Community boundary. Production read factories must not return
/// this protocol or construct an implementation of it.
public protocol CommunityMutationRepositoryProtocol: Sendable {
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic
    func createReply(topicId: Int, raw: String) async throws
    func createReply(topicId: Int, replyToPostNumber: Int, raw: String) async throws
    func createReply(
        topicId: Int,
        replyToPostNumber: Int,
        raw: String,
        localMutationID: String
    ) async throws
    func editPost(postId: Int, raw: String) async throws
    func likePost(postId: Int) async throws
    func unlikePost(postId: Int) async throws
    func bookmarkPost(postId: Int) async throws
    func createBookmark(postId: Int) async throws -> CommunityBookmark
    func deleteBookmark(bookmarkId: Int) async throws
    func likePost(postId: Int, localMutationID: String) async throws
    func unlikePost(postId: Int, localMutationID: String) async throws
    func createBookmark(postId: Int, localMutationID: String) async throws -> CommunityBookmark
    func deleteBookmark(bookmarkId: Int, localMutationID: String) async throws
}

public extension CommunityMutationRepositoryProtocol {
    func createReply(topicId _: Int, replyToPostNumber _: Int, raw _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("exact post reply")
    }

    func createReply(
        topicId _: Int,
        replyToPostNumber _: Int,
        raw _: String,
        localMutationID _: String
    ) async throws {
        throw DiscourseError.unsupportedWriteAction("idempotent exact post reply")
    }

    func likePost(postId _: Int, localMutationID _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("idempotent like")
    }

    func unlikePost(postId _: Int, localMutationID _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("idempotent unlike")
    }

    func createBookmark(
        postId _: Int,
        localMutationID _: String
    ) async throws -> CommunityBookmark {
        throw DiscourseError.unsupportedWriteAction("idempotent bookmark")
    }

    func deleteBookmark(bookmarkId _: Int, localMutationID _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("idempotent unbookmark")
    }

    func unlikePost(postId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("unlike")
    }

    func createBookmark(postId _: Int) async throws -> CommunityBookmark {
        throw DiscourseError.unsupportedWriteAction("create bookmark resource")
    }

    func deleteBookmark(bookmarkId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("delete bookmark resource")
    }
}

public extension CommunityRepositoryProtocol {
    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        guard scope == .topicsAndPosts else {
            throw DiscourseError.unsupportedSearchScope(scope)
        }
        return .topicsAndPosts(
            try await searchTopics(query: query).map {
                CommunityTopicPostSearchResult(topic: $0)
            }
        )
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        guard feed == .latest, continuation == nil else {
            throw DiscourseError.invalidResponse
        }
        return CommunityTopicPage(
            topics: try await fetchTopics(categoryId: categoryId),
            continuation: nil
        )
    }

    func fetchTopicPosts(topicID _: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        guard postIDs.isEmpty else { throw DiscourseError.invalidResponse }
        return []
    }

}
