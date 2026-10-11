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

    @MainActor
    func test_categoriesRetry_whenNewerSupersedesThenIsCancelled_restoresStableStateAndRejectsLateOlder() async {
        for retainsCatalog in [false, true] {
            let initialStarted = retainsCatalog
                ? expectation(description: "Initial retained catalog starts") : nil
            let olderStarted = expectation(description: "Older explicit Retry starts (retained: \(retainsCatalog))")
            let newerStarted = expectation(description: "Newer explicit Retry starts (retained: \(retainsCatalog))")
            let olderID = retainsCatalog ? 2 : 1
            let newerID = olderID + 1
            var observers = [olderID: olderStarted, newerID: newerStarted]
            if let initialStarted { observers[1] = initialStarted }
            let repository = ExplicitCategoryRetryRepository(startObservers: observers)
            let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
            sut.showCategories()
            let retained = retainsCatalog ? Self.categories : []
            let stableState: CommunityHubViewModel.State = retainsCatalog
                ? .loaded(categoryCount: retained.count, topicCount: 0) : .idle

            if let initialStarted {
                let initial = Task { await sut.retry() }
                await fulfillment(of: [initialStarted], timeout: 2)
                await repository.release(1, with: retained)
                await initial.value
                XCTAssertEqual(sut.categories, retained)
                XCTAssertEqual(sut.categoryState, stableState)
            }

            let older = Task { await sut.retry() }
            await fulfillment(of: [olderStarted], timeout: 2)
            let newer = Task { await sut.retry() }
            await fulfillment(of: [newerStarted], timeout: 2)
            guard await repository.hasStarted(newerID) else {
                // A mistaken metadata-style join must fail rather than hang.
                newer.cancel()
                older.cancel()
                await repository.releaseAll()
                await older.value
                await newer.value
                return
            }

            newer.cancel()
            await repository.release(newerID, with: [CommunityCategory(id: 30, name: "Cancelled newer")])
            await newer.value
            XCTAssertEqual(sut.categoryState, stableState)
            XCTAssertEqual(sut.categories, retained)
            XCTAssertEqual(sut.displaysCategories, retainsCatalog)

            await repository.release(olderID, with: [CommunityCategory(id: 20, name: "Late older")])
            await older.value
            XCTAssertEqual(sut.categoryState, stableState)
            XCTAssertEqual(sut.categories, retained)
            XCTAssertEqual(sut.displaysCategories, retainsCatalog)
            let cancelledRequests = await repository.cancelledRequests()
            XCTAssertEqual(cancelledRequests, Set([olderID, newerID]), "Explicit Retry must cancel the superseded transport; caller cancellation must reach the newer transport.")
            let startedRequests = await repository.startedRequests()
            XCTAssertEqual(startedRequests, Array(1...newerID))
        }
    }

    @MainActor
    func test_loadNavigationDestination_whenLoaderCancelledButLeafRemains_hydratesCategoryAndPreservesDiscussion() async {
        let topic = Self.topic(id: 1_003)
        let destination = CommunityTopicNavigationDestination(topic: topic)
        let repository = CategoryRestorationRepository(
            categories: [.success(Self.categories)], topics: [topic], holdCategories: true
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.navigationPath = [.topic(destination)]
        // Establish the still-visible discussion through the public topic seam,
        // without loading metadata. Cancellation must not race initial posts.
        await sut.loadTopic(id: topic.id)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])
        XCTAssertTrue(sut.categories.isEmpty)
        let primedReads = await repository.reads()
        XCTAssertEqual(primedReads.categoryCount, 0)

        let loader = Task { await sut.loadNavigationDestination(destination) }
        await repository.waitUntilCategoryStarted()
        loader.cancel()
        await repository.releaseCategories()
        await loader.value

        XCTAssertEqual(sut.navigationPath, [.topic(destination)])
        XCTAssertEqual(sut.topicDetail?.topic.id, topic.id)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])
        XCTAssertEqual(sut.categories, Self.categories, "A cancelled view task must not abandon metadata needed by the still-visible leaf.")
        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        let reads = await repository.reads()
        XCTAssertEqual(reads.categoryCount, 1)
        XCTAssertEqual(reads.feedCount, 0)
    }

    @MainActor
    func test_load_whenMetadataStartedFirstAndHubCancelled_preservesVisibleLeafCatalogOwner() async {
        let topic = Self.topic(id: 1_003)
        let destination = CommunityTopicNavigationDestination(topic: topic)
        let categoryStarted = expectation(description: "Visible leaf starts its held category read")
        let feedStarted = expectation(description: "Covered hub starts its held feed read")
        let repository = CategoryRestorationRepository(
            categories: [.success(Self.categories)], topics: [topic],
            holdCategories: true, holdFeed: true,
            categoryStarted: categoryStarted, feedStarted: feedStarted
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.navigationPath = [.topic(destination)]
        await sut.loadTopic(id: topic.id)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])

        let destinationLoad = Task { await sut.loadNavigationDestination(destination) }
        await fulfillment(of: [categoryStarted], timeout: 2)
        let metadataReads = await repository.reads()
        guard metadataReads.categoryCount == 1 else {
            XCTFail("The visible leaf must start exactly one held catalog read before hub startup.")
            destinationLoad.cancel()
            await repository.releaseFeed()
            await repository.releaseCategories()
            await destinationLoad.value
            return
        }

        // Unlike explicit Retry, ordinary covered-hub startup must join the
        // already-owned catalog read. Hold both transports through cancellation.
        let hubLoad = Task { await sut.load() }
        await fulfillment(of: [feedStarted], timeout: 2)
        let hubReads = await repository.reads()
        guard hubReads.feedCount == 1 else {
            XCTFail("Hub startup must reach its held feed read before cancellation.")
            hubLoad.cancel()
            destinationLoad.cancel()
            await repository.releaseFeed()
            await repository.releaseCategories()
            await hubLoad.value
            await destinationLoad.value
            return
        }

        hubLoad.cancel()
        await repository.releaseFeed()
        await repository.releaseCategories()
        await hubLoad.value
        await destinationLoad.value

        XCTAssertEqual(sut.navigationPath, [.topic(destination)])
        XCTAssertEqual(sut.topicDetail?.topic.id, topic.id)
        XCTAssertEqual(sut.topicDetail?.orderedPostIDs, [940_401, 940_402])
        XCTAssertEqual(sut.categories, Self.categories, "Covered-hub cancellation must not abandon the visible leaf's catalog.")
        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        let reads = await repository.reads()
        XCTAssertEqual(reads.categoryCount, 1, "Ordinary hub startup must not supersede a metadata-owned category read.")
        XCTAssertEqual(reads.feedCount, 1)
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
    private var holdsFeed: Bool
    private var heldTopics: Set<TopicRead>
    private let categoryStarted: XCTestExpectation?
    private let feedStarted: XCTestExpectation?
    private var categoryStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var categoryReleaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedReleaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicStartWaiters: [TopicRead: [CheckedContinuation<Void, Never>]] = [:]
    private var topicReleaseWaiters: [TopicRead: [CheckedContinuation<Void, Never>]] = [:]

    init(
        categories: [Result<[CommunityCategory], DiscourseError>],
        topics: [CommunityTopic],
        holdCategories: Bool = false,
        heldTopics: Set<TopicRead> = [],
        holdFeed: Bool = false,
        categoryStarted: XCTestExpectation? = nil,
        feedStarted: XCTestExpectation? = nil
    ) {
        categoryResults = categories
        topicsByID = Dictionary(uniqueKeysWithValues: topics.map { ($0.id, $0) })
        holdsCategories = holdCategories
        holdsFeed = holdFeed
        self.heldTopics = heldTopics
        self.categoryStarted = categoryStarted
        self.feedStarted = feedStarted
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        categoryCount += 1
        if categoryCount == 1 { categoryStarted?.fulfill() }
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
        await recordFeedRead()
        return []
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed, categoryId: Int?, continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        await recordFeedRead()
        return CommunityTopicPage(topics: [], continuation: nil)
    }

    private func recordFeedRead() async {
        feedCount += 1
        if feedCount == 1 { feedStarted?.fulfill() }
        if holdsFeed {
            await withCheckedContinuation { feedReleaseWaiters.append($0) }
        }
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

    func releaseFeed() {
        holdsFeed = false
        let waiters = feedReleaseWaiters
        feedReleaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}

/// Separate mock leaves the four metadata contracts unchanged. Responses ignore
/// cancellation until explicitly released, exposing both the transport flag and
/// the model's stable-state/generation checks without sleeps or scheduler yields.
private actor ExplicitCategoryRetryRepository: CommunityRepositoryProtocol {
    private let startObservers: [Int: XCTestExpectation]
    private var started: [Int] = []
    private var cancelled: Set<Int> = []
    private var pending: [Int: CheckedContinuation<[CommunityCategory], Never>] = [:]
    private var releases: [Int: [CommunityCategory]] = [:]
    private var isReleasedForCleanup = false

    init(startObservers: [Int: XCTestExpectation]) {
        self.startObservers = startObservers
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        let requestID = started.count + 1
        started.append(requestID)
        startObservers[requestID]?.fulfill()
        let response: [CommunityCategory]
        if let released = releases.removeValue(forKey: requestID) {
            response = released
        } else if isReleasedForCleanup {
            response = []
        } else {
            response = await withCheckedContinuation { pending[requestID] = $0 }
        }
        if Task.isCancelled { cancelled.insert(requestID) }
        return response
    }

    func release(_ requestID: Int, with categories: [CommunityCategory]) {
        if let continuation = pending.removeValue(forKey: requestID) {
            continuation.resume(returning: categories)
        } else {
            releases[requestID] = categories
        }
    }

    func releaseAll() {
        isReleasedForCleanup = true
        let continuations = Array(pending.values)
        pending.removeAll()
        continuations.forEach { $0.resume(returning: []) }
    }

    func hasStarted(_ requestID: Int) -> Bool { started.contains(requestID) }
    func startedRequests() -> [Int] { started }
    func cancelledRequests() -> Set<Int> { cancelled }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
}
