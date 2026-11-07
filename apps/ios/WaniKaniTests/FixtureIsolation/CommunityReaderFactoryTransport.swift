import Foundation
import WaniKaniCore

/// A local implementation of the read protocol; it cannot construct HTTP requests or credentials.
actor CommunityReaderFactoryClient: DiscourseReadAPIClientProtocol {
    enum Read: Equatable {
        case categories
        case topics(categoryID: Int?)
        case search(String)
        case topic(Int)
    }

    private var reads: [Read] = []
    private var fails = false
    private let topic = CommunityTopic(id: 42, title: "Factory public topic", postsCount: 1)

    func setFailure(_ value: Bool) { fails = value }
    func recordedReads() -> [Read] { reads }

    func fetchCategories() async throws -> [CommunityCategory] {
        try record(.categories)
        return [CommunityCategory(id: 7, name: "Public category")]
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try record(.topics(categoryID: categoryId))
        return [topic]
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        try record(.search(query))
        return [topic]
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try record(.topic(id))
        guard id == topic.id else { throw DiscourseError.invalidResponse }
        return CommunityTopicDetail(
            topic: topic,
            posts: [CommunityPost(
                id: 301, cookedHTML: "<p>Synthetic public content.</p>",
                authorUsername: "synthetic-reader", postNumber: 1,
                canLike: true, canBookmark: true, canEdit: true
            )],
            canReply: true
        )
    }

    private func record(_ read: Read) throws {
        reads.append(read)
        if fails { throw DiscourseError.serverError(statusCode: 503) }
    }
}
