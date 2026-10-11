import XCTest
@testable import WaniKani
import WaniKaniCore

final class CommunityTopicCategoryRestorationTests: XCTestCase {
    @MainActor
    func test_loadNavigationDestination_whenRecreated_hydratesCategoryAndSavedFilterWithoutFeedRead() async {
        let topic = Self.topic(id: 1_003)
        let destination = CommunityTopicNavigationDestination(topic: topic)
        let repository = CategoryRestorationRepository(
            categories: [.success(Self.categories)], topics: [topic]
        )
        let store = InMemoryCommunityNavigationStateStore()
        let original = CommunityHubViewModel(
            repository: repository, loadsNativePreview: true,
            navigationStore: store, navigationScope: "fixture.category-restoration"
        )
        original.navigationPath = [.topic(destination)]
        original.setNavigationFilter(.topReplies, for: destination)
        let restored = CommunityHubViewModel(
            repository: repository, loadsNativePreview: true,
            navigationStore: store, navigationScope: "fixture.category-restoration"
        )
        XCTAssertTrue(restored.categories.isEmpty)

        await restored.loadNavigationDestination(destination)

        XCTAssertEqual(restored.navigationPath, [.topic(destination)])
        XCTAssertEqual(restored.navigationFilter(for: destination), .topReplies)
        XCTAssertEqual(restored.topicDetail?.topic.categoryID, 1)
        XCTAssertEqual(restored.topicDetail?.orderedPostIDs, [940_402])
        XCTAssertEqual(restored.categories.first { $0.id == 1 }?.name, "Japanese Language")
        let reads = await repository.reads()
        XCTAssertEqual(reads.categoryCount, 1)
        XCTAssertEqual(reads.feedCount, 0)
        XCTAssertEqual(reads.topics, [.init(topicID: topic.id, filter: .topReplies)])
    }

    @MainActor
    func test_loadNavigationDestination_whenCategoryTransportFails_preservesTopicAndCategoriesRetryRecovers() async {
        let topic = Self.topic(id: 1_003)
        let destination = CommunityTopicNavigationDestination(topic: topic)
        let repository = CategoryRestorationRepository(
            categories: [.failure(.transport), .success(Self.categories)], topics: [topic]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.navigationPath = [.topic(destination)]

        await sut.loadNavigationDestination(destination)

        XCTAssertEqual(sut.topicDetail?.topic.id, topic.id)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])
        XCTAssertEqual(sut.navigationPath, [.topic(destination)])
        XCTAssertEqual(sut.navigationFilter(for: destination), .all)
        XCTAssertTrue(sut.categories.isEmpty)
        XCTAssertEqual(sut.categoryState, .offline)
        let failedReads = await repository.reads()
        XCTAssertEqual(failedReads.categoryCount, 1)
        XCTAssertEqual(failedReads.feedCount, 0)

        sut.showCategories()
        await sut.retry()

