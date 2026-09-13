import XCTest
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class HermeticFixtureScriptRootAdoptionTests: XCTestCase {
    private var runIDs: [String] = []

    override func tearDown() {
        for runID in runIDs {
            RootAppRuntime.disposeFixtureState(runID: runID)
        }
        runIDs.removeAll()
        super.tearDown()
    }

    func test_launchSelection_resolvesOnlyOneExactClosedCatalogIdentifier() throws {
        let keys = HermeticFixtureScriptCatalog.wave85Foundation.allStateKeys
        let key = try XCTUnwrap(keys.first)

        XCTAssertNil(try FixtureScriptLaunchSelection.resolve(arguments: []))
        for catalogKey in keys {
            XCTAssertEqual(
                try FixtureScriptLaunchSelection.resolve(
                    arguments: [
                        FixtureScriptLaunchSelection.argument,
                        catalogKey.storageIdentifier
                    ]
                ),
                FixtureScriptLaunchSelection(
                    identifier: catalogKey.storageIdentifier,
                    selector: selector(for: catalogKey)
                )
            )
        }
        for lifecycleScript in HermeticFixtureScriptCatalog.wave85Foundation
            .reviewLifecycleScripts {
            let identifier = FixtureScriptLaunchSelection.lifecycleIdentifier(
                for: lifecycleScript
            )
            XCTAssertEqual(
                try FixtureScriptLaunchSelection.resolve(arguments: [
                    FixtureScriptLaunchSelection.argument,
                    identifier
                ]),
                FixtureScriptLaunchSelection(
                    identifier: identifier,
                    reviewLifecycleScript: lifecycleScript
                )
            )
        }
        XCTAssertThrowsError(
            try FixtureScriptLaunchSelection.resolve(arguments: [
                FixtureScriptLaunchSelection.argument,
                key.storageIdentifier,
                FixtureScriptLaunchSelection.argument,
                key.storageIdentifier
            ])
        ) { error in
            XCTAssertEqual(error as? FixtureScriptLaunchSelectionError, .duplicateSelectorFlag)
        }
        XCTAssertThrowsError(
            try FixtureScriptLaunchSelection.resolve(
                arguments: [FixtureScriptLaunchSelection.argument]
            )
        ) { error in
            XCTAssertEqual(error as? FixtureScriptLaunchSelectionError, .missingSelectorIdentifier)
        }
        let accidentallySuppliedSecret = "secret-fixture-value-that-must-not-be-retained"
        XCTAssertThrowsError(
            try FixtureScriptLaunchSelection.resolve(
                arguments: [FixtureScriptLaunchSelection.argument, accidentallySuppliedSecret]
            )
        ) { error in
            XCTAssertEqual(
                error as? FixtureScriptLaunchSelectionError,
                .unknownSelectorIdentifier
            )
            XCTAssertFalse(String(describing: error).contains(accidentallySuppliedSecret))
        }
    }

    func test_fixtureRoot_scriptSelectorAloneCannotConstructProduction() throws {
        let key = try XCTUnwrap(HermeticFixtureScriptCatalog.wave85Foundation.allStateKeys.first)
        let runID = "script-only-fixture-root-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [FixtureScriptLaunchSelection.argument, key.storageIdentifier]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        var productionRuntimeBuildCount = 0

        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                preconditionFailure(
                    "A fixture script selector must never construct production dependencies."
                )
            }
        )

        XCTAssertTrue(runtime.isFixture)
        XCTAssertEqual(productionRuntimeBuildCount, 0)
        XCTAssertEqual(runtime.fixtureScriptSelection?.identifier, key.storageIdentifier)
        XCTAssertNotNil(runtime.fixtureScriptExecutor)
        XCTAssertTrue(runtime.makeExternalEffectsNetworkClient() is DenyAllFixtureNetworkClient)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_selectedFailOnceScriptPersistsAcrossReconstructionWithoutProduction()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.progress]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline)
                })
        )
        let selector = HermeticFixtureScriptSelector.read(surface: .progress, script: script)
        let runID = "root-script-adoption-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        var requestedAccountIDs: [String] = []

        func makeRuntime() -> RootAppRuntime {
            RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeFixtureScriptCapability: { accountID in
                    requestedAccountIDs.append(accountID)
                    return try .testingFixtureProcess(
                        arguments: arguments,
                        environment: environment,
                        boundaryIsActive: true,
                        accountID: accountID
                    )
                },
                makeProductionRuntime: {
                    XCTFail("Fixture script selection must never construct production root.")
                    fatalError("Production root constructed from fixture script selection.")
                }
            )
        }

        let firstRuntime = makeRuntime()
        XCTAssertTrue(firstRuntime.isFixture)
        XCTAssertEqual(firstRuntime.fixtureScriptSelection?.selector, selector)
        let firstViewModel = firstRuntime.container.makeProgressOverviewViewModel()
        await firstViewModel.load()
        XCTAssertEqual(
            firstViewModel.state,
            .failed(NetworkError.noConnection.localizedDescription)
        )

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructedRuntime = makeRuntime()
        let reconstructedViewModel = reconstructedRuntime.container.makeProgressOverviewViewModel()
        await reconstructedViewModel.load()
        XCTAssertEqual(reconstructedViewModel.state, .loaded)
        XCTAssertNotNil(reconstructedViewModel.snapshot)
        let reconstructedExecutor = try XCTUnwrap(reconstructedRuntime.fixtureScriptExecutor)
        let reconstructedAttemptCount = try await reconstructedExecutor.consumedAttemptCount(
            for: selector
        )
        XCTAssertEqual(reconstructedAttemptCount, 2)
        XCTAssertEqual(
            requestedAccountIDs,
            [FixtureAccountScenario.activeMidLevel.rawValue,
             FixtureAccountScenario.activeMidLevel.rawValue]
        )
    }

    func test_fixtureRoot_communityLatestReadScriptFailsOnceThenRecoversAcrossRelaunchWithoutMutationTransport()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline)
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-latest-adoption-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page1"
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        func makeRuntime() -> RootAppRuntime {
            RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeFixtureScriptCapability: { accountID in
                    try .testingFixtureProcess(
                        arguments: arguments,
                        environment: environment,
                        boundaryIsActive: true,
                        accountID: accountID
                    )
                },
                makeProductionRuntime: {
                    XCTFail("Community read selection constructed production root.")
                    fatalError("Community read selection constructed production root.")
                }
            )
        }

        let firstRuntime = makeRuntime()
        let firstContainer = try XCTUnwrap(
            firstRuntime.container as? UITestDashboardAppContainer
        )
        let firstRepository = firstContainer.makeCommunityRepository()
        XCTAssertTrue(firstRepository is CommunityReadFixtureRepository)
        XCTAssertTrue(
            firstContainer.makeFixtureCommunityMutationRepository()
                is FixtureCommunityRepository
        )
        do {
            _ = try await firstRepository.fetchTopicPage(
                feed: .latest,
                categoryId: nil,
                continuation: nil
            )
            XCTFail("The first exact Latest request must fail locally.")
        } catch DiscourseError.transport {
            // Expected deterministic fail-once state.
        }
        XCTAssertEqual(firstRuntime.fixtureIsolation?.snapshot().externalRequests, [])

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructedRuntime = makeRuntime()
        let reconstructedRepository = reconstructedRuntime.container.makeCommunityRepository()
        let page = try await reconstructedRepository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(page.topics.count, 10)
        XCTAssertNotNil(page.continuation)
        let executor = try XCTUnwrap(reconstructedRuntime.fixtureScriptExecutor)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 2)
        XCTAssertEqual(reconstructedRuntime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communityTopLoadedTargetProvidesDenseOfficialRowMetadata()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-top-density-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "top.yearly.page1"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = runtime.container.makeCommunityRepository()

        let page = try await repository.fetchTopicPage(
            feed: .top(.yearly),
            categoryId: nil,
            continuation: nil
        )
        let topic = try XCTUnwrap(page.topics.first)

        XCTAssertEqual(topic.id, 6_001)
        XCTAssertEqual(topic.title, "Fixture yearly top topic 1")
        XCTAssertEqual(topic.postsCount, 25)
        XCTAssertEqual(topic.slug, "fixture-yearly-top-topic-1")
        XCTAssertEqual(topic.categoryID, 1)
        XCTAssertTrue(topic.isPinned)
        XCTAssertFalse(topic.isClosed)
        XCTAssertFalse(topic.isSolved)
        XCTAssertEqual(topic.createdAt, Date(timeIntervalSince1970: 1_700_003_600))
        XCTAssertEqual(topic.lastPostedAt, Date(timeIntervalSince1970: 1_700_025_200))
        XCTAssertEqual(topic.viewCount, 1_337)
        XCTAssertEqual(topic.likeCount, 5)
        XCTAssertEqual(
            topic.participants,
            [
                CommunityTopicParticipant(
                    userID: 60_011,
                    username: "fixture-author-1",
                    displayName: "Fixture Author 1",
                    isLatestPoster: false
                ),
                CommunityTopicParticipant(
                    userID: 60_012,
                    username: "fixture-reader-1",
                    displayName: "Fixture Reader 1",
                    isLatestPoster: true
                )
            ]
        )
        XCTAssertEqual(
            topic.excerptHTML,
            "<p>Deterministic discussion summary for fixture topic 1.</p>"
        )
        XCTAssertEqual(
            page.continuation,
            CommunityPageContinuation(
                value: "/fixture/community/top-yearly/all?page=2"
            )
        )
        let presentation = CommunityTopicRowPresentation(
            topic: topic,
            categories: [CommunityCategory(id: 1, name: "Japanese Language")],
            selectedCategoryName: nil
        )
        XCTAssertEqual(presentation.categoryName, "Japanese Language")
        XCTAssertEqual(presentation.statuses, [.pinned])
        XCTAssertEqual(presentation.replyCount, 24)
        XCTAssertEqual(presentation.viewCount, 1_337)
        XCTAssertEqual(presentation.participants, topic.participants)
        XCTAssertEqual(
            presentation.excerptText,
            "Deterministic discussion summary for fixture topic 1."
        )
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communityReadScriptTargetsOnlyFrozenContinuationIdentity()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityTopicPagination]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityTopicPagination,
            script: script
        )
        let runID = "root-community-page2-identity-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page2"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = runtime.container.makeCommunityRepository()

        let firstPage = try await repository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(firstPage.topics.count, 10)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let attemptCountBeforeTarget = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCountBeforeTarget, 0)

        let secondPage = try await repository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: CommunityPageContinuation(
                value: "/fixture/community/latest/all?page=2"
            )
        )
        XCTAssertEqual(secondPage.topics.count, 15)
        XCTAssertNil(secondPage.continuation)
        let attemptCountAfterTarget = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCountAfterTarget, 1)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communitySearchEmptyScriptPreservesSelectedResultFamily()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communitySearch]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communitySearch,
            script: script
        )
        let runID = "root-community-search-empty-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "search.categories.wanikani.page1",
            "-FixtureCommunityReadContent", "empty"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = runtime.container.makeCommunityRepository()
        let paginated = try XCTUnwrap(
            repository as? any CommunityPaginatedSearchRepositoryProtocol
        )

        let page = try await paginated.searchCommunityPage(
            request: CommunityAdvancedSearchRequest(
                query: "wanikani",
                scope: .categories
            ),
            page: 1
        )
        XCTAssertEqual(page.results, .categories([]))
        XCTAssertEqual(page.page, 1)
        XCTAssertFalse(page.hasMoreResults)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 1)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communitySearchPageTwoTargetProvidesItsFrozenPageWithoutExtraFlags()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communitySearch]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communitySearch,
            script: script
        )
        let runID = "root-community-search-page2-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "search.posts.dashboard.page2"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = runtime.container.makeCommunityRepository()
        let paginated = try XCTUnwrap(
            repository as? any CommunityPaginatedSearchRepositoryProtocol
        )

        let page = try await paginated.searchCommunityPage(
            request: CommunityAdvancedSearchRequest(
                query: "dashboard",
                scope: .topicsAndPosts
            ),
            page: 2
        )
        XCTAssertEqual(page.page, 2)
        XCTAssertEqual(page.results.count, 1)
        XCTAssertTrue(page.hasMoreResults)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 1)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communityRefreshBaselineAndFailureProgressDurablyAcrossRelaunch()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .refresh &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline) &&
                        $0.dataPolicy == .retainLoadedData
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-refresh-relaunch-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page1"
        ]

        let firstRuntime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let firstRepository = firstRuntime.container.makeCommunityRepository()
        let baseline = try await firstRepository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(baseline.topics.count, 10)
        let firstExecutor = try XCTUnwrap(firstRuntime.fixtureScriptExecutor)
        let countAfterBaseline = try await firstExecutor.consumedAttemptCount(for: selector)
        XCTAssertEqual(countAfterBaseline, 0)
        do {
            _ = try await firstRepository.fetchTopicPage(
                feed: .latest,
                categoryId: nil,
                continuation: nil
            )
            XCTFail("The selected refresh must fail once after its loaded baseline.")
        } catch DiscourseError.transport {
            // Expected local refresh failure with retained loaded data.
        }

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = makeCommunityRuntime(arguments: arguments, runID: runID)
        let recovered = try await reconstructed.container.makeCommunityRepository().fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(recovered.topics.count, 10)
        let executor = try XCTUnwrap(reconstructed.fixtureScriptExecutor)
        let finalAttemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(finalAttemptCount, 2)
        XCTAssertEqual(reconstructed.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_communityScriptSuccessUsesNeutralPayloadWhileFallbackRetainsScenario()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-neutral-payload-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityOffline.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page1"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = runtime.container.makeCommunityRepository()

        let exactPage = try await repository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(exactPage.topics.count, 10)
        do {
            _ = try await repository.fetchTopicPage(
                feed: .top(.weekly),
                categoryId: nil,
                continuation: nil
            )
            XCTFail("A non-target request must retain the selected legacy scenario.")
        } catch DiscourseError.transport {
            // Expected fallback behavior from the hermetic offline scenario.
        }
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_cancelledCommunityRefreshDoesNotAdvanceDurableBaseline()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .refresh &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline) &&
                        $0.dataPolicy == .retainLoadedData
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-cancelled-refresh-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page1"
        ]
        let firstRuntime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let firstRepository = firstRuntime.container.makeCommunityRepository()
        let cancelledLoad = Task { () -> Error? in
            withUnsafeCurrentTask { task in task?.cancel() }
            do {
                _ = try await firstRepository.fetchTopicPage(
                    feed: .latest,
                    categoryId: nil,
                    continuation: nil
                )
                return nil
            } catch {
                return error
            }
        }
        let cancellationError = await cancelledLoad.value
        XCTAssertTrue(cancellationError is CancellationError)
        let firstExecutor = try XCTUnwrap(firstRuntime.fixtureScriptExecutor)
        let countAfterCancellation = try await firstExecutor.consumedAttemptCount(for: selector)
        XCTAssertEqual(countAfterCancellation, 0)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = makeCommunityRuntime(arguments: arguments, runID: runID)
        let repository = reconstructed.container.makeCommunityRepository()
        let baseline = try await repository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        XCTAssertEqual(baseline.topics.count, 10)
        let executor = try XCTUnwrap(reconstructed.fixtureScriptExecutor)
        let countAfterBaseline = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(countAfterBaseline, 0)
        do {
            _ = try await repository.fetchTopicPage(
                feed: .latest,
                categoryId: nil,
                continuation: nil
            )
            XCTFail("The first non-cancelled refresh attempt must still fail once.")
        } catch DiscourseError.transport {
            // Expected because cancellation did not consume or advance the script.
        }
        XCTAssertEqual(reconstructed.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_unadoptedHeldReadDoesNotExposeManualReleaseControl()
        throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityTopic]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .heldUntilReleased &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityTopic,
            script: script
        )
        let runID = "root-community-unadopted-release-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureManualLoadingControl"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)

        XCTAssertNil(runtime.fixtureManualLoadingController)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_heldCommunityReadUsesExactManualReleaseWithoutReleasingSettings()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation
                .readScriptsBySurface[.communityFeedRefresh]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .heldUntilReleased &&
                        $0.outcome == .succeeds
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .communityFeedRefresh,
            script: script
        )
        let runID = "root-community-held-release-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureCommunityReadTarget", "latest.root.page1",
            "-FixtureSettingsLoadHold",
            "-FixtureManualLoadingControl"
        ]
        let runtime = makeCommunityRuntime(arguments: arguments, runID: runID)
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let repository = container.makeCommunityRepository()
        let settingsViewModel = container.makeSettingsHubViewModel()
        let communityLoad = Task {
            try await repository.fetchTopicPage(
                feed: .latest,
                categoryId: nil,
                continuation: nil
            )
        }
        let settingsLoad = Task { await settingsViewModel.load() }
        let settingsGate = try XCTUnwrap(container.settingsLoadGate)
        await settingsGate.waitUntilHeld()
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        let attemptCountBeforeRelease = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCountBeforeRelease, 0)

        let control = try XCTUnwrap(runtime.fixtureManualLoadingController)
        await control.releaseHeldLoads()
        let page = try await communityLoad.value
        XCTAssertEqual(page.topics.count, 10)
        XCTAssertEqual(settingsViewModel.loadState, .loading)
        let attemptCountAfterRelease = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCountAfterRelease, 1)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])

        await settingsGate.release()
        await settingsLoad.value
        XCTAssertTrue(settingsViewModel.isLoaded)
    }

    func test_fixtureRoot_lessonQueueScriptFailsOnceThenRecoversWithoutProductionOrNetwork()
        async throws {
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(.offlineOnce)
        let runID = "root-lesson-queue-adoption-\(UUID().uuidString)"
        runIDs.append(runID)

        let firstRuntime = makeFixtureRuntime(
            selector: selector,
            runID: runID,
            productionFailure: "Lesson queue selection constructed production root."
        )
        let firstViewModel = firstRuntime.container.makeLessonsViewModel()
        await firstViewModel.load()
        XCTAssertEqual(
            firstViewModel.state,
            .failed("You appear to be offline. Reconnect and try again.")
        )
        XCTAssertEqual(firstRuntime.fixtureIsolation?.snapshot().externalRequests, [])

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructedRuntime = makeFixtureRuntime(
            selector: selector,
            runID: runID,
            productionFailure: "Reconstructed Lesson queue selection constructed production root."
        )
        let reconstructedViewModel = reconstructedRuntime.container.makeLessonsViewModel()
        await reconstructedViewModel.load()
        XCTAssertEqual(reconstructedViewModel.state, .studying)
        let executor = try XCTUnwrap(reconstructedRuntime.fixtureScriptExecutor)
        let attemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attemptCount, 2)
        XCTAssertEqual(reconstructedRuntime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_heldLessonMeaningSourcePreservesDraftThenRetriesWithoutMutation()
        async throws {
        let script = try HermeticFixtureValidationScript(
            gate: .heldUntilReleased,
            outcome: .failsOnce(.offline, then: .accepted)
        )
        let selector = HermeticFixtureScriptSelector.validation(
            surface: .lessonMeaningSource, script: script
        )
        let runID = "root-lesson-meaning-held-\(UUID().uuidString)"
        runIDs.append(runID)
        let runtime = makeLessonMeaningRuntime(selector: selector, runID: runID)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        // Unwrap before starting a held task so a missing root connection fails promptly.
        let control = try XCTUnwrap(runtime.fixtureManualLoadingController)
        let viewModel = runtime.container.makeLessonsViewModel()
        let load = Task { await viewModel.load() }
        try await waitForLessonMeaningLookup(executor, selector: selector)
        let owner = LessonMeaningAnswerSourceOwner(assignmentID: 42, subjectID: 100)
        // Restoration validates meaning data before publishing the saved quiz.
        // The durable owner/draft must remain intact while the root is loading.
        XCTAssertEqual(viewModel.state, .loading)
        XCTAssertEqual(viewModel.meaningAnswerSourceReadiness, .pending(owner))
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let saved = await container.makeFixtureLessonSessionRepository().fetchLessonSession()
        XCTAssertEqual(saved?.remainingAssignmentIDs.first, owner.assignmentID)
        XCTAssertEqual(saved?.draftAnswer, "gro")
        XCTAssertNil(saved?.gradedCorrectAnswer)
        XCTAssertNil(saved?.gradedIncorrectAnswer)
        XCTAssertEqual(viewModel.feedback, .none)
        XCTAssertFalse(viewModel.canAcceptAnswerInput)
        await viewModel.submitCurrentAnswer()
        let heldAttempts = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(heldAttempts, 0)

        await control.releaseHeldLoads()
        await load.value
        XCTAssertEqual(
            viewModel.meaningAnswerSourceReadiness,
            .failed(owner, NetworkError.noConnection.localizedDescription)
        )
        XCTAssertEqual(viewModel.userAnswer, "gro")
        XCTAssertEqual(viewModel.feedback, .none)
        XCTAssertTrue(viewModel.canAcceptAnswerInput)
        XCTAssertEqual(viewModel.primaryQuizActionTitle, "Retry Check")
        viewModel.userAnswer = "floor"
        await viewModel.persistDraftAnswer()
        let retry = Task { await viewModel.submitCurrentAnswer() }
        try await waitForLessonMeaningLookup(executor, selector: selector)
        XCTAssertEqual(viewModel.meaningAnswerSourceReadiness, .pending(owner))
        XCTAssertEqual(viewModel.userAnswer, "floor")
        XCTAssertEqual(viewModel.primaryQuizActionTitle, "Checking...")
        XCTAssertFalse(viewModel.canAcceptAnswerInput)
        await viewModel.submitCurrentAnswer()
        await control.releaseHeldLoads()
        await retry.value
        XCTAssertEqual(viewModel.meaningAnswerSourceReadiness, .ready(owner))
        XCTAssertEqual(viewModel.userAnswer, "floor")
        XCTAssertEqual(viewModel.feedback, .correct)
        XCTAssertTrue(viewModel.isAwaitingCorrectAdvance)
        let attempts = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attempts, 2)
        let audit = try XCTUnwrap(runtime.fixtureIsolation?.snapshot())
        XCTAssertEqual(audit.externalRequests, [])
        XCTAssertEqual(audit.records.filter { $0.kind != .lessonSessionSave }, [])
    }

    func test_fixtureRoot_lessonMeaningFailureRelaunchPreservesDraftAndConsumedAttempt()
        async throws {
        let script = try HermeticFixtureValidationScript(
            gate: .immediate,
            outcome: .failsOnce(.offline, then: .accepted)
        )
        let selector = HermeticFixtureScriptSelector.validation(
            surface: .lessonMeaningSource, script: script
        )
        let runID = "root-lesson-meaning-relaunch-\(UUID().uuidString)"
        runIDs.append(runID)
        let runtime = makeLessonMeaningRuntime(selector: selector, runID: runID)
        let viewModel = runtime.container.makeLessonsViewModel()
        await viewModel.load()
        XCTAssertEqual(viewModel.primaryQuizActionTitle, "Retry Check")
        viewModel.userAnswer = "floor"
        await viewModel.persistDraftAnswer()
        XCTAssertEqual(viewModel.feedback, .none)
        XCTAssertEqual(
            runtime.fixtureIsolation?.snapshot().records.filter { $0.kind != .lessonSessionSave }, []
        )
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = makeLessonMeaningRuntime(selector: selector, runID: runID)
        let restored = reconstructed.container.makeLessonsViewModel()
        await restored.load()
        XCTAssertEqual(restored.state, .quizzing)
        XCTAssertEqual(
            restored.meaningAnswerSourceReadiness,
            .ready(LessonMeaningAnswerSourceOwner(assignmentID: 42, subjectID: 100))
        )
        XCTAssertEqual(restored.userAnswer, "floor")
        XCTAssertEqual(restored.feedback, .none)
        XCTAssertEqual(restored.primaryQuizActionTitle, "Submit")
        await restored.submitCurrentAnswer()
        XCTAssertEqual(restored.feedback, .correct)
        let executor = try XCTUnwrap(reconstructed.fixtureScriptExecutor)
        let attempts = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(attempts, 2)
        XCTAssertEqual(
            reconstructed.fixtureIsolation?.snapshot().records.filter { $0.kind != .lessonSessionSave }, []
        )
        XCTAssertEqual(reconstructed.fixtureIsolation?.snapshot().externalRequests, [])
    }

    private func makeLessonMeaningRuntime(
        selector: HermeticFixtureScriptSelector,
        runID: String
    ) -> RootAppRuntime {
        let arguments = [
            "WaniKaniTests", "-FixtureAccount", "-FixtureAccountAuthenticated", "-UITesting",
            "-FixtureAccountScenario", FixtureAccountScenario.interruptedSession.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureManualLoadingControl"
        ]
        let environment = [
            "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
            "WANIKANI_UI_TEST_RUN_ID": runID
        ]
        return RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments, environment: environment,
                    boundaryIsActive: true, accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Lesson meaning lookup constructed production root.")
                fatalError("Lesson meaning lookup constructed production root.")
            }
        )
    }

    private func waitForLessonMeaningLookup(
        _ executor: HermeticFixtureScriptExecutor,
        selector: HermeticFixtureScriptSelector
    ) async throws {
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { return }
            await Task.yield()
        }
        XCTFail("The actual Lesson view model did not reach the selected meaning lookup gate.")
    }

    func test_fixtureRoot_heldLessonQueueFailureUsesExactManualReleaseControl()
        async throws {
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(.heldServer503Once)
        let runID = "root-lesson-queue-held-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureManualLoadingControl"
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Held Lesson queue selection constructed production root.")
                fatalError("Held Lesson queue selection constructed production root.")
            }
        )
        let viewModel = runtime.container.makeLessonsViewModel()
        let load = Task { await viewModel.load() }
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }

        let attemptCountBeforeRelease = try await executor.consumedAttemptCount(
            for: selector
        )
        XCTAssertEqual(attemptCountBeforeRelease, 0)
        let control = try XCTUnwrap(runtime.fixtureManualLoadingController)
        await control.releaseHeldLoads()
        await load.value
        XCTAssertEqual(
            viewModel.state,
            .failed(NetworkError.serverError(statusCode: 503).localizedDescription)
        )
        XCTAssertTrue(control.didRelease)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])

        let retry = Task { await viewModel.load() }
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        await control.releaseHeldLoads()
        await retry.value
        XCTAssertEqual(viewModel.state, .studying)
        let attemptCountAfterRetry = try await executor.consumedAttemptCount(
            for: selector
        )
        XCTAssertEqual(attemptCountAfterRetry, 2)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_lessonReleaseLeavesUnrelatedSettingsGateHeld()
        async throws {
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(.heldServer503Once)
        let runID = "root-lesson-queue-exact-release-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier,
            "-FixtureSettingsLoadHold",
            "-FixtureManualLoadingControl"
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Exact Lesson release constructed production root.")
                fatalError("Exact Lesson release constructed production root.")
            }
        )
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let settingsViewModel = container.makeSettingsHubViewModel()
        let lessonsViewModel = container.makeLessonsViewModel()
        let settingsLoad = Task { await settingsViewModel.load() }
        let lessonLoad = Task { await lessonsViewModel.load() }
        let settingsGate = try XCTUnwrap(container.settingsLoadGate)
        await settingsGate.waitUntilHeld()
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }

        let control = try XCTUnwrap(runtime.fixtureManualLoadingController)
        await control.releaseHeldLoads()
        await lessonLoad.value

        XCTAssertEqual(
            lessonsViewModel.state,
            .failed(NetworkError.serverError(statusCode: 503).localizedDescription)
        )
        XCTAssertEqual(settingsViewModel.loadState, .loading)
        XCTAssertFalse(settingsViewModel.isLoaded)
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])

        await settingsGate.release()
        await settingsLoad.value
        XCTAssertTrue(settingsViewModel.isLoaded)
    }

    func test_fixtureRoot_nonPositiveLessonQueueRetryTimingAllowsImmediateRecovery()
        async throws {
        let scripts: [HermeticFixtureLessonQueueReadScript] = [
            .rateLimitedZeroOnce,
            .rateLimitedNegativeOnce
        ]

        for script in scripts {
            let selector = HermeticFixtureScriptSelector.lessonQueueRead(script)
            let runID = "root-lesson-queue-immediate-\(script.rawValue)-\(UUID().uuidString)"
            runIDs.append(runID)
            let runtime = makeFixtureRuntime(
                selector: selector,
                runID: runID,
                productionFailure: "Immediate Lesson retry constructed production root."
            )
            let viewModel = runtime.container.makeLessonsViewModel()

            await viewModel.load()

            XCTAssertEqual(viewModel.queueFailure?.kind, .rateLimited)
            XCTAssertEqual(
                viewModel.state,
                .failed("WaniKani is limiting lesson requests.")
            )
            XCTAssertTrue(viewModel.queueFailure?.allowsRetry(at: Date.distantPast) ?? false)

            await viewModel.retryQueueLoad(at: Date.distantPast)

            XCTAssertEqual(viewModel.state, .studying)
            XCTAssertNil(viewModel.queueFailure)
            XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
        }
    }

    func test_fixtureRoot_oversizedLessonQueueRetryTimingFailsSafelyWithoutOverflow()
        async throws {
        let script = HermeticFixtureLessonQueueReadScript.rateLimitedOversizedOnce
        let selector = HermeticFixtureScriptSelector.lessonQueueRead(script)
        let runID = "root-lesson-queue-oversized-\(UUID().uuidString)"
        runIDs.append(runID)
        let runtime = makeFixtureRuntime(
            selector: selector,
            runID: runID,
            productionFailure: "Oversized Lesson queue timing constructed production root."
        )
        let viewModel = runtime.container.makeLessonsViewModel()

        await viewModel.load()

        XCTAssertEqual(viewModel.queueFailure?.kind, .malformedRateLimit)
        XCTAssertEqual(
            viewModel.state,
            .failed("WaniKani returned an invalid retry wait. Reopen Lessons later.")
        )
        XCTAssertFalse(viewModel.queueFailure?.allowsRetry(at: .distantFuture) ?? true)
        XCTAssertEqual(viewModel.queueFailure?.retryTitle(at: .distantFuture), "Retry unavailable")
        XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
    }

    func test_fixtureRoot_reviewRecoveryScriptFailsClosedWithoutProductionOrNetwork()
        async throws {
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let selector = HermeticFixtureScriptSelector.reviewRecovery(script)
        let runID = "root-review-recovery-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Review recovery selection must never construct production root.")
                fatalError("Production root constructed from Review recovery selection.")
            }
        )

        XCTAssertTrue(runtime.isFixture)
        XCTAssertEqual(runtime.fixtureScriptSelection?.selector, selector)
        XCTAssertTrue(
            runtime.container.makeExternalEffectsNetworkClient()
                is DenyAllFixtureNetworkClient
        )
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let result = try await executor.executeReviewRecovery(script)
        XCTAssertEqual(
            result.actionGate,
            .failClosed(.invalidJournal(assignmentID: 41_215))
        )
        XCTAssertEqual(result.consumption, .init(consumed: 1, remaining: 0))

        let viewModel = runtime.container.makeReviewsViewModel()
        await viewModel.load()
        guard case .failed(let message) = viewModel.state else {
            XCTFail("The root-injected orphan Review journal must fail closed in the native ViewModel.")
            return
        }
        XCTAssertTrue(message.contains("assignment 41215"))
        XCTAssertNotEqual(viewModel.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertNil(viewModel.retryAvailableAt)

        let isolation = try XCTUnwrap(runtime.fixtureIsolation)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)

        let firstContainer = try XCTUnwrap(
            runtime.container as? UITestDashboardAppContainer
        )
        let firstRepository = firstContainer.makeFixtureReviewSessionRepository()
        _ = try await firstRepository.fetchPendingReviews()
        let firstEnvelopeData = await firstRepository.persistenceEnvelopeDataForTesting()
        let firstEnvelope = try XCTUnwrap(firstEnvelopeData)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructedRuntime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Review recovery reconstruction must never construct production root.")
                fatalError("Production root constructed during Review recovery reconstruction.")
            }
        )
        let reconstructedViewModel = reconstructedRuntime.container.makeReviewsViewModel()
        await reconstructedViewModel.load()
        guard case .failed(let reconstructedMessage) = reconstructedViewModel.state else {
            XCTFail("The reconstructed orphan Review journal must remain fail closed.")
            return
        }
        XCTAssertTrue(reconstructedMessage.contains("assignment 41215"))
        XCTAssertNotEqual(
            reconstructedViewModel.pendingSubmissionActionTitle,
            "Finish on Device"
        )
        XCTAssertNil(reconstructedViewModel.retryAvailableAt)

        let reconstructedContainer = try XCTUnwrap(
            reconstructedRuntime.container as? UITestDashboardAppContainer
        )
        let reconstructedRepository = reconstructedContainer
            .makeFixtureReviewSessionRepository()
        _ = try await reconstructedRepository.fetchPendingReviews()
        let reconstructedEnvelopeData = await reconstructedRepository
            .persistenceEnvelopeDataForTesting()
        let reconstructedEnvelope = try XCTUnwrap(reconstructedEnvelopeData)
        XCTAssertEqual(reconstructedEnvelope, firstEnvelope)
        XCTAssertTrue(
            try XCTUnwrap(reconstructedRuntime.fixtureIsolation)
                .snapshot().externalRequests.isEmpty
        )
    }

    func test_fixtureRoot_acceptedFinalizationScriptFailsOnceThenFinishesLocallyAfterRelaunch()
        async throws {
        let script = HermeticFixtureReviewLifecycleScript.acceptedFinalizationWriteFailsOnce
        let runID = "root-review-finalization-\(UUID().uuidString)"
        runIDs.append(runID)
        let identifier = FixtureScriptLaunchSelection.lifecycleIdentifier(for: script)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, identifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        func makeRuntime() -> RootAppRuntime {
            RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeFixtureScriptCapability: { accountID in
                    try .testingFixtureProcess(
                        arguments: arguments,
                        environment: environment,
                        boundaryIsActive: true,
                        accountID: accountID
                    )
                },
                makeProductionRuntime: {
                    XCTFail("Review finalization selection constructed production root.")
                    fatalError("Review finalization selection constructed production root.")
                }
            )
        }

        let firstRuntime = makeRuntime()
        XCTAssertEqual(firstRuntime.fixtureScriptSelection?.reviewLifecycleScript, script)
        let firstViewModel = firstRuntime.container.makeReviewsViewModel()
        await firstViewModel.load()
        XCTAssertEqual(firstViewModel.pendingSubmissionActionTitle, "Finish on Device")

        await firstViewModel.retrySubmission()

        XCTAssertEqual(firstViewModel.pendingSubmissionActionTitle, "Finish on Device")
        let firstExecutor = try XCTUnwrap(firstRuntime.fixtureScriptExecutor)
        let firstConsumption = try await firstExecutor.reviewLifecycleConsumptionState(
            for: script
        )
        XCTAssertEqual(firstConsumption.attemptCount, 1)
        let firstRecords = await firstExecutor.reviewLifecycleMutationRecords()
        XCTAssertEqual(
            firstRecords.map(\.terminal),
            [.writeFailedLocally]
        )
        let firstContainer = try XCTUnwrap(
            firstRuntime.container as? UITestDashboardAppContainer
        )
        let persistedEvolvedSession = try await firstContainer
            .makeFixtureReviewSessionRepository()
            .persistedReviewSessionForTesting()
        let evolvedSession = try XCTUnwrap(persistedEvolvedSession)
        let seedSession = try script.makeAcceptedFinalizationRecoveryJournal().session
        assertAcceptedRecoveryStableFieldsEqual(seedSession, evolvedSession)
        XCTAssertTrue(firstRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunchedRuntime = makeRuntime()
        let relaunchedContainer = try XCTUnwrap(
            relaunchedRuntime.container as? UITestDashboardAppContainer
        )
        let recoverySubjectID = try XCTUnwrap(seedSession.sessionItems.first?.subjectID)
        let recoveredSubject = try await relaunchedContainer
            .makeFixtureReviewSessionRepository()
            .fetchSubjectDetail(id: recoverySubjectID)
        XCTAssertEqual(
            recoveredSubject,
            seedSession.localResourceBundle?.subjects.first { $0.id == recoverySubjectID }
        )
        let subjectOutsideValidatedBundle = try await relaunchedContainer
            .makeFixtureReviewSessionRepository()
            .fetchSubjectDetail(id: 999_999)
        XCTAssertNil(
            subjectOutsideValidatedBundle,
            "The lifecycle fixture must not synthesize subjects outside its validated bundle."
        )
        let relaunchedViewModel = relaunchedRuntime.container.makeReviewsViewModel()
        await relaunchedViewModel.load()
        XCTAssertEqual(relaunchedViewModel.pendingSubmissionActionTitle, "Finish on Device")

        await relaunchedViewModel.retrySubmission()

        XCTAssertNotEqual(relaunchedViewModel.pendingSubmissionActionTitle, "Finish on Device")
        let relaunchedExecutor = try XCTUnwrap(relaunchedRuntime.fixtureScriptExecutor)
        let relaunchedConsumption = try await relaunchedExecutor
            .reviewLifecycleConsumptionState(for: script)
        XCTAssertEqual(relaunchedConsumption.attemptCount, 2)
        let relaunchedRecords = await relaunchedExecutor.reviewLifecycleMutationRecords()
        XCTAssertEqual(
            relaunchedRecords.map(\.terminal),
            [.persisted]
        )
        let container = try XCTUnwrap(
            relaunchedRuntime.container as? UITestDashboardAppContainer
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let pending = try await repository.fetchPendingReviews()
        let mutations = try await repository.fetchReviewMutations()
        let finalSession = try await repository.fetchReviewSession()
        XCTAssertTrue(pending.isEmpty)
        XCTAssertTrue(mutations.isEmpty)
        XCTAssertNil(finalSession?.pendingCommitAssignmentID)
        XCTAssertTrue(
            relaunchedRuntime.fixtureIsolation?.snapshot().records
                .filter { $0.kind == .reviewSubmission }.isEmpty == true
        )
        XCTAssertTrue(
            relaunchedRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true
        )

        await relaunchedViewModel.returnToToday()
        XCTAssertEqual(relaunchedViewModel.navigateToTab, .dashboard)
        let clearedPersistedSession = try await repository.persistedReviewSessionForTesting()
        XCTAssertNil(clearedPersistedSession)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let clearedRuntime = makeRuntime()
        let clearedContainer = try XCTUnwrap(
            clearedRuntime.container as? UITestDashboardAppContainer
        )
        let clearedRepository = clearedContainer.makeFixtureReviewSessionRepository()
        let clearedPending = try await clearedRepository.fetchPendingReviews()
        let clearedActiveQueue = try await clearedRepository.fetchActiveQueueItems()
        let clearedMutations = try await clearedRepository.fetchReviewMutations()
        let clearedSession = try await clearedRepository.fetchReviewSession()
        XCTAssertTrue(clearedPending.isEmpty)
        XCTAssertTrue(clearedActiveQueue.isEmpty)
        XCTAssertTrue(clearedMutations.isEmpty)
        XCTAssertNil(clearedSession)
        let clearedAssignments = try await clearedRepository.startReviewSession()
        XCTAssertTrue(clearedAssignments.isEmpty)

        let clearedViewModel = clearedRuntime.container.makeReviewsViewModel()
        await clearedViewModel.load()
        XCTAssertEqual(clearedViewModel.state, .empty)
        let clearedExecutor = try XCTUnwrap(clearedRuntime.fixtureScriptExecutor)
        let clearedConsumption = try await clearedExecutor
            .reviewLifecycleConsumptionState(for: script)
        XCTAssertEqual(clearedConsumption.attemptCount, 2)
        XCTAssertTrue(
            clearedRuntime.fixtureIsolation?.snapshot().records
                .filter { $0.kind == .reviewSubmission }.isEmpty == true
        )
        XCTAssertTrue(
            clearedRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true
        )
    }


    private func assertAcceptedRecoveryStableFieldsEqual(
        _ expected: ReviewSessionSnapshot,
        _ actual: ReviewSessionSnapshot,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.version, expected.version, file: file, line: line)
        XCTAssertEqual(actual.state, expected.state, file: file, line: line)
        XCTAssertEqual(actual.phase, expected.phase, file: file, line: line)
        XCTAssertEqual(actual.queuePolicy, expected.queuePolicy, file: file, line: line)
        XCTAssertEqual(actual.currentItem, expected.currentItem, file: file, line: line)
        XCTAssertEqual(actual.currentPromptSource, expected.currentPromptSource, file: file, line: line)
        XCTAssertEqual(actual.unseenQueue, expected.unseenQueue, file: file, line: line)
        XCTAssertEqual(actual.activeQueue, expected.activeQueue, file: file, line: line)
        XCTAssertEqual(actual.readyOrder, expected.readyOrder, file: file, line: line)
        XCTAssertEqual(actual.delayedOrder, expected.delayedOrder, file: file, line: line)
        XCTAssertEqual(actual.sessionItems, expected.sessionItems, file: file, line: line)
        XCTAssertEqual(actual.stepCount, expected.stepCount, file: file, line: line)
        XCTAssertEqual(actual.userAnswer, expected.userAnswer, file: file, line: line)
        XCTAssertEqual(actual.lastAnswerCorrect, expected.lastAnswerCorrect, file: file, line: line)
        XCTAssertEqual(actual.answerFeedbackHint, expected.answerFeedbackHint, file: file, line: line)
        XCTAssertEqual(
            actual.pendingCommitAssignmentID,
            expected.pendingCommitAssignmentID,
            file: file,
            line: line
        )
        XCTAssertEqual(actual.attemptHistory, expected.attemptHistory, file: file, line: line)
        XCTAssertEqual(actual.undo, expected.undo, file: file, line: line)
        XCTAssertEqual(actual.canUndo, expected.canUndo, file: file, line: line)
        XCTAssertEqual(
            actual.isRetryingUndoPersistence,
            expected.isRetryingUndoPersistence,
            file: file,
            line: line
        )
        XCTAssertEqual(actual.isWrapUpEnabled, expected.isWrapUpEnabled, file: file, line: line)
        XCTAssertEqual(
            actual.wrapUpRemainingCount,
            expected.wrapUpRemainingCount,
            file: file,
            line: line
        )
        XCTAssertEqual(actual.timerModeEnabled, expected.timerModeEnabled, file: file, line: line)
        XCTAssertEqual(
            actual.pendingHalfCompletionCount,
            expected.pendingHalfCompletionCount,
            file: file,
            line: line
        )
        XCTAssertEqual(
            actual.pronunciationRandomOffset,
            expected.pronunciationRandomOffset,
            file: file,
            line: line
        )
        XCTAssertEqual(
            actual.localResourceBundle,
            expected.localResourceBundle,
            file: file,
            line: line
        )
    }

    func test_fixtureRoot_generationTransitionScriptRequiresRetainedOwnedExactDrainedProof()
        async throws {
        let script = HermeticFixtureReviewLifecycleScript
            .generationTransitionRequiresExactBinding
        let runID = "root-review-generation-\(UUID().uuidString)"
        runIDs.append(runID)
        let identifier = FixtureScriptLaunchSelection.lifecycleIdentifier(for: script)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, identifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Review generation selection constructed production root.")
                fatalError("Review generation selection constructed production root.")
            }
        )
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let adapter = try XCTUnwrap(container.rootReviewFixtureLifecycleRuntime)
        let coordinator = RootReviewAccountEffectCoordinator(container: container)
        coordinator.activateAccount(revision: 4)
        let scope = coordinator.requireActiveScope()
        let generation = scope.generation

        let foreignScope = RootReviewAccountEffectScope(
            container: container,
            generation: generation
        )
        let foreignProof = await foreignScope.cancelAndDrainAccountEffectsWithProof()
        XCTAssertEqual(
            adapter.bindGenerationTransition(
                scope: scope,
                currentScope: { scope },
                expectedGeneration: generation,
                proof: foreignProof
            ),
            .failure(.drainProofNotOwned)
        )

        let proof = await scope.cancelAndDrainAccountEffectsWithProof()
        XCTAssertTrue(proof.snapshot.isDrained)
        XCTAssertEqual(
            adapter.bindGenerationTransition(
                scope: scope,
                currentScope: { nil },
                expectedGeneration: generation,
                proof: proof
            ),
            .failure(.scopeReplaced)
        )
        XCTAssertEqual(
            adapter.bindGenerationTransition(
                scope: scope,
                currentScope: { scope },
                expectedGeneration: ReviewSessionEffectGeneration(
                    rawValue: generation.rawValue + 1
                ),
                proof: proof
            ),
            .failure(.generationMismatch)
        )
        let recordsBeforeSuccess = adapter.generationBindingRecords()
        XCTAssertEqual(recordsBeforeSuccess, [])

        XCTAssertEqual(
            adapter.bindGenerationTransition(
                scope: scope,
                currentScope: { scope },
                expectedGeneration: generation,
                proof: proof
            ),
            .success(RootReviewFixtureGenerationBindingRecord(
                script: script,
                closedGeneration: generation
            ))
        )
        let bindingRecordsAfterDirectAuthorization = adapter.generationBindingRecords()
        XCTAssertEqual(
            bindingRecordsAfterDirectAuthorization,
            [RootReviewFixtureGenerationBindingRecord(
                script: script,
                closedGeneration: generation
            )]
        )

        let transition = await coordinator.performAfterDraining(
            expectedGeneration: generation,
            accountRevisionAfterTransition: { 5 }
        ) { true }

        XCTAssertEqual(transition, .performed(true))
        XCTAssertNil(coordinator.activeScope)
        XCTAssertEqual(adapter.generationBindingRecords().count, 2)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)

        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        do {
            _ = try await executor.reviewLifecycleConsumptionState(for: script)
            XCTFail("Core must not expose generation success without the App-owned proof.")
        } catch let error as HermeticFixtureReviewLifecycleContractError {
            XCTAssertEqual(
                error,
                .unsupportedOperation(
                    script: script,
                    operation: .generationTransitionBinding
                )
            )
        }
    }

    func test_fixtureRoot_reviewRecoveryScriptRejectsMismatchedDurableStateWithoutOverwrite()
        async throws {
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let selector = HermeticFixtureScriptSelector.reviewRecovery(script)
        let runID = "root-review-recovery-mismatch-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let mismatchedData = Data("fixture-partial-review-state".utf8)
        let defaults = try XCTUnwrap(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        defaults.set(mismatchedData, forKey: "ReviewSession.answerState")

        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Mismatched Review fixture state must never construct production root.")
                fatalError("Production root constructed from mismatched Review fixture state.")
            }
        )

        let viewModel = runtime.container.makeReviewsViewModel()
        await viewModel.load()
        guard case .failed(let message) = viewModel.state else {
            XCTFail("Mismatched Review fixture state must fail visibly.")
            return
        }
        XCTAssertTrue(message.contains("did not match its durable seed"))
        XCTAssertEqual(defaults.data(forKey: "ReviewSession.answerState"), mismatchedData)
        XCTAssertTrue(
            try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty
        )
    }

    func test_fixtureRoot_reviewRecoveryConcurrentPartialWriteIsNeverOverwritten()
        async throws {
        let script = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
        let selector = HermeticFixtureScriptSelector.reviewRecovery(script)
        let runID = "root-review-recovery-concurrent-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Concurrent Review fixture persistence must not construct production root.")
                fatalError("Production root constructed during concurrent Review fixture persistence.")
            }
        )
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let seedReader = container.makeFixtureReviewSessionRepository()
        let partialWriter = container.makeFixtureReviewSessionRepository()

        async let seededRead = seedReader.fetchPendingReviews()
        async let competingClear: Void = partialWriter.clearReviewSession()
        do {
            _ = try await seededRead
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("durable seed"))
        }
        try await competingClear

        let partialEnvelopeData = await partialWriter.persistenceEnvelopeDataForTesting()
        let partialEnvelope = try XCTUnwrap(partialEnvelopeData)
        let reconstructedReader = container.makeFixtureReviewSessionRepository()
        do {
            _ = try await reconstructedReader.fetchPendingReviews()
            XCTFail("A reconstructed repository must reject the competing partial state.")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("durable seed"))
        }
        let reconstructedEnvelope = await reconstructedReader
            .persistenceEnvelopeDataForTesting()
        XCTAssertEqual(reconstructedEnvelope, partialEnvelope)
        XCTAssertTrue(
            try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty
        )
    }

    func test_fixtureRoot_resetPersistentState_restartsSelectedScriptAttemptState()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.progress]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline)
                })
        )
        let selector = HermeticFixtureScriptSelector.read(surface: .progress, script: script)
        let runID = "root-script-reset-\(UUID().uuidString)"
        runIDs.append(runID)
        let baseArguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        func makeRuntime(arguments: [String]) -> RootAppRuntime {
            RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeFixtureScriptCapability: { accountID in
                    try .testingFixtureProcess(
                        arguments: arguments,
                        environment: environment,
                        boundaryIsActive: true,
                        accountID: accountID
                    )
                },
                makeProductionRuntime: {
                    XCTFail("Fixture reset must never construct production root.")
                    fatalError("Production root constructed from fixture reset.")
                }
            )
        }

        let first = makeRuntime(arguments: baseArguments)
        let firstViewModel = first.container.makeProgressOverviewViewModel()
        await firstViewModel.load()
        XCTAssertEqual(
            firstViewModel.state,
            .failed(NetworkError.noConnection.localizedDescription)
        )

        let reset = makeRuntime(arguments: baseArguments + ["-FixtureResetPersistentState"])
        let resetViewModel = reset.container.makeProgressOverviewViewModel()
        await resetViewModel.load()
        XCTAssertEqual(
            resetViewModel.state,
            .failed(NetworkError.noConnection.localizedDescription)
        )
        let resetExecutor = try XCTUnwrap(reset.fixtureScriptExecutor)
        let resetAttemptCount = try await resetExecutor.consumedAttemptCount(for: selector)
        XCTAssertEqual(resetAttemptCount, 1)
    }

    func test_fixtureRoot_refreshScript_loadsNormallyThenRetainsSnapshotOnRefreshFailure()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.progress]?
                .first(where: {
                    $0.phase == .refresh &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline) &&
                        $0.dataPolicy == .retainLoadedData
                })
        )
        let selector = HermeticFixtureScriptSelector.read(surface: .progress, script: script)
        let runID = "root-script-refresh-\(UUID().uuidString)"
        runIDs.append(runID)
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Fixture refresh must never construct production root.")
                fatalError("Production root constructed from fixture refresh.")
            }
        )
        let viewModel = runtime.container.makeProgressOverviewViewModel()

        await viewModel.load()
        let loadedSnapshot = try XCTUnwrap(viewModel.snapshot)
        XCTAssertEqual(viewModel.state, .loaded)

        await viewModel.refresh()
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.snapshot, loadedSnapshot)
        XCTAssertEqual(viewModel.errorMessage, NetworkError.noConnection.localizedDescription)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let failedRefreshAttemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(failedRefreshAttemptCount, 1)

        await viewModel.refresh()
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertNil(viewModel.errorMessage)
        let recoveredRefreshAttemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(recoveredRefreshAttemptCount, 2)
    }

    func test_fixtureRoot_subjectCatalogSelectorFailsOnceThenRetriesWithoutProductionOrNetwork()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.subjectCatalog]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .immediate &&
                        $0.outcome == .failsOnce(.offline)
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .subjectCatalog,
            script: script
        )
        let runID = "root-subject-catalog-script-\(UUID().uuidString)"
        runIDs.append(runID)
        let runtime = makeFixtureRuntime(
            selector: selector,
            runID: runID,
            productionFailure: "Subject Catalog selector constructed production dependencies."
        )
        let viewModel = runtime.container.makeSubjectCatalogViewModel()

        await viewModel.load()
        XCTAssertEqual(
            viewModel.state,
            .failed(NetworkError.noConnection.localizedDescription)
        )
        XCTAssertTrue(viewModel.subjects.isEmpty)

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertFalse(viewModel.visibleSubjects.isEmpty)
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
        let catalogAttemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(catalogAttemptCount, 2)
        XCTAssertTrue(
            try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty
        )
    }

    func test_fixtureRoot_subjectSearchHeldFirstRequestLetsLatestQueryWinWithoutNetwork()
        async throws {
        let script = try XCTUnwrap(
            HermeticFixtureScriptCatalog.wave85Foundation.readScriptsBySurface[.subjectSearch]?
                .first(where: {
                    $0.phase == .initial &&
                        $0.gate == .heldUntilReleased &&
                        $0.outcome == .failsOnce(.offline)
                })
        )
        let selector = HermeticFixtureScriptSelector.read(
            surface: .subjectSearch,
            script: script
        )
        let runID = "root-subject-search-script-\(UUID().uuidString)"
        runIDs.append(runID)
        let runtime = makeFixtureRuntime(
            selector: selector,
            runID: runID,
            productionFailure: "Subject Search selector constructed production dependencies."
        )
        let viewModel = runtime.container.makeSubjectSearchViewModel()
        let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)

        let heldSearch = Task { @MainActor in
            await viewModel.searchImmediately(query: "room")
        }
        for _ in 0..<1_000 {
            if try await executor.waitingExecutionCount(for: selector) == 1 { break }
            await Task.yield()
        }
        let waitingExecutionCount = try await executor.waitingExecutionCount(for: selector)
        XCTAssertEqual(waitingExecutionCount, 1)

        await viewModel.searchImmediately(query: "へや")
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.submittedQuery, "へや")
        XCTAssertEqual(viewModel.results.map(\.slug), ["部屋"])

        let releaseResult = try await executor.release(selector)
        XCTAssertEqual(releaseResult, .resumedWaitingExecution)
        await heldSearch.value
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.submittedQuery, "へや")
        XCTAssertEqual(viewModel.results.map(\.slug), ["部屋"])
        let searchAttemptCount = try await executor.consumedAttemptCount(for: selector)
        XCTAssertEqual(searchAttemptCount, 1)
        XCTAssertTrue(
            try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty
        )
    }

    func test_fixtureRoot_pickerReadFailureAndEmptyResultPreserveTheStudySession() async throws {
        for emptyPicker in [false, true] {
            let selector = HermeticFixtureScriptSelector.lessonQueueRead(.offlineOnce)
            let runID = "root-picker-read-\(emptyPicker)-\(UUID().uuidString)"
            runIDs.append(runID)
            let runtime = makeFixtureRuntime(
                selector: selector,
                runID: runID,
                productionFailure: "Picker read fixture constructed production dependencies.",
                extraArguments: ["-FixtureLessonPickerQueueOnly"] +
                    (emptyPicker ? ["-FixtureLessonPickerEmpty"] : [])
            )
            let model = runtime.container.makeLessonsViewModel()
            await model.load()
            XCTAssertEqual(model.state, .studying)
            XCTAssertTrue(model.canOpenLessonPicker)
            let originalSubjectID = model.currentSubject?.id
            let originalProgress = model.progressText
            let originalMutationCount = runtime.fixtureIsolation?.snapshot().records.count
            let executor = try XCTUnwrap(runtime.fixtureScriptExecutor)
            let beforePicker = try await executor.consumedAttemptCount(for: selector)
            XCTAssertEqual(beforePicker, 0, "Ordinary study must not consume the picker script.")

            await model.loadLessonPicker()
            XCTAssertEqual(model.lessonPickerError, NetworkError.noConnection.localizedDescription)
            XCTAssertFalse(model.hasAvailableLessons)
            let startedAfterFailure = await model.startPickedLessons()
            XCTAssertFalse(startedAfterFailure)
            XCTAssertEqual(model.currentSubject?.id, originalSubjectID)
            XCTAssertEqual(model.progressText, originalProgress)

            await model.loadLessonPicker()
            XCTAssertNil(model.lessonPickerError)
            XCTAssertEqual(model.hasAvailableLessons, !emptyPicker)
            if emptyPicker {
                let startedEmpty = await model.startPickedLessons()
                XCTAssertFalse(startedEmpty)
            }
            XCTAssertEqual(model.currentSubject?.id, originalSubjectID)
            XCTAssertEqual(model.progressText, originalProgress)
            let restored = runtime.container.makeLessonsViewModel()
            XCTAssertEqual(runtime.fixtureIsolation?.snapshot().records.count, originalMutationCount)
            await restored.load()
            XCTAssertEqual(restored.state, .studying)
            XCTAssertEqual(restored.currentSubject?.id, originalSubjectID)
            XCTAssertEqual(restored.progressText, originalProgress)
            let finalAttempts = try await executor.consumedAttemptCount(for: selector)
            XCTAssertEqual(finalAttempts, 2)
            XCTAssertEqual(runtime.fixtureIsolation?.snapshot().externalRequests, [])
            XCTAssertTrue(runtime.fixtureIsolation?.snapshot().records.contains {
                $0.kind == .lessonCompletion
            } == false)
        }
    }

    private func makeFixtureRuntime(
        selector: HermeticFixtureScriptSelector,
        runID: String,
        productionFailure: String,
        extraArguments: [String] = []
    ) -> RootAppRuntime {
        let arguments = [
            "WaniKaniTests",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ] + extraArguments
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        return RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail(productionFailure)
                fatalError(productionFailure)
            }
        )
    }

    private func makeCommunityRuntime(
        arguments: [String],
        runID: String
    ) -> RootAppRuntime {
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        return RootAppRuntime.make(
            arguments: arguments,
            environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments,
                    environment: environment,
                    boundaryIsActive: true,
                    accountID: accountID
                )
            },
            makeProductionRuntime: {
                XCTFail("Community fixture script constructed production root.")
                fatalError("Community fixture script constructed production root.")
            }
        )
    }

    private func selector(
        for key: HermeticFixtureScriptStateKey
    ) -> HermeticFixtureScriptSelector {
        switch key {
        case .read(let surface, let script):
            .read(surface: surface, script: script)
        case .validation(let surface, let script):
            .validation(surface: surface, script: script)
        case .notification(let script):
            .notification(script)
        case .sessionStore(let script):
            .sessionStore(script)
        case .genericMutation(let script):
            .genericMutation(script)
        case .reviewRecovery(let script):
            .reviewRecovery(script)
        case .lessonInitialSession(let script):
            .lessonInitialSession(script)
        case .lessonQueueRead(let script):
            .lessonQueueRead(script)
        }
    }
}
