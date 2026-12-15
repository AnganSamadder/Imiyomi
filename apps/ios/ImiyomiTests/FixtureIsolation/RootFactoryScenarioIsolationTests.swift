import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
private final class RepeatedFailureRootSignOutPerformer: RootSignOutPerforming {
    var isAuthenticated = true
    private var failuresRemaining: Int

    init(failuresRemaining: Int) {
        self.failuresRemaining = failuresRemaining
    }

    func logout() -> AuthenticationTransactionResult {
        guard failuresRemaining > 0 else {
            isAuthenticated = false
            return .signedOut
        }
        failuresRemaining -= 1
        return .failed(.credentialDelete)
    }

    func clearTransactionFailure() {}
}

private struct FailingFixtureAudioAssetProvider: FixtureSilentAudioAssetProviding {
    func url(filename _: String) throws -> URL {
        throw FixtureSilentAudioAssetError.writeFailed
    }
}

private struct RejectedRootCommunityClipboard: CommunityClipboardWriting {
    func copy(_ value: String) -> Bool { false }
}

@MainActor
struct RootFactoryScenarioIsolationTests {
    @Test
    func correctAnswerPreferenceRefreshesAcrossSeparateRootRepositories() async throws {
        let runID = "review-answer-choice-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .reviews, runID: runID)
        let reviews = container.makeReviewsViewModel()
        await reviews.load()
        try #require(reviews.state == .ready)
        #expect(reviews.shouldShowCorrectAnswer)
        let remaining = reviews.remainingQuestionCount
        let prompt = reviews.prompt
        let settings = container.makeSettingsHubViewModel()
        await settings.load()
        try #require(settings.isLoaded)
        await settings.setReviewCorrectAnswerVisible(false)
        await reviews.refreshFeedbackPreferences()
        #expect(reviews.shouldShowCorrectAnswer == false)
        #expect(reviews.prompt == prompt)
        #expect(reviews.remainingQuestionCount == remaining)
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(scenario: .reviews, runID: runID).makeReviewsViewModel()
        await restored.load()
        #expect(restored.shouldShowCorrectAnswer == false)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(container.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty)
    }

    private struct CredentialFailureCase {
        let flag: String
        let value: String
        let operation: AuthenticationRecoveryOperation
        let failure: AuthenticationTransactionFailure
        let startsAuthenticated: Bool
    }

    private struct CachedStateExpectation {
        let argument: String
        let state: CachedContinuationState
        let isEligible: Bool
    }

    struct SettingsEntitlementCase: Sendable {
        let selector: String
        let expectedState: WaniKaniAccountAccessState?
    }

    private static let credentialFailureCases = [
        CredentialFailureCase(
            flag: "-FixtureAuthenticationLoginFailureOnce",
            value: "credentialRead",
            operation: .login,
            failure: .credentialRead,
            startsAuthenticated: true
        ),
        CredentialFailureCase(
            flag: "-FixtureAuthenticationLoginFailureOnce",
            value: "accountClear",
            operation: .login,
            failure: .accountClear,
            startsAuthenticated: true
        ),
        CredentialFailureCase(
            flag: "-FixtureAuthenticationLoginFailureOnce",
            value: "credentialSave",
            operation: .login,
            failure: .credentialSave,
            startsAuthenticated: false
        ),
        CredentialFailureCase(
            flag: "-FixtureAuthenticationLogoutFailureOnce",
            value: "accountClear",
            operation: .logout,
            failure: .accountClear,
            startsAuthenticated: true
        ),
        CredentialFailureCase(
            flag: "-FixtureAuthenticationLogoutFailureOnce",
            value: "credentialDelete",
            operation: .logout,
            failure: .credentialDelete,
            startsAuthenticated: true
        )
    ]

    private enum RootFactoryID: String, CaseIterable {
        case dashboard
        case reviews
        case lessons
        case lessonContentReplay
        case progress
        case settings
        case extraStudy
        case subjectCatalog
        case subjectSearch
        case subjectDetail
        case subjectNavigationCoordinator
        case subjectNavigationCandidates
        case communityRepository
        case communityViewModel
        case communitySessionViewModel
        case communityAuthorizationBoundary
        case communityRevocationBoundary
        case reviewPresentation
        case audioPlayback
        case externalNetworkClient
    }

    private enum CommunityWriteProbe: CaseIterable {
        case createTopic
        case reply
        case editPost
        case like
        case bookmark

        var mutationKind: FixtureMutationKind {
            switch self {
            case .createTopic: .communityCreateTopic
            case .reply: .communityReply
            case .editPost: .communityEdit
            case .like: .communityLike
            case .bookmark: .communityBookmark
            }
        }

        func execute(using repository: any CommunityMutationRepositoryProtocol) async throws {
            switch self {
            case .createTopic:
                _ = try await repository.createTopic(
                    title: "Local fixture topic",
                    raw: "This payload must never leave the fixture process.",
                    categoryId: 1
                )
            case .reply:
                try await repository.createReply(
                    topicId: 42,
                    raw: "Local fixture reply"
                )
            case .editPost:
                try await repository.editPost(
                    postId: 420,
                    raw: "Local fixture edit"
                )
            case .like:
                try await repository.likePost(postId: 421)
            case .bookmark:
                try await repository.bookmarkPost(postId: 422)
            }
        }
    }

