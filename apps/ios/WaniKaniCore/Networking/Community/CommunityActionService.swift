import Foundation

public struct CommunityActionService: CommunityActionServiceProtocol {
    private let client: DiscourseMutationAPIClientProtocol

    public init(client: DiscourseMutationAPIClientProtocol) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.communityActionService)
        self.client = client
    }

    public func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        try await client.createTopic(title: title, raw: raw, categoryId: categoryId)
    }

    public func createReply(topicId: Int, raw: String) async throws {
        try await client.reply(topicId: topicId, raw: raw)
    }

    public func createReply(topicId: Int, replyToPostNumber: Int, raw: String) async throws {
        try await client.reply(
            topicId: topicId,
            replyToPostNumber: replyToPostNumber,
            raw: raw
        )
    }

    public func editPost(postId: Int, raw: String) async throws {
        try await client.editPost(postId: postId, raw: raw)
    }

    public func editTopicMetadata(topicId: Int, title: String, categoryId: Int?) async throws {
        try await client.editTopicMetadata(
            topicId: topicId,
            title: title,
            categoryId: categoryId
        )
    }

    public func likePost(postId: Int) async throws {
        try await client.like(postId: postId)
    }

    public func unlikePost(postId: Int) async throws {
        try await client.unlike(postId: postId)
    }

    public func bookmarkPost(postId: Int) async throws {
        try await client.bookmark(postId: postId)
    }

    public func createBookmark(postId: Int) async throws -> CommunityBookmark {
        try await client.createBookmark(postId: postId)
    }

    public func deleteBookmark(bookmarkId: Int) async throws {
        try await client.deleteBookmark(bookmarkId: bookmarkId)
    }
}