        XCTAssertEqual(sut.selectedSection, .categories)
        XCTAssertEqual(sut.categories.first { $0.id == 1 }?.name, "Japanese Language")
        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])
        XCTAssertEqual(sut.navigationPath, [.topic(destination)])
        let recoveredReads = await repository.reads()
        XCTAssertEqual(recoveredReads.categoryCount, 2)
        XCTAssertEqual(recoveredReads.feedCount, 0)
        XCTAssertEqual(recoveredReads.topics, failedReads.topics)
    }

    @MainActor
    func test_loadNavigationDestination_whenCatalogSuccessfullyEmpty_doesNotRefetchOnFilterOrRepeatedLoad() async {
        let topic = Self.topic(id: 1_003)
        let destination = CommunityTopicNavigationDestination(topic: topic)
        let repository = CategoryRestorationRepository(categories: [.success([])], topics: [topic])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.navigationPath = [.topic(destination)]

        await sut.loadNavigationDestination(destination)
        sut.setNavigationFilter(.topReplies, for: destination)
        await sut.loadNavigationDestination(destination)
        await sut.loadNavigationDestination(destination)

        XCTAssertTrue(sut.categories.isEmpty)
        XCTAssertEqual(sut.categoryState, .empty)
        XCTAssertEqual(sut.topicDetail?.topic.categoryID, 1)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_402])
        XCTAssertEqual(sut.navigationFilter(for: destination), .topReplies)
        XCTAssertEqual(sut.navigationPath, [.topic(destination)])
        let reads = await repository.reads()
        XCTAssertEqual(reads.categoryCount, 1, "A successful empty catalog is acquired metadata, not an uninitialized catalog.")
        XCTAssertEqual(reads.feedCount, 0)
    }

    @MainActor
    func test_loadNavigationDestination_whenReadsOverlap_joinsCatalogAndRejectsHiddenAncestorAndLateTopic() async {
        // Fail the unfixed loader synchronously before waiting on a category read
        // that it never starts. This is also the contract that destination return
        // includes catalog hydration, not detached fire-and-forget work.
        let parent = CommunityTopicNavigationDestination(topic: Self.topic(id: 1_003))
        let preflightRepository = CategoryRestorationRepository(
            categories: [.success(Self.categories)], topics: [parent.topic]
        )
        let preflight = CommunityHubViewModel(repository: preflightRepository, loadsNativePreview: true)
        preflight.navigationPath = [.topic(parent)]
        await preflight.loadNavigationDestination(parent)
        guard preflight.categories == Self.categories else {
            XCTFail("Destination loading must hydrate its catalog before returning; held-read checks cannot start until that contract exists.")
            return
        }

        let child = CommunityTopicNavigationDestination(topic: Self.topic(id: 1_004))
        let parentRequest = CategoryRestorationRepository.TopicRead(topicID: parent.topic.id, filter: .all)
        let childRequest = CategoryRestorationRepository.TopicRead(topicID: child.topic.id, filter: .all)
        let repository = CategoryRestorationRepository(
            categories: [.success(Self.categories)], topics: [parent.topic, child.topic],
            holdCategories: true, heldTopics: [parentRequest, childRequest]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.navigationPath = [.topic(parent)]
        let parentLoad = Task { await sut.loadNavigationDestination(parent) }
        await repository.waitUntilTopicStarted(parentRequest)
        await repository.waitUntilCategoryStarted()

        sut.navigationPath.append(.topic(child))
        let childLoad = Task { await sut.loadNavigationDestination(child) }
        await repository.waitUntilTopicStarted(childRequest)
        let beforeAncestor = await repository.reads()
        await sut.loadNavigationDestination(parent)
        let afterAncestor = await repository.reads()
        XCTAssertEqual(afterAncestor, beforeAncestor, "A hidden ancestor must not start metadata or topic reads.")

        await repository.releaseTopic(childRequest)
        await repository.releaseCategories()
        await childLoad.value
        XCTAssertEqual(sut.topicDetail?.topic.id, child.topic.id)
        XCTAssertEqual(sut.categories, Self.categories)

        // The held transport intentionally ignores cancellation so this response
        // reaches the existing generation/route ownership guard after the leaf.
        await repository.releaseTopic(parentRequest)
        await parentLoad.value
        XCTAssertEqual(sut.topicDetail?.topic.id, child.topic.id)
        XCTAssertEqual(sut.navigationPath, [.topic(parent), .topic(child)])
        let reads = await repository.reads()
        XCTAssertEqual(reads.categoryCount, 1, "Metadata-only callers must join the existing category read, not supersede it.")
        XCTAssertEqual(reads.feedCount, 0)
        XCTAssertEqual(reads.topics, [parentRequest, childRequest])
    }

    private static let categories = [CommunityCategory(id: 1, name: "Japanese Language")]

    private static func topic(id: Int) -> CommunityTopic {
        CommunityTopic(id: id, title: "Synthetic category restoration topic", postsCount: 2, categoryID: 1)
    }
}

