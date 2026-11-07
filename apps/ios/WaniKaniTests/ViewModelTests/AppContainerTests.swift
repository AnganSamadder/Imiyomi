import XCTest
import SwiftUI
import UIKit
@testable import WaniKani
@testable import WaniKaniCore

private actor HeldStudyMaterialNetworkClient: NetworkClient {
    private let materials: [StudyMaterial]
    private var capturedEndpoint: Endpoint?
    private var requestStarted = false
    private var requestStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var isReleased = false
    private var requestCount = 0

    init(materials: [StudyMaterial]) {
        self.materials = materials
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        requestCount += 1
        capturedEndpoint = endpoint
        requestStarted = true
        requestStartWaiters.forEach { $0.resume() }
        requestStartWaiters.removeAll()

        if !isReleased {
            await withCheckedContinuation { continuation in
                releaseContinuation = continuation
            }
        }

        let response = CollectionEnvelope<StudyMaterial>(
            object: "collection",
            url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: materials.count,
            dataUpdatedAt: nil,
            data: materials
        )
        guard let typedResponse = response as? T else {
            throw NSError(
                domain: "HeldStudyMaterialNetworkClient",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Expected \(T.self), received CollectionEnvelope<StudyMaterial>."
                ]
            )
        }
        return typedResponse
    }

    func waitUntilRequestStarted() async {
        if requestStarted { return }
        await withCheckedContinuation { continuation in
            requestStartWaiters.append(continuation)
        }
    }

    func release() {
        isReleased = true
        releaseContinuation?.resume()
        releaseContinuation = nil
    }

    func capturedPath() -> String? { capturedEndpoint?.path }
    func capturedMethod() -> String? { capturedEndpoint?.method.rawValue }
    func capturedSubjectIDs() -> String? { capturedEndpoint?.queryParameters["subject_ids"] }
    func capturedRequestCount() -> Int { requestCount }
}

private actor HeldCommunityCooldownCompletion {
    private var isHeld = false
    private var isReleased = false
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func holdUntilReleased() async {
        isHeld = true
        heldWaiters.forEach { $0.resume() }
        heldWaiters.removeAll()
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            releaseContinuation = continuation
        }
    }

    func waitUntilHeld() async {
        if isHeld { return }
        await withCheckedContinuation { continuation in
            heldWaiters.append(continuation)
        }
    }

    func release() {
        isReleased = true
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private struct TestCommunityFeedCooldownAuthorityState: Codable {
    let version: Int
    let generations: [String: UInt64]
}

private actor FixtureProgressRepository: ProgressRepositoryProtocol {
    let snapshot: ProgressSnapshot

    init(snapshot: ProgressSnapshot) {
        self.snapshot = snapshot
    }

    func fetchProgress(now _: Date) async throws -> ProgressSnapshot { snapshot }
}

private enum RootFactory: String, CaseIterable, Hashable {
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
    case communityRepository
    case communityViewModel
    case communitySessionViewModel
    case reviewPresentation
    case audioPlayback
    case externalNetworkClient
}

private final class RootFactoryRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var factories: Set<RootFactory> = []
    private var counts: [RootFactory: Int] = [:]

    func record(_ factory: RootFactory) {
        lock.lock()
        factories.insert(factory)
        counts[factory, default: 0] += 1
        lock.unlock()
    }

    func snapshot() -> Set<RootFactory> {
        lock.lock()
        defer { lock.unlock() }
        return factories
    }

    func count(for factory: RootFactory) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return counts[factory, default: 0]
    }
}

private final class FixtureReviewClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(date: Date) {
        self.date = date
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        date.addTimeInterval(interval)
        lock.unlock()
    }
}

private final class SendableUserDefaultsBox: @unchecked Sendable {
    let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }
}

private final class SendableTokenBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: String

    init(_ value: String) {
        self.value = value
    }

    func read() -> String {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func write(_ value: String) {
        lock.lock()
        self.value = value
        lock.unlock()
    }
}

private struct ForwardingFactoryProbe: AppContainerProtocol {
    let base: any AppContainerProtocol
    let recorder: RootFactoryRecorder

    var routeCatalog: [AppRouteDescriptor] { base.routeCatalog }
    var runtimeDependencyMode: RuntimeDependencyMode { base.runtimeDependencyMode }

    @MainActor
    func makeDashboardViewModel() -> DashboardHomeViewModel {
        recorder.record(.dashboard)
        return base.makeDashboardViewModel()
    }

    @MainActor
    func makeReviewsViewModel(
        effectLifecycle: ReviewSessionEffectLifecycle
    ) -> ReviewSessionViewModel {
        recorder.record(.reviews)
        return base.makeReviewsViewModel(effectLifecycle: effectLifecycle)
    }

    @MainActor
    func makeLessonsViewModel() -> LessonSessionViewModel {
        recorder.record(.lessons)
        return base.makeLessonsViewModel()
    }

    @MainActor
    func makeLessonContentReplayViewModel(
        request: LessonContentReplayRequest
    ) -> LessonSessionViewModel {
        recorder.record(.lessonContentReplay)
        return base.makeLessonContentReplayViewModel(request: request)
    }

    @MainActor
    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int? {
        base.restoredLessonContentReplaySubjectID(orderedSubjectIDs: orderedSubjectIDs)
    }

    @MainActor
    func saveLessonContentReplayPosition(
        subjectID: Int?,
        orderedSubjectIDs: [Int]
    ) {
        base.saveLessonContentReplayPosition(
            subjectID: subjectID,
            orderedSubjectIDs: orderedSubjectIDs
        )
    }

    @MainActor
    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel {
        recorder.record(.progress)
        return base.makeProgressOverviewViewModel()
    }

    @MainActor
    func makeSettingsHubViewModel() -> SettingsHubViewModel {
        recorder.record(.settings)
        return base.makeSettingsHubViewModel()
    }

    @MainActor
    func currentSettingsEntitlementSourceState() -> WaniKaniEntitlementSourceState? {
        base.currentSettingsEntitlementSourceState()
    }

    @MainActor
    func makeExtraStudyViewModel() -> ExtraStudyViewModel {
        recorder.record(.extraStudy)
        return base.makeExtraStudyViewModel()
    }

    @MainActor
    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel {
        recorder.record(.subjectCatalog)
        return base.makeSubjectCatalogViewModel()
    }

    @MainActor
    func makeSubjectSearchViewModel() -> SubjectSearchViewModel {
        recorder.record(.subjectSearch)
        return base.makeSubjectSearchViewModel()
    }

    @MainActor
    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel {
        recorder.record(.subjectDetail)
        return base.makeSubjectDetailViewModel(subjectID: subjectID)
    }

    @MainActor
    func makeCommunityRepository() -> CommunityRepositoryProtocol {
        recorder.record(.communityRepository)
        return base.makeCommunityRepository()
    }

    @MainActor
    func makeCommunityViewModel() -> CommunityHubViewModel {
        recorder.record(.communityViewModel)
        return base.makeCommunityViewModel()
    }

    @MainActor
    func makeCommunitySessionViewModel() -> CommunitySessionViewModel {
        recorder.record(.communitySessionViewModel)
        return base.makeCommunitySessionViewModel()
    }

    @MainActor
    func handleCommunityAuthorizationBoundary(
        _ intent: CommunityAuthorizationBoundaryIntent
    ) {
        base.handleCommunityAuthorizationBoundary(intent)
    }

    @MainActor
    func handleCommunityRevocationBoundary(
        _ intent: CommunityRevocationBoundaryIntent
    ) {
        base.handleCommunityRevocationBoundary(intent)
    }

    @MainActor
    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies {
        recorder.record(.reviewPresentation)
        return base.makeReviewPresentationDependencies()
    }

    @MainActor
    func makeAudioPlaybackService() -> AudioPlaybackService {
        recorder.record(.audioPlayback)
        return base.makeAudioPlaybackService()
    }

    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient {
        recorder.record(.externalNetworkClient)
        return base.makeExternalEffectsNetworkClient()
    }
}

@MainActor
final class AppContainerTests: XCTestCase {
    private var generatedFixtureSuiteNames: Set<String> = []

