import Foundation
import WaniKaniCore

struct SampleCommunityRepository: CommunityRepositoryProtocol, CommunityTopicFilteringRepositoryProtocol {
    private let studyGroup = CommunityCategorySearchResult(
        id: 1, name: "Beginner study", slug: "sample-beginner-study"
    )
    private let discussion: CommunityTopicDetail

    init() {
        let posts = [
            CommunityPost(
                id: -1,
                cookedHTML: "I can read 山 as やま, but I keep forgetting what it means. What do you picture?",
                authorUsername: "Paper Crane",
                postNumber: 1,
                canLike: false, canBookmark: false, canEdit: false
            ),
            CommunityPost(
                id: -2,
                cookedHTML: "I see three mountain peaks in 山. The tallest one is in the middle.",
                authorUsername: "Pocket Fox",
                postNumber: 2,
                canLike: false, canBookmark: false, canEdit: false
            )
        ]
        // Positive topic IDs generate real forum URLs, even without a slug.
        let topic = CommunityTopic(
            id: -1,
            title: "Sample discussion · Remembering 山 (mountain)",
            postsCount: posts.count,
            categoryID: studyGroup.id
        )
        discussion = CommunityTopicDetail(topic: topic, posts: posts, canReply: false, canEditMetadata: false)
    }

    @MainActor
    func makeViewModel() -> CommunityHubViewModel {
        CommunityHubViewModel(
            repository: self,
            loadsNativePreview: true,
            snapshotStore: InMemoryCommunitySnapshotStore(),
            snapshotPartition: CommunitySnapshotPartition(rawValue: "sample.community"),
            mutationAccess: .disabled,
            advancedSearchStateStore: InMemoryCommunityAdvancedSearchStateStore(),
            topicCreationAccess: .disabled,
            editingAccess: .disabled,
            // The isolated adapter also rejects copies with this plan, even in Release.
            linkActions: .isolatedFixture(plan: .copyFailure)
        )
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        [studyGroup.category]
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        categoryId == nil || categoryId == studyGroup.id ? [discussion.topic] : []
    }

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        guard continuation == nil else { throw DiscourseError.invalidResponse }
        return CommunityTopicPage(topics: try await fetchTopics(categoryId: categoryId), continuation: nil)
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        guard id == discussion.topic.id else { throw DiscourseError.server(statusCode: 404) }
        return discussion
    }

    func fetchTopic(id: Int, filter: CommunityTopicPostFilter) async throws -> CommunityTopicDetail {
        let detail = try await fetchTopic(id: id)
        guard filter == .topReplies else { return detail }
        return CommunityTopicDetail(
            topic: detail.topic, posts: Array(detail.posts.dropFirst()), canReply: false, canEditMetadata: false
        )
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        matchingPost(query: query) == nil ? [] : [discussion.topic]
    }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        switch scope {
        case .topicsAndPosts:
            guard let post = matchingPost(query: query) else { return .topicsAndPosts([]) }
            let match = CommunityTopicPostSearchResult(
                topic: discussion.topic, postID: post.id, postNumber: post.postNumber,
                authorUsername: post.authorUsername, categoryName: studyGroup.name, excerptHTML: post.cookedHTML
            )
            return .topicsAndPosts([match])
        case .categories:
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let matches = !term.isEmpty && studyGroup.name.range(of: term, options: .caseInsensitive) != nil
            return .categories(matches ? [studyGroup] : [])
        case .users:
            return .users([])
        }
    }

    private func matchingPost(query: String) -> CommunityPost? {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return nil }
        if discussion.topic.title.range(of: term, options: .caseInsensitive) != nil { return discussion.posts.first }
        return discussion.posts.first { $0.cookedHTML.range(of: term, options: .caseInsensitive) != nil }
    }
}