private actor CategoryRestorationRepository:
    CommunityRepositoryProtocol, CommunityTopicFilteringRepositoryProtocol
{
    struct TopicRead: Hashable, Sendable {
        let topicID: Int
        let filter: CommunityTopicPostFilter
    }

    struct ReadSnapshot: Equatable, Sendable {
        let categoryCount: Int
        let feedCount: Int
        let topics: [TopicRead]
    }

    private var categoryResults: [Result<[CommunityCategory], DiscourseError>]
    private let topicsByID: [Int: CommunityTopic]
    private var categoryCount = 0
    private var feedCount = 0
    private var topicReads: [TopicRead] = []
    private var holdsCategories: Bool
    private var heldTopics: Set<TopicRead>
    private var categoryStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var categoryReleaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicStartWaiters: [TopicRead: [CheckedContinuation<Void, Never>]] = [:]
    private var topicReleaseWaiters: [TopicRead: [CheckedContinuation<Void, Never>]] = [:]

    init(
        categories: [Result<[CommunityCategory], DiscourseError>],
        topics: [CommunityTopic],
        holdCategories: Bool = false,
        heldTopics: Set<TopicRead> = []
    ) {
        categoryResults = categories
        topicsByID = Dictionary(uniqueKeysWithValues: topics.map { ($0.id, $0) })
        holdsCategories = holdCategories
        self.heldTopics = heldTopics
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        categoryCount += 1
        let result: Result<[CommunityCategory], DiscourseError> = categoryResults.isEmpty
            ? .success([]) : categoryResults.removeFirst()
        let waiters = categoryStartWaiters
        categoryStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if holdsCategories {
            await withCheckedContinuation { categoryReleaseWaiters.append($0) }
        }
        return try result.get()
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await fetchTopic(id: id, filter: .all)
    }

    func fetchTopic(id: Int, filter: CommunityTopicPostFilter) async throws -> CommunityTopicDetail {
        let request = TopicRead(topicID: id, filter: filter)
        topicReads.append(request)
        let waiters = topicStartWaiters.removeValue(forKey: request) ?? []
        waiters.forEach { $0.resume() }
        if heldTopics.contains(request) {
            await withCheckedContinuation { topicReleaseWaiters[request, default: []].append($0) }
        }
        guard let topic = topicsByID[id] else { throw DiscourseError.invalidResponse }
        let posts = [
            CommunityPost(id: 940_401, cookedHTML: "<p>Synthetic first post.</p>", authorUsername: "fixture", postNumber: 1),
            CommunityPost(id: 940_402, cookedHTML: "<p>Synthetic second post.</p>", authorUsername: "fixture", postNumber: 2)
        ]
        let visiblePosts = filter == .all ? posts : [posts[1]]
        return CommunityTopicDetail(
            topic: topic, posts: visiblePosts, orderedPostIDs: visiblePosts.map(\.id),
            canReply: false, canEditMetadata: false
        )
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        feedCount += 1
        return []
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed, categoryId: Int?, continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        feedCount += 1
        return CommunityTopicPage(topics: [], continuation: nil)
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        throw DiscourseError.invalidResponse
    }

    func reads() -> ReadSnapshot {
        ReadSnapshot(categoryCount: categoryCount, feedCount: feedCount, topics: topicReads)
    }

    func waitUntilCategoryStarted() async {
        guard categoryCount == 0 else { return }
        await withCheckedContinuation { categoryStartWaiters.append($0) }
    }

    func waitUntilTopicStarted(_ request: TopicRead) async {
        guard !topicReads.contains(request) else { return }
        await withCheckedContinuation { topicStartWaiters[request, default: []].append($0) }
    }

    func releaseCategories() {
        holdsCategories = false
        let waiters = categoryReleaseWaiters
        categoryReleaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func releaseTopic(_ request: TopicRead) {
        heldTopics.remove(request)
        let waiters = topicReleaseWaiters.removeValue(forKey: request) ?? []
        waiters.forEach { $0.resume() }
    }
}