    override func tearDown() {
        for suiteName in generatedFixtureSuiteNames {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        generatedFixtureSuiteNames.removeAll()
        super.tearDown()
    }

    func test_fixtureSilentAudioAsset_whenMissing_createsReadableValidatedLocalFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: false
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let writer = FixtureSilentAudioAssetWriter(directory: directory)
        let url = try writer.url(filename: "fixture.wav")

        XCTAssertTrue(url.isFileURL)
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: url.path))
        XCTAssertEqual(try Data(contentsOf: url).count, 48_044)
    }

    func test_fixtureSilentAudioAsset_whenTargetIsDirectory_failsBeforePlayback() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-audio-\(UUID().uuidString)", isDirectory: true)
        let invalidTarget = directory.appendingPathComponent("fixture.wav", isDirectory: true)
        try FileManager.default.createDirectory(
            at: invalidTarget,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertThrowsError(
            try FixtureSilentAudioAssetWriter(directory: directory)
                .url(filename: "fixture.wav")
        ) { error in
            XCTAssertEqual(error as? FixtureSilentAudioAssetError, .nonRegularFile)
        }
    }

    func test_fixtureSilentAudioAsset_whenCachedSamplesAreNotSilent_failsClosed() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = FixtureSilentAudioAssetWriter(directory: directory)
        let url = try writer.url(filename: "fixture.wav")
        var corrupted = try Data(contentsOf: url)
        corrupted[corrupted.index(before: corrupted.endIndex)] = 1
        try corrupted.write(to: url, options: .atomic)

        XCTAssertThrowsError(try writer.url(filename: "fixture.wav")) { error in
            XCTAssertEqual(error as? FixtureSilentAudioAssetError, .invalidContents)
        }
    }

    func test_fixtureSilentAudioAsset_whenCachedHeaderIsInvalid_failsClosed() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("fixture.wav", isDirectory: false)
        try Data(repeating: 0, count: 48_044).write(to: url)

        XCTAssertThrowsError(
            try FixtureSilentAudioAssetWriter(directory: directory).url(filename: "fixture.wav")
        ) { error in
            XCTAssertEqual(error as? FixtureSilentAudioAssetError, .invalidContents)
        }
    }

    func test_fixtureSilentAudioAsset_whenCachedTargetIsSymlink_failsBeforeRead() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent("target.wav", isDirectory: false)
        let link = directory.appendingPathComponent("fixture.wav", isDirectory: false)
        try Data(repeating: 0, count: 48_044).write(to: target)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        XCTAssertThrowsError(
            try FixtureSilentAudioAssetWriter(directory: directory).url(filename: "fixture.wav")
        ) { error in
            XCTAssertEqual(error as? FixtureSilentAudioAssetError, .nonRegularFile)
        }
    }

    func test_sessionManager_clearSession_clearsCacheManifestWithAccountData() throws {
        let suiteName = "cache-manifest-clear-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.cachedAccountManifestData = Data("opaque-manifest".utf8)
        let session = SessionManager(
            persistenceManager: PersistenceManager(inMemory: true),
            preferencesManager: preferences
        )

        try session.clearSession()
        try session.clearSession()

        XCTAssertNil(preferences.cachedAccountManifestData)
    }

    func test_settingsSyncFreshnessAuthority_onlyPublishesAccountVerifiedCacheState() throws {
        let successfulSyncAt = Date(timeIntervalSince1970: 1_787_321_000)
        let snapshot = CachedReadOnlyAccountSnapshot(
            currentLevel: 12,
            subjectCount: 1,
            assignmentCount: 1,
            successfulSyncAt: successfulSyncAt,
            subjects: [
                CachedSubjectDisplay(
                    id: 301,
                    object: "vocabulary",
                    characters: "部屋",
                    primaryMeaning: "Room"
                )
            ]
        )
        let verifiedPolicy = CachedContinuationPolicy(
            state: .fresh,
            lastSyncDate: successfulSyncAt,
            limitations: [],
            snapshot: snapshot
        )

        let verified = try XCTUnwrap(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-scope",
            cachedContinuationPolicy: verifiedPolicy,
            legacyLastSyncDate: successfulSyncAt
        ))
        guard case let .synchronized(context, resolvedDate) = verified else {
            return XCTFail("Expected an account-scoped synchronized state.")
        }
        XCTAssertEqual(context.namespace, "opaque-account-scope")
        XCTAssertEqual(resolvedDate, successfulSyncAt)

        let missingPolicy = CachedContinuationPolicy.unavailable
        let neverSynced = try XCTUnwrap(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-scope",
            cachedContinuationPolicy: missingPolicy,
            legacyLastSyncDate: nil
        ))
        guard case .neverSynced = neverSynced else {
            return XCTFail("Expected a never-synchronized account state.")
        }
        XCTAssertNil(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-scope",
            cachedContinuationPolicy: missingPolicy,
            legacyLastSyncDate: successfulSyncAt
        ))

        let wrongAccountPolicy = CachedContinuationPolicy(
            state: .wrongAccount,
            lastSyncDate: successfulSyncAt,
            limitations: [],
            snapshot: nil
        )
        XCTAssertNil(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-scope",
            cachedContinuationPolicy: wrongAccountPolicy,
            legacyLastSyncDate: successfulSyncAt
        ))
    }

    func test_settingsSyncFreshnessAuthority_matchingFailureOverridesOnlyItsAccount() throws {
        let successfulSyncAt = Date(timeIntervalSince1970: 1_787_321_000)
        let snapshot = CachedReadOnlyAccountSnapshot(
            currentLevel: 12,
            subjectCount: 1,
            assignmentCount: 1,
            successfulSyncAt: successfulSyncAt,
            subjects: []
        )
        let policy = CachedContinuationPolicy(
            state: .fresh,
            lastSyncDate: successfulSyncAt,
            limitations: [],
            snapshot: snapshot
        )
        let failedAttempt = SettingsSyncAttemptRecord(
            accountScope: "opaque-account-a",
            failure: .offline,
            attemptedAt: successfulSyncAt.addingTimeInterval(60)
        )

        let failed = try XCTUnwrap(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-a",
            cachedContinuationPolicy: policy,
            legacyLastSyncDate: successfulSyncAt,
            lastAttempt: failedAttempt
        ))
        guard case let .failedLastAttempt(context, failure, retainedData) = failed else {
            return XCTFail("Expected the matching account failure to win.")
        }
        XCTAssertEqual(context.namespace, "opaque-account-a")
        XCTAssertEqual(failure, .offline)
        XCTAssertEqual(retainedData, .usable(lastSuccessfulSyncAt: successfulSyncAt))

        let otherAccount = try XCTUnwrap(SettingsSyncFreshnessAuthority.resolve(
            accountScope: "opaque-account-b",
            cachedContinuationPolicy: policy,
            legacyLastSyncDate: successfulSyncAt,
            lastAttempt: failedAttempt
        ))
        guard case .synchronized = otherAccount else {
            return XCTFail("Another account must not inherit the failed attempt.")
        }
    }

    func test_settingsSyncAttemptStore_rejectsWrongAccountAndClearsDurably() throws {
        let suiteName = "settings-sync-attempt-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let store = UserDefaultsSettingsSyncAttemptStore(
            defaults: defaults,
            key: "settings-sync-attempt"
        )
        let record = SettingsSyncAttemptRecord(
            accountScope: "opaque-account-a",
            failure: .rateLimited,
            attemptedAt: Date(timeIntervalSince1970: 1_787_321_200)
        )

        store.save(record)
        XCTAssertEqual(store.load(accountScope: "opaque-account-a"), record)
        XCTAssertNil(store.load(accountScope: "opaque-account-b"))

        store.clear()
        XCTAssertNil(store.load(accountScope: "opaque-account-a"))
    }

    func test_fixtureSettingsFreshness_scenariosExposeDeterministicLocalStates() throws {
        let expectations: [(FixtureAccountScenario, SettingsSyncFreshnessState)] = [
            (.newUser, .neverSynced),
            (.activeMidLevel, .fresh),
            (.offline, .failedLastAttempt),
            (.serverError, .failedLastAttempt),
            (.rateLimited, .failedLastAttempt)
        ]

        for (scenario, expectedState) in expectations {
            let container = makeFixtureContainer(scenario: scenario)
            let presentation = try XCTUnwrap(
                container.makeSettingsHubViewModel().syncFreshnessPresentation,
                "Expected fixture freshness for \(scenario.rawValue)."
            )
            XCTAssertEqual(presentation.state, expectedState)
            XCTAssertEqual(presentation.accountNamespace, container.subjectNavigationAccountScope())
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureCommunityAdvancedSearch_recordsAndRestoresWithoutExternalAccess() async throws {
        let runID = "fixture-community-advanced-search-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .communityLoaded, runID: runID)
        let first = container.makeCommunityViewModel()
        first.setSearchQuery("kanji")
        first.setAdvancedSearchExpanded(true)
        first.setAdvancedSearchAuthor("alice")

        await first.search()
        let recorded = await container.communityAdvancedSearchRequestRecorder.recordedRequests()
        XCTAssertEqual(recorded.count, 1)
        XCTAssertEqual(recorded.first?.query, "kanji")
        XCTAssertEqual(recorded.first?.authorUsername, "alice")

        let relaunched = makeFixtureContainer(
            scenario: .communityLoaded,
            runID: runID
        ).makeCommunityViewModel()
        await relaunched.restoreAdvancedSearchState()

        XCTAssertEqual(relaunched.searchQuery, "kanji")
        XCTAssertTrue(relaunched.isAdvancedSearchExpanded)
        XCTAssertEqual(relaunched.advancedSearchFilters.authorInput, "alice")
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunitySearch_whenRootReconstructs_restoresPageTwoAndRequestsPageThreeOffline() async throws {
        let runID = "fixture-community-search-relaunch-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        var productionBuilds = 0
        let firstArguments = [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue,
            "-FixtureCommunitySearchPaged"
        ]
        let firstRuntime = RootAppRuntime.make(
            arguments: firstArguments,
            environment: environment,
            makeProductionRuntime: {
                productionBuilds += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "unused-production-spy-1"]
                )
            }
        )
        let first = firstRuntime.container.makeCommunityViewModel()
        first.searchQuery = "fixture paged search"
        await first.search()
        await first.loadMoreSearchResults()

        XCTAssertEqual(first.searchResultCount, 2)
        XCTAssertTrue(first.searchHasMoreResults)
        XCTAssertTrue(try XCTUnwrap(firstRuntime.fixtureIsolation).snapshot().externalRequests.isEmpty)

        let secondArguments = [
            "-FixtureAccount",
            "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", FixtureAccountScenario.communityOffline.rawValue,
            "-FixtureCommunitySearchPaged"
        ]
        let reconstructedRuntime = RootAppRuntime.make(
            arguments: secondArguments,
            environment: environment,
            makeProductionRuntime: {
                productionBuilds += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "unused-production-spy-2"]
                )
            }
        )
        let reconstructed = reconstructedRuntime.container.makeCommunityViewModel()
        reconstructed.searchQuery = "fixture paged search"
        await reconstructed.search()

        XCTAssertEqual(reconstructed.searchResultCount, 2)
        XCTAssertTrue(reconstructed.searchHasMoreResults)
        XCTAssertEqual(reconstructed.searchPaginationState, .idle)

        await reconstructed.loadMoreSearchResults()
        let isolation = try XCTUnwrap(reconstructedRuntime.fixtureIsolation).snapshot()
        let searchPages = isolation.events.compactMap { event in
            event.kind == .communitySearchPageRead ? event.resource : nil
        }

        XCTAssertEqual(reconstructed.searchPaginationState, .offline)
        XCTAssertEqual(searchPages, ["fixture paged search:1", "fixture paged search:3"])
        XCTAssertTrue(isolation.externalRequests.isEmpty)
        XCTAssertEqual(productionBuilds, 0)
    }

    func test_fixtureCommunitySearch_whenSnapshotVersionIsUnsupported_failsClosedOffline() async throws {
        let runID = "fixture-community-search-version-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.formUnion([
            accountSuiteName,
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let loadedRuntime = RootAppRuntime.fixture(
            scenario: .communityLoaded,
            arguments: [
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureCommunitySearchPaged"
            ],
            environment: environment
        )
        let loaded = loadedRuntime.container.makeCommunityViewModel()
        loaded.searchQuery = "fixture paged search"
        await loaded.search()

        let defaults = try XCTUnwrap(UserDefaults(suiteName: accountSuiteName))
        let key = AppContainer.fixtureCommunitySearchSnapshotKey
        let encoded = try XCTUnwrap(defaults.data(forKey: key))
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object["version"] = 999
        defaults.set(
            try JSONSerialization.data(withJSONObject: object),
            forKey: key
        )

        let offlineRuntime = RootAppRuntime.fixture(
            scenario: .communityOffline,
            arguments: [
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureCommunitySearchPaged"
            ],
            environment: environment
        )
        let offline = offlineRuntime.container.makeCommunityViewModel()
        offline.searchQuery = "fixture paged search"
        await offline.search()

        XCTAssertEqual(offline.state, .offline)
        XCTAssertEqual(offline.searchResultCount, 0)
        XCTAssertFalse(offline.searchHasMoreResults)
        XCTAssertNil(defaults.data(forKey: key))
        XCTAssertTrue(try XCTUnwrap(offlineRuntime.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_fixtureRuntime_externalHandoffModesStayHermeticAndDeterministic() throws {
        let modes: [(argument: String?, expected: FixtureExternalHandoffDisposition)] = [
            (nil, .handled),
            ("-FixtureExternalHandoffDiscarded", .discarded),
            ("-FixtureExternalHandoffRejected", .rejected)
        ]

        for (index, mode) in modes.enumerated() {
            let runID = "fixture-handoff-\(index)-\(UUID().uuidString)"
            let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
            let themeSuiteName = "WaniKani.Fixtures.Theme.\(runID)"
            generatedFixtureSuiteNames.formUnion([accountSuiteName, themeSuiteName])
            var arguments = ["-FixtureAccount", "-FixtureAccountAuthenticated"]
            if let argument = mode.argument {
                arguments.append(argument)
            }

            var productionRuntimeBuildCount = 0
            let runtime = RootAppRuntime.make(
                arguments: arguments,
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
                makeProductionRuntime: {
                    productionRuntimeBuildCount += 1
                    return RootAppRuntime.fixture(
                        scenario: .activeMidLevel,
                        arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                        environment: ["WANIKANI_UI_TEST_RUN_ID": "unused-production-spy"]
                    )
                }
            )

            XCTAssertTrue(runtime.isFixture)
            XCTAssertEqual(productionRuntimeBuildCount, 0)
            XCTAssertEqual(runtime.fixtureExternalHandoffDisposition, mode.expected)
            XCTAssertTrue(try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureCommunityLoaded_navigationAndLinkPayloadIsReachableWithoutTransport() async throws {
        let runID = "fixture-community-navigation-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let runtime = RootAppRuntime.fixture(
            scenario: .communityLoaded,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let repository = runtime.container.makeCommunityRepository()

        let page = try await repository.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        let firstTopic = try XCTUnwrap(page.topics.first)
        let detail = try await repository.fetchTopic(id: firstTopic.id)
        let post = try XCTUnwrap(detail.posts.first)
        let links = CommunityPostLinkExtractor.links(from: post.cookedHTML)

        XCTAssertEqual(firstTopic.id, CommunityParityFixturePayloads.topicID)
        XCTAssertEqual(detail.relatedTopics.map(\.id), CommunityParityFixturePayloads.relatedTopicIDs)
        XCTAssertEqual(detail.relatedTopics.count, 7)
        XCTAssertEqual(links.count, 10, "Two additional controls belong to nested disclosures, not the root group.")
        XCTAssertTrue(links.contains { $0.destination == .topic(topicID: 9101, postNumber: 2) })
        XCTAssertTrue(links.contains { $0.destination == .rejected })
        XCTAssertTrue(try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_communityNavigationOwner_whenRecreated_restoresExactScopeAndRevokesClearedWriters() throws {
        let directory = FileManager().temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("community-owner-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager().removeItem(at: directory) }
        let owner = CommunityNavigationStorageOwner(directoryURL: directory)
        let first = owner.store(scope: "account-a")
        guard first.isDurable else {
            XCTFail(owner.preparationFailureDiagnostic ?? "No directory diagnostic")
            return
        }
        let bytes = Data("saved topic path".utf8)
        XCTAssertTrue(first.saveData(bytes))
        let recreated = CommunityNavigationStorageOwner(directoryURL: directory)
        XCTAssertEqual(recreated.store(scope: "account-a").loadData(), bytes)
        XCTAssertNil(recreated.store(scope: "account-b").loadData())
        recreated.revoke() // Models the ended process; only the live owner may write.

        try owner.clear()
        XCTAssertFalse(first.isDurable)
        XCTAssertFalse(first.saveData(Data("stale write".utf8)))
        XCTAssertFalse(first.removeData())
        XCTAssertTrue(try FileManager().contentsOfDirectory(atPath: directory.path).isEmpty)
        let current = owner.store(scope: "account-a")
        XCTAssertTrue(current.saveData(bytes))
        XCTAssertFalse(first.saveData(Data("old epoch".utf8)))
        XCTAssertEqual(current.loadData(), bytes)
    }

    func test_communityNavigationOwner_whenParentBlockedOrSymlinked_failsClosed() throws {
        let parent = FileManager().temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("community-parent-\(UUID().uuidString)", isDirectory: true)
        try FileManager().createDirectory(at: parent, withIntermediateDirectories: false)
        defer { try? FileManager().removeItem(at: parent) }
        let blocker = parent.appendingPathComponent("blocked")
        let bytes = Data("preserve unrelated object".utf8)
        try bytes.write(to: blocker)
        let blocked = CommunityNavigationStorageOwner(directoryURL: blocker.appendingPathComponent("child"))
        XCTAssertFalse(blocked.store(scope: "account").isDurable)
        XCTAssertFalse(blocked.store(scope: "account").saveData(Data([1])))
        XCTAssertThrowsError(try blocked.clear())
        XCTAssertEqual(try Data(contentsOf: blocker), bytes)

        let target = parent.appendingPathComponent("target", isDirectory: true)
        try FileManager().createDirectory(at: target, withIntermediateDirectories: false)
        let link = parent.appendingPathComponent("link", isDirectory: true)
        try FileManager().createSymbolicLink(at: link, withDestinationURL: target)
        let linked = CommunityNavigationStorageOwner(directoryURL: link.appendingPathComponent("child"))
        XCTAssertFalse(linked.store(scope: "account").saveData(Data([2])))
        XCTAssertThrowsError(try linked.clear())
        XCTAssertTrue(try FileManager().contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func test_communityNavigationOwner_whenFixtureSaveFailsOnce_preservesCommittedFileBeforeRetry() throws {
        let directory = FileManager().temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("community-save-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager().removeItem(at: directory) }
        let original = CommunityNavigationStorageOwner(directoryURL: directory)
        let oldBytes = Data("original parent path".utf8)
        let initialStore = original.store(scope: "fixture-run")
        guard initialStore.isDurable else {
            XCTFail(original.preparationFailureDiagnostic ?? "No directory diagnostic")
            return
        }
        XCTAssertTrue(initialStore.saveData(oldBytes))
        original.revoke()
        let owner = CommunityNavigationStorageOwner(directoryURL: directory, failFirstSave: true)
        let store = owner.store(scope: "fixture-run")
        let newBytes = Data("new child path".utf8)
        XCTAssertFalse(store.saveData(newBytes))
        XCTAssertEqual(store.loadData(), oldBytes)
        XCTAssertTrue(store.saveData(newBytes))
        XCTAssertEqual(store.loadData(), newBytes)
    }

    func test_fixtureCommunityNavigation_whenRelaunchedAndSignedOut_restoresThenRejectsRetainedViewModelWrites() async throws {
        let runID = "community-path-root-\(UUID().uuidString)"
        let arguments = ["-FixtureAccount", "-FixtureAccountAuthenticated"]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_NETWORK_DENY_ALL": "1"]
        let first = RootAppRuntime.fixture(scenario: .communityLoaded, arguments: arguments, environment: environment)
        let firstContainer = try XCTUnwrap(first.container as? UITestDashboardAppContainer)
        let stale = first.container.makeCommunityViewModel()
        let parent = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 9001, title: "Fixture parent", postsCount: 0))
        let child = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 9101, title: "Fixture child", postsCount: 0), postNumber: 2)
        stale.navigationPath = [.topic(parent)]
        stale.setNavigationFilter(.topReplies, for: parent)
        stale.navigationPath.append(.topic(child))
        XCTAssertNil(stale.navigationPersistenceIssue)
        firstContainer.communityNavigationStorage.revoke()
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)

        let restored = RootAppRuntime.fixture(scenario: .communityLoaded, arguments: arguments, environment: environment)
        defer { restored.disposeFixtureState() }
        let viewModel = restored.container.makeCommunityViewModel()
        XCTAssertEqual(viewModel.navigationPath, [.topic(parent), .topic(child)])
        XCTAssertEqual(viewModel.navigationFilter(for: parent), .topReplies)
        await viewModel.loadNavigationDestination(child)
        XCTAssertEqual(viewModel.topicDetail?.topic.id, 9101)
        XCTAssertEqual(restored.authentication.logout(), .signedOut)
        viewModel.navigationPath = [.topic(parent)]
        viewModel.retryNavigationSave()
        stale.navigationPath = []
        stale.retryNavigationSave()
        XCTAssertEqual(viewModel.navigationPersistenceIssue, .saveFailed)
        let directory = try XCTUnwrap(CommunityNavigationStorageOwner.directory(fixtureRunID: runID))
        XCTAssertTrue(try FileManager().contentsOfDirectory(atPath: directory.path).isEmpty)
        XCTAssertTrue(try XCTUnwrap(restored.fixtureIsolation).snapshot().externalRequests.isEmpty)
        XCTAssertTrue(try XCTUnwrap(first.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityNavigation_whenCleanupFails_keepsIdentityAndUnknownFileUntilRetry() throws {
        let runID = "community-path-cleanup-\(UUID().uuidString)"
        let runtime = RootAppRuntime.fixture(
            scenario: .communityLoaded,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_NETWORK_DENY_ALL": "1"]
        )
        let viewModel = runtime.container.makeCommunityViewModel()
        let topic = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 9001, title: "Fixture parent", postsCount: 0))
        viewModel.navigationPath = [.topic(topic)]
        let directory = try XCTUnwrap(CommunityNavigationStorageOwner.directory(fixtureRunID: runID))
        let unknown = directory.appendingPathComponent("do-not-delete.txt")
        let bytes = Data("unknown local object".utf8)
        try bytes.write(to: unknown)
        defer {
            try? FileManager().removeItem(at: unknown)
            runtime.disposeFixtureState()
        }
        let token = runtime.authentication.apiToken
        XCTAssertEqual(runtime.authentication.logout(), .failed(.accountClear))
        XCTAssertTrue(runtime.authentication.isAuthenticated)
        XCTAssertEqual(runtime.authentication.apiToken, token)
        XCTAssertEqual(try Data(contentsOf: unknown), bytes)
        viewModel.navigationPath = []
        viewModel.retryNavigationSave()
        XCTAssertEqual(viewModel.navigationPersistenceIssue, .saveFailed)
        XCTAssertNotNil(runtime.container.makeCommunityViewModel().navigationPersistenceIssue)
        try FileManager().removeItem(at: unknown)
        XCTAssertEqual(runtime.authentication.logout(), .signedOut)
        viewModel.navigationPath = [.topic(topic)]
        viewModel.retryNavigationSave()
        XCTAssertTrue(try FileManager().contentsOfDirectory(atPath: directory.path).isEmpty)
        XCTAssertTrue(try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityCatalog_whenLoaded_preservesObservedMetadataAndNativePreviewIdentity() async throws {
        let runID = "fixture-community-catalog-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let runtime = RootAppRuntime.fixture(
            scenario: .communityLoaded,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let repository = runtime.container.makeCommunityRepository()

        let categories = try await repository.fetchCategories()
        let root = try XCTUnwrap(categories.first { $0.id == 1 })
        let previews = try XCTUnwrap(root.catalogTopics)

        XCTAssertEqual(root.descriptionText, "Discuss Japanese grammar, reading, and study resources.")
        XCTAssertEqual(root.colorHex, "9D38A7")
        XCTAssertEqual(root.topicCount, 15_214)
        XCTAssertEqual(root.topicsPerWeek, 13)
        XCTAssertEqual(previews.count, 3)
        XCTAssertEqual(previews.map(\.id), [1_001, 1_002, 1_003])
        XCTAssertTrue(previews[0].isPinned)
        XCTAssertTrue(previews[1].isClosed)

        for preview in previews {
            let detail = try await repository.fetchTopic(id: preview.id)
            XCTAssertEqual(detail.topic.id, preview.id)
            XCTAssertEqual(detail.topic.title, preview.title)
        }
        XCTAssertTrue(try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityRelatedNavigation_whenReadsFailOnce_retriesExactChildAndPostWithoutTransport() async throws {
        let runID = "fixture-community-related-retry-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let runtime = RootAppRuntime.fixture(
            scenario: .communityLoaded,
            arguments: [
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureCommunityRelatedTopicOfflineOnce",
                "-FixtureCommunityRelatedPostOfflineOnce"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let repository = runtime.container.makeCommunityRepository()
        let topicID = try XCTUnwrap(CommunityParityFixturePayloads.relatedTopicIDs.first)

        do {
            _ = try await repository.fetchTopic(id: topicID)
            XCTFail("The first related-topic read must fail locally.")
        } catch DiscourseError.transport {
            // Expected deterministic fail-once state.
        }
        let detail = try await repository.fetchTopic(id: topicID)
        XCTAssertEqual(detail.topic.id, topicID)
        XCTAssertEqual(detail.posts.map(\.postNumber), [1])
        XCTAssertGreaterThan(detail.orderedPostIDs.count, detail.posts.count)

        let omittedPostID = try XCTUnwrap(detail.orderedPostIDs.dropFirst().first)
        do {
            _ = try await repository.fetchTopicPosts(topicID: topicID, postIDs: [omittedPostID])
            XCTFail("The first related-post page read must fail locally.")
        } catch DiscourseError.transport {
            // Expected deterministic fail-once state.
        }
        let posts = try await repository.fetchTopicPosts(
            topicID: topicID,
            postIDs: [omittedPostID]
        )
        XCTAssertEqual(posts.map(\.postNumber), [2])
        XCTAssertTrue(try XCTUnwrap(runtime.fixtureIsolation).snapshot().externalRequests.isEmpty)
    }

    func test_fixtureRuntime_whenEveryRootFactoryIsExercised_neverBuildsProductionDependenciesOrAllowsExternalTraffic() async throws {
        let runID = "fixture-isolation-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        let themeSuiteName = "WaniKani.Fixtures.Theme.\(runID)"
        generatedFixtureSuiteNames.formUnion([accountSuiteName, themeSuiteName])
        let accountDefaults = try XCTUnwrap(UserDefaults(suiteName: accountSuiteName))
        let themeDefaults = try XCTUnwrap(UserDefaults(suiteName: themeSuiteName))
        accountDefaults.removePersistentDomain(forName: accountSuiteName)
        themeDefaults.removePersistentDomain(forName: themeSuiteName)

        let priorRunID = ProcessInfo.processInfo.environment["WANIKANI_UI_TEST_RUN_ID"]
        setenv("WANIKANI_UI_TEST_RUN_ID", runID, 1)
        defer {
            if let priorRunID {
                setenv("WANIKANI_UI_TEST_RUN_ID", priorRunID, 1)
            } else {
                unsetenv("WANIKANI_UI_TEST_RUN_ID")
            }
        }
        let violationMarkerURL = try XCTUnwrap(NetworkPolicyViolationRecorder.currentMarkerURL)
        try? FileManager.default.removeItem(at: violationMarkerURL)

        var productionRuntimeBuildCount = 0
        let baseRuntime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount",
                "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-UITesting", "-UITestingAuthenticated"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "unused-production-spy"]
                )
            }
        )
        let factoryRecorder = RootFactoryRecorder()
        let container = ForwardingFactoryProbe(
            base: baseRuntime.container,
            recorder: factoryRecorder
        )
        let fixtureContainer = try XCTUnwrap(
            baseRuntime.container as? UITestDashboardAppContainer
        )
        let runtime = RootAppRuntime(
            authentication: baseRuntime.authentication,
            themeController: baseRuntime.themeController,
            container: container,
            bootstrapper: baseRuntime.bootstrapper,
            tokenValidator: baseRuntime.tokenValidator,
            bootstrapStatus: baseRuntime.bootstrapStatus,
            isFixture: baseRuntime.isFixture,
            fixtureIsolation: baseRuntime.fixtureIsolation,
            startupPolicy: baseRuntime.startupPolicy,
            onboardingProgressStore: baseRuntime.onboardingProgressStore,
            subjectNavigationCoordinator: baseRuntime.subjectNavigationCoordinator,
            subjectNavigationAccountScope: baseRuntime.subjectNavigationAccountScope,
            subjectNavigationCandidates: baseRuntime.subjectNavigationCandidates,
            pendingAuthenticationIntentStore: baseRuntime.pendingAuthenticationIntentStore
        )

        XCTAssertTrue(runtime.isFixture)
        XCTAssertEqual(productionRuntimeBuildCount, 0)
        XCTAssertTrue(runtime.authentication.isAuthenticated)
        XCTAssertEqual(runtime.container.runtimeDependencyMode, .fixture(runID: runID))
        XCTAssertEqual(runtime.startupPolicy.initialTab, .dashboard)
        XCTAssertFalse(runtime.startupPolicy.shouldPrefetchQueues)
        XCTAssertFalse(runtime.onboardingProgressStore is UserDefaultsOnboardingProgressStore)
        let onboarding = OnboardingFlowViewModel(
            entryPoint: .settings,
            progressStore: runtime.onboardingProgressStore
        )
        XCTAssertNil(onboarding.performPrimaryAction())
        XCTAssertEqual(onboarding.currentStep, .memorySystem)

        let host = UIHostingController(rootView: RootView(runtime: runtime))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        let eagerFactories: Set<RootFactory> = [
            .dashboard, .reviews, .lessons, .progress, .settings, .extraStudy,
            .subjectCatalog, .subjectSearch, .communityViewModel,
            .communitySessionViewModel, .reviewPresentation, .audioPlayback
        ]
        for _ in 0..<100 where !factoryRecorder.snapshot().isSuperset(of: eagerFactories) {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(factoryRecorder.snapshot().isSuperset(of: eagerFactories))

        let dashboard = container.makeDashboardViewModel()
        let reviews = container.makeReviewsViewModel()
        let lessons = container.makeLessonsViewModel()
        let replaySubjects = Array(fixtureContainer.browserSubjects.prefix(2))
        let replaySubjectIDs = replaySubjects.map(\.id)
        container.saveLessonContentReplayPosition(
            subjectID: replaySubjectIDs.first,
            orderedSubjectIDs: replaySubjectIDs
        )
        let lessonContentReplay = container.makeLessonContentReplayViewModel(
            request: LessonContentReplayRequest(
                orderedSubjectIDs: replaySubjectIDs,
                subjects: replaySubjects,
                restoredSubjectID: container.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: replaySubjectIDs
                )
            )
        )
        let progress = container.makeProgressOverviewViewModel()
        let settings = container.makeSettingsHubViewModel()
        let extraStudy = container.makeExtraStudyViewModel()
        let catalog = container.makeSubjectCatalogViewModel()
        let search = container.makeSubjectSearchViewModel()
        let detail = container.makeSubjectDetailViewModel(subjectID: 301)
        let community = container.makeCommunityRepository()
        let communityViewModel = container.makeCommunityViewModel()
        let communitySessionViewModel = container.makeCommunitySessionViewModel()
        let reviewPresentation = container.makeReviewPresentationDependencies()
        XCTAssertTrue(
            container.makeExternalEffectsNetworkClient() is DenyAllFixtureNetworkClient
        )

        try await runtime.tokenValidator.validate(apiToken: "fixture-token")
        var bootstrapProgress: [String] = []
        try await runtime.bootstrapper.bootstrap(apiToken: "fixture-token") { message in
            bootstrapProgress.append(message)
        }
        XCTAssertEqual(bootstrapProgress, ["Fixture account ready."])

        let audioService = container.makeAudioPlaybackService()
        let localAudioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fixture-isolation-audio.wav", isDirectory: false)
        audioService.play(url: localAudioURL)
        XCTAssertEqual(audioService.currentURL, localAudioURL)
        XCTAssertTrue(audioService.isPlaying)
        audioService.stop()
        XCTAssertNil(audioService.currentURL)
        XCTAssertFalse(audioService.isPlaying)

        await dashboard.load()
        dashboard.setForecastPeriod(.next24Hours, isVisible: false)
        dashboard.setPriorityReviews(.next5Days, isVisible: false)
        let restoredDashboard = container.makeDashboardViewModel()
        XCTAssertFalse(restoredDashboard.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(restoredDashboard.isPriorityReviewsVisible(.next5Days))
        await reviews.prefetchIfNeeded()
        await lessons.prefetchIfNeeded()
        await lessonContentReplay.load()
        XCTAssertTrue(lessonContentReplay.isContentReplay)
        XCTAssertEqual(lessonContentReplay.currentSubject?.id, replaySubjectIDs.first)
        if replaySubjectIDs.count > 1 {
            await lessonContentReplay.showNextStudySubject()
            XCTAssertEqual(lessonContentReplay.currentSubject?.id, replaySubjectIDs[1])
        }
        lessonContentReplay.finishContentReplay()
        container.saveLessonContentReplayPosition(
            subjectID: nil,
            orderedSubjectIDs: replaySubjectIDs
        )
        XCTAssertNil(
            container.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: replaySubjectIDs
            )
        )
        await progress.load()
        await settings.load()
        await extraStudy.load(now: UITestDashboardFixture.now)
        await catalog.load()
        await search.searchImmediately(query: "room")
        await detail.load()
        await detail.saveStudyMaterial(
            meaningNote: "  Local fixture note  ",
            readingNote: "   ",
            meaningSynonyms: ["Chamber", " chamber ", "Suite"]
        )
        guard case .succeeded(let studyMaterialAttempt) = detail.studyMaterialMutationState else {
            XCTFail("The fixture root must inject the journaled Study Material mutation boundary.")
            return
        }
        XCTAssertEqual(studyMaterialAttempt.payload.meaningNote, "Local fixture note")
        XCTAssertNil(studyMaterialAttempt.payload.readingNote)
        XCTAssertEqual(studyMaterialAttempt.payload.meaningSynonyms, ["Chamber", "Suite"])
        _ = try await community.fetchCategories()
        let topicSearch = try await community.searchCommunity(
            query: "dashboard",
            scope: .topicsAndPosts
        )
        let categorySearch = try await community.searchCommunity(
            query: "WaniKani",
            scope: .categories
        )
        let userSearch = try await community.searchCommunity(
            query: "koichi",
            scope: .users
        )
        let emptySearch = try await community.searchCommunity(
            query: "codex-parity-no-result-20260820",
            scope: .topicsAndPosts
        )
        await communityViewModel.load()
        await communitySessionViewModel.load()
        XCTAssertEqual(communitySessionViewModel.state, .credentialStored)
        let authorizationIntent = try XCTUnwrap(communitySessionViewModel.prepareAuthorizationBoundary())
        XCTAssertEqual(authorizationIntent, .minimumNativeParity)
        container.handleCommunityAuthorizationBoundary(authorizationIntent)
        communitySessionViewModel.cancelAuthorizationBoundary()
        XCTAssertEqual(communitySessionViewModel.state, .credentialStored)
        let revocationIntent = try XCTUnwrap(communitySessionViewModel.prepareRevocationBoundary())
        XCTAssertEqual(revocationIntent, .revokeEverywhere)
        container.handleCommunityRevocationBoundary(revocationIntent)
        XCTAssertEqual(communityViewModel.state, .loaded(categoryCount: 3, topicCount: 10))
        await communityViewModel.loadTopic(id: 1_001)
        let communityPosts = communityViewModel.visiblePosts
        let unactedPost = try XCTUnwrap(communityPosts.first)
        let actedPost = try XCTUnwrap(communityPosts.dropFirst().first)
        await communityViewModel.presentReplyComposer(replyingTo: unactedPost)
        communityViewModel.updateReplyDraft("Fixture-only root factory reply.", topicID: 1_001)
        await communityViewModel.submitReply()
        XCTAssertEqual(
            communityViewModel.replyDestinationPostNumber,
            1,
            "A completed reply sheet must retain the successful destination it describes."
        )
        await communityViewModel.toggleLike(for: unactedPost)
        await communityViewModel.toggleBookmark(for: unactedPost)
        await communityViewModel.toggleLike(for: actedPost)
        await communityViewModel.toggleBookmark(for: actedPost)
        let topicCreation = communityViewModel.topicCreation
        await topicCreation.present(
            selectedCategoryID: 1,
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        topicCreation.updateTitle("Local fixture topic")
        topicCreation.updateBody("This mutation must remain in memory.")
        await topicCreation.submit()
        guard case .succeeded(let topicAttempt, let createdTopic) = topicCreation.state else {
            XCTFail("The fixture-only topic capability must complete locally.")
            return
        }
        XCTAssertEqual(createdTopic.id, 201)
        XCTAssertEqual(topicAttempt.title, "Local fixture topic")
        let editing = communityViewModel.editing
        await editing.present(
            subject: .post(
                id: 1,
                originalRawBody: "Deterministic fixture post.",
                canEdit: true
            ),
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        editing.updatePostBody("Locally edited fixture post.")
        await editing.submit()
        guard case .succeeded(let editingAttempt, let editingResult) = editing.state else {
            XCTFail("The fixture-only editing capability must complete locally.")
            return
        }
        XCTAssertEqual(editingResult.target, .post(id: 1))
        let communityMutationRecords = await fixtureContainer.communityMutationRecorder
            .recordedMutations()
        XCTAssertEqual(
            communityMutationRecords.map(\.attempt.payload),
            [
                .reply(
                    topicID: 1_001,
                    postNumber: 1,
                    raw: "Fixture-only root factory reply."
                ),
                .like(postID: unactedPost.id),
                .bookmark(postID: unactedPost.id),
                .unlike(postID: actedPost.id),
                .unbookmark(postID: actedPost.id, bookmarkID: 90_002)
            ]
        )
        XCTAssertTrue(communityMutationRecords.allSatisfy(\.accepted))
        let topicMutationRecords = await fixtureContainer.communityTopicCreationRecorder
            .recordedTopicMutations()
        XCTAssertEqual(topicMutationRecords.map(\.attempt), [topicAttempt])
        XCTAssertEqual(topicMutationRecords.map(\.acceptedTopic), [createdTopic])
        let editingMutationRecords = await fixtureContainer.communityEditingRecorder
            .recordedEditingMutations()
        XCTAssertEqual(editingMutationRecords.map(\.attempt), [editingAttempt])
        XCTAssertEqual(editingMutationRecords.map(\.acceptedResult), [editingResult])
        XCTAssertEqual(topicSearch.count, 1)
        XCTAssertEqual(categorySearch.count, 1)
        XCTAssertEqual(userSearch.count, 1)
        XCTAssertEqual(emptySearch.count, 0)

        let enrichment = await reviewPresentation.enrichmentProvider.enrich(
            subject: try XCTUnwrap(progress.snapshot?.subjects.first)
        )
        XCTAssertTrue(enrichment.pitchPatterns.isEmpty)
        XCTAssertNil(enrichment.strokeOrderSVG)

        let isolation = try XCTUnwrap(runtime.fixtureIsolation)
        let snapshot = isolation.snapshot()
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
        XCTAssertEqual(
            snapshot.events.map(\.kind),
            [
                .communityAuthorizationBoundaryDenied,
                .communityRevocationBoundaryDenied,
                .linguisticEnrichmentDenied
            ]
        )
        XCTAssertTrue(snapshot.records.contains {
            $0.kind == .studyMaterialUpdate &&
                $0.payload["operationID"] == studyMaterialAttempt.id
        })
        XCTAssertFalse(FileManager.default.fileExists(atPath: violationMarkerURL.path))
        XCTAssertEqual(factoryRecorder.snapshot(), Set(RootFactory.allCases))

        let reviewRepository = fixtureContainer.makeFixtureReviewSessionRepository()
        try await reviewRepository.upsertActiveQueueItem(
            ActiveQueueItemSnapshot(
                assignmentID: 51,
                subjectID: 151,
                subjectType: "radical",
                questionType: "Meaning"
            )
        )
        _ = try await fixtureContainer.makeFixtureSubjectStudyMaterialRepository().upsertStudyMaterial(
            subjectID: 301,
            meaningNote: "Local fixture note",
            readingNote: nil,
            meaningSynonyms: ["Chamber"]
        )
        await settings.setLessonBatchSize(7)

        runtime.themeController.themeMode = .dark
        let logoutResult = await runtime.authentication.performAccountTransition {
            runtime.authentication.logout()
        }
        XCTAssertEqual(logoutResult, .signedOut)
        XCTAssertNil(runtime.reviewEffectCoordinator.activeScope)
        XCTAssertFalse(runtime.authentication.isAuthenticated)
        XCTAssertTrue(
            accountDefaults.persistentDomain(forName: accountSuiteName)?.isEmpty ?? true,
            "Logout must clear the fixture account's persistent domain without depending on inherited defaults."
        )
        XCTAssertEqual(themeDefaults.integer(forKey: "fixtureThemeMode"), ThemeMode.dark.rawValue)
        let loginResult = await runtime.authentication.performAccountTransition {
            runtime.authentication.login(apiKey: "replacement-fixture-token")
        }
        XCTAssertEqual(loginResult, .authenticated(accountChanged: false))
        XCTAssertTrue(runtime.authentication.isAuthenticated)

        let mutationSnapshot = isolation.snapshot()
        let topicCreationRequestCount = await fixtureContainer.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(topicCreationRequestCount, 1)
        XCTAssertTrue(mutationSnapshot.records.contains { $0.kind == .activeReviewQueueUpsert })
        XCTAssertTrue(mutationSnapshot.records.contains { $0.kind == .studyMaterialUpdate })
        XCTAssertEqual(
            mutationSnapshot.records.filter {
                $0.kind == .authenticationLogout || $0.kind == .authenticationLogin
            }.map(\.kind),
            [.authenticationLogout, .authenticationLogin]
        )
        XCTAssertTrue(mutationSnapshot.externalRequests.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: violationMarkerURL.path))

        window.isHidden = true
        window.rootViewController = nil
    }

    func test_rootView_whenAuthenticatedFixtureAccountChanges_rebuildsFeatureFactories() async throws {
        let runID = "root-account-revision-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        let themeSuiteName = "WaniKani.Fixtures.Theme.\(runID)"
        generatedFixtureSuiteNames.formUnion([accountSuiteName, themeSuiteName])
        let baseRuntime = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let recorder = RootFactoryRecorder()
        let runtime = RootAppRuntime(
            authentication: baseRuntime.authentication,
            themeController: baseRuntime.themeController,
            container: ForwardingFactoryProbe(base: baseRuntime.container, recorder: recorder),
            bootstrapper: baseRuntime.bootstrapper,
            tokenValidator: baseRuntime.tokenValidator,
            bootstrapStatus: baseRuntime.bootstrapStatus,
            isFixture: true,
            fixtureIsolation: baseRuntime.fixtureIsolation,
            startupPolicy: baseRuntime.startupPolicy,
            onboardingProgressStore: baseRuntime.onboardingProgressStore,
            subjectNavigationCoordinator: baseRuntime.subjectNavigationCoordinator,
            subjectNavigationAccountScope: baseRuntime.subjectNavigationAccountScope,
            subjectNavigationCandidates: baseRuntime.subjectNavigationCandidates,
            pendingAuthenticationIntentStore: baseRuntime.pendingAuthenticationIntentStore
        )
        let host = UIHostingController(rootView: RootView(runtime: runtime))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        for _ in 0..<100 where recorder.count(for: .dashboard) < 1 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertGreaterThanOrEqual(recorder.count(for: .dashboard), 1)

        let originalScope = try XCTUnwrap(runtime.reviewEffectCoordinator.activeScope)
        let result = await runtime.authentication.performAccountTransition {
            runtime.authentication.login(apiKey: "replacement-fixture-token")
        }
        XCTAssertEqual(result, .authenticated(accountChanged: true))
        XCTAssertTrue(originalScope.effectSnapshot.isDrained)

        for _ in 0..<100 where recorder.count(for: .dashboard) < 2 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(runtime.authentication.accountRevision, 1)
        XCTAssertGreaterThanOrEqual(recorder.count(for: .dashboard), 2)
        XCTAssertNotEqual(try XCTUnwrap(runtime.reviewEffectCoordinator.activeGeneration), originalScope.generation)
        XCTAssertTrue(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        window.isHidden = true
        window.rootViewController = nil
    }

    func test_fixtureScenarioCatalog_whenProfilesAreConstructed_exposesDistinctBehaviorAndTypedFailures() async throws {
        XCTAssertEqual(
            Set(FixtureAccountScenario.allCases),
            [
                .newUser, .newUserFirstLessons, .activeMidLevel, .reviewPreviewMixed,
                .highWorkload, .emptyQueues,
                .lessons, .reviews, .burnedSubjects, .criticalItems,
                .loading, .offline, .serverError, .rateLimited,
                .submissionFailsOnce, .submissionResponseLostOnce,
                .reviewPersistenceFailsOnce,
                .pendingMutation, .interruptedSession,
                .communitySignedOut, .communityPublicReadUnauthorized,
                .communityLoading, .communityLoaded, .communityTopicPaged,
                .communityEmpty,
                .communityOffline, .communityServerError, .communityRateLimited,
                .communityPermissionDenied, .communityMalformed
            ]
        )

        let newUser = makeFixtureContainer(scenario: .newUser)
        let returningEmpty = makeFixtureContainer(scenario: .emptyQueues)
        XCTAssertEqual(newUser.dashboardProgress.currentLevel, 1)
        XCTAssertTrue(newUser.browserSubjects.isEmpty)
        XCTAssertEqual(returningEmpty.dashboardProgress.currentLevel, 4)
        XCTAssertFalse(returningEmpty.browserSubjects.isEmpty)
        XCTAssertTrue(returningEmpty.summary.data.lessons.isEmpty)
        XCTAssertTrue(returningEmpty.summary.data.reviews.isEmpty)
        XCTAssertNil(returningEmpty.reviewFixture)
        XCTAssertTrue(returningEmpty.lessonQueue.isEmpty)

        let firstLessons = makeFixtureContainer(scenario: .newUserFirstLessons)
        let firstLessonQueue = try await firstLessons.makeFixtureLessonSessionRepository()
            .fetchAvailableLessonQueue()
        let firstLessonsProjection = try XCTUnwrap(firstLessons.accountProjection)
        let firstLessonsAccount = try await firstLessonsProjection.snapshot()
        XCTAssertEqual(firstLessonsAccount.currentLevel, 1)
        XCTAssertEqual(firstLessonQueue.map(\.assignmentID), Array(940_001...940_025))
        XCTAssertTrue(firstLessonQueue.allSatisfy { $0.subject.object == "radical" })
        XCTAssertNil(firstLessons.reviewFixture)

        let preview = makeFixtureContainer(scenario: .reviewPreviewMixed)
        let previewQueue = try await preview.makeFixtureReviewSessionRepository().startReviewSession()
        XCTAssertEqual(previewQueue.map(\.subjectType), [.radical, .kanji, .vocabulary])
        XCTAssertTrue(preview.lessonQueue.isEmpty)
        XCTAssertTrue(firstLessons.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(preview.isolation.snapshot().externalRequests.isEmpty)

        let active = makeFixtureContainer(scenario: .activeMidLevel)
        let activeProgress = active.makeProgressOverviewViewModel()
        await activeProgress.load()
        XCTAssertEqual(activeProgress.snapshot?.criticalItems.count, 0)
        let activeReviewQueue = try await active.makeFixtureReviewSessionRepository().startReviewSession()
        let activeLessonQueue = try await active.makeFixtureLessonSessionRepository().fetchLessonQueue()
        XCTAssertEqual(activeReviewQueue.count, 12)
        XCTAssertEqual(
            activeReviewQueue.map { [$0.id, $0.subjectID] }.sorted { $0[0] < $1[0] },
            (10...21).map { [$0, $0] }
        )
        XCTAssertEqual(activeLessonQueue.count, 3)

        let lessons = makeFixtureContainer(scenario: .lessons)
        let reviews = makeFixtureContainer(scenario: .reviews)
        let lessonProfileQueue = try await lessons.makeFixtureLessonSessionRepository().fetchLessonQueue()
        let reviewProfileQueue = try await reviews.makeFixtureReviewSessionRepository().startReviewSession()
        XCTAssertEqual(lessonProfileQueue.count, 1)
        XCTAssertEqual(reviewProfileQueue.first?.subjectID, 301)

        let highWorkload = makeFixtureContainer(scenario: .highWorkload)
        XCTAssertEqual(highWorkload.summary.data.lessons.flatMap(\.subjectIDs).count, 80)
        XCTAssertEqual(highWorkload.summary.data.reviews.flatMap(\.subjectIDs).count, 240)
        let highLessonRepository = highWorkload.makeFixtureLessonSessionRepository()
        let highLessonQueue = try await highLessonRepository.fetchLessonQueue()
        let highAvailableLessonQueue = try await highLessonRepository.fetchAvailableLessonQueue()
        let highReviewQueue = try await highWorkload.makeFixtureReviewSessionRepository().startReviewSession()
        let highDashboard = highWorkload.makeDashboardViewModel()
        await highDashboard.load()
        XCTAssertEqual(highLessonQueue.count, 5)
        XCTAssertEqual(highAvailableLessonQueue.count, 80)
        XCTAssertEqual(highReviewQueue.count, 200)
        XCTAssertEqual(highWorkload.summary.data.reviews.first?.subjectIDs.count, 200)
        XCTAssertEqual(highWorkload.summary.data.reviews.last?.subjectIDs.count, 40)
        XCTAssertEqual(highDashboard.reviewsCount, 200)
        XCTAssertEqual(highDashboard.assignmentForecast?.availableNowCount, 200)
        XCTAssertEqual(highDashboard.assignmentForecast?.dailyReviews.first?.incomingCount, 40)
        XCTAssertEqual(highDashboard.assignmentForecast?.dailyReviews.first?.cumulativeCount, 240)

        let burned = makeFixtureContainer(scenario: .burnedSubjects)
        let burnedStudy = burned.makeExtraStudyViewModel()
        await burnedStudy.load(now: UITestDashboardFixture.now)
        XCTAssertGreaterThan(burnedStudy.count(for: .burnedItems), 0)

        let critical = makeFixtureContainer(scenario: .criticalItems)
        let criticalProgress = critical.makeProgressOverviewViewModel()
        await criticalProgress.load()
        XCTAssertGreaterThan(criticalProgress.snapshot?.criticalItems.count ?? 0, 0)

        let retryContainer = makeFixtureContainer(scenario: .submissionFailsOnce)
        let retryRepository = retryContainer.makeFixtureReviewSessionRepository()
        let retryAssignmentID = try XCTUnwrap(retryContainer.reviewFixture?.assignment.id)
        do {
            _ = try await retryRepository.submitReview(
                assignmentId: retryAssignmentID,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 2
            )
            XCTFail("The first local submission must fail once.")
        } catch NetworkError.noConnection {}
        _ = try await retryRepository.submitReview(
            assignmentId: retryAssignmentID,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2
        )
        _ = try await retryRepository.submitReview(
            assignmentId: retryAssignmentID,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2
        )
        let retryRecords = retryContainer.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission
        }
        XCTAssertEqual(retryRecords.map(\.attempt), [1, 2, 3])
        XCTAssertEqual(retryRecords.map(\.targetID), Array(repeating: String(retryAssignmentID), count: 3))
        XCTAssertTrue(retryRecords.allSatisfy { record in
            record.payload == [
                "incorrectMeaningAnswers": "1",
                "incorrectReadingAnswers": "2"
            ]
        })
        XCTAssertEqual(
            retryRecords.map(\.result),
            [.failed("noConnection"), .succeeded, .deduplicated]
        )
        XCTAssertEqual(retryRecords.filter { $0.result == .succeeded }.count, 1)

        let pendingRunID = "pending-persistence-\(UUID().uuidString)"
        let pending = makeFixtureContainer(scenario: .pendingMutation, runID: pendingRunID)
        let pendingRepository = pending.makeFixtureReviewSessionRepository()
        let pendingReviews = try await pendingRepository.fetchPendingReviews()
        XCTAssertEqual(pendingReviews.count, 1)
        let pendingRelaunch = makeFixtureContainer(scenario: .pendingMutation, runID: pendingRunID)
        let pendingRelaunchItems = try await pendingRelaunch
            .makeFixtureReviewSessionRepository()
            .fetchPendingReviews()
        XCTAssertEqual(pendingRelaunchItems.count, 1)
        try await pendingRepository.prunePendingReviews(validAssignmentIDs: [])
        let pendingAfterPrune = makeFixtureContainer(scenario: .pendingMutation, runID: pendingRunID)
        let prunedPendingItems = try await pendingAfterPrune
            .makeFixtureReviewSessionRepository()
            .fetchPendingReviews()
        XCTAssertTrue(prunedPendingItems.isEmpty)
        XCTAssertTrue(pending.isolation.snapshot().records.contains { record in
            record.kind == .pendingReviewPrune && record.result == .succeeded
        })

        let interruptedRunID = "interrupted-persistence-\(UUID().uuidString)"
        let interrupted = makeFixtureContainer(
            scenario: .interruptedSession,
            runID: interruptedRunID
        )
        let interruptedLesson = await interrupted
            .makeFixtureLessonSessionRepository()
            .fetchLessonSession()
        XCTAssertNotNil(interruptedLesson)
        let interruptedReviewQueue = try await interrupted
            .makeFixtureReviewSessionRepository()
            .fetchActiveQueueItems()
        XCTAssertFalse(interruptedReviewQueue.isEmpty)

        let interruptedRelaunch = makeFixtureContainer(
            scenario: .interruptedSession,
            runID: interruptedRunID
        )
        let relaunchedLesson = await interruptedRelaunch
            .makeFixtureLessonSessionRepository()
            .fetchLessonSession()
        let relaunchedReviewQueue = try await interruptedRelaunch
            .makeFixtureReviewSessionRepository()
            .fetchActiveQueueItems()
        XCTAssertNotNil(relaunchedLesson)
        XCTAssertFalse(relaunchedReviewQueue.isEmpty)
        await interrupted.makeFixtureLessonSessionRepository().clearLessonSession()
        try await interrupted
            .makeFixtureReviewSessionRepository()
            .pruneActiveQueue(validAssignmentIDs: [])
        let interruptedAfterCompletion = makeFixtureContainer(
            scenario: .interruptedSession,
            runID: interruptedRunID
        )
        let completedLesson = await interruptedAfterCompletion
            .makeFixtureLessonSessionRepository()
            .fetchLessonSession()
        let completedReviewQueue = try await interruptedAfterCompletion
            .makeFixtureReviewSessionRepository()
            .fetchActiveQueueItems()
        XCTAssertNil(completedLesson)
        XCTAssertTrue(completedReviewQueue.isEmpty)
        XCTAssertTrue(interrupted.isolation.snapshot().records.contains { record in
            record.kind == .activeReviewQueuePrune && record.result == .succeeded
        })

        XCTAssertEqual(FixtureAccountScenario.loading.bootstrapBehavior, .loading)
        let offlineFailure = try await bootstrapFailureKind(for: .offline)
        let serverFailure = try await bootstrapFailureKind(for: .serverError)
        let rateLimitFailure = try await bootstrapFailureKind(for: .rateLimited)
        XCTAssertEqual(offlineFailure, .offline)
        XCTAssertEqual(serverFailure, .server(statusCode: 503))
        XCTAssertEqual(rateLimitFailure, .rateLimited(retryAfter: 3))

        var loadingProgress: [String] = []
        let loadingTask = Task {
            try await FixtureRootAppBootstrapper(scenario: .loading).bootstrap(
                apiToken: "fixture-token",
                progress: { loadingProgress.append($0) }
            )
        }
        for _ in 0..<20 where loadingProgress.isEmpty {
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        XCTAssertEqual(loadingProgress, ["Loading fixture account..."])
        loadingTask.cancel()
        do {
            try await loadingTask.value
            XCTFail("The loading fixture should remain cancellable before completion.")
        } catch is CancellationError {}

        let loadingQueue = makeFixtureContainer(scenario: .loading)
            .makeFixtureReviewSessionRepository()
        let loadingQueueTask = Task { try await loadingQueue.startReviewSession() }
        try await Task.sleep(nanoseconds: 5_000_000)
        XCTAssertFalse(loadingQueueTask.isCancelled)
        loadingQueueTask.cancel()
        do {
            _ = try await loadingQueueTask.value
            XCTFail("The loading review queue should remain pending until cancelled.")
        } catch is CancellationError {}

        let queueFailureExpectations: [(FixtureAccountScenario, NetworkError)] = [
            (.offline, .noConnection),
            (.serverError, .serverError(statusCode: 503)),
            (.rateLimited, .rateLimited(retryAfter: 3))
        ]
        for (scenario, expectedError) in queueFailureExpectations {
            let container = makeFixtureContainer(scenario: scenario)
            let expectedQueue = try XCTUnwrap(container.reviewFixture).queueEntries.map(\.assignment)
            XCTAssertFalse(expectedQueue.isEmpty)
            let repository = container.makeFixtureReviewSessionRepository()
            do {
                _ = try await repository.startReviewSession()
                XCTFail("Expected \(scenario.rawValue) queue start to fail once.")
            } catch let error as NetworkError {
                XCTAssertEqual(error, expectedError)
            }
            let recoveredQueue = try await repository.startReviewSession()
            XCTAssertEqual(recoveredQueue.map(\.id), expectedQueue.map(\.id))
            XCTAssertEqual(recoveredQueue.map(\.subjectID), expectedQueue.map(\.subjectID))
            let attempts = await container.reviewQueueAttemptCount()
            XCTAssertEqual(attempts, 2)
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)

            let status = RootBootstrapStatus()
            let failure = status.recordFailure(expectedError)
            let continuation = status.recordCachedContinuation(policy: CachedContinuationPolicy(
                state: .fresh,
                lastSyncDate: UITestDashboardFixture.now,
                limitations: ["Fixture data only."],
                snapshot: CachedReadOnlyAccountSnapshot(
                    currentLevel: 1,
                    subjectCount: 1,
                    assignmentCount: 1,
                    successfulSyncAt: UITestDashboardFixture.now,
                    subjects: []
                )
            ))
            XCTAssertEqual(failure.kind, RootBootstrapFailure(error: expectedError).kind)
            XCTAssertEqual(status.lastFailure?.kind, failure.kind)
            XCTAssertTrue(continuation)
            XCTAssertTrue(status.continuedWithCachedData)
        }

        let routeExpectations: [(FixtureAccountScenario, AppRoute)] = [
            (.newUser, .dashboard),
            (.lessons, .lessons),
            (.reviews, .reviews),
            (.pendingMutation, .reviews),
            (.communityPublicReadUnauthorized, .community),
            (.communityLoading, .community),
            (.communityLoaded, .community),
            (.communityTopicPaged, .community)
        ]
        for (scenario, expectedRoute) in routeExpectations {
            let policy = RootAppStartupPolicy(arguments: [
                "-FixtureAccount",
                "-FixtureAccountScenario", scenario.rawValue
            ])
            XCTAssertEqual(policy.initialTab, expectedRoute)
            XCTAssertFalse(policy.shouldPrefetchQueues)
        }

        let communityExpectations: [(FixtureAccountScenario, CommunityHubViewModel.State)] = [
            (.communitySignedOut, .loaded(categoryCount: 3, topicCount: 10)),
            (.communityPublicReadUnauthorized, .signedOut),
            (.communityLoaded, .loaded(categoryCount: 3, topicCount: 10)),
            (.communityEmpty, .empty),
            (.communityPermissionDenied, .permissionDenied)
        ]
        for (scenario, expectedState) in communityExpectations {
            let viewModel = makeFixtureContainer(scenario: scenario).makeCommunityViewModel()
            await viewModel.load()
            XCTAssertEqual(viewModel.state, expectedState)
        }

        let staleRecoveryExpectations: [(FixtureAccountScenario, CommunityRecoveryReason)] = [
            (.communityOffline, .offline),
            (.communityServerError, .server(statusCode: 503)),
            (.communityRateLimited, .rateLimited(retryAfter: 3)),
            (.communityMalformed, .malformed)
        ]
        for (scenario, expectedReason) in staleRecoveryExpectations {
            let container = makeFixtureContainer(scenario: scenario)
            let viewModel = container.makeCommunityViewModel()

            await viewModel.load()

            guard case .stale(
                categoryCount: 0,
                topicCount: 10,
                fetchedAt: UITestDashboardFixture.now.addingTimeInterval(-3_600),
                reason: expectedReason
            ) = viewModel.state else {
                return XCTFail("Expected deterministic saved-content recovery for \(scenario.rawValue), got \(viewModel.state)")
            }
            XCTAssertEqual(viewModel.visibleTopics.count, 10)
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }

        let pagedContainer = makeFixtureContainer(scenario: .communityLoaded)
        let pagedCommunity = pagedContainer.makeCommunityViewModel()
        await pagedCommunity.load()
        XCTAssertEqual(pagedCommunity.selectedSection, .latest)
        XCTAssertEqual(pagedCommunity.state, .loaded(categoryCount: 3, topicCount: 10))
        await pagedCommunity.showTop(period: .yearly)
        XCTAssertEqual(pagedCommunity.selectedSection, .top)
        XCTAssertEqual(pagedCommunity.selectedTopPeriod, .yearly)
        XCTAssertEqual(pagedCommunity.visibleTopics.count, 10)
        XCTAssertTrue(pagedCommunity.hasMoreTopics)
        await pagedCommunity.loadMoreTopics()
        XCTAssertEqual(pagedCommunity.visibleTopics.count, 24)
        XCTAssertEqual(Set(pagedCommunity.visibleTopics.map(\.id)).count, 24)
        XCTAssertEqual(pagedCommunity.visibleTopics.map(\.id), Array(6_001...6_024))
        XCTAssertEqual(pagedCommunity.visibleTopics.first { $0.id == 6_010 }?.postsCount, 99)
        XCTAssertFalse(pagedCommunity.hasMoreTopics)
        XCTAssertEqual(pagedCommunity.topicPaginationState, .exhausted)
        await pagedCommunity.loadTopic(id: 6_001)
        XCTAssertEqual(pagedCommunity.topicDetail?.topic.title, pagedCommunity.visibleTopics.first?.title)
        XCTAssertTrue(pagedContainer.isolation.snapshot().externalRequests.isEmpty)

        let omittedPostContainer = makeFixtureContainer(scenario: .communityTopicPaged)
        let omittedPostCommunity = omittedPostContainer.makeCommunityViewModel()
        await omittedPostCommunity.load()
        await omittedPostCommunity.loadTopic(id: 1_001)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.map(\.id), [11_001])
        XCTAssertEqual(omittedPostCommunity.topicDetail?.orderedPostIDs, Array(11_001...11_007))
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.categoryID, 1)
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.isPinned, true)
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.isClosed, true)
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.isSolved, true)
        XCTAssertEqual(
            omittedPostCommunity.topicDetail?.topic.createdAt,
            Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(
            omittedPostCommunity.topicDetail?.topic.lastPostedAt,
            Date(timeIntervalSince1970: 1_700_000_420)
        )
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.viewCount, 9_250)
        XCTAssertEqual(omittedPostCommunity.topicDetail?.topic.likeCount, 48)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.postNumber, 1)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.authorDisplayName, "Fixture Author 1")
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.authorTitle, "Level 12")
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.authorTrustLevel, 3)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.revisionNumber, 3)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.editCount, 2)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.replyCount, 4)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.readCount, 120)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.likeCount, 7)
        XCTAssertEqual(omittedPostCommunity.visiblePosts.first?.linkCount, 2)
        XCTAssertTrue(omittedPostCommunity.hasMorePosts)

        await omittedPostCommunity.loadMorePosts()
        XCTAssertEqual(omittedPostCommunity.visiblePosts.map(\.id), Array(11_001...11_006))
        XCTAssertTrue(omittedPostCommunity.hasMorePosts)

        await omittedPostCommunity.loadMorePosts()
        XCTAssertEqual(omittedPostCommunity.visiblePosts.map(\.id), Array(11_001...11_007))
        XCTAssertFalse(omittedPostCommunity.hasMorePosts)
        XCTAssertEqual(omittedPostCommunity.postPaginationState, .exhausted)
        XCTAssertTrue(omittedPostCommunity.visiblePosts.allSatisfy { $0.postNumber != nil })
        XCTAssertEqual(omittedPostCommunity.visiblePosts.last?.postNumber, 7)

        let omittedPostAudit = omittedPostContainer.isolation.snapshot()
        XCTAssertEqual(
            omittedPostAudit.events.filter { $0.kind == .communityTopicPostsRead }.map(\.resource),
            ["1001:11002,11003,11004,11005,11006", "1001:11007"]
        )
        XCTAssertTrue(omittedPostAudit.externalRequests.isEmpty)

        let omittedPostRepository = omittedPostContainer.makeCommunityRepository()
        for invalidIDs in [[11_003, 11_002], [11_002, 11_002], [11_004]] {
            do {
                _ = try await omittedPostRepository.fetchTopicPosts(
                    topicID: 1_001,
                    postIDs: invalidIDs
                )
                XCTFail("Expected non-canonical omitted-post IDs to be rejected")
            } catch let error as DiscourseError {
                XCTAssertEqual(error, .invalidResponse)
            }
        }
        XCTAssertEqual(omittedPostContainer.isolation.snapshot(), omittedPostAudit)

        let hostedLoadedCommunity = makeFixtureContainer(scenario: .communityLoaded)
            .makeCommunityViewModel()
        let loadedCommunityHost = UIHostingController(
            rootView: NavigationStack {
                CommunityHubView(viewModel: hostedLoadedCommunity)
            }
        )
        let loadedCommunityWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        loadedCommunityWindow.rootViewController = loadedCommunityHost
        loadedCommunityWindow.makeKeyAndVisible()
        loadedCommunityHost.view.layoutIfNeeded()
        for _ in 0..<100 where hostedLoadedCommunity.state != .loaded(categoryCount: 3, topicCount: 10) {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(hostedLoadedCommunity.state, .loaded(categoryCount: 3, topicCount: 10))
        loadedCommunityWindow.isHidden = true
        loadedCommunityWindow.rootViewController = nil

        let hostedLoadingCommunity = makeFixtureContainer(scenario: .communityLoading)
            .makeCommunityViewModel()
        let loadingCommunityHost = UIHostingController(
            rootView: NavigationStack {
                CommunityHubView(viewModel: hostedLoadingCommunity)
            }
        )
        let loadingCommunityWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        loadingCommunityWindow.rootViewController = loadingCommunityHost
        loadingCommunityWindow.makeKeyAndVisible()
        loadingCommunityHost.view.layoutIfNeeded()
        for _ in 0..<100 where hostedLoadingCommunity.state == .idle {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(hostedLoadingCommunity.state, .loading)
        loadingCommunityWindow.isHidden = true
        loadingCommunityWindow.rootViewController = nil

        let signedOutCommunity = makeFixtureContainer(scenario: .communitySignedOut)
        let signedOutCommunityViewModel = signedOutCommunity.makeCommunityViewModel()
        await signedOutCommunityViewModel.load()
        XCTAssertEqual(
            signedOutCommunityViewModel.state,
            .loaded(categoryCount: 3, topicCount: 10)
        )
        await signedOutCommunityViewModel.loadTopic(id: 1_001)
        let signedOutPost = try XCTUnwrap(signedOutCommunityViewModel.visiblePosts.first)
        XCTAssertEqual(
            signedOutCommunityViewModel.postActionState(for: signedOutPost).likeCapability,
            .signedOut
        )
        XCTAssertEqual(
            signedOutCommunityViewModel.postActionState(for: signedOutPost).bookmarkCapability,
            .signedOut
        )
        await signedOutCommunityViewModel.toggleLike(for: signedOutPost)
        await signedOutCommunityViewModel.toggleBookmark(for: signedOutPost)
        XCTAssertEqual(
            signedOutCommunityViewModel.postActionState(for: signedOutPost).likeMutationState,
            .signedOut(.like(postID: signedOutPost.id))
        )
        XCTAssertEqual(
            signedOutCommunityViewModel.postActionState(for: signedOutPost).bookmarkMutationState,
            .signedOut(.bookmark(postID: signedOutPost.id))
        )
        let signedOutTopicCreation = signedOutCommunityViewModel.topicCreation
        await signedOutTopicCreation.present(
            selectedCategoryID: 1,
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        XCTAssertEqual(signedOutTopicCreation.capability, .signedOut)
        XCTAssertEqual(signedOutTopicCreation.state, .signedOut)
        let signedOutTopicRecords = await signedOutCommunity.communityTopicCreationRecorder
            .recordedTopicMutations()
        XCTAssertTrue(signedOutTopicRecords.isEmpty)
        XCTAssertTrue(signedOutCommunity.isolation.snapshot().externalRequests.isEmpty)

        let lessonFailureRunID = "lesson-failure-\(UUID().uuidString)"
        let lessonStartedAt = Date(timeIntervalSince1970: 1_725_000_001)
        let lessonFailure = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: lessonFailureRunID,
            arguments: ["-UITestLessonCompletionFailureAssignmentID", "42"]
        )
        do {
            try await lessonFailure.makeFixtureLessonSessionRepository().completeLesson(
                assignmentID: 42,
                startedAt: lessonStartedAt
            )
            XCTFail("The injected lesson completion must fail once.")
        } catch NetworkError.noConnection {}
        try await lessonFailure.makeFixtureLessonSessionRepository().completeLesson(
            assignmentID: 42,
            startedAt: lessonStartedAt
        )
        XCTAssertEqual(
            lessonFailure.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.failed("noConnection"), .succeeded]
        )

    }

    func test_fixtureDashboardLessons_whenCompletionIsAccepted_projectsRemainingQueueAcrossRelaunch() async throws {
        let runID = "dashboard-lesson-completion-\(UUID().uuidString)"
        let arguments = ["-UITestLessonCompletionFailureAssignmentID", "42"]
        let container = makeFixtureContainer(
            scenario: .activeMidLevel, runID: runID, arguments: arguments
        )
        let dashboard = container.makeDashboardViewModel()
        let lessons = container.makeFixtureLessonSessionRepository()
        let startedAt = Date(timeIntervalSince1970: 1_725_000_001)
        await dashboard.load()
        XCTAssertEqual(dashboard.state, .loaded)
        XCTAssertEqual(dashboard.lessonsCount, 3)

        do {
            try await lessons.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The first completion must fail without starting the assignment.")
        } catch NetworkError.noConnection {}
        let reconciliation = try await lessons.reconcileLessonCompletion(assignmentID: 42)
        XCTAssertEqual(reconciliation, .confirmedNotStarted)
        await dashboard.refresh()
        XCTAssertEqual(dashboard.lessonsCount, 3)

        try await lessons.completeLesson(assignmentID: 42, startedAt: startedAt)
        await dashboard.refresh()
        XCTAssertEqual(dashboard.lessonsCount, 2)
        try await lessons.completeLesson(assignmentID: 42, startedAt: startedAt)
        await dashboard.refresh()
        XCTAssertEqual(dashboard.lessonsCount, 2, "Deduplication must not subtract a second lesson.")

        let reconstructed = makeFixtureContainer(
            scenario: .activeMidLevel, runID: runID, arguments: arguments
        )
        let restoredDashboard = reconstructed.makeDashboardViewModel()
        await restoredDashboard.load()
        XCTAssertEqual(restoredDashboard.lessonsCount, 2)
        let otherRun = makeFixtureContainer(scenario: .activeMidLevel)
        let otherDashboard = otherRun.makeDashboardViewModel()
        await otherDashboard.load()
        XCTAssertEqual(otherDashboard.lessonsCount, 3)

        let unknownRun = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureLessonCompletionResponseLostUnknown"]
        )
        let unknownLessons = unknownRun.makeFixtureLessonSessionRepository()
        do {
            try await unknownLessons.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("An unknown response must not establish accepted completion.")
        } catch NetworkError.noConnection {}
        do {
            _ = try await unknownLessons.reconcileLessonCompletion(assignmentID: 42)
            XCTFail("Unknown reconciliation must remain unconfirmed.")
        } catch LessonCompletionReconciliationError.unavailable {}
        let unknownDashboard = unknownRun.makeDashboardViewModel()
        await unknownDashboard.load()
        XCTAssertEqual(unknownDashboard.lessonsCount, 3)

        let acceptedRunID = "dashboard-lesson-accepted-loss-\(UUID().uuidString)"
        let acceptedArguments = ["-FixtureLessonCompletionResponseLostAcceptedOnce"]
        let acceptedRun = makeFixtureContainer(
            scenario: .activeMidLevel, runID: acceptedRunID,
            arguments: acceptedArguments
        )
        do {
            try await acceptedRun.makeFixtureLessonSessionRepository()
                .completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The accepted completion must lose its response without restoring the lesson.")
        } catch NetworkError.noConnection {}
        for root in [acceptedRun, makeFixtureContainer(
            scenario: .activeMidLevel, runID: acceptedRunID, arguments: acceptedArguments
        )] {
            let acceptedDashboard = root.makeDashboardViewModel()
            await acceptedDashboard.load()
            XCTAssertEqual(acceptedDashboard.lessonsCount, 2)
            try await root.makeFixtureLessonSessionRepository()
                .completeLesson(assignmentID: 42, startedAt: startedAt)
            await acceptedDashboard.refresh()
            XCTAssertEqual(acceptedDashboard.lessonsCount, 2)
            XCTAssertTrue(root.isolation.snapshot().externalRequests.isEmpty)
        }

        XCTAssertEqual(container.isolation.snapshot().records.filter {
            $0.kind == .lessonCompletion
        }.map(\.result), [.failed("noConnection"), .succeeded, .deduplicated])
        for root in [container, reconstructed, otherRun, unknownRun] {
            XCTAssertTrue(root.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureDailyLessons_whenAccepted_consumesRecommendationWithoutCappingAdvanced() async throws {
        let runID = "daily-lessons-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let settings = container.makeSettingsHubViewModel()
        await settings.load()
        await settings.setMaximumDailyLessons(2)
        let dashboard = container.makeDashboardViewModel()
        let repository = container.makeFixtureLessonSessionRepository()
        await dashboard.load()
        XCTAssertEqual(dashboard.lessonsCount, 2)
        let available = try await repository.fetchAvailableLessonQueue()
        XCTAssertEqual(available.count, 80)
        let initialRecommendation = try await repository.fetchLessonQueue()
        XCTAssertEqual(initialRecommendation.count, 2)

        let first = try XCTUnwrap(available.first)
        // Ordinary account factories use the declared study day, not wall time.
        let startedAt = container.clock.date
        try await repository.completeLesson(assignmentID: first.assignmentID, startedAt: startedAt)
        try await repository.completeLesson(assignmentID: first.assignmentID, startedAt: startedAt)
        await dashboard.refresh()
        XCTAssertEqual(dashboard.lessonsCount, 1, "Accepted starts consume allowance exactly once.")
        let remainingRecommendation = try await repository.fetchLessonQueue()
        XCTAssertEqual(remainingRecommendation.count, 1)
        let remainingAvailable = try await repository.fetchAvailableLessonQueue()
        XCTAssertEqual(remainingAvailable.count, 79)

        let relaunched = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let restoredDashboard = relaunched.makeDashboardViewModel()
        await restoredDashboard.load()
        XCTAssertEqual(restoredDashboard.lessonsCount, 1)
        let restoredRecommendation = try await relaunched.makeFixtureLessonSessionRepository().fetchLessonQueue()
        XCTAssertEqual(restoredRecommendation.count, 1)
        await settings.setMaximumDailyLessons(0)
        await dashboard.refresh()
        XCTAssertEqual(dashboard.lessonsCount, 0)
        let advancedAtZero = try await repository.fetchAvailableLessonQueue()
        XCTAssertEqual(advancedAtZero.count, 79, "Zero recommendation must not hide Advanced lessons.")
        await settings.setMaximumDailyLessons(2)
        let studyProfile = try XCTUnwrap(container.studyProfile)
        let projection = try XCTUnwrap(container.accountProjection)
        let tomorrow = try XCTUnwrap(studyProfile.calendar.date(byAdding: .day, value: 1, to: startedAt))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        // Advance the repository clock explicitly; the root factory retains its fixed study day.
        let nextDayRepository = UITestLessonSessionRepository(
            queue: container.lessonQueue,
            relatedSubjects: container.lessonRelatedSubjects,
            recoveryState: nil,
            completionFailureAssignmentID: nil,
            completionScript: nil,
            seededStartedAt: container.dashboardAssignments.compactMap(\.startedAt),
            now: { tomorrow },
            defaults: defaults,
            isolation: container.isolation,
            accountProjection: projection,
            studyCalendar: studyProfile.calendar
        )
        let nextDayRecommendation = try await nextDayRepository.fetchLessonQueue()
        XCTAssertEqual(nextDayRecommendation.count, 2, "A new day restores allowance, not accepted lessons.")
        XCTAssertFalse(nextDayRecommendation.contains { $0.assignmentID == first.assignmentID })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureDailyLessons_whenResponseIsUncertain_countsOnlyAcceptedStarts() async throws {
        for (argument, expectedCount) in [
            ("-FixtureLessonCompletionResponseLostAcceptedOnce", 1),
            ("-FixtureLessonCompletionResponseLostNotAcceptedOnce", 2),
            ("-FixtureLessonCompletionResponseLostUnknown", 2)
        ] {
            let runID = "daily-uncertain-\(UUID().uuidString)"
            let container = makeFixtureContainer(
                scenario: .activeMidLevel, runID: runID, arguments: [argument]
            )
            let settings = container.makeSettingsHubViewModel()
            await settings.load()
            await settings.setMaximumDailyLessons(2)
            do {
                try await container.makeFixtureLessonSessionRepository()
                    .completeLesson(assignmentID: 42, startedAt: Date())
                XCTFail("The scripted response must be lost.")
            } catch NetworkError.noConnection {}
            for root in [container, makeFixtureContainer(
                scenario: .activeMidLevel, runID: runID, arguments: [argument]
            )] {
                let dashboard = root.makeDashboardViewModel()
                await dashboard.load()
                XCTAssertEqual(dashboard.lessonsCount, expectedCount, argument)
                XCTAssertTrue(root.isolation.snapshot().externalRequests.isEmpty)
            }
        }
    }

    func test_fixtureDailyLessons_whenLegacyReceiptsAndPendingRetryExist_preservesIdentityAndMigratesOnce() async throws {
        let runID = "daily-legacy-\(UUID().uuidString)"
        let arguments = ["-UITestLessonCompletionFailureAssignmentID", "43"]
        let container = makeFixtureContainer(
            scenario: .activeMidLevel, runID: runID, arguments: arguments
        )
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        defaults.set(try JSONEncoder().encode(Set([42])), forKey: "LessonSession.completedAssignments")
        let settings = container.makeSettingsHubViewModel()
        await settings.load()
        await settings.setMaximumDailyLessons(2)
        let originalTimestamp = Date()
        let repository = container.makeFixtureLessonSessionRepository(now: { originalTimestamp })
        do {
            try await repository.completeLesson(assignmentID: 43, startedAt: originalTimestamp)
            XCTFail("The first local save must fail.")
        } catch NetworkError.noConnection {}
        try await repository.persistLessonSession(LessonSessionSnapshot(
            remainingAssignmentIDs: [43], totalAssignmentCount: 1,
            phase: .quizzing, questionType: .meaning,
            pendingCompletionAssignmentID: 43, pendingCompletionStartedAt: originalTimestamp
        ))

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel, runID: runID, arguments: arguments
        )
        let restoredRepository = relaunched.makeFixtureLessonSessionRepository(now: { originalTimestamp })
        let restored = try await restoredRepository.loadPersistedLessonSession()
        XCTAssertEqual(restored?.pendingCompletionStartedAt, originalTimestamp)
        let migratedAllowance = try await restoredRepository.fetchDailyLessonAllowance()
        XCTAssertEqual(migratedAllowance, 1, "Undated legacy acceptance counts conservatively on migration day.")
        try await restoredRepository.completeLesson(assignmentID: 43, startedAt: originalTimestamp)
        let afterRetry = try await restoredRepository.fetchDailyLessonAllowance()
        XCTAssertEqual(afterRetry, 0)
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: originalTimestamp))
        let nextDay = relaunched.makeFixtureLessonSessionRepository(now: { tomorrow })
        let restoredAllowance = try await nextDay.fetchDailyLessonAllowance()
        XCTAssertEqual(restoredAllowance, 2, "Migration must not re-date receipts on every read.")
        let advanced = try await nextDay.fetchAvailableLessonQueue()
        XCTAssertEqual(advanced.map(\.assignmentID), [44])
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_highWorkloadFixtureLessons_whenBatchSizeIsTen_capsFreshQueueAndRestoresItOnRelaunch() async throws {
        let runID = "high-workload-lesson-batch-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let settings = container.makeSettingsHubViewModel()
        await settings.load()
        await settings.setLessonBatchSize(10)

        let repository = container.makeFixtureLessonSessionRepository()
        let availableQueue = try await repository.fetchAvailableLessonQueue()
        XCTAssertEqual(availableQueue.count, 80)

        let viewModel = container.makeLessonsViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertEqual(viewModel.progressText, "1/10")
        let persistedSession = try await repository.loadPersistedLessonSession()
        let persisted = try XCTUnwrap(persistedSession)
        XCTAssertEqual(persisted.totalAssignmentCount, 10)
        XCTAssertEqual(persisted.remainingAssignmentIDs.count, 10)
        XCTAssertEqual(
            persisted.remainingAssignmentIDs,
            availableQueue.prefix(10).map(\.assignmentID)
        )

        await settings.setLessonBatchSize(3)
        let relaunched = makeFixtureContainer(scenario: .highWorkload, runID: runID)
        let relaunchedRepository = relaunched.makeFixtureLessonSessionRepository()
        let relaunchedAvailableQueue = try await relaunchedRepository
            .fetchAvailableLessonQueue()
        let relaunchedLessonQueue = try await relaunchedRepository.fetchLessonQueue()
        XCTAssertEqual(relaunchedAvailableQueue.count, 80)
        XCTAssertEqual(
            relaunchedLessonQueue.map(\.assignmentID),
            persisted.remainingAssignmentIDs
        )

        let relaunchedViewModel = relaunched.makeLessonsViewModel()
        await relaunchedViewModel.load()

        XCTAssertEqual(relaunchedViewModel.state, .studying)
        XCTAssertEqual(relaunchedViewModel.progressText, "1/10")
        XCTAssertEqual(container.runtimeDependencyMode, .fixture(runID: runID))
        XCTAssertEqual(relaunched.runtimeDependencyMode, .fixture(runID: runID))
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_activeFixture_whenTodayAndProgressLoad_shareOneAccountSummary() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "activeMidLevel"]
        )
        let dashboard = container.makeDashboardViewModel()
        let progress = container.makeProgressOverviewViewModel()

        await dashboard.load()
        await progress.load()

        XCTAssertEqual(dashboard.state, .loaded)
        let dashboardProgress = try XCTUnwrap(dashboard.progress)

        let snapshot = try XCTUnwrap(progress.snapshot)
        let currentLevel = snapshot.currentLevelProgress
        XCTAssertEqual(dashboardProgress.currentLevel, snapshot.currentLevel)
        XCTAssertEqual(
            dashboardProgress.radicalProgress,
            DashboardItemProgress(
                passed: currentLevel.radicals.completed,
                total: currentLevel.radicals.total
            )
        )
        XCTAssertEqual(
            dashboardProgress.kanjiProgress,
            DashboardItemProgress(
                passed: currentLevel.kanji.completed,
                total: currentLevel.kanji.total
            )
        )
        XCTAssertEqual(
            dashboardProgress.vocabularyProgress,
            DashboardItemProgress(
                passed: currentLevel.vocabulary.completed,
                total: currentLevel.vocabulary.total
            )
        )
        XCTAssertEqual(
            dashboardProgress.srsStageCounts.apprentice,
            snapshot.srsCategories[.apprentice]?.total
        )
        XCTAssertEqual(
            dashboardProgress.srsStageCounts.guru,
            snapshot.srsCategories[.guru]?.total
        )
        XCTAssertEqual(
            dashboardProgress.srsStageCounts.master,
            snapshot.srsCategories[.master]?.total
        )
        XCTAssertEqual(
            dashboardProgress.srsStageCounts.enlightened,
            snapshot.srsCategories[.enlightened]?.total
        )
        XCTAssertEqual(
            dashboardProgress.srsStageCounts.burned,
            snapshot.srsCategories[.burned]?.total
        )
        let reviewActivity = snapshot.summary(for: .today)
        XCTAssertEqual(
            dashboardProgress.reviewsCompletedToday,
            reviewActivity.completed
        )
        XCTAssertEqual(
            dashboardProgress.reviewsCompletedPreviousDay,
            reviewActivity.previousCompleted
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonCompletion_whenAcceptedResponseIsLost_relaunchReconcilesWithoutResubmitting() async throws {
        let runID = "lesson-response-lost-accepted-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonCompletionResponseLostAcceptedOnce"]
        let startedAt = Date(timeIntervalSince1970: 1_725_000_101)
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The accepted fixture mutation must lose its first response.")
        } catch NetworkError.noConnection {}

        await repository.saveLessonSession(
            LessonSessionSnapshot(
                remainingAssignmentIDs: [42],
                totalAssignmentCount: 1,
                phase: .quizzing,
                questionType: .meaning,
                quizPrompts: [
                    LessonQuizPromptSnapshot(assignmentID: 42, questionType: .meaning)
                ],
                draftAnswer: "Ground",
                pendingCompletionAssignmentID: 42,
                pendingCompletionStartedAt: startedAt,
                submissionErrorMessage: "The response was lost."
            )
        )

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedRepository = relaunched.makeFixtureLessonSessionRepository()
        let restored = await relaunchedRepository.fetchLessonSession()

        XCTAssertEqual(restored?.pendingCompletionAssignmentID, 42)
        let relaunchedViewModel = relaunched.makeLessonsViewModel()
        await relaunchedViewModel.load()

        XCTAssertEqual(relaunchedViewModel.pendingCompletionAssignmentID, 42)
        XCTAssertEqual(relaunchedViewModel.primaryQuizActionTitle, "Check Status")
        XCTAssertTrue(
            relaunched.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.isEmpty
        )

        await relaunchedViewModel.retryPendingCompletion()

        XCTAssertNil(relaunchedViewModel.pendingCompletionAssignmentID)
        let reconciliation = try await relaunchedRepository.reconcileLessonCompletion(
            assignmentID: 42
        )
        let availableQueue = try await relaunchedRepository.fetchAvailableLessonQueue()
        XCTAssertEqual(reconciliation, .confirmedStarted)
        XCTAssertFalse(availableQueue.contains { $0.assignmentID == 42 })
        try await relaunchedRepository.completeLesson(
            assignmentID: 43,
            startedAt: startedAt.addingTimeInterval(60)
        )
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.acceptedResponseLost("noConnection")]
        )
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertEqual(
            relaunched.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.succeeded]
        )
    }

    func test_fixtureLessonCompletion_whenAcceptedResponseIsLost_exactDedupClearsEnvelope() async throws {
        let runID = "lesson-response-lost-accepted-dedup-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonCompletionResponseLostAcceptedOnce"]
        let startedAt = Date(timeIntervalSince1970: 1_725_000_151)
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The accepted fixture mutation must lose its first response.")
        } catch NetworkError.noConnection {}

        try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
        try await repository.completeLesson(
            assignmentID: 43,
            startedAt: startedAt.addingTimeInterval(60)
        )

        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.acceptedResponseLost("noConnection"), .deduplicated, .succeeded]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonCompletion_whenResponseLossWasNotAccepted_relaunchAuthorizesExactRetry() async throws {
        let runID = "lesson-response-lost-not-accepted-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonCompletionResponseLostNotAcceptedOnce"]
        let startedAt = Date(timeIntervalSince1970: 1_725_000_201)
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The not-accepted fixture mutation must lose its first response.")
        } catch NetworkError.noConnection {}
        do {
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("Retry must remain locked until read-only reconciliation.")
        } catch LessonCompletionReconciliationError.unavailable {}

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedRepository = relaunched.makeFixtureLessonSessionRepository()
        let reconciliation = try await relaunchedRepository.reconcileLessonCompletion(
            assignmentID: 42
        )
        XCTAssertEqual(reconciliation, .confirmedNotStarted)

        do {
            try await relaunchedRepository.completeLesson(
                assignmentID: 42,
                startedAt: startedAt.addingTimeInterval(1)
            )
            XCTFail("A retry with a different completion timestamp must fail closed.")
        } catch FixtureMutationContractError.conflictingIdempotencyPayload {}

        try await relaunchedRepository.completeLesson(assignmentID: 42, startedAt: startedAt)

        let availableQueue = try await relaunchedRepository.fetchAvailableLessonQueue()
        XCTAssertFalse(availableQueue.contains { $0.assignmentID == 42 })
        try await relaunchedRepository.completeLesson(
            assignmentID: 43,
            startedAt: startedAt.addingTimeInterval(60)
        )
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.failed("responseLostNotAccepted")]
        )
        XCTAssertEqual(
            relaunched.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.failed("conflictingIdempotencyPayload"), .succeeded, .succeeded]
        )
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonCompletion_whenReconciliationIsUnknown_failsClosedWithoutResubmitting() async throws {
        let runID = "lesson-response-lost-unknown-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonCompletionResponseLostUnknown"]
        let startedAt = Date(timeIntervalSince1970: 1_725_000_301)
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTFail("The fixture mutation must enter an unknown response-loss state.")
        } catch NetworkError.noConnection {}

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        do {
            _ = try await relaunched.makeFixtureLessonSessionRepository()
                .reconcileLessonCompletion(assignmentID: 42)
            XCTFail("Unknown reconciliation must fail closed.")
        } catch LessonCompletionReconciliationError.unavailable {}
        do {
            try await relaunched.makeFixtureLessonSessionRepository().completeLesson(
                assignmentID: 43,
                startedAt: startedAt
            )
            XCTFail("A mismatched Assignment must not replace the ambiguous identity.")
        } catch FixtureMutationContractError.conflictingIdempotencyPayload {}

        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .lessonCompletion
            }.map(\.result),
            [.failed("responseLostUnknown")]
        )
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonCompletion_whenEnvelopeIsPartialOrWrongType_failsClosedUntilExplicitReset() async throws {
        let seeds: [(String, Any)] = [
            ("partial", Data("{\"assignmentID\":42}".utf8)),
            ("wrong-type", "not-an-envelope")
        ]

        for (label, seed) in seeds {
            let runID = "lesson-corrupt-envelope-\(label)-\(UUID().uuidString)"
            let suiteName = "WaniKani.Fixtures.Account.\(runID)"
            generatedFixtureSuiteNames.insert(suiteName)
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
            // Admit a fresh account before corrupting its independent completion envelope.
            let first = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
            defaults.set(seed, forKey: UITestLessonSessionRepository.completionEnvelopeStorageKey)
            let startedAt = Date(timeIntervalSince1970: 1_725_000_351)

            do {
                try await first.makeFixtureLessonSessionRepository().completeLesson(
                    assignmentID: 42,
                    startedAt: startedAt
                )
                XCTFail("A \(label) envelope must fail closed.")
            } catch FixtureMutationContractError.corruptIdempotencyEnvelope {}

            let relaunched = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
            let repository = relaunched.makeFixtureLessonSessionRepository()
            do {
                try await repository.completeLesson(
                    assignmentID: 42,
                    startedAt: startedAt
                )
                XCTFail("A \(label) envelope must remain blocked after relaunch.")
            } catch FixtureMutationContractError.corruptIdempotencyEnvelope {}

            let didResetEnvelope = await repository.resetCorruptedCompletionEnvelope()
            XCTAssertTrue(didResetEnvelope)
            try await repository.completeLesson(assignmentID: 42, startedAt: startedAt)
            XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
            XCTAssertEqual(
                relaunched.isolation.snapshot().records.filter {
                    $0.kind == .lessonCompletion
                }.map(\.result),
                [.failed("corruptIdempotencyEnvelope"), .succeeded]
            )
        }
    }

    func test_fixtureLessonPersistence_whenFirstWriteFails_retriesExactSnapshotAcrossRootReconstruction() async throws {
        let runID = "lesson-persistence-write-fails-once-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonPersistenceState", "writeFailsOnce"]
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()
        let snapshot = LessonSessionSnapshot(
            remainingAssignmentIDs: [42, 43],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 42, questionType: .reading),
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            draftAnswer: "こう"
        )

        do {
            try await repository.persistLessonSession(snapshot)
            XCTFail("The first fixture persistence write must fail before replacing storage.")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .replacementFailed)
        }
        let storedAfterFailedWrite = try await repository.loadPersistedLessonSession()
        XCTAssertNil(storedAfterFailedWrite)

        try await repository.persistLessonSession(snapshot)

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let restored = try await relaunched.makeFixtureLessonSessionRepository()
            .loadPersistedLessonSession()
        XCTAssertEqual(restored, snapshot)
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .lessonSessionSave
            }.map(\.result),
            [.failed("replacementFailed"), .succeeded]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonPersistence_whenCorrupt_resetReloadsAndRemainsCleanAcrossRootReconstruction() async throws {
        let runID = "lesson-persistence-corrupt-\(UUID().uuidString)"
        let arguments = ["-FixtureLessonPersistenceState", "corrupted"]
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            _ = try await repository.loadPersistedLessonSession()
            XCTFail("Corrupt fixture progress must fail closed until explicit reset.")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        }

        let viewModel = container.makeLessonsViewModel()
        await viewModel.load()
        XCTAssertEqual(viewModel.sessionPersistenceRecovery?.actionTitle, "Reset Saved Progress")

        await viewModel.recoverSessionPersistence()

        XCTAssertEqual(viewModel.state, .studying)
        let recoveredSnapshot = try await repository.loadPersistedLessonSession()
        let recovered = try XCTUnwrap(recoveredSnapshot)
        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedRepository = relaunched.makeFixtureLessonSessionRepository()
        let restoredAfterRelaunch = try await relaunchedRepository.loadPersistedLessonSession()
        XCTAssertEqual(restoredAfterRelaunch, recovered)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonQueueDrift_whenLoaded_restoresOnlyTheSurvivingSavedAssignment() async throws {
        let runID = "lesson-queue-drift-\(UUID().uuidString)"
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: ["-FixtureLessonQueueDrift"]
        )
        let repository = container.makeFixtureLessonSessionRepository()
        let availableAssignmentIDs = try await repository
            .fetchAvailableLessonQueue()
            .map(\.assignmentID)
        let seededSession = await repository.fetchLessonSession()

        XCTAssertEqual(availableAssignmentIDs, [43, 44])
        XCTAssertEqual(seededSession?.remainingAssignmentIDs, [42, 43])

        let viewModel = container.makeLessonsViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.state, .quizzing)
        XCTAssertEqual(viewModel.currentSubject?.id, 101)
        XCTAssertEqual(viewModel.questionLabel, "Meaning")
        XCTAssertEqual(viewModel.progressText, "2/2")
        XCTAssertEqual(viewModel.userAnswer, "")
        let reconciledSession = await repository.fetchLessonSession()
        XCTAssertEqual(reconciledSession?.remainingAssignmentIDs, [43])
        XCTAssertEqual(
            reconciledSession?.quizPrompts,
            [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .reading)
            ]
        )
        XCTAssertNil(reconciledSession?.draftAnswer)
        XCTAssertFalse(container.isolation.snapshot().records.contains { record in
            record.kind == .lessonCompletion
        })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: ["-FixtureLessonQueueDrift"]
        )
        let relaunchedRepository = relaunchedContainer.makeFixtureLessonSessionRepository()
        let sessionBeforeRelaunchLoad = await relaunchedRepository.fetchLessonSession()
        XCTAssertEqual(sessionBeforeRelaunchLoad?.remainingAssignmentIDs, [43])

        let relaunchedViewModel = relaunchedContainer.makeLessonsViewModel()
        await relaunchedViewModel.load()

        XCTAssertEqual(relaunchedViewModel.state, .quizzing)
        XCTAssertEqual(relaunchedViewModel.currentSubject?.id, 101)
        XCTAssertEqual(relaunchedViewModel.questionLabel, "Meaning")
        XCTAssertEqual(relaunchedViewModel.progressText, "2/2")
        XCTAssertEqual(relaunchedViewModel.userAnswer, "")
        let relaunchedSession = await relaunchedRepository.fetchLessonSession()
        XCTAssertEqual(relaunchedSession?.remainingAssignmentIDs, [43])
        XCTAssertEqual(
            relaunchedSession?.quizPrompts,
            [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .reading)
            ]
        )
        XCTAssertNil(relaunchedSession?.draftAnswer)
        XCTAssertFalse(relaunchedContainer.isolation.snapshot().records.contains { record in
            record.kind == .lessonCompletion
        })
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureRuntimeExternalTransport_whenRequested_recordsPolicyViolationAndRejects() async throws {
        let runID = "fixture-deny-control-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        let themeSuiteName = "WaniKani.Fixtures.Theme.\(runID)"
        generatedFixtureSuiteNames.formUnion([accountSuiteName, themeSuiteName])
        let priorRunID = ProcessInfo.processInfo.environment["WANIKANI_UI_TEST_RUN_ID"]
        setenv("WANIKANI_UI_TEST_RUN_ID", runID, 1)
        defer {
            if let priorRunID {
                setenv("WANIKANI_UI_TEST_RUN_ID", priorRunID, 1)
            } else {
                unsetenv("WANIKANI_UI_TEST_RUN_ID")
            }
        }

        let markerURL = try XCTUnwrap(NetworkPolicyViolationRecorder.currentMarkerURL)
        try? FileManager.default.removeItem(at: markerURL)
        defer { try? FileManager.default.removeItem(at: markerURL) }
        let runtime = RootAppRuntime.make(
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let isolation = try XCTUnwrap(runtime.fixtureIsolation)

        do {
            let _: ResourceEnvelope<User> = try await runtime
                .makeExternalEffectsNetworkClient()
                .request(Endpoint(path: "/user"))
            XCTFail("Fixture external transport must reject every request.")
        } catch NetworkError.requestBlockedByPolicy {
            XCTAssertEqual(isolation.snapshot().externalRequests, ["GET /user"])
            XCTAssertTrue(FileManager.default.fileExists(atPath: markerURL.path))
        }
    }

    func test_fixtureMutationRecorder_whenLocalWriteContractsAreExercised_recordsPayloadsWithoutExternalAccess() async throws {
        let container = makeFixtureContainer(scenario: .activeMidLevel)
        let settings = container.makeSettingsHubViewModel()
        let reviewRepository = container.makeFixtureReviewSessionRepository()
        let lessonRepository = container.makeFixtureLessonSessionRepository()
        let studyMaterialRepository = container.makeFixtureSubjectStudyMaterialRepository()
        let communityMutationRepository = container.makeFixtureCommunityMutationRepository()
        let communityViewModel = container.makeCommunityViewModel()

        await settings.setLessonBatchSize(7)
        let reviewQueue = try await reviewRepository.startReviewSession()
        let reviewAssignment = try XCTUnwrap(reviewQueue.first)
        _ = try await reviewRepository.submitReview(
            assignmentId: reviewAssignment.id,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: Date(timeIntervalSince1970: 1_787_321_716.123)
        )
        try await lessonRepository.completeLesson(
            assignmentID: 42,
            startedAt: Date(timeIntervalSince1970: 1_725_000_401)
        )
        _ = try await studyMaterialRepository.upsertStudyMaterial(
            subjectID: 301,
            meaningNote: "Local fixture meaning note",
            readingNote: "Local fixture reading note",
            meaningSynonyms: ["Chamber"]
        )
        await communityViewModel.topicCreation.present(
            selectedCategoryID: 1,
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        communityViewModel.topicCreation.updateTitle("Local fixture topic")
        communityViewModel.topicCreation.updateBody("Local fixture topic body")
        await communityViewModel.topicCreation.submit()
        try await communityMutationRepository.createReply(
            topicId: 201,
            raw: "Local fixture reply"
        )
        try await communityMutationRepository.editPost(
            postId: 301,
            raw: "Edited local fixture post"
        )
        try await communityMutationRepository.likePost(postId: 301)
        try await communityMutationRepository.bookmarkPost(postId: 301)

        let snapshot = container.isolation.snapshot()
        let recordsByKind = Dictionary(grouping: snapshot.records, by: \.kind)

        XCTAssertEqual(
            recordsByKind[.settingsSave]?.last?.payload,
            ["lessonBatchSize": "7"]
        )
        XCTAssertEqual(
            recordsByKind[.reviewSubmission]?.last?.payload,
            [
                "incorrectMeaningAnswers": "1",
                "incorrectReadingAnswers": "2",
                "review.created_at": "2026-08-21T14:15:16.123Z"
            ]
        )
        XCTAssertEqual(recordsByKind[.lessonCompletion]?.last?.targetID, "42")
        XCTAssertEqual(
            recordsByKind[.reviewSubmission]?.last?.targetID,
            String(reviewAssignment.id)
        )
        XCTAssertEqual(
            recordsByKind[.studyMaterialUpdate]?.last?.payload,
            [
                "meaningNote": "Local fixture meaning note",
                "readingNote": "Local fixture reading note",
                "meaningSynonyms": "Chamber"
            ]
        )
        let topicRecords = await container.communityTopicCreationRecorder.recordedTopicMutations()
        XCTAssertEqual(topicRecords.count, 1)
        XCTAssertEqual(topicRecords.first?.attempt.title, "Local fixture topic")
        XCTAssertEqual(topicRecords.first?.attempt.rawBody, "Local fixture topic body")
        XCTAssertEqual(topicRecords.first?.attempt.categoryID, 1)
        XCTAssertEqual(topicRecords.first?.acceptedTopic?.id, 201)
        await communityViewModel.editing.present(
            subject: .topic(
                id: 201,
                originalTitle: "Local fixture topic",
                originalCategoryID: 1,
                canEdit: true
            ),
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        communityViewModel.editing.updateTopicTitle("Edited local fixture topic")
        communityViewModel.editing.updateTopicCategory(2)
        await communityViewModel.editing.submit()
        let editingRecords = await container.communityEditingRecorder.recordedEditingMutations()
        XCTAssertEqual(editingRecords.count, 1)
        XCTAssertEqual(editingRecords.first?.attempt.target, .topic(id: 201))
        XCTAssertEqual(
            editingRecords.first?.attempt.edited,
            .topicMetadata(title: "Edited local fixture topic", categoryID: 2)
        )
        XCTAssertEqual(editingRecords.first?.acceptedResult?.target, .topic(id: 201))
        XCTAssertEqual(
            recordsByKind[.communityReply]?.last?.payload,
            ["raw": "Local fixture reply"]
        )
        XCTAssertEqual(
            recordsByKind[.communityEdit]?.last?.payload,
            ["raw": "Edited local fixture post"]
        )
        XCTAssertEqual(recordsByKind[.communityLike]?.last?.targetID, "301")
        XCTAssertEqual(recordsByKind[.communityBookmark]?.last?.targetID, "301")
        XCTAssertTrue(snapshot.records.allSatisfy { $0.result == .succeeded })
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
    }

    func test_fixtureCommunityTopicCreationArguments_whenConstructed_mapEveryRootScenarioWithoutExternalAccess() async throws {
        enum ExpectedState {
            case corruptLedger
            case offline
            case rateLimited
            case permissionDenied
            case serverError
        }

        let cases: [(flag: String, expectedState: ExpectedState)] = [
            ("-FixtureCommunityTopicCreateCorruptLedger", .corruptLedger),
            ("-FixtureCommunityTopicCreateOfflineOnce", .offline),
            ("-FixtureCommunityTopicCreateRateLimitedOnce", .rateLimited),
            ("-FixtureCommunityTopicCreatePermissionDeniedOnce", .permissionDenied),
            ("-FixtureCommunityTopicCreateServerErrorOnce", .serverError)
        ]

        for testCase in cases {
            let container = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [testCase.flag]
            )
            let topicCreation = container.makeCommunityViewModel().topicCreation
            await topicCreation.present(
                selectedCategoryID: 7,
                availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
            )
            topicCreation.updateTitle("Frozen fixture topic")
            topicCreation.updateBody("The root mapping must never reach external transport.")
            await topicCreation.submit()

            let records = await container.communityTopicCreationRecorder
                .recordedTopicMutations()
            let requestCount = await container.communityTopicCreationRecorder
                .topicCreationRequestCount()

            switch testCase.expectedState {
            case .corruptLedger:
                XCTAssertEqual(topicCreation.state, .corruptLedger)
                XCTAssertTrue(records.isEmpty)
                XCTAssertEqual(requestCount, 0)

            case .offline:
                guard case .offline(let attempt) = topicCreation.state else {
                    XCTFail("Expected offline for \(testCase.flag), got \(topicCreation.state)")
                    continue
                }
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedTopic)
                XCTAssertEqual(requestCount, 1)

            case .rateLimited:
                guard case .rateLimited(let attempt, let retryAt) = topicCreation.state else {
                    XCTFail("Expected rate limit for \(testCase.flag), got \(topicCreation.state)")
                    continue
                }
                XCTAssertGreaterThan(retryAt, attempt.createdAt)
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedTopic)
                XCTAssertEqual(requestCount, 1)

            case .permissionDenied:
                XCTAssertEqual(topicCreation.state, .permissionDenied)
                XCTAssertEqual(records.count, 1)
                XCTAssertNil(records.first?.acceptedTopic)
                XCTAssertEqual(requestCount, 1)

            case .serverError:
                guard case .serverError(let attempt, let statusCode) = topicCreation.state else {
                    XCTFail("Expected server error for \(testCase.flag), got \(topicCreation.state)")
                    continue
                }
                XCTAssertEqual(statusCode, 503)
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedTopic)
                XCTAssertEqual(requestCount, 1)
            }

            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureCommunityTopicCreationResponseLoss_whenRuntimeReconstructs_reconcilesFrozenAttemptWithoutResubmission() async throws {
        let runID = "fixture-community-topic-response-loss-\(UUID().uuidString)"
        let arguments = ["-FixtureCommunityTopicCreateResponseLostAcceptedOnce"]
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstTopicCreation = firstContainer.makeCommunityViewModel().topicCreation
        await firstTopicCreation.present(
            selectedCategoryID: 7,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        firstTopicCreation.updateTitle("Frozen response-loss topic")
        firstTopicCreation.updateBody("The accepted attempt must reconcile without another write.")
        await firstTopicCreation.submit()

        guard case .ambiguous(let firstAttempt) = firstTopicCreation.state else {
            XCTFail("Response loss must preserve an ambiguous frozen attempt.")
            return
        }
        let firstRequestCount = await firstContainer.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(firstRequestCount, 1)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedTopicCreation = relaunchedContainer.makeCommunityViewModel().topicCreation
        await relaunchedTopicCreation.present(
            selectedCategoryID: nil,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        XCTAssertEqual(relaunchedTopicCreation.state, .ambiguous(firstAttempt))

        await relaunchedTopicCreation.reconcile()

        guard case .succeeded(let reconciledAttempt, let topic) = relaunchedTopicCreation.state else {
            XCTFail("The persisted accepted attempt must reconcile authoritatively.")
            return
        }
        XCTAssertEqual(reconciledAttempt, firstAttempt)
        XCTAssertEqual(topic.id, 201)
        XCTAssertEqual(topic.title, firstAttempt.title)
        let relaunchedRequestCount = await relaunchedContainer.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(relaunchedRequestCount, 0)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityTopicCreationResponseLossNotAccepted_whenRuntimeReconstructs_becomesRetryableWithoutResubmission() async throws {
        let runID = "fixture-community-topic-response-loss-not-accepted-\(UUID().uuidString)"
        let arguments = ["-FixtureCommunityTopicCreateResponseLostNotAcceptedOnce"]
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstTopicCreation = firstContainer.makeCommunityViewModel().topicCreation
        await firstTopicCreation.present(
            selectedCategoryID: 7,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        firstTopicCreation.updateTitle("Frozen unaccepted response-loss topic")
        firstTopicCreation.updateBody("Reconciliation must authorize an exact retry locally.")
        await firstTopicCreation.submit()

        guard case .ambiguous(let firstAttempt) = firstTopicCreation.state else {
            XCTFail("Response loss must preserve an ambiguous frozen attempt.")
            return
        }
        let firstRequestCount = await firstContainer.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(firstRequestCount, 1)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedTopicCreation = relaunchedContainer.makeCommunityViewModel().topicCreation
        await relaunchedTopicCreation.present(
            selectedCategoryID: nil,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        XCTAssertEqual(relaunchedTopicCreation.state, .ambiguous(firstAttempt))

        await relaunchedTopicCreation.reconcile()

        guard case .retryable(let reconciledAttempt, _) = relaunchedTopicCreation.state else {
            XCTFail("A confirmed unaccepted attempt must become exactly retryable.")
            return
        }
        XCTAssertEqual(reconciledAttempt, firstAttempt)
        let relaunchedRequestCount = await relaunchedContainer.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(relaunchedRequestCount, 0)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityTopicCreationHeldRequest_whenSubmitIsRepeated_recordsOneFrozenMutation() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureCommunityTopicCreateHoldFirstRequest"]
        )
        let topicCreation = container.makeCommunityViewModel().topicCreation
        await topicCreation.present(
            selectedCategoryID: 7,
            availableCategories: [CommunityCategory(id: 7, name: "Japanese Language")]
        )
        topicCreation.updateTitle("Single-flight fixture topic")
        topicCreation.updateBody("Repeated Submit must preserve one exact request.")

        let firstSubmit = Task { await topicCreation.submit() }
        await container.communityTopicCreationRecorder.waitUntilFirstRequestIsHeld()
        guard case .pending(let frozenAttempt) = topicCreation.state else {
            XCTFail("The held root scenario must expose its frozen pending attempt.")
            return
        }

        await topicCreation.submit()
        let heldRequestCount = await container.communityTopicCreationRecorder
            .topicCreationRequestCount()
        XCTAssertEqual(heldRequestCount, 1)

        await container.communityTopicCreationRecorder.releaseFirstRequest()
        await firstSubmit.value

        guard case .succeeded(let acceptedAttempt, let topic) = topicCreation.state else {
            XCTFail("Releasing the held request must complete the original attempt.")
            return
        }
        XCTAssertEqual(acceptedAttempt, frozenAttempt)
        XCTAssertEqual(topic.title, frozenAttempt.title)
        let records = await container.communityTopicCreationRecorder.recordedTopicMutations()
        XCTAssertEqual(records.map(\.attempt), [frozenAttempt])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityEditingArguments_whenConstructed_mapEveryRootScenarioWithoutExternalAccess() async throws {
        enum ExpectedState {
            case corruptLedger
            case offline
            case rateLimited
            case permissionDenied
            case serverError
            case ambiguousNotAccepted
        }

        let cases: [(flag: String, expectedState: ExpectedState)] = [
            ("-FixtureCommunityEditCorruptLedger", .corruptLedger),
            ("-FixtureCommunityEditOfflineOnce", .offline),
            ("-FixtureCommunityEditRateLimitedOnce", .rateLimited),
            ("-FixtureCommunityEditPermissionDeniedOnce", .permissionDenied),
            ("-FixtureCommunityEditServerErrorOnce", .serverError),
            ("-FixtureCommunityEditResponseLostNotAcceptedOnce", .ambiguousNotAccepted)
        ]

        for testCase in cases {
            let container = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [testCase.flag]
            )
            let editing = container.makeCommunityViewModel().editing
            await editing.present(
                subject: .post(
                    id: 1,
                    originalRawBody: "Original fixture body.",
                    canEdit: true
                ),
                availableCategories: []
            )
            editing.updatePostBody("Frozen edited fixture body.")
            await editing.submit()

            let records = await container.communityEditingRecorder.recordedEditingMutations()
            let requestCount = await container.communityEditingRecorder.editingRequestCount()

            switch testCase.expectedState {
            case .corruptLedger:
                XCTAssertEqual(editing.state, .corruptLedger)
                XCTAssertTrue(records.isEmpty)
                XCTAssertEqual(requestCount, 0)

            case .offline:
                guard case .offline(let attempt) = editing.state else {
                    XCTFail("Expected offline for \(testCase.flag), got \(editing.state)")
                    continue
                }
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedResult)
                XCTAssertEqual(requestCount, 1)

            case .rateLimited:
                guard case .rateLimited(let attempt, let retryAt) = editing.state else {
                    XCTFail("Expected rate limit for \(testCase.flag), got \(editing.state)")
                    continue
                }
                XCTAssertGreaterThan(retryAt, attempt.createdAt)
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedResult)
                XCTAssertEqual(requestCount, 1)

            case .permissionDenied:
                XCTAssertEqual(editing.state, .permissionDenied)
                XCTAssertEqual(records.count, 1)
                XCTAssertNil(records.first?.acceptedResult)
                XCTAssertEqual(requestCount, 1)

            case .serverError:
                guard case .serverError(let attempt, let statusCode) = editing.state else {
                    XCTFail("Expected server error for \(testCase.flag), got \(editing.state)")
                    continue
                }
                XCTAssertEqual(statusCode, 503)
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedResult)
                XCTAssertEqual(requestCount, 1)

            case .ambiguousNotAccepted:
                guard case .ambiguous(let attempt) = editing.state else {
                    XCTFail("Expected ambiguous for \(testCase.flag), got \(editing.state)")
                    continue
                }
                XCTAssertEqual(records.map(\.attempt), [attempt])
                XCTAssertNil(records.first?.acceptedResult)
                XCTAssertEqual(requestCount, 1)
                await editing.reconcile()
                guard case .retryable(let reconciledAttempt, _) = editing.state else {
                    XCTFail("The not-accepted root scenario must become exactly retryable.")
                    continue
                }
                XCTAssertEqual(reconciledAttempt, attempt)
            }

            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureCommunityEditingResponseLoss_whenRuntimeReconstructs_reconcilesFrozenAttemptWithoutResubmission() async throws {
        let runID = "fixture-community-edit-response-loss-\(UUID().uuidString)"
        let arguments = ["-FixtureCommunityEditResponseLostAcceptedOnce"]
        let subject = CommunityEditingSubject.topic(
            id: 201,
            originalTitle: "Original fixture topic",
            originalCategoryID: 1,
            canEdit: true
        )
        let categories = [
            CommunityCategory(id: 1, name: "Japanese Language"),
            CommunityCategory(id: 2, name: "Campfire")
        ]
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstEditing = firstContainer.makeCommunityViewModel().editing
        await firstEditing.present(subject: subject, availableCategories: categories)
        firstEditing.updateTopicTitle("Frozen edited fixture topic")
        firstEditing.updateTopicCategory(2)
        await firstEditing.submit()

        guard case .ambiguous(let firstAttempt) = firstEditing.state else {
            XCTFail("Response loss must preserve an ambiguous frozen edit.")
            return
        }
        let firstRequestCount = await firstContainer.communityEditingRecorder
            .editingRequestCount()
        XCTAssertEqual(firstRequestCount, 1)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedEditing = relaunchedContainer.makeCommunityViewModel().editing
        await relaunchedEditing.present(subject: subject, availableCategories: categories)
        XCTAssertEqual(relaunchedEditing.state, .ambiguous(firstAttempt))

        await relaunchedEditing.reconcile()

        guard case .succeeded(let reconciledAttempt, let result) = relaunchedEditing.state else {
            XCTFail("The persisted accepted edit must reconcile authoritatively.")
            return
        }
        XCTAssertEqual(reconciledAttempt, firstAttempt)
        XCTAssertEqual(result.target, .topic(id: 201))
        XCTAssertEqual(
            result.edited,
            .topicMetadata(title: "Frozen edited fixture topic", categoryID: 2)
        )
        let relaunchedRequestCount = await relaunchedContainer.communityEditingRecorder
            .editingRequestCount()
        XCTAssertEqual(relaunchedRequestCount, 0)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityEditingHeldRequest_whenSubmitIsRepeated_recordsOneFrozenMutation() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureCommunityEditHoldFirstRequest"]
        )
        let editing = container.makeCommunityViewModel().editing
        await editing.present(
            subject: .post(
                id: 1,
                originalRawBody: "Original held fixture body.",
                canEdit: true
            ),
            availableCategories: []
        )
        editing.updatePostBody("Single-flight held fixture body.")

        let firstSubmit = Task { await editing.submit() }
        await container.communityEditingRecorder.waitUntilFirstRequestIsHeld()
        guard case .pending(let frozenAttempt) = editing.state else {
            XCTFail("The held root editing scenario must expose its frozen pending attempt.")
            return
        }

        await editing.submit()
        let heldRequestCount = await container.communityEditingRecorder.editingRequestCount()
        XCTAssertEqual(heldRequestCount, 1)

        await container.communityEditingRecorder.releaseFirstRequest()
        await firstSubmit.value

        guard case .succeeded(let acceptedAttempt, let result) = editing.state else {
            XCTFail("Releasing the held edit must complete the original attempt.")
            return
        }
        XCTAssertEqual(acceptedAttempt, frozenAttempt)
        XCTAssertEqual(result.target, .post(id: 1))
        let records = await container.communityEditingRecorder.recordedEditingMutations()
        XCTAssertEqual(records.map(\.attempt), [frozenAttempt])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityFactory_whenResponseIsLostAndRuntimeReconstructs_restoresAndReconcilesWithoutProductionAccess() async throws {
        let runID = "fixture-community-relaunch-\(UUID().uuidString)"
        let arguments = ["-FixtureCommunityResponseLostAcceptedOnce"]
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstViewModel = firstContainer.makeCommunityViewModel()

        await firstViewModel.loadTopic(id: 1_001)
        let firstPost = try XCTUnwrap(firstViewModel.visiblePosts.first)
        XCTAssertEqual(firstPost.postNumber, 1)
        XCTAssertEqual(firstViewModel.replyCapability(for: try XCTUnwrap(firstViewModel.topicDetail)), .available)
        XCTAssertEqual(firstViewModel.postActionState(for: firstPost).likeCapability, .available)
        XCTAssertEqual(firstViewModel.postActionState(for: firstPost).bookmarkCapability, .available)

        await firstViewModel.presentReplyComposer(replyingTo: firstPost)
        firstViewModel.updateReplyDraft("Persist this exact fixture reply.", topicID: 1_001)
        await firstViewModel.submitReply()

        let frozenAttempt: CommunityMutationAttempt
        if case .ambiguous(let attempt) = firstViewModel.replyMutationState {
            frozenAttempt = attempt
        } else {
            XCTFail("An accepted response loss must remain ambiguous.")
            return
        }
        XCTAssertEqual(
            frozenAttempt.payload,
            .reply(
                topicID: 1_001,
                postNumber: 1,
                raw: "Persist this exact fixture reply."
            )
        )
        let firstRecords = await firstContainer.communityMutationRecorder.recordedMutations()
        XCTAssertEqual(firstRecords.map(\.attempt), [frozenAttempt])
        XCTAssertTrue(firstRecords.allSatisfy(\.accepted))
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let reconstructedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let reconstructedViewModel = reconstructedContainer.makeCommunityViewModel()
        await reconstructedViewModel.loadTopic(id: 1_001)

        guard case .ambiguous(let restoredAttempt) = reconstructedViewModel.replyMutationState else {
            XCTFail("The reconstructed root factory must restore the durable ambiguous attempt.")
            return
        }
        XCTAssertEqual(restoredAttempt, frozenAttempt)
        XCTAssertEqual(reconstructedViewModel.replyDraft, "Persist this exact fixture reply.")

        await reconstructedViewModel.reconcileReply()

        guard case .succeeded(let reconciledAttempt, _) = reconstructedViewModel.replyMutationState else {
            XCTFail("The reconstructed fixture recorder must reconcile the accepted local attempt.")
            return
        }
        XCTAssertEqual(reconciledAttempt, frozenAttempt)
        let reconstructedRecords = await reconstructedContainer.communityMutationRecorder
            .recordedMutations()
        XCTAssertTrue(
            reconstructedRecords.isEmpty,
            "Reconciliation after reconstruction must not submit the mutation again."
        )
        let unrelatedAttempt = CommunityMutationAttempt(
            id: "unrelated-pending-id",
            payload: .like(postID: firstPost.id),
            createdAt: frozenAttempt.createdAt
        )
        let unrelatedReconciliation = try await reconstructedContainer.communityMutationRecorder
            .reconcile(unrelatedAttempt)
        XCTAssertEqual(unrelatedReconciliation, .notAccepted)
        let mismatchedAcceptedID = CommunityMutationAttempt(
            id: frozenAttempt.id,
            payload: .like(postID: firstPost.id),
            createdAt: frozenAttempt.createdAt
        )
        do {
            _ = try await reconstructedContainer.communityMutationRecorder
                .reconcile(mismatchedAcceptedID)
            XCTFail("A reused accepted ID with a different frozen payload must fail loudly.")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .invalidResponse)
        }
        let nextAttempt = CommunityMutationAttempt(
            id: "second-local-attempt",
            payload: .reply(topicID: 1_001, postNumber: 1, raw: "Second local reply."),
            createdAt: frozenAttempt.createdAt.addingTimeInterval(1)
        )
        let nextResponse = try await reconstructedContainer.communityMutationRecorder
            .perform(nextAttempt)
        XCTAssertNil(
            nextResponse,
            "The scripted response-loss outcome must be consumed exactly once across reconstruction."
        )
        XCTAssertTrue(reconstructedContainer.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedAgain = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        ).makeCommunityViewModel()
        await relaunchedAgain.loadTopic(id: 1_001)
        XCTAssertEqual(relaunchedAgain.replyMutationState, .idle)
        XCTAssertTrue(relaunchedAgain.replyDraft.isEmpty)
    }

    func test_productionCommunityFactory_withoutExplicitCommunitySession_isSignedOutAndAccountStoresClear() async throws {
        let suiteName = "AppContainer.CommunityAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let oldAccount = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let draftStore = try XCTUnwrap(oldAccount.makeAccountScopedCommunityReplyDraftStore())
        let pendingStore = try XCTUnwrap(oldAccount.makeAccountScopedCommunityPendingMutationStore())
        let feedRateLimitStore = try XCTUnwrap(
            oldAccount.makeAccountScopedCommunityFeedRateLimitRecoveryStore()
        )
        let oldAccountScope = CommunityPaginationRecoveryScope(
            account: try XCTUnwrap(oldAccount.subjectNavigationAccountScope()),
            run: "production"
        )
        let feedRecovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: oldAccountScope,
            source: CommunityFeedRecoverySource(feed: .latest, categoryID: nil),
            retryDeadline: Date(timeIntervalSince1970: 1_787_321_719)
        )
        let attempt = CommunityMutationAttempt(
            id: "community-local-id",
            payload: .reply(topicID: 17, postNumber: 3, raw: "Local draft"),
            createdAt: Date(timeIntervalSince1970: 1_787_321_716)
        )
        await draftStore.saveDraft(
            CommunityReplyDraft(topicID: 17, replyToPostNumber: 3, raw: "Local draft")
        )
        await pendingStore.savePendingAttempt(attempt)
        let storedFeedRecovery = await feedRateLimitStore.replace(
            feedRecovery,
            ifRevision: 0
        )
        XCTAssertTrue(storedFeedRecovery)

        let productionViewModel = oldAccount.makeCommunityViewModel()
        let productionRepository = oldAccount.makeCommunityRepository()
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 17, title: "Fixture", postsCount: 1),
            posts: [],
            canReply: true
        )
        XCTAssertFalse(productionViewModel.canUseCommunityMutations)
        XCTAssertEqual(productionViewModel.replyCapability(for: detail), .signedOut)
        XCTAssertFalse(productionRepository is any CommunityMutationRepositoryProtocol)
        await productionViewModel.topicCreation.present(
            selectedCategoryID: 1,
            availableCategories: [CommunityCategory(id: 1, name: "Japanese Language")]
        )
        XCTAssertEqual(productionViewModel.topicCreation.capability, .signedOut)
        XCTAssertEqual(productionViewModel.topicCreation.state, .signedOut)
        await productionViewModel.editing.present(
            subject: .post(id: 1, originalRawBody: "Production body", canEdit: true),
            availableCategories: []
        )
        XCTAssertEqual(productionViewModel.editing.capability, .signedOut)
        XCTAssertEqual(productionViewModel.editing.state, .signedOut)

        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        let newAccountDraft = await newAccount.makeAccountScopedCommunityReplyDraftStore()?
            .draft(for: 17)
        let newAccountAttempts = await newAccount.makeAccountScopedCommunityPendingMutationStore()?
            .pendingAttempts()
        let reconstructedOldAccount = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let restoredFeedRecovery = await reconstructedOldAccount
            .makeAccountScopedCommunityFeedRateLimitRecoveryStore()?
            .snapshot(for: oldAccountScope, source: feedRecovery.source)
        let newAccountScope = CommunityPaginationRecoveryScope(
            account: try XCTUnwrap(newAccount.subjectNavigationAccountScope()),
            run: "production"
        )
        let newAccountFeedRecovery = await newAccount
            .makeAccountScopedCommunityFeedRateLimitRecoveryStore()?
            .snapshot(for: newAccountScope, source: feedRecovery.source)
        XCTAssertNil(newAccountDraft)
        XCTAssertTrue(newAccountAttempts?.isEmpty ?? false)
        XCTAssertEqual(
            restoredFeedRecovery,
            CommunityFeedRateLimitRecoverySnapshot(revision: 1, recovery: feedRecovery)
        )
        XCTAssertEqual(
            newAccountFeedRecovery,
            CommunityFeedRateLimitRecoverySnapshot(revision: 0, recovery: nil)
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        let archiveKey = try XCTUnwrap(defaults.dictionaryRepresentation().keys.first {
            $0.hasPrefix("WaniKani.Account.Community.FeedRateLimitRecovery.v1.")
                && defaults.data(forKey: $0) != nil
        })
        let heldCompletion = HeldCommunityCooldownCompletion()
        let staleWrite = Task {
            await heldCompletion.holdUntilReleased()
            return await feedRateLimitStore.replace(feedRecovery, ifRevision: 1)
        }
        await heldCompletion.waitUntilHeld()
        let unrelatedKey = "AppContainer.CommunityAccountScope.unrelated.\(UUID().uuidString)"
        let feedRegistryKey = "WaniKani.Account.Community.FeedRateLimitRecoveryKeys.v1"
        var malformedRegistry = defaults.stringArray(forKey: feedRegistryKey) ?? []
        malformedRegistry.append(unrelatedKey)
        defaults.set(malformedRegistry, forKey: feedRegistryKey)
        defaults.set("must survive", forKey: unrelatedKey)

        oldAccount.clearAccountScopedState()
        await heldCompletion.release()
        let staleWriteAccepted = await staleWrite.value
        let clearedDraft = await draftStore.draft(for: 17)
        let clearedAttempts = await pendingStore.pendingAttempts()
        let clearedFeedRecovery = await feedRateLimitStore.snapshot(
            for: oldAccountScope,
            source: feedRecovery.source
        )
        XCTAssertNil(clearedDraft)
        XCTAssertTrue(clearedAttempts.isEmpty)
        XCTAssertFalse(staleWriteAccepted)
        XCTAssertNil(defaults.object(forKey: archiveKey))
        XCTAssertEqual(defaults.string(forKey: unrelatedKey), "must survive")
        XCTAssertNil(defaults.object(forKey: feedRegistryKey))
        XCTAssertEqual(
            clearedFeedRecovery,
            CommunityFeedRateLimitRecoverySnapshot(revision: .max, recovery: nil)
        )

        let replacementStore = try XCTUnwrap(
            oldAccount.makeAccountScopedCommunityFeedRateLimitRecoveryStore()
        )
        let replacementScope = CommunityPaginationRecoveryScope(
            account: oldAccountScope.account,
            run: "production.1"
        )
        let replacementRecovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: replacementScope,
            source: feedRecovery.source,
            retryDeadline: feedRecovery.retryDeadline
        )
        let replacementAccepted = await replacementStore.replace(
            replacementRecovery,
            ifRevision: 0
        )
        let replacementSnapshot = await replacementStore.snapshot(
            for: replacementScope,
            source: replacementRecovery.source
        )
        XCTAssertTrue(replacementAccepted)
        XCTAssertEqual(
            replacementSnapshot,
            CommunityFeedRateLimitRecoverySnapshot(
                revision: 1,
                recovery: replacementRecovery
            )
        )
    }

    func test_productionCommunityCooldownAuthority_terminalGenerationDeniesHeldStaleWriter() async throws {
        let suiteName = "AppContainer.CommunityTerminalGeneration.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let container = AppContainer(
            apiTokenProvider: { "wk_terminal_generation_secret" },
            accountDefaultsSuiteName: suiteName
        )
        let account = try XCTUnwrap(container.subjectNavigationAccountScope())
        let authorityKey = "WaniKani.Account.Community.FeedRateLimitRecoveryAuthority.v1"
        let archiveKey = "WaniKani.Account.Community.FeedRateLimitRecovery.v1.\(account)"
        defaults.set(
            try JSONEncoder().encode(
                TestCommunityFeedCooldownAuthorityState(
                    version: 1,
                    generations: [account: UInt64.max - 1]
                )
            ),
            forKey: authorityKey
        )

        let store = try XCTUnwrap(
            container.makeAccountScopedCommunityFeedRateLimitRecoveryStore()
        )
        let oldScope = CommunityPaginationRecoveryScope(
            account: account,
            run: "production.\(UInt64.max - 1)"
        )
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: oldScope,
            source: CommunityFeedRecoverySource(feed: .latest, categoryID: nil),
            retryDeadline: Date(timeIntervalSince1970: 1_787_321_720)
        )
        let seeded = await store.replace(recovery, ifRevision: 0)
        XCTAssertTrue(seeded)

        let heldCompletion = HeldCommunityCooldownCompletion()
        let staleWrite = Task {
            await heldCompletion.holdUntilReleased()
            return await store.replace(recovery, ifRevision: 1)
        }
        await heldCompletion.waitUntilHeld()

        container.clearAccountScopedState()
        await heldCompletion.release()

        let staleWriteAccepted = await staleWrite.value
        let oldSnapshot = await store.snapshot(for: oldScope, source: recovery.source)
        XCTAssertFalse(staleWriteAccepted)
        XCTAssertNil(defaults.object(forKey: archiveKey))
        XCTAssertEqual(
            oldSnapshot,
            CommunityFeedRateLimitRecoverySnapshot(revision: .max, recovery: nil)
        )
        XCTAssertNil(
            container.makeAccountScopedCommunityFeedRateLimitRecoveryStore(),
            "The terminal authority generation must never project a writable scope."
        )
    }

    func test_fixtureCommunityFactory_whenFeedCooldownReconstructs_blocksLoadedRepositoryWithoutExternalAccess() async throws {
        let runID = "fixture-community-feed-cooldown-\(UUID().uuidString)"
        let firstContainer = makeFixtureContainer(
            scenario: .communityRateLimited,
            runID: runID
        )
        let firstViewModel = firstContainer.makeCommunityViewModel()

        await firstViewModel.showLatest()

        let defaults = try XCTUnwrap(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        let recoveryStore = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults,
            key: AppContainer.fixtureCommunityFeedRateLimitRecoveryKey
        )
        let scope = CommunityPaginationRecoveryScope(
            account: try XCTUnwrap(firstContainer.subjectNavigationAccountScope()),
            run: runID
        )
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let persisted = await recoveryStore.snapshot(for: scope, source: source)
        XCTAssertEqual(persisted.revision, 1)
        XCTAssertNotNil(persisted.recovery)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let reconstructedContainer = makeFixtureContainer(
            scenario: .communityLoaded,
            runID: runID
        )
        let reconstructedViewModel = reconstructedContainer.makeCommunityViewModel()
        await reconstructedViewModel.showLatest()

        guard case .rateLimited(let retryAfter) = reconstructedViewModel.state else {
            return XCTFail(
                "An uncached reconstructed fixture must honor the stored deadline before reading its loaded repository."
            )
        }
        XCTAssertGreaterThan(retryAfter, 0)
        XCTAssertTrue(reconstructedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureCommunityFactory_whenMutationLedgerIsMalformed_failsClosedWithoutExternalAccess() async throws {
        let runID = "fixture-community-corrupt-ledger-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        // Keep account admission valid while the independent Community receipt ledger is corrupt.
        _ = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        defaults.set(Data([0xFF, 0x00]), forKey: AppContainer.fixtureCommunityMutationRecorderStateKey)
        let container = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let attempt = CommunityMutationAttempt(
            id: "corrupt-ledger-attempt",
            payload: .like(postID: 1),
            createdAt: UITestDashboardFixture.now
        )

        let reconciliation = try await container.communityMutationRecorder.reconcile(attempt)
        XCTAssertEqual(reconciliation, .unknown)
        do {
            _ = try await container.communityMutationRecorder.perform(attempt)
            XCTFail("A malformed fixture receipt ledger must block new mutation dispatch.")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .invalidResponse)
        }
        let records = await container.communityMutationRecorder.recordedMutations()
        XCTAssertTrue(records.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewSubmission_whenRetrying_preservesOriginalCreatedAtWithoutExternalAccess() async throws {
        let runID = "fixture-review-created-at-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .submissionFailsOnce, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignmentID = try XCTUnwrap(container.reviewFixture?.assignment.id)
        let createdAt = Date(timeIntervalSince1970: 1_787_321_716.123)

        do {
            _ = try await repository.submitReview(
                assignmentId: assignmentID,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 2,
                createdAt: createdAt
            )
            XCTFail("The first local submission must fail once.")
        } catch NetworkError.noConnection {}

        let acceptedReview = try await repository.submitReview(
            assignmentId: assignmentID,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )
        let deduplicatedReview = try await repository.submitReview(
            assignmentId: assignmentID,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )

        let snapshot = container.isolation.snapshot()
        let records = snapshot.records.filter { $0.kind == .reviewSubmission }
        XCTAssertEqual(records.map(\.result), [.failed("noConnection"), .succeeded, .deduplicated])
        XCTAssertTrue(records.allSatisfy { record in
            record.payload == [
                "incorrectMeaningAnswers": "1",
                "incorrectReadingAnswers": "2",
                "review.created_at": "2026-08-21T14:15:16.123Z"
            ]
        })
        XCTAssertEqual(acceptedReview.data.createdAt, createdAt)
        XCTAssertEqual(deduplicatedReview.data.createdAt, createdAt)
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
    }

    func test_fixtureReviewAuxiliaryMeaningsArgument_whenRootFactoryIsExercised_exposesSafeManualScenario() async throws {
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewAuxiliaryMeanings"]
        )
        let viewModel = container.makeReviewsViewModel()

        await viewModel.load()

        let prompt = try XCTUnwrap(viewModel.prompt)
        XCTAssertEqual(prompt.questionType, .meaning)
        XCTAssertEqual(
            container.reviewFixture?.subject.auxiliaryMeanings,
            [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Space", type: "blacklist")
            ]
        )
        let material = try await container.makeFixtureReviewSessionRepository()
            .fetchStudyMaterial(subjectID: 301)
        XCTAssertEqual(material?.meaningSynonyms, ["Den"])

        viewModel.userAnswer = "Space"
        await viewModel.submitCurrentAnswer()

        XCTAssertEqual(viewModel.phase, .feedback)
        XCTAssertEqual(viewModel.lastAnswerCorrect, false)
        XCTAssertNil(viewModel.answerCorrection)
        XCTAssertEqual(viewModel.attemptHistory.count, 1)

        await viewModel.undo()
        XCTAssertEqual(viewModel.phase, .answering)
        XCTAssertTrue(viewModel.attemptHistory.isEmpty)

        viewModel.userAnswer = "Den"
        await viewModel.submitCurrentAnswer()

        XCTAssertEqual(viewModel.phase, .feedback)
        XCTAssertEqual(viewModel.lastAnswerCorrect, true)
        XCTAssertNil(viewModel.answerCorrection)
        XCTAssertEqual(viewModel.attemptHistory.count, 1)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureTerminalNReview_whenSubmittedThroughRoot_acceptsPendingNWithoutExternalRequests() async throws {
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewTerminalN"]
        )
        let viewModel = container.makeReviewsViewModel()
        await viewModel.load()

        XCTAssertEqual(container.reviewFixture?.subject.characters, "本")
        viewModel.userAnswer = "Book"
        await viewModel.submitCurrentAnswer()
        XCTAssertEqual(viewModel.lastAnswerCorrect, true)
        await viewModel.next()
        XCTAssertEqual(viewModel.prompt?.questionType, .reading)

        viewModel.userAnswer = "ほn"
        await viewModel.submitCurrentAnswer()
        XCTAssertEqual(viewModel.lastAnswerCorrect, true)
        XCTAssertEqual(viewModel.attemptHistory.count, 2)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)

        let ordinary = makeFixtureContainer(scenario: .reviews)
        XCTAssertEqual(ordinary.reviewFixture?.subject.characters, "部屋")
        XCTAssertEqual(ordinary.reviewFixture?.subject.readings.first?.reading, "へや")
    }

    func test_fixtureReviewsFactory_whenRootLifecycleIsInjected_retainsExactGeneration()
        async {
        let expected = ReviewSessionEffectGeneration(rawValue: 106)
        let lifecycle = ReviewSessionEffectLifecycle(generation: expected)
        let container = makeFixtureContainer(scenario: .reviews)

        let viewModel = container.makeReviewsViewModel(effectLifecycle: lifecycle)
        await viewModel.prefetchIfNeeded()

        XCTAssertEqual(viewModel.accountEffectGeneration, expected)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewCoordinator_whenSameAccountReactivates_retainsAccountScope() {
        let container = makeFixtureContainer(scenario: .reviews)
        let coordinator = RootReviewAccountEffectCoordinator(container: container)
        coordinator.activateAccount(revision: 4)
        let originalScope = coordinator.requireActiveScope()

        coordinator.activateAccount(revision: 4)

        XCTAssertTrue(originalScope === coordinator.requireActiveScope())
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewCoordinator_whenSignOutFails_replacesOnlyDrainedReviewScope()
        async {
        let container = makeFixtureContainer(scenario: .reviews)
        let coordinator = RootReviewAccountEffectCoordinator(container: container)
        coordinator.activateAccount(revision: 4)
        let originalScope = coordinator.requireActiveScope()

        let result = await coordinator.performAfterDraining(
            expectedGeneration: originalScope.generation,
            accountRevisionAfterTransition: { 4 }
        ) { false }
        let replacementScope = coordinator.requireActiveScope()

        XCTAssertEqual(result, .performed(false))
        XCTAssertFalse(originalScope === replacementScope)
        XCTAssertNotEqual(originalScope.generation, replacementScope.generation)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewCoordinator_whenSignOutSucceeds_clearsDrainedScope() async {
        let container = makeFixtureContainer(scenario: .reviews)
        let coordinator = RootReviewAccountEffectCoordinator(container: container)
        coordinator.activateAccount(revision: 4)
        let originalGeneration = coordinator.requireActiveScope().generation

        let result = await coordinator.performAfterDraining(
            expectedGeneration: originalGeneration,
            accountRevisionAfterTransition: { 5 }
        ) { true }

        XCTAssertEqual(result, .performed(true))
        XCTAssertNil(coordinator.activeScope)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewStaleSynonymsFailsTwice_whenRelaunched_preservesRetryThenRecoversAuthoritatively() async throws {
        let runID = "fixture-review-stale-synonyms-\(UUID().uuidString)"
        let arguments = [
            "-FixtureReviewAuxiliaryMeanings",
            "-FixtureReviewStaleSynonymsFailsTwice"
        ]
        let firstContainer = makeFixtureContainer(
            scenario: .reviews,
            runID: runID,
            arguments: arguments
        )
        let firstViewModel = firstContainer.makeReviewsViewModel()

        await firstViewModel.load()
        firstViewModel.userAnswer = "Den"
        await firstViewModel.submitCurrentAnswer()

        XCTAssertEqual(firstViewModel.phase, .answering)
        XCTAssertEqual(firstViewModel.userAnswer, "Den")
        XCTAssertNil(firstViewModel.lastAnswerCorrect)
        XCTAssertEqual(firstViewModel.answerSubmissionActionTitle, "Retry Check")
        XCTAssertTrue(firstViewModel.attemptHistory.isEmpty)
        XCTAssertFalse(firstViewModel.canUndo)
        XCTAssertFalse(firstContainer.isolation.snapshot().records.contains {
            $0.kind == .reviewSubmission
        })
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)

        let relaunchedContainer = makeFixtureContainer(
            scenario: .reviews,
            runID: runID,
            arguments: arguments
        )
        let relaunchedViewModel = relaunchedContainer.makeReviewsViewModel()

        await relaunchedViewModel.load()

        XCTAssertEqual(relaunchedViewModel.phase, .answering)
        XCTAssertEqual(relaunchedViewModel.userAnswer, "Den")
        XCTAssertNil(relaunchedViewModel.lastAnswerCorrect)
        XCTAssertEqual(relaunchedViewModel.answerSubmissionActionTitle, "Retry Check")
        XCTAssertTrue(relaunchedViewModel.attemptHistory.isEmpty)

        await relaunchedViewModel.submitCurrentAnswer()

        XCTAssertEqual(relaunchedViewModel.phase, .feedback)
        XCTAssertEqual(relaunchedViewModel.lastAnswerCorrect, true)
        XCTAssertNil(relaunchedViewModel.answerCorrection)
        XCTAssertEqual(relaunchedViewModel.attemptHistory.count, 1)
        XCTAssertFalse(relaunchedContainer.isolation.snapshot().records.contains {
            $0.kind == .reviewSubmission
        })
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewSubmission_whenAcceptedResponseIsLost_recoversIdempotentlyAndRejectsConflictingPayload() async throws {
        let runID = "fixture-review-response-lost-\(UUID().uuidString)"
        let firstContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID
        )
        let firstRepository = firstContainer.makeFixtureReviewSessionRepository()
        let assignmentID = try XCTUnwrap(firstContainer.reviewFixture?.assignment.id)
        let createdAt = Date(timeIntervalSince1970: 1_787_321_716.123)

        do {
            _ = try await firstRepository.submitReview(
                assignmentId: assignmentID,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 2,
                createdAt: createdAt
            )
            XCTFail("The accepted fixture response must be lost once.")
        } catch NetworkError.noConnection {}

        let relaunchedContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID
        )
        let relaunchedRepository = relaunchedContainer.makeFixtureReviewSessionRepository()
        let recovered = try await relaunchedRepository.submitReview(
            assignmentId: assignmentID,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )

        do {
            _ = try await relaunchedRepository.submitReview(
                assignmentId: assignmentID,
                incorrectMeaningAnswers: 9,
                incorrectReadingAnswers: 2,
                createdAt: createdAt
            )
            XCTFail("A conflicting retry must fail locally.")
        } catch FixtureMutationContractError.conflictingIdempotencyPayload {}

        let firstSnapshot = firstContainer.isolation.snapshot()
        let relaunchedSnapshot = relaunchedContainer.isolation.snapshot()
        XCTAssertEqual(
            firstSnapshot.records.filter { $0.kind == .reviewSubmission }.map(\.result),
            [.acceptedResponseLost("noConnection")]
        )
        XCTAssertEqual(
            relaunchedSnapshot.records.filter { $0.kind == .reviewSubmission }.map(\.result),
            [.deduplicated, .failed("idempotencyConflict")]
        )
        XCTAssertEqual(recovered.data.createdAt, createdAt)
        XCTAssertEqual(
            [firstSnapshot, relaunchedSnapshot]
                .flatMap(\.records)
                .filter {
                    $0.kind == .reviewSubmission &&
                    ($0.result == .succeeded || $0.result == .acceptedResponseLost("noConnection"))
                }
                .count,
            1
        )
        XCTAssertTrue(firstSnapshot.externalRequests.isEmpty)
        XCTAssertTrue(relaunchedSnapshot.externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenAcceptedResponseIsLost_reconcilesExactPayloadWithoutSecondSubmission() async throws {
        let runID = "fixture-review-journal-response-lost-\(UUID().uuidString)"
        let firstContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID
        )
        let firstRepository = firstContainer.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(firstContainer.reviewFixture?.assignment)
        let subject = try XCTUnwrap(firstContainer.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: Date(timeIntervalSince1970: 1_787_321_716.123)
        )
        let prepared = try await firstRepository.prepareReviewMutation(payload)

        let firstResult = try await firstRepository.submitReviewMutation(prepared)
        guard case .reconciliationRequired(let ambiguous) = firstResult else {
            XCTFail("The intentionally lost accepted response must require reconciliation.")
            return
        }

        let relaunchedContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID
        )
        let relaunchedRepository = relaunchedContainer.makeFixtureReviewSessionRepository()
        let restoredMutation = try await relaunchedRepository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        let restored = try XCTUnwrap(restoredMutation)
        XCTAssertEqual(restored, ambiguous)

        let reconciliation = try await relaunchedRepository.reconcileReviewMutation(restored)
        guard case .accepted(let accepted) = reconciliation else {
            XCTFail("Only the byte-equivalent accepted fixture payload may reconcile as accepted.")
            return
        }
        XCTAssertEqual(accepted.payload, payload)
        try await relaunchedRepository.finalizeAcceptedReviewMutation(accepted)
        let finalizedMutation = try await relaunchedRepository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        XCTAssertNil(finalizedMutation)

        let records = [firstContainer, relaunchedContainer]
            .flatMap { $0.isolation.snapshot().records }
            .filter { $0.kind == .reviewSubmission }
        XCTAssertEqual(records.map(\.result), [.acceptedResponseLost("noConnection")])
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenDirectAcceptedResultMismatches_remainsNonPOSTableAndNonFinalizable() async throws {
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewAcceptedResultMismatch"]
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await repository.prepareReviewMutation(payload)

        let result = try await repository.submitReviewMutation(prepared)
        guard case .reconciliationRequired(let uncertain) = result else {
            XCTFail("An incoherent accepted fixture result must remain uncertain.")
            return
        }
        XCTAssertNil(uncertain.acceptedResult)
        let durableAfterSubmission = try await repository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        XCTAssertEqual(durableAfterSubmission, uncertain)

        do {
            _ = try await repository.submitReviewMutation(uncertain)
            XCTFail("An uncertain mutation must never submit again.")
        } catch ReviewMutationError.postForbidden(let phase) {
            XCTAssertEqual(phase, .reconciliationRequired)
        }
        do {
            try await repository.finalizeAcceptedReviewMutation(uncertain)
            XCTFail("An uncertain mutation must never finalize.")
        } catch ReviewMutationError.postForbidden(let phase) {
            XCTAssertEqual(phase, .reconciliationRequired)
        }

        let durableAfterRejectedActions = try await repository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        XCTAssertEqual(durableAfterRejectedActions, uncertain)
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .reviewSubmission
            }.map(\.result),
            [.succeeded]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewReconciliation_whenAcceptedResultMismatches_preservesExactUncertainJournal() async throws {
        let runID = "fixture-review-reconciliation-mismatch-\(UUID().uuidString)"
        let arguments = ["-FixtureReviewAcceptedResultMismatch"]
        let firstContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID,
            arguments: arguments
        )
        let firstRepository = firstContainer.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(firstContainer.reviewFixture?.assignment)
        let subject = try XCTUnwrap(firstContainer.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await firstRepository.prepareReviewMutation(payload)
        let submission = try await firstRepository.submitReviewMutation(prepared)
        guard case .reconciliationRequired(let ambiguous) = submission else {
            XCTFail("The intentionally lost response must leave an uncertain mutation.")
            return
        }

        let relaunchedContainer = makeFixtureContainer(
            scenario: .submissionResponseLostOnce,
            runID: runID,
            arguments: arguments
        )
        let relaunchedRepository = relaunchedContainer.makeFixtureReviewSessionRepository()
        let restoredMutation = try await relaunchedRepository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        let restored = try XCTUnwrap(restoredMutation)
        XCTAssertEqual(restored, ambiguous)

        let reconciliation = try await relaunchedRepository.reconcileReviewMutation(restored)
        guard case .unknown(let unknown) = reconciliation else {
            XCTFail("An incoherent read-only result must not promote the journal to accepted.")
            return
        }
        XCTAssertEqual(unknown, ambiguous)
        let durableAfterReconciliation = try await relaunchedRepository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        XCTAssertEqual(durableAfterReconciliation, ambiguous)

        do {
            _ = try await relaunchedRepository.submitReviewMutation(unknown)
            XCTFail("A failed reconciliation must never authorize another submission.")
        } catch ReviewMutationError.postForbidden(let phase) {
            XCTAssertEqual(phase, .reconciliationRequired)
        }
        let records = [firstContainer, relaunchedContainer]
            .flatMap { $0.isolation.snapshot().records }
            .filter { $0.kind == .reviewSubmission }
        XCTAssertEqual(records.map(\.result), [.acceptedResponseLost("noConnection")])
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenIncoherentAcceptedSnapshotIsInjected_rejectsSaveAndFinalization() async throws {
        let container = makeFixtureContainer(scenario: .reviews)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: UITestDashboardFixture.now
        )
        let ambiguous = ReviewMutationSnapshot.prepared(
            payload,
            updatedAt: UITestDashboardFixture.now
        ).transitioning(
            to: .reconciliationRequired,
            updatedAt: UITestDashboardFixture.now
        )
        try await repository.saveReviewMutation(ambiguous)
        let incoherentReview = Review(
            id: 501,
            object: "review",
            url: "",
            dataUpdatedAt: UITestDashboardFixture.now,
            data: ReviewData(
                createdAt: payload.createdAt,
                assignmentID: payload.assignmentID,
                subjectID: payload.subjectID + 1,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: payload.incorrectReadingAnswers
            )
        )
        let forgedAccepted = ambiguous.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: incoherentReview,
                updatedAssignment: nil
            ),
            updatedAt: UITestDashboardFixture.now
        )

        do {
            try await repository.saveReviewMutation(forgedAccepted)
            XCTFail("An incoherent accepted snapshot must not enter the fixture journal.")
        } catch ReviewMutationError.journalMismatch {}
        do {
            try await repository.finalizeAcceptedReviewMutation(forgedAccepted)
            XCTFail("An incoherent accepted snapshot must not finalize local state.")
        } catch ReviewMutationError.journalMismatch {}

        let durableAfterRejectedInjection = try await repository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        XCTAssertEqual(durableAfterRejectedInjection, ambiguous)
        XCTAssertTrue(container.isolation.snapshot().records.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenRateLimited_usesAdvancingClockAndFrozenPayload() async throws {
        let clock = FixtureReviewClock(
            date: Date(timeIntervalSince1970: 1_787_321_716.123)
        )
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewSubmissionRateLimitedOnce"]
        )
        let repository = container.makeFixtureReviewSessionRepository(now: clock.now)
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: clock.now()
        )
        let prepared = try await repository.prepareReviewMutation(payload)

        let firstResult = try await repository.submitReviewMutation(prepared)
        guard case .retryable(let retryable) = firstResult else {
            XCTFail("The scripted 429 must be authoritatively retryable.")
            return
        }
        XCTAssertEqual(
            retryable.retryAvailableAt,
            clock.now().addingTimeInterval(3)
        )

        do {
            _ = try await repository.submitReviewMutation(retryable)
            XCTFail("The fixture must not retry before its advancing clock reaches the deadline.")
        } catch NetworkError.rateLimited(let retryAfter) {
            XCTAssertEqual(retryAfter, 3)
        }
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .reviewSubmission
            }.count,
            1
        )

        clock.advance(by: 3)
        let acceptedResult = try await repository.submitReviewMutation(retryable)
        guard case .accepted(let accepted) = acceptedResult else {
            XCTFail("The exact frozen payload must submit after the cooldown expires.")
            return
        }
        XCTAssertEqual(accepted.payload, payload)
        let submissionRecords = container.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission
        }
        XCTAssertEqual(
            submissionRecords.map(\.result),
            [.failed("rateLimited:3"), .succeeded]
        )
        XCTAssertTrue(submissionRecords.allSatisfy {
            $0.payload["review.created_at"] == "2026-08-21T14:15:16.123Z"
        })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenOfflineAfterPreflight_staysAmbiguousAndRejectsStaleSnapshot() async throws {
        let container = makeFixtureContainer(scenario: .submissionFailsOnce)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await repository.prepareReviewMutation(payload)
        let stale = ReviewMutationSnapshot.prepared(
            payload,
            updatedAt: prepared.updatedAt.addingTimeInterval(1)
        )

        do {
            _ = try await repository.submitReviewMutation(stale)
            XCTFail("A stale in-memory journal must fail before fixture transport.")
        } catch ReviewMutationError.journalMismatch {}
        XCTAssertTrue(container.isolation.snapshot().records.isEmpty)

        let result = try await repository.submitReviewMutation(prepared)
        guard case .reconciliationRequired(let ambiguous) = result else {
            XCTFail("Offline after preflight cannot prove that the POST was not accepted.")
            return
        }
        XCTAssertNil(ambiguous.retryAvailableAt)
        XCTAssertEqual(ambiguous.payload, payload)
        XCTAssertEqual(
            container.isolation.snapshot().records
                .filter { $0.kind == .reviewSubmission }.map(\.result),
            [.failed("noConnection")]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewUndo_whenSaveFails_rollsBackWholeEnvelopeThenCommitsOnce() async throws {
        let runID = "fixture-review-undo-envelope-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .reviews, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let pending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: subject.hasReadings,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        let meaning = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Meaning"
        )
        let reading = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Reading"
        )
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        try await repository.upsertPendingReview(pending)
        try await repository.upsertActiveQueueItem(meaning)
        let prepared = try await repository.prepareReviewMutation(payload)
        let session = ReviewSessionSnapshot.empty()
        let storedEnvelope = await repository.persistenceEnvelopeDataForTesting()
        let envelopeBeforeFailure = try XCTUnwrap(storedEnvelope)
        let recordsBeforeFailure = container.isolation.snapshot().records
        let writesBeforeFailure = await repository.persistenceWriteCountsForTesting()
        await repository.failNextPersistenceWriteForTesting()

        do {
            try await repository.persistReviewUndo(
                pendingProgress: .delete(assignmentID: assignment.id),
                activeQueueUpserts: [reading],
                activeQueueDeletes: [meaning],
                preparedMutationToDelete: prepared,
                sessionSnapshot: session
            )
            XCTFail("Expected the injected envelope write to fail.")
        } catch {}

        let envelopeAfterFailure = await repository.persistenceEnvelopeDataForTesting()
        XCTAssertEqual(envelopeAfterFailure, envelopeBeforeFailure)
        XCTAssertEqual(container.isolation.snapshot().records, recordsBeforeFailure)
        let writesAfterFailure = await repository.persistenceWriteCountsForTesting()
        XCTAssertEqual(writesAfterFailure.attempts, writesBeforeFailure.attempts + 1)
        XCTAssertEqual(writesAfterFailure.successes, writesBeforeFailure.successes)

        try await repository.persistReviewUndo(
            pendingProgress: .delete(assignmentID: assignment.id),
            activeQueueUpserts: [reading],
            activeQueueDeletes: [meaning],
            preparedMutationToDelete: prepared,
            sessionSnapshot: session
        )

        let pendingAfterSuccess = try await repository.fetchPendingReviews()
        let queueAfterSuccess = try await repository.fetchActiveQueueItems()
        let mutationAfterSuccess = try await repository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        let sessionAfterSuccess = try await repository.fetchReviewSession()
        XCTAssertTrue(pendingAfterSuccess.isEmpty)
        XCTAssertEqual(queueAfterSuccess, [reading])
        XCTAssertNil(mutationAfterSuccess)
        XCTAssertEqual(sessionAfterSuccess, session)
        let writesAfterSuccess = await repository.persistenceWriteCountsForTesting()
        XCTAssertEqual(writesAfterSuccess.attempts, writesAfterFailure.attempts + 1)
        XCTAssertEqual(writesAfterSuccess.successes, writesAfterFailure.successes + 1)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewFinalization_whenInterruptedAfterSave_relaunchesWithoutUndoOrMutation() async throws {
        let runID = "fixture-review-finalization-envelope-\(UUID().uuidString)"
        let container = makeFixtureContainer(
            scenario: .reviews,
            runID: runID,
            arguments: ["-FixtureReviewTerminateAfterAcceptedFinalization"]
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let pending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: subject.hasReadings,
            meaningCompleted: true,
            readingCompleted: true,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        try await repository.upsertPendingReview(pending)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let prepared = try await repository.prepareReviewMutation(payload)
        let submission = try await repository.submitReviewMutation(prepared)
        guard case .accepted(let accepted) = submission else {
            XCTFail("The local fixture should accept the frozen review payload.")
            return
        }
        let safeSession = ReviewSessionSnapshot.empty()

        do {
            try await repository.finalizeAcceptedReviewMutation(
                accepted,
                sessionSnapshot: safeSession
            )
            XCTFail("The fixture should interrupt only after committing the envelope.")
        } catch is CancellationError {}

        let relaunched = makeFixtureContainer(scenario: .reviews, runID: runID)
        let relaunchedRepository = relaunched.makeFixtureReviewSessionRepository()
        let pendingAfterRelaunch = try await relaunchedRepository.fetchPendingReviews()
        let mutationAfterRelaunch = try await relaunchedRepository.fetchReviewMutation(
            assignmentID: assignment.id
        )
        let sessionAfterRelaunch = try await relaunchedRepository.fetchReviewSession()
        XCTAssertTrue(pendingAfterRelaunch.isEmpty)
        XCTAssertNil(mutationAfterRelaunch)
        XCTAssertEqual(sessionAfterRelaunch, safeSession)
        XCTAssertEqual(
            container.isolation.snapshot().records
                .filter { $0.kind == .reviewSubmission }.map(\.result),
            [.succeeded]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewMutation_whenAcceptedRecordMismatches_requiresScriptedReconciliationBeforeRetry() async throws {
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewReconciliationNotAccepted"]
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let createdAt = Date(timeIntervalSince1970: 1_787_321_716.123)
        _ = try await repository.submitReview(
            assignmentId: assignment.id,
            incorrectMeaningAnswers: 9,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2,
            createdAt: createdAt
        )
        let prepared = try await repository.prepareReviewMutation(payload)

        let submission = try await repository.submitReviewMutation(prepared)
        guard case .reconciliationRequired(let ambiguous) = submission else {
            XCTFail("A mismatched accepted record must never become directly retryable.")
            return
        }
        XCTAssertEqual(ambiguous.phase, .reconciliationRequired)

        let reconciliation = try await repository.reconcileReviewMutation(ambiguous)
        guard case .notAccepted(let retryable) = reconciliation else {
            XCTFail("Only the explicit local status script may authorize a retry.")
            return
        }
        XCTAssertEqual(retryable.phase, .retryable)
        XCTAssertEqual(retryable.payload, payload)
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .reviewSubmission
            }.map(\.result),
            [.succeeded, .failed("idempotencyConflict")]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewReconciliation_whenOnlySubmittedIDExists_staysExplicitlyUnknown() async throws {
        let runID = "fixture-review-journal-unknown-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .reviews, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let ambiguous = ReviewMutationSnapshot.prepared(
            payload,
            updatedAt: UITestDashboardFixture.now
        ).transitioning(
            to: .reconciliationRequired,
            updatedAt: UITestDashboardFixture.now
        )
        try await repository.saveReviewMutation(ambiguous)

        let defaults = try XCTUnwrap(
            UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)")
        )
        defaults.set(
            try JSONEncoder().encode(Set([assignment.id])),
            forKey: "ReviewSession.submittedAssignmentIDs"
        )

        let result = try await repository.reconcileReviewMutation(ambiguous)

        guard case .unknown(let unknown) = result else {
            XCTFail("A submitted assignment ID alone must never manufacture acceptance.")
            return
        }
        XCTAssertEqual(unknown.phase, .reconciliationRequired)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewReconciliation_whenScriptProvesNotAccepted_becomesRetryableWithoutTransport() async throws {
        let container = makeFixtureContainer(
            scenario: .reviews,
            arguments: ["-FixtureReviewReconciliationNotAccepted"]
        )
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: UITestDashboardFixture.now
        )
        let ambiguous = ReviewMutationSnapshot.prepared(
            payload,
            updatedAt: UITestDashboardFixture.now
        ).transitioning(
            to: .reconciliationRequired,
            updatedAt: UITestDashboardFixture.now
        )
        try await repository.saveReviewMutation(ambiguous)

        let result = try await repository.reconcileReviewMutation(ambiguous)

        guard case .notAccepted(let retryable) = result else {
            XCTFail("The explicit local not-accepted script must make the frozen payload retryable.")
            return
        }
        XCTAssertEqual(retryable.phase, .retryable)
        XCTAssertEqual(retryable.payload, payload)
        XCTAssertTrue(container.isolation.snapshot().records.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureReviewAnswer_whenSessionProvided_persistsAtomicallyAcrossRelaunch() async throws {
        let runID = "fixture-review-session-envelope-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .reviews, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignment = try XCTUnwrap(container.reviewFixture?.assignment)
        let subject = try XCTUnwrap(container.reviewFixture?.subject)
        let pending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: subject.hasReadings,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        let session = ReviewSessionSnapshot.empty()

        try await repository.persistReviewAnswer(
            pendingReview: pending,
            activeQueueUpserts: [],
            activeQueueDeletes: [],
            sessionSnapshot: session
        )

        let relaunched = makeFixtureContainer(scenario: .reviews, runID: runID)
            .makeFixtureReviewSessionRepository()
        let restoredPending = try await relaunched.fetchPendingReviews()
        let restoredSession = try await relaunched.fetchReviewSession()
        XCTAssertEqual(restoredPending, [pending])
        XCTAssertEqual(restoredSession, session)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureResurrection_whenRetriedAndRelaunched_isRunScopedAndNeverUsesExternalTransport() async throws {
        let runID = "fixture-resurrection-\(UUID().uuidString)"
        let firstContainer = makeFixtureContainer(scenario: .burnedSubjects, runID: runID)
        let firstDetail = firstContainer.makeSubjectDetailViewModel(subjectID: 308)
        await firstDetail.load()
        let burnedAssignment = try XCTUnwrap(firstDetail.assignment)
        XCTAssertEqual(burnedAssignment.id, 2_308)
        XCTAssertEqual(burnedAssignment.srsStage, 9)
        XCTAssertTrue(firstDetail.supportsNativeResurrection)
        XCTAssertTrue(firstDetail.canResurrect)

        await firstDetail.resurrect()

        XCTAssertEqual(firstDetail.resurrectionState, .succeeded)
        XCTAssertEqual(firstDetail.assignment?.srsStage, 1)
        XCTAssertNil(firstDetail.assignment?.burnedAt)
        XCTAssertFalse(firstDetail.supportsNativeResurrection)
        XCTAssertFalse(firstDetail.canResurrect)

        let relaunchedContainer = makeFixtureContainer(scenario: .burnedSubjects, runID: runID)
        let relaunchedDetail = relaunchedContainer.makeSubjectDetailViewModel(subjectID: 308)
        await relaunchedDetail.load()
        XCTAssertEqual(relaunchedDetail.assignment?.srsStage, 1)
        XCTAssertNil(relaunchedDetail.assignment?.burnedAt)

        let relaunchedCatalog = relaunchedContainer.makeSubjectCatalogViewModel()
        await relaunchedCatalog.load(level: 4)
        XCTAssertEqual(
            relaunchedCatalog.subjects.first { $0.id == 308 }?.catalogState,
            .inReviews
        )

        _ = try await relaunchedContainer
            .makeFixtureAssignmentResurrectionRepository()
            .resurrect(assignmentID: 2_308)

        let separateRun = makeFixtureContainer(scenario: .burnedSubjects)
        let separateDetail = separateRun.makeSubjectDetailViewModel(subjectID: 308)
        await separateDetail.load()
        XCTAssertEqual(separateDetail.assignment?.srsStage, 9)
        XCTAssertNotNil(separateDetail.assignment?.burnedAt)

        XCTAssertEqual(
            firstContainer.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.succeeded]
        )
        XCTAssertEqual(
            relaunchedContainer.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.deduplicated]
        )
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(separateRun.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_subjectResurrectionStatusPresentation_routesEveryActiveStateToAccessibilityFocus() throws {
        let submitting = try XCTUnwrap(
            SubjectResurrectionStatusPresentation(state: .submitting)
        )
        let succeeded = try XCTUnwrap(
            SubjectResurrectionStatusPresentation(state: .succeeded)
        )
        let failed = try XCTUnwrap(
            SubjectResurrectionStatusPresentation(state: .failed("Offline."))
        )

        XCTAssertNil(SubjectResurrectionStatusPresentation(state: .idle))
        XCTAssertEqual(submitting.accessibilityIdentifier, "subject-detail-resurrect-loading")
        XCTAssertEqual(submitting.accessibilityLabel, "Resurrecting subject. Please wait.")
        XCTAssertEqual(succeeded.accessibilityIdentifier, "subject-detail-resurrect-success")
        XCTAssertEqual(succeeded.accessibilityLabel, "Resurrected. This item is back in Apprentice.")
        XCTAssertEqual(failed.accessibilityIdentifier, "subject-detail-resurrect-error")
        XCTAssertEqual(failed.accessibilityLabel, "Resurrection failed. Offline.")
        XCTAssertEqual(
            SubjectResurrectionAccessibilityPolicy.focusTarget(presentation: submitting),
            .progress
        )
        XCTAssertEqual(
            SubjectResurrectionAccessibilityPolicy.focusTarget(presentation: succeeded),
            .success
        )
        XCTAssertEqual(
            SubjectResurrectionAccessibilityPolicy.focusTarget(presentation: failed),
            .failure
        )
        XCTAssertNil(SubjectResurrectionAccessibilityPolicy.focusTarget(presentation: nil))
    }

    func test_fixtureResurrection_whenPreAcceptanceFails_relaunchRetriesExactAssignmentOnce() async throws {
        let runID = "fixture-resurrection-offline-\(UUID().uuidString)"
        let arguments = ["-FixtureAssignmentResurrectionOfflineOnce"]
        let first = makeFixtureContainer(
            scenario: .burnedSubjects,
            runID: runID,
            arguments: arguments
        )

        do {
            _ = try await first.makeFixtureAssignmentResurrectionRepository()
                .resurrect(assignmentID: 2_308)
            XCTFail("The first local resurrection request must fail before acceptance.")
        } catch NetworkError.noConnection {}

        let relaunched = makeFixtureContainer(
            scenario: .burnedSubjects,
            runID: runID
        )
        _ = try await relaunched.makeFixtureAssignmentResurrectionRepository()
            .resurrect(assignmentID: 2_308)

        XCTAssertEqual(
            first.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.failed("noConnection")]
        )
        XCTAssertEqual(
            relaunched.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.succeeded]
        )
        XCTAssertTrue(first.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureResurrection_whenRateLimited_preservesAbsoluteDeadlineAndExactIdentity() async throws {
        let runID = "fixture-resurrection-rate-limited-\(UUID().uuidString)"
        let arguments = ["-FixtureAssignmentResurrectionRateLimitedOnce"]
        let clock = FixtureReviewClock(date: UITestDashboardFixture.now)
        let first = makeFixtureContainer(
            scenario: .burnedSubjects,
            runID: runID,
            arguments: arguments
        )
        let firstRepository = first.makeFixtureAssignmentResurrectionRepository {
            clock.now()
        }

        do {
            _ = try await firstRepository.resurrect(assignmentID: 2_308)
            XCTFail("The first local resurrection request must be rate limited.")
        } catch NetworkError.rateLimited(let retryAfter) {
            XCTAssertEqual(retryAfter, 3)
        }
        do {
            _ = try await firstRepository.resurrect(assignmentID: 2_309)
            XCTFail("The pending retry identity must not be replaced.")
        } catch FixtureMutationContractError.conflictingIdempotencyPayload {}

        clock.advance(by: 2)
        let relaunched = makeFixtureContainer(
            scenario: .burnedSubjects,
            runID: runID
        )
        let relaunchedRepository = relaunched.makeFixtureAssignmentResurrectionRepository(
            now: { clock.now() }
        )
        do {
            _ = try await relaunchedRepository.resurrect(assignmentID: 2_308)
            XCTFail("The absolute fixture deadline must survive root reconstruction.")
        } catch NetworkError.rateLimited(let retryAfter) {
            XCTAssertEqual(retryAfter, 1)
        }

        clock.advance(by: 1)
        _ = try await relaunchedRepository.resurrect(assignmentID: 2_308)

        XCTAssertEqual(
            first.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.failed("rateLimited"), .failed("conflictingIdempotencyPayload")]
        )
        XCTAssertEqual(
            relaunched.isolation.snapshot().records
                .filter { $0.kind == .assignmentResurrection }.map(\.result),
            [.failed("rateLimited"), .succeeded]
        )
        XCTAssertTrue(first.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectSearch_whenQueryMatchesAuxiliaryMeaning_returnsSubject() async throws {
        let container = makeFixtureContainer(scenario: .activeMidLevel)
        let search = container.makeSubjectSearchViewModel()

        await search.searchImmediately(query: "chamber")

        XCTAssertEqual(search.state, .loaded)
        XCTAssertEqual(search.results.map(\.id), [301])
        XCTAssertEqual(search.results.first?.meanings.first?.meaning, "Room")
    }

    func test_fixtureSubjectSearch_whenOfficialAlternateReadingRequested_matchesRenderedOrder() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectSearchOfficialAlternateReading"]
        )
        let search = container.makeSubjectSearchViewModel()

        await search.searchImmediately(query: "へや")

        XCTAssertEqual(search.state, .loaded)
        XCTAssertEqual(search.results.map(\.id), [320, 301])
        XCTAssertEqual(search.results.map(\.primaryMeaning), ["Official", "Room"])
        XCTAssertEqual(search.results.map(\.primaryReading), ["そう", "へや"])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectCatalog_whenVocabularyIsSelected_includesKanaVocabulary() async {
        let container = makeFixtureContainer(scenario: .activeMidLevel)
        let catalog = container.makeSubjectCatalogViewModel()

        await catalog.load(level: 2)
        catalog.selectedType = .vocabulary

        XCTAssertTrue(catalog.visibleSubjects.contains { subject in
            subject.id == 315 && subject.object == "kana_vocabulary"
        })
        XCTAssertTrue(catalog.visibleSubjects.allSatisfy { subject in
            subject.object == "vocabulary" || subject.object == "kana_vocabulary"
        })
    }

    func test_fixtureSubjectNavigation_whenReconstructed_restoresSameRunAndClearsOnLogout() throws {
        let runID = "subject-navigation-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let container = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let scope = try XCTUnwrap(container.subjectNavigationAccountScope())
        let coordinator = container.makeSubjectNavigationRestorationCoordinator()
        _ = try XCTUnwrap(coordinator.activate(accountScope: scope))
        coordinator.receive(.search(query: "room"))
        coordinator.receive(
            .subject(
                SubjectNavigationReference(
                    family: .vocabulary,
                    identifier: .id(301)
                )
            )
        )

        let relaunched = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let restoredCoordinator = relaunched.makeSubjectNavigationRestorationCoordinator()
        _ = try XCTUnwrap(restoredCoordinator.activate(accountScope: scope))
        XCTAssertEqual(
            restoredCoordinator.state,
            SubjectNavigationRestorationState(
                root: .search(query: "room"),
                presentedSubject: SubjectNavigationReference(
                    family: .vocabulary,
                    identifier: .id(301)
                )
            )
        )
        XCTAssertTrue(
            relaunched.makeSubjectNavigationCandidates().contains {
                $0.id == 301 && $0.family == .vocabulary
            }
        )

        let otherRun = makeFixtureContainer(scenario: .activeMidLevel)
        let otherCoordinator = otherRun.makeSubjectNavigationRestorationCoordinator()
        _ = try XCTUnwrap(
            otherCoordinator.activate(
                accountScope: try XCTUnwrap(otherRun.subjectNavigationAccountScope())
            )
        )
        XCTAssertNil(otherCoordinator.state)

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: container.isolation,
            accountSuiteName: suiteName,
            accountDefaults: defaults
        ).logout()
        let clearedCoordinator = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID
        ).makeSubjectNavigationRestorationCoordinator()
        _ = try XCTUnwrap(clearedCoordinator.activate(accountScope: scope))
        XCTAssertNil(clearedCoordinator.state)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(otherRun.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectSearchRecovery_whenReconstructed_restoresFailureWithoutRequest() async throws {
        let runID = "subject-search-recovery-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID
        )
        let firstSearch = firstContainer.makeSubjectSearchViewModel()

        await firstSearch.searchImmediately(query: "offline-fixture")

        XCTAssertEqual(firstSearch.state, .failed(.offline))
        let relaunchedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID
        )
        let restoredSearch = relaunchedContainer.makeSubjectSearchViewModel()
        XCTAssertEqual(restoredSearch.query, "offline-fixture")
        XCTAssertEqual(restoredSearch.submittedQuery, "offline-fixture")
        XCTAssertEqual(restoredSearch.state, .failed(.offline))
        XCTAssertTrue(restoredSearch.isRetryAvailable)

        let separateRun = makeFixtureContainer(scenario: .activeMidLevel)
        XCTAssertNil(separateRun.makeSubjectSearchViewModel().recoverySnapshot)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(relaunchedContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(separateRun.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_productionSubjectSearchRecovery_whenCredentialChanges_isAccountScopedAndCleared() throws {
        let suiteName = "AppContainer.SubjectSearchRecoveryScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let token = SendableTokenBox("wk_subject_search_old_secret")
        let container = AppContainer(
            apiTokenProvider: token.read,
            accountDefaultsSuiteName: suiteName
        )
        let oldAccountSearch = container.makeSubjectSearchViewModel()
        oldAccountSearch.updateQuery("r")
        XCTAssertEqual(oldAccountSearch.recoverySnapshot?.query, "r")

        let oldAccountRestored = container.makeSubjectSearchViewModel()
        XCTAssertEqual(oldAccountRestored.query, "r")
        XCTAssertEqual(oldAccountRestored.state, .idle)

        token.write("wk_subject_search_new_secret")
        XCTAssertNil(container.makeSubjectSearchViewModel().recoverySnapshot)
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { key in
            key.contains("wk_subject_search_old_secret") ||
                key.contains("wk_subject_search_new_secret")
        })

        container.clearAccountScopedState()
        token.write("wk_subject_search_old_secret")
        XCTAssertNil(container.makeSubjectSearchViewModel().recoverySnapshot)
    }

    func test_productionSubjectNavigation_whenCredentialChanges_isAccountScopedAndRegisteredForClear() throws {
        let suiteName = "AppContainer.SubjectNavigationAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let token = SendableTokenBox("wk_subject_navigation_old_secret")
        let container = AppContainer(
            apiTokenProvider: token.read,
            accountDefaultsSuiteName: suiteName
        )
        let coordinator = container.makeSubjectNavigationRestorationCoordinator()
        let oldScope = try XCTUnwrap(container.subjectNavigationAccountScope())
        _ = try XCTUnwrap(coordinator.activate(accountScope: oldScope))
        coordinator.receive(.search(query: "private old-account query"))

        token.write("wk_subject_navigation_new_secret")
        let newScope = try XCTUnwrap(container.subjectNavigationAccountScope())
        _ = try XCTUnwrap(coordinator.activate(accountScope: newScope))
        XCTAssertNil(coordinator.state)
        XCTAssertNotEqual(oldScope, newScope)
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { key in
            key.contains("wk_subject_navigation_old_secret") ||
                key.contains("wk_subject_navigation_new_secret")
        })

        container.clearAccountScopedState()
        token.write("wk_subject_navigation_old_secret")
        let reconstructed = container.makeSubjectNavigationRestorationCoordinator()
        _ = try XCTUnwrap(reconstructed.activate(accountScope: oldScope))
        XCTAssertNil(reconstructed.state)
    }

    func test_fixtureReviewRepository_whenAnswerIsGraded_persistsPendingAndQueueChangesAtomically() async throws {
        let runID = "fixture-review-atomic-\(UUID().uuidString)"
        let container = makeFixtureContainer(scenario: .reviews, runID: runID)
        let repository = container.makeFixtureReviewSessionRepository()
        let assignmentID = try XCTUnwrap(container.reviewFixture?.assignment.id)
        let subjectID = try XCTUnwrap(container.reviewFixture?.subject.id)
        let subjectType = try XCTUnwrap(container.reviewFixture?.assignment.subjectType.rawValue)
        let hasReadings = try XCTUnwrap(container.reviewFixture?.subject.hasReadings)
        let firstPending = PendingReviewSnapshot(
            assignmentID: assignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            hasReadings: hasReadings,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        try await repository.upsertPendingReview(firstPending)

        let nextAssignmentID = assignmentID + 1
        let existingMeaning = ActiveQueueItemSnapshot(
            assignmentID: nextAssignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            questionType: "Meaning"
        )
        let queuedReading = ActiveQueueItemSnapshot(
            assignmentID: nextAssignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            questionType: "Reading"
        )
        try await repository.upsertActiveQueueItem(existingMeaning)

        let pending = PendingReviewSnapshot(
            assignmentID: nextAssignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            hasReadings: hasReadings,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        let writesBeforeBatch = await repository.persistenceWriteCountsForTesting()
        try await repository.persistReviewAnswer(
            pendingReview: pending,
            activeQueueUpserts: [queuedReading],
            activeQueueDeletes: [existingMeaning]
        )

        let persistedPending = try await repository.fetchPendingReviews()
        let persistedQueue = try await repository.fetchActiveQueueItems()
        let writesAfterBatch = await repository.persistenceWriteCountsForTesting()
        XCTAssertEqual(persistedPending, [firstPending, pending])
        XCTAssertEqual(persistedQueue, [queuedReading])
        XCTAssertEqual(writesAfterBatch.attempts, writesBeforeBatch.attempts + 1)
        XCTAssertEqual(writesAfterBatch.successes, writesBeforeBatch.successes + 1)
        let records = container.isolation.snapshot().records
        XCTAssertTrue(records.contains { record in
            record.kind == .pendingReviewSave && record.targetID == String(nextAssignmentID)
        })
        XCTAssertTrue(records.contains { record in
            record.kind == .activeReviewQueueUpsert &&
                record.targetID == "\(nextAssignmentID):Reading"
        })
        XCTAssertTrue(records.contains { record in
            record.kind == .activeReviewQueueDelete &&
                record.targetID == "\(nextAssignmentID):Meaning"
        })

        let relaunchedContainer = makeFixtureContainer(scenario: .reviews, runID: runID)
        let relaunchedRepository = relaunchedContainer.makeFixtureReviewSessionRepository()
        let relaunchedPending = try await relaunchedRepository.fetchPendingReviews()
        let relaunchedQueue = try await relaunchedRepository.fetchActiveQueueItems()
        let relaunchedHalfCompletions = try await relaunchedRepository.countHalfCompletions()
        XCTAssertEqual(relaunchedPending, [firstPending, pending])
        XCTAssertEqual(relaunchedQueue, [queuedReading])
        XCTAssertEqual(relaunchedHalfCompletions, 2)

        let recordsBeforeFailure = container.isolation.snapshot().records
        let stateBeforeFailure = try await repository.fetchPendingReviews()
        let queueBeforeFailure = try await repository.fetchActiveQueueItems()
        let writesBeforeFailure = await repository.persistenceWriteCountsForTesting()
        await repository.failNextPersistenceWriteForTesting()
        let failedPending = PendingReviewSnapshot(
            assignmentID: nextAssignmentID + 1,
            subjectID: subjectID,
            subjectType: subjectType,
            hasReadings: hasReadings,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: UITestDashboardFixture.now
        )
        do {
            try await repository.persistReviewAnswer(
                pendingReview: failedPending,
                activeQueueUpserts: [],
                activeQueueDeletes: [queuedReading]
            )
            XCTFail("Expected the injected combined-state write to fail.")
        } catch {
            // The injected failure must leave the previously encoded envelope untouched.
        }
        let writesAfterFailure = await repository.persistenceWriteCountsForTesting()
        let stateAfterFailure = try await repository.fetchPendingReviews()
        let queueAfterFailure = try await repository.fetchActiveQueueItems()
        XCTAssertEqual(writesAfterFailure.attempts, writesBeforeFailure.attempts + 1)
        XCTAssertEqual(writesAfterFailure.successes, writesBeforeFailure.successes)
        XCTAssertEqual(stateAfterFailure, stateBeforeFailure)
        XCTAssertEqual(queueAfterFailure, queueBeforeFailure)
        XCTAssertEqual(container.isolation.snapshot().records, recordsBeforeFailure)
    }

    func test_reviewPersistenceFailsOnce_whenAnswerIsRetried_advancesOnlyAfterDurableSave() async throws {
        let container = makeFixtureContainer(scenario: .reviewPersistenceFailsOnce)
        let viewModel = container.makeReviewsViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.state, .ready)
        let prompt = try XCTUnwrap(viewModel.prompt)
        viewModel.userAnswer = prompt.questionType == .meaning ? "room" : "へや"

        await viewModel.submitCurrentAnswer()

        XCTAssertEqual(viewModel.phase, .answering)
        XCTAssertEqual(
            viewModel.submissionError,
            "Answer couldn’t be saved. Local storage was temporarily unavailable. Try again."
        )
        XCTAssertFalse(viewModel.userAnswer.isEmpty)
        XCTAssertTrue(viewModel.attemptHistory.isEmpty)
        XCTAssertEqual(viewModel.remainingCount, 2)
        XCTAssertFalse(container.isolation.snapshot().records.contains { record in
            record.kind == .pendingReviewSave && record.result == .succeeded
        })

        await viewModel.submitCurrentAnswer()

        XCTAssertEqual(viewModel.phase, .feedback)
        XCTAssertNil(viewModel.submissionError)
        XCTAssertEqual(viewModel.attemptHistory.count, 1)
        XCTAssertEqual(viewModel.lastAnswerCorrect, true)
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .pendingReviewSave && $0.result == .succeeded
            }.count,
            1
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_progressItemListOverflowArgument_whenLoaded_exposesEveryFullListLocally() async {
        let container = makeFixtureContainer(
            scenario: .criticalItems,
            arguments: ["-FixtureProgressItemListOverflow"]
        )
        let viewModel = container.makeProgressOverviewViewModel()

        await viewModel.load()

        let criticalItems = viewModel.items(for: .critical)
        let recentlyUnlocked = viewModel.items(for: .recentlyUnlocked)
        let recentlyBurned = viewModel.items(for: .recentlyBurned)

        XCTAssertGreaterThan(criticalItems.count, ProgressOverviewViewModel.itemListSummaryLimit)
        XCTAssertGreaterThan(
            recentlyUnlocked.count,
            ProgressOverviewViewModel.itemListSummaryLimit
        )
        XCTAssertGreaterThan(
            recentlyBurned.count,
            ProgressOverviewViewModel.itemListSummaryLimit
        )
        XCTAssertEqual(
            criticalItems.compactMap(\.percentageCorrect),
            criticalItems.compactMap(\.percentageCorrect).sorted()
        )
        XCTAssertEqual(
            recentlyUnlocked.compactMap(\.date),
            recentlyUnlocked.compactMap(\.date).sorted(by: >)
        )
        XCTAssertEqual(
            recentlyBurned.compactMap(\.date),
            recentlyBurned.compactMap(\.date).sorted(by: >)
        )
        XCTAssertEqual(viewModel.selectedSummaryItems.count, 10)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeFixtureContainer(
        scenario: FixtureAccountScenario,
        runID: String? = nil,
        arguments: [String] = []
    ) -> UITestDashboardAppContainer {
        let resolvedRunID = runID ?? "fixture-profile-\(scenario.rawValue)-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(resolvedRunID)"
        generatedFixtureSuiteNames.insert(suiteName)
        return UITestDashboardFixture.makeContainer(
            for: scenario.legacyScenario,
            fixtureScenario: scenario,
            fixtureRunID: resolvedRunID,
            arguments: arguments
        )
    }

    private func makeLegacyFixtureContainer(
        scenario: UITestScenario
    ) -> UITestDashboardAppContainer {
        let runID = "legacy-fixture-\(scenario.rawValue)-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        return UITestDashboardFixture.makeContainer(
            for: scenario,
            fixtureRunID: runID,
            arguments: []
        )
    }

    private func bootstrapFailureKind(
        for scenario: FixtureAccountScenario
    ) async throws -> RootBootstrapFailure.Kind {
        do {
            try await FixtureRootAppBootstrapper(scenario: scenario).bootstrap(
                apiToken: "fixture-token",
                progress: { _ in }
            )
            XCTFail("Expected a typed fixture bootstrap failure for \(scenario.rawValue).")
            return .offline
        } catch {
            return RootBootstrapFailure(error: error).kind
        }
    }

    func test_apiTokenValidator_whenUserRequestSucceeds_usesCandidateToken() async throws {
        let networkClient = MockNetworkClient()
        networkClient.responses = [
            ResourceEnvelope(
                object: "user",
                url: "https://api.wanikani.com/v2/user",
                dataUpdatedAt: nil,
                data: User.mock()
            )
        ]
        let validator = WaniKaniAPITokenValidator(networkClient: networkClient)

        try await validator.validate(apiToken: "wk_candidate_token")

        let endpoint = try XCTUnwrap(networkClient.capturedEndpoints.first)
        XCTAssertEqual(endpoint.path, "/user")
        XCTAssertEqual(endpoint.method, .get)
        XCTAssertEqual(endpoint.headers["Authorization"], "Bearer wk_candidate_token")
        XCTAssertEqual(endpoint.headers["Wanikani-Revision"], "20170710")
    }

    func test_apiTokenValidator_whenUserRequestIsUnauthorized_propagatesFailure() async {
        let networkClient = MockNetworkClient()
        networkClient.responses = [NetworkError.unauthorized]
        let validator = WaniKaniAPITokenValidator(networkClient: networkClient)

        do {
            try await validator.validate(apiToken: "wk_invalid_token")
            XCTFail("An unauthorized token must not validate.")
        } catch NetworkError.unauthorized {
            XCTAssertEqual(networkClient.capturedEndpoints.map(\.path), ["/user"])
        } catch {
            XCTFail("Expected unauthorized, received \(error).")
        }
    }

    func test_routeCatalog_containsExpectedPrimaryTabs() {
        let container = AppContainer()
        let primaryRoutes = container.routeCatalog.filter(\.isPrimaryTab)

        XCTAssertEqual(primaryRoutes.count, 5)
        XCTAssertEqual(primaryRoutes.map(\.label), ["Today", "Reviews", "Lessons", "Progress", "Settings"])
    }

    func test_viewModelFactories_returnInstances() {
        let container = AppContainer()

        XCTAssertNotNil(container.makeDashboardViewModel())
        XCTAssertNotNil(container.makeReviewsViewModel())
        XCTAssertNotNil(container.makeLessonsViewModel())
    }

    func test_reviewsAndLessonsFactories_captureAccountGenerationPersistenceGuards() {
        var persistenceGuards: [@MainActor @Sendable () -> Bool] = []
        let container = AppContainer(
            studyMaterialRepositoryFactory: { persistenceGuard in
                persistenceGuards.append(persistenceGuard)
                return MockStudyMaterialRepository()
            }
        )

        _ = container.makeReviewsViewModel()
        _ = container.makeLessonsViewModel()
        _ = container.makeLessonContentReplayViewModel(
            request: LessonContentReplayRequest(
                orderedSubjectIDs: [],
                subjects: []
            )
        )

        XCTAssertEqual(persistenceGuards.count, 3)
        XCTAssertTrue(persistenceGuards.allSatisfy { $0() })

        container.clearAccountScopedState()

        XCTAssertTrue(persistenceGuards.allSatisfy { !$0() })
    }

    func test_startupPolicy_whenUsingDefaultArguments_prefetchesDashboardQueues() {
        let policy = RootAppStartupPolicy(arguments: [])

        XCTAssertEqual(policy.initialTab, .dashboard)
        XCTAssertTrue(policy.shouldPrefetchQueues)
        XCTAssertFalse(policy.usesFixtureProgressRepository)
    }

    func test_fixtureNotificationSettingsRecovery_whenConfirmed_recordsLocallyWithoutExternalOpen() throws {
        let runID = "fixture-notification-recovery-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let runtime = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated", "-UITesting"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let recorder = try XCTUnwrap(runtime.notificationSettingsRecoveryRecorder)

        let transition = NotificationSettingsRecoveryFlow.continueAfterConfirmation(
            isFixtureIsolated: true,
            recorder: recorder
        )

        XCTAssertEqual(
            transition,
            NotificationSettingsRecoveryTransition(state: .recordedInFixture, urlToOpen: nil)
        )
        let isolation = try XCTUnwrap(runtime.fixtureIsolation).snapshot()
        XCTAssertEqual(
            isolation.events.filter { $0.kind == .notificationSettingsRecoveryRecorded }.count,
            1
        )
        XCTAssertTrue(isolation.externalRequests.isEmpty)
        XCTAssertTrue(isolation.records.isEmpty)
    }

    func test_startupPolicy_whenUsingGenericUITestArguments_opensSettingsWithoutPrefetch() {
        let policy = RootAppStartupPolicy(arguments: ["-UITesting"])

        XCTAssertEqual(policy.initialTab, .settings)
        XCTAssertFalse(policy.shouldPrefetchQueues)
        XCTAssertFalse(policy.usesFixtureProgressRepository)
    }

    func test_startupPolicy_whenOpeningProgressFixture_disablesQueuePrefetch() {
        let policy = RootAppStartupPolicy(arguments: ["-UITestingInitialProgress"])

        XCTAssertEqual(policy.initialTab, .statistics)
        XCTAssertFalse(policy.shouldPrefetchQueues)
        XCTAssertTrue(policy.usesFixtureProgressRepository)
    }

    func test_startupPolicy_whenFixtureAccountRequestsProgress_opensHermeticProgress() {
        let policy = RootAppStartupPolicy(arguments: [
            "-FixtureAccount",
            "-FixtureInitialProgress"
        ])

        XCTAssertEqual(policy.initialTab, .statistics)
        XCTAssertFalse(policy.shouldPrefetchQueues)
        XCTAssertTrue(policy.usesFixtureProgressRepository)
    }

    func test_startupPolicy_whenOpeningStudyFixtures_selectsRequestedTabWithoutPrefetch() {
        let reviewsPolicy = RootAppStartupPolicy(
            arguments: ["-UITesting", "-UITestingInitialReviews"]
        )
        let lessonsPolicy = RootAppStartupPolicy(
            arguments: ["-UITesting", "-UITestingInitialLessons"]
        )
        let extraStudyPolicy = RootAppStartupPolicy(
            arguments: ["-UITesting", "-UITestingInitialExtraStudy"]
        )

        XCTAssertEqual(reviewsPolicy.initialTab, .reviews)
        XCTAssertFalse(reviewsPolicy.shouldPrefetchQueues)
        XCTAssertEqual(lessonsPolicy.initialTab, .lessons)
        XCTAssertFalse(lessonsPolicy.shouldPrefetchQueues)
        XCTAssertEqual(extraStudyPolicy.initialTab, .extraStudy)
        XCTAssertFalse(extraStudyPolicy.shouldPrefetchQueues)
    }

    func test_fixtureLessonPronunciationReplay_whenSelected_buildsHermeticSubject102ReplayWithoutMutation() async throws {
        let rejectedPolicy = RootAppStartupPolicy(arguments: [
            "-UITesting",
            "-FixtureLessonPronunciationReplay"
        ])
        XCTAssertFalse(rejectedPolicy.presentsLessonPronunciationReplay)

        let runID = "lesson-pronunciation-replay-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)",
            "WaniKani.Fixtures.Account.\(runID)-ordinary",
            "WaniKani.Fixtures.Theme.\(runID)-ordinary"
        ])
        let runtime = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureAccount",
                "-FixtureAccountAuthenticated",
                "-UITesting",
                "-FixtureLessonPronunciationReplay"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )

        XCTAssertTrue(runtime.startupPolicy.presentsLessonPronunciationReplay)
        XCTAssertEqual(runtime.startupPolicy.initialTab, .lessons)
        let request = try XCTUnwrap(runtime.initialLessonContentReplayRequest)
        XCTAssertEqual(request.orderedSubjectIDs, [102])
        XCTAssertEqual(request.restoredSubjectID, 102)
        let subject = try XCTUnwrap(request.orderedSubjects.first)
        XCTAssertEqual(subject.id, 102)
        XCTAssertEqual(subject.object, "vocabulary")
        XCTAssertFalse(subject.pronunciationAudios.isEmpty)

        let viewModel = runtime.container.makeLessonContentReplayViewModel(request: request)
        await viewModel.prefetchIfNeeded()

        XCTAssertTrue(viewModel.isContentReplay)
        XCTAssertEqual(viewModel.currentSubject?.id, 102)
        XCTAssertEqual(viewModel.pronunciationOptions.map(\.voiceName), ["Kyoko", "Kenichi"])
        XCTAssertTrue(viewModel.pronunciationOptions.allSatisfy {
            URL(string: $0.audio.url)?.isFileURL == true
        })
        XCTAssertTrue(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
        XCTAssertTrue(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        let factoryRecorder = RootFactoryRecorder()
        let presentationRuntime = RootAppRuntime(
            authentication: runtime.authentication,
            themeController: runtime.themeController,
            container: ForwardingFactoryProbe(
                base: runtime.container,
                recorder: factoryRecorder
            ),
            bootstrapper: runtime.bootstrapper,
            tokenValidator: runtime.tokenValidator,
            bootstrapStatus: runtime.bootstrapStatus,
            isFixture: true,
            fixtureIsolation: runtime.fixtureIsolation,
            fixtureAuthenticationState: runtime.fixtureAuthenticationState,
            startupPolicy: runtime.startupPolicy,
            initialLessonContentReplayRequest: request,
            onboardingProgressStore: runtime.onboardingProgressStore,
            subjectNavigationCoordinator: runtime.subjectNavigationCoordinator,
            subjectNavigationAccountScope: runtime.subjectNavigationAccountScope,
            subjectNavigationCandidates: runtime.subjectNavigationCandidates,
            pendingAuthenticationIntentStore: runtime.pendingAuthenticationIntentStore
        )
        let host = UIHostingController(rootView: RootView(runtime: presentationRuntime))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        for _ in 0..<100 where factoryRecorder.count(for: .lessonContentReplay) == 0 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(factoryRecorder.count(for: .lessonContentReplay), 1)
        XCTAssertTrue(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
        XCTAssertTrue(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        window.isHidden = true
        window.rootViewController = nil

        let ordinaryRuntime = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: ["-FixtureAccount", "-UITesting"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": "\(runID)-ordinary"]
        )
        XCTAssertNil(ordinaryRuntime.initialLessonContentReplayRequest)
    }

    func test_startupPolicy_whenScenarioFlagIsNotInUITest_ignoresScenario() {
        let policy = RootAppStartupPolicy(arguments: ["-UITestScenario", "activeMidLevel"])

        XCTAssertNil(policy.dashboardScenario)
        XCTAssertEqual(policy.initialTab, .dashboard)
        XCTAssertTrue(policy.shouldPrefetchQueues)
    }

    func test_startupPolicy_whenUITestScenarioIsActive_opensTodayWithoutPrefetch() {
        let policy = RootAppStartupPolicy(
            arguments: ["-UITesting", "-UITestScenario", "activeMidLevel"]
        )

        XCTAssertEqual(policy.dashboardScenario, .activeMidLevel)
        XCTAssertEqual(policy.initialTab, .dashboard)
        XCTAssertFalse(policy.shouldPrefetchQueues)
    }

    func test_startupPolicy_whenScenarioRequestsSettings_opensFixtureSettingsWithoutPrefetch() {
        let policy = RootAppStartupPolicy(
            arguments: [
                "-UITesting",
                "-UITestScenario", "activeMidLevel",
                "-UITestingInitialSettings"
            ]
        )

        XCTAssertEqual(policy.dashboardScenario, .activeMidLevel)
        XCTAssertEqual(policy.initialTab, .settings)
        XCTAssertFalse(policy.shouldPrefetchQueues)
    }

    func test_fixtureSettingsRetainedLoad_whenRetryIsCancelled_preservesScriptedFailureWithoutExternalRequest() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSettingsRetainedLoad"]
        )
        let viewModel = container.makeSettingsHubViewModel()

        await viewModel.load()

        XCTAssertEqual(viewModel.loadState, .loaded)
        XCTAssertEqual(viewModel.lessonBatchSize, 8)

        await viewModel.load()

        XCTAssertEqual(viewModel.loadState, .failed(.offline))
        XCTAssertEqual(viewModel.lessonBatchSize, 8)
        XCTAssertTrue(viewModel.preferenceControlsDisabled)

        let retryTask = Task { @MainActor in
            await viewModel.retryLoad()
        }
        while viewModel.loadState != .loading {
            await Task.yield()
        }

        retryTask.cancel()
        await retryTask.value

        XCTAssertEqual(viewModel.loadState, .failed(.offline))
        XCTAssertEqual(viewModel.lessonBatchSize, 8)
        XCTAssertTrue(viewModel.preferenceControlsDisabled)
        XCTAssertEqual(
            container.isolation.snapshot().events.filter {
                $0.kind == .settingsLoadAttempt
            }.compactMap(\.resource),
            ["1-success", "2-offline", "3-held-cancelled"]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_todayToolsCustomLayout_seedsOnlyMissingConfigurationAndPreservesSavedBytes() throws {
        let runID = "today-tools-layout-\(UUID().uuidString)"
        let arguments = [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureTodayToolsCustomLayout"
        ]
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        XCTAssertTrue(container.usesCanonicalCommonNamedAccount)
        XCTAssertEqual(container.studyProfile?.accountKind, FixtureAccountScenario.activeMidLevel.rawValue)
        let first = container.makeDashboardViewModel()
        XCTAssertEqual(first.widgetGroups.first?.widgets, [.reviewForecast])
        XCTAssertTrue(first.hiddenWidgetFamilies.contains(.extraStudy))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let store = UserDefaultsDashboardForecastConfigurationStore(
            defaults: defaults,
            key: AppContainer.fixtureForecastConfigurationKey
        )
        let existing = DashboardForecastConfiguration.defaults.replacing(
            widgetOrder: [.progress, .sessionSummary, .reviewForecast],
            hiddenWidgetFamilies: [.community]
        )
        XCTAssertTrue(store.saveConfiguration(existing))
        let before = try XCTUnwrap(defaults.data(forKey: AppContainer.fixtureForecastConfigurationKey))
        let restored = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        ).makeDashboardViewModel()
        XCTAssertEqual(restored.widgetGroups, existing.widgetGroups)
        XCTAssertEqual(restored.hiddenWidgetFamilies, existing.hiddenWidgetFamilies)
        XCTAssertEqual(defaults.data(forKey: AppContainer.fixtureForecastConfigurationKey), before)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_dashboardScenarioContainer_whenEagerFactoriesLoad_usesDeterministicStudyFixtures() async {
        let container = makeLegacyFixtureContainer(scenario: .activeMidLevel)
        let dashboardViewModel = container.makeDashboardViewModel()
        let reviewsViewModel = container.makeReviewsViewModel()
        let lessonsViewModel = container.makeLessonsViewModel()
        let progressViewModel = container.makeProgressOverviewViewModel()
        let settingsViewModel = container.makeSettingsHubViewModel()
        let extraStudyViewModel = container.makeExtraStudyViewModel()

        await dashboardViewModel.load()
        await reviewsViewModel.prefetchIfNeeded()
        await lessonsViewModel.prefetchIfNeeded()
        await lessonsViewModel.showNextStudySubject()
        await lessonsViewModel.showNextStudySubject()
        await progressViewModel.load()
        await settingsViewModel.load()
        await extraStudyViewModel.load(now: UITestDashboardFixture.now)

        XCTAssertEqual(dashboardViewModel.state, .loaded)
        XCTAssertEqual(reviewsViewModel.state, .ready)
        XCTAssertEqual(lessonsViewModel.state, .studying)
        XCTAssertTrue(lessonsViewModel.shouldAutoplayAudio)
        XCTAssertEqual(lessonsViewModel.pronunciationOptions.map(\.voiceName), ["Kyoko", "Kenichi"])
        XCTAssertEqual(
            lessonsViewModel.pronunciationOptions.map(\.accessibilityIdentifier),
            [
                "lesson-pronunciation-voice-2-source-2",
                "lesson-pronunciation-voice-1-source-1"
            ]
        )
        let repeatedLessonsViewModel = container.makeLessonsViewModel()
        await repeatedLessonsViewModel.prefetchIfNeeded()
        await repeatedLessonsViewModel.showNextStudySubject()
        await repeatedLessonsViewModel.showNextStudySubject()
        XCTAssertEqual(
            repeatedLessonsViewModel.pronunciationAudioURL,
            lessonsViewModel.pronunciationAudioURL,
            "The fixture seed must select the same logical voice across fresh sessions."
        )
        let replaySubject = try? XCTUnwrap(lessonsViewModel.currentSubject)
        if let replaySubject {
            let replayViewModel = container.makeLessonContentReplayViewModel(
                request: LessonContentReplayRequest(
                    orderedSubjectIDs: [replaySubject.id],
                    subjects: [replaySubject]
                )
            )
            await replayViewModel.prefetchIfNeeded()
            XCTAssertEqual(
                replayViewModel.pronunciationOptions.map(\.voiceName),
                ["Kyoko", "Kenichi"]
            )
        } else {
            XCTFail("The fixture vocabulary subject must remain available for content replay.")
        }
        XCTAssertEqual(progressViewModel.snapshot?.summary(for: .pastSevenDays).completed, 32)
        XCTAssertTrue(settingsViewModel.autoplayAudio)
        XCTAssertEqual(settingsViewModel.lessonBatchSize, 5)
        XCTAssertEqual(extraStudyViewModel.snapshot.recentMistakes.map(\.id), [10, 18, 26])
        XCTAssertEqual(extraStudyViewModel.count(for: .recentMistakes), 3)
        extraStudyViewModel.start(mode: .recentMistakes)
        XCTAssertEqual(extraStudyViewModel.currentSubject?.id, 10)
        XCTAssertEqual(extraStudyViewModel.currentSubject, extraStudyViewModel.snapshot.recentMistakes.first)

        // The explicit answer-variant diagnostic still carries the auxiliary-answer contract.
        let vocabularyContainer = makeFixtureContainer(
            scenario: .activeMidLevel, arguments: ["-FixtureExtraStudyAnswerVariants"]
        )
        let vocabularyStudy = vocabularyContainer.makeExtraStudyViewModel()
        await vocabularyStudy.load(now: UITestDashboardFixture.now)
        vocabularyStudy.start(mode: .recentMistakes)
        XCTAssertEqual(vocabularyStudy.currentSubject?.id, 301)
        XCTAssertEqual(
            vocabularyStudy.currentSubject?.auxiliaryMeanings,
            [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "House", type: "blacklist")
            ]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(vocabularyContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureExtraStudySession_whenRootIsReconstructed_restoresUntilAccountLogout() async throws {
        let runID = "extra-study-relaunch-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(accountSuiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: accountSuiteName))
        defaults.removePersistentDomain(forName: accountSuiteName)

        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        )
        let firstSession = firstContainer.makeExtraStudyViewModel()
        await firstSession.load(now: UITestDashboardFixture.now)
        XCTAssertEqual(firstSession.snapshot.recentMistakes.map(\.id), [10, 18, 26])
        XCTAssertEqual(firstSession.count(for: .recentMistakes), 3)
        firstSession.start(mode: .recentMistakes)
        XCTAssertEqual(firstSession.selectedMode, .recentMistakes)
        XCTAssertEqual(firstSession.remainingCount, 3)
        firstSession.userAnswer = "remembered draft"
        let persistedStore = UserDefaultsExtraStudySessionStore(
            defaults: defaults,
            key: AppContainer.fixtureExtraStudySessionKey
        )
        let persistedSnapshot = try XCTUnwrap(persistedStore.loadSession())
        XCTAssertEqual(persistedSnapshot.mode, .recentMistakes)
        XCTAssertEqual(persistedSnapshot.queueSubjectIDs, [10, 18, 26])
        XCTAssertEqual(persistedSnapshot.userAnswer, "remembered draft")
        XCTAssertNotNil(persistedSnapshot.savedSessionProjection)

        let relaunchedContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        )
        let restoredSession = relaunchedContainer.makeExtraStudyViewModel()
        await restoredSession.load(now: UITestDashboardFixture.now)
        let restoredDashboard = relaunchedContainer.makeDashboardViewModel()
        restoredDashboard.refreshSavedExtraStudySession()

        XCTAssertEqual(restoredSession.selectedMode, .recentMistakes)
        XCTAssertEqual(restoredSession.userAnswer, "remembered draft")
        XCTAssertEqual(restoredSession.currentSubject?.id, 10)
        XCTAssertEqual(restoredSession.remainingCount, 3)
        XCTAssertEqual(restoredDashboard.savedExtraStudySession?.mode, .recentMistakes)
        XCTAssertEqual(restoredDashboard.savedExtraStudySession?.progressText, "3 of 3 items left")

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: FixtureIsolationBoundary(),
            accountSuiteName: accountSuiteName,
            accountDefaults: defaults
        ).logout()
        XCTAssertNil(defaults.data(forKey: AppContainer.fixtureExtraStudySessionKey))

        let signedOutContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        )
        let clearedSession = signedOutContainer.makeExtraStudyViewModel()
        await clearedSession.load(now: UITestDashboardFixture.now)
        let clearedDashboard = signedOutContainer.makeDashboardViewModel()
        clearedDashboard.refreshSavedExtraStudySession()

        XCTAssertNil(clearedSession.selectedMode)
        XCTAssertNil(clearedDashboard.savedExtraStudySession)
        XCTAssertNil(defaults.data(forKey: AppContainer.fixtureExtraStudySessionKey))
        for container in [firstContainer, relaunchedContainer, signedOutContainer] {
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureForecastConfiguration_whenRootIsReconstructed_restoresOnlySameAccountAndClearsOnLogout() throws {
        let firstRunID = "forecast-account-a-\(UUID().uuidString)"
        let secondRunID = "forecast-account-b-\(UUID().uuidString)"
        let firstSuiteName = "WaniKani.Fixtures.Account.\(firstRunID)"
        let secondSuiteName = "WaniKani.Fixtures.Account.\(secondRunID)"
        generatedFixtureSuiteNames.formUnion([firstSuiteName, secondSuiteName])
        let firstDefaults = try XCTUnwrap(UserDefaults(suiteName: firstSuiteName))
        firstDefaults.removePersistentDomain(forName: firstSuiteName)

        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        )
        let configuredDashboard = firstContainer.makeDashboardViewModel()
        configuredDashboard.setForecastPeriod(.next24Hours, isVisible: false)
        configuredDashboard.setPriorityReviews(.next5Days, isVisible: false)
        configuredDashboard.setAvailablePriorityReviewsVisible(true)

        let relaunchedDashboard = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeDashboardViewModel()
        XCTAssertFalse(relaunchedDashboard.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(relaunchedDashboard.isForecastPeriodVisible(.next5Days))
        XCTAssertTrue(relaunchedDashboard.isPriorityReviewsVisible(.next24Hours))
        XCTAssertFalse(relaunchedDashboard.isPriorityReviewsVisible(.next5Days))
        XCTAssertTrue(relaunchedDashboard.showsAvailablePriorityReviews)

        let otherAccountDashboard = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: secondRunID,
            arguments: []
        ).makeDashboardViewModel()
        XCTAssertTrue(DashboardForecastPeriod.allCases.allSatisfy {
            otherAccountDashboard.isForecastPeriodVisible($0)
        })
        XCTAssertTrue(DashboardForecastPeriod.allCases.allSatisfy {
            otherAccountDashboard.isPriorityReviewsVisible($0)
        })
        XCTAssertFalse(otherAccountDashboard.showsAvailablePriorityReviews)

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: FixtureIsolationBoundary(),
            accountSuiteName: firstSuiteName,
            accountDefaults: firstDefaults
        ).logout()

        let clearedDashboard = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeDashboardViewModel()
        XCTAssertTrue(DashboardForecastPeriod.allCases.allSatisfy {
            clearedDashboard.isForecastPeriodVisible($0)
        })
        XCTAssertTrue(DashboardForecastPeriod.allCases.allSatisfy {
            clearedDashboard.isPriorityReviewsVisible($0)
        })
        XCTAssertFalse(clearedDashboard.showsAvailablePriorityReviews)
    }

    func test_fixtureProgressHeatMapConfiguration_whenRootIsReconstructed_restoresOnlySameAccountAndClearsOnLogout() throws {
        let firstRunID = "progress-heat-map-account-a-\(UUID().uuidString)"
        let secondRunID = "progress-heat-map-account-b-\(UUID().uuidString)"
        let firstSuiteName = "WaniKani.Fixtures.Account.\(firstRunID)"
        let secondSuiteName = "WaniKani.Fixtures.Account.\(secondRunID)"
        generatedFixtureSuiteNames.formUnion([firstSuiteName, secondSuiteName])
        let firstDefaults = try XCTUnwrap(UserDefaults(suiteName: firstSuiteName))
        firstDefaults.removePersistentDomain(forName: firstSuiteName)

        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        )
        let configuredProgress = firstContainer.makeProgressOverviewViewModel()
        configuredProgress.heatMapViewModel.setMode(.year)
        configuredProgress.heatMapViewModel.setTheme(.pastelProphecy)

        let relaunchedProgress = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(relaunchedProgress.heatMapViewModel.configuration.mode, .year)
        XCTAssertEqual(relaunchedProgress.heatMapViewModel.configuration.theme, .pastelProphecy)

        let otherAccountProgress = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: secondRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(otherAccountProgress.heatMapViewModel.configuration, .default)

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: FixtureIsolationBoundary(),
            accountSuiteName: firstSuiteName,
            accountDefaults: firstDefaults
        ).logout()

        let clearedProgress = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(clearedProgress.heatMapViewModel.configuration, .default)
    }

    func test_fixtureProgressWidgetConfiguration_whenRootIsReconstructed_restoresOnlySameRunAndClearsOnLogout() throws {
        let firstRunID = "progress-widget-account-a-\(UUID().uuidString)"
        let secondRunID = "progress-widget-account-b-\(UUID().uuidString)"
        let firstSuiteName = "WaniKani.Fixtures.Account.\(firstRunID)"
        let secondSuiteName = "WaniKani.Fixtures.Account.\(secondRunID)"
        generatedFixtureSuiteNames.formUnion([firstSuiteName, secondSuiteName])
        let firstDefaults = try XCTUnwrap(UserDefaults(suiteName: firstSuiteName))
        firstDefaults.removePersistentDomain(forName: firstSuiteName)

        let first = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        first.addReviewComparison(period: .thisMonth)
        first.setReviewComparisonTheme(.crabCandy, for: .thisMonth)

        let reconstructed = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(
            reconstructed.reviewComparisons,
            [
                ProgressReviewComparison(period: .today, theme: .bloodAndMatcha),
                ProgressReviewComparison(period: .thisMonth, theme: .crabCandy)
            ]
        )

        let otherRun = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: secondRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(otherRun.reviewComparisons, ProgressWidgetConfiguration.default.comparisons)

        let authentication = AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: FixtureIsolationBoundary(),
            accountSuiteName: firstSuiteName,
            accountDefaults: firstDefaults
        )
        authentication.login(apiKey: "replacement-fixture-token")

        let replaced = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(replaced.reviewComparisons, ProgressWidgetConfiguration.default.comparisons)
        replaced.addReviewComparison(period: .thisYear)

        authentication.logout()

        let cleared = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: firstRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(cleared.reviewComparisons, ProgressWidgetConfiguration.default.comparisons)
    }

    func test_fixtureProgressBlockedProfiles_whenRootReconstructs_areDeterministicPersistentAndHermetic() async throws {
        let runID = "progress-blocked-profiles-\(UUID().uuidString)"
        let arguments = [
            "-FixtureProgressCorrectPercentage",
            "-FixtureProgressAccountOriginMissing",
            "-FixtureProgressWidgetSaveFailureOnce"
        ]
        let firstContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let first = firstContainer.makeProgressOverviewViewModel()

        XCTAssertEqual(
            first.reviewComparisons.map(\.period),
            ProgressPeriod.allCases.filter { $0 != .allTime }
        )
        await first.load()
        XCTAssertNil(first.snapshot?.accountStartedAt)

        let seededComparisons = first.reviewComparisons
        first.moveReviewComparison(period: .today, offset: 1)

        XCTAssertEqual(first.reviewComparisons, seededComparisons)
        XCTAssertEqual(first.widgetConfigurationErrorPeriod, .today)
        XCTAssertNotNil(first.widgetConfigurationErrorMessage)

        let reconstructedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let reconstructed = reconstructedContainer.makeProgressOverviewViewModel()
        reconstructed.moveReviewComparison(period: .today, offset: 1)

        XCTAssertEqual(
            reconstructed.reviewComparisons.map(\.period),
            [.pastSevenDays, .today, .thisMonth, .pastTwentyEightDays, .thisYear,
             .pastThreeHundredSixtyFiveDays]
        )
        XCTAssertNil(reconstructed.widgetConfigurationErrorMessage)

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(relaunched.reviewComparisons, reconstructed.reviewComparisons)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(reconstructedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureProgressItemListProfiles_whenFactoryBuilds_areDeterministicAndHermetic() async throws {
        let duplicate = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureProgressItemListsDuplicate"]
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(duplicate.itemListConfigurations.map(\.category), [.critical, .critical])
        XCTAssertEqual(
            duplicate.itemListConfigurations.map(\.theme),
            [.bloodAndMatcha, .pastelProphecy]
        )

        let allRemoved = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureProgressItemListsAllRemoved"]
        ).makeProgressOverviewViewModel()
        XCTAssertTrue(allRemoved.itemListConfigurations.isEmpty)

        let mixedContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureProgressItemListsMixedEmpty"]
        )
        let mixed = mixedContainer.makeProgressOverviewViewModel()
        await mixed.load()
        XCTAssertEqual(mixed.itemListConfigurations.map(\.category), [.critical, .recentlyBurned])
        XCTAssertEqual(mixed.items(for: .critical).count, 1)
        XCTAssertEqual(mixed.items(for: .critical).first?.percentageCorrect, 42)
        XCTAssertTrue(mixed.items(for: .recentlyBurned).isEmpty)
        XCTAssertTrue(mixedContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureProgressItemListFailure_whenRootReconstructs_preservesSeedAndConsumedBudget() throws {
        let runID = "progress-item-list-save-failure-\(UUID().uuidString)"
        let arguments = ["-FixtureProgressItemListsDuplicate", "-FixtureProgressItemListSaveFailureOnce"]
        let firstContainer = makeFixtureContainer(scenario: .activeMidLevel, runID: runID, arguments: arguments)
        let first = firstContainer.makeProgressOverviewViewModel()
        let seeded = first.itemListConfigurations
        XCTAssertEqual(seeded.map(\.category), [.critical, .critical])
        let secondary = try XCTUnwrap(seeded.last?.id)

        first.setItemListCategory(.recentlyUnlocked, for: secondary)
        XCTAssertEqual(first.itemListConfigurations, seeded)
        XCTAssertNotNil(first.itemListConfigurationErrorMessage)
        first.retryItemListConfigurationSave()
        XCTAssertEqual(first.itemListConfigurations.first, seeded.first)
        XCTAssertEqual(first.itemListConfigurations.last?.category, .recentlyUnlocked)
        XCTAssertNil(first.itemListConfigurationErrorMessage)

        let restoredContainer = makeFixtureContainer(scenario: .activeMidLevel, runID: runID, arguments: arguments)
        let restored = restoredContainer.makeProgressOverviewViewModel()
        XCTAssertEqual(restored.itemListConfigurations, first.itemListConfigurations)
        restored.setItemListTheme(.crabCandy, for: secondary)
        XCTAssertEqual(restored.itemListConfigurations.last?.theme, .crabCandy)
        XCTAssertNil(restored.itemListConfigurationErrorMessage)
        XCTAssertTrue(firstContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(restoredContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureProgressItemListConfiguration_whenRootReconstructs_restoresSameRunAndClearsOnLogout() throws {
        let runID = "progress-item-lists-account-a-\(UUID().uuidString)"
        let otherRunID = "progress-item-lists-account-b-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.formUnion([
            suiteName,
            "WaniKani.Fixtures.Account.\(otherRunID)"
        ])
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        let first = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        ).makeProgressOverviewViewModel()
        first.addItemList(category: .recentlyBurned, theme: .vintageCult)

        let relaunched = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(relaunched.itemListConfigurations.count, 2)
        XCTAssertEqual(relaunched.itemListConfigurations.last?.category, .recentlyBurned)
        XCTAssertEqual(relaunched.itemListConfigurations.last?.theme, .vintageCult)

        let otherAccount = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: otherRunID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(
            otherAccount.itemListConfigurations,
            ProgressItemListConfiguration.defaultConfigurations
        )

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: FixtureIsolationBoundary(),
            accountSuiteName: suiteName,
            accountDefaults: defaults
        ).logout()

        let cleared = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(
            cleared.itemListConfigurations,
            ProgressItemListConfiguration.defaultConfigurations
        )
    }

    func test_productionCommunityFactory_injectedReadClient_readsPublicContentWithoutAuthority() async throws {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-community-credential")
        let (container, session) = try makeCommunityReaderFactory(sessionStore: store)
        defer { session.invalidateAndCancel(); CommunityReaderFactoryURLProtocol.state.reset() }
        let model = container.makeCommunityViewModel()
        await model.load()
        XCTAssertEqual(model.categories.map(\.id), [7])
        XCTAssertEqual(model.topics.map(\.id), [42])
        model.showCategories()
        XCTAssertEqual(model.selectedSection, .categories)
        model.showSearch()
        model.searchQuery = "welcome"
        await model.search()
        XCTAssertEqual(model.searchResultCount, 1)
        await model.loadTopic(id: 42)
        let detail = try XCTUnwrap(model.topicDetail)
        let post = try XCTUnwrap(detail.posts.first)
        XCTAssertTrue(detail.canReply == true)
        XCTAssertTrue(model.isReadOnlyCommunity)
        XCTAssertFalse(model.canUseCommunityMutations)
        XCTAssertFalse(container.makeCommunityRepository() is any CommunityMutationRepositoryProtocol)
        XCTAssertEqual(model.replyCapability(for: detail), .signedOut)
        XCTAssertEqual(model.topicEditingCapability(for: detail), .signedOut)
        XCTAssertEqual(model.postActionState(for: post).likeCapability, .signedOut)
        XCTAssertEqual(model.postActionState(for: post).bookmarkCapability, .signedOut)
        XCTAssertEqual(model.topicCreation.capability, .signedOut)
        XCTAssertEqual(model.editing.capability, .signedOut)
        await assertCommunityReaderSession(container, store: store, expected: .credentialStored)
        assertCommunityReaderRequests(includeSearchAndTopic: true)
    }

    func test_productionCommunityFactory_injectedReadFailure_preservesSavedWorkAndRecovers() async throws {
        let store = CommunityFixtureAuthSessionRecorder()
        let (container, session) = try makeCommunityReaderFactory(sessionStore: store)
        defer { session.invalidateAndCancel(); CommunityReaderFactoryURLProtocol.state.reset() }
        let drafts = try XCTUnwrap(container.makeAccountScopedCommunityReplyDraftStore())
        let pending = try XCTUnwrap(container.makeAccountScopedCommunityPendingMutationStore())
        let draft = CommunityReplyDraft(topicID: 42, replyToPostNumber: 1, raw: "Synthetic retained draft")
        let attempt = CommunityMutationAttempt(
            id: "s11-reader-retained", payload: .reply(topicID: 42, postNumber: 1, raw: "Synthetic retained attempt"),
            createdAt: Date(timeIntervalSince1970: 1_787_321_716)
        )
        await drafts.saveDraft(draft)
        await pending.savePendingAttempt(attempt)
        CommunityReaderFactoryURLProtocol.state.setFailure(true)
        let model = container.makeCommunityViewModel()
        await model.load()
        XCTAssertEqual(model.state, .serverError(statusCode: 503))
        XCTAssertTrue(model.isReadOnlyCommunity)
        CommunityReaderFactoryURLProtocol.state.setFailure(false)
        await model.load()
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.topics.map(\.id), [42])
        let retainedDraft = await drafts.draft(for: 42)
        let retainedAttempts = await pending.pendingAttempts()
        XCTAssertEqual(retainedDraft, draft)
        XCTAssertEqual(retainedAttempts, [attempt])
        await assertCommunityReaderSession(container, store: store, expected: .signedOut)
        assertCommunityReaderRequests(includeSearchAndTopic: false)
    }

    private func makeCommunityReaderFactory(
        sessionStore: any CommunityAuthSessionStore
    ) throws -> (AppContainer, URLSession) {
        CommunityReaderFactoryURLProtocol.state.reset()
        let suiteName = "AppContainer.CommunityReader.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CommunityReaderFactoryURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = DiscourseReadAPIClient(
            baseURL: try XCTUnwrap(URL(string: "https://community.example.test")),
            session: session, requestPolicy: .allowAll
        )
        let container = AppContainer(
            apiTokenProvider: { "synthetic-wanikani-account-scope" },
            accountDefaultsSuiteName: suiteName,
            communityReadClient: client, communitySessionStore: sessionStore
        )
        return (container, session)
    }

    private func assertCommunityReaderSession(
        _ container: AppContainer, store: CommunityFixtureAuthSessionRecorder,
        expected: CommunitySessionViewModel.State
    ) async {
        let model = container.makeCommunitySessionViewModel()
        await model.load()
        XCTAssertEqual(model.state, expected)
        XCTAssertEqual(model.boundaryAvailability, .unavailable)
        XCTAssertNil(model.prepareAuthorizationBoundary())
        model.dismissUnavailableBoundary()
        XCTAssertEqual(model.state, expected)
        XCTAssertNil(model.prepareRevocationBoundary())
        model.dismissUnavailableBoundary()
        XCTAssertEqual(model.state, expected)
        let operations = await store.recordedOperations()
        XCTAssertEqual(operations, [.load])
    }

    private func assertCommunityReaderRequests(includeSearchAndTopic: Bool) {
        let requests = CommunityReaderFactoryURLProtocol.state.requests
        let paths = Set(requests.compactMap { $0.url?.path })
        XCTAssertTrue(paths.isSuperset(of: ["/categories.json", "/latest.json"]))
        if includeSearchAndTopic {
            XCTAssertTrue(paths.isSuperset(of: ["/search.json", "/t/42.json"]))
        }
        for request in requests {
            XCTAssertEqual(request.url?.host, "community.example.test")
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            for header in ["User-Api-Key", "Api-Key", "Authorization", "Cookie"] {
                XCTAssertNil(request.value(forHTTPHeaderField: header))
            }
        }
    }

    func test_productionCommunityFactory_exposesNativeReadSurface() {
        let container = AppContainer(apiTokenProvider: { nil })

        XCTAssertEqual(container.makeCommunityViewModel().state, .idle)
    }

    func test_fixtureProgressLongHistoryFlag_whenFactoryLoads_wiresProfileCalendarHistoryAndNoExternalTraffic() async throws {
        let profile = FixtureProgressActivityProfile.longHistory
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureProgressLongHistory"]
        )
        let sut = container.makeProgressOverviewViewModel()

        await sut.load()

        let snapshot = try XCTUnwrap(sut.snapshot)
        XCTAssertEqual(snapshot.referenceDate, profile.referenceDate)
        XCTAssertEqual(sut.heatMapViewModel.calendar.timeZone.identifier, "America/New_York")
        XCTAssertEqual(
            sut.heatMapViewModel.availableYearPeriods,
            [.pastYear, .fixed(2026), .fixed(2025), .fixed(2024)]
        )

        let emptyMonthDays = profile.days(inMonthContaining: profile.explicitEmptyMonth)
        XCTAssertTrue(emptyMonthDays.allSatisfy { day in
            snapshot.activityByDay[day, default: ProgressDailyActivity(reviews: 0, lessons: 0)].total == 0
        })
        let denseMonthDays = profile.days(inMonthContaining: profile.denseMonth)
        XCTAssertTrue(denseMonthDays.allSatisfy { day in
            snapshot.activityByDay[day]?.reviews == profile.reviewCount(on: day)
        })
        XCTAssertEqual(
            snapshot.activityByDay.values.reduce(0) { $0 + $1.lessons },
            container.browserSubjects.count
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureProgressStudyStreakAuthority_whenHistoryCompletenessIsKnown_onlyCompleteFixturesExposeValues() async throws {
        let longHistoryContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureProgressLongHistory"]
        )
        let longHistory = longHistoryContainer.makeProgressOverviewViewModel()
        await longHistory.load()

        guard case .available = longHistory.studyStreakPresentation else {
            XCTFail("The complete long-history fixture must expose deterministic Study Streak values.")
            return
        }

        let newUserContainer = makeFixtureContainer(scenario: .newUser)
        let newUser = newUserContainer.makeProgressOverviewViewModel()
        await newUser.load()

        XCTAssertEqual(
            newUser.studyStreakPresentation,
            .available(ProgressStudyStreakSummary(
                currentStreak: 0,
                bestStreak: 0,
                todayStatus: .incomplete,
                remainingOfferings: 2,
                nextOfferingAt: nil
            ))
        )

        let partialHistoryContainer = makeFixtureContainer(scenario: .activeMidLevel)
        let partialHistory = partialHistoryContainer.makeProgressOverviewViewModel()
        await partialHistory.load()

        guard case .unavailable = partialHistory.studyStreakPresentation else {
            XCTFail("A fixture with only recent activity must not be promoted to complete history.")
            return
        }

        let conflictingNewUserContainer = makeFixtureContainer(
            scenario: .newUser,
            arguments: ["-FixtureProgressLongHistory"]
        )
        let conflictingNewUser = conflictingNewUserContainer.makeProgressOverviewViewModel()
        await conflictingNewUser.load()

        XCTAssertEqual(
            conflictingNewUser.snapshot?.accountStartedAt,
            UITestDashboardFixture.now.addingTimeInterval(-3_600)
        )
        XCTAssertEqual(
            conflictingNewUser.studyStreakPresentation,
            newUser.studyStreakPresentation
        )

        let conflictingEmptyQueueContainer = makeFixtureContainer(
            scenario: .emptyQueues,
            arguments: ["-FixtureProgressLongHistory"]
        )
        let conflictingEmptyQueue = conflictingEmptyQueueContainer.makeProgressOverviewViewModel()
        await conflictingEmptyQueue.load()

        XCTAssertNil(conflictingEmptyQueue.snapshot?.accountStartedAt)
        guard case .unavailable = conflictingEmptyQueue.studyStreakPresentation else {
            XCTFail("An empty-queue fixture must not authorize discarded long-history data.")
            return
        }
        XCTAssertTrue(longHistoryContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(newUserContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(partialHistoryContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(conflictingNewUserContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(conflictingEmptyQueueContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureDashboardFailureFlags_whenSelected_scriptTypedInitialAndRefreshFailuresWithoutExternalTraffic() async throws {
        let cases: [(token: String, expected: NetworkError)] = [
            ("offline", .noConnection),
            ("serverError", .serverError(statusCode: 503)),
            ("rateLimited", .rateLimited(retryAfter: 3))
        ]

        for failureCase in cases {
            let initial = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [
                    "-FixtureDashboardFailure", failureCase.token,
                    "-FixtureDashboardFailurePhase", "initial"
                ]
            )
            let initialRepository = UITestDashboardRepository(
                summary: initial.summary,
                assignments: initial.dashboardAssignments,
                progress: initial.dashboardProgress,
                recoveryState: initial.dashboardRecoveryState
            )

            await assertDashboardRequest(
                { try await initialRepository.fetchDashboardSummary() },
                failsWith: failureCase.expected
            )
            _ = try await initialRepository.fetchDashboardSummary()

            let refresh = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [
                    "-FixtureDashboardFailure", failureCase.token,
                    "-FixtureDashboardFailurePhase", "refresh"
                ]
            )
            let refreshRepository = UITestDashboardRepository(
                summary: refresh.summary,
                assignments: refresh.dashboardAssignments,
                progress: refresh.dashboardProgress,
                recoveryState: refresh.dashboardRecoveryState
            )

            _ = try await refreshRepository.fetchDashboardSummary()
            _ = try await refreshRepository.fetchDashboardAssignments()
            _ = try await refreshRepository.fetchDashboardProgress(now: UITestDashboardFixture.now)
            await assertDashboardRequest(
                { try await refreshRepository.fetchDashboardSummary() },
                failsWith: failureCase.expected
            )
            _ = try await refreshRepository.fetchDashboardSummary()

            XCTAssertTrue(initial.isolation.snapshot().externalRequests.isEmpty)
            XCTAssertTrue(refresh.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureDashboardPriorityReviewsZero_whenSelected_keepsAvailableReviewsButUsesOnlyGuruOrHigherAssignments() {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureDashboardPriorityReviewsZero"]
        )
        let availableReviewIDs = Set(
            container.summary.data.reviews
                .filter { $0.availableAt <= UITestDashboardFixture.now }
                .flatMap(\.subjectIDs)
        )
        let availableAssignments = container.dashboardAssignments.filter {
            availableReviewIDs.contains($0.subjectID)
        }

        XCTAssertEqual(availableReviewIDs.count, 12)
        XCTAssertEqual(availableAssignments.count, 12)
        XCTAssertTrue(availableAssignments.allSatisfy { $0.srsStage >= 5 })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureDashboardReviewComparison_whenSelected_exposesEqualMoreAndFewerWithoutExternalTraffic() {
        let cases: [(value: String, today: Int, previousDay: Int)] = [
            ("equal", 14, 14),
            ("more", 18, 14),
            ("fewer", 9, 14)
        ]

        for fixtureCase in cases {
            let container = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [
                    "-FixtureDashboardReviewComparison", fixtureCase.value
                ]
            )

            XCTAssertEqual(container.dashboardProgress.reviewsCompletedToday, fixtureCase.today)
            XCTAssertEqual(
                container.dashboardProgress.reviewsCompletedPreviousDay,
                fixtureCase.previousDay
            )
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureDashboardReviewComparisonSelector_rejectsDuplicateMissingAndUnknownValues() throws {
        XCTAssertNil(try FixtureDashboardReviewComparison.resolve(arguments: []))
        XCTAssertEqual(
            try FixtureDashboardReviewComparison.resolve(arguments: [
                FixtureDashboardReviewComparison.argument, "equal"
            ]),
            .equal
        )

        XCTAssertThrowsError(
            try FixtureDashboardReviewComparison.resolve(arguments: [
                FixtureDashboardReviewComparison.argument, "equal",
                FixtureDashboardReviewComparison.argument, "fewer"
            ])
        ) { error in
            XCTAssertEqual(
                error as? FixtureDashboardReviewComparisonSelectionError,
                .duplicateSelector
            )
        }
        XCTAssertThrowsError(
            try FixtureDashboardReviewComparison.resolve(arguments: [
                FixtureDashboardReviewComparison.argument
            ])
        ) { error in
            XCTAssertEqual(
                error as? FixtureDashboardReviewComparisonSelectionError,
                .missingValue
            )
        }
        XCTAssertThrowsError(
            try FixtureDashboardReviewComparison.resolve(arguments: [
                FixtureDashboardReviewComparison.argument, "unexpected"
            ])
        ) { error in
            XCTAssertEqual(
                error as? FixtureDashboardReviewComparisonSelectionError,
                .unknownValue
            )
        }
    }

    func test_fixtureSubjectSearch_whenHighVolumeRequested_preservesTotalAndVisibleLimit() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectSearchHighVolume"]
        )
        let sut = container.makeSubjectSearchViewModel()

        await sut.searchImmediately(query: "volume")

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.totalResultCount, 501)
        XCTAssertEqual(sut.results.count, 500)
        XCTAssertEqual(sut.results.first?.id, 20_000)
        XCTAssertEqual(sut.results.last?.id, 20_499)
        XCTAssertFalse(sut.results.contains { $0.id == 20_500 })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectRelationship_whenUnavailableRequested_preservesDeclaredIDAndOmitsSnapshot() throws {
        let baseline = makeFixtureContainer(scenario: .activeMidLevel, arguments: [])
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectRelationshipUnavailable"]
        )

        let part = try XCTUnwrap(container.subjectFixture.subjects.first { $0.id == 302 })
        XCTAssertEqual(part.visuallySimilarSubjectIDs, [313, 304])
        XCTAssertNotNil(container.subjectFixture.subjects.first { $0.id == 313 })
        XCTAssertNil(container.subjectFixture.subjects.first { $0.id == 304 })
        XCTAssertNotNil(baseline.subjectFixture.subjects.first { $0.id == 304 })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipParity_whenRequested_preservesOrderAndUsesLocalArtwork() throws {
        let baseline = makeFixtureContainer(scenario: .activeMidLevel, arguments: [])
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-UITestLessonRelationshipParity"]
        )

        let baselineSchool = try XCTUnwrap(baseline.lessonQueue.first { $0.subject.id == 101 })
        let school = try XCTUnwrap(container.lessonQueue.first { $0.subject.id == 101 })
        let imageRadical = try XCTUnwrap(
            container.lessonRelatedSubjects.first { $0.id == 308 }
        )
        XCTAssertEqual(baselineSchool.subject.componentSubjectIDs, [202, 203])
        XCTAssertEqual(school.subject.componentSubjectIDs, [202, 308, 203])
        XCTAssertNil(imageRadical.characters)
        XCTAssertTrue(try XCTUnwrap(imageRadical.preferredCharacterImageURL).isFileURL)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipsDenseAllFamilies_whenRequested_resolvesEveryDeclaredSubjectInOrder() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureLessonRelationshipsDenseAllFamilies"]
        )
        let sut = container.makeLessonsViewModel()
        XCTAssertEqual(container.lessonQueue.map(\.subject.id), [100, 101, 102, 319, 103])

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 100)
        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamples.map(\.id), [201, 205, 206, 207])
        XCTAssertEqual(
            sut.relatedExamples.map(\.primaryMeaning),
            ["One", "Two", "Above", "Below"]
        )

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponents.map(\.id), [202, 220, 221])
        XCTAssertEqual(
            sut.relatedComponents.map(\.primaryMeaning),
            ["Tree", "Lid", "Father"]
        )
        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamples.map(\.id), [210, 102, 211, 212])
        XCTAssertEqual(
            sut.relatedExamples.map(\.primaryMeaning),
            ["High School", "School", "Elementary School", "High School Student"]
        )

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponents.map(\.id), [204, 101])

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 319)
        XCTAssertEqual(sut.currentSubject?.characters, "拷")
        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponents.map(\.id), [219, 308])
        XCTAssertEqual(sut.relatedComponents.map(\.primaryMeaning), ["Fingers", "Beggar"])
        let imageRadical = try XCTUnwrap(sut.relatedComponents.first { $0.id == 308 })
        XCTAssertTrue(try XCTUnwrap(imageRadical.preferredCharacterImageURL).isFileURL)

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 103)
        XCTAssertEqual(sut.currentSubject?.characters, "義務教育")
        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponents.map(\.id), [215, 216, 217, 218])
        XCTAssertEqual(
            sut.relatedComponents.map(\.primaryMeaning),
            ["Righteousness", "Task", "Teach", "Nurture"]
        )
        XCTAssertFalse(sut.canStudyNextSubject)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonLowerContentVariant_whenPopulatedLongAndAuthoritativeEmpty_preservesExactContract() throws {
        let populated = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureLessonLowerContentVariant", "populatedLong"]
        )
        let populatedKanji = try XCTUnwrap(
            populated.lessonQueue.first { $0.subject.id == 101 }?.subject
        )
        let populatedVocabulary = try XCTUnwrap(
            populated.lessonQueue.first { $0.subject.id == 102 }?.subject
        )

        XCTAssertTrue(populatedKanji.readingMnemonic?.contains("<reading>") == true)
        XCTAssertFalse(populatedKanji.readingHint?.isEmpty ?? true)
        XCTAssertEqual(populatedVocabulary.contextSentences.count, 3)
        XCTAssertEqual(
            populatedVocabulary.partsOfSpeech,
            ["godan_verb", "intransitive_verb", "transitive_verb"]
        )

        let empty = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureLessonLowerContentVariant", "authoritativeEmpty"]
        )
        let emptyKanji = try XCTUnwrap(empty.lessonQueue.first { $0.subject.id == 101 }?.subject)
        let emptyVocabulary = try XCTUnwrap(
            empty.lessonQueue.first { $0.subject.id == 102 }?.subject
        )

        XCTAssertNil(emptyKanji.readingMnemonic)
        XCTAssertNil(emptyKanji.readingHint)
        XCTAssertTrue(emptyVocabulary.contextSentences.isEmpty)
        XCTAssertTrue(emptyVocabulary.partsOfSpeech.isEmpty)
        XCTAssertTrue(populated.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(empty.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipDirective_whenServerErrorTargetsEachOwnerFamily_onlyFailsThatFamilyOnce() async throws {
        let cases: [(LessonRelatedContentOwnerFamily, [Int], [Int])] = [
            (.radicalExamples, [201, 205, 206, 207], [202, 220, 221]),
            (.kanjiComponents, [202, 220, 221], [210, 102, 211, 212]),
            (.kanjiExamples, [210, 102, 211, 212], [204, 101]),
            (.vocabularyComponents, [204, 101], [201, 205, 206, 207])
        ]

        for (family, targetIDs, siblingIDs) in cases {
            let container = makeFixtureContainer(
                scenario: .activeMidLevel,
                arguments: [
                    "-FixtureLessonRelationshipFamily", family.rawValue,
                    "-FixtureLessonRelationshipState", "serverError"
                ]
            )
            let repository = container.makeFixtureLessonSessionRepository()

            let siblingResponse = try await repository.fetchRelatedSubjects(ids: siblingIDs)
            XCTAssertEqual(Set(siblingResponse.map(\.id)), Set(siblingIDs), family.rawValue)
            do {
                _ = try await repository.fetchRelatedSubjects(ids: targetIDs)
                XCTFail("Expected one local 503 for \(family.rawValue).")
            } catch NetworkError.serverError(let statusCode) {
                XCTAssertEqual(statusCode, 503)
            }
            let recovered = try await repository.fetchRelatedSubjects(ids: targetIDs)
            XCTAssertEqual(Set(recovered.map(\.id)), Set(targetIDs), family.rawValue)
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_fixtureLessonRelationshipDirective_whenLoadingPartialAndEmpty_scopesStateToDeclaredOwner() async throws {
        let loading = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureLessonRelationshipFamily", "kanjiExamples",
                "-FixtureLessonRelationshipState", "loading"
            ]
        ).makeFixtureLessonSessionRepository()
        let loadingDelayIDs = await loading.relatedSubjectsDelayIDs
        XCTAssertEqual(loadingDelayIDs, [210, 102, 211, 212])

        let partialContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureLessonRelationshipFamily", "vocabularyComponents",
                "-FixtureLessonRelationshipState", "partial"
            ]
        )
        let partial = partialContainer.makeFixtureLessonSessionRepository()
        let first = try await partial.fetchRelatedSubjects(ids: [204, 101])
        let retried = try await partial.fetchRelatedSubjects(ids: [204, 101])
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(Set(retried.map(\.id)), [204, 101])

        let empty = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureLessonRelationshipFamily", "radicalExamples",
                "-FixtureLessonRelationshipState", "authoritativeEmpty"
            ]
        )
        let ground = try XCTUnwrap(empty.lessonQueue.first { $0.subject.id == 100 }?.subject)
        let school = try XCTUnwrap(empty.lessonQueue.first { $0.subject.id == 101 }?.subject)
        XCTAssertTrue(ground.amalgamationSubjectIDs.isEmpty)
        XCTAssertEqual(school.componentSubjectIDs, [202, 220, 221])
        XCTAssertEqual(school.amalgamationSubjectIDs, [210, 102, 211, 212])
        XCTAssertTrue(partialContainer.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(empty.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipPartial_whenRequested_recoversOmittedSnapshotOnRetry() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-UITestLessonRelationshipPartial"]
        )
        let repository = container.makeFixtureLessonSessionRepository()
        let school = try XCTUnwrap(container.lessonQueue.first { $0.subject.id == 101 })
        XCTAssertEqual(school.subject.componentSubjectIDs, [202, 308, 203])
        let firstResponse = try await repository.fetchRelatedSubjects(ids: [202, 308, 203])
        let retryResponse = try await repository.fetchRelatedSubjects(ids: [202, 308, 203])
        XCTAssertEqual(firstResponse.map(\.id), [202, 308])
        XCTAssertEqual(retryResponse.map(\.id), [202, 203, 308])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipsEmpty_whenRequested_removesBothDeclaredKanjiFamilies() throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-UITestLessonRelationshipsEmpty"]
        )

        let school = try XCTUnwrap(container.lessonQueue.first { $0.subject.id == 101 })
        XCTAssertTrue(school.subject.componentSubjectIDs.isEmpty)
        XCTAssertTrue(school.subject.amalgamationSubjectIDs.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectBeggar_whenLoaded_exposesOfficialFoundInKanjiOrderAndReadings() throws {
        let container = makeFixtureContainer(scenario: .activeMidLevel)
        let beggar = try XCTUnwrap(container.browserSubjects.first { $0.id == 308 })
        let subjectsByID = Dictionary(
            uniqueKeysWithValues: container.browserSubjects.map { ($0.id, $0) }
        )
        let foundInKanji = try beggar.amalgamationSubjectIDs.map { id in
            try XCTUnwrap(subjectsByID[id], "Missing Beggar relationship subject \(id).")
        }

        XCTAssertEqual(beggar.amalgamationSubjectIDs, [316, 317, 318, 319])
        XCTAssertEqual(foundInKanji.map(\.characters), ["写", "考", "与", "拷"])
        XCTAssertEqual(
            foundInKanji.map(\.primaryMeaning),
            ["Copy", "Think", "Give", "Torture"]
        )
        XCTAssertEqual(foundInKanji.map(\.primaryReading), ["しゃ", "こう", "よ", "ごう"])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectBeggarRelationships_whenLoading_keepsDetailLoadedAndRelationsPending() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectBeggarRelationships", "loading"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 308)

        let loadTask = Task { await sut.load() }
        for _ in 0..<100 where sut.amalgamationRelatedState != .loading {
            await Task.yield()
        }
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.subject?.id, 308)
        XCTAssertEqual(sut.amalgamationRelatedState, .loading)
        XCTAssertNil(sut.relatedContentError)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)

        loadTask.cancel()
        await loadTask.value
    }

    func test_fixtureSubjectBeggarRelationships_whenServerErrorOnce_retryRestoresOfficialOrder() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectBeggarRelationships", "serverErrorOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 308)

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertNotNil(sut.relatedContentError)
        guard case .failed = sut.amalgamationRelatedState else {
            return XCTFail("Expected the Beggar relationship family to fail once.")
        }

        await sut.retryRelatedContent(.amalgamations)

        XCTAssertNil(sut.relatedContentError)
        XCTAssertEqual(sut.amalgamationSubjects.map(\.id), [316, 317, 318, 319])
        XCTAssertEqual(
            sut.amalgamationSubjects.map(\.primaryMeaning),
            ["Copy", "Think", "Give", "Torture"]
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectBeggarRelationships_whenAnotherSubjectLoads_doesNotInjectFailure() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectBeggarRelationships", "serverErrorOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.subject?.id, 301)
        XCTAssertNil(sut.relatedContentError)
        XCTAssertFalse(sut.componentSubjects.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonRelationshipFailure_whenRequested_isFamilyScopedAndNeverUsesExternalTransport() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-UITestLessonRelationshipFailure"]
        )
        let repository = container.makeFixtureLessonSessionRepository()

        do {
            _ = try await repository.fetchRelatedSubjects(ids: [202, 308, 203])
            XCTFail("The component-family fixture must fail locally.")
        } catch NetworkError.serverError(let statusCode) {
            XCTAssertEqual(statusCode, 503)
        }

        let examples = try await repository.fetchRelatedSubjects(ids: [201])
        let recoveredComponents = try await repository.fetchRelatedSubjects(ids: [202, 308, 203])
        XCTAssertEqual(examples.map(\.id), [201])
        XCTAssertEqual(recoveredComponents.map(\.id), [202, 203, 308])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureExtraStudy_whenMultiSubjectManualScenarioRequested_exposesThreeItemQueues() async {
        let runID = "extra-study-multi-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        let container = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: ["-FixtureExtraStudyMultiSubject"]
        )
        let sut = container.makeExtraStudyViewModel()

        await sut.load(now: UITestDashboardFixture.now)

        XCTAssertEqual(sut.count(for: .recentLessons), 3)
        XCTAssertEqual(sut.count(for: .recentMistakes), 3)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureDashboardRecentMistakes_whenFreshnessVaries_projectsCurrentExpiredAndRefreshableCounts() async {
        let currentContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureExtraStudyMultiSubject"]
        )
        let current = currentContainer.makeDashboardViewModel()
        await current.load()

        XCTAssertTrue(current.recentMistakesCountIsCurrent)
        XCTAssertEqual(current.recentMistakesCard?.count, 3)
        XCTAssertTrue(currentContainer.isolation.snapshot().externalRequests.isEmpty)

        let expiredContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureExtraStudyMultiSubject",
                "-FixtureExtraStudyRecentMistakesFreshness", "expired"
            ]
        )
        let expired = expiredContainer.makeDashboardViewModel()
        await expired.load()

        XCTAssertFalse(expired.recentMistakesCountIsCurrent)
        XCTAssertNil(expired.recentMistakesCard?.count)
        XCTAssertTrue(expiredContainer.isolation.snapshot().externalRequests.isEmpty)

        let refreshingContainer = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureExtraStudyMultiSubject",
                "-FixtureExtraStudyRecentMistakesFreshness", "refreshes"
            ]
        )
        let refreshing = refreshingContainer.makeDashboardViewModel()
        await refreshing.load()
        XCTAssertFalse(refreshing.recentMistakesCountIsCurrent)
        XCTAssertNil(refreshing.recentMistakesCard?.count)

        await refreshing.retryExtraStudy()

        XCTAssertTrue(refreshing.recentMistakesCountIsCurrent)
        XCTAssertEqual(refreshing.recentMistakesCard?.count, 3)
        XCTAssertTrue(refreshingContainer.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureExtraStudyAnswerVariants_whenRequested_areConfinedToHermeticStudyProjection() async throws {
        let runID = "extra-study-answer-variants-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        let container = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: [
                "-FixtureExtraStudyMultiSubject",
                "-FixtureExtraStudyAnswerVariants"
            ]
        )
        let sut = container.makeExtraStudyViewModel()

        await sut.load(now: UITestDashboardFixture.now)

        let projectedSubjects = sut.snapshot.recentMistakes
        let projectedIDs = projectedSubjects.map(\.id)
        XCTAssertEqual(projectedIDs, [301, 302, 303, 32_001])
        XCTAssertEqual(Set(projectedIDs).count, projectedIDs.count)
        let room = try XCTUnwrap(projectedSubjects.first { $0.id == 301 })
        let verb = try XCTUnwrap(projectedSubjects.first { $0.id == 32_001 })
        XCTAssertTrue(room.meanings.contains(MeaningSnapshot(
            meaning: "Lodging",
            primary: false,
            acceptedAnswer: true
        )))
        XCTAssertTrue(room.auxiliaryMeanings.contains(
            AuxiliaryMeaning(meaning: "Chamber", type: "whitelist")
        ))
        XCTAssertTrue(room.auxiliaryMeanings.contains(
            AuxiliaryMeaning(meaning: "House", type: "blacklist")
        ))
        XCTAssertEqual(verb.primaryMeaning, "To Enter")
        XCTAssertEqual(verb.primaryReading, "はいる")
        XCTAssertEqual(verb.partsOfSpeech, ["godan verb", "intransitive verb"])
        XCTAssertEqual(
            AnswerChecker.evaluate("Lodging", for: room, questionKind: .meaning),
            .correct
        )
        XCTAssertEqual(
            AnswerChecker.evaluate("Enter", for: verb, questionKind: .meaning),
            .verbPrefixMissing
        )
        XCTAssertFalse(container.browserSubjects.contains { subject in
            subject.id == 32_001 || subject.meanings.contains { $0.meaning == "Lodging" }
        })
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_reviewQueueRetryScenario_whenFirstLoadFails_exposesLoadingErrorAndSafeRetry() async {
        let container = makeLegacyFixtureContainer(scenario: .reviewQueueRetry)
        let viewModel = container.makeReviewsViewModel()

        let firstLoad = Task { await viewModel.load() }
        for _ in 0..<100 where viewModel.state == .idle {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }

        XCTAssertEqual(viewModel.state, .loading)

        await firstLoad.value
        XCTAssertEqual(viewModel.state, .failed("No internet connection."))
        XCTAssertNil(viewModel.retryAvailableAt)

        await viewModel.retryLoad()

        XCTAssertEqual(viewModel.state, .ready)
        XCTAssertEqual(viewModel.prompt?.subjectCharacters, "言")
        XCTAssertEqual(viewModel.prompt?.questionType, .meaning)
    }

    func test_reviewKanjiAlternativesScenario_whenBothHalvesUseAcceptedAlternatives_completes() async {
        let container = makeLegacyFixtureContainer(scenario: .reviewKanjiAlternatives)
        let viewModel = container.makeReviewsViewModel()

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .ready)

        for _ in 0..<2 {
            switch viewModel.prompt?.questionType {
            case .meaning:
                viewModel.userAnswer = "Educational Institution"
            case .reading:
                viewModel.userAnswer = "がく"
            case nil:
                XCTFail("Expected both Kanji review halves.")
                return
            }

            await viewModel.submitCurrentAnswer()
            XCTAssertEqual(viewModel.lastAnswerCorrect, true)
            await viewModel.next()
        }

        XCTAssertEqual(viewModel.state, .complete)
        XCTAssertEqual(
            Set(viewModel.attemptHistory.map(\.userAnswer)),
            ["Educational Institution", "がく"]
        )
    }

    func test_progressFactory_whenRepositoryInjected_usesFixtureRepository() async throws {
        let repository = FixtureProgressRepository(snapshot: .empty)
        let container = AppContainer(progressRepository: repository)

        let viewModel = container.makeProgressOverviewViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.snapshot, .empty)
        XCTAssertEqual(viewModel.state, .loaded)
    }

    func test_productionAuthenticationSession_clearsStaleStateAndAdvancesReplacementRevision() {
        let credentials = RootAuthCredentialStore()
        let sessionCleaner = RootAuthSessionCleaner()
        let manager = AuthenticationManager(keychain: credentials, sessionManager: sessionCleaner)
        var accountClearCount = 0
        let sut = AppAuthenticationSession.production(manager) {
            accountClearCount += 1
        }

        sut.login(apiKey: "wk_first")
        sut.login(apiKey: "wk_first")
        XCTAssertEqual(accountClearCount, 0)
        XCTAssertEqual(sut.accountRevision, 0)

        sut.login(apiKey: "wk_second")
        XCTAssertEqual(accountClearCount, 1)
        XCTAssertEqual(sut.accountRevision, 1)

        sut.logout()
        XCTAssertEqual(accountClearCount, 2)
    }

    func test_productionAuthenticationSession_whenSessionClearFails_doesNotRunTrailingPostTransitionCallback() {
        let credentials = RootAuthCredentialStore()
        let sessionCleaner = RootAuthSessionCleaner()
        let manager = AuthenticationManager(keychain: credentials, sessionManager: sessionCleaner)
        var checkedCleanupCount = 0
        var postTransitionCount = 0
        let sut = AppAuthenticationSession.production(manager, checkedAccountCleanup: {
            checkedCleanupCount += 1
        }) {
            postTransitionCount += 1
        }
        XCTAssertEqual(sut.login(apiKey: "wk_first"), .authenticated(accountChanged: false))
        sessionCleaner.clearError = RootAuthSessionCleaner.Failure.clear

        XCTAssertEqual(sut.login(apiKey: "wk_second"), .failed(.accountClear))
        XCTAssertEqual(checkedCleanupCount, 1)
        XCTAssertEqual(postTransitionCount, 0)
        XCTAssertEqual(sut.apiToken, "wk_first")
        XCTAssertTrue(sut.isAuthenticated)

        sessionCleaner.clearError = nil
        XCTAssertEqual(sut.login(apiKey: "wk_second"), .authenticated(accountChanged: true))
        XCTAssertEqual(checkedCleanupCount, 2)
        XCTAssertEqual(postTransitionCount, 1)
    }

    func test_productionAuthenticationSession_whenReplacementCredentialSaveFails_stillInvalidatesClearedAccountState() {
        let credentials = RootAuthCredentialStore()
        let manager = AuthenticationManager(
            keychain: credentials,
            sessionManager: RootAuthSessionCleaner()
        )
        var accountClearCount = 0
        let sut = AppAuthenticationSession.production(manager) {
            accountClearCount += 1
        }
        XCTAssertEqual(sut.login(apiKey: "wk_first"), .authenticated(accountChanged: false))
        credentials.saveError = RootAuthCredentialStore.Failure.save

        let result = sut.login(apiKey: "wk_replacement")

        XCTAssertEqual(result, .failed(.credentialSave))
        XCTAssertEqual(accountClearCount, 1)
        XCTAssertEqual(sut.accountRevision, 1)
    }

    func test_productionAuthenticationSession_whenInitialCredentialSaveFails_doesNotInventAccountClear() {
        let credentials = RootAuthCredentialStore()
        credentials.saveError = RootAuthCredentialStore.Failure.save
        let manager = AuthenticationManager(
            keychain: credentials,
            sessionManager: RootAuthSessionCleaner()
        )
        var accountClearCount = 0
        let sut = AppAuthenticationSession.production(manager) {
            accountClearCount += 1
        }

        let result = sut.login(apiKey: "wk_first")

        XCTAssertEqual(result, .failed(.credentialSave))
        XCTAssertEqual(accountClearCount, 0)
        XCTAssertEqual(sut.accountRevision, 0)
    }

    func test_productionAuthenticationSession_whenCredentialDeleteFails_stillInvalidatesClearedAccountState() {
        let credentials = RootAuthCredentialStore()
        let manager = AuthenticationManager(
            keychain: credentials,
            sessionManager: RootAuthSessionCleaner()
        )
        var accountClearCount = 0
        let sut = AppAuthenticationSession.production(manager) {
            accountClearCount += 1
        }
        XCTAssertEqual(sut.login(apiKey: "wk_first"), .authenticated(accountChanged: false))
        credentials.deleteError = RootAuthCredentialStore.Failure.delete

        let result = sut.logout()

        XCTAssertEqual(result, .failed(.credentialDelete))
        XCTAssertEqual(accountClearCount, 1)
        XCTAssertEqual(sut.accountRevision, 1)
    }

    func test_accountScopedExtraStudyStore_whenCredentialChanges_neverRestoresAnotherAccount() throws {
        let suiteName = "AppContainer.AccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let snapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [201],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "draft",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let oldAccount = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(oldAccount.makeAccountScopedExtraStudySessionStore())
        oldStore.saveSession(snapshot)
        let registryKey = "WaniKani.Account.ExtraStudy.SessionKeys.v1"
        let registeredKeys = try XCTUnwrap(defaults.stringArray(forKey: registryKey))
        XCTAssertEqual(registeredKeys.count, 5)
        for key in registeredKeys where defaults.object(forKey: key) == nil {
            defaults.set(Data([0xCA, 0xFE]), forKey: key)
        }

        let tokenlessContainer = AppContainer(
            apiTokenProvider: { nil },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(tokenlessContainer.makeAccountScopedExtraStudySessionStore())

        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(newAccount.makeAccountScopedExtraStudySessionStore()?.loadSession())
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        tokenlessContainer.clearAccountScopedState()
        XCTAssertNil(oldStore.loadSession())
        XCTAssertTrue(registeredKeys.allSatisfy { defaults.object(forKey: $0) == nil })
        XCTAssertNil(defaults.object(forKey: registryKey))
    }

    func test_lessonContentReplayPosition_requiresExactQueueAndAccountScope() throws {
        let suiteName = "AppContainer.LessonReplayAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldAccount = AppContainer(
            apiTokenProvider: { "wk_old_secret" },
            accountDefaultsSuiteName: suiteName
        )
        let orderedSubjectIDs = [301, 302]

        oldAccount.saveLessonContentReplayPosition(
            subjectID: 302,
            orderedSubjectIDs: orderedSubjectIDs
        )

        XCTAssertEqual(
            oldAccount.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: orderedSubjectIDs
            ),
            302
        )
        XCTAssertNil(
            oldAccount.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: Array(orderedSubjectIDs.reversed())
            )
        )

        oldAccount.saveLessonContentReplayPosition(
            subjectID: 301,
            orderedSubjectIDs: orderedSubjectIDs
        )
        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(
            newAccount.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: orderedSubjectIDs
            )
        )
        XCTAssertEqual(
            oldAccount.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: orderedSubjectIDs
            ),
            301
        )

        oldAccount.clearAccountScopedState()

        XCTAssertNil(
            oldAccount.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: orderedSubjectIDs
            )
        )
        XCTAssertFalse(
            defaults.dictionaryRepresentation().keys.contains {
                $0.contains("wk_old_secret")
            }
        )
    }

    func test_fixtureExtraStudyPersistence_whenWriteFailsOnce_relaunchRetainsExactPendingSession() async {
        let runID = "extra-study-write-failure-\(UUID().uuidString)"
        let arguments = ["-FixtureExtraStudySessionWriteFailsOnce"]
        let first = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstViewModel = first.makeExtraStudyViewModel()

        await firstViewModel.load(now: UITestDashboardFixture.now)
        firstViewModel.start(mode: .recentLessons)

        XCTAssertEqual(firstViewModel.sessionPersistenceIssue, .writeFailed)
        XCTAssertTrue(firstViewModel.isSessionInteractionBlockedByPersistence)
        XCTAssertTrue(first.isolation.snapshot().externalRequests.isEmpty)

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedViewModel = relaunched.makeExtraStudyViewModel()
        await relaunchedViewModel.load(now: UITestDashboardFixture.now)

        XCTAssertEqual(relaunchedViewModel.sessionPersistenceIssue, .writeFailed)
        XCTAssertTrue(relaunchedViewModel.isStudying)
        relaunchedViewModel.retrySessionPersistence()
        XCTAssertNil(relaunchedViewModel.sessionPersistenceIssue)
        XCTAssertFalse(relaunchedViewModel.isSessionInteractionBlockedByPersistence)
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureExtraStudyPersistence_whenCorrupt_resetSurvivesRootReconstruction() async {
        let runID = "extra-study-corrupt-\(UUID().uuidString)"
        let arguments = ["-FixtureExtraStudySessionCorrupt"]
        let first = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let firstViewModel = first.makeExtraStudyViewModel()

        await firstViewModel.load(now: UITestDashboardFixture.now)

        XCTAssertEqual(firstViewModel.sessionPersistenceIssue, .corrupt)
        XCTAssertFalse(firstViewModel.canStart(mode: .recentLessons))
        firstViewModel.resetCorruptSession()
        XCTAssertNil(firstViewModel.sessionPersistenceIssue)
        XCTAssertTrue(first.isolation.snapshot().externalRequests.isEmpty)

        let relaunched = makeFixtureContainer(
            scenario: .activeMidLevel,
            runID: runID,
            arguments: arguments
        )
        let relaunchedViewModel = relaunched.makeExtraStudyViewModel()
        await relaunchedViewModel.load(now: UITestDashboardFixture.now)

        XCTAssertNotEqual(relaunchedViewModel.sessionPersistenceIssue, .corrupt)
        XCTAssertTrue(relaunchedViewModel.canStart(mode: .recentLessons))
        XCTAssertTrue(relaunched.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_accountScopedForecastStore_whenCredentialChanges_neverRestoresAnotherAccount() throws {
        let suiteName = "AppContainer.ForecastAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldAccount = AppContainer(
            apiTokenProvider: { "wk_old_secret" },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(oldAccount.makeAccountScopedForecastConfigurationStore())
        oldStore.saveConfiguration(
            DashboardForecastConfiguration(
                visiblePeriods: [.next5Days],
                priorityReviewPeriods: [.next24Hours]
            )
        )

        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertEqual(
            newAccount.makeAccountScopedForecastConfigurationStore()?.loadConfiguration(),
            .defaults
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains("wk_old_secret") })

        oldAccount.clearAccountScopedState()
        XCTAssertEqual(oldStore.loadConfiguration(), .defaults)
    }

    func test_accountScopedProgressHeatMapStore_whenCredentialChanges_neverRestoresAnotherAccount() throws {
        let suiteName = "AppContainer.ProgressHeatMapAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let configured = ProgressHeatMapConfiguration(
            mode: .year,
            theme: .pastelProphecy,
            monthAnchor: nil,
            yearPeriod: .pastYear
        )
        let oldAccount = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(oldAccount.makeAccountScopedProgressHeatMapConfigurationStore())
        oldStore.saveConfiguration(configured)

        let tokenlessContainer = AppContainer(
            apiTokenProvider: { nil },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(tokenlessContainer.makeAccountScopedProgressHeatMapConfigurationStore())

        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertEqual(
            newAccount.makeAccountScopedProgressHeatMapConfigurationStore()?.loadConfiguration(),
            .default
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        tokenlessContainer.clearAccountScopedState()
        XCTAssertEqual(oldStore.loadConfiguration(), .default)
    }

    func test_accountScopedProgressItemListStore_whenCredentialChanges_neverRestoresAnotherAccount() throws {
        let suiteName = "AppContainer.ProgressItemListAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let oldAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(
            oldAccount.makeAccountScopedProgressItemListConfigurationStore()
        )
        oldStore.saveConfigurations([
            ProgressItemListConfiguration(
                id: "old-account-list",
                category: .recentlyBurned,
                theme: .vintageCult
            )
        ])
        let routedProgress = oldAccount.makeProgressOverviewViewModel()
        XCTAssertEqual(routedProgress.itemListConfigurations, oldStore.loadConfigurations())
        routedProgress.addItemList(category: .critical, theme: .pastelProphecy)

        let reconstructedOldAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(reconstructedOldAccount.itemListConfigurations.count, 2)
        XCTAssertEqual(reconstructedOldAccount.itemListConfigurations.last?.theme, .pastelProphecy)

        let tokenlessContainer = AppContainer(
            apiTokenProvider: { nil },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(tokenlessContainer.makeAccountScopedProgressItemListConfigurationStore())

        let newAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertEqual(
            newAccount.makeAccountScopedProgressItemListConfigurationStore()?
                .loadConfigurations(),
            ProgressItemListConfiguration.defaultConfigurations
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        oldAccount.clearAccountScopedState()
        XCTAssertEqual(
            oldStore.loadConfigurations(),
            ProgressItemListConfiguration.defaultConfigurations
        )
    }

    func test_accountScopedProgressWidgetStore_whenCredentialChanges_neverRestoresAnotherAccount() throws {
        let suiteName = "AppContainer.ProgressWidgetAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let oldAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(
            oldAccount.makeAccountScopedProgressWidgetConfigurationStore()
        )
        try oldStore.saveComparisons([
            ProgressReviewComparison(period: .thisMonth, theme: .crabCandy)
        ])

        let routedProgress = oldAccount.makeProgressOverviewViewModel()
        XCTAssertEqual(routedProgress.reviewComparisons, oldStore.loadComparisons())
        routedProgress.addReviewComparison(period: .pastSevenDays)
        routedProgress.setReviewComparisonTheme(.vintageCult, for: .pastSevenDays)

        let reconstructedOldAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        ).makeProgressOverviewViewModel()
        XCTAssertEqual(
            reconstructedOldAccount.reviewComparisons,
            [
                ProgressReviewComparison(period: .thisMonth, theme: .crabCandy),
                ProgressReviewComparison(period: .pastSevenDays, theme: .vintageCult)
            ]
        )

        let tokenlessContainer = AppContainer(
            apiTokenProvider: { nil },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertNil(tokenlessContainer.makeAccountScopedProgressWidgetConfigurationStore())

        let newAccount = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        XCTAssertEqual(
            newAccount.makeAccountScopedProgressWidgetConfigurationStore()?.loadComparisons(),
            ProgressWidgetConfiguration.default.comparisons
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        oldAccount.clearAccountScopedState()
        XCTAssertEqual(
            oldStore.loadComparisons(),
            ProgressWidgetConfiguration.default.comparisons
        )
    }

    func test_progressWidgetConfiguration_productionAuthenticationReplacementAndLogout_clearRegisteredAccounts() throws {
        let suiteName = "AppContainer.ProgressWidgetLifecycle.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let credentials = RootAuthCredentialStore()
        let sessionCleaner = RootAuthSessionCleaner()
        let manager = AuthenticationManager(keychain: credentials, sessionManager: sessionCleaner)
        let container = AppContainer(
            progressRepository: FixtureProgressRepository(snapshot: .empty),
            apiTokenProvider: { manager.apiToken },
            accountDefaultsSuiteName: suiteName
        )
        let authentication = AppAuthenticationSession.production(manager) {
            container.clearAccountScopedState()
        }

        authentication.login(apiKey: "wk_first")
        let firstStore = try XCTUnwrap(
            container.makeAccountScopedProgressWidgetConfigurationStore()
        )
        try firstStore.saveComparisons([
            ProgressReviewComparison(period: .thisMonth, theme: .crabCandy)
        ])

        authentication.login(apiKey: "wk_second")

        XCTAssertEqual(
            firstStore.loadComparisons(),
            ProgressWidgetConfiguration.default.comparisons
        )
        let secondStore = try XCTUnwrap(
            container.makeAccountScopedProgressWidgetConfigurationStore()
        )
        XCTAssertEqual(
            secondStore.loadComparisons(),
            ProgressWidgetConfiguration.default.comparisons
        )
        try secondStore.saveComparisons([
            ProgressReviewComparison(period: .pastSevenDays, theme: .vintageCult)
        ])

        authentication.logout()

        XCTAssertEqual(
            secondStore.loadComparisons(),
            ProgressWidgetConfiguration.default.comparisons
        )
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { key in
            key.contains("wk_first") || key.contains("wk_second")
        })
    }

    func test_accountScopedSubjectStudyMaterialStore_whenCredentialChanges_clearsOnlyRegisteredLedger() async throws {
        let suiteName = "AppContainer.SubjectStudyMaterialAccountScope.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let oldToken = "wk_old_secret"
        let oldAccount = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let oldStore = try XCTUnwrap(
            oldAccount.makeAccountScopedSubjectStudyMaterialMutationStore(subjectID: 301)
        )
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-account-scope",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 301,
                meaningNote: "Frozen",
                readingNote: nil,
                meaningSynonyms: ["Chamber"]
            ),
            createdAt: Date(timeIntervalSince1970: 1_800_044_500)
        )
        try await oldStore.saveTransaction(
            SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .pending)
        )

        let newAccount = AppContainer(
            apiTokenProvider: { "wk_new_secret" },
            accountDefaultsSuiteName: suiteName
        )
        let newStore = try XCTUnwrap(
            newAccount.makeAccountScopedSubjectStudyMaterialMutationStore(subjectID: 301)
        )
        let newAccountTransaction = try await newStore.loadTransaction()
        XCTAssertNil(newAccountTransaction)
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains(oldToken) })

        oldAccount.clearAccountScopedState()
        do {
            _ = try await oldStore.loadTransaction()
            XCTFail("A retired account store must reject reads.")
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            // Inspect cleanup through a newly admitted store, not the retired handle.
        }
        let reconstructed = AppContainer(
            apiTokenProvider: { oldToken },
            accountDefaultsSuiteName: suiteName
        )
        let reconstructedStore = try XCTUnwrap(
            reconstructed.makeAccountScopedSubjectStudyMaterialMutationStore(subjectID: 301)
        )
        let clearedTransaction = try await reconstructedStore.loadTransaction()
        XCTAssertNil(clearedTransaction)
    }

    func test_fixtureSubjectStudyMaterial_whenRequestNotSentOnce_retriesFrozenAttemptWithoutExternalTraffic() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialOfflineOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: "  Frozen fixture note.  ",
            readingNote: nil,
            meaningSynonyms: ["Chamber", " chamber "]
        )
        guard case .offline(let frozenAttempt) = sut.studyMaterialMutationState else {
            XCTFail("A locally blocked first request must be safely retryable.")
            return
        }

        await sut.retryStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(frozenAttempt))
        let records = container.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }
        XCTAssertEqual(records.map(\.payload["operationID"]), [
            frozenAttempt.id,
            frozenAttempt.id
        ])
        XCTAssertEqual(records.map(\.attempt), [1, 2])
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenAcceptedResponseIsLost_reconcilesWithoutDuplicateWrite() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialResponseLostAcceptedOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: "Accepted despite response loss",
            readingNote: nil,
            meaningSynonyms: ["Chamber"]
        )
        guard case .ambiguous(let frozenAttempt) = sut.studyMaterialMutationState else {
            XCTFail("Response loss must block a blind retry.")
            return
        }

        await sut.reconcileStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(frozenAttempt))
        let snapshot = container.isolation.snapshot()
        let records = snapshot.records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.payload["operationID"], frozenAttempt.id)
        XCTAssertEqual(records.first?.result, .acceptedResponseLost(frozenAttempt.id))
        XCTAssertTrue(snapshot.events.contains {
            $0.kind == .studyMaterialReconciliation &&
                $0.subjectID == 301 &&
                $0.resource == frozenAttempt.id
        })
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenResponseLossWasNotAccepted_retriesOnlyAfterReconciliation() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialResponseLostNotAcceptedOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: nil,
            readingNote: "Frozen reading note",
            meaningSynonyms: ["Chamber"]
        )
        guard case .ambiguous(let frozenAttempt) = sut.studyMaterialMutationState else {
            XCTFail("Response loss must begin in an ambiguous state.")
            return
        }

        await sut.retryStudyMaterialMutation()
        XCTAssertEqual(
            container.isolation.snapshot().records.filter {
                $0.kind == .studyMaterialUpdate && $0.targetID == "301"
            }.count,
            1
        )

        await sut.reconcileStudyMaterialMutation()
        guard case .retryable(let retryableAttempt, _) = sut.studyMaterialMutationState else {
            XCTFail("A read-only not-accepted result must enable exact retry.")
            return
        }
        XCTAssertEqual(retryableAttempt, frozenAttempt)
        await sut.retryStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(frozenAttempt))
        let snapshot = container.isolation.snapshot()
        let records = snapshot.records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }
        XCTAssertEqual(records.map(\.payload["operationID"]), [
            frozenAttempt.id,
            frozenAttempt.id
        ])
        XCTAssertEqual(records.map(\.attempt), [1, 2])
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenAcceptedCleanupFails_retriesCleanupWithoutSecondWrite() async throws {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialAcceptedCleanupFailsOnce"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: "Accepted once",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .acceptedPendingCleanup(let frozenAttempt, _) =
            sut.studyMaterialMutationState else {
            XCTFail("An accepted write with failed cleanup must never be resubmitted.")
            return
        }

        await sut.retryStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(frozenAttempt))
        let snapshot = container.isolation.snapshot()
        XCTAssertEqual(snapshot.records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }.count, 1)
        XCTAssertTrue(snapshot.externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenTwoFactoriesSaveSameSubject_serializesOneFrozenAttempt() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialHoldFirstRequest"]
        )
        let first = container.makeSubjectDetailViewModel(subjectID: 301)
        let second = container.makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await second.load()

        let firstSave = Task { @MainActor in
            await first.saveStudyMaterial(
                meaningNote: "First frozen note",
                readingNote: nil,
                meaningSynonyms: ["Chamber"]
            )
        }
        let clock = ContinuousClock()
        let firstDeadline = clock.now.advanced(by: .seconds(2))
        while !container.isolation.snapshot().records.contains(where: {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }), clock.now < firstDeadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        guard container.isolation.snapshot().records.contains(where: {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }) else {
            firstSave.cancel()
            await firstSave.value
            return XCTFail("The first writer must enter its held transport before a second editor saves.")
        }
        let secondSave = Task { @MainActor in
            await second.saveStudyMaterial(
                meaningNote: "Conflicting second note",
                readingNote: nil,
                meaningSynonyms: ["Suite"]
            )
        }
        let secondDeadline = clock.now.advanced(by: .seconds(2))
        while !second.isStudyMaterialSaving, clock.now < secondDeadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertTrue(second.isStudyMaterialSaving)
        XCTAssertTrue(second.isStudyMaterialDraftLocked)
        XCTAssertEqual(container.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }.count, 1)
        firstSave.cancel()
        await firstSave.value
        await secondSave.value

        guard case .ambiguous(let firstAttempt) = first.studyMaterialMutationState else {
            return XCTFail("An interrupted transport must retain its uncertain first attempt.")
        }
        XCTAssertEqual(second.studyMaterialMutationState, .ambiguous(firstAttempt))
        XCTAssertEqual(container.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }.count, 1)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureLessonStudyMaterial_whenEditedOrCleared_survivesSubjectChangesQuizAndRootReconstruction() async throws {
        for synonyms in [["Substrate", "Earth"], []] {
            let runID = "lesson-material-relaunch-\(UUID().uuidString)"
            let container = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
            let first = container.makeLessonsViewModel()
            await first.load()
            XCTAssertEqual(first.state, .studying)
            XCTAssertEqual(first.currentSubject?.id, 100)
            XCTAssertEqual(first.studyMaterial?.meaningSynonyms, ["Floor"])

            let meaningNote = synonyms.isEmpty ? nil : "Saved ground meaning note"
            let readingNote = synonyms.isEmpty ? nil : "Saved ground reading note"
            await first.saveStudyMaterial(
                meaningNote: meaningNote,
                readingNote: readingNote,
                meaningSynonyms: synonyms
            )
            XCTAssertNil(first.studyMaterialError)

            func assertSavedMaterial(
                _ viewModel: LessonSessionViewModel,
                file: StaticString = #filePath,
                line: UInt = #line
            ) {
                XCTAssertEqual(viewModel.currentSubject?.id, 100, file: file, line: line)
                XCTAssertEqual(viewModel.studyMaterial?.subjectID, 100, file: file, line: line)
                XCTAssertEqual(viewModel.studyMaterial?.meaningNote, meaningNote, file: file, line: line)
                XCTAssertEqual(viewModel.studyMaterial?.readingNote, readingNote, file: file, line: line)
                XCTAssertEqual(viewModel.studyMaterial?.meaningSynonyms, synonyms, file: file, line: line)
            }
            assertSavedMaterial(first)

            // Leaving the owner must exercise repository reads, not the one-subject VM cache.
            await first.showNextStudySubject()
            XCTAssertEqual(first.currentSubject?.id, 101)
            XCTAssertEqual(first.studyMaterial?.meaningSynonyms, ["Academy"])
            await first.showPreviousStudySubject()
            assertSavedMaterial(first)

            await first.showNextStudySubject()
            await first.showNextStudySubject()
            XCTAssertEqual(first.currentSubject?.id, 102)
            XCTAssertEqual(first.studyMaterial?.meaningSynonyms, ["Educational Institution"])
            let transition = await first.startQuiz()
            XCTAssertEqual(transition, .beganQuiz)
            XCTAssertEqual(first.state, .quizzing)
            assertSavedMaterial(first)

            let reconstructed = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
            let restored = reconstructed.makeLessonsViewModel()
            await restored.load()
            XCTAssertEqual(restored.state, .quizzing)
            assertSavedMaterial(restored)

            XCTAssertEqual(container.isolation.snapshot().records.filter {
                $0.kind == .studyMaterialUpdate && $0.targetID == "100"
            }.count, 1)
            for root in [container, reconstructed] {
                let snapshot = root.isolation.snapshot()
                XCTAssertTrue(snapshot.externalRequests.isEmpty)
                XCTAssertFalse(snapshot.records.contains { $0.kind == .lessonCompletion })
            }
        }
    }

    func test_fixtureLessonStudyMaterial_whenRunDiffersOrIsDisposed_doesNotRestoreAnotherRunEdits() async throws {
        let runID = "lesson-material-isolation-\(UUID().uuidString)"
        let firstContainer = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let first = firstContainer.makeLessonsViewModel()
        await first.load()
        let baseline = try XCTUnwrap(first.studyMaterial)
        await first.saveStudyMaterial(
            meaningNote: "Only this fixture account",
            readingNote: nil,
            meaningSynonyms: []
        )
        XCTAssertNil(first.studyMaterialError)

        // Prove there is a durable override before checking that isolation removes it.
        let sameRun = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let restored = sameRun.makeLessonsViewModel()
        await restored.load()
        XCTAssertEqual(restored.studyMaterial?.meaningNote, "Only this fixture account")
        XCTAssertEqual(restored.studyMaterial?.meaningSynonyms, [])

        let otherRun = makeFixtureContainer(scenario: .activeMidLevel)
        let isolated = otherRun.makeLessonsViewModel()
        await isolated.load()
        XCTAssertEqual(isolated.studyMaterial, baseline)

        firstContainer.invalidateSubjectStudyMaterialAccountGeneration()
        sameRun.invalidateSubjectStudyMaterialAccountGeneration()
        RootAppRuntime.disposeFixtureState(runID: runID)

        let writesBeforeStaleSave = firstContainer.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate
        }.count
        await first.saveStudyMaterial(
            meaningNote: "Stale owner edit",
            readingNote: nil,
            meaningSynonyms: ["Stale synonym"]
        )
        XCTAssertNotNil(first.studyMaterialError)
        XCTAssertEqual(firstContainer.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate
        }.count, writesBeforeStaleSave)

        let disposedRun = makeFixtureContainer(scenario: .activeMidLevel, runID: runID)
        let fresh = disposedRun.makeLessonsViewModel()
        await fresh.load()
        XCTAssertEqual(fresh.studyMaterial, baseline)
        for root in [firstContainer, sameRun, otherRun, disposedRun] {
            let snapshot = root.isolation.snapshot()
            XCTAssertTrue(snapshot.externalRequests.isEmpty)
            XCTAssertFalse(snapshot.records.contains { $0.kind == .lessonCompletion })
        }
    }

    func test_fixtureSubjectStudyMaterial_whenAcceptedAndRootReconstructed_restoresEditedMaterial() async throws {
        let runID = "subject-material-relaunch-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        let isolation = FixtureIsolationBoundary()
        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: []
        )
        let first = firstContainer.makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await first.saveStudyMaterial(
            meaningNote: "Durable fixture note",
            readingNote: "Durable reading note",
            meaningSynonyms: ["Chamber", "Suite"]
        )

        let relaunched = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: []
        ).makeSubjectDetailViewModel(subjectID: 301)
        await relaunched.load()

        let restored = try XCTUnwrap(relaunched.studyMaterial)
        XCTAssertEqual(restored.meaningNote, "Durable fixture note")
        XCTAssertEqual(restored.readingNote, "Durable reading note")
        XCTAssertEqual(restored.meaningSynonyms, ["Chamber", "Suite"])
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenRateLimitedAndRootReconstructed_usesOneElapsedClock() async {
        let runID = "subject-material-rate-limit-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        let isolation = FixtureIsolationBoundary()
        let arguments = ["-FixtureSubjectStudyMaterialRateLimitedOnce"]
        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: arguments
        )
        let first = firstContainer.makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await first.saveStudyMaterial(
            meaningNote: "Rate limited note",
            readingNote: nil,
            meaningSynonyms: []
        )
        XCTAssertFalse(first.canRetryStudyMaterialMutation)

        let relaunched = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: arguments
        ).makeSubjectDetailViewModel(subjectID: 301)
        await relaunched.load()
        XCTAssertFalse(relaunched.canRetryStudyMaterialMutation)

        try? await Task.sleep(nanoseconds: 3_100_000_000)
        XCTAssertTrue(relaunched.canRetryStudyMaterialMutation)
        await relaunched.retryStudyMaterialMutation()

        guard case .succeeded = relaunched.studyMaterialMutationState else {
            XCTFail("The exact rate-limited attempt must become retryable after the durable deadline.")
            return
        }
        XCTAssertEqual(isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }.count, 2)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenAccountClearedAndReauthenticated_doesNotReuseOperationIdentity() async throws {
        let runID = "subject-material-reauth-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let isolation = FixtureIsolationBoundary()
        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: []
        )
        let first = firstContainer.makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await first.saveStudyMaterial(
            meaningNote: "Before sign out",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .succeeded(let firstAttempt) = first.studyMaterialMutationState else {
            XCTFail("The first local fixture mutation must succeed.")
            return
        }

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: isolation,
            accountSuiteName: suiteName,
            accountDefaults: defaults,
            invalidateAccountState:
                firstContainer.invalidateSubjectStudyMaterialAccountGeneration
        ).logout()
        let secondContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: []
        )
        let second = secondContainer.makeSubjectDetailViewModel(subjectID: 301)
        await second.load()
        await second.saveStudyMaterial(
            meaningNote: "After sign in",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .succeeded(let secondAttempt) = second.studyMaterialMutationState else {
            XCTFail("The reauthenticated local fixture mutation must succeed.")
            return
        }

        XCTAssertNotEqual(firstAttempt.id, secondAttempt.id)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_subjectStudyMaterialGeneration_whenInvalidationRacesWithPersistence_clearsAfterProtectedWrite() async throws {
        let suiteName = "WaniKani.Tests.SubjectMaterial.Generation.\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let defaultsBox = SendableUserDefaultsBox(defaults)
        let generation = SubjectStudyMaterialMutationGeneration()
        let protectedWriteEntered = expectation(description: "protected write entered")
        let releaseProtectedWrite = DispatchSemaphore(value: 0)
        let writeFinished = expectation(description: "protected write finished")
        let invalidationStarted = expectation(description: "invalidation started")
        let invalidationFinished = expectation(description: "invalidation finished")
        let invalidationFinishedSignal = DispatchSemaphore(value: 0)

        DispatchQueue.global().async {
            try? generation.withCurrent {
                protectedWriteEntered.fulfill()
                releaseProtectedWrite.wait()
                defaultsBox.defaults.set("stale", forKey: "mutation")
            }
            writeFinished.fulfill()
        }
        await fulfillment(of: [protectedWriteEntered], timeout: 1)

        DispatchQueue.global().async {
            invalidationStarted.fulfill()
            generation.invalidate()
            defaultsBox.defaults.removePersistentDomain(forName: suiteName)
            invalidationFinishedSignal.signal()
            invalidationFinished.fulfill()
        }
        await fulfillment(of: [invalidationStarted], timeout: 1)
        XCTAssertEqual(
            invalidationFinishedSignal.wait(timeout: .now() + 0.05),
            .timedOut,
            "Invalidation must wait while a fixture persistence side effect is protected."
        )

        releaseProtectedWrite.signal()
        await fulfillment(of: [writeFinished, invalidationFinished], timeout: 1)

        XCTAssertTrue(
            defaults.persistentDomain(forName: suiteName)?.isEmpty ?? true,
            "Invalidation must clear after an already-admitted fixture write completes."
        )
        XCTAssertThrowsError(try generation.withCurrent {
            defaults.set("resurrected", forKey: "mutation")
        }) { error in
            XCTAssertEqual(
                error as? SubjectStudyMaterialMutationLocalError,
                .invalidatedAccountGeneration
            )
        }
        XCTAssertTrue(defaults.persistentDomain(forName: suiteName)?.isEmpty ?? true)
    }

    func test_reviewsStudyMaterialRepository_whenAccountClearsDuringHeldSync_rejectsOldResponseAndAllowsNewGeneration() async throws {
        func makeMaterial(subjectID: Int, meaningSynonyms: [String]) -> StudyMaterial {
            StudyMaterial(
                id: subjectID + 10_000,
                object: "study_material",
                url: "https://api.wanikani.com/v2/study_materials/\(subjectID + 10_000)",
                dataUpdatedAt: Date(timeIntervalSince1970: 2),
                data: StudyMaterialData(
                    createdAt: Date(timeIntervalSince1970: 1),
                    subjectID: subjectID,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: meaningSynonyms,
                    hidden: false
                )
            )
        }

        let subjectID = 301
        let persistenceManager = PersistenceManager(inMemory: true)
        let oldNetworkClient = HeldStudyMaterialNetworkClient(materials: [
            makeMaterial(
                subjectID: subjectID,
                meaningSynonyms: ["Old account synonym"]
            )
        ])
        let container = AppContainer(apiTokenProvider: { "wk_old_account_token" })
        let oldRepository = container.makeAccountGenerationSafeStudyMaterialRepository(
            api: WaniKaniAPI(
                networkClient: oldNetworkClient,
                apiToken: "wk_old_account_token"
            ),
            persistenceManager: persistenceManager
        )

        let oldSync = Task { @MainActor in
            try await oldRepository.syncStudyMaterials(subjectIDs: [subjectID])
        }
        await oldNetworkClient.waitUntilRequestStarted()

        try persistenceManager.clearAccountData()
        container.clearAccountScopedState()
        await oldNetworkClient.release()

        do {
            try await oldSync.value
            XCTFail("An old-account response must not persist after account clearing.")
        } catch is StudyMaterialRepository.MutationPersistenceError {
            // The old generation is intentionally rejected after the response returns.
        } catch {
            XCTFail("Expected invalidatedAccountGeneration, received \(error).")
        }

        do {
            _ = try await oldRepository.fetchStudyMaterial(subjectID: subjectID)
            XCTFail("A retired account repository must reject reads.")
        } catch StudyMaterialRepository.MutationPersistenceError.invalidatedAccountGeneration {
            // The direct isolated store below verifies that no stale result was committed.
        }
        let staleMaterial = persistenceManager.fetchStudyMaterial(subjectID: subjectID)
        let oldPath = await oldNetworkClient.capturedPath()
        let oldMethod = await oldNetworkClient.capturedMethod()
        let oldSubjectIDs = await oldNetworkClient.capturedSubjectIDs()
        let oldRequestCount = await oldNetworkClient.capturedRequestCount()
        XCTAssertNil(staleMaterial)
        XCTAssertEqual(oldPath, "/study_materials")
        XCTAssertEqual(oldMethod, "GET")
        XCTAssertEqual(oldSubjectIDs, "301")
        XCTAssertEqual(oldRequestCount, 1)

        let replacementNetworkClient = MockNetworkClient()
        replacementNetworkClient.responses = [CollectionEnvelope<StudyMaterial>(
            object: "collection",
            url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 1,
            dataUpdatedAt: nil,
            data: [makeMaterial(
                subjectID: subjectID,
                meaningSynonyms: ["Replacement account synonym"]
            )]
        )]
        let replacementRepository = container.makeAccountGenerationSafeStudyMaterialRepository(
            api: WaniKaniAPI(
                networkClient: replacementNetworkClient,
                apiToken: "wk_replacement_account_token"
            ),
            persistenceManager: persistenceManager
        )

        try await replacementRepository.syncStudyMaterials(subjectIDs: [subjectID])

        let replacementMaterial = try await replacementRepository.fetchStudyMaterial(
            subjectID: subjectID
        )
        XCTAssertEqual(
            replacementMaterial?.meaningSynonyms,
            ["Replacement account synonym"]
        )
        XCTAssertEqual(replacementNetworkClient.capturedEndpoints.count, 1)
    }

    func test_fixtureSubjectStudyMaterial_whenLogoutInterruptsHeldWrite_staleTaskCannotResurrectAccountState() async throws {
        let runID = "subject-material-held-logout-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let isolation = FixtureIsolationBoundary()
        let container = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: ["-FixtureSubjectStudyMaterialHoldFirstRequest"]
        )
        let held = container.makeSubjectDetailViewModel(subjectID: 301)
        await held.load()
        let heldSave = Task { @MainActor in
            await held.saveStudyMaterial(
                meaningNote: "Old account note",
                readingNote: nil,
                meaningSynonyms: ["Old"]
            )
        }
        for _ in 0..<1_000 {
            if isolation.snapshot().records.contains(where: {
                $0.kind == .studyMaterialUpdate && $0.targetID == "301"
            }) {
                break
            }
            await Task.yield()
        }
        let oldOperationID = try XCTUnwrap(isolation.snapshot().records.first {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        }?.payload["operationID"])

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: isolation,
            accountSuiteName: suiteName,
            accountDefaults: defaults,
            invalidateAccountState: container.invalidateSubjectStudyMaterialAccountGeneration
        ).logout()
        heldSave.cancel()
        await heldSave.value

        XCTAssertTrue(
            defaults.persistentDomain(forName: suiteName)?.isEmpty ?? true,
            "A stale completion must not recreate the cleared ledger or accepted material."
        )

        let replacement = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: []
        ).makeSubjectDetailViewModel(subjectID: 301)
        await replacement.load()
        await replacement.saveStudyMaterial(
            meaningNote: "New account note",
            readingNote: nil,
            meaningSynonyms: ["New"]
        )
        guard case .succeeded(let replacementAttempt) =
            replacement.studyMaterialMutationState else {
            XCTFail("A replacement account generation must remain writable locally.")
            return
        }
        XCTAssertNotEqual(replacementAttempt.id, oldOperationID)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenOfflineRetryOutlivesLogout_cannotRecreateClearedMetadata() async throws {
        let runID = "subject-material-stale-retry-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        generatedFixtureSuiteNames.insert(suiteName)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let isolation = FixtureIsolationBoundary()
        let container = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: ["-FixtureSubjectStudyMaterialOfflineOnce"]
        )
        let stale = container.makeSubjectDetailViewModel(subjectID: 301)
        await stale.load()
        await stale.saveStudyMaterial(
            meaningNote: "Frozen before logout",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .offline = stale.studyMaterialMutationState else {
            XCTFail("The first local request must remain safely retryable.")
            return
        }

        AppAuthenticationSession.fixture(
            authenticated: true,
            isolation: isolation,
            accountSuiteName: suiteName,
            accountDefaults: defaults,
            invalidateAccountState: container.invalidateSubjectStudyMaterialAccountGeneration
        ).logout()
        await stale.retryStudyMaterialMutation()

        XCTAssertEqual(stale.studyMaterialMutationState, .corruptLedger)
        XCTAssertTrue(
            defaults.persistentDomain(forName: suiteName)?.isEmpty ?? true,
            "A stale retry must not recreate its submit counter or ledger."
        )
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenAcceptedResponseLostAndRootReconstructed_reconcilesExactPersistedResult() async throws {
        let runID = "subject-material-response-loss-relaunch-\(UUID().uuidString)"
        generatedFixtureSuiteNames.insert("WaniKani.Fixtures.Account.\(runID)")
        let isolation = FixtureIsolationBoundary()
        let arguments = ["-FixtureSubjectStudyMaterialResponseLostAcceptedOnce"]
        let first = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: arguments
        ).makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await first.saveStudyMaterial(
            meaningNote: "Accepted before response loss",
            readingNote: "Exact durable result",
            meaningSynonyms: ["Chamber"]
        )
        guard case .ambiguous(let attempt) = first.studyMaterialMutationState else {
            XCTFail("The lost response must remain ambiguous before reconciliation.")
            return
        }

        let relaunched = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            isolation: isolation,
            fixtureRunID: runID,
            arguments: arguments
        ).makeSubjectDetailViewModel(subjectID: 301)
        await relaunched.load()
        let persistedResult = try XCTUnwrap(relaunched.studyMaterial)
        await relaunched.reconcileStudyMaterialMutation()

        XCTAssertEqual(relaunched.studyMaterialMutationState, .succeeded(attempt))
        XCTAssertEqual(relaunched.studyMaterial, persistedResult)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenRunIsDisposed_resetsFailOnceState() async {
        let runID = "subject-material-disposal-\(UUID().uuidString)"
        generatedFixtureSuiteNames.formUnion([
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ])
        let arguments = ["-FixtureSubjectStudyMaterialOfflineOnce"]
        let firstContainer = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: arguments
        )
        let first = firstContainer.makeSubjectDetailViewModel(subjectID: 301)
        await first.load()
        await first.saveStudyMaterial(
            meaningNote: "First run",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .offline = first.studyMaterialMutationState else {
            XCTFail("The first run must consume the local fail-once outcome.")
            return
        }

        firstContainer.invalidateSubjectStudyMaterialAccountGeneration()
        RootAppRuntime.disposeFixtureState(runID: runID)

        let recreated = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: arguments
        ).makeSubjectDetailViewModel(subjectID: 301)
        await recreated.load()
        await recreated.saveStudyMaterial(
            meaningNote: "Fresh run",
            readingNote: nil,
            meaningSynonyms: []
        )
        guard case .offline = recreated.studyMaterialMutationState else {
            XCTFail("Explicit disposal must restore deterministic fail-once behavior.")
            return
        }
    }

    func test_fixtureSubjectStudyMaterial_whenRunDisposedDuringHeldWrite_staleTaskCannotRecreateSuite() async throws {
        let runID = "subject-material-held-disposal-\(UUID().uuidString)"
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        let themeSuiteName = "WaniKani.Fixtures.Theme.\(runID)"
        generatedFixtureSuiteNames.formUnion([accountSuiteName, themeSuiteName])
        let runtime = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: [
                "-FixtureAccount",
                "-FixtureAccountAuthenticated",
                "-FixtureSubjectStudyMaterialHoldFirstRequest"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let container = try XCTUnwrap(runtime.container as? UITestDashboardAppContainer)
        let held = container.makeSubjectDetailViewModel(subjectID: 301)
        await held.load()
        let heldSave = Task { @MainActor in
            await held.saveStudyMaterial(
                meaningNote: "Disposed run note",
                readingNote: nil,
                meaningSynonyms: []
            )
        }
        for _ in 0..<1_000 {
            if container.isolation.snapshot().records.contains(where: {
                $0.kind == .studyMaterialUpdate && $0.targetID == "301"
            }) {
                break
            }
            await Task.yield()
        }
        XCTAssertTrue(container.isolation.snapshot().records.contains {
            $0.kind == .studyMaterialUpdate && $0.targetID == "301"
        })

        runtime.disposeFixtureState()
        heldSave.cancel()
        await heldSave.value

        XCTAssertTrue(
            UserDefaults(suiteName: accountSuiteName)?
                .persistentDomain(forName: accountSuiteName)?.isEmpty ?? true
        )
        XCTAssertTrue(
            UserDefaults(suiteName: themeSuiteName)?
                .persistentDomain(forName: themeSuiteName)?.isEmpty ?? true
        )
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_fixtureSubjectStudyMaterial_whenLedgerIsCorrupt_failsClosedBeforeWriter() async {
        let container = makeFixtureContainer(
            scenario: .activeMidLevel,
            arguments: ["-FixtureSubjectStudyMaterialCorruptLedger"]
        )
        let sut = container.makeSubjectDetailViewModel(subjectID: 301)

        await sut.load()
        await sut.saveStudyMaterial(
            meaningNote: "Must not leave the device",
            readingNote: nil,
            meaningSynonyms: []
        )

        XCTAssertEqual(sut.studyMaterialMutationState, .corruptLedger)
        XCTAssertTrue(container.isolation.snapshot().records.filter {
            $0.kind == .studyMaterialUpdate
        }.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_communityBannerNavigation_whenPromotedRoutesAreObserved_resolvesDistinctHermeticFeeds() async throws {
        let container = makeFixtureContainer(scenario: .communityLoaded)
        let viewModel = container.makeCommunityViewModel()
        let expected: [(DashboardCommunityDestination, CommunityPromotedCategory, Int, Int)] = [
            (.studyJournals, .studyJournals, 75, 75_001),
            (.bookClubs, .bookClubs, 73, 73_001)
        ]

        for (index, item) in expected.enumerated() {
            let request = try XCTUnwrap(
                CommunityBannerNavigationCatalog.request(for: item.0, id: index + 1)
            )
            guard case .promoted(let destination) = request.destination else {
                return XCTFail("Expected a promoted native Community route.")
            }

            let result = await viewModel.openPromotedCategory(destination)

            XCTAssertEqual(result, .selected(kind: item.1, categoryID: item.2))
            XCTAssertEqual(viewModel.selectedCategory?.id, item.2)
            XCTAssertEqual(viewModel.visibleTopics.map(\.id), [item.3])
            XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    private func assertDashboardRequest<Value>(
        _ request: () async throws -> Value,
        failsWith expectedError: NetworkError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await request()
            XCTFail("Expected the dashboard fixture request to fail.", file: file, line: line)
        } catch let error as NetworkError {
            XCTAssertEqual(error, expectedError, file: file, line: line)
        } catch {
            XCTFail("Expected NetworkError, received \(error).", file: file, line: line)
        }
    }
}

private final class RootAuthCredentialStore: CredentialStoring {
    enum Failure: Error {
        case save
        case delete
    }

    private var values: [String: String] = [:]
    var saveError: Error?
    var deleteError: Error?

    func save(_ string: String, forKey key: String) throws {
        if let saveError { throw saveError }
        values[key] = string
    }

    func retrieveString(forKey key: String) throws -> String {
        guard let value = values[key] else { throw KeychainError.itemNotFound }
        return value
    }

    func delete(forKey key: String) throws {
        if let deleteError { throw deleteError }
        values.removeValue(forKey: key)
    }
}

@MainActor
private final class RootAuthSessionCleaner: SessionClearing {
    enum Failure: Error { case clear }
    var clearError: Error?
    func clearSession() throws {
        if let clearError { throw clearError }
    }
}


/// Intercepts every request in this ephemeral session; unknown destinations fail locally.
private final class CommunityReaderFactoryURLProtocol: URLProtocol {
    static let state = CommunityReaderFactoryTransportState()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let (response, data) = try Self.state.response(for: request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class CommunityReaderFactoryTransportState: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private var fails = false

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        recorded = []
        fails = false
    }

    func setFailure(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        fails = value
    }

    func response(for request: URLRequest) throws -> (HTTPURLResponse, Data) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        guard let url = request.url, url.host == "community.example.test",
              request.httpMethod == "GET" else { throw URLError(.unsupportedURL) }
        let payload = try Self.payload(for: url.path)
        guard let response = HTTPURLResponse(
            url: url, statusCode: fails ? 503 : 200, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        ) else { throw URLError(.badServerResponse) }
        return (response, Data(payload.utf8))
    }

    private static func payload(for path: String) throws -> String {
        let topic = #"{"id":42,"slug":"factory-public-topic","title":"Factory public topic","posts_count":1}"#
        switch path {
        case "/categories.json":
            return #"{"category_list":{"categories":[{"id":7,"name":"Public category","slug":"public"}]}}"#
        case "/latest.json":
            return "{\"topic_list\":{\"topics\":[\(topic)]}}"
        case "/search.json":
            return "{\"topics\":[\(topic)]}"
        case "/t/42.json":
            return #"{"id":42,"slug":"factory-public-topic","title":"Factory public topic","posts_count":1,"details":{"can_create_post":true},"post_stream":{"stream":[301],"posts":[{"id":301,"post_number":1,"username":"synthetic-reader","cooked":"<p>Synthetic public content.</p>","can_bookmark":true,"actions_summary":[{"id":2,"can_act":true,"count":1}]}]}}"#
        default:
            throw URLError(.unsupportedURL)
        }
    }
}
