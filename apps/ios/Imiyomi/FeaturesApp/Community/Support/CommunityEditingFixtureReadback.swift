import Foundation
import WaniKaniCore

/// A deliberately bounded local fixture projection, not a Discourse cooker.
/// Root must restrict writes to this exact topic/post in the opt-in fixture.
/// The unchanged post-only ledger cannot independently establish topic provenance.
struct CommunityEditingFixtureReadback: Sendable {
    let topicID: Int
    let postID: Int
    let originalBody: String
    let recorder: CommunityFixtureEditingRecorder

    func applying(to detail: CommunityTopicDetail) async throws -> CommunityTopicDetail {
        let posts = try await applying(to: detail.posts, topicID: detail.topic.id)
        return CommunityTopicDetail(
            topic: detail.topic, posts: posts, orderedPostIDs: detail.orderedPostIDs,
            canReply: detail.canReply, canEditMetadata: detail.canEditMetadata,
            relatedTopics: detail.relatedTopics
        )
    }

    func applying(to posts: [CommunityPost], topicID requestedTopicID: Int) async throws -> [CommunityPost] {
        guard topicID > 0, postID > 0 else { throw CommunityEditingLocalError.mismatchedIdentity }
        guard requestedTopicID == topicID else { return posts }
        let accepted = try await recorder.acceptedEditingSnapshot()
        var currentBody = originalBody
        for record in accepted {
            guard record.attempt.target == .post(id: postID),
                  record.attempt.subject.canEdit,
                  record.attempt.subject.original == .postBody(raw: currentBody),
                  let result = record.acceptedResult,
                  result.target == .post(id: postID),
                  case .postBody(let raw) = result.edited else {
                throw CommunityEditingLocalError.mismatchedIdentity
            }
            currentBody = raw
        }
        return try posts.map { post in
            guard post.id == postID else { return post }
            guard post.rawBody == originalBody else {
                throw CommunityEditingLocalError.mismatchedIdentity
            }
            guard !accepted.isEmpty else { return post }
            return replacingBody(of: post, raw: currentBody)
        }
    }

    private func replacingBody(of post: CommunityPost, raw: String) -> CommunityPost {
        // Escape before adding local paragraph/line-break structure. Markdown,
        // spoiler tags and URLs remain literal; this fixture does not cook them.
        let escaped = raw.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n", with: "<br>")
        return CommunityPost(
            id: post.id, cookedHTML: "<p>\(escaped)</p>", rawBody: raw,
            authorUsername: post.authorUsername, postNumber: post.postNumber,
            authorDisplayName: post.authorDisplayName, authorTitle: post.authorTitle,
            authorTrustLevel: post.authorTrustLevel, revisionNumber: post.revisionNumber,
            createdAt: post.createdAt, updatedAt: post.updatedAt, replyCount: post.replyCount,
            readCount: post.readCount, likeCount: post.likeCount, linkCount: post.linkCount,
            canLike: post.canLike, isLiked: post.isLiked, canBookmark: post.canBookmark,
            isBookmarked: post.isBookmarked, bookmarkID: post.bookmarkID, canEdit: post.canEdit
        )
    }
}

/// Root installs this only around the admitted local fixture read repository.
/// It has no mutation, authentication, transport or persistence dependency.
struct CommunityEditingFixtureReadbackRepository:
    CommunityRepositoryProtocol,
    CommunityTopicFilteringRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol
{
    let base: any CommunityRepositoryProtocol
    let readback: CommunityEditingFixtureReadback

    func fetchCategories() async throws -> [CommunityCategory] {
        try await base.fetchCategories()
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await base.fetchTopics(categoryId: categoryId)
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed, categoryId: Int?, continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        try await base.fetchTopicPage(feed: feed, categoryId: categoryId, continuation: continuation)
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        try await base.searchTopics(query: query)
    }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        try await base.searchCommunity(query: query, scope: scope)
    }

    func searchCommunityPage(request: CommunityAdvancedSearchRequest, page: Int) async throws -> CommunitySearchPage {
        guard let paginated = base as? any CommunityPaginatedSearchRepositoryProtocol else {
            throw DiscourseError.invalidResponse
        }
        return try await paginated.searchCommunityPage(request: request, page: page)
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        let detail = try await base.fetchTopic(id: id)
        guard detail.topic.id == id else { throw DiscourseError.invalidResponse }
        return try await readback.applying(to: detail)
    }

    func fetchTopic(id: Int, filter: CommunityTopicPostFilter) async throws -> CommunityTopicDetail {
        guard let filtered = base as? any CommunityTopicFilteringRepositoryProtocol else {
            guard filter == .all else { throw DiscourseError.invalidResponse }
            return try await fetchTopic(id: id)
        }
        let detail = try await filtered.fetchTopic(id: id, filter: filter)
        guard detail.topic.id == id else { throw DiscourseError.invalidResponse }
        return try await readback.applying(to: detail)
    }

    func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        let posts = try await base.fetchTopicPosts(topicID: topicID, postIDs: postIDs)
        return try await readback.applying(to: posts, topicID: topicID)
    }
}
