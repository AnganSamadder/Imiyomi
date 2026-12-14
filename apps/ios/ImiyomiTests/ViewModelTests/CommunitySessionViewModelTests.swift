import XCTest
import Testing
@testable import WaniKani
import WaniKaniCore

@MainActor
final class CommunitySessionViewModelTests: XCTestCase {
    func test_load_whenCredentialIsAbsent_presentsSignedOutWithoutExposingAccountState() async {
        let store = CommunityFixtureAuthSessionRecorder()
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.load()

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .signedOut)
        XCTAssertEqual(operations, [.load])
    }

    func test_load_whenCredentialExists_presentsStoredWithoutReturningCredential() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "fixture-secret")
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .credentialStored)
        XCTAssertFalse(String(describing: viewModel.state).contains("fixture-secret"))
    }

    func test_authorizationBoundary_whenPrepared_usesOfficialHostAndMinimumScopes() {
        let viewModel = CommunitySessionViewModel(
            sessionStore: CommunityFixtureAuthSessionRecorder(),
            boundaryAvailability: .fixtureReviewOnly
        )

        let intent = viewModel.prepareAuthorizationBoundary()

        XCTAssertEqual(intent?.officialHost, "community.wanikani.com")
        XCTAssertEqual(intent?.requestedScopes, [.read, .write])
        XCTAssertEqual(viewModel.state, .authorizationPending)

        viewModel.cancelAuthorizationBoundary()
        XCTAssertEqual(viewModel.state, .idle)
    }

    func test_load_whenSecureReadFails_exposesRetryableFailureAndRetryRecovers() async {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "fixture-secret",
            failsOnce: [.load]
        )
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .secureLoadFailed)

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .credentialStored)
    }

    func test_load_whileHeld_cannotBeReplacedByInvalidationAuthorizationOrClear() async {
        let store = HeldCommunityAuthSessionLoadStore(token: "fixture-secret")
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        let load = Task { @MainActor in
            await viewModel.load()
        }
        await store.waitUntilLoadBegins()

        XCTAssertEqual(viewModel.state, .checking)

        viewModel.markSessionInvalid(.revoked)
        XCTAssertNil(viewModel.prepareAuthorizationBoundary())
        await viewModel.signOutOnDevice()
        await viewModel.clearAccountData()

        XCTAssertEqual(viewModel.state, .checking)
        XCTAssertNil(viewModel.clearOperation)

        await store.releaseLoad()
        await load.value

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .credentialStored)
        XCTAssertNil(viewModel.clearOperation)
        XCTAssertEqual(operations, [.load])
    }

    func test_signOutOnDevice_whenDeleteFails_recoveryRetriesOnlyLocalSignOut() async {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "fixture-secret",
            failsOnce: [.delete]
        )
        let viewModel = CommunitySessionViewModel(sessionStore: store)
        await viewModel.load()

        await viewModel.signOutOnDevice()
        XCTAssertEqual(viewModel.state, .secureClearFailed)
        XCTAssertEqual(viewModel.clearOperation, .localSignOut)

        await viewModel.retrySecureClear()

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .signedOut)
        XCTAssertNil(viewModel.clearOperation)
        XCTAssertEqual(operations, [.load, .delete, .delete])
    }

    func test_sessionInvalidationReasons_remainDistinctAndRecoverAtAuthorizationBoundary() {
        let viewModel = CommunitySessionViewModel(
            sessionStore: CommunityFixtureAuthSessionRecorder(token: "fixture-secret"),
            boundaryAvailability: .fixtureReviewOnly
        )

        viewModel.markSessionInvalid(.expired)
        XCTAssertEqual(viewModel.state, .expired)
        viewModel.markSessionInvalid(.revoked)
        XCTAssertEqual(viewModel.state, .revoked)
        viewModel.markSessionInvalid(.permissionDenied)
        XCTAssertEqual(viewModel.state, .permissionDenied)

        _ = viewModel.prepareAuthorizationBoundary()
        XCTAssertEqual(viewModel.state, .authorizationPending)
    }

    func test_clearAccountData_whenRequested_usesAccountClearAndEndsSignedOut() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "fixture-secret")
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.clearAccountData()

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .signedOut)
        XCTAssertEqual(operations, [.accountClear])
    }

    func test_clearAccountData_whenClearFails_retryReplaysAccountClearWithoutDeletingCredential() async {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "fixture-secret",
            failsOnce: [.accountClear]
        )
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.clearAccountData()
        XCTAssertEqual(viewModel.state, .secureClearFailed)
        XCTAssertEqual(viewModel.clearOperation, .accountData)

        await viewModel.retrySecureClear()

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .signedOut)
        XCTAssertNil(viewModel.clearOperation)
        XCTAssertEqual(operations, [.accountClear, .accountClear])
    }

    func test_clearAccountData_whileHeld_cannotBeRelabeledByInvalidationAuthorizationOrSignOut() async {
        let store = HeldFailingCommunityAuthSessionStore(token: "fixture-secret")
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        let accountClear = Task { @MainActor in
            await viewModel.clearAccountData()
        }
        await store.waitUntilAccountClearBegins()

        XCTAssertEqual(viewModel.state, .clearing)
        XCTAssertEqual(viewModel.clearOperation, .accountData)

        viewModel.markSessionInvalid(.revoked)
        XCTAssertNil(viewModel.prepareAuthorizationBoundary())
        await viewModel.signOutOnDevice()

        XCTAssertEqual(viewModel.state, .clearing)
        XCTAssertEqual(viewModel.clearOperation, .accountData)

        await store.releaseAccountClear()
        await accountClear.value

        let operations = await store.recordedOperations()
        XCTAssertEqual(viewModel.state, .secureClearFailed)
        XCTAssertEqual(viewModel.clearOperation, .accountData)
        XCTAssertEqual(operations, [.accountClear])
    }
}

