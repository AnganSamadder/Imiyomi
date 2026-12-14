import XCTest
@testable import WaniKani
import WaniKaniCore

final class SampleCommunityRepositoryTests: XCTestCase {
    @MainActor
    func test_browseSample_opensOnlyTheLocalDiscussionAndItsReply() async throws {
        let hub = SampleCommunityRepository().makeViewModel()
        await hub.load()
        let category = try XCTUnwrap(hub.categories.first)
        let topic = try XCTUnwrap(hub.visibleTopics.first)
        XCTAssertEqual(topic.categoryID, category.id)
        XCTAssertNil(CommunityCanonicalLinkPolicy.topicURL(for: topic))

        await hub.showTop(period: .yearly)
        XCTAssertEqual(hub.visibleTopics, [topic])
        await hub.selectCategory(CommunityCategory(id: 123, name: "Unknown"))
        XCTAssertEqual(hub.state, .empty)
        XCTAssertTrue(hub.visibleTopics.isEmpty)
        await hub.selectCategory(category)
        XCTAssertEqual(hub.visibleTopics, [topic])
        let destination = CommunityTopicNavigationDestination(topic: topic)
        hub.navigationPath = [.topic(destination)]
        await hub.loadNavigationDestination(destination)

        XCTAssertNil(hub.navigationPersistenceIssue)
        XCTAssertFalse(hub.hasDurableNavigationStore)
        XCTAssertEqual(hub.visiblePosts.compactMap(\.postNumber), [1, 2])
        for post in hub.visiblePosts {
            let number = try XCTUnwrap(post.postNumber)
            XCTAssertNil(CommunityCanonicalLinkPolicy.postURL(for: topic, postNumber: number))
            let document = CommunityPostDocumentParser.document(from: post.cookedHTML)
            XCTAssertTrue(document.links.isEmpty)
            XCTAssertFalse(document.searchText.isEmpty)
        }

        hub.setNavigationFilter(.topReplies, for: destination)
        await hub.loadNavigationDestination(destination)
        XCTAssertEqual(hub.visiblePosts.compactMap(\.postNumber), [2])
        await hub.loadTopic(id: 123)
        XCTAssertEqual(hub.topicDetailState, .unavailable)
        XCTAssertTrue(hub.visiblePosts.isEmpty)
    }

    @MainActor
    func test_sampleSearch_matchesPostsAndCategoriesWithoutSharingStateOrListingUsers() async throws {
        let repository = SampleCommunityRepository()
        let hub = repository.makeViewModel()
        await hub.load()
        let topic = try XCTUnwrap(hub.visibleTopics.first)
        let blankResults = try await repository.searchTopics(query: "   ")
        XCTAssertTrue(blankResults.isEmpty)
        hub.setSearchQuery("  MOUNTAIN  ")
        await hub.search()
        XCTAssertEqual(hub.topicPostSearchResults.map(\.topic), [topic])
        XCTAssertNil(hub.topicPostSearchResults.first?.avatarTemplate)
        hub.setSearchQuery("peaks")
        await hub.search()
        XCTAssertEqual(hub.topicPostSearchResults.compactMap(\.postNumber), [2])
        hub.setSearchQuery("ocean")
        await hub.search()
        XCTAssertEqual(hub.state, .searchEmpty(query: "ocean"))

        hub.setSearchQuery("beginner")
        await hub.selectSearchScope(.categories)
        XCTAssertEqual(hub.categorySearchResults.map(\.id), hub.categories.map(\.id))
        await hub.selectSearchScope(.users)
        XCTAssertEqual(hub.searchResults, .users([]))
        let freshHub = repository.makeViewModel()
        await freshHub.restoreAdvancedSearchState()
        XCTAssertEqual(freshHub.searchQuery, "")
        XCTAssertEqual(freshHub.selectedSearchScope, .topicsAndPosts)
    }

    @MainActor
    func test_sampleHub_rejectsParticipationAndIsolatesLinkActions() async throws {
        let repository = SampleCommunityRepository()
        let reader: any CommunityRepositoryProtocol = repository
        XCTAssertFalse(reader is any CommunityMutationRepositoryProtocol)
        let hub = repository.makeViewModel()
        await hub.load()
        let topic = try XCTUnwrap(hub.visibleTopics.first)
        await hub.loadTopic(id: topic.id)
        let detail = try XCTUnwrap(hub.topicDetail)
        let post = try XCTUnwrap(hub.visiblePosts.first)

        XCTAssertTrue(hub.isReadOnlyCommunity)
        XCTAssertTrue(hub.linkActions.isIsolated)
        XCTAssertFalse(hub.allowsFixtureRichContentMedia)
        XCTAssertEqual(hub.replyCapability(for: detail), .unavailable)
        XCTAssertEqual(hub.postActionState(for: post).likeCapability, .unavailable)
        XCTAssertEqual(hub.postActionState(for: post).bookmarkCapability, .unavailable)
        XCTAssertEqual(hub.topicEditingCapability(for: detail), .unavailable)
        await hub.presentReplyComposer(replyingTo: post)
        XCTAssertFalse(hub.isReplyComposerPresented)
        XCTAssertNil(hub.replyDestinationPostNumber)
    }
}