    @Test("Protected legacy fixture survives Cancel and does not reseed after explicit discard")
    func extraStudyLegacyFixturePreservesDecisionsAcrossRootReconstruction() async throws {
        let runID = "extra-legacy-decisions-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = ["-FixtureExtraStudySessionLegacyUnresolved"]
        let first = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let store = first.makeFixtureExtraStudySessionStore()
        let original = try #require(store.loadSession())
        #expect(original.queueSubjects == nil)
        let model = first.makeExtraStudyViewModel()
        await model.load(now: UITestDashboardFixture.now)
        #expect(model.hasProtectedLegacySession)
        #expect(model.hasResumableSession == false)
        model.requestDiscardProtectedLegacySession()
        model.cancelDiscardProtectedLegacySession()
        model.discardProtectedLegacySession()
        #expect(store.loadSession() == original, "Cancel must revoke permission to discard.")

        let second = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let restored = second.makeExtraStudyViewModel()
        await restored.load(now: UITestDashboardFixture.now)
        #expect(restored.hasProtectedLegacySession)
        #expect(second.makeFixtureExtraStudySessionStore().loadSession() == original)
        restored.requestDiscardProtectedLegacySession()
        restored.discardProtectedLegacySession()
        #expect(restored.hasProtectedLegacySession == false)
        #expect(store.loadSession() == nil)

        let third = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let afterDiscard = third.makeExtraStudyViewModel()
        await afterDiscard.load(now: UITestDashboardFixture.now)
        #expect(afterDiscard.hasProtectedLegacySession == false)
        #expect(third.makeFixtureExtraStudySessionStore().loadSession() == nil)
        #expect(afterDiscard.canStart(mode: .recentMistakes))
        for container in [first, second, third] {
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Legacy fixture selector preserves an existing current session")
    func extraStudyLegacyFixtureNeverOverwritesExistingSession() async throws {
        let runID = "extra-legacy-preserve-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let first = makeFixtureContainer(runID: runID)
        let model = first.makeExtraStudyViewModel()
        await model.load(now: UITestDashboardFixture.now)
        model.start(mode: .recentMistakes)
        model.userAnswer = "existing draft"
        let original = try #require(first.makeFixtureExtraStudySessionStore().loadSession())
        #expect(original.queueSubjects != nil)

        let second = makeFixtureContainer(
            runID: runID,
            extraArguments: ["-FixtureExtraStudySessionLegacyUnresolved"]
        )
        #expect(second.makeFixtureExtraStudySessionStore().loadSession() == original)
        let restored = second.makeExtraStudyViewModel()
        await restored.load(now: UITestDashboardFixture.now)
        #expect(restored.userAnswer == "existing draft")
        #expect(restored.hasProtectedLegacySession == false)
        restored.resumeSession()
        restored.requestEndSession()
        restored.discardSession()
        #expect(second.makeFixtureExtraStudySessionStore().loadSessionState() == .empty)
        let third = makeFixtureContainer(
            runID: runID,
            extraArguments: ["-FixtureExtraStudySessionLegacyUnresolved"]
        )
        #expect(third.makeFixtureExtraStudySessionStore().loadSessionState() == .empty)
        #expect(first.isolation.snapshot().externalRequests.isEmpty)
        #expect(second.isolation.snapshot().externalRequests.isEmpty)
        #expect(third.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Legacy fixture selector preserves pending writes and corruption evidence", arguments: [
        "-FixtureExtraStudySessionWriteFailsOnce", "-FixtureExtraStudySessionCorrupt"
    ])
    func extraStudyLegacyFixturePreservesRecoveryState(selector: String) throws {
        let runID = "extra-legacy-recovery-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let first = makeFixtureContainer(runID: runID, extraArguments: [selector])
        let store = first.makeFixtureExtraStudySessionStore()
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let quarantineKey = UserDefaultsExtraStudySessionStore.quarantineKey(
            for: AppContainer.fixtureExtraStudySessionKey
        )
        if selector == "-FixtureExtraStudySessionWriteFailsOnce" {
            let pending = ExtraStudySessionSnapshot(
                phase: .active,
                modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                queueSubjectIDs: [301],
                currentIndex: 0,
                questionType: .meaning,
                feedback: .none,
                userAnswer: "pending draft",
                completedQuestionCount: 0,
                completedSubjectCount: 0
            )
            try #require(store.saveSessionState(pending) == .failed)
            try #require(store.loadSessionState() == .writeFailed(pending))
        } else {
            try #require(store.loadSessionState() == .corrupt)
            try #require(defaults.data(forKey: quarantineKey) != nil)
        }
        let original = store.loadSessionState()
        let quarantine = defaults.data(forKey: quarantineKey)
        let arguments = ["-FixtureExtraStudySessionLegacyUnresolved"]
        let second = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let preservedStore = second.makeFixtureExtraStudySessionStore()
        #expect(preservedStore.loadSessionState() == original)
        #expect(defaults.data(forKey: quarantineKey) == quarantine)

        // Explicit local recovery must not activate a seed that was skipped earlier.
        preservedStore.resetQuarantinedSession()
        let third = makeFixtureContainer(runID: runID, extraArguments: arguments)
        #expect(third.makeFixtureExtraStudySessionStore().loadSessionState() == .empty)
        for container in [first, second, third] {
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Fixture root composition fails before publishing missing audio assets")
    func fixtureRootCompositionRejectsAudioAssetFailure() throws {
        #expect(throws: FixtureSilentAudioAssetError.writeFailed) {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel,
                fixtureScenario: .activeMidLevel,
                arguments: ["-FixtureAccount"],
                audioAssetProvider: FailingFixtureAudioAssetProvider()
            )
        }
    }

    @Test("Community root explicitly selects local link outcomes", arguments: [
        "", "-FixtureCommunityLinkOutcomes", "-FixtureCommunityCopyFailure"
    ])
    func communityRootLinkActionsRemainLocal(selector: String) async throws {
        let runID = "wave131-community-links-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var arguments = rootArguments(scenario: .communityLoaded)
        if !selector.isEmpty { arguments.append(selector) }
        let runtime = RootAppRuntime.make(
            arguments: arguments,
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: { preconditionFailure("Community fixture selected production.") }
        )
        let model = runtime.container.makeCommunityViewModel()
        let adapter = model.linkActions
        let plan: CommunityLinkFixturePlan = switch selector {
        case "-FixtureCommunityLinkOutcomes": .interactionOutcomes
        case "-FixtureCommunityCopyFailure": .copyFailure
        default: .blocked
        }
        #expect(adapter.fixturePlan == plan)
        let url = try #require(URL(string: "https://community.wanikani.com/t/fixture-navigation/9001/1"))
        var systemFactoryCalls = 0
        let copy = adapter.copy(url, kind: .post) {
            systemFactoryCalls += 1
            return RejectedRootCommunityClipboard()
        }
        #expect(copy == (plan == .copyFailure ? .copyFailed(kind: .post) : .copySucceeded(kind: .post)))
        #expect(adapter.copiedValues == (plan == .copyFailure ? [] : [url.absoluteString]))
        #expect(systemFactoryCalls == 0)
        let request = CommunityShareRequest(url: url, title: "Fixture", kind: .post, feedbackID: "post-8001")
        #expect(adapter.shareDisposition(for: request) == (plan == .interactionOutcomes
            ? .simulated : .blocked(.shareFixtureBlocked(kind: .post))))
        let confirmation = CommunityExternalLinkConfirmation(
            url: try #require(URL(string: "https://knowledge.wanikani.com/getting-started/")),
            label: "Guide", host: "knowledge.wanikani.com", feedbackID: "post-8001"
        )
        #expect(adapter.externalDisposition(for: confirmation) == (plan == .interactionOutcomes
            ? .simulated(.externalDeclined(host: confirmation.host))
            : .blocked(.externalFixtureBlocked(host: confirmation.host))))
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Community link plans reject duplicate and conflicting fixture selectors")
    func communityLinkPlanRejectsAmbiguousSelection() throws {
        let outcomes = "-FixtureCommunityLinkOutcomes"
        let failure = "-FixtureCommunityCopyFailure"
        #expect(throws: FixtureCommunityLinkPlanSelection.Error.duplicateSelector) {
            try FixtureCommunityLinkPlanSelection.resolve(arguments: [outcomes, outcomes])
        }
        #expect(throws: FixtureCommunityLinkPlanSelection.Error.duplicateSelector) {
            try FixtureCommunityLinkPlanSelection.resolve(arguments: [failure, failure])
        }
        #expect(throws: FixtureCommunityLinkPlanSelection.Error.conflictingSelectors) {
            try FixtureCommunityLinkPlanSelection.resolve(arguments: [outcomes, failure])
        }
    }

    @Test("Selected adjacent-content failure preserves Room and retries only its section")
    func test_subjectDetailAdjacent_selected503Failure_retriesOnlyAdjacentContentHermetically()
        async throws {
        let scripts = HermeticFixtureScriptCatalog.wave85Foundation
            .readScriptsBySurface[.subjectDetailAdjacent]
        let candidate = scripts?.first(where: {
            $0.phase == .initial &&
                $0.gate == .immediate &&
                $0.outcome == .failsOnce(.serverUnavailable(statusCode: 503))
        })
        let script = try #require(candidate)
        let selector = HermeticFixtureScriptSelector.read(
            surface: .subjectDetailAdjacent,
            script: script
        )
        let runID = "subject-adjacent-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = rootArguments(scenario: .activeMidLevel) + [
            FixtureScriptLaunchSelection.argument, selector.stateKey.storageIdentifier
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        var productionRuntimeBuildCount = 0
        var requestedAccountIDs: [String] = []
        let runtime = RootAppRuntime.make(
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
                productionRuntimeBuildCount += 1
                preconditionFailure("Adjacent-content scripts must never construct production.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let executor = try #require(runtime.fixtureScriptExecutor)
        let isolation = try #require(runtime.fixtureIsolation)
        #expect(runtime.isFixture)
        #expect(runtime.fixtureScriptSelection?.selector == selector)
        #expect(requestedAccountIDs == [FixtureAccountScenario.activeMidLevel.rawValue])
        #expect(productionRuntimeBuildCount == 0)

        // An adjacent-only selector must not affect the ordinary catalog or counts.
        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load()
        try #require(catalog.state == .loaded)
        let catalogSubjects = catalog.subjects
        let room = try #require(catalogSubjects.first { $0.id == 301 })
        let kitchen = try #require(catalogSubjects.first { $0.id == 307 })
        #expect(room.characters == "部屋")
        #expect(room.primaryMeaning == "Room")
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        let initialCounts = try #require(dashboard.forecast)
        #expect(try await executor.consumedAttemptCount(for: selector) == 0)

        let detail = container.makeSubjectDetailViewModel(subjectID: room.id)
        await detail.load()
        #expect(detail.state == .loaded)
        #expect(detail.subject == room)
        #expect(detail.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
        #expect(detail.previousSubject == nil)
        #expect(detail.nextSubject == nil)
        #expect(try await executor.consumedAttemptCount(for: selector) == 1)
        #expect(detail.relatedContentError == nil)
        #expect(detail.studyMaterialError == nil)
        #expect(detail.usagePatternsError == nil)
        #expect(detail.progressError == nil)
        #expect(detail.statisticsError == nil)
        let syncDate = detail.lastSyncDate
        let componentState = detail.componentRelatedState
        let amalgamationState = detail.amalgamationRelatedState
        let visuallySimilarState = detail.visuallySimilarRelatedState
        let material = detail.studyMaterial
        let patterns = detail.usagePatterns
        let assignment = detail.assignment
        let statistic = detail.reviewStatistic
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)

        await detail.retryAdjacentContent()
        #expect(detail.state == .loaded)
        #expect(detail.subject == room)
        #expect(detail.adjacentContentError == nil)
        #expect(detail.previousSubject == nil)
        #expect(detail.nextSubject == kitchen)
        #expect(try await executor.consumedAttemptCount(for: selector) == 2)
        #expect(detail.lastSyncDate == syncDate)
        #expect(detail.componentRelatedState == componentState)
        #expect(detail.amalgamationRelatedState == amalgamationState)
        #expect(detail.visuallySimilarRelatedState == visuallySimilarState)
        #expect(detail.studyMaterial == material)
        #expect(detail.usagePatterns == patterns)
        #expect(detail.assignment == assignment)
        #expect(detail.reviewStatistic == statistic)
        #expect(detail.relatedContentError == nil)
        #expect(detail.studyMaterialError == nil)
        #expect(detail.usagePatternsError == nil)
        #expect(detail.progressError == nil)
        #expect(detail.statisticsError == nil)

        await catalog.load()
        #expect(catalog.state == .loaded)
        #expect(catalog.subjects == catalogSubjects)
        await dashboard.refresh()
        #expect(dashboard.state == .loaded)
        #expect(dashboard.forecast?.availableLessonsCount == initialCounts.availableLessonsCount)
        #expect(dashboard.forecast?.availableReviewsCount == initialCounts.availableReviewsCount)
        #expect(productionRuntimeBuildCount == 0)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
    }

    #if STRICT_FIXTURE_AUDIT
    @Test("Strict host constructs and exercises every typed fixture root surface")
    func strictHostAdmitsOnlyTheActualFixtureRootGraph() async throws {
        let runID = "wave91-strict-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }

        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Strict fixture admission must never build production.")
            }
        )

        let evidence = try await runtime.performHermeticFixtureRootAdmission()
        let required = Set(HermeticFixtureRootFactoryID.allCases)

        #expect(evidence.constructedFactories == required)
        #expect(evidence.exercisedFactories == required)
        #expect(evidence.fixtureCredentialReadCount > 0)
        #expect(evidence.realCredentialReadCount == 0)
        #expect(evidence.productionDependencies.isEmpty)
        #expect(evidence.unexpectedExternalRequests.isEmpty)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(FileManager.default.fileExists(atPath: markerURL.path) == false)
    }

    @Test("Strict deny-all transport fails closed and poisons its own admission evidence")
    func strictDenyAllTransportFailsAndRecordsWithoutPositiveAdmission() async throws {
        let runID = "wave91-strict-negative-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }

        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Strict fixture transport probe must never build production.")
            }
        )
        let isolation = try #require(runtime.fixtureIsolation)
        let client = runtime.makeExternalEffectsNetworkClient()
        let blockedRequest = HermeticFixtureBlockedRequest(
            method: "POST",
            path: "/fixture-root-negative-probe"
        )

        do {
            let _: ResourceEnvelope<User> = try await client.request(
                Endpoint(path: blockedRequest.path, method: .post)
            )
            Issue.record("The strict fixture transport unexpectedly allowed an outbound request.")
        } catch NetworkError.requestBlockedByPolicy {
            #expect(isolation.snapshot().externalRequests == [
                "\(blockedRequest.method) \(blockedRequest.path)"
            ])
        } catch {
            Issue.record("The strict fixture transport returned the wrong error: \(error)")
        }

        let evidence = try runtime.hermeticFixtureRootAdmissionEvidenceSnapshot()
        #expect(evidence.unexpectedExternalRequests == [blockedRequest])
        #expect(throws: HermeticFixtureRootAdmissionError.unexpectedExternalRequest(blockedRequest)) {
            try HermeticFixtureRootAdmissionValidator.validate(evidence)
        }
        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(FileManager.default.fileExists(atPath: markerURL.path))
    }
    #endif

    @Test("Active account Today and Reviews share due identities and accepted progress")
    func activeAccountDashboardAndReviewsShareDueAssignments() async throws {
        let runID = "parallel-account-coherence-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Account coherence must use only fixture dependencies.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let dashboard = container.makeDashboardViewModel()
        let repository = container.makeFixtureReviewSessionRepository()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        let queue = try await repository.startReviewSession()
        let due = container.dashboardAssignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= container.clock.date } == true
        }
        #expect(
            queue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == queue.count)
        let initialForecast = try #require(dashboard.forecast)
        let initialAssignmentForecast = try #require(dashboard.assignmentForecast)
        let forecastDays = initialAssignmentForecast.dailyReviews.map(\.day)
        func assignmentHours() -> [DashboardForecastHour] {
            forecastDays.flatMap { day in
                dashboard.selectForecastDay(day)
                return dashboard.selectedForecastDayDetail?.hours ?? []
            }
        }
        let initialAssignmentHours = assignmentHours()
        try #require(initialForecast.hourlyReviews.isEmpty == false)
        try #require(initialAssignmentHours.isEmpty == false)

        let first = try #require(queue.first)
        _ = try await repository.submitReview(
            assignmentId: first.id,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )
        await dashboard.refresh()
        let remaining = try await repository.startReviewSession()
        #expect(
            remaining.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == queue.filter { $0.id != first.id }
                    .sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == remaining.count)
        let refreshedForecast = try #require(dashboard.forecast)
        #expect(refreshedForecast.hourlyReviews.map(\.availableAt)
            == initialForecast.hourlyReviews.map(\.availableAt))
        #expect(refreshedForecast.hourlyReviews.map(\.incomingCount)
            == initialForecast.hourlyReviews.map(\.incomingCount))
        #expect(refreshedForecast.nextReviewsAt == initialForecast.nextReviewsAt)
        let refreshedAssignmentForecast = try #require(dashboard.assignmentForecast)
        #expect(refreshedAssignmentForecast.dailyReviews.map(\.day) == forecastDays)
        #expect(refreshedAssignmentForecast.dailyReviews.map(\.incomingCount)
            == initialAssignmentForecast.dailyReviews.map(\.incomingCount))
        let refreshedAssignmentHours = assignmentHours()
        #expect(refreshedAssignmentHours.map(\.availableAt)
            == initialAssignmentHours.map(\.availableAt))
        #expect(refreshedAssignmentHours.map(\.incomingCount)
            == initialAssignmentHours.map(\.incomingCount))
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(runID: runID)
        let restoredQueue = try await relaunched.makeFixtureReviewSessionRepository()
            .startReviewSession()
        let restoredDashboard = relaunched.makeDashboardViewModel()
        await restoredDashboard.load()
        try #require(restoredDashboard.state == .loaded)
        #expect(restoredQueue.count == 11)
        #expect(
            restoredQueue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.filter { $0.id != first.id }
                    .sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(restoredDashboard.forecast?.availableReviewsCount == restoredQueue.count)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("High workload uses 200 distinct due identities and shares accepted progress")
    func highWorkloadDashboardAndReviewsShareDueAssignments() async throws {
        let runID = "parallel-high-workload-coherence-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        let queue = try await repository.startReviewSession()
        let due = container.dashboardAssignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= container.clock.date } == true
        }
        #expect(queue.count == 200)
        #expect(Set(queue.map(\.subjectID)).count == 200)
        #expect(
            queue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == queue.count)
        let future = try #require(dashboard.forecast).hourlyReviews
        #expect(future.map(\.incomingCount) == [40])
        #expect(future.map(\.availableAt) == [container.clock.date.addingTimeInterval(3_600)])
        let accepted = try #require(queue.last)
        _ = try await repository.submitReview(
            assignmentId: accepted.id,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )
        await dashboard.refresh()
        let remaining = try await repository.startReviewSession()
        #expect(remaining.count == 199)
        #expect(
            remaining.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.filter { $0.id != accepted.id }
                    .sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == remaining.count)
        #expect(dashboard.assignmentForecast?.availableNowCount == remaining.count)
        #expect(dashboard.forecast?.hourlyReviews.map(\.availableAt) == future.map(\.availableAt))
        #expect(dashboard.forecast?.hourlyReviews.map(\.incomingCount) == future.map(\.incomingCount))
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test(
        "Read and submission failures preserve the same active account queue",
        arguments: [FixtureAccountScenario.offline, .submissionFailsOnce]
    )
    func faultProfileDashboardAndReviewsShareDueAssignments(
        scenario: FixtureAccountScenario
    ) async throws {
        let runID = "parallel-fault-coherence-\(scenario.rawValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: scenario, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        if scenario == .offline {
            await #expect(throws: NetworkError.noConnection) {
                _ = try await repository.startReviewSession()
            }
            #expect(container.isolation.snapshot().records.isEmpty)
        }
        let queue = try await repository.startReviewSession()
        let due = container.dashboardAssignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= container.clock.date } == true
        }
        #expect(queue.count == 12)
        #expect(
            queue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == queue.count)
        let accepted = try #require(queue.first)
        if scenario == .submissionFailsOnce {
            await #expect(throws: NetworkError.noConnection) {
                _ = try await repository.submitReview(
                    assignmentId: accepted.id,
                    incorrectMeaningAnswers: 0,
                    incorrectReadingAnswers: 0
                )
            }
            let afterFailure = try await repository.startReviewSession()
            #expect(afterFailure == queue)
            let acceptedAfterFailure = await repository.acceptedReviewAssignmentIDs()
            #expect(acceptedAfterFailure.isEmpty)
        }
        _ = try await repository.submitReview(
            assignmentId: accepted.id,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )
        await dashboard.refresh()
        let remaining = try await repository.startReviewSession()
        #expect(remaining.count == 11)
        #expect(
            remaining.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == due.filter { $0.id != accepted.id }
                    .sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        #expect(dashboard.forecast?.availableReviewsCount == remaining.count)
        #expect(dashboard.assignmentForecast?.availableNowCount == remaining.count)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test(
        "Explicit legacy recovery scenarios preserve feature failure and retry behavior",
        arguments: ["subjectRecovery", "progressRecovery"]
    )
    func explicitLegacyRecoveryScenarioRetainsFailureAndRetry(scenario: String) async throws {
        let runID = "parallel-legacy-recovery-\(scenario)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-UITestScenario", scenario
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Legacy recovery checks must use only fixture dependencies.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        if scenario == "subjectRecovery" {
            let subjects = container.makeSubjectCatalogViewModel()
            await subjects.load()
            #expect(subjects.state == .failed(NetworkError.noConnection.localizedDescription))
            #expect(subjects.subjects.isEmpty)

            await subjects.load()
            #expect(subjects.state == .loaded)
            #expect(subjects.subjects.isEmpty == false)
            #expect(subjects.isShowingStaleData)
        } else {
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            #expect(progress.state == .failed(NetworkError.noConnection.localizedDescription))
            #expect(progress.snapshot == nil)

            await progress.refresh()
            #expect(progress.state == .loaded)
            #expect(progress.snapshot != nil)
            #expect(progress.errorMessage == nil)
        }
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("High-workload lessons have distinct identities and preserve accepted availability")
    func highWorkloadLessonsPreserveDistinctQueueAndRestoration() async throws {
        let runID = "parallel-workload-lessons-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let repository = container.makeFixtureLessonSessionRepository(
            now: { UITestDashboardFixture.now }
        )
        let available = try await repository.fetchAvailableLessonQueue()
        #expect(available.count == 80)
        #expect(Set(available.map(\.assignmentID)).count == 80)
        #expect(Set(available.map { $0.subject.id }).count == 80)
        let reviewSubjectIDs = Set(container.dashboardAssignments.filter {
            $0.startedAt != nil && (1...8).contains($0.srsStage)
        }.map(\.subjectID))
        #expect(reviewSubjectIDs.isDisjoint(with: available.map { $0.subject.id }))
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        #expect(dashboard.forecast?.availableLessonsCount == available.count)

        let settings = await repository.fetchStudySettings()
        let allowance = try await repository.fetchDailyLessonAllowance()
        let batch = try await repository.fetchLessonQueue()
        #expect(batch.count == min(settings.lessonBatchSize, allowance))
        #expect(batch == Array(available.prefix(batch.count)))
        try #require(batch.count >= 2)
        let savedOrder = Array(batch.reversed())
        let saved = LessonSessionSnapshot(
            remainingAssignmentIDs: savedOrder.map(\.assignmentID),
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: savedOrder[1].assignmentID
        )
        try await repository.persistLessonSession(saved)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let restoredRepository = relaunched.makeFixtureLessonSessionRepository(
            now: { UITestDashboardFixture.now }
        )
        let restored = try await restoredRepository.loadPersistedLessonSession()
        #expect(restored == saved)
        let restoredQueue = try await restoredRepository.fetchLessonQueue()
        #expect(restoredQueue == savedOrder)
        let completed = try #require(restoredQueue.first)
        try await restoredRepository.completeLesson(
            assignmentID: completed.assignmentID,
            startedAt: UITestDashboardFixture.now
        )
        let remaining = try await restoredRepository.fetchAvailableLessonQueue()
        #expect(remaining.count == 79)
        #expect(remaining == available.filter { $0.assignmentID != completed.assignmentID })
        let refreshedDashboard = relaunched.makeDashboardViewModel()
        await refreshedDashboard.load()
        try #require(refreshedDashboard.state == .loaded)
        #expect(refreshedDashboard.forecast?.availableLessonsCount == remaining.count)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let finalRoot = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let finalAvailable = try await finalRoot.makeFixtureLessonSessionRepository()
            .fetchAvailableLessonQueue()
        #expect(finalAvailable == remaining)
        let finalDashboard = finalRoot.makeDashboardViewModel()
        await finalDashboard.load()
        try #require(finalDashboard.state == .loaded)
        #expect(finalDashboard.forecast?.availableLessonsCount == 79)
        #expect(finalRoot.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("High-workload Progress shares review assignments and does not invent refresh activity")
    func highWorkloadProgressPreservesAccountAssignmentsAndFreshness() async throws {
        let runID = "parallel-workload-progress-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let expected = container.dashboardAssignments.filter {
            $0.startedAt != nil && (1...8).contains($0.srsStage)
        }.sorted { $0.id < $1.id }
        try #require(expected.count == 240)
        let workloadIDs = Set(expected.map(\.subjectID))
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        try #require(progress.state == .loaded)
        let initial = try #require(progress.snapshot)
        let lessonIDs = Set(8_000...8_079)
        let assignedSubjectIDs = Set(1_000...1_239).union(lessonIDs)
        let referenceIDs = Set(9_000...9_299)
        let allSubjectIDs = assignedSubjectIDs.union(referenceIDs)
        #expect(initial.currentLevel == 1)
        #expect(initial.subjects.count == 620)
        #expect(initial.subjects.allSatisfy { $0.level == 1 })
        #expect(Set(initial.subjects.map(\.id)) == allSubjectIDs)
        #expect(initial.assignments.count == 320)
        #expect(Set(initial.assignments.map(\.id)).count == 320)
        #expect(Set(initial.assignments.map(\.subjectID)) == assignedSubjectIDs)
        #expect(referenceIDs.allSatisfy { initial.learningState(for: $0) == .locked })
        #expect(initial.subjects.filter { referenceIDs.contains($0.id) }.allSatisfy { $0.catalogState == .locked })
        let lessonAssignments = initial.assignments.filter { lessonIDs.contains($0.subjectID) }
        #expect(lessonAssignments.count == 80)
        #expect(lessonAssignments.allSatisfy { $0.srsStage == 0 && $0.startedAt == nil })
        #expect(lessonIDs.allSatisfy { initial.learningState(for: $0) == .lessons })
        #expect(initial.subjects.filter { lessonIDs.contains($0.id) }
            .allSatisfy { $0.catalogState == .inLessons })
        let cohort = initial.assignments.filter { workloadIDs.contains($0.subjectID) }
            .sorted { $0.id < $1.id }
        #expect(cohort == expected)
        #expect(cohort.count == 240)
        #expect(cohort.allSatisfy { $0.subjectType == .radical && $0.srsStage == 2 })
        #expect(workloadIDs.allSatisfy { initial.learningState(for: $0) == .inReviews(stage: 2) })
        #expect(initial.subjects.filter { workloadIDs.contains($0.id) }
            .allSatisfy { $0.catalogState == .inReviews })
        #expect(initial.srsCategories[.apprentice]
            == ProgressTypeCounts(radicals: 240, kanji: 0, vocabulary: 0))
        for category in [ProgressSRSCategory.guru, .master, .enlightened, .burned] {
            #expect(initial.srsCategories[category] == .empty)
        }

        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load(level: 1)
        try #require(catalog.state == .loaded)
        #expect(catalog.subjects.count == 620)
        #expect(Set(catalog.subjects.map(\.id)) == allSubjectIDs)
        #expect(initial.lastSyncDate == catalog.lastSyncDate)
        await progress.refresh()
        try #require(progress.state == .loaded)
        let refreshed = try #require(progress.snapshot)
        #expect(refreshed.currentLevel == initial.currentLevel)
        #expect(refreshed.subjects == initial.subjects)
        #expect(refreshed.assignments == initial.assignments)
        #expect(refreshed.srsCategories == initial.srsCategories)
        #expect(refreshed.activityByDay == initial.activityByDay)
        #expect(refreshed.periodSummaries == initial.periodSummaries)
        #expect(refreshed.lastSyncDate == initial.lastSyncDate)
        #expect(refreshed.lastSyncDate == catalog.lastSyncDate)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Explicit long-history activity keeps its lesson timeline on a workload account")
    func highWorkloadLongHistoryPreservesDiagnosticLessonTimeline() async throws {
        let runID = "parallel-workload-long-history-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(
            scenario: .highWorkload,
            runID: runID,
            extraArguments: ["-FixtureProgressLongHistory"]
        )
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        try #require(progress.state == .loaded)
        let snapshot = try #require(progress.snapshot)
        let profile = FixtureProgressActivityProfile.longHistory
        let expectedLessonDays = Dictionary(
            grouping: profile.lessonStartDates(count: snapshot.subjects.count),
            by: { profile.calendar.startOfDay(for: $0) }
        ).mapValues(\.count)
        try #require(expectedLessonDays.isEmpty == false)
        #expect(snapshot.referenceDate == profile.referenceDate)
        #expect(snapshot.accountStartedAt == profile.startDate)
        #expect(snapshot.activityByDay.filter { $0.value.lessons > 0 }
            .mapValues(\.lessons) == expectedLessonDays)
        #expect((snapshot.activityByDay[profile.referenceDate]?.lessons ?? 0) > 0)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Accepted workload lessons publish one shared cache transition across reconstruction")
    func acceptedLessonCacheProjectionIsSharedAndRestored() async throws {
        let runID = "parallel-workload-lesson-publication-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let baseline = container.makeProgressOverviewViewModel()
        await baseline.load()
        let before = try #require(baseline.snapshot)
        let initialCatalog = container.makeSubjectCatalogViewModel()
        await initialCatalog.load(level: 1)
        let initialToday = container.makeDashboardViewModel()
        await initialToday.load()
        #expect(initialToday.forecast?.availableLessonsCount == 80)
        #expect(before.srsCategories[.apprentice]?.total == 240)
        let startedAt = UITestDashboardFixture.now
        let originalFuture = before.assignments.filter {
            (1_200...1_239).contains($0.subjectID)
        }.sorted { $0.id < $1.id }
        try #require(originalFuture.count == 40)
        let repository = container.makeFixtureLessonSessionRepository(now: { startedAt })
        let queue = try await repository.fetchAvailableLessonQueue()
        let lesson = try #require(queue.first)
        #expect(initialCatalog.subjects.first { $0.id == lesson.subject.id }?.catalogState == .inLessons)
        let lessonDay = try #require(container.studyProfile).calendar.startOfDay(for: startedAt)
        let originalLessonCount = before.activityByDay[lessonDay]?.lessons ?? 0
        try await repository.completeLesson(assignmentID: lesson.assignmentID, startedAt: startedAt)

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
                // Retrying the accepted payload must not publish another transition.
                try await container.makeFixtureLessonSessionRepository(now: { startedAt })
                    .completeLesson(assignmentID: lesson.assignmentID, startedAt: startedAt)
            }
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            let snapshot = try #require(progress.snapshot)
            let assignment = try #require(snapshot.assignments.first {
                $0.id == lesson.assignmentID
            })
            #expect(assignment.subjectID == lesson.subject.id)
            #expect(assignment.srsStage == 1)
            #expect(assignment.startedAt == startedAt)
            #expect(snapshot.learningState(for: lesson.subject.id) == .inReviews(stage: 1))
            #expect(snapshot.srsCategories[.apprentice]?.total == 241)
            #expect(snapshot.activityByDay[lessonDay]?.lessons == originalLessonCount + 1)
            #expect(snapshot.assignments.filter { (1_200...1_239).contains($0.subjectID) }
                .sorted { $0.id < $1.id } == originalFuture)
            #expect(snapshot.lastSyncDate == before.lastSyncDate)
            let catalog = container.makeSubjectCatalogViewModel()
            await catalog.load(level: 1)
            #expect(catalog.subjects.first { $0.id == lesson.subject.id }?.catalogState == .inReviews)
            #expect(catalog.lastSyncDate == initialCatalog.lastSyncDate)
            let today = container.makeDashboardViewModel()
            await today.load()
            #expect(today.forecast?.availableLessonsCount == 79)
            #expect(today.forecast?.availableReviewsCount == 200)
            let remaining = try await container.makeFixtureLessonSessionRepository()
                .fetchAvailableLessonQueue()
            #expect(remaining.map(\.assignmentID)
                == queue.filter { $0.assignmentID != lesson.assignmentID }.map(\.assignmentID))
            await progress.refresh()
            let refreshed = try #require(progress.snapshot)
            #expect(refreshed.assignments == snapshot.assignments)
            #expect(refreshed.activityByDay == snapshot.activityByDay)
            #expect(refreshed.srsCategories == snapshot.srsCategories)
            #expect(refreshed.lastSyncDate == before.lastSyncDate)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Accepted workload review finalization publishes one shared cache transition")
    func acceptedReviewFinalizationCacheProjectionIsSharedAndRestored() async throws {
        let runID = "parallel-workload-review-publication-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let baseline = container.makeProgressOverviewViewModel()
        await baseline.load()
        let before = try #require(baseline.snapshot)
        let initialCatalog = container.makeSubjectCatalogViewModel()
        await initialCatalog.load(level: 1)
        let initialToday = container.makeDashboardViewModel()
        await initialToday.load()
        #expect(initialToday.forecast?.availableReviewsCount == 200)
        let repository = container.makeFixtureReviewSessionRepository()
        let queue = try await repository.startReviewSession()
        let assignment = try #require(queue.first)
        #expect(assignment.srsStage == 2)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let originalFuture = before.assignments.filter {
            (1_200...1_239).contains($0.subjectID)
        }.sorted { $0.id < $1.id }
        try #require(originalFuture.count == 40)
        let reviewDay = try #require(container.studyProfile).calendar.startOfDay(for: payload.createdAt)
        let originalReviewCount = before.activityByDay[reviewDay]?.reviews ?? 0
        let originalTotal = before.periodSummaries[.allTime]?.completed ?? 0
        var successfulSubmissions = 0
        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
            }
            let currentRepository = container.makeFixtureReviewSessionRepository()
            let prepared = try await currentRepository.prepareReviewMutation(payload)
            let result = try await currentRepository.submitReviewMutation(prepared)
            guard case .accepted(let accepted) = result else {
                Issue.record("The exact workload review payload must be accepted or deduplicated.")
                return
            }
            let receipt = try #require(accepted.acceptedResult)
            #expect(receipt.isCoherent(with: payload))
            #expect(receipt.review.data.startingSRSStage == 2)
            #expect(receipt.review.data.endingSRSStage == 3)
            try await currentRepository.finalizeAcceptedReviewMutation(accepted)
            let remainingJournal = try await currentRepository.fetchReviewMutation(assignmentID: assignment.id)
            #expect(remainingJournal == nil)
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            let snapshot = try #require(progress.snapshot)
            let updated = try #require(snapshot.assignments.first { $0.id == assignment.id })
            #expect(updated.subjectID == assignment.subjectID)
            #expect(updated.srsStage == 3)
            #expect(snapshot.srsCategories[.apprentice]?.total == 240)
            #expect(snapshot.activityByDay[reviewDay]?.reviews == originalReviewCount + 1)
            #expect(snapshot.periodSummaries[.allTime]?.completed == originalTotal + 1)
            #expect(snapshot.assignments.filter { (1_200...1_239).contains($0.subjectID) }
                .sorted { $0.id < $1.id } == originalFuture)
            #expect(snapshot.lastSyncDate == before.lastSyncDate)
            let catalog = container.makeSubjectCatalogViewModel()
            await catalog.load(level: 1)
            #expect(catalog.subjects.first { $0.id == assignment.subjectID }?.catalogState == .inReviews)
            #expect(catalog.lastSyncDate == initialCatalog.lastSyncDate)
            let today = container.makeDashboardViewModel()
            await today.load()
            #expect(today.forecast?.availableReviewsCount == 199)
            #expect(today.forecast?.availableLessonsCount == 80)
            let remaining = try await currentRepository.startReviewSession()
            #expect(remaining.map(\.id) == queue.filter { $0.id != assignment.id }.map(\.id))
            await progress.refresh()
            let refreshed = try #require(progress.snapshot)
            #expect(refreshed.assignments == snapshot.assignments)
            #expect(refreshed.activityByDay == snapshot.activityByDay)
            #expect(refreshed.periodSummaries == snapshot.periodSummaries)
            #expect(refreshed.lastSyncDate == before.lastSyncDate)
            let isolation = container.isolation.snapshot()
            successfulSubmissions += isolation.records.filter {
                $0.kind == .reviewSubmission && $0.result == .succeeded
            }.count
            #expect(isolation.externalRequests.isEmpty)
        }
        #expect(successfulSubmissions == 1)
    }

    @Test("A lost lesson response publishes only after confirmed reconciliation")
    func acceptedLessonResponseLossDefersCachePublicationUntilReconciliation() async throws {
        let runID = "parallel-workload-lesson-reconciliation-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = ["-FixtureLessonCompletionResponseLostAcceptedOnce"]
        var container = makeFixtureContainer(
            scenario: .highWorkload, runID: runID, extraArguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()
        let queue = try await repository.fetchAvailableLessonQueue()
        let lesson = try #require(queue.first)
        let startedAt = UITestDashboardFixture.now
        await #expect(throws: NetworkError.noConnection) {
            try await repository.completeLesson(assignmentID: lesson.assignmentID, startedAt: startedAt)
        }
        #expect(container.isolation.snapshot().records.filter { $0.kind == .lessonCompletion }
            .map(\.result) == [.acceptedResponseLost("noConnection")])

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(
                    scenario: .highWorkload, runID: runID, extraArguments: arguments
                )
            }
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            let unconfirmed = try #require(progress.snapshot)
            let assignment = try #require(unconfirmed.assignments.first { $0.id == lesson.assignmentID })
            #expect(assignment.srsStage == 0)
            #expect(assignment.startedAt == nil)
            #expect(unconfirmed.srsCategories[.apprentice]?.total == 240)
            #expect(unconfirmed.subjects.first { $0.id == lesson.subject.id }?.catalogState == .inLessons)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
        let reconciler = container.makeFixtureLessonSessionRepository()
        let result = try await reconciler.reconcileLessonCompletion(assignmentID: lesson.assignmentID)
        #expect(result == .confirmedStarted)
        let confirmedProgress = container.makeProgressOverviewViewModel()
        await confirmedProgress.load()
        let confirmed = try #require(confirmedProgress.snapshot)
        let published = try #require(confirmed.assignments.first { $0.id == lesson.assignmentID })
        #expect(published.srsStage == 1)
        #expect(published.startedAt == startedAt)
        #expect(confirmed.srsCategories[.apprentice]?.total == 241)
        #expect(confirmed.subjects.first { $0.id == lesson.subject.id }?.catalogState == .inReviews)
        #expect(container.isolation.snapshot().records.filter {
            $0.kind == .lessonCompletion && $0.result == .succeeded
        }.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(
            scenario: .highWorkload, runID: runID, extraArguments: arguments
        )
        let repeated = try await restored.makeFixtureLessonSessionRepository()
            .reconcileLessonCompletion(assignmentID: lesson.assignmentID)
        #expect(repeated == .confirmedStarted)
        let restoredProgress = restored.makeProgressOverviewViewModel()
        await restoredProgress.load()
        let snapshot = try #require(restoredProgress.snapshot)
        #expect(snapshot.assignments == confirmed.assignments)
        #expect(snapshot.activityByDay == confirmed.activityByDay)
        #expect(snapshot.srsCategories == confirmed.srsCategories)
        #expect(restored.isolation.snapshot().records.filter {
            $0.kind == .lessonCompletion && $0.result == .succeeded
        }.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Failed review finalization keeps confirmed cache and accepted journal together")
    func acceptedReviewFinalizationFailurePreservesCacheUntilRetry() async throws {
        let runID = "parallel-workload-finalization-write-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        let before = try #require(progress.snapshot)
        let repository = container.makeFixtureReviewSessionRepository()
        let queue = try await repository.startReviewSession()
        let assignment = try #require(queue.first)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await repository.prepareReviewMutation(payload)
        let response = try await repository.submitReviewMutation(prepared)
        guard case .accepted(let accepted) = response else {
            Issue.record("The local review must reach accepted before the finalization failure.")
            return
        }
        await repository.failNextPersistenceWriteForTesting()
        do {
            try await repository.finalizeAcceptedReviewMutation(accepted)
            Issue.record("The injected persistence failure must stop cache publication.")
        } catch let error as LocalizedError {
            #expect(error.errorDescription == "Local storage was temporarily unavailable.")
        } catch {
            Issue.record("Unexpected finalization failure: \(error)")
        }
        let retained = try await repository.fetchReviewMutation(assignmentID: assignment.id)
        #expect(retained == accepted)
        await progress.refresh()
        let failed = try #require(progress.snapshot)
        #expect(failed.assignments == before.assignments)
        #expect(failed.activityByDay == before.activityByDay)
        #expect(failed.periodSummaries == before.periodSummaries)
        #expect(failed.assignments.first { $0.id == assignment.id }?.srsStage == 2)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let retryRepository = relaunched.makeFixtureReviewSessionRepository()
        let durable = try #require(try await retryRepository.fetchReviewMutation(assignmentID: assignment.id))
        #expect(durable == accepted)
        try await retryRepository.finalizeAcceptedReviewMutation(durable)
        let cleared = try await retryRepository.fetchReviewMutation(assignmentID: assignment.id)
        #expect(cleared == nil)
        let retryProgress = relaunched.makeProgressOverviewViewModel()
        await retryProgress.load()
        let published = try #require(retryProgress.snapshot)
        #expect(published.assignments.first { $0.id == assignment.id }?.srsStage == 3)
        #expect(published.periodSummaries[.allTime]?.completed
            == (before.periodSummaries[.allTime]?.completed ?? 0) + 1)
        #expect(published.srsCategories[.apprentice]?.total == 240)
        #expect(relaunched.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let restoredJournal = try await restored.makeFixtureReviewSessionRepository()
            .fetchReviewMutation(assignmentID: assignment.id)
        #expect(restoredJournal == nil)
        let restoredProgress = restored.makeProgressOverviewViewModel()
        await restoredProgress.load()
        let final = try #require(restoredProgress.snapshot)
        #expect(final.assignments == published.assignments)
        #expect(final.activityByDay == published.activityByDay)
        #expect(final.periodSummaries == published.periodSummaries)
        #expect(restored.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("The routed Reviews factory publishes a graded workload review to the shared cache")
    func highWorkloadReviewsViewModelPublishesAcceptedCacheState() async throws {
        let runID = "parallel-workload-routed-review-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let baseline = container.makeProgressOverviewViewModel()
        await baseline.load()
        let before = try #require(baseline.snapshot)
        let reviews = container.makeReviewsViewModel()
        await reviews.load()
        try #require(reviews.state == .ready)
        let prompt = try #require(reviews.prompt)
        let subject = try #require(reviews.currentSubject)
        try #require(subject.object == "radical")
        #expect(prompt.questionType == .meaning)
        let assignment = try #require(container.dashboardAssignments.first { $0.subjectID == subject.id })
        reviews.userAnswer = try #require(subject.primaryMeaning)
        await reviews.submitCurrentAnswer()
        #expect(reviews.phase == .feedback)
        try #require(reviews.lastAnswerCorrect == true)
        await reviews.next()
        #expect(reviews.submissionError == nil)
        #expect(reviews.state == .ready)
        let attempt = try #require(reviews.attemptHistory.first { $0.assignmentID == assignment.id })
        #expect(attempt.endingSRSStage == 3)
        let day = Calendar.current.startOfDay(for: attempt.timestamp)
        await baseline.refresh()
        let published = try #require(baseline.snapshot)
        #expect(published.assignments.first { $0.id == assignment.id }?.srsStage == 3)
        #expect(published.activityByDay[day]?.reviews == (before.activityByDay[day]?.reviews ?? 0) + 1)
        #expect(published.srsCategories[.apprentice]?.total == 240)
        let today = container.makeDashboardViewModel()
        await today.load()
        #expect(today.forecast?.availableReviewsCount == 199)
        #expect(container.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission && $0.result == .succeeded
        }.map(\.targetID) == [String(assignment.id)])
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let restoredProgress = restored.makeProgressOverviewViewModel()
        await restoredProgress.load()
        let snapshot = try #require(restoredProgress.snapshot)
        #expect(snapshot.assignments == published.assignments)
        #expect(snapshot.activityByDay == published.activityByDay)
        let restoredReviews = restored.makeReviewsViewModel()
        await restoredReviews.load()
        #expect(restoredReviews.state == .ready)
        #expect(restoredReviews.currentSubject?.id != subject.id)
        #expect(restored.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Routed study factories use the account date across activity and reconstruction", arguments: ["lesson", "review"])
    func highWorkloadStudyFactoriesShareAccountClock(kind: String) async throws {
        let runID = "parallel-workload-study-clock-\(kind)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let studyDate = container.clock.date
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        let before = try #require(progress.snapshot)
        let calendar = progress.heatMapViewModel.calendar
        let day = calendar.startOfDay(for: studyDate)
        let previousDay = try #require(calendar.date(byAdding: .day, value: -1, to: day))
        try #require(before.referenceDate == studyDate)
        try #require(before.activityByDay[day]?.reviews == 18)
        try #require(before.activityByDay[previousDay]?.reviews == 14)
        try #require(before.daysStudied == 2)
        try #require(before.periodSummaries[.allTime]?.completed == 32)
        let originalLessons = before.activityByDay[day]?.lessons ?? 0
        let isLesson = kind == "lesson"
        let subjectID = isLesson ? 8_000 : 1_000
        let assignment = try #require(before.assignments.first { $0.subjectID == subjectID })
        if isLesson {
            let lessons = container.makeLessonsViewModel()
            await lessons.load()
            await lessons.loadLessonPicker()
            lessons.toggleLessonSelection(10_000)
            let didStart = await lessons.startPickedLessons()
            try #require(didStart)
            try #require(lessons.currentSubject?.id == subjectID)
            let transition = await lessons.startQuiz()
            try #require(transition == .beganQuiz)
            lessons.userAnswer = try #require(lessons.currentSubject?.primaryMeaning)
            await lessons.submitCurrentAnswer()
            try #require(lessons.feedback == .correct)
            await lessons.continueAfterCorrectAnswer()
            #expect(lessons.state == .complete)
        } else {
            let reviews = container.makeReviewsViewModel()
            await reviews.load()
            try #require(reviews.state == .ready)
            try #require(reviews.currentSubject?.id == subjectID)
            try #require(reviews.prompt?.questionType == .meaning)
            reviews.userAnswer = try #require(reviews.currentSubject?.primaryMeaning)
            await reviews.submitCurrentAnswer()
            try #require(reviews.lastAnswerCorrect == true)
            let graded = try #require(reviews.attemptHistory.first { $0.assignmentID == assignment.id })
            #expect(graded.timestamp == studyDate)
            await reviews.next()
            #expect(reviews.submissionError == nil)
            let accepted = try #require(reviews.attemptHistory.first { $0.assignmentID == assignment.id })
            #expect(accepted.timestamp == studyDate)
            #expect(accepted.endingSRSStage == 3)
        }
        await progress.refresh()
        let published = try #require(progress.snapshot)
        let acceptedAssignment = try #require(published.assignments.first { $0.id == assignment.id })
        #expect(acceptedAssignment.srsStage == (isLesson ? 1 : 3))
        if isLesson {
            #expect(acceptedAssignment.startedAt == studyDate)
        }
        #expect(published.activityByDay[day]?.lessons == originalLessons + (isLesson ? 1 : 0))
        #expect(published.activityByDay[day]?.reviews == (isLesson ? 18 : 19))
        #expect(published.activityByDay[previousDay]?.reviews == 14)
        #expect(published.periodSummaries[.allTime]?.completed == (isLesson ? 32 : 33))
        #expect(published.daysStudied == before.daysStudied)
        #expect(published.referenceDate == studyDate)
        #expect(published.lastSyncDate == before.lastSyncDate)
        let today = container.makeDashboardViewModel()
        await today.load()
        #expect(today.forecast?.availableLessonsCount == (isLesson ? 79 : 80))
        #expect(today.forecast?.availableReviewsCount == (isLesson ? 200 : 199))
        #expect(today.progress?.reviewsCompletedToday == (isLesson ? 18 : 19))
        #expect(today.progress?.reviewsCompletedPreviousDay == 14)
        #expect(container.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind) && $0.result == .succeeded
        }.map(\.targetID) == [String(assignment.id)])
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        #expect(restored.clock.date == studyDate)
        let restoredProgress = restored.makeProgressOverviewViewModel()
        await restoredProgress.load()
        await restoredProgress.refresh()
        let snapshot = try #require(restoredProgress.snapshot)
        #expect(restoredProgress.heatMapViewModel.calendar == calendar)
        #expect(snapshot.assignments == published.assignments)
        #expect(snapshot.activityByDay == published.activityByDay)
        #expect(snapshot.daysStudied == published.daysStudied)
        #expect(snapshot.periodSummaries == published.periodSummaries)
        #expect(snapshot.referenceDate == studyDate)
        #expect(snapshot.lastSyncDate == before.lastSyncDate)
        if isLesson {
            let lessons = restored.makeLessonsViewModel()
            await lessons.load()
            await lessons.loadLessonPicker()
            try #require(lessons.hasLoadedLessonPicker)
            #expect(lessons.lessonPickerError == nil)
            #expect(lessons.lessonPickerGroups.flatMap(\.items).map(\.assignmentID).contains(assignment.id) == false)
        } else {
            let reviews = restored.makeReviewsViewModel()
            await reviews.load()
            #expect(reviews.state == .ready)
            #expect(reviews.currentSubject?.id != subjectID)
            let attempt = try #require(reviews.attemptHistory.first { $0.assignmentID == assignment.id })
            #expect(attempt.timestamp == studyDate)
        }
        let restoredToday = restored.makeDashboardViewModel()
        await restoredToday.load()
        #expect(restoredToday.forecast?.availableLessonsCount == today.forecast?.availableLessonsCount)
        #expect(restoredToday.forecast?.availableReviewsCount == today.forecast?.availableReviewsCount)
        #expect(restoredToday.progress?.reviewsCompletedToday == today.progress?.reviewsCompletedToday)
        #expect(restoredToday.progress?.reviewsCompletedPreviousDay == 14)
        #expect(restored.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind) && $0.result == .succeeded
        }.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Direct review acceptance initializes cache admission without confirming its result")
    func firstDirectReviewSubmissionPreservesUnconfirmedReadableCache() async throws {
        let runID = "parallel-workload-first-direct-review-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        // No Progress, Dashboard, catalog, or mutation-journal read precedes this POST.
        let queue = try await repository.startReviewSession()
        let assignment = try #require(queue.first)
        let receipt = try await repository.submitReview(
            assignmentId: assignment.id,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        #expect(receipt.data.assignmentID == assignment.id)
        #expect(receipt.data.subjectID == assignment.subjectID)
        #expect(container.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission
        }.map(\.result) == [.succeeded])

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
            }
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            try #require(progress.state == .loaded)
            let snapshot = try #require(progress.snapshot)
            #expect(snapshot.assignments.first { $0.id == assignment.id }?.srsStage == 2)
            #expect(snapshot.srsCategories[.apprentice]?.total == 240)
            #expect(snapshot.periodSummaries[.allTime]?.completed == 32)
            let catalog = container.makeSubjectCatalogViewModel()
            await catalog.load(level: 1)
            #expect(catalog.state == .loaded)
            #expect(catalog.subjects.first { $0.id == assignment.subjectID }?.catalogState == .inReviews)
            let today = container.makeDashboardViewModel()
            await today.load()
            #expect(today.state == .loaded)
            #expect(today.forecast?.availableReviewsCount == 199)
            let remaining = try await container.makeFixtureReviewSessionRepository()
                .startReviewSession()
            #expect(remaining.map(\.id) == queue.filter { $0.id != assignment.id }.map(\.id))
            if reconstruction == 1 {
                #expect(container.isolation.snapshot().records.filter { $0.kind == .reviewSubmission }.isEmpty)
            }
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("A preserved pre-publication account fails closed without rewriting its legacy receipts")
    func preservedWorkloadLegacyAcceptanceCannotInventConfirmedCache() async throws {
        let runID = "parallel-workload-legacy-confirmation-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        // Compatibility setup deliberately contains server-side acceptance only,
        // before a confirmed projection has ever been written to this namespace.
        let completed = try JSONEncoder().encode(Set([10_000]))
        let starts = try JSONEncoder().encode([10_000: UITestDashboardFixture.now])
        defaults.set(completed, forKey: "LessonSession.completedAssignments")
        defaults.set(starts, forKey: "LessonSession.acceptedStarts.v1")
        let message = "This preserved fixture account predates confirmed cache publication. Its receipts cannot safely reconstruct the cache; use a new fixture namespace and retain this account for inspection."
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        #expect(progress.state == .failed(message))
        #expect(progress.snapshot == nil)
        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load(level: 1)
        #expect(catalog.state == .failed(message))
        #expect(catalog.subjects.isEmpty)
        let today = container.makeDashboardViewModel()
        await today.load()
        #expect(today.state == .failed(message))
        #expect(today.forecast == nil)
        #expect(defaults.data(forKey: "LessonSession.completedAssignments") == completed)
        #expect(defaults.data(forKey: "LessonSession.acceptedStarts.v1") == starts)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("The explicit single-radical workload probe finalizes outside the account projection")
    func workloadSingleRadicalProbeRetainsJournaledFinalization() async throws {
        let runID = "parallel-workload-single-radical-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(
            scenario: .highWorkload,
            runID: runID,
            extraArguments: ["-FixtureReviewSingleRadical"]
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let queue = try await repository.startReviewSession()
        let assignment = try #require(queue.first { $0.id == 51 && $0.subjectID == 151 })
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await repository.prepareReviewMutation(payload)
        let result = try await repository.submitReviewMutation(prepared)
        guard case .accepted(let accepted) = result else {
            Issue.record("The dedicated radical probe must accept its exact journaled payload.")
            return
        }
        let receipt = try #require(accepted.acceptedResult)
        #expect(receipt.isCoherent(with: payload))
        try await repository.finalizeAcceptedReviewMutation(accepted)
        let journal = try await repository.fetchReviewMutation(assignmentID: assignment.id)
        #expect(journal == nil)
        let remaining = try await repository.startReviewSession()
        #expect(remaining.contains { $0.id == assignment.id } == false)
        #expect(container.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission
        }.map(\.result) == [.succeeded])
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test(
        "Native workload subject detail reads the confirmed assignment after reconstruction",
        arguments: ["lesson", "review"]
    )
    func confirmedWorkloadSubjectDetailSharesAssignment(kind: String) async throws {
        let runID = "parallel-workload-detail-\(kind)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let isLesson = kind == "lesson"
        let subjectID = isLesson ? 8_000 : 1_000
        let assignmentID = isLesson ? 10_000 : 1_000
        let acceptedAt = UITestDashboardFixture.now
        let expectedStartedAt: Date
        if isLesson {
            expectedStartedAt = acceptedAt
        } else {
            expectedStartedAt = try #require(
                container.dashboardAssignments.first { $0.id == assignmentID }?.startedAt
            )
        }
        if isLesson {
            try await container.makeFixtureLessonSessionRepository()
                .completeLesson(assignmentID: assignmentID, startedAt: acceptedAt)
        } else {
            let repository = container.makeFixtureReviewSessionRepository()
            let payload = ReviewMutationPayload(
                assignmentID: assignmentID,
                subjectID: subjectID,
                subjectType: SubjectType.radical.rawValue,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                createdAt: acceptedAt
            )
            let prepared = try await repository.prepareReviewMutation(payload)
            let response = try await repository.submitReviewMutation(prepared)
            guard case .accepted(let accepted) = response else {
                Issue.record("The workload detail contract needs one accepted Review.")
                return
            }
            try await repository.finalizeAcceptedReviewMutation(accepted)
        }

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
            }
            let detail = container.makeSubjectDetailViewModel(subjectID: subjectID)
            await detail.load()
            try #require(detail.state == .loaded)
            #expect(detail.progressError == nil)
            #expect(detail.subject?.catalogState == .inReviews)
            let assignment = try #require(detail.assignment)
            #expect(assignment.id == assignmentID)
            #expect(assignment.subjectID == subjectID)
            #expect(assignment.subjectType == .radical)
            #expect(assignment.srsStage == (isLesson ? 1 : 3))
            #expect(assignment.startedAt == expectedStartedAt)
            #expect(assignment.passedAt == nil)
            #expect(assignment.burnedAt == nil)
            #expect(assignment.availableAt == nil)
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            let snapshot = try #require(progress.snapshot)
            #expect(snapshot.assignments.first { $0.id == assignmentID } == assignment)
            #expect(detail.lastSyncDate == snapshot.lastSyncDate)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Ordinary active account readers share the declared seed and freshness")
    func activeAccountReadersShareCanonicalSeedAndFreshness() async throws {
        let runID = "parallel-active-seed-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(runID: runID)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        try #require(progress.state == .loaded)
        let snapshot = try #require(progress.snapshot)
        let referenceIDs: Set<Int> = [201, 202, 203, 204, 301, 302, 303, 304,
            306, 307, 308, 309, 310, 311, 312, 313, 314, 315, 316, 317, 318, 319]
        let expectedSubjectIDs = Set(10...35).union([100, 101, 102]).union(referenceIDs)
        #expect(snapshot.subjects.count == 51)
        #expect(Set(snapshot.subjects.map(\.id)) == expectedSubjectIDs)
        #expect(snapshot.assignments.count == 29)
        #expect(Set(snapshot.assignments.map(\.id)) == Set(10...35).union([42, 43, 44]))
        #expect(Set(snapshot.assignments.map(\.subjectID)) == Set(10...35).union([100, 101, 102]))
        #expect(snapshot.currentLevel == 4)
        #expect(snapshot.srsCategories[.apprentice]?.total == 10)
        #expect(snapshot.srsCategories[.guru]?.total == 12)
        #expect(snapshot.srsCategories[.master]?.total == 3)
        #expect(snapshot.srsCategories[.enlightened]?.total == 1)
        #expect(snapshot.srsCategories[.burned]?.total == 0)
        #expect(snapshot.lastSyncDate == UITestDashboardFixture.now.addingTimeInterval(-300))

        let due = snapshot.assignments.filter { (10...21).contains($0.id) }.sorted { $0.id < $1.id }
        #expect(due.map { [$0.id, $0.subjectID] } == (10...21).map { [$0, $0] })
        #expect(due.map(\.srsStage) == [2, 2, 2, 2, 5, 5, 5, 5, 5, 5, 5, 5])
        #expect(due.allSatisfy { $0.subjectType == .kanji && $0.availableAt == UITestDashboardFixture.now })
        let lessons = snapshot.assignments.filter { (42...44).contains($0.id) }.sorted { $0.id < $1.id }
        #expect(lessons.map { [$0.id, $0.subjectID] } == [[42, 100], [43, 101], [44, 102]])
        #expect(lessons.allSatisfy { $0.srsStage == 0 && $0.startedAt == nil && $0.availableAt == nil })
        let futureStages = [3, 4, 6, 5, 6, 2, 7, 8, 1, 4, 6, 7, 3, 7]
        let futureOffsets: [TimeInterval] = [3_600, 3_600, 3_600, 10_800, 10_800,
            21_600, 21_600, 21_600, 172_800, 172_800, 172_800, 172_800, 345_600, 345_600]
        let future = snapshot.assignments.filter { (22...35).contains($0.id) }.sorted { $0.id < $1.id }
        #expect(future.map(\.subjectID) == Array(22...35))
        #expect(future.map(\.srsStage) == futureStages)
        #expect(future.allSatisfy { $0.subjectType == .radical })
        #expect(future.map(\.availableAt) == futureOffsets.map { UITestDashboardFixture.now.addingTimeInterval($0) })
        let lessonQueue = try await container.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
        #expect(lessonQueue.map { [$0.assignmentID, $0.subject.id] } == [[42, 100], [43, 101], [44, 102]])
        let reviewQueue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        #expect(reviewQueue.map { [$0.id, $0.subjectID] } == (10...21).map { [$0, $0] })

        let catalog = container.makeSubjectCatalogViewModel()
        var catalogIDs: Set<Int> = []
        for level in Set(snapshot.subjects.map(\.level)).sorted() {
            await catalog.load(level: level)
            try #require(catalog.state == .loaded)
            catalogIDs.formUnion(catalog.subjects.map(\.id))
            #expect(catalog.lastSyncDate == snapshot.lastSyncDate)
        }
        #expect(catalogIDs == expectedSubjectIDs)
        for assignment in snapshot.assignments {
            let detail = container.makeSubjectDetailViewModel(subjectID: assignment.subjectID)
            await detail.load()
            try #require(detail.state == .loaded)
            #expect(detail.assignment == assignment)
            #expect(detail.subject?.object == assignment.subjectType.rawValue)
            #expect(detail.subject?.catalogState == (assignment.srsStage == 0 ? .inLessons : .inReviews))
            #expect(detail.lastSyncDate == snapshot.lastSyncDate)
        }
        let today = container.makeDashboardViewModel()
        await today.load()
        try #require(today.state == .loaded)
        #expect(today.forecast?.availableLessonsCount == 3)
        #expect(today.forecast?.availableReviewsCount == 12)
        #expect(today.progress?.currentLevel == 4)
        #expect(today.progress?.srsStageCounts == SRSStageCounts(
            apprentice: 10, guru: 12, master: 3, enlightened: 1, burned: 0
        ))
        await progress.refresh()
        let refreshed = try #require(progress.snapshot)
        #expect(refreshed.assignments == snapshot.assignments)
        #expect(refreshed.activityByDay == snapshot.activityByDay)
        #expect(refreshed.lastSyncDate == snapshot.lastSyncDate)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Ordinary active lesson and review confirmations update every reader and survive replay")
    func activeAccountConfirmedStudyTransitionsShareReadersAndRestoration() async throws {
        let runID = "parallel-active-confirmed-study-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var container = makeFixtureContainer(runID: runID)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        let before = try #require(progress.snapshot)
        let originalReview = try #require(before.assignments.first { $0.id == 10 })
        let originalReviewStartedAt = try #require(originalReview.startedAt)
        let future = before.assignments.filter { (22...35).contains($0.id) }.sorted { $0.id < $1.id }
        try #require(future.count == 14)
        let acceptedAt = UITestDashboardFixture.now
        let day = progress.heatMapViewModel.calendar.startOfDay(for: acceptedAt)
        let originalReviews = before.activityByDay[day]?.reviews ?? 0
        let originalLessons = before.activityByDay[day]?.lessons ?? 0
        let payload = ReviewMutationPayload(
            assignmentID: 10, subjectID: 10, subjectType: SubjectType.kanji.rawValue,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: acceptedAt
        )
        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                container = makeFixtureContainer(runID: runID)
            }
            try await container.makeFixtureLessonSessionRepository()
                .completeLesson(assignmentID: 42, startedAt: acceptedAt)
            let reviewRepository = container.makeFixtureReviewSessionRepository()
            let prepared = try await reviewRepository.prepareReviewMutation(payload)
            let result = try await reviewRepository.submitReviewMutation(prepared)
            guard case .accepted(let accepted) = result else {
                Issue.record("The active account must accept or deduplicate its exact Review payload.")
                return
            }
            let receipt = try #require(accepted.acceptedResult)
            #expect(receipt.isCoherent(with: payload))
            #expect(receipt.review.data.endingSRSStage == 3)
            try await reviewRepository.finalizeAcceptedReviewMutation(accepted)
            let reader = container.makeProgressOverviewViewModel()
            await reader.load()
            let snapshot = try #require(reader.snapshot)
            #expect(snapshot.assignments.count == 29)
            #expect(snapshot.currentLevel == 4)
            #expect(snapshot.assignments.filter { (22...35).contains($0.id) }
                .sorted { $0.id < $1.id } == future)
            #expect(snapshot.activityByDay[day]?.reviews == originalReviews + 1)
            #expect(snapshot.activityByDay[day]?.lessons == originalLessons + 1)
            #expect(snapshot.lastSyncDate == before.lastSyncDate)
            #expect(snapshot.srsCategories[.apprentice]?.total == 11)
            #expect(snapshot.srsCategories[.guru]?.total == 12)
            #expect(snapshot.srsCategories[.master]?.total == 3)
            #expect(snapshot.srsCategories[.enlightened]?.total == 1)
            #expect(snapshot.srsCategories[.burned]?.total == 0)
            for (subjectID, assignmentID, stage) in [(100, 42, 1), (10, 10, 3)] {
                let detail = container.makeSubjectDetailViewModel(subjectID: subjectID)
                await detail.load()
                try #require(detail.state == .loaded)
                let assignment = try #require(detail.assignment)
                #expect(assignment.id == assignmentID)
                #expect(assignment.srsStage == stage)
                #expect(assignment.availableAt == nil)
                #expect(assignment.passedAt == nil)
                #expect(assignment.startedAt == (subjectID == 100 ? acceptedAt : originalReviewStartedAt))
                #expect(detail.subject?.catalogState == .inReviews)
                #expect(snapshot.assignments.first { $0.id == assignmentID } == assignment)
                #expect(detail.lastSyncDate == before.lastSyncDate)
            }
            let catalog = container.makeSubjectCatalogViewModel()
            await catalog.load(level: 1)
            try #require(catalog.state == .loaded)
            let studiedSubjects = catalog.subjects.filter { [100, 10].contains($0.id) }
            #expect(Set(studiedSubjects.map(\.id)) == [100, 10])
            #expect(studiedSubjects.allSatisfy { $0.catalogState == .inReviews })
            #expect(catalog.lastSyncDate == before.lastSyncDate)
            let today = container.makeDashboardViewModel()
            await today.load()
            #expect(today.forecast?.availableLessonsCount == 2)
            #expect(today.forecast?.availableReviewsCount == 11)
            #expect(today.progress?.currentLevel == 4)
            #expect(today.progress?.srsStageCounts == SRSStageCounts(
                apprentice: 11, guru: 12, master: 3, enlightened: 1, burned: 0
            ))
            await reader.refresh()
            let refreshed = try #require(reader.snapshot)
            #expect(refreshed.assignments == snapshot.assignments)
            #expect(refreshed.activityByDay == snapshot.activityByDay)
            #expect(refreshed.lastSyncDate == before.lastSyncDate)
            #expect(container.isolation.snapshot().records.filter {
                [.lessonCompletion, .reviewSubmission].contains($0.kind) && $0.result == .succeeded
            }.count == (reconstruction == 0 ? 2 : 0))
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("The priority-zero selector uses the same Guru stages in Today and Reviews")
    func activeAccountPriorityZeroSelectorKeepsReviewStagesCoherent() async throws {
        let runID = "parallel-account-priority-zero-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: ["-FixtureDashboardPriorityReviewsZero"]
        )
        let queue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        let due = container.dashboardAssignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= container.clock.date } == true
        }
        try #require(queue.count == 12)
        #expect(queue.allSatisfy { $0.srsStage == 5 })
        #expect(
            queue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID, $0.srsStage] }
                == due.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID, $0.srsStage] }
        )
        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        try #require(dashboard.state == .loaded)
        #expect(dashboard.availablePriorityReviewsCount == 0)
        #expect(dashboard.forecast?.availableReviewsCount == queue.count)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Identity-less legacy progress resolves only for an unambiguous single review")
    func legacyPendingReviewRequiresUnambiguousFixtureIdentity() async throws {
        let runID = "parallel-account-legacy-pending-\(UUID().uuidString)"
        let probeRunID = "parallel-account-legacy-probe-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: probeRunID)
        }
        // This is the historical ReviewSession.pending wire shape; optional
        // identity fields were absent before queues contained several subjects.
        let legacyData = try JSONSerialization.data(withJSONObject: [
            "meaningCompleted": true,
            "readingCompleted": false,
            "incorrectMeaningAnswers": 1,
            "incorrectReadingAnswers": 0,
            "updatedAt": UITestDashboardFixture.now.timeIntervalSinceReferenceDate
        ])
        for namespace in [runID, probeRunID] {
            let defaults = try #require(UserDefaults(
                suiteName: "WaniKani.Fixtures.Account.\(namespace)"
            ))
            defaults.set(legacyData, forKey: "ReviewSession.pending")
        }

        let account = makeFixtureContainer(runID: runID)
        do {
            _ = try await account.makeFixtureReviewSessionRepository().fetchPendingReviews()
            Issue.record("An identity-less legacy row must not attach to an arbitrary account review.")
        } catch let error as LocalizedError {
            #expect(error.errorDescription
                == "The fixture Review recovery journal did not match its durable seed.")
        } catch {
            Issue.record("Expected the fixture recovery identity guard, received: \(error)")
        }

        let probe = makeFixtureContainer(
            runID: probeRunID,
            extraArguments: ["-FixtureReviewSingleRadical"]
        )
        let pending = try await probe.makeFixtureReviewSessionRepository().fetchPendingReviews()
        try #require(pending.count == 1)
        let restored = try #require(pending.first)
        #expect(restored.assignmentID == 51)
        #expect(restored.subjectID == 151)
        #expect(restored.meaningCompleted)
        #expect(restored.readingCompleted == false)
        #expect(restored.incorrectMeaningAnswers == 1)
        #expect(restored.updatedAt == UITestDashboardFixture.now)
        #expect(account.isolation.snapshot().records.isEmpty)
        #expect(probe.isolation.snapshot().records.isEmpty)
        #expect(account.isolation.snapshot().externalRequests.isEmpty)
        #expect(probe.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("A later active review resolves and submits its own subject identity")
    func activeAccountLaterReviewPreservesSubjectIdentity() async throws {
        let runID = "parallel-account-review-identity-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let queue = try await repository.startReviewSession()
        try #require(queue.count == 12)
        let first = try #require(queue.first)
        let later = try #require(queue.last)
        try #require(later.subjectID != first.subjectID)

        let subject = try #require(try await repository.fetchSubjectDetail(id: later.subjectID))
        #expect(subject.id == later.subjectID)
        #expect(subject.object == later.subjectType.rawValue)
        let details = try await repository.fetchSubjectDetails(
            ids: [later.subjectID, first.subjectID]
        )
        #expect(details.map(\.id).sorted() == [first.subjectID, later.subjectID].sorted())

        let response = try await repository.submitReview(
            assignmentId: later.id,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0
        )
        #expect(response.data.assignmentID == later.id)
        #expect(response.data.subjectID == later.subjectID)
        #expect(response.data.incorrectMeaningAnswers == 1)
        #expect(response.data.incorrectReadingAnswers == 0)
        let remaining = try await repository.startReviewSession()
        #expect(
            remaining.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == queue.filter { $0.id != later.id }
                    .sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        let snapshot = container.isolation.snapshot()
        #expect(snapshot.records.map(\.targetID) == [String(later.id)])
        #expect(snapshot.externalRequests.isEmpty)
    }

    @Test("An unknown active review assignment cannot record or persist acceptance")
    func activeAccountRejectsUnknownReviewAssignmentWithoutMutation() async throws {
        let runID = "parallel-account-unknown-review-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = makeFixtureContainer(runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let queue = try await repository.startReviewSession()
        let unknownID = try #require(queue.map(\.id).max()) + 1_000
        let recordsBefore = container.isolation.snapshot().records

        await #expect(throws: FixtureMutationContractError.unsupportedAssignment(unknownID)) {
            _ = try await repository.submitReview(
                assignmentId: unknownID,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        }

        #expect(container.isolation.snapshot().records == recordsBefore)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(runID: runID)
        let restoredRepository = relaunched.makeFixtureReviewSessionRepository()
        let restoredQueue = try await restoredRepository.startReviewSession()
        #expect(
            restoredQueue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
                == queue.sorted { $0.id < $1.id }.map { [$0.id, $0.subjectID] }
        )
        await #expect(throws: FixtureMutationContractError.unsupportedAssignment(unknownID)) {
            _ = try await restoredRepository.submitReview(
                assignmentId: unknownID,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        }
        #expect(relaunched.isolation.snapshot().records.isEmpty)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test(
        "Every root fixture scenario resolves only hermetic feature dependencies",
        arguments: FixtureAccountScenario.allCases
    )
    func everyScenarioConstructsHermeticRootFactories(
        scenario: FixtureAccountScenario
    ) async throws {
        let runID = "wave23-\(scenario.rawValue)-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }

        var productionRuntimeBuildCount = 0
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: scenario),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                )
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let isolation = try #require(runtime.fixtureIsolation)

        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.isFixture)
        #expect(runtime.authentication.apiToken == "fixture-account-token")
        let themeDefaults = try #require(
            UserDefaults(suiteName: "WaniKani.Fixtures.Theme.\(runID)")
        )
        runtime.themeController.themeMode = .dark
        #expect(themeDefaults.integer(forKey: "fixtureThemeMode") == ThemeMode.dark.rawValue)
        #expect(container.runtimeDependencyMode == .fixture(runID: runID))
        #expect(container.fixtureScenario == scenario)
        #expect(container.fixtureRunID == runID)
        #expect(((container as Any) is AppContainer) == false)
        #expect(
            ((runtime.pendingAuthenticationIntentStore as Any)
                is UserDefaultsPendingAuthIntentStore) == false,
            "Fixture roots must not instantiate the production pending-auth persistence type."
        )

        var constructed: Set<RootFactoryID> = []
        let dashboard = container.makeDashboardViewModel()
        constructed.insert(.dashboard)
        let reviews = container.makeReviewsViewModel()
        constructed.insert(.reviews)
        let lessons = container.makeLessonsViewModel()
        constructed.insert(.lessons)
        let replaySubjects = Array(container.browserSubjects.prefix(2))
        let replaySubjectIDs = replaySubjects.map(\.id)
        if let firstReplaySubjectID = replaySubjectIDs.first {
            container.saveLessonContentReplayPosition(
                subjectID: firstReplaySubjectID,
                orderedSubjectIDs: replaySubjectIDs
            )
            #expect(
                container.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: replaySubjectIDs
                ) == firstReplaySubjectID
            )
        }
        let lessonContentReplay = container.makeLessonContentReplayViewModel(
            request: LessonContentReplayRequest(
                orderedSubjectIDs: replaySubjectIDs,
                subjects: replaySubjects,
                restoredSubjectID: container.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: replaySubjectIDs
                )
            )
        )
        constructed.insert(.lessonContentReplay)
        let progress = container.makeProgressOverviewViewModel()
        constructed.insert(.progress)
        let settings = container.makeSettingsHubViewModel()
        constructed.insert(.settings)
        #expect(settings.usesFixtureIsolatedPersistence)
        #expect(
            settings.accessInformation?.state
                == ((scenario == .newUser || scenario == .newUserFirstLessons) ? .free : .activePremium)
        )
        let extraStudy = container.makeExtraStudyViewModel()
        constructed.insert(.extraStudy)
        let subjectCatalog = container.makeSubjectCatalogViewModel()
        constructed.insert(.subjectCatalog)
        let subjectSearch = container.makeSubjectSearchViewModel()
        constructed.insert(.subjectSearch)
        let subjectDetail = container.makeSubjectDetailViewModel(subjectID: 301)
        constructed.insert(.subjectDetail)
        let subjectNavigationCoordinator = runtime.subjectNavigationCoordinator
        constructed.insert(.subjectNavigationCoordinator)
        let subjectNavigationCandidates = runtime.subjectNavigationCandidates()
        constructed.insert(.subjectNavigationCandidates)
        let subjectNavigationScope = try #require(runtime.subjectNavigationAccountScope())
        _ = try #require(
            subjectNavigationCoordinator.activate(accountScope: subjectNavigationScope)
        )
        subjectNavigationCoordinator.receive(.search(query: "room"))
        #expect(subjectNavigationCoordinator.state?.root == .search(query: "room"))
        let expectedSubjectNavigationCandidates = container.browserSubjects.compactMap {
            SubjectNavigationCandidate(id: $0.id, object: $0.object, slug: $0.slug)
        }
        #expect(subjectNavigationCandidates == expectedSubjectNavigationCandidates)
        #expect(isolation.snapshot().externalRequests.isEmpty)

        let communityRepository = container.makeCommunityRepository()
        constructed.insert(.communityRepository)
        #expect(communityRepository is FixtureCommunityRepository)
        let filteringCommunityRepository = try #require(
            communityRepository as? any CommunityTopicFilteringRepositoryProtocol
        )
        #expect(((communityRepository as Any) is CommunityRepository) == false)

        if scenario == .communityLoaded {
            let allPosts = try await filteringCommunityRepository.fetchTopic(
                id: CommunityParityFixturePayloads.topicID,
                filter: .all
            )
            let topReplies = try await filteringCommunityRepository.fetchTopic(
                id: CommunityParityFixturePayloads.topicID,
                filter: .topReplies
            )
            #expect(allPosts.posts.map(\.postNumber) == [1, 2, 3, 4, 5, 6])
            #expect(topReplies.posts.map(\.postNumber) == [1, 5, 3])
            #expect(allPosts.relatedTopics.map(\.viewCount) == [382, 0, nil, -3, 12_700, 1_500, 1_300])
            #expect(topReplies.relatedTopics == allPosts.relatedTopics)
            #expect(isolation.snapshot().externalRequests.isEmpty)
        }

        let communityViewModel = container.makeCommunityViewModel()
        constructed.insert(.communityViewModel)
        let communitySessionViewModel = container.makeCommunitySessionViewModel()
        constructed.insert(.communitySessionViewModel)
        await communitySessionViewModel.load()
        let communitySessionOperations = await container.communityAuthSessionRecorder
            .recordedOperations()
        #expect(communitySessionOperations == [.load])
        #expect(isolation.snapshot().externalRequests.isEmpty)

        let beforeCommunityBoundaries = isolation.snapshot()
        container.handleCommunityAuthorizationBoundary(.minimumNativeParity)
        constructed.insert(.communityAuthorizationBoundary)
        container.handleCommunityRevocationBoundary(.revokeEverywhere)
        constructed.insert(.communityRevocationBoundary)
        let afterCommunityBoundaries = isolation.snapshot()
        #expect(
            afterCommunityBoundaries.externalRequests
                == beforeCommunityBoundaries.externalRequests
        )
        #expect(afterCommunityBoundaries.records == beforeCommunityBoundaries.records)
        #expect(
            Array(afterCommunityBoundaries.events.prefix(beforeCommunityBoundaries.events.count))
                == beforeCommunityBoundaries.events
        )
        #expect(
            Array(
                afterCommunityBoundaries.events.dropFirst(
                    beforeCommunityBoundaries.events.count
                )
            )
                == [
                    FixtureIsolationEvent(
                        kind: .communityAuthorizationBoundaryDenied,
                        resource: "community.wanikani.com:read,write"
                    ),
                    FixtureIsolationEvent(
                        kind: .communityRevocationBoundaryDenied,
                        resource: "POST community.wanikani.com/user-api-key/revoke"
                    )
                ]
        )
        let presentation = container.makeReviewPresentationDependencies()
        constructed.insert(.reviewPresentation)
        #expect(presentation.enrichmentProvider is FixtureLinguisticEnrichmentProvider)
        #expect(
            ((presentation.enrichmentProvider as Any) is LinguisticEnrichmentManager) == false
        )

        let audio = container.makeAudioPlaybackService()
        constructed.insert(.audioPlayback)
        let localAudioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wave23-fixture-audio.wav")

        let externalClient = container.makeExternalEffectsNetworkClient()
        constructed.insert(.externalNetworkClient)
        #expect(externalClient is DenyAllFixtureNetworkClient)
        #expect(((externalClient as Any) is URLSessionNetworkClient) == false)

        #expect(constructed == Set(RootFactoryID.allCases))
        #expect(isolation.snapshot().externalRequests.isEmpty)

        // The complete catalog above certifies construction for every scenario. One
        // deterministic active-account parameter also drives every factory through
        // a real local behavior without multiplying an already focused gate by 27.
        if scenario == .activeMidLevel {
            await dashboard.load()
            #expect(dashboard.state == .loaded)
            #expect(dashboard.forecast != nil)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await reviews.prefetchIfNeeded()
            #expect(reviews.state == .ready)
            #expect(reviews.prompt != nil)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await lessons.prefetchIfNeeded()
            #expect(lessons.state == .studying)
            #expect(lessons.currentSubject != nil)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            let audioWriter = FixtureSilentAudioAssetWriter()
            let replayAudioURLs = container.lessonQueue
                .first { $0.subject.id == 102 }?
                .subject.pronunciationAudios
                .compactMap { URL(string: $0.url) }
                ?? []
            #expect(replayAudioURLs.count == 2)
            #expect(replayAudioURLs.allSatisfy(audioWriter.validatesCanonicalAsset))

            await lessonContentReplay.load()
            #expect(lessonContentReplay.isContentReplay)
            #expect(lessonContentReplay.state == .studying)
            #expect(lessonContentReplay.currentSubject?.id == replaySubjectIDs.first)
            if replaySubjectIDs.count > 1 {
                await lessonContentReplay.showNextStudySubject()
                #expect(lessonContentReplay.currentSubject?.id == replaySubjectIDs[1])
            }
            lessonContentReplay.finishContentReplay()
            container.saveLessonContentReplayPosition(
                subjectID: nil,
                orderedSubjectIDs: replaySubjectIDs
            )
            #expect(
                container.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: replaySubjectIDs
                ) == nil
            )
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await progress.load()
            #expect(progress.state == .loaded)
            #expect(progress.snapshot != nil)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await settings.load()
            #expect(settings.isLoaded)
            #expect(settings.lessonBatchSize == 5)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await extraStudy.load(now: UITestDashboardFixture.now)
            #expect(extraStudy.state == .loaded)
            // The canonical active account has recent mistakes 10, 18, and 26.
            // FixtureExtraStudyAccountTests also verifies their identities and local-only practice.
            #expect(extraStudy.count(for: .recentMistakes) == 3)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await subjectCatalog.load()
            #expect(subjectCatalog.state == .loaded)
            #expect(subjectCatalog.visibleSubjects.isEmpty == false)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await subjectSearch.searchImmediately(query: "room")
            #expect(subjectSearch.state == .loaded)
            #expect(subjectSearch.results.isEmpty == false)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await subjectDetail.load()
            #expect(subjectDetail.state == .loaded)
            #expect(subjectDetail.subject?.id == 301)
            await subjectDetail.saveStudyMaterial(
                meaningNote: "  Fixture-only room note.  ",
                readingNote: "   ",
                meaningSynonyms: ["Chamber", " chamber ", "Suite"]
            )
            guard case .succeeded(let studyMaterialAttempt) =
                subjectDetail.studyMaterialMutationState else {
                Issue.record("The root fixture must use the journaled Study Material writer.")
                return
            }
            #expect(studyMaterialAttempt.payload.meaningNote == "Fixture-only room note.")
            #expect(studyMaterialAttempt.payload.readingNote == nil)
            #expect(studyMaterialAttempt.payload.meaningSynonyms == ["Chamber", "Suite"])
            #expect(
                isolation.snapshot().records.contains {
                    $0.kind == .studyMaterialUpdate &&
                        $0.payload["operationID"] == studyMaterialAttempt.id
                }
            )
            #expect(isolation.snapshot().externalRequests.isEmpty)

            let categories = try await communityRepository.fetchCategories()
            #expect(categories.map(\.name) == ["Japanese Language", "Study Logs", "Book Clubs"])
            #expect(isolation.snapshot().externalRequests.isEmpty)

            await communityViewModel.load()
            #expect(communityViewModel.state == .loaded(categoryCount: 3, topicCount: 10))
            #expect(communityViewModel.visibleTopics.count == 10)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            let enrichmentSubject = try #require(progress.snapshot?.subjects.first)
            let enrichment = await presentation.enrichmentProvider.enrich(
                subject: enrichmentSubject
            )
            #expect(enrichment.pitchPatterns.isEmpty)
            #expect(enrichment.strokeOrderSVG == nil)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            // The local file invocation exercises audio without any URL loading.
            audio.play(url: localAudioURL)
            #expect(audio.isPlaying)
            #expect(audio.currentURL == localAudioURL)
            audio.stop()
            #expect(audio.isPlaying == false)
            #expect(isolation.snapshot().externalRequests.isEmpty)

            // The external-effects boundary is exercised by resolving and inspecting
            // it. Calling request() here would intentionally create a blocked-request
            // audit entry and would no longer prove feature exercise emitted zero.
            #expect(externalClient is DenyAllFixtureNetworkClient)
            #expect(isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("The root fixture transport rejects and records unexpected outbound requests")
    func rootFixtureTransportFailsClosedAtTheFactoryBoundary() async throws {
        let runID = "wave80-root-transport-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        var productionRuntimeBuildCount = 0
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                preconditionFailure("Fixture arguments must never construct production.")
            }
        )
        let isolation = try #require(runtime.fixtureIsolation)
        let client = runtime.makeExternalEffectsNetworkClient()
        let endpoint = Endpoint(path: "/fixture-isolation-probe", method: .post)

        do {
            let _: ResourceEnvelope<User> = try await client.request(endpoint)
            Issue.record("The root fixture transport unexpectedly allowed an outbound request.")
        } catch NetworkError.requestBlockedByPolicy {
            #expect(productionRuntimeBuildCount == 0)
            #expect(runtime.isFixture)
            #expect(
                isolation.snapshot().externalRequests == [
                    "POST /fixture-isolation-probe"
                ]
            )
        } catch {
            Issue.record("The root fixture transport returned the wrong error: \(error)")
        }
    }

    @Test(
        "Settings entitlement fixtures expose every honest source state without transport",
        arguments: [
            SettingsEntitlementCase(selector: "free", expectedState: .free),
            SettingsEntitlementCase(selector: "premium", expectedState: .activePremium),
            SettingsEntitlementCase(selector: "stale", expectedState: .stale),
            SettingsEntitlementCase(selector: "unavailable", expectedState: .unavailable),
            SettingsEntitlementCase(selector: "absent", expectedState: nil)
        ]
    )
    func settingsEntitlementFixturesStayHermetic(testCase: SettingsEntitlementCase) {
        let runID = "wave43-settings-entitlement-\(testCase.selector)-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: ["-FixtureSettingsEntitlement", testCase.selector]
        )

        let settings = container.makeSettingsHubViewModel()

        #expect(settings.usesFixtureIsolatedPersistence)
        #expect(settings.accessInformation?.state == testCase.expectedState)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Settings entitlement fixture arguments reject missing, duplicate, and unknown values")
    func settingsEntitlementFixtureArgumentsFailClosed() {
        #expect(throws: FixtureSettingsEntitlementArgumentError.missingValue) {
            try FixtureSettingsEntitlementResolver.resolve(
                arguments: ["-FixtureSettingsEntitlement"],
                scenario: .activeMidLevel
            )
        }
        #expect(throws: FixtureSettingsEntitlementArgumentError.missingValue) {
            try FixtureSettingsEntitlementResolver.resolve(
                arguments: ["-FixtureSettingsEntitlement", "-FixtureAccountScenario"],
                scenario: .activeMidLevel
            )
        }
        #expect(throws: FixtureSettingsEntitlementArgumentError.duplicateSelector) {
            try FixtureSettingsEntitlementResolver.resolve(
                arguments: [
                    "-FixtureSettingsEntitlement", "free",
                    "-FixtureSettingsEntitlement", "premium"
                ],
                scenario: .activeMidLevel
            )
        }
        #expect(throws: FixtureSettingsEntitlementArgumentError.unsupportedValue("enterprise")) {
            try FixtureSettingsEntitlementResolver.resolve(
                arguments: ["-FixtureSettingsEntitlement", "enterprise"],
                scenario: .activeMidLevel
            )
        }
    }

    @Test("Fixture account state remains isolated by run identifier")
    func accountAndRunStateDoNotLeak() async throws {
        let firstRunID = "wave23-account-a-\(UUID().uuidString)"
        let secondRunID = "wave23-account-b-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: firstRunID)
            RootAppRuntime.disposeFixtureState(runID: secondRunID)
        }

        let first = makeFixtureContainer(runID: firstRunID)
        let second = makeFixtureContainer(runID: secondRunID)
        let firstSettings = first.makeSettingsHubViewModel()
        let secondSettings = second.makeSettingsHubViewModel()

        await firstSettings.load()
        await firstSettings.setLessonBatchSize(9)
        await secondSettings.load()

        #expect(firstSettings.lessonBatchSize == 9)
        #expect(secondSettings.lessonBatchSize == 5)
        #expect(first.runtimeDependencyMode == .fixture(runID: firstRunID))
        #expect(second.runtimeDependencyMode == .fixture(runID: secondRunID))
        #expect(first.isolation.snapshot().externalRequests.isEmpty)
        #expect(second.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: firstRunID)
        let relaunchedFirst = makeFixtureContainer(runID: firstRunID)
        let relaunchedSettings = relaunchedFirst.makeSettingsHubViewModel()
        await relaunchedSettings.load()
        #expect(relaunchedSettings.lessonBatchSize == 9)
        #expect(relaunchedFirst.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Fixture token replacement clears account-scoped state without production dependencies")
    func test_fixtureTokenReplacement_clearsAccountScopedStateHermetically() async throws {
        let runID = "wave44-account-replacement-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        var productionRuntimeBuildCount = 0
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                preconditionFailure(
                    "Fixture token replacement must never construct production dependencies."
                )
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let originalSettings = container.makeSettingsHubViewModel()
        await originalSettings.load()
        await originalSettings.setLessonBatchSize(9)

        let persistedSettings = container.makeSettingsHubViewModel()
        await persistedSettings.load()
        #expect(persistedSettings.lessonBatchSize == 9)

        let loginResult = runtime.authentication.login(apiKey: "fixture-replacement-token")
        guard case .authenticated(accountChanged: true) = loginResult else {
            Issue.record("Replacing the fixture token must report an account change.")
            return
        }

        let replacementSettings = container.makeSettingsHubViewModel()
        await replacementSettings.load()
        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.isFixture)
        #expect(runtime.authentication.accountRevision == 1)
        #expect(replacementSettings.usesFixtureIsolatedPersistence)
        #expect(replacementSettings.lessonBatchSize == 5)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("A held successful Settings completion cannot restore a replaced fixture account")
    func test_fixtureTokenReplacement_rejectsHeldSettingsSaveSuccess() async throws {
        try await assertHeldSettingsSaveCannotCrossAccountReplacement(failsAfterHold: false)
    }

    @Test("A held Settings storage failure stays with the replaced fixture account")
    func test_fixtureTokenReplacement_isolatesHeldSettingsSaveFailure() async throws {
        try await assertHeldSettingsSaveCannotCrossAccountReplacement(failsAfterHold: true)
    }

    private func assertHeldSettingsSaveCannotCrossAccountReplacement(
        failsAfterHold: Bool
    ) async throws {
        let runID = "s03-held-settings-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        var productionRuntimeBuildCount = 0
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel) + [
                "-FixtureManualLoadingControl",
                failsAfterHold
                    ? "-FixtureSettingsSaveFailureAfterHold" : "-FixtureSettingsSaveHold"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                preconditionFailure("Held fixture saves must never build production dependencies.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let gate = try #require(container.settingsSaveGate)
        // This runtime-owned release handle survives the .id(accountRevision)
        // root replacement; it must not be obtained from the new Settings VM.
        let controller = try #require(runtime.fixtureManualLoadingController)
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let original = try await makeRetiredSettingsModel(container: container)
        let oldAccess = original.accessInformation
        let oldFreshness = original.syncFreshnessPresentation
        let saveTask = Task { await original.setLessonBatchSize(9) }
        await gate.waitUntilHeld()
        #expect(original.hasUnsavedPreference)
        #expect(original.activeSaveFamily == .lessonBatchSize)
        #expect(defaults.object(forKey: "StudySettings.initialized") == nil)

        let loginResult = runtime.authentication.login(apiKey: "fixture-replacement-token")
        #expect(loginResult == .authenticated(accountChanged: true))
        #expect(runtime.authentication.accountRevision == 1)
        #expect(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("StudySettings.") } == false)

        // Construct/load B from the same container while A is actually suspended.
        let replacement = await makeReplacementSettingsModel(container: container)
        let replacementAccess = replacement.accessInformation
        let replacementFreshness = replacement.syncFreshnessPresentation
        assertReplacementSettingsSources(
            container: container, replacement: replacement, oldAccess: oldAccess, oldFreshness: oldFreshness
        )

        await controller.releaseHeldLoads()
        await saveTask.value
        // Successful transport completion still cannot commit a retired generation.
        #expect(original.saveFailure == (failsAfterHold ? .storageUnavailable : .unknown))
        await assertReplacementSettingsUnchanged(
            container: container, replacement: replacement,
            expectedAccess: replacementAccess, expectedFreshness: replacementFreshness
        )
        #expect(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("StudySettings.") } == false)
        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    private func makeReplacementSettingsModel(
        container: UITestDashboardAppContainer
    ) async -> SettingsHubViewModel {
        let replacement = container.makeSettingsHubViewModel()
        await replacement.load()
        #expect(replacement.isLoaded)
        #expect(replacement.usesFixtureIsolatedPersistence)
        #expect(replacement.lessonBatchSize == 5)
        #expect(replacement.saveState == .idle)
        #expect(replacement.saveFailure == nil)
        #expect(replacement.preferenceControlsDisabled == false)
        return replacement
    }

    private func makeRetiredSettingsModel(
        container: UITestDashboardAppContainer
    ) async throws -> SettingsHubViewModel {
        let original = container.makeSettingsHubViewModel()
        await original.load()
        try #require(original.isLoaded)
        #expect(original.usesFixtureIsolatedPersistence)
        // Distinct old presentation sources make accidental VM reuse observable.
        original.updateEntitlementSourceState(.stale)
        original.updateSyncFreshnessSourceState(.failedLastAttempt(
            context: SettingsSyncAccountContext(namespace: "retired-fixture-context", dataScope: .coreAccountData),
            failure: .offline,
            retainedData: .none
        ))
        return original
    }

    private func assertReplacementSettingsSources(
        container: UITestDashboardAppContainer, replacement: SettingsHubViewModel,
        oldAccess: WaniKaniAccessInformation?, oldFreshness: SettingsSyncFreshnessPresentation?
    ) {
        #expect(replacement.accessInformation == container.currentSettingsEntitlementSourceState().map {
            WaniKaniEntitlementAccessPolicy.resolve($0)
        })
        #expect(replacement.accessInformation != oldAccess)
        #expect(replacement.syncFreshnessPresentation?.accountNamespace == container.subjectNavigationAccountScope())
        #expect(replacement.syncFreshnessPresentation?.state == .fresh)
        #expect(replacement.syncFreshnessPresentation != oldFreshness)

    }

    private func assertReplacementSettingsUnchanged(
        container: UITestDashboardAppContainer, replacement: SettingsHubViewModel,
        expectedAccess: WaniKaniAccessInformation?, expectedFreshness: SettingsSyncFreshnessPresentation?
    ) async {
        #expect(replacement.lessonBatchSize == 5)
        #expect(replacement.saveState == .idle)
        #expect(replacement.saveFailure == nil)
        #expect(replacement.activeSaveFamily == nil)
        #expect(replacement.hasUnsavedPreference == false)
        #expect(replacement.preferenceControlsDisabled == false)
        #expect(replacement.accessInformation == expectedAccess)
        #expect(replacement.syncFreshnessPresentation == expectedFreshness)

        let freshReader = container.makeSettingsHubViewModel()
        await freshReader.load()
        #expect(freshReader.lessonBatchSize == 5)
        #expect(freshReader.saveState == .idle)
        #expect(freshReader.saveFailure == nil)
        #expect(freshReader.accessInformation == expectedAccess)
        #expect(freshReader.syncFreshnessPresentation == expectedFreshness)
        #expect(container.isolation.snapshot().records.contains {
            $0.kind == .settingsSave && $0.result == .succeeded
        } == false)
    }

    @Test("Fixture credential transactions fail locally, stay redacted, and recover by retry")
    func fixtureCredentialFailuresAreTypedRedactedAndRetryable() throws {
        for testCase in Self.credentialFailureCases {
            let runID = "wave38-auth-failure-\(testCase.value)-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let authenticationState = testCase.startsAuthenticated ? "loaded" : "signedOut"
            let runtime = RootAppRuntime.make(
                arguments: [
                    "-FixtureAccount",
                    "-FixtureAuthenticationState", authenticationState,
                    "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue,
                    testCase.flag, testCase.value
                ],
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
                makeProductionRuntime: {
                    preconditionFailure("Fixture credential scripts must never build production.")
                }
            )
            let recovery = AuthenticationRecoveryViewModel()
            let secret = "fixture-private-input-\(UUID().uuidString)"

            let firstResult: AuthenticationTransactionResult
            switch testCase.operation {
            case .login:
                firstResult = runtime.authentication.login(apiKey: secret)
                recovery.record(result: firstResult, intent: .login(apiToken: secret))
            case .logout:
                firstResult = runtime.authentication.logout()
                recovery.record(result: firstResult, intent: .logout)
            }

            #expect(firstResult == .failed(testCase.failure))
            #expect(runtime.authentication.transactionFailure == testCase.failure)
            #expect(runtime.authentication.isAuthenticated == testCase.startsAuthenticated)
            #expect(recovery.presentation?.operation == testCase.operation)
            #expect(recovery.presentation?.message.contains(secret) == false)
            let firstSnapshot = try #require(runtime.fixtureIsolation?.snapshot())
            #expect(firstSnapshot.externalRequests.isEmpty)
            #expect(firstSnapshot.records.flatMap { $0.payload.values }.contains {
                $0.contains(secret)
            } == false)

            let retryResult = try #require(recovery.retry(using: runtime.authentication))
            if testCase.operation == .login {
                guard case .authenticated = retryResult else {
                    Issue.record("The scripted login failure must recover on retry.")
                    continue
                }
            } else {
                #expect(retryResult == .signedOut)
            }
            #expect(recovery.presentation == nil)
            let retrySnapshot = try #require(runtime.fixtureIsolation?.snapshot())
            #expect(retrySnapshot.externalRequests.isEmpty)
            #expect(retrySnapshot.records.flatMap { $0.payload.values }.contains {
                $0.contains(secret)
            } == false)
        }
    }

    @Test("Every fixture-only selector is recognized by the root fixture detector")
    func test_fixtureOnlySelectors_areRecognizedByRootFixtureDetector() {
        let selectors = [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario",
            "-FixtureAssignmentResurrectionOfflineOnce",
            "-FixtureAssignmentResurrectionRateLimitedOnce",
            "-FixtureAuthenticationAutoRelease",
            "-FixtureAuthenticationLoginFailureOnce",
            "-FixtureAuthenticationLogoutFailureOnce",
            "-FixtureAuthenticationState",
            "-FixtureTokenValidatorFailureOnce",
            "-FixtureCachedDataAccountMismatch",
            "-FixtureCachedDataUnavailable",
            "-FixtureCachedManifestState",
            "-FixtureOfflineReference",
            "-FixtureCommunityEditCorruptLedger",
            "-FixtureCommunityEditHoldFirstRequest",
            "-FixtureCommunityEditOfflineOnce",
            "-FixtureCommunityEditPermissionDeniedOnce",
            "-FixtureCommunityEditRateLimitedOnce",
            "-FixtureCommunityEditResponseLostAcceptedOnce",
            "-FixtureCommunityEditResponseLostNotAcceptedOnce",
            "-FixtureCommunityEditServerErrorOnce",
            "-FixtureCommunityPendingMutationCorrupt",
            "-FixtureCommunityMutationOfflineOnce",
            "-FixtureCommunityMutationPermissionDeniedOnce",
            "-FixtureCommunityMutationRateLimitedOnce",
            "-FixtureCommunityRelatedPostOfflineOnce",
            "-FixtureCommunityRelatedTopicOfflineOnce",
            "-FixtureCommunityResponseLostAcceptedOnce",
            "-FixtureCommunityReplyDraftCorrupt",
            "-FixtureCommunityTopicCreateCorruptLedger",
            "-FixtureCommunityTopicCreateHoldFirstRequest",
            "-FixtureCommunityTopicCreateOfflineOnce",
            "-FixtureCommunityTopicCreatePermissionDeniedOnce",
            "-FixtureCommunityTopicCreateRateLimitedOnce",
            "-FixtureCommunityTopicCreateResponseLostAcceptedOnce",
            "-FixtureCommunityTopicCreateResponseLostNotAcceptedOnce",
            "-FixtureCommunityTopicCreateServerErrorOnce",
            "-FixtureDashboardFailure",
            "-FixtureDashboardFailurePhase",
            "-FixtureDashboardLoading",
            "-FixtureDashboardPriorityReviewsZero",
            "-FixtureExternalHandoffDiscarded",
            "-FixtureExternalHandoffRejected",
            "-FixtureExtraStudyAnswerVariants",
            "-FixtureExtraStudyAudioFailureOnce",
            "-FixtureExtraStudyMultiSubject",
            "-FixtureExtraStudyRecentMistakesFreshness",
            "-FixtureExtraStudyReadHold",
            "-FixtureExtraStudyReadFailure",
            "-FixtureExtraStudyReadFailureCount",
            "-FixtureExtraStudyReadRetryAfter",
            "-FixtureExtraStudyReadOfflineOnce",
            "-FixtureExtraStudyReadServerErrorOnce",
            "-FixtureExtraStudySessionCorrupt",
            "-FixtureExtraStudySessionLegacyUnresolved",
            "-FixtureExtraStudySessionWriteFailsOnce",
            "-FixtureFirstLaunchOnboarding",
            "-FixtureLessonCompletionResponseLostAcceptedOnce",
            "-FixtureLessonCompletionResponseLostNotAcceptedOnce",
            "-FixtureLessonCompletionResponseLostUnknown",
            "-FixtureLessonLowerContentVariant",
            "-FixtureLessonPersistenceState",
            "-FixtureLessonPronunciationReplay",
            "-FixtureLessonPronunciationUnavailable",
            "-FixtureLessonPronunciationFailureOnce",
            "-FixtureLessonQueueDrift",
            "-FixtureLessonRelationshipFamily",
            "-FixtureLessonRelationshipState",
            "-FixtureLessonRelationshipsDenseAllFamilies",
            "-FixtureManualLoadingControl",
            "-FixtureProgressItemListOverflow",
            "-FixtureProgressItemListsAllRemoved",
            "-FixtureProgressItemListsDuplicate",
            "-FixtureProgressItemListsMixedEmpty",
            "-FixtureProgressLongHistory",
            "-FixtureProgressCorrectPercentage",
            "-FixtureProgressAccountOriginMissing",
            "-FixtureProgressWidgetSaveFailureOnce",
            "-FixtureResetPersistentState",
            "-FixtureReviewAuxiliaryMeanings",
            "-FixtureReviewAcceptedResultMismatch",
            "-FixtureReviewStaleSynonymsFailsTwice",
            "-FixtureReviewReconciliationNotAccepted",
            "-FixtureReviewSubmissionRateLimitedOnce",
            "-FixtureReviewTerminateAfterAcceptedFinalization",
            "-FixtureSettingsEntitlement",
            "-FixtureSettingsLoadHold",
            "-FixtureSettingsLoadOfflineOnce",
            "-FixtureSettingsLoadRateLimitedOnce",
            "-FixtureSettingsLoadServerErrorOnce",
            "-FixtureSettingsRetainedLoad",
            "-FixtureSettingsSaveHold",
            "-FixtureSettingsSaveFailureAfterHold",
            "-FixtureSettingsSaveStorageFailureOnce",
            "-FixtureSubjectBeggarRelationships",
            "-FixtureSubjectRelationshipUnavailable",
            "-FixtureSubjectSearchHighVolume",
            "-FixtureSubjectSearchOfficialAlternateReading",
            "-FixtureSubjectStudyMaterialAcceptedCleanupFailsOnce",
            "-FixtureSubjectStudyMaterialCorruptLedger",
            "-FixtureSubjectStudyMaterialHoldFirstRequest",
            "-FixtureSubjectStudyMaterialOfflineOnce",
            "-FixtureSubjectStudyMaterialRateLimitedOnce",
            "-FixtureSubjectStudyMaterialResponseLostAcceptedOnce",
            "-FixtureSubjectStudyMaterialResponseLostNotAcceptedOnce",
            "-FixtureSubjectStudyMaterialResponseLostUnknown",
            "-FixtureSubjectStudyMaterialServerErrorOnce",
            "-UITestDashboardRecovery",
            "-UITestLessonCompletionFailureAssignmentID",
            "-UITestLessonRecovery",
            "-UITestLessonRelationshipFailure",
            "-UITestLessonRelationshipLoading",
            "-UITestLessonRelationshipParity",
            "-UITestLessonRelationshipPartial",
            "-UITestLessonRelationshipsEmpty",
            "-UITestScenario",
            "-UITesting",
            "-UITestingAuthenticated",
            "-UITestingInitialLessons",
            "-UITestingInitialProgress",
            "-UITestingInitialReviews",
            "-UITestingInitialSettings",
            "-UITestingNotificationDenied"
        ]

        for selector in selectors {
            let selectsFixtureDirectly = selector == "-FixtureAccount" || selector == "-UITesting"
            #expect(
                selectsFixtureDirectly ||
                    FixtureAuthenticationStateResolver.containsFixtureOnlyArgument([selector]),
                "\(selector) is missing from the fixture-only selector catalog."
            )
        }
    }

    @Test("Audio verification selectors project only onto their owning fixture route")
    func audioVerificationSelectorsRequireOwningFixtureRoute() throws {
        let lessonArguments = [
            "-FixtureAccount",
            "-FixtureLessonPronunciationReplay"
        ]
        #expect(
            try FixtureAudioVerificationSelection.resolve(
                arguments: lessonArguments + ["-FixtureLessonPronunciationUnavailable"]
            ) == .lesson(.unavailableUntilRetry)
        )
        #expect(
            try FixtureAudioVerificationSelection.resolve(
                arguments: lessonArguments + ["-FixtureLessonPronunciationFailureOnce"]
            ) == .lesson(.playbackFailureUntilRetry)
        )
        #expect(
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-UITesting",
                "-UITestingInitialExtraStudy",
                "-FixtureExtraStudyAudioFailureOnce"
            ]) == .extraStudyFailureOnce
        )
        #expect(try FixtureAudioVerificationSelection.resolve(arguments: []) == .none)
    }

    @Test("Audio verification selectors reject duplicates, mixed ownership, and wrong routes")
    func audioVerificationSelectorsRejectInvalidCombinations() {
        #expect(
            throws: FixtureAudioVerificationSelectionError.duplicateSelector(
                "-FixtureLessonPronunciationUnavailable"
            )
        ) {
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-FixtureLessonPronunciationReplay",
                "-FixtureLessonPronunciationUnavailable",
                "-FixtureLessonPronunciationUnavailable"
            ])
        }
        let selectors = [
            "-FixtureLessonPronunciationUnavailable",
            "-FixtureLessonPronunciationFailureOnce",
            "-FixtureExtraStudyAudioFailureOnce"
        ]
        for firstIndex in selectors.indices {
            for secondIndex in selectors.indices where secondIndex > firstIndex {
                let pair = [selectors[firstIndex], selectors[secondIndex]].sorted()
                #expect(
                    throws: FixtureAudioVerificationSelectionError.conflictingSelectors(pair)
                ) {
                    try FixtureAudioVerificationSelection.resolve(arguments: [
                        "-FixtureAccount",
                        "-FixtureLessonPronunciationReplay"
                    ] + pair)
                }
            }
        }
        #expect(
            throws: FixtureAudioVerificationSelectionError.lessonRouteRequired(
                "-FixtureLessonPronunciationFailureOnce"
            )
        ) {
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-FixtureLessonPronunciationFailureOnce"
            ])
        }
        #expect(throws: FixtureAudioVerificationSelectionError.extraStudyRouteRequired) {
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-FixtureExtraStudyAudioFailureOnce"
            ])
        }
        #expect(
            throws: FixtureAudioVerificationSelectionError.lessonRouteRequired(
                "-FixtureLessonPronunciationUnavailable"
            )
        ) {
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-FixtureLessonPronunciationReplay",
                "-UITesting",
                "-UITestingInitialExtraStudy",
                "-FixtureLessonPronunciationUnavailable"
            ])
        }
        #expect(throws: FixtureAudioVerificationSelectionError.extraStudyRouteRequired) {
            try FixtureAudioVerificationSelection.resolve(arguments: [
                "-FixtureAccount",
                "-FixtureLessonPronunciationReplay",
                "-UITesting",
                "-UITestingInitialExtraStudy",
                "-FixtureExtraStudyAudioFailureOnce"
            ])
        }
    }

    @Test("Rejected audio selectors record diagnostics before root feature construction")
    func rejectedAudioSelectorsStopBeforeRootFeatureConstruction() {
        let isolation = FixtureIsolationBoundary()
        var constructionCount = 0
        let arguments = [
            "-FixtureAccount",
            "-FixtureLessonPronunciationReplay",
            "-FixtureLessonPronunciationUnavailable",
            "-FixtureLessonPronunciationFailureOnce"
        ]

        #expect(
            throws: FixtureAudioVerificationSelectionError.conflictingSelectors([
                "-FixtureLessonPronunciationFailureOnce",
                "-FixtureLessonPronunciationUnavailable"
            ])
        ) {
            try FixtureAudioVerificationRootPreparation.resolveAndConstruct(
                arguments: arguments,
                isolation: isolation
            ) { _ in
                constructionCount += 1
            }
        }

        #expect(constructionCount == 0)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
        #expect(
            isolation.snapshot().events == [
                FixtureIsolationEvent(
                    kind: .fixtureSelectorRejected,
                    resource: "audio-selector-conflict:-FixtureLessonPronunciationFailureOnce,"
                        + "-FixtureLessonPronunciationUnavailable"
                )
            ]
        )
    }

    @Test("Fixture container always derives audio selection from validated launch arguments")
    func fixtureContainerCannotOverrideInvalidAudioSelection() {
        #expect(
            throws: FixtureAudioVerificationSelectionError.conflictingSelectors([
                "-FixtureLessonPronunciationFailureOnce",
                "-FixtureLessonPronunciationUnavailable"
            ])
        ) {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel,
                fixtureScenario: .activeMidLevel,
                arguments: [
                    "-FixtureAccount",
                    "-FixtureLessonPronunciationReplay",
                    "-FixtureLessonPronunciationUnavailable",
                    "-FixtureLessonPronunciationFailureOnce"
                ],
                audioAssetProvider: FailingFixtureAudioAssetProvider()
            )
        }
    }

    @Test("Lesson replay presentation preserves selected verification scenario only at launch")
    func lessonReplayPresentationProjectsVerificationScenario() {
        let request = LessonContentReplayRequest(
            orderedSubjectIDs: [102],
            subjects: [],
            restoredSubjectID: 102
        )
        for scenario in [
            LessonPronunciationVerificationScenario.unavailableUntilRetry,
            .playbackFailureUntilRetry
        ] {
            #expect(
                RootLessonPronunciationPresentationPolicy.scenario(
                    for: request,
                    selectedScenario: scenario
                ) == scenario
            )
            #expect(
                RootLessonPronunciationPresentationPolicy.scenario(
                    for: nil,
                    selectedScenario: scenario
                ) == .live
            )
        }
    }

    @Test("Lesson pronunciation verification projection preserves an empty isolation ledger")
    func lessonPronunciationVerificationProjectionIsHermetic() {
        let cases: [(flag: String, scenario: LessonPronunciationVerificationScenario)] = [
            ("-FixtureLessonPronunciationUnavailable", .unavailableUntilRetry),
            ("-FixtureLessonPronunciationFailureOnce", .playbackFailureUntilRetry)
        ]
        for testCase in cases {
            let runID = "lesson-pronunciation-projection-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let runtime = RootAppRuntime.fixture(
                scenario: .activeMidLevel,
                arguments: [
                    "-FixtureAccount",
                    "-FixtureAccountAuthenticated",
                    "-FixtureLessonPronunciationReplay",
                    testCase.flag
                ],
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
            )

            #expect(
                runtime.initialLessonPronunciationVerificationScenario == testCase.scenario
            )
            #expect(runtime.initialLessonContentReplayRequest?.restoredSubjectID == 102)
            #expect(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
            #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        }
    }

    @Test("Settings entitlement selector alone activates the hermetic root")
    func settingsEntitlementSelectorCannotConstructProductionRoot() {
        let runID = "wave43-settings-selector-root-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }

        let runtime = RootAppRuntime.make(
            arguments: ["-FixtureSettingsEntitlement", "free"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure(
                    "A Settings fixture selector must never construct production dependencies."
                )
            }
        )
        let container = runtime.container as? UITestDashboardAppContainer
        let settings = container?.makeSettingsHubViewModel()

        #expect(runtime.isFixture)
        #expect(container != nil)
        #expect(settings?.usesFixtureIsolatedPersistence == true)
        #expect(settings?.accessInformation?.state == .free)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Cached continuation requires matching usable account data and presents only freshness")
    func cachedContinuationPolicyGatesTheRootFailureAction() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let lastSync = now.addingTimeInterval(-5 * 60)
        let subject = try #require(
            UITestDashboardFixture.makeContainer(for: .activeMidLevel).browserSubjects.first
        )
        let inspection = CachedAccountInspection(
            userIdentityHash: "user-a",
            currentLevel: 12,
            subjects: [subject],
            assignmentCount: 1,
            pendingMutationCount: 0
        )
        let manifest = CachedAccountManifest(
            accountScope: "account-a",
            userIdentityHash: "user-a",
            successfulSyncAt: lastSync,
            displaySnapshot: CachedAccountManifestDisplaySnapshot(
                currentLevel: 12,
                subjectCount: 1,
                assignmentCount: 1,
                subjects: [CachedSubjectDisplay(subject: subject)]
            )
        )
        let eligible = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "account-a",
            manifestData: try JSONEncoder().encode(manifest),
            inspection: .success(inspection),
            referenceDate: now
        )
        let mismatch = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "account-b",
            manifestData: try JSONEncoder().encode(manifest),
            inspection: .success(inspection),
            referenceDate: now
        )
        let expired = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "account-a",
            manifestData: try JSONEncoder().encode(manifest),
            inspection: .success(inspection),
            referenceDate: now.addingTimeInterval(CachedContinuationEvaluator.staleInterval + 1)
        )
        let partialManifest = CachedAccountManifest(
            accountScope: manifest.accountScope,
            userIdentityHash: manifest.userIdentityHash,
            successfulSyncAt: manifest.successfulSyncAt,
            displaySnapshot: CachedAccountManifestDisplaySnapshot(
                currentLevel: 12,
                subjectCount: 2,
                assignmentCount: 1,
                subjects: [CachedSubjectDisplay(subject: subject)]
            )
        )
        let unusable = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "account-a",
            manifestData: try JSONEncoder().encode(partialManifest),
            inspection: .success(inspection),
            referenceDate: now
        )

        #expect(eligible.isEligible)
        #expect(eligible.state == .fresh)
        #expect(eligible.snapshot?.currentLevel == 12)
        #expect(mismatch.isEligible == false)
        #expect(mismatch.state == .wrongAccount)
        #expect(unusable.isEligible == false)
        #expect(unusable.state == .partial)
        #expect(eligible.presentation(referenceDate: now).freshness == "Last synced 5 minutes ago.")
        #expect(eligible.presentation(referenceDate: now).details.contains("account-a") == false)

        let premium = Subscription(
            active: true,
            type: .recurring,
            maxLevelGranted: 60
        )
        #expect(
            SettingsEntitlementAuthority.resolve(
                hasActiveAccountScope: true,
                subscription: premium,
                cachedContinuationPolicy: eligible
            ) == .current(WaniKaniEntitlementSnapshot(subscription: premium))
        )
        #expect(
            SettingsEntitlementAuthority.resolve(
                hasActiveAccountScope: true,
                subscription: premium,
                cachedContinuationPolicy: expired
            ) == .stale
        )
        #expect(
            SettingsEntitlementAuthority.resolve(
                hasActiveAccountScope: true,
                subscription: premium,
                cachedContinuationPolicy: mismatch
            ) == .unavailable
        )
        #expect(
            SettingsEntitlementAuthority.resolve(
                hasActiveAccountScope: false,
                subscription: premium,
                cachedContinuationPolicy: eligible
            ) == nil
        )

        let status = RootBootstrapStatus()
        _ = status.recordFailure(NetworkError.noConnection)
        #expect(status.recordCachedContinuation(policy: mismatch) == false)
        #expect(status.continuedWithCachedData == false)
        #expect(status.recordCachedContinuation(policy: eligible))
        #expect(status.continuedWithCachedData)
    }

    @Test("Fixture cached continuation exposes eligible, unusable, and account-mismatch roots")
    func fixtureCachedContinuationStatesRemainHermetic() {
        let expectations = [
            CachedStateExpectation(argument: "fresh", state: .fresh, isEligible: true),
            CachedStateExpectation(argument: "stale", state: .stale, isEligible: true),
            CachedStateExpectation(
                argument: "missing",
                state: .missingManifest,
                isEligible: false
            ),
            CachedStateExpectation(
                argument: "missingTime",
                state: .missingSyncTime,
                isEligible: false
            ),
            CachedStateExpectation(
                argument: "wrongAccount",
                state: .wrongAccount,
                isEligible: false
            ),
            CachedStateExpectation(argument: "partial", state: .partial, isEligible: false),
            CachedStateExpectation(argument: "corrupt", state: .corrupt, isEligible: false),
            CachedStateExpectation(
                argument: "pendingMutation",
                state: .pendingMutation,
                isEligible: false
            ),
            CachedStateExpectation(
                argument: "unreadable",
                state: .unreadable,
                isEligible: false
            )
        ]
        for expectation in expectations {
            verifyCachedContinuation(
                arguments: ["-FixtureCachedManifestState", expectation.argument],
                expectedState: expectation.state,
                isEligible: expectation.isEligible
            )
        }
    }

    @Test("Production manifest recording runs only after a full successful sync")
    func productionBootstrapRecordsOnlySuccessfulSync() async throws {
        var recordedScopes: [String] = []
        var recordedFailures: [(String, RootBootstrapFailure)] = []
        var stages: [String] = []
        let successful = ProductionRootAppBootstrapper(
            performSync: { progress in
                progress(.syncingUser)
                progress(.syncingSubjects(9))
                progress(.syncingAssignments(3))
                progress(.completed)
            },
            recordSuccessfulSync: { scope in
                #expect(stages.count == 4)
                recordedScopes.append(scope)
            },
            recordFailedSync: { recordedFailures.append(($0, $1)) }
        )
        try await successful.bootstrap(apiToken: "fixture-secret") { stages.append($0) }
        #expect(recordedScopes.count == 1)
        #expect(recordedScopes.first != "fixture-secret")
        #expect(recordedFailures.isEmpty)

        let failed = ProductionRootAppBootstrapper(
            performSync: { report in
                report(.failed("private diagnostic"))
                throw NetworkError.noConnection
            },
            recordSuccessfulSync: { recordedScopes.append($0) },
            recordFailedSync: { recordedFailures.append(($0, $1)) }
        )
        do {
            try await failed.bootstrap(apiToken: "another-secret") { _ in
                Issue.record("The failure belongs on the recovery screen.")
            }
            Issue.record("A failed sync must not record a cache manifest.")
        } catch NetworkError.noConnection {
            #expect(recordedScopes.count == 1)
            #expect(recordedFailures.count == 1)
            #expect(recordedFailures.first?.0 != "another-secret")
            #expect(recordedFailures.first?.1.kind == .offline)
        } catch {
            Issue.record("Unexpected bootstrap error: \(error)")
        }
    }

    @Test("A failed partial sync cannot mix live records into the verified display snapshot")
    func failedSyncKeepsTheLastImmutableDisplaySnapshot() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let subjects = UITestDashboardFixture.makeContainer(for: .activeMidLevel).browserSubjects
        let verifiedSubject = try #require(subjects.first)
        let partiallyWrittenSubject = try #require(subjects.dropFirst().first)
        let manifest = CachedAccountManifest(
            accountScope: "account-a",
            userIdentityHash: "user-a",
            successfulSyncAt: now.addingTimeInterval(-300),
            displaySnapshot: CachedAccountManifestDisplaySnapshot(
                currentLevel: 12,
                subjectCount: 1,
                assignmentCount: 1,
                subjects: [CachedSubjectDisplay(subject: verifiedSubject)]
            )
        )
        var manifestData = try JSONEncoder().encode(manifest)
        var liveInspection = CachedAccountInspection(
            userIdentityHash: "user-a",
            currentLevel: 12,
            subjects: [verifiedSubject],
            assignmentCount: 1,
            pendingMutationCount: 0
        )
        let failedBootstrap = ProductionRootAppBootstrapper(
            performSync: { _ in
                liveInspection = CachedAccountInspection(
                    userIdentityHash: "user-a",
                    currentLevel: 12,
                    subjects: [partiallyWrittenSubject],
                    assignmentCount: 1,
                    pendingMutationCount: 0
                )
                throw NetworkError.serverError(statusCode: 503)
            },
            recordSuccessfulSync: { _ in
                manifestData = Data("mixed-snapshot-must-not-be-written".utf8)
            },
            recordFailedSync: { _, _ in }
        )

        do {
            try await failedBootstrap.bootstrap(apiToken: "fixture-secret") { _ in }
            Issue.record("The partial sync must fail before recording a new manifest.")
        } catch NetworkError.serverError(let statusCode) {
            #expect(statusCode == 503)
        } catch {
            Issue.record("Unexpected partial-sync error: \(error)")
        }

        let policy = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "account-a",
            manifestData: manifestData,
            inspection: .success(liveInspection),
            referenceDate: now
        )
        #expect(policy.isEligible)
        #expect(policy.snapshot?.subjects.first?.id == verifiedSubject.id)
        #expect(policy.snapshot?.subjects.first?.id != partiallyWrittenSubject.id)
    }

    @Test("Root sign-out recovery preserves the session and only persists an opaque intent")
    func rootSignOutRecoveryRetriesOrCancelsWithoutCredentialPersistence() throws {
        let runID = "wave38-signout-recovery-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel) + [
                "-FixtureAuthenticationLogoutFailureOnce", "credentialDelete"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let recovery = RootSignOutRecoveryController(
            authentication: runtime.authentication,
            pendingIntentStore: runtime.pendingAuthenticationIntentStore
        )

        #expect(recovery.requestSignOut() == false)
        #expect(runtime.authentication.isAuthenticated)
        #expect(recovery.presentation?.message.contains("token") == false)
        let persisted = try #require(runtime.pendingAuthenticationIntentStore.load())
        #expect(persisted.operation == .signOut)
        #expect(persisted.id.uuidString.contains("fixture") == false)

        let relaunchedRuntime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel) + [
                "-FixtureAuthenticationLogoutFailureOnce", "credentialDelete"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let relaunchedRecovery = RootSignOutRecoveryController(
            authentication: relaunchedRuntime.authentication,
            pendingIntentStore: relaunchedRuntime.pendingAuthenticationIntentStore
        )
        #expect(relaunchedRecovery.presentation != nil)
        #expect(relaunchedRecovery.retry() == true)
        #expect(relaunchedRuntime.authentication.isAuthenticated == false)
        #expect(relaunchedRuntime.pendingAuthenticationIntentStore.load() == nil)

        let cancelRunID = "wave38-signout-cancel-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: cancelRunID) }
        let cancelRuntime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel) + [
                "-FixtureAuthenticationLogoutFailureOnce", "accountClear"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": cancelRunID]
        )
        let cancelled = RootSignOutRecoveryController(
            authentication: cancelRuntime.authentication,
            pendingIntentStore: cancelRuntime.pendingAuthenticationIntentStore
        )
        #expect(cancelled.requestSignOut() == false)
        cancelled.cancel()
        #expect(cancelRuntime.authentication.isAuthenticated)
        #expect(cancelled.presentation == nil)
        #expect(cancelRuntime.pendingAuthenticationIntentStore.load() == nil)
    }

    @Test("Repeated sign-out failure survives SwiftUI alert dismissal callbacks")
    func repeatedRootSignOutFailureRetainsPresentationAndIntent() {
        let performer = RepeatedFailureRootSignOutPerformer(failuresRemaining: 2)
        let store = InMemoryPendingAuthenticationIntentStore()
        let recovery = RootSignOutRecoveryController(
            authentication: performer,
            pendingIntentStore: store
        )

        #expect(recovery.requestSignOut() == false)
        recovery.updateAlertVisibility(false)
        #expect(recovery.presentation != nil)
        #expect(store.load()?.operation == .signOut)

        #expect(recovery.retry() == false)
        recovery.updateAlertVisibility(false)
        #expect(recovery.presentation != nil)
        #expect(store.load()?.operation == .signOut)

        recovery.cancel()
        #expect(recovery.presentation == nil)
        #expect(store.load() == nil)
    }

    @Test("Production sign-out intent storage survives reconstruction and clears signed-out state")
    func productionPendingSignOutIntentIsPersistentOpaqueAndSelfClearing() throws {
        let suiteName = "wave38-production-signout-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let first = RootAppRuntime.makeProductionPendingAuthenticationIntentStore(
            defaults: defaults
        )
        first.save(OpaquePendingAuthenticationIntent(id: UUID(), operation: .signOut))

        let reconstructed = RootAppRuntime.makeProductionPendingAuthenticationIntentStore(
            defaults: defaults
        )
        #expect(reconstructed.load()?.operation == .signOut)

        let signedOut = RepeatedFailureRootSignOutPerformer(failuresRemaining: 0)
        signedOut.isAuthenticated = false
        let recovery = RootSignOutRecoveryController(
            authentication: signedOut,
            pendingIntentStore: reconstructed
        )
        #expect(recovery.presentation == nil)
        #expect(reconstructed.load() == nil)
    }

    @Test("Extra Study read script emits exact local failures and deterministic recovery")
    func extraStudyReadFailureScriptIsTypedCountedAndRepeatable() {
        var offline = FixtureExtraStudyReadFailureScript(arguments: [
            "-FixtureExtraStudyReadFailure", "offline"
        ])
        #expect(offline.nextFailure() == .noConnection)
        #expect(offline.nextFailure() == nil)

        var repeatedServer = FixtureExtraStudyReadFailureScript(arguments: [
            "-FixtureExtraStudyReadFailure", "serverError",
            "-FixtureExtraStudyReadFailureCount", "2"
        ])
        #expect(repeatedServer.nextFailure() == .serverError(statusCode: 503))
        #expect(repeatedServer.nextFailure() == .serverError(statusCode: 503))
        #expect(repeatedServer.nextFailure() == nil)

        var rateLimited = FixtureExtraStudyReadFailureScript(arguments: [
            "-FixtureExtraStudyReadFailure", "rateLimited",
            "-FixtureExtraStudyReadFailureCount", "always",
            "-FixtureExtraStudyReadRetryAfter", "1"
        ])
        #expect(rateLimited.nextFailure() == .rateLimited(retryAfter: 1))
        #expect(rateLimited.nextFailure() == .rateLimited(retryAfter: 1))

        var persistenceUnavailable = FixtureExtraStudyReadFailureScript(arguments: [
            "-FixtureExtraStudyReadFailure", "persistenceUnavailable"
        ])
        #expect(persistenceUnavailable.nextFailure() == .persistenceUnavailable)
        #expect(persistenceUnavailable.nextFailure() == nil)

        var legacyAlias = FixtureExtraStudyReadFailureScript(arguments: [
            "-FixtureExtraStudyReadOfflineOnce"
        ])
        #expect(legacyAlias.nextFailure() == .noConnection)
        #expect(legacyAlias.nextFailure() == nil)
    }

    @Test("Extra Study fixture Retry uses the same advancing deadline clock as its button")
    func extraStudyRateLimitFixtureWhenDeadlineExpiresRetriesThroughAdvancingClock() async throws {
        let runID = "wave118-extra-rate-clock-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: [
                "-FixtureExtraStudyReadFailure", "rateLimited",
                "-FixtureExtraStudyReadRetryAfter", "1"
            ]
        )
        let sut = container.makeExtraStudyViewModel()

        await sut.load()
        guard case .failed = sut.state else {
            Issue.record("Expected the first fixture read to be rate limited.")
            return
        }
        #expect(sut.canRetryLoad == false)

        try await Task.sleep(for: .milliseconds(1_100))
        #expect(sut.canRetryLoad == true)
        #expect(sut.loadStatusMessage.contains("You can retry now."))
        #expect(sut.loadStatusMessage.contains("in 1 seconds") == false)
        await sut.retryLoad()

        #expect(sut.state == .loaded)
        #expect(sut.loadFailure == nil)
        #expect(sut.retryNotBefore == nil)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Manual fixture release completes held Settings and Extra Study reads locally")
    func manualFixtureLoadingControlReleasesInProcessWithoutTransport() async throws {
        let runID = "wave38-manual-release-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .activeMidLevel) + [
                "-FixtureSettingsLoadHold",
                "-FixtureExtraStudyReadHold",
                "-FixtureManualLoadingControl"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let settings = container.makeSettingsHubViewModel()
        let extraStudy = container.makeExtraStudyViewModel()
        let settingsTask = Task { await settings.load() }
        let extraStudyTask = Task { await extraStudy.load(now: UITestDashboardFixture.now) }
        let settingsGate = try #require(container.settingsLoadGate)
        let extraStudyGate = try #require(container.extraStudyReadGate)
        await settingsGate.waitUntilHeld()
        await extraStudyGate.waitUntilHeld()

        let control = try #require(runtime.fixtureManualLoadingController)
        await control.releaseHeldLoads()
        await settingsTask.value
        await extraStudyTask.value

        #expect(settings.isLoaded)
        #expect(extraStudy.state == .loaded)
        #expect(control.didRelease)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("New-user and empty-account Progress projections contain no synthetic activity")
    func progressEmptyStatesDoNotInventSubjectsOrReviews() async throws {
        for scenario in [FixtureAccountScenario.newUser, .emptyQueues] {
            let runID = "wave38-progress-empty-\(scenario.rawValue)-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let container = makeFixtureContainer(scenario: scenario, runID: runID)
            let progress = container.makeProgressOverviewViewModel()

            await progress.load()

            let snapshot = try #require(progress.snapshot)
            #expect(progress.state == .loaded)
            #expect(snapshot.subjects.isEmpty)
            #expect(snapshot.assignments.isEmpty)
            #expect(snapshot.activityByDay.isEmpty)
            #expect(snapshot.daysStudied == 0)
            #expect(snapshot.criticalItems.isEmpty)
            #expect(snapshot.recentlyUnlocked.isEmpty)
            #expect(snapshot.recentlyBurned.isEmpty)
            #expect(container.isolation.snapshot().records.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Extra Study read scripts hold, fail once, retry, and preserve a local session")
    func extraStudyReadScriptsAreHermeticAndSessionSafe() async throws {
        let heldRunID = "wave38-extra-held-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: heldRunID) }
        let heldContainer = makeFixtureContainer(
            runID: heldRunID,
            extraArguments: ["-FixtureExtraStudyReadHold"]
        )
        let held = heldContainer.makeExtraStudyViewModel()
        let heldTask = Task { await held.load(now: UITestDashboardFixture.now) }
        let heldGate = try #require(heldContainer.extraStudyReadGate)
        await heldGate.waitUntilHeld()
        #expect(held.state == .loading)
        await heldGate.release()
        await heldTask.value
        #expect(held.state == .loaded)
        #expect(heldContainer.isolation.snapshot().externalRequests.isEmpty)

        let failureFlags = [
            "-FixtureExtraStudyReadOfflineOnce",
            "-FixtureExtraStudyReadServerErrorOnce"
        ]
        for flag in failureFlags {
            let runID = "wave38-extra-failure-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let seed = makeFixtureContainer(runID: runID).makeExtraStudyViewModel()
            await seed.load(now: UITestDashboardFixture.now)
            seed.start(mode: .recentMistakes)
            seed.userAnswer = "fixture draft"
            seed.requestEndSession()
            seed.keepAndExitSession()

            let container = makeFixtureContainer(
                runID: runID,
                extraArguments: [flag]
            )
            let restored = container.makeExtraStudyViewModel()
            await restored.load(now: UITestDashboardFixture.now)
            guard case .failed = restored.state else {
                Issue.record("Expected the fixture Extra Study read to fail once for \(flag).")
                continue
            }
            #expect(restored.isStudying)
            #expect(restored.userAnswer == "fixture draft")

            await restored.load(now: UITestDashboardFixture.now)
            #expect(restored.state == .loaded)
            #expect(restored.isStudying)
            #expect(restored.userAnswer == "fixture draft")
            #expect(container.isolation.snapshot().records.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Storage-specific Extra Study failure preserves session and fails Today closed")
    func extraStudyPersistenceUnavailableFixtureIsHermeticSessionSafeAndNotNetworkTyped() async throws {
        let runID = "wave96-extra-storage-failure-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let seed = makeFixtureContainer(runID: runID).makeExtraStudyViewModel()
        await seed.load(now: UITestDashboardFixture.now)
        seed.start(mode: .recentMistakes)
        seed.userAnswer = "fixture draft"
        seed.requestEndSession()
        seed.keepAndExitSession()

        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: [
                "-FixtureExtraStudyReadFailure", "persistenceUnavailable",
                "-FixtureExtraStudyReadFailureCount", "always"
            ]
        )
        let restored = container.makeExtraStudyViewModel()
        await restored.load(now: UITestDashboardFixture.now)

        #expect(
            restored.state
                == .failed("Extra Study history is unavailable on this device. Try again.")
        )
        #expect(
            restored.loadFailure
                == .other(message: "Extra Study history is unavailable on this device. Try again.")
        )
        #expect(restored.isStudying)
        #expect(restored.userAnswer == "fixture draft")

        let dashboard = container.makeDashboardViewModel()
        await dashboard.load()
        #expect(
            dashboard.extraStudyState
                == .failed("Extra Study history is unavailable on this device. Try again.")
        )
        #expect(dashboard.recentMistakesCard == nil)
        #expect(container.isolation.snapshot().records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Settings fixture load can be held, released, and cancelled without exposing defaults")
    func settingsLoadHoldReleaseIsCancellableAndHermetic() async throws {
        let releaseRunID = "wave38-settings-release-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: releaseRunID) }
        let releasedContainer = makeFixtureContainer(
            runID: releaseRunID,
            extraArguments: ["-FixtureSettingsLoadHold"]
        )
        let released = releasedContainer.makeSettingsHubViewModel()
        let releaseTask = Task { await released.load() }
        let releaseGate = try #require(releasedContainer.settingsLoadGate)
        await releaseGate.waitUntilHeld()
        #expect(released.loadState == .loading)
        #expect(released.isLoaded == false)
        await releaseGate.release()
        await releaseTask.value
        #expect(released.loadState == .loaded)
        #expect(released.isLoaded)
        #expect(releasedContainer.isolation.snapshot().externalRequests.isEmpty)

        let cancelRunID = "wave38-settings-cancel-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: cancelRunID) }
        let cancelledContainer = makeFixtureContainer(
            runID: cancelRunID,
            extraArguments: ["-FixtureSettingsLoadHold"]
        )
        let cancelled = cancelledContainer.makeSettingsHubViewModel()
        let cancelTask = Task { await cancelled.load() }
        let cancelGate = try #require(cancelledContainer.settingsLoadGate)
        await cancelGate.waitUntilHeld()
        cancelTask.cancel()
        await cancelTask.value
        #expect(cancelled.isLoaded == false)
        #expect(cancelled.loadState != .loaded)
        #expect(cancelledContainer.isolation.snapshot().records.isEmpty)
        #expect(cancelledContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Settings fixture load failures are local, classified, and retryable")
    func settingsFixtureLoadFailuresRemainHermetic() async throws {
        let cases: [(argument: String, failure: SettingsPersistenceFailure)] = [
            ("-FixtureSettingsLoadOfflineOnce", .offline),
            ("-FixtureSettingsLoadServerErrorOnce", .server),
            ("-FixtureSettingsLoadRateLimitedOnce", .rateLimited)
        ]

        for testCase in cases {
            let runID = "wave36-settings-load-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let container = makeFixtureContainer(
                runID: runID,
                extraArguments: [testCase.argument]
            )
            let settings = container.makeSettingsHubViewModel()

            #expect(settings.usesFixtureIsolatedPersistence)
            await settings.load()
            #expect(settings.loadState == .failed(testCase.failure))
            #expect(settings.isLoaded == false)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)

            await settings.retryLoad()
            #expect(settings.loadState == .loaded)
            #expect(settings.isLoaded)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    @Test("Settings fixture failed replacement preserves durable state until retry")
    func settingsFixtureFailedSaveIsAtomicAndHermetic() async throws {
        let runID = "wave36-settings-save-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: ["-FixtureSettingsSaveStorageFailureOnce"]
        )
        let settings = container.makeSettingsHubViewModel()

        #expect(settings.usesFixtureIsolatedPersistence)
        await settings.load()
        await settings.setLessonBatchSize(9)
        #expect(settings.saveFailure == .storageUnavailable)
        #expect(settings.lessonBatchSize == 9)

        let beforeRetry = makeFixtureContainer(
            runID: runID, extraArguments: ["-FixtureSettingsSaveStorageFailureOnce"]
        ).makeSettingsHubViewModel()
        await beforeRetry.load()
        #expect(beforeRetry.lessonBatchSize == 5)

        await settings.retryFailedSave()
        #expect(settings.saveState == .idle)
        let afterRetry = makeFixtureContainer(
            runID: runID, extraArguments: ["-FixtureSettingsSaveStorageFailureOnce"]
        ).makeSettingsHubViewModel()
        await afterRetry.load()
        #expect(afterRetry.lessonBatchSize == 9)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Extra Study audio failure is local, retryable, and deny-all isolated")
    func extraStudyAudioFailureFixtureFailsOnceThenRecovers() async throws {
        let runID = "wave36-extra-audio-failure-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(
            runID: runID,
            extraArguments: [
                "-UITesting",
                "-UITestingInitialExtraStudy",
                "-FixtureExtraStudyAudioFailureOnce"
            ]
        )
        let audio = container.makeAudioPlaybackService()
        let localAudioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wave36-extra-study-audio.wav")

        audio.play(url: localAudioURL, owner: .lessons)
        await Task.yield()

        #expect(audio.isPlaying)
        #expect(audio.currentOwner == .lessons)
        #expect(audio.playbackErrorMessage == nil)
        audio.stop(owner: .lessons)

        audio.play(url: localAudioURL, owner: .extraStudy)
        await Task.yield()

        #expect(audio.isPlaying == false)
        #expect(audio.playbackErrorOwner == .extraStudy)
        #expect(audio.playbackErrorURL == localAudioURL)

        audio.play(url: localAudioURL, owner: .extraStudy)
        await Task.yield()

        #expect(audio.isPlaying)
        #expect(audio.currentOwner == .extraStudy)
        #expect(audio.currentURL == localAudioURL)
        #expect(audio.playbackErrorMessage == nil)
        let isolationSnapshot = container.isolation.snapshot()
        #expect(isolationSnapshot.externalRequests.isEmpty)
        #expect(
            isolationSnapshot.events.contains(
                FixtureIsolationEvent(
                    kind: .audioPlaybackFailed,
                    resource: localAudioURL.lastPathComponent
                )
            )
        )
        #expect(
            isolationSnapshot.events.filter { $0.kind == .audioPlaybackFailed }.count == 1
        )
        audio.stop(owner: .extraStudy)
    }

    @Test(
        "Every Extra Study mode remains read-only through retry, relaunch, and completion",
        arguments: ExtraStudyMode.allCases
    )
    func everyExtraStudyModeCompletesWithoutSRSMutation(
        mode: ExtraStudyMode
    ) async throws {
        let scenario: FixtureAccountScenario = mode == .burnedItems
            ? .burnedSubjects
            : .activeMidLevel
        let runID = "wave36-extra-read-only-\(mode.rawValue)-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureExtraStudyMultiSubject"]
        let initialContainer = makeFixtureContainer(
            scenario: scenario,
            runID: runID,
            extraArguments: arguments
        )
        let initialSession = initialContainer.makeExtraStudyViewModel()

        await initialSession.load(now: UITestDashboardFixture.now)
        #expect(initialSession.state == .loaded)
        #expect(initialSession.count(for: mode) > 0)
        initialSession.start(mode: mode)
        #expect(initialSession.isStudying)

        initialSession.userAnswer = "definitely not a fixture answer"
        initialSession.submitAnswer()
        guard case .incorrect = initialSession.feedback else {
            Issue.record("The deliberate wrong answer must enter retry feedback.")
            return
        }
        initialSession.requestEndSession()
        initialSession.keepAndExitSession()
        #expect(initialSession.isSessionPresented == false)
        #expect(initialContainer.isolation.snapshot().records.isEmpty)
        #expect(initialContainer.isolation.snapshot().externalRequests.isEmpty)

        // Reconstructing the rooted fixture proves the session uses only its
        // run-scoped local store. makeFixtureContainer fails loudly if production
        // runtime construction is attempted.
        let relaunchedContainer = makeFixtureContainer(
            scenario: scenario,
            runID: runID,
            extraArguments: arguments
        )
        let relaunchedSession = relaunchedContainer.makeExtraStudyViewModel()
        await relaunchedSession.load(now: UITestDashboardFixture.now)
        #expect(relaunchedSession.isStudying)
        guard case .incorrect = relaunchedSession.feedback else {
            Issue.record("The retry state must survive a fixture relaunch.")
            return
        }
        relaunchedSession.continueAfterFeedback()

        try completeExtraStudyQueue(relaunchedSession)

        #expect(relaunchedSession.completedMode == mode)
        #expect(relaunchedSession.completedSubjectCount == relaunchedSession.totalSubjectCount)
        let isolationSnapshot = relaunchedContainer.isolation.snapshot()
        #expect(isolationSnapshot.records.isEmpty)
        #expect(isolationSnapshot.externalRequests.isEmpty)
    }

    @Test("Auxiliary review meanings are reachable through the root fixture argument")
    func auxiliaryMeaningArgumentExercisesGradedBlacklistAndAcceptedSynonym() async throws {
        let runID = "wave23-review-auxiliary-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(
            scenario: .reviews,
            runID: runID,
            extraArguments: ["-FixtureReviewAuxiliaryMeanings"]
        )
        let viewModel = container.makeReviewsViewModel()

        await viewModel.load()

        let prompt = try #require(viewModel.prompt)
        #expect(prompt.questionType == .meaning)
        #expect(
            container.reviewFixture?.subject.auxiliaryMeanings == [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Space", type: "blacklist")
            ]
        )
        let material = try await container.makeFixtureReviewSessionRepository()
            .fetchStudyMaterial(subjectID: 301)
        #expect(material?.meaningSynonyms == ["Den"])

        viewModel.userAnswer = "Space"
        await viewModel.submitCurrentAnswer()
        #expect(viewModel.phase == .feedback)
        #expect(viewModel.lastAnswerCorrect == false)
        #expect(viewModel.answerCorrection == nil)
        #expect(viewModel.attemptHistory.count == 1)

        await viewModel.undo()
        #expect(viewModel.phase == .answering)
        #expect(viewModel.attemptHistory.isEmpty)

        viewModel.userAnswer = "Den"
        await viewModel.submitCurrentAnswer()
        #expect(viewModel.phase == .feedback)
        #expect(viewModel.lastAnswerCorrect == true)
        #expect(viewModel.answerCorrection == nil)
        #expect(viewModel.attemptHistory.count == 1)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Scoped edit readback preserves accepted receipt, foreign-topic denial and relaunch")
    func communityEditReadbackFactoryPreservesScopeReceiptAndRelaunch() async throws {
        let runID = "community-edit-readback-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = [CommunityEditingReadbackAdmission.argument]
        let container = makeFixtureContainer(
            scenario: .communityLoaded, runID: runID, extraArguments: arguments
        )
        let hub = container.makeCommunityViewModel()
        let seed = try await container.makeCommunityRepository().fetchTopic(id: 1003)
        let destination = CommunityTopicNavigationDestination(topic: seed.topic)
        let path: [CommunityNavigationDestination] = [.topic(destination)]
        hub.navigationPath = path
        await hub.loadNavigationDestination(destination)
        let post = try #require(hub.topicDetail?.posts.first { $0.id == 1 })
        let otherPost = try #require(hub.topicDetail?.posts.first { $0.id == 2 })
        #expect(hub.postEditingCapability(for: post) == .available)
        #expect(hub.postEditingCapability(for: otherPost) == .unavailable)
        #expect(hub.topicEditingCapability(for: seed) == .unavailable)
        await hub.presentPostEditor(for: otherPost)
        await hub.presentTopicEditor(for: seed)
        #expect(!hub.editing.isPresented)
        #expect(await container.communityEditingRecorder.editingRequestCount() == 0)

        await hub.presentPostEditor(for: post)
        hub.editing.updatePostBody("Readback verified.")
        await hub.editing.submit()
        guard case .succeeded(let attempt, let result) = hub.editing.state else {
            Issue.record("Local accepted edit must produce its receipt before readback.")
            return
        }
        #expect(hub.topicDetail?.posts.first?.rawBody == "Deterministic fixture post.")
        await hub.refreshAcceptedEditingReadback(presentationPath: path)
        #expect(hub.topicDetail?.posts.first?.rawBody == "Deterministic fixture post.",
                "The still-present editor must not refresh its covered reader.")
        await hub.editing.dismiss()
        await hub.refreshAcceptedEditingReadback(presentationPath: path)
        let edited = try #require(hub.topicDetail?.posts.first { $0.id == 1 })
        #expect(edited.rawBody == "Readback verified.")
        #expect(edited.cookedHTML == "<p>Readback verified.</p>")
        #expect(hub.editing.state == .succeeded(attempt, result))
        #expect(hub.hasAcceptedEditingReceipt(for: edited))
        #expect(await container.communityEditingRecorder.editingRequestCount() == 1)

        // Equal post IDs in another topic do not grant editing or redirect refresh.
        let foreign = try await container.makeCommunityRepository().fetchTopic(id: 1004)
        let foreignDestination = CommunityTopicNavigationDestination(topic: foreign.topic)
        hub.navigationPath.append(.topic(foreignDestination))
        await hub.loadNavigationDestination(foreignDestination)
        let foreignPost = try #require(hub.topicDetail?.posts.first { $0.id == 1 })
        #expect(hub.postEditingCapability(for: foreignPost) == .unavailable)
        #expect(!hub.hasAcceptedEditingReceipt(for: foreignPost))
        await hub.presentPostEditor(for: foreignPost)
        await hub.refreshAcceptedEditingReadback(presentationPath: path)
        #expect(hub.topicDetail?.topic.id == 1004)
        #expect(hub.topicDetail?.posts.first?.rawBody == "Deterministic fixture post.")
        #expect(hub.editing.state == .succeeded(attempt, result))
        #expect(!hub.editing.isPresented)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeFixtureContainer(
            scenario: .communityLoaded, runID: runID, extraArguments: arguments
        )
        let restoredHub = restored.makeCommunityViewModel()
        restoredHub.navigationPath = path
        await restoredHub.loadNavigationDestination(destination)
        let restoredPost = try #require(restoredHub.topicDetail?.posts.first { $0.id == 1 })
        #expect(restoredPost.rawBody == "Readback verified.")
        await restoredHub.presentPostEditor(for: restoredPost)
        #expect(restoredHub.editing.draft?.subject.original == .postBody(raw: "Readback verified."))
        await restoredHub.editing.dismiss()
        #expect(await restored.communityEditingRecorder.editingRequestCount() == 0)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)
    }

    #if STRICT_FIXTURE_AUDIT
    @Test("Readback opt-in constructs and exercises only the actual fixture root graph")
    func communityEditReadbackStrictRootGraphRemainsHermetic() async throws {
        let runID = "community-edit-readback-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .communityLoaded)
                + [CommunityEditingReadbackAdmission.argument],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Community readback must never build production.")
            }
        )
        let evidence = try await runtime.performHermeticFixtureRootAdmission()
        let required = Set(HermeticFixtureRootFactoryID.allCases)
        #expect(evidence.constructedFactories == required)
        #expect(evidence.exercisedFactories == required)
        #expect(evidence.fixtureCredentialReadCount > 0)
        #expect(evidence.realCredentialReadCount == 0)
        #expect(evidence.productionDependencies.isEmpty)
        #expect(evidence.unexpectedExternalRequests.isEmpty)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(!FileManager.default.fileExists(atPath: markerURL.path))
    }
    #endif

    #if STRICT_FIXTURE_AUDIT
    @Test("Related Views are reachable after every actual fixture root factory is exercised")
    func communityRelatedViewsStrictRootGraphRemainsHermetic() async throws {
        let runID = "community-related-views-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .communityLoaded),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Related Views fixture must never build production.")
            }
        )
        let evidence = try await runtime.performHermeticFixtureRootAdmission()
        let required = Set(HermeticFixtureRootFactoryID.allCases)
        #expect(evidence.constructedFactories == required)
        #expect(evidence.exercisedFactories == required)
        #expect(evidence.realCredentialReadCount == 0)
        #expect(evidence.productionDependencies.isEmpty)
        #expect(evidence.unexpectedExternalRequests.isEmpty)
        let isolation = try #require(runtime.fixtureIsolation)
        let records = isolation.snapshot().records
        let repository = runtime.container.makeCommunityRepository()
        let detail = try await repository.fetchTopic(id: CommunityParityFixturePayloads.topicID)
        #expect(detail.relatedTopics.map(\.id) == CommunityParityFixturePayloads.relatedTopicIDs)
        #expect(detail.relatedTopics.map(\.viewCount) == [382, 0, nil, -3, 12_700, 1_500, 1_300])
        #expect(detail.relatedTopics.map { CommunityTopicRowStatus.statuses(for: $0) } == [
            [.pinned, .closed, .solved], [.closed], [.solved], [], [.pinned], [], [.closed, .solved]
        ])
        #expect(isolation.snapshot().records == records)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(FileManager.default.fileExists(atPath: markerURL.path) == false)
    }
    #endif

    @Test("Writable Community fixture supports independent topic filters")
    func communityWritableTopicFiltersRemainHermetic() async throws {
        let runID = "community-writable-topic-filters-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let container = makeFixtureContainer(scenario: .communityLoaded, runID: runID)
        let repository = try #require(
            container.makeCommunityRepository() as? any CommunityTopicFilteringRepositoryProtocol
        )
        let all = try await repository.fetchTopic(id: 1003, filter: .all)
        let top = try await repository.fetchTopic(id: 1003, filter: .topReplies)
        let restoredAll = try await repository.fetchTopic(id: 1003, filter: .all)

        #expect(all.posts.map(\.id) == [1, 2])
        #expect(top.topic == all.topic)
        #expect(top.orderedPostIDs == all.orderedPostIDs)
        #expect(top.posts == Array(all.posts.prefix(1)))
        #expect(top.posts.first?.rawBody == "Deterministic fixture post.")
        #expect(top.posts.first?.canEdit == true)
        #expect(top.canReply == all.canReply)
        #expect(top.canEditMetadata == all.canEditMetadata)
        #expect(restoredAll == all)
        await #expect(throws: DiscourseError.invalidResponse) {
            try await repository.fetchTopic(id: 1004, filter: .topReplies)
        }
        let mutations = await container.communityMutationRecorder.recordedMutations()
        let edits = await container.communityEditingRecorder.recordedEditingMutations()
        #expect(mutations.isEmpty)
        #expect(edits.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Community topic root flags fail or reconcile locally")
    func communityTopicNegativeAndAmbiguousContractsRemainHermetic() async throws {
        enum ExpectedFailure {
            case corruptLedger
            case offline
            case rateLimited
            case permissionDenied
            case serverError
            case ambiguousNotAccepted
        }
        let cases: [(flag: String, expected: ExpectedFailure)] = [
            ("-FixtureCommunityTopicCreateCorruptLedger", .corruptLedger),
            ("-FixtureCommunityTopicCreateOfflineOnce", .offline),
            ("-FixtureCommunityTopicCreateRateLimitedOnce", .rateLimited),
            ("-FixtureCommunityTopicCreatePermissionDeniedOnce", .permissionDenied),
            ("-FixtureCommunityTopicCreateServerErrorOnce", .serverError),
            (
                "-FixtureCommunityTopicCreateResponseLostNotAcceptedOnce",
                .ambiguousNotAccepted
            )
        ]

        for testCase in cases {
            let runID = "wave23-topic-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let container = makeFixtureContainer(
                runID: runID,
                extraArguments: [testCase.flag]
            )
            let topicCreation = container.makeCommunityViewModel().topicCreation
            await prepareTopicCreation(topicCreation)
            await topicCreation.submit()

            let records = await container.communityTopicCreationRecorder
                .recordedTopicMutations()
            let requestCount = await container.communityTopicCreationRecorder
                .topicCreationRequestCount()
            switch testCase.expected {
            case .corruptLedger:
                #expect(topicCreation.state == .corruptLedger)
                #expect(records.isEmpty)
                #expect(requestCount == 0)
            case .offline:
                guard case .offline(let attempt) = topicCreation.state else {
                    Issue.record("Expected offline topic state for \(testCase.flag).")
                    continue
                }
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .rateLimited:
                guard case .rateLimited(let attempt, let retryAt) = topicCreation.state else {
                    Issue.record("Expected rate-limited topic state for \(testCase.flag).")
                    continue
                }
                #expect(retryAt > attempt.createdAt)
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .permissionDenied:
                #expect(topicCreation.state == .permissionDenied)
                #expect(records.count == 1)
                #expect(requestCount == 1)
            case .serverError:
                guard case .serverError(let attempt, let statusCode) = topicCreation.state else {
                    Issue.record("Expected server-error topic state for \(testCase.flag).")
                    continue
                }
                #expect(statusCode == 503)
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .ambiguousNotAccepted:
                guard case .ambiguous(let attempt) = topicCreation.state else {
                    Issue.record("Expected ambiguous topic state for \(testCase.flag).")
                    continue
                }
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
                await topicCreation.reconcile()
                guard case .retryable(let reconciledAttempt, _) = topicCreation.state else {
                    Issue.record("A locally proven absent topic must become retryable.")
                    continue
                }
                #expect(reconciledAttempt == attempt)
            }
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }

        try await verifyAcceptedTopicResponseLossReconcilesWithoutRedispatch()
    }

    @Test("Every shared Community write family fails locally in boundary scenarios")
    func communitySharedWriteBoundariesRemainHermetic() async throws {
        let cases: [(
            scenario: FixtureAccountScenario,
            expectedError: DiscourseError,
            failureCode: String
        )] = [
            (.communitySignedOut, .unauthorized, "unauthorized"),
            (.communityOffline, .transport, "offline"),
            (.communityServerError, .server(statusCode: 503), "server:503"),
            (.communityRateLimited, .rateLimited(retryAfter: 3), "rateLimited:3"),
            (.communityPermissionDenied, .permissionDenied, "permissionDenied")
        ]

        for testCase in cases {
            let runID =
                "wave83-community-write-boundary-\(testCase.scenario.rawValue)-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let container = makeFixtureContainer(
                scenario: testCase.scenario,
                runID: runID
            )
            let repository = try #require(
                container.makeCommunityRepository()
                    as? any CommunityMutationRepositoryProtocol
            )

            for probe in CommunityWriteProbe.allCases {
                do {
                    try await probe.execute(using: repository)
                    Issue.record(
                        "\(probe) unexpectedly crossed the \(testCase.scenario.rawValue) fixture boundary."
                    )
                } catch let error as DiscourseError {
                    #expect(error == testCase.expectedError)
                } catch {
                    Issue.record("\(probe) returned an unexpected error: \(error)")
                }
            }

            let snapshot = container.isolation.snapshot()
            #expect(snapshot.externalRequests.isEmpty)
            #expect(
                snapshot.records.map(\.kind)
                    == CommunityWriteProbe.allCases.map(\.mutationKind)
            )
            #expect(
                snapshot.records.allSatisfy {
                    $0.result == .failed(testCase.failureCode)
                }
            )
        }
    }

    @Test("Community reply draft quarantine is root-launchable and survives reconstruction")
    func communityReplyDraftQuarantineIsRootLaunchableAndHermetic() async throws {
        let runID = "wave59-community-reply-draft-quarantine-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureCommunityReplyDraftCorrupt"]
        let first = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let firstViewModel = first.makeCommunityViewModel()

        await firstViewModel.loadTopic(id: CommunityParityFixturePayloads.topicID)
        let firstPost = try #require(firstViewModel.visiblePosts.first)
        await firstViewModel.presentReplyComposer(replyingTo: firstPost)

        #expect(firstViewModel.replyDraftRecoveryState == .quarantined)
        #expect(firstViewModel.isReplyDraftRecoveryPresented)
        #expect(!firstViewModel.isReplyComposerPresented)
        let defaults = try #require(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        let quarantinedBytes = try #require(
            defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey)
        )
        let firstRecords = await first.communityMutationRecorder.recordedMutations()
        #expect(firstRecords.isEmpty)
        #expect(first.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let reconstructedViewModel = reconstructed.makeCommunityViewModel()
        await reconstructedViewModel.loadTopic(id: CommunityParityFixturePayloads.topicID)
        let reconstructedPost = try #require(reconstructedViewModel.visiblePosts.first)
        await reconstructedViewModel.presentReplyComposer(replyingTo: reconstructedPost)

        #expect(reconstructedViewModel.replyDraftRecoveryState == .quarantined)
        #expect(
            defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey) == quarantinedBytes
        )
        await reconstructedViewModel.resetQuarantinedReplyDrafts()
        #expect(reconstructedViewModel.replyDraftRecoveryState == .available)
        #expect(!reconstructedViewModel.isReplyDraftRecoveryPresented)
        let reconstructedRecords = await reconstructed.communityMutationRecorder
            .recordedMutations()
        #expect(reconstructedRecords.isEmpty)
        #expect(reconstructed.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Community frozen reply remains authoritative over corrupt ordinary draft storage")
    func communityFrozenReplyPrecedesCorruptOrdinaryDraftStorage() async throws {
        let runID = "wave59-community-frozen-reply-quarantine-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureCommunityReplyDraftCorrupt"]
        let container = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let defaults = try #require(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        let unreadableDraftBytes = try #require(
            defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey)
        )
        let frozenAttempt = CommunityMutationAttempt(
            id: "fixture-frozen-reply",
            payload: .reply(
                topicID: CommunityParityFixturePayloads.topicID,
                postNumber: 1,
                raw: "Restore this exact frozen reply."
            ),
            createdAt: UITestDashboardFixture.now
        )
        let pendingStore = UserDefaultsCommunityPendingMutationStore(
            defaults: defaults,
            key: AppContainer.fixtureCommunityPendingMutationKey
        )
        let saveResult = await pendingStore.savePendingMutationRecord(
            CommunityPendingMutationRecord(
                attempt: frozenAttempt,
                recovery: .requestNotSent
            )
        )
        #expect(saveResult == .stored)

        let viewModel = container.makeCommunityViewModel()
        await viewModel.loadTopic(id: CommunityParityFixturePayloads.topicID)
        let firstPost = try #require(viewModel.visiblePosts.first)
        await viewModel.presentReplyComposer(replyingTo: firstPost)

        #expect(viewModel.replyMutationState == .offline(frozenAttempt))
        #expect(viewModel.replyDraft == "Restore this exact frozen reply.")
        #expect(viewModel.replyDestinationPostNumber == 1)
        #expect(viewModel.isReplyComposerPresented)
        #expect(viewModel.replyDraftRecoveryState == .available)
        #expect(
            defaults.data(forKey: AppContainer.fixtureCommunityReplyDraftKey)
                == unreadableDraftBytes
        )
        let records = await container.communityMutationRecorder.recordedMutations()
        #expect(records.isEmpty)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Community pending mutation quarantine blocks every shared mutation family")
    func communityPendingMutationQuarantineBlocksSharedMutationFamilies() async throws {
        let runID = "wave59-community-pending-quarantine-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureCommunityPendingMutationCorrupt"]
        let first = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let firstViewModel = first.makeCommunityViewModel()

        await firstViewModel.loadTopic(id: CommunityParityFixturePayloads.topicID)
        let firstPost = try #require(firstViewModel.visiblePosts.first)
        #expect(firstViewModel.pendingMutationPersistenceRecoveryState == .quarantined)
        #expect(firstViewModel.isPendingMutationRecoveryPresented)

        await firstViewModel.presentReplyComposer(replyingTo: firstPost)
        firstViewModel.updateReplyDraft(
            "This fixture payload must remain local.",
            topicID: CommunityParityFixturePayloads.topicID
        )
        await firstViewModel.submitReply()
        await firstViewModel.toggleLike(for: firstPost)
        await firstViewModel.toggleBookmark(for: firstPost)

        let firstRecords = await first.communityMutationRecorder.recordedMutations()
        #expect(firstRecords.isEmpty)
        let defaults = try #require(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        let quarantinedBytes = try #require(
            defaults.data(forKey: AppContainer.fixtureCommunityPendingMutationKey)
        )
        #expect(first.isolation.snapshot().externalRequests.isEmpty)

        let reconstructed = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let reconstructedViewModel = reconstructed.makeCommunityViewModel()
        await reconstructedViewModel.loadTopic(id: CommunityParityFixturePayloads.topicID)

        #expect(reconstructedViewModel.pendingMutationPersistenceRecoveryState == .quarantined)
        #expect(
            defaults.data(forKey: AppContainer.fixtureCommunityPendingMutationKey)
                == quarantinedBytes
        )
        await reconstructedViewModel.resetQuarantinedPendingMutations()
        #expect(reconstructedViewModel.pendingMutationPersistenceRecoveryState == .available)
        #expect(!reconstructedViewModel.isPendingMutationRecoveryPresented)
        let reconstructedRecords = await reconstructed.communityMutationRecorder
            .recordedMutations()
        #expect(reconstructedRecords.isEmpty)
        #expect(reconstructed.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Community editing root flags fail or reconcile locally")
    func communityEditingNegativeAndAmbiguousContractsRemainHermetic() async throws {
        enum ExpectedFailure {
            case corruptLedger
            case offline
            case rateLimited
            case permissionDenied
            case serverError
            case ambiguousNotAccepted
        }
        let cases: [(flag: String, expected: ExpectedFailure)] = [
            ("-FixtureCommunityEditCorruptLedger", .corruptLedger),
            ("-FixtureCommunityEditOfflineOnce", .offline),
            ("-FixtureCommunityEditRateLimitedOnce", .rateLimited),
            ("-FixtureCommunityEditPermissionDeniedOnce", .permissionDenied),
            ("-FixtureCommunityEditServerErrorOnce", .serverError),
            ("-FixtureCommunityEditResponseLostNotAcceptedOnce", .ambiguousNotAccepted)
        ]

        for testCase in cases {
            let runID = "wave23-edit-\(UUID().uuidString)"
            defer { removeFixtureStores(runID: runID) }
            let container = makeFixtureContainer(
                runID: runID,
                extraArguments: [testCase.flag]
            )
            let editing = container.makeCommunityViewModel().editing
            await preparePostEditing(editing)
            await editing.submit()

            let records = await container.communityEditingRecorder.recordedEditingMutations()
            let requestCount = await container.communityEditingRecorder.editingRequestCount()
            switch testCase.expected {
            case .corruptLedger:
                #expect(editing.state == .corruptLedger)
                #expect(records.isEmpty)
                #expect(requestCount == 0)
            case .offline:
                guard case .offline(let attempt) = editing.state else {
                    Issue.record("Expected offline editing state for \(testCase.flag).")
                    continue
                }
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .rateLimited:
                guard case .rateLimited(let attempt, let retryAt) = editing.state else {
                    Issue.record("Expected rate-limited editing state for \(testCase.flag).")
                    continue
                }
                #expect(retryAt > attempt.createdAt)
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .permissionDenied:
                #expect(editing.state == .permissionDenied)
                #expect(records.count == 1)
                #expect(requestCount == 1)
            case .serverError:
                guard case .serverError(let attempt, let statusCode) = editing.state else {
                    Issue.record("Expected server-error editing state for \(testCase.flag).")
                    continue
                }
                #expect(statusCode == 503)
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
            case .ambiguousNotAccepted:
                guard case .ambiguous(let attempt) = editing.state else {
                    Issue.record("Expected ambiguous editing state for \(testCase.flag).")
                    continue
                }
                #expect(records.map(\.attempt) == [attempt])
                #expect(requestCount == 1)
                await editing.reconcile()
                guard case .retryable(let reconciledAttempt, _) = editing.state else {
                    Issue.record("A locally proven absent edit must become retryable.")
                    continue
                }
                #expect(reconciledAttempt == attempt)
            }
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }

        try await verifyAcceptedEditingResponseLossReconcilesWithoutRedispatch()
    }

    private func verifyAcceptedTopicResponseLossReconcilesWithoutRedispatch() async throws {
        let runID = "wave23-topic-accepted-loss-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureCommunityTopicCreateResponseLostAcceptedOnce"]
        let first = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let firstTopicCreation = first.makeCommunityViewModel().topicCreation
        await prepareTopicCreation(firstTopicCreation)
        await firstTopicCreation.submit()
        guard case .ambiguous(let frozenAttempt) = firstTopicCreation.state else {
            Issue.record("Accepted topic response loss must remain ambiguous before reconciliation.")
            return
        }
        let firstRequestCount = await first.communityTopicCreationRecorder
            .topicCreationRequestCount()
        #expect(firstRequestCount == 1)
        #expect(first.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let relaunchedTopicCreation = relaunched.makeCommunityViewModel().topicCreation
        await relaunchedTopicCreation.present(
            selectedCategoryID: nil,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        #expect(relaunchedTopicCreation.state == .ambiguous(frozenAttempt))
        await relaunchedTopicCreation.reconcile()
        guard case .succeeded(let reconciledAttempt, _) = relaunchedTopicCreation.state else {
            Issue.record("Accepted topic response loss must reconcile locally.")
            return
        }
        #expect(reconciledAttempt == frozenAttempt)
        let relaunchedRequestCount = await relaunched.communityTopicCreationRecorder
            .topicCreationRequestCount()
        #expect(relaunchedRequestCount == 0)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    private func verifyAcceptedEditingResponseLossReconcilesWithoutRedispatch() async throws {
        let runID = "wave23-edit-accepted-loss-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let arguments = ["-FixtureCommunityEditResponseLostAcceptedOnce"]
        let first = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let firstEditing = first.makeCommunityViewModel().editing
        await preparePostEditing(firstEditing)
        await firstEditing.submit()
        guard case .ambiguous(let frozenAttempt) = firstEditing.state else {
            Issue.record("Accepted editing response loss must remain ambiguous before reconciliation.")
            return
        }
        let firstRequestCount = await first.communityEditingRecorder.editingRequestCount()
        #expect(firstRequestCount == 1)
        #expect(first.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let relaunched = makeFixtureContainer(runID: runID, extraArguments: arguments)
        let relaunchedEditing = relaunched.makeCommunityViewModel().editing
        await preparePostEditing(relaunchedEditing)
        #expect(relaunchedEditing.state == .ambiguous(frozenAttempt))
        await relaunchedEditing.reconcile()
        guard case .succeeded(let reconciledAttempt, let result) = relaunchedEditing.state else {
            Issue.record("Accepted editing response loss must reconcile locally.")
            return
        }
        #expect(reconciledAttempt == frozenAttempt)
        #expect(result.target == .post(id: 1))
        let relaunchedRequestCount = await relaunched.communityEditingRecorder
            .editingRequestCount()
        #expect(relaunchedRequestCount == 0)
        #expect(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeFixtureContainer(
        scenario: FixtureAccountScenario = .activeMidLevel,
        runID: String,
        extraArguments: [String] = []
    ) -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: scenario) + extraArguments,
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Fixture arguments must never request a production runtime.")
            }
        )
        guard let container = runtime.container as? UITestDashboardAppContainer else {
            preconditionFailure("Fixture arguments must construct UITestDashboardAppContainer.")
        }
        return container
    }

    private func verifyCachedContinuation(
        arguments: [String],
        expectedState: CachedContinuationState,
        isEligible: Bool
    ) {
        let runID = "wave38-cache-\(UUID().uuidString)"
        defer { removeFixtureStores(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: rootArguments(scenario: .offline) + arguments,
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                preconditionFailure("Cached fixture roots must never build production.")
            }
        )
        let policy = runtime.cachedContinuationPolicy()

        #expect(policy.isEligible == isEligible)
        #expect(policy.state == expectedState)
        if expectedState == .fresh || expectedState == .stale {
            #expect(policy.snapshot != nil)
        } else {
            #expect(policy.snapshot == nil)
        }
        #expect(policy.limitations.isEmpty == false)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    private func rootArguments(scenario: FixtureAccountScenario) -> [String] {
        [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario",
            scenario.rawValue
        ]
    }

    private func prepareTopicCreation(
        _ topicCreation: CommunityTopicCreationViewModel
    ) async {
        await topicCreation.present(
            selectedCategoryID: 7,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        topicCreation.updateTitle("Frozen fixture topic")
        topicCreation.updateBody("This root fixture mutation must remain local.")
    }

    private func preparePostEditing(_ editing: CommunityEditingViewModel) async {
        await editing.present(
            subject: .post(
                id: 1,
                originalRawBody: "Original fixture body.",
                canEdit: true
            ),
            availableCategories: []
        )
        editing.updatePostBody("Frozen edited fixture body.")
    }

    private func completeExtraStudyQueue(_ viewModel: ExtraStudyViewModel) throws {
        while viewModel.isStudying {
            let subject = try #require(viewModel.currentSubject)
            let subjectID = subject.id
            viewModel.userAnswer = try #require(
                subject.primaryMeaning ?? subject.acceptedMeanings.first
            )
            viewModel.submitAnswer()
            #expect(viewModel.feedback == .correct)
            guard viewModel.feedback == .correct else {
                Issue.record("The fixture primary meaning must complete the meaning prompt.")
                return
            }
            viewModel.continueAfterFeedback()

            if viewModel.isStudying,
               viewModel.currentSubject?.id == subjectID,
               viewModel.questionType == .reading {
                let readingSubject = try #require(viewModel.currentSubject)
                viewModel.userAnswer = try #require(
                    readingSubject.primaryReading ?? readingSubject.acceptedReadings.first
                )
                viewModel.submitAnswer()
                #expect(viewModel.feedback == .correct)
                guard viewModel.feedback == .correct else {
                    Issue.record("The fixture primary reading must complete the reading prompt.")
                    return
                }
                viewModel.continueAfterFeedback()
            }
        }
    }

    private func removeFixtureStores(runID: String) {
        let names = [
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ]
        for name in names {
            UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
        }
    }
}