@MainActor
struct CommunitySessionCredentialClassificationTests {
    @Test("Whitespace-only credentials remain signed out")
    func test_load_whenCredentialContainsOnlyWhitespace_presentsSignedOut() async {
        let store = CommunityFixtureAuthSessionRecorder(token: " \n\t ")
        let viewModel = CommunitySessionViewModel(sessionStore: store)

        await viewModel.load()

        let operations = await store.recordedOperations()
        #expect(viewModel.state == .signedOut)
        #expect(operations == [.load])
    }
}

@MainActor
struct CommunityReadFixtureScriptTests {
    @Test("Cancelling before a request is held removes its observation waiter")
    func test_waitUntilHeld_whenCancelledBeforeRequest_returnsWithoutConsumingRequest() async throws {
        let request = CommunityReadFixtureRequest.latest(
            categoryID: nil,
            continuation: nil
        )
        let topic = CommunityTopic(id: 8_000, title: "Still available", postsCount: 1)
        let script = CommunityReadFixtureScript(plan: [
            request: [
                .succeed(
                    .topicPage(CommunityTopicPage(topics: [topic], continuation: nil))
                )
            ]
        ])
        let observation = Task {
            await script.waitUntilHeld(request)
        }
        while await script.pendingHeldObservationCount(for: request) == 0 {
            await Task.yield()
        }

        observation.cancel()
        await observation.value

        #expect(await script.pendingHeldObservationCount(for: request) == 0)
        let response = try await script.execute(request)
        #expect(response == .topicPage(CommunityTopicPage(topics: [topic], continuation: nil)))
        #expect(await script.observedRequests() == [request])
    }

    @Test("Simple Search trims its request identity and rejects empty input")
    func test_searchCommunity_whenUsingSimpleOverload_normalizesBeforeDispatch() async throws {
        let normalizedRequest = CommunityAdvancedSearchRequest(
            query: "kanji",
            scope: .topicsAndPosts
        )
        let identity = CommunityReadFixtureRequest.search(
            request: normalizedRequest,
            page: 1
        )
        let match = CommunityTopicPostSearchResult(
            topic: CommunityTopic(id: 8_003, title: "Kanji", postsCount: 2)
        )
        let expected = CommunitySearchResults.topicsAndPosts([match])
        let script = CommunityReadFixtureScript(plan: [
            identity: [
                .succeed(
                    .searchPage(CommunitySearchPage(
                        results: expected,
                        page: 1,
                        hasMoreResults: false
                    ))
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )

        let result = try await repository.searchCommunity(
            query: "  kanji\n",
            scope: .topicsAndPosts
        )
        #expect(result == expected)

        do {
            _ = try await repository.searchCommunity(
                query: " \n\t ",
                scope: .topicsAndPosts
            )
            Issue.record("Expected whitespace-only Search input to be rejected.")
        } catch let error as DiscourseError {
            #expect(error == .invalidResponse)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(await script.observedRequests() == [identity])
    }

    @Test("Latest pagination preserves its source and opaque continuation")
    func test_loadMoreTopics_whenLatestSelected_preservesContinuation() async {
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstRequest = CommunityReadFixtureRequest.latest(
            categoryID: nil,
            continuation: nil
        )
        let secondRequest = CommunityReadFixtureRequest.latest(
            categoryID: nil,
            continuation: continuation
        )
        let firstTopic = CommunityTopic(id: 8_001, title: "Latest first page", postsCount: 4)
        let secondTopic = CommunityTopic(id: 8_002, title: "Latest second page", postsCount: 2)
        let script = CommunityReadFixtureScript(plan: [
            firstRequest: [
                .succeed(
                    .topicPage(
                        CommunityTopicPage(
                            topics: [firstTopic],
                            continuation: continuation
                        )
                    )
                )
            ],
            secondRequest: [
                .succeed(
                    .topicPage(
                        CommunityTopicPage(topics: [secondTopic], continuation: nil)
                    )
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )
        let viewModel = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await viewModel.showLatest()

        #expect(viewModel.visibleTopics == [firstTopic])
        #expect(viewModel.topicPaginationState == .idle)

        await viewModel.loadMoreTopics()

        #expect(viewModel.visibleTopics == [firstTopic, secondTopic])
        #expect(viewModel.topicPaginationState == .exhausted)
        #expect(await script.observedRequests() == [firstRequest, secondRequest])
    }

    @Test("Top loading and empty state stay owned by the selected period")
    func topPeriodOwnsHeldReleaseAndResult() async throws {
        let monthlyRequest = CommunityReadFixtureRequest.top(
            period: .monthly,
            categoryID: nil,
            continuation: nil
        )
        let yearlyRequest = CommunityReadFixtureRequest.top(
            period: .yearly,
            categoryID: nil,
            continuation: nil
        )
        let yearlyTopic = CommunityTopic(id: 9_001, title: "Year fixture", postsCount: 3)
        let script = CommunityReadFixtureScript(plan: [
            monthlyRequest: [
                .holdThenSucceed(
                    .topicPage(CommunityTopicPage(topics: [], continuation: nil))
                )
            ],
            yearlyRequest: [
                .succeed(
                    .topicPage(
                        CommunityTopicPage(topics: [yearlyTopic], continuation: nil)
                    )
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )
        let viewModel = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        let monthlyLoad = Task { await viewModel.showTop(period: .monthly) }
        await script.waitUntilHeld(monthlyRequest)

        #expect(viewModel.selectedTopPeriod == .monthly)
        #expect(viewModel.state == .loading)
        #expect(await script.release(yearlyRequest) == false)
        #expect(await script.release(monthlyRequest))
        await monthlyLoad.value
        #expect(viewModel.state == .empty)

        await viewModel.showTop(period: .yearly)

        #expect(viewModel.selectedTopPeriod == .yearly)
        #expect(viewModel.state == .loaded(categoryCount: 0, topicCount: 1))
        #expect(viewModel.visibleTopics == [yearlyTopic])
        #expect(await script.observedRequests() == [monthlyRequest, yearlyRequest])
    }

    @Test("Top pagination preserves its selected period and opaque continuation")
    func test_loadMoreTopics_whenTopSelected_preservesPeriodAndContinuation() async {
        let continuation = CommunityPageContinuation(value: "/top/monthly?page=1")
        let firstRequest = CommunityReadFixtureRequest.top(
            period: .monthly,
            categoryID: nil,
            continuation: nil
        )
        let secondRequest = CommunityReadFixtureRequest.top(
            period: .monthly,
            categoryID: nil,
            continuation: continuation
        )
        let firstTopic = CommunityTopic(id: 9_001, title: "First page", postsCount: 3)
        let secondTopic = CommunityTopic(id: 9_002, title: "Second page", postsCount: 2)
        let script = CommunityReadFixtureScript(plan: [
            firstRequest: [
                .succeed(
                    .topicPage(
                        CommunityTopicPage(
                            topics: [firstTopic],
                            continuation: continuation
                        )
                    )
                )
            ],
            secondRequest: [
                .succeed(
                    .topicPage(
                        CommunityTopicPage(topics: [secondTopic], continuation: nil)
                    )
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )
        let viewModel = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await viewModel.showTop(period: .monthly)

        #expect(viewModel.visibleTopics == [firstTopic])
        #expect(viewModel.topicPaginationState == .idle)

        await viewModel.loadMoreTopics()

        #expect(viewModel.visibleTopics == [firstTopic, secondTopic])
        #expect(viewModel.topicPaginationState == .exhausted)
        #expect(await script.observedRequests() == [firstRequest, secondRequest])
    }

    @Test("Top script preserves every typed first-page failure")
    func topFailuresRemainDistinct() async {
        let request = CommunityReadFixtureRequest.top(
            period: .yearly,
            categoryID: nil,
            continuation: nil
        )
        let cases: [(CommunityReadFixtureFailure, CommunityHubViewModel.State)] = [
            (.signedOut, .signedOut),
            (.offline, .offline),
            (.serverError(statusCode: 503), .serverError(statusCode: 503)),
            (.permissionDenied, .permissionDenied),
            (.unavailable, .unavailable),
            (.malformed, .malformed)
        ]

        for (failure, expectedState) in cases {
            let script = CommunityReadFixtureScript(plan: [request: [.fail(failure)]])
            let repository = CommunityReadFixtureRepository(
                base: CommunityReadFixtureDenyAllRepository(),
                script: script
            )
            let viewModel = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true
            )

            await viewModel.showTop(period: .yearly)

            #expect(viewModel.state == expectedState)
            #expect(await script.observedRequests() == [request])
        }
    }

    @Test("Cancelling a held Top read removes only its exact release waiter")
    func heldTopCancellationDoesNotLeaveAReleasableRequest() async {
        let request = CommunityReadFixtureRequest.top(
            period: .quarterly,
            categoryID: nil,
            continuation: nil
        )
        let script = CommunityReadFixtureScript(plan: [
            request: [
                .holdThenSucceed(
                    .topicPage(CommunityTopicPage(topics: [], continuation: nil))
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )
        let load = Task {
            try await repository.fetchTopicPage(
                feed: .top(.quarterly),
                categoryId: nil,
                continuation: nil
            )
        }
        await script.waitUntilHeld(request)

        load.cancel()
        do {
            _ = try await load.value
            Issue.record("Expected the held request to finish as cancelled.")
        } catch is CancellationError {
            // Expected: the local hold was removed without publishing fixture data.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(await script.release(request) == false)
    }

    @Test("Search rate-limit retry replays the frozen request and page")
    func searchRetryPreservesFrozenRequestAndPage() async throws {
        let clock = CommunityReadFixtureClock(now: Date(timeIntervalSince1970: 20_000))
        let request = CommunityAdvancedSearchRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            authorUsername: "alice",
            sort: .mostViewed
        )
        let firstRequest = CommunityReadFixtureRequest.search(request: request, page: 1)
        let secondRequest = CommunityReadFixtureRequest.search(request: request, page: 2)
        let firstResult = CommunityTopicPostSearchResult(
            topic: CommunityTopic(id: 101, title: "First", postsCount: 1)
        )
        let secondResult = CommunityTopicPostSearchResult(
            topic: CommunityTopic(id: 102, title: "Second", postsCount: 1)
        )
        let script = CommunityReadFixtureScript(plan: [
            firstRequest: [
                .succeed(
                    .searchPage(
                        CommunitySearchPage(
                            results: .topicsAndPosts([firstResult]),
                            page: 1,
                            hasMoreResults: true
                        )
                    )
                )
            ],
            secondRequest: [
                .fail(.rateLimited(retryAfter: 30)),
                .succeed(
                    .searchPage(
                        CommunitySearchPage(
                            results: .topicsAndPosts([secondResult]),
                            page: 2,
                            hasMoreResults: false
                        )
                    )
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )
        let viewModel = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )
        viewModel.setSearchQuery("kanji")
        viewModel.setAdvancedSearchAuthor("alice")
        viewModel.setAdvancedSearchSort(.mostViewed)

        await viewModel.search()
        await viewModel.loadMoreSearchResults()

        #expect(viewModel.searchResultCount == 1)
        #expect(viewModel.searchPaginationState == .rateLimited(retryAfter: 30))
        #expect(viewModel.canRetryMoreSearchResults(at: clock.now) == false)
        await viewModel.retryMoreSearchResults()
        #expect(await script.observedRequests() == [firstRequest, secondRequest])

        clock.now = clock.now.addingTimeInterval(30)
        await viewModel.retryMoreSearchResults()

        #expect(viewModel.searchResultCount == 2)
        #expect(viewModel.searchPaginationState == .exhausted)
        #expect(
            await script.observedRequests()
                == [firstRequest, secondRequest, secondRequest]
        )
    }

    @Test("Unscripted Search identity fails closed instead of falling through")
    func unexpectedSearchRequestFailsClosed() async {
        let plannedRequest = CommunityAdvancedSearchRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            authorUsername: "alice"
        )
        let unexpectedRequest = CommunityAdvancedSearchRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            authorUsername: "bob"
        )
        let plannedIdentity = CommunityReadFixtureRequest.search(
            request: plannedRequest,
            page: 1
        )
        let unexpectedIdentity = CommunityReadFixtureRequest.search(
            request: unexpectedRequest,
            page: 1
        )
        let script = CommunityReadFixtureScript(plan: [
            plannedIdentity: [
                .succeed(
                    .searchPage(
                        CommunitySearchPage(
                            results: .topicsAndPosts([]),
                            page: 1,
                            hasMoreResults: false
                        )
                    )
                )
            ]
        ])
        let repository = CommunityReadFixtureRepository(
            base: CommunityReadFixtureDenyAllRepository(),
            script: script
        )

        do {
            _ = try await repository.searchCommunityPage(
                request: unexpectedRequest,
                page: 1
            )
            Issue.record("Expected the unscripted request to fail closed.")
        } catch let error as CommunityReadFixtureScriptError {
            #expect(error == .unexpectedRequest(unexpectedIdentity))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(await script.observedRequests() == [unexpectedIdentity])
    }
}

@MainActor
private final class CommunityReadFixtureClock: CommunityClockProtocol {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}

private actor CommunityReadFixtureDenyAllRepository: CommunityRepositoryProtocol {
    private enum UnexpectedRead: Error {
        case denied
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        throw UnexpectedRead.denied
    }

    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] {
        throw UnexpectedRead.denied
    }

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation _: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        throw UnexpectedRead.denied
    }

    func searchTopics(query _: String) async throws -> [CommunityTopic] {
        throw UnexpectedRead.denied
    }

    func searchCommunity(
        query _: String,
        scope _: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        throw UnexpectedRead.denied
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw UnexpectedRead.denied
    }

    func fetchTopicPosts(
        topicID _: Int,
        postIDs _: [Int]
    ) async throws -> [CommunityPost] {
        throw UnexpectedRead.denied
    }
}

private actor HeldFailingCommunityAuthSessionStore: CommunityAuthSessionStore {
    private var token: String?
    private var operations: [CommunityAuthSessionPersistenceOperation] = []
    private var accountClearStarted = false
    private var accountClearStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var accountClearRelease: CheckedContinuation<Void, Never>?

    init(token: String?) {
        self.token = token
    }

    func currentAuthToken() async throws -> String? {
        operations.append(.load)
        return token
    }

    func saveAuthToken(
        _ token: String
    ) async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.save)
        self.token = token
        return .saved
    }

    func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.delete)
        token = nil
        return .deleted
    }

    func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.accountClear)
        accountClearStarted = true
        let waiters = accountClearStartWaiters
        accountClearStartWaiters.removeAll()
        waiters.forEach { $0.resume() }

        await withCheckedContinuation { continuation in
            accountClearRelease = continuation
        }
        throw CommunityAuthSessionPersistenceError.accountClearFailed
    }

    func waitUntilAccountClearBegins() async {
        guard !accountClearStarted else { return }
        await withCheckedContinuation { continuation in
            accountClearStartWaiters.append(continuation)
        }
    }

    func releaseAccountClear() {
        let continuation = accountClearRelease
        accountClearRelease = nil
        continuation?.resume()
    }

    func recordedOperations() -> [CommunityAuthSessionPersistenceOperation] {
        operations
    }
}

private actor HeldCommunityAuthSessionLoadStore: CommunityAuthSessionStore {
    private var token: String?
    private var operations: [CommunityAuthSessionPersistenceOperation] = []
    private var loadStarted = false
    private var loadStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var loadRelease: CheckedContinuation<Void, Never>?

    init(token: String?) {
        self.token = token
    }

    func currentAuthToken() async throws -> String? {
        operations.append(.load)
        loadStarted = true
        let waiters = loadStartWaiters
        loadStartWaiters.removeAll()
        waiters.forEach { $0.resume() }

        await withCheckedContinuation { continuation in
            loadRelease = continuation
        }
        return token
    }

    func saveAuthToken(
        _ token: String
    ) async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.save)
        self.token = token
        return .saved
    }

    func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.delete)
        token = nil
        return .deleted
    }

    func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome {
        operations.append(.accountClear)
        token = nil
        return .accountCleared
    }

    func waitUntilLoadBegins() async {
        guard !loadStarted else { return }
        await withCheckedContinuation { continuation in
            loadStartWaiters.append(continuation)
        }
    }

    func releaseLoad() {
        let continuation = loadRelease
        loadRelease = nil
        continuation?.resume()
    }

    func recordedOperations() -> [CommunityAuthSessionPersistenceOperation] {
        operations
    }
}
