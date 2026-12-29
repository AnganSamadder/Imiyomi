import Foundation
import CryptoKit
import UIKit
import WaniKaniCore

enum RuntimeDependencyMode: Equatable, Sendable {
    case production
    case sample
    case fixture(runID: String)

    var isFixture: Bool {
        if case .fixture = self { return true }
        return false
    }
}

protocol AppContainerProtocol: Sendable {
    var routeCatalog: [AppRouteDescriptor] { get }
    var runtimeDependencyMode: RuntimeDependencyMode { get }
    @MainActor var studyReminders: AppStudyReminders? { get }
    @MainActor
    func makeDashboardViewModel() -> DashboardHomeViewModel
    @MainActor
    func makeReviewsViewModel(
        effectLifecycle: ReviewSessionEffectLifecycle
    ) -> ReviewSessionViewModel
    @MainActor
    func makeLessonsViewModel() -> LessonSessionViewModel
    @MainActor
    func makeLessonContentReplayViewModel(
        request: LessonContentReplayRequest
    ) -> LessonSessionViewModel
    @MainActor
    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int?
    @MainActor
    func saveLessonContentReplayPosition(
        subjectID: Int?,
        orderedSubjectIDs: [Int]
    )
    @MainActor
    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel
    @MainActor
    func makeSettingsHubViewModel() -> SettingsHubViewModel
    @MainActor
    func currentSettingsEntitlementSourceState() -> WaniKaniEntitlementSourceState?
    @MainActor
    func makeExtraStudyViewModel() -> ExtraStudyViewModel
    @MainActor
    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel
    @MainActor
    func makeSubjectSearchViewModel() -> SubjectSearchViewModel
    @MainActor
    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel
    @MainActor
    func makeCommunityRepository() -> CommunityRepositoryProtocol
    @MainActor
    func makeCommunityViewModel() -> CommunityHubViewModel
    @MainActor
    func makeCommunitySessionViewModel() -> CommunitySessionViewModel
    @MainActor
    func handleCommunityAuthorizationBoundary(_ intent: CommunityAuthorizationBoundaryIntent)
    @MainActor
    func handleCommunityRevocationBoundary(_ intent: CommunityRevocationBoundaryIntent)
    @MainActor
    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies
    @MainActor
    func makeAudioPlaybackService() -> AudioPlaybackService
    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient
}

extension AppContainerProtocol {
    @MainActor var studyReminders: AppStudyReminders? { nil }
    @MainActor
    func makeReviewsViewModel() -> ReviewSessionViewModel {
        makeReviewsViewModel(effectLifecycle: ReviewSessionEffectLifecycle())
    }
}

enum SettingsEntitlementAuthority {
    static func resolve(
        hasActiveAccountScope: Bool,
        subscription: Subscription?,
        cachedContinuationPolicy: CachedContinuationPolicy
    ) -> WaniKaniEntitlementSourceState? {
        guard hasActiveAccountScope else { return nil }
        guard let subscription else { return .unavailable }

        switch cachedContinuationPolicy.state {
        case .fresh:
            return .current(WaniKaniEntitlementSnapshot(subscription: subscription))
        case .stale:
            return .stale
        case .missingManifest, .missingSyncTime, .wrongAccount, .partial, .corrupt,
             .pendingMutation, .unreadable, .accessUnverified:
            return .unavailable
        }
    }
}

enum SettingsSyncFreshnessAuthority {
    static func resolve(
        accountScope: String?,
        cachedContinuationPolicy: CachedContinuationPolicy,
        legacyLastSyncDate: Date?,
        lastAttempt: SettingsSyncAttemptRecord? = nil
    ) -> SettingsSyncFreshnessSourceState? {
        guard let accountScope,
              !accountScope.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let context = SettingsSyncAccountContext(
            namespace: accountScope,
            dataScope: .coreAccountData
        )

        if let lastAttempt,
           lastAttempt.accountScope == accountScope {
            let retainedData: SettingsSyncRetainedData
            if cachedContinuationPolicy.state == .fresh
                || cachedContinuationPolicy.state == .stale,
               cachedContinuationPolicy.snapshot != nil,
               let lastSyncDate = cachedContinuationPolicy.lastSyncDate {
                retainedData = .usable(lastSuccessfulSyncAt: lastSyncDate)
            } else {
                retainedData = .none
            }
            return .failedLastAttempt(
                context: context,
                failure: lastAttempt.failure.settingsFailure,
                retainedData: retainedData
            )
        }

        switch cachedContinuationPolicy.state {
        case .fresh, .stale:
            guard cachedContinuationPolicy.snapshot != nil,
                  let lastSyncDate = cachedContinuationPolicy.lastSyncDate else {
                return nil
            }
            return .synchronized(context: context, successfulSyncAt: lastSyncDate)
        case .missingManifest:
            // A legacy global timestamp cannot prove which account owns the data. Only an
            // account with no prior timestamp can be described safely as never synchronized.
            guard legacyLastSyncDate == nil else { return nil }
            return .neverSynced(context: context)
        case .missingSyncTime, .wrongAccount, .partial, .corrupt, .pendingMutation,
             .unreadable, .accessUnverified:
            return nil
        }
    }
}


typealias AccountGenerationStudyMaterialRepositoryFactory = @MainActor @Sendable (
    @escaping @MainActor @Sendable () -> Bool
) -> StudyMaterialRepositoryProtocol

enum FixtureSettingsEntitlementArgumentError: Error, Equatable {
    case duplicateSelector
    case missingValue
    case unsupportedValue(String)
}

enum FixtureSettingsEntitlementResolver {
    static func resolve(
        arguments: [String],
        scenario: FixtureAccountScenario
    ) throws -> WaniKaniEntitlementSourceState? {
        let selector = "-FixtureSettingsEntitlement"
        let selectorIndices = arguments.indices.filter { arguments[$0] == selector }
        guard selectorIndices.count <= 1 else {
            throw FixtureSettingsEntitlementArgumentError.duplicateSelector
        }

        guard let selectorIndex = selectorIndices.first else {
            return (scenario == .newUser || scenario == .newUserFirstLessons)
                ? current(isActive: true, kind: .free, maxLevelGranted: 3)
                : current(isActive: true, kind: .recurring, maxLevelGranted: 60)
        }
        guard arguments.indices.contains(selectorIndex + 1),
              !arguments[selectorIndex + 1].hasPrefix("-") else {
            throw FixtureSettingsEntitlementArgumentError.missingValue
        }

        switch arguments[selectorIndex + 1] {
        case "free":
            return current(isActive: true, kind: .free, maxLevelGranted: 3)
        case "premium":
            return current(isActive: true, kind: .recurring, maxLevelGranted: 60)
        case "stale":
            return .stale
        case "unavailable":
            return .unavailable
        case "absent":
            return nil
        case let value:
            throw FixtureSettingsEntitlementArgumentError.unsupportedValue(value)
        }
    }

    private static func current(
        isActive: Bool,
        kind: WaniKaniEntitlementKind,
        maxLevelGranted: Int
    ) -> WaniKaniEntitlementSourceState {
        .current(WaniKaniEntitlementSnapshot(
            isActive: isActive,
            kind: kind,
            maxLevelGranted: maxLevelGranted
        ))
    }
}

private actor PreferencesSettingsPersistence: SettingsPersistenceProtocol {
    private let preferencesManager = PreferencesManager()

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        do {
            return try preferencesManager.loadStudySettingsSnapshot()
        } catch is StudySettingsCompatibilityError {
            throw SettingsPersistenceFailure.unsupportedFormat
        } catch {
            throw SettingsPersistenceFailure.storageUnavailable
        }
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws {
        do {
            try preferencesManager.saveStudySettingsSnapshot(settings)
        } catch is StudySettingsCompatibilityError {
            throw SettingsPersistenceFailure.unsupportedFormat
        } catch {
            throw SettingsPersistenceFailure.storageUnavailable
        }
    }
}

@MainActor
final class UserDefaultsSubjectNavigationRestorationStore:
    SubjectNavigationRestorationStore {
    private let defaults: UserDefaults
    private let keyPrefix: String
    private let registryKey: String?

    init(defaults: UserDefaults, keyPrefix: String, registryKey: String? = nil) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.registryKey = registryKey
    }

    func load(accountScope: String) -> Data? {
        defaults.data(forKey: storageKey(accountScope: accountScope))
    }

    func save(_ data: Data, accountScope: String) {
        let key = storageKey(accountScope: accountScope)
        defaults.set(data, forKey: key)
        guard let registryKey else { return }
        var keys = Set(defaults.stringArray(forKey: registryKey) ?? [])
        keys.insert(key)
        defaults.set(keys.sorted(), forKey: registryKey)
    }

    func clear(accountScope: String) {
        let key = storageKey(accountScope: accountScope)
        defaults.removeObject(forKey: key)
        guard let registryKey else { return }
        var keys = Set(defaults.stringArray(forKey: registryKey) ?? [])
        keys.remove(key)
        defaults.set(keys.sorted(), forKey: registryKey)
    }

    private func storageKey(accountScope: String) -> String {
        let digest = SHA256.hash(data: Data(accountScope.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return "\(keyPrefix).\(digest)"
    }
}

@MainActor
final class UserDefaultsSubjectSearchRecoveryStore {
    private static let maximumSnapshotByteCount = 65_536

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> SubjectSearchRecoverySnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        guard data.count <= Self.maximumSnapshotByteCount,
              let snapshot = try? JSONDecoder().decode(
                  SubjectSearchRecoverySnapshot.self,
                  from: data
              ) else {
            defaults.removeObject(forKey: key)
            return nil
        }
        return snapshot
    }

    func save(_ snapshot: SubjectSearchRecoverySnapshot?) {
        guard let snapshot else {
            defaults.removeObject(forKey: key)
            return
        }
        guard let data = try? JSONEncoder().encode(snapshot),
              data.count <= Self.maximumSnapshotByteCount else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}

private struct LessonContentReplayPositionSnapshot: Codable, Equatable, Sendable {
    let orderedSubjectIDs: [Int]
    let currentSubjectID: Int
}

@MainActor
final class UserDefaultsLessonContentReplayPositionStore {
    private static let maximumSnapshotByteCount = 16_384

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func load(orderedSubjectIDs: [Int]) -> Int? {
        guard let data = defaults.data(forKey: key) else { return nil }
        guard data.count <= Self.maximumSnapshotByteCount,
              let snapshot = try? JSONDecoder().decode(
                  LessonContentReplayPositionSnapshot.self,
                  from: data
              ),
              snapshot.orderedSubjectIDs == orderedSubjectIDs,
              orderedSubjectIDs.contains(snapshot.currentSubjectID) else {
            defaults.removeObject(forKey: key)
            return nil
        }
        return snapshot.currentSubjectID
    }

    func save(subjectID: Int?, orderedSubjectIDs: [Int]) {
        guard let subjectID else {
            defaults.removeObject(forKey: key)
            return
        }
        guard !orderedSubjectIDs.isEmpty,
              orderedSubjectIDs.allSatisfy({ $0 > 0 }),
              Set(orderedSubjectIDs).count == orderedSubjectIDs.count,
              orderedSubjectIDs.contains(subjectID) else {
            defaults.removeObject(forKey: key)
            return
        }
        let snapshot = LessonContentReplayPositionSnapshot(
            orderedSubjectIDs: orderedSubjectIDs,
            currentSubjectID: subjectID
        )
        guard let data = try? JSONEncoder().encode(snapshot),
              data.count <= Self.maximumSnapshotByteCount else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}

/// Owns exact local navigation files and revocable access, never credentials or transport.
@MainActor
final class CommunityNavigationStorageOwner {
    enum StorageFailure: Error { case unavailable }
    nonisolated let directoryURL: URL?
    nonisolated private let trustedRootURL: URL?
    nonisolated private let failFirstSave: Bool
    private var issuedStores: [LeasedStore] = []
    private var permitsNewStores = true
#if DEBUG
    private(set) var preparationFailureDiagnostic: String?
    private var invalidAncestorDiagnostic: String?
#endif

    nonisolated init(directoryURL: URL?, trustedRootURL: URL? = nil, failFirstSave: Bool = false) {
        self.directoryURL = directoryURL
        // The platform supplies this anchor, not a persisted account value.
        // Temporary/injected directories outside it retain the strict root walk.
        let support = FileManager().urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.resolvingSymlinksInPath()
        self.trustedRootURL = trustedRootURL ?? support.flatMap { root in
            guard let directoryURL, Self.isDescendant(directoryURL, of: root) else { return nil }
            return root
        }
        self.failFirstSave = failFirstSave
    }

    nonisolated private static func isDescendant(_ url: URL, of root: URL) -> Bool {
        guard url.isFileURL, root.isFileURL else { return false }
        let components = url.standardizedFileURL.pathComponents
        let rootComponents = root.standardizedFileURL.pathComponents
        return components.count > rootComponents.count && components.starts(with: rootComponents)
    }

    nonisolated static func directory(fixtureRunID: String? = nil, testScope: String? = nil) -> URL? {
        guard let suppliedSupport = FileManager().urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        // iOS may return /var, which is a platform-owned alias of /private/var.
        // Canonicalize that trusted base before adding our controlled namespace.
        let support = suppliedSupport.resolvingSymlinksInPath()
        if let fixtureRunID {
            return support.appendingPathComponent("WaniKaniFixtureCommunityNavigation", isDirectory: true)
                .appendingPathComponent(digest(fixtureRunID), isDirectory: true)
        }
        let production = support.appendingPathComponent("WaniKaniCommunityNavigation", isDirectory: true)
        return testScope.map { production.appendingPathComponent(digest($0), isDirectory: true) }
            ?? production.appendingPathComponent("accounts-v1", isDirectory: true)
    }

    nonisolated private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func store(scope: String?) -> any CommunityNavigationStateStoreProtocol {
        guard permitsNewStores, let scope, !scope.isEmpty, let directoryURL else { return UnavailableStore() }
        do { try prepareDirectory(directoryURL) }
        catch { return UnavailableStore() }
        let store = LeasedStore(
            raw: AtomicFileCommunityNavigationStateStore(
                fileURL: directoryURL.appendingPathComponent(Self.digest(scope) + ".json")
            ),
            failsNextSave: failFirstSave && issuedStores.isEmpty
        )
        issuedStores.append(store)
        return store
    }

    /// Revocation precedes every deletion attempt, including a failed attempt.
    /// Only this owner can remove files after a view model's lease is revoked.
    func clear() throws {
        revoke()
        guard let directoryURL else { throw StorageFailure.unavailable }
        let manager = FileManager()
        do {
            try verifyExistingAncestors(directoryURL)
            let entries: [URL]
            do {
                entries = try manager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil)
            } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
                permitsNewStores = true
                return
            }
            // The namespace is dedicated. Unknown objects are never deletion instructions.
            guard entries.allSatisfy({ url in
                url.lastPathComponent.range(of: "^[a-f0-9]{64}\\.json$", options: .regularExpression) != nil
                    && (try? manager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeRegular
            }) else { throw StorageFailure.unavailable }
            for url in entries {
                guard AtomicFileCommunityNavigationStateStore(fileURL: url).removeData() else {
                    throw StorageFailure.unavailable
                }
            }
            permitsNewStores = true
        } catch { throw StorageFailure.unavailable }
    }

    func revoke() {
        permitsNewStores = false
        issuedStores.forEach { $0.isCurrent = false }
        issuedStores.removeAll()
    }

    private func prepareDirectory(_ url: URL) throws {
        var stage = "verify-before-create"
#if DEBUG
        invalidAncestorDiagnostic = nil
#endif
        do {
            try verifyExistingAncestors(url)
            stage = "create-directory"
            try FileManager().createDirectory(at: url, withIntermediateDirectories: true)
            stage = "verify-after-create"
            try verifyExistingAncestors(url)
#if DEBUG
            preparationFailureDiagnostic = nil
#endif
        } catch {
#if DEBUG
            let cocoa = error as NSError
            // Keep diagnostics useful to hosted tests without recording account paths.
            preparationFailureDiagnostic = "\(stage): \(cocoa.domain) code \(cocoa.code)"
                + (invalidAncestorDiagnostic.map { "; \($0)" } ?? "")
#endif
            throw error
        }
    }

    private func verifyExistingAncestors(_ url: URL) throws {
        guard url.isFileURL else { throw StorageFailure.unavailable }
        if let trustedRootURL, !Self.isDescendant(url, of: trustedRootURL) {
            throw StorageFailure.unavailable
        }
        let manager = FileManager()
        var candidate = url.standardizedFileURL
#if DEBUG
        var ancestorDepth = 0
#endif
        while true {
            do {
                let attributes = try manager.attributesOfItem(atPath: candidate.path)
                guard attributes[.type] as? FileAttributeType == .typeDirectory else {
#if DEBUG
                    let type = (attributes[.type] as? FileAttributeType)?.rawValue ?? "unknown"
                    invalidAncestorDiagnostic = "ancestor depth \(ancestorDepth), type \(type)"
#endif
                    throw StorageFailure.unavailable
                }
            } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
                // A missing parent may be created; a symlink or other object may not be followed.
            }
            // Validate our namespace and its trusted Application Support anchor,
            // not platform-owned aliases outside the app sandbox.
            if let trustedRootURL,
               candidate == trustedRootURL.standardizedFileURL { break }
            // Foundation can produce /.. when deleting the last component of /.
            // Verify the filesystem root, then stop rather than walking above it.
            if candidate.path == "/" { break }
            let parent = candidate.deletingLastPathComponent()
            if parent.path == candidate.path { break }
            candidate = parent
#if DEBUG
            ancestorDepth += 1
#endif
        }
    }

    private final class LeasedStore: CommunityNavigationStateStoreProtocol {
        var isCurrent = true
        private let raw: AtomicFileCommunityNavigationStateStore
        private var failsNextSave: Bool
        var isDurable: Bool { isCurrent }
        init(raw: AtomicFileCommunityNavigationStateStore, failsNextSave: Bool) {
            self.raw = raw
            self.failsNextSave = failsNextSave
        }
        func loadData() -> Data? { isCurrent ? raw.loadData() : Data() }
        func saveData(_ data: Data) -> Bool {
            guard isCurrent else { return false }
            if failsNextSave {
                failsNextSave = false
                return false
            }
            return raw.saveData(data)
        }
        func removeData() -> Bool { isCurrent && raw.removeData() }
    }

    private final class UnavailableStore: CommunityNavigationStateStoreProtocol {
        let isDurable = false
        // An unavailable store must surface preserved/unreadable state, not look empty.
        func loadData() -> Data? { Data() }
        func saveData(_: Data) -> Bool { false }
        func removeData() -> Bool { false }
    }
}

struct AppContainer: AppContainerProtocol {
    static let fixtureExtraStudySessionKey = "WaniKani.Fixture.ExtraStudy.Session.v1"
    static let fixtureForecastConfigurationKey = "WaniKani.Fixture.Dashboard.ForecastConfiguration.v1"
    static let fixtureProgressHeatMapConfigurationKey =
        "WaniKani.Fixture.Progress.HeatMapConfiguration.v1"
    static let fixtureProgressWidgetConfigurationKey =
        "WaniKani.Fixture.Progress.WidgetConfiguration.v2"
    static let fixtureProgressItemListConfigurationKey =
        "WaniKani.Fixture.Progress.ItemListConfiguration.v1"
    static let fixtureCommunityReplyDraftKey = "WaniKani.Fixture.Community.ReplyDrafts.v1"
    static let fixtureCommunityPendingMutationKey =
        "WaniKani.Fixture.Community.PendingMutations.v1"
    static let fixtureCommunityFeedRateLimitRecoveryKey =
        "WaniKani.Fixture.Community.FeedRateLimitRecovery.v1"
    static let fixtureCommunityMutationRecorderStateKey =
        "WaniKani.Fixture.Community.MutationRecorderState.v1"
    static let fixtureCommunityTopicDraftKey =
        "WaniKani.Fixture.Community.TopicDraft.v1"
    static let fixtureCommunityTopicCreationTransactionKey =
        "WaniKani.Fixture.Community.TopicCreationTransaction.v1"
    static let fixtureCommunityTopicCreationRecorderStateKey =
        "WaniKani.Fixture.Community.TopicCreationRecorder.v1"
    static let fixtureCommunityEditingDraftKey =
        "WaniKani.Fixture.Community.EditingDrafts.v1"
    static let fixtureCommunityEditingTransactionKey =
        "WaniKani.Fixture.Community.EditingTransaction.v1"
    static let fixtureCommunityEditingRecorderStateKey =
        "WaniKani.Fixture.Community.EditingRecorder.v1"
    static let fixtureCommunityAdvancedSearchStateKey =
        "WaniKani.Fixture.Community.AdvancedSearch.v1"
    static let fixtureCommunitySearchSnapshotKey =
        "WaniKani.Fixture.Community.SearchSnapshot.v1"
    static let fixtureSubjectStudyMaterialMutationKey =
        "WaniKani.Fixture.Subject.StudyMaterialMutation.v1"
    static let fixtureSubjectNavigationRestorationKey =
        "WaniKani.Fixture.Subject.Navigation.v1"
    static let fixtureSubjectSearchRecoveryKey =
        "WaniKani.Fixture.Subject.SearchRecovery.v1"
    static let fixtureLessonContentReplayPositionKey =
        "WaniKani.Fixture.Lessons.ContentReplayPosition.v1"
    private static let extraStudySessionRegistryKey = "WaniKani.Account.ExtraStudy.SessionKeys.v1"
    private static let forecastConfigurationRegistryKey =
        "WaniKani.Account.Dashboard.ForecastConfigurationKeys.v1"
    private static let progressHeatMapConfigurationRegistryKey =
        "WaniKani.Account.Progress.HeatMapConfigurationKeys.v1"
    private static let progressWidgetConfigurationRegistryKey =
        "WaniKani.Account.Progress.WidgetConfigurationKeys.v2"
    private static let progressItemListConfigurationRegistryKey =
        "WaniKani.Account.Progress.ItemListConfigurationKeys.v1"
    private static let communityReplyDraftRegistryKey =
        "WaniKani.Account.Community.ReplyDraftKeys.v1"
    private static let communityPendingMutationRegistryKey =
        "WaniKani.Account.Community.PendingMutationKeys.v1"
    private static let communityAdvancedSearchRegistryKey =
        "WaniKani.Account.Community.AdvancedSearchKeys.v1"
    private static let communityFeedRateLimitRecoveryRegistryKey =
        "WaniKani.Account.Community.FeedRateLimitRecoveryKeys.v1"
    private static let communityFeedRateLimitRecoveryPrefix =
        "WaniKani.Account.Community.FeedRateLimitRecovery.v1"
    private static let communityFeedRateLimitRecoveryAuthorityKey =
        "WaniKani.Account.Community.FeedRateLimitRecoveryAuthority.v1"
    private static let subjectStudyMaterialMutationRegistryKey =
        "WaniKani.Account.Subject.StudyMaterialMutationKeys.v1"
    private static let subjectNavigationRestorationRegistryKey =
        "WaniKani.Account.Subject.NavigationKeys.v1"
    private static let subjectSearchRecoveryRegistryKey =
        "WaniKani.Account.Subject.SearchRecoveryKeys.v1"
    private static let lessonContentReplayPositionRegistryKey =
        "WaniKani.Account.Lessons.ContentReplayPositionKeys.v1"
    private static let settingsSyncAttemptRegistryKey =
        "WaniKani.Account.Settings.SyncAttemptKeys.v1"

    let routeCatalog: [AppRouteDescriptor]
    let runtimeDependencyMode = RuntimeDependencyMode.production
    let studyReminders: AppStudyReminders?
    private let injectedProgressRepository: ProgressRepositoryProtocol?
    private let injectedCommunityReadClient: (any DiscourseReadAPIClientProtocol)?
    private let injectedCommunitySessionStore: (any CommunityAuthSessionStore)?
    private let injectedOfflineReferenceAuthority: OfflineReferenceAuthority?
    private let apiTokenProvider: @MainActor @Sendable () -> String?
    private let accountValidity: @MainActor @Sendable () -> @MainActor @Sendable () -> Bool
    private let accountDefaultsSuiteName: String?
    private let injectedStudyMaterialRepositoryFactory:
        AccountGenerationStudyMaterialRepositoryFactory?
    private let subjectStudyMaterialMutationStores: SubjectStudyMaterialMutationStoreRegistry
    private let lessonAssignmentStartCoordinator: LessonAssignmentStartCoordinator
    private let communityNavigationStorage: CommunityNavigationStorageOwner

    init(
        progressRepository: ProgressRepositoryProtocol? = nil,
        apiTokenProvider: @escaping @MainActor @Sendable () -> String? = { nil },
        accountValidity: @escaping @MainActor @Sendable () -> @MainActor @Sendable () -> Bool = { { false } },
        accountDefaultsSuiteName: String? = nil,
        studyMaterialRepositoryFactory:
            AccountGenerationStudyMaterialRepositoryFactory? = nil,
        communityReadClient: (any DiscourseReadAPIClientProtocol)? = nil,
        communitySessionStore: (any CommunityAuthSessionStore)? = nil,
        offlineReferenceAuthority: OfflineReferenceAuthority? = nil,
        studyReminders: AppStudyReminders? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.appContainer)
        self.routeCatalog = AppRouteCatalog.all
        self.injectedProgressRepository = progressRepository
        self.injectedCommunityReadClient = communityReadClient
        self.injectedCommunitySessionStore = communitySessionStore
        self.studyReminders = studyReminders
        self.injectedOfflineReferenceAuthority = offlineReferenceAuthority
        self.apiTokenProvider = apiTokenProvider
        self.accountValidity = accountValidity
        self.accountDefaultsSuiteName = accountDefaultsSuiteName
        self.injectedStudyMaterialRepositoryFactory = studyMaterialRepositoryFactory
        self.subjectStudyMaterialMutationStores = SubjectStudyMaterialMutationStoreRegistry()
        self.lessonAssignmentStartCoordinator = LessonAssignmentStartCoordinator()
        self.communityNavigationStorage = CommunityNavigationStorageOwner(
            directoryURL: CommunityNavigationStorageOwner.directory(testScope: accountDefaultsSuiteName)
        )
    }

    @MainActor
    func makeDashboardViewModel() -> DashboardHomeViewModel {
        let extraStudySessionStore = makeAccountScopedExtraStudySessionStore()
        let model = DashboardHomeViewModel(
            repository: dashboardRepository,
            lessonRepository: lessonSessionRepository,
            extraStudyRepository: extraStudyRepository,
            notificationScheduler: studyReminders?.makeScheduler(),
            forecastConfigurationStore: makeAccountScopedForecastConfigurationStore()
                ?? InMemoryDashboardForecastConfigurationStore(),
            savedExtraStudySessionProvider: {
                extraStudySessionStore?.loadSession()?.savedSessionProjection
            }
        )
        studyReminders?.registerDashboard(model)
        return model
    }

    @MainActor
    func makeReviewsViewModel(
        effectLifecycle: ReviewSessionEffectLifecycle
    ) -> ReviewSessionViewModel {
        let model = ReviewSessionViewModel(
            reviewSessionRepository: reviewSessionRepository,
            subjectDetailRepository: subjectDetailRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            settingsRepository: settingsRepository,
            effectLifecycle: effectLifecycle
        )
        studyReminders?.observeConfirmedStudy(in: model)
        return model
    }

    @MainActor
    func makeLessonsViewModel() -> LessonSessionViewModel {
        let model = LessonSessionViewModel(
            repository: lessonSessionRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        studyReminders?.observeConfirmedStudy(in: model)
        return model
    }

    @MainActor
    func makeLessonContentReplayViewModel(
        request: LessonContentReplayRequest
    ) -> LessonSessionViewModel {
        LessonSessionViewModel(
            repository: lessonSessionRepository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: request
        )
    }

    @MainActor
    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int? {
        makeAccountScopedLessonContentReplayPositionStore()?.load(
            orderedSubjectIDs: orderedSubjectIDs
        )
    }

    @MainActor
    func saveLessonContentReplayPosition(
        subjectID: Int?,
        orderedSubjectIDs: [Int]
    ) {
        makeAccountScopedLessonContentReplayPositionStore()?.save(
            subjectID: subjectID,
            orderedSubjectIDs: orderedSubjectIDs
        )
    }

    @MainActor
    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel {
        SubjectCatalogViewModel(repository: subjectBrowserRepository)
    }

    @MainActor
    func makeSubjectSearchViewModel() -> SubjectSearchViewModel {
        let recoveryStore = makeAccountScopedSubjectSearchRecoveryStore()
        return SubjectSearchViewModel(
            repository: subjectBrowserRepository,
            recoverySnapshot: recoveryStore?.load(),
            recoveryDidChange: { snapshot in
                recoveryStore?.save(snapshot)
            }
        )
    }

    @MainActor
    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel {
        let mutationGeneration = subjectStudyMaterialMutationStores.currentGeneration()
        let materialRepository = StudyMaterialRepository(
            api: api,
            persistenceManager: persistenceManager,
            shouldPersistMutationResult: {
                (try? mutationGeneration.requireCurrent()) != nil
            }
        )
        let mutationGateway = RepositorySubjectStudyMaterialMutationGateway(
            repository: materialRepository,
            generation: mutationGeneration
        )
        return SubjectDetailViewModel(
            subjectID: subjectID,
            repository: subjectDetailRepository,
            catalogRepository: subjectBrowserRepository,
            relationsRepository: subjectRelationsRepository,
            studyMaterialRepository: materialRepository,
            progressRepository: subjectProgressRepository,
            statisticsRepository: subjectStatisticsRepository,
            studyMaterialMutationWriter: mutationGateway,
            studyMaterialMutationStore:
                makeAccountScopedSubjectStudyMaterialMutationStore(subjectID: subjectID)
                    ?? InMemorySubjectStudyMaterialMutationStore(),
            studyMaterialMutationReconciler: mutationGateway,
            studyMaterialSaveCoordinator: mutationGeneration.saveCoordinator(subjectID: subjectID)
        )
    }

    @MainActor
    private var apiToken: String {
        apiTokenProvider() ?? ""
    }

    @MainActor
    private var api: WaniKaniAPI {
        WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: apiToken)
    }

    @MainActor
    private var persistenceManager: PersistenceManager {
        PersistenceManager.shared
    }

    @MainActor
    private var summaryRepository: SummaryRepositoryProtocol {
        SummaryRepository(api: api)
    }

    @MainActor
    private var assignmentRepository: AssignmentRepositoryProtocol {
        AssignmentRepository(persistenceManager: persistenceManager)
    }

    @MainActor
    private var subjectRepository: SubjectRepositoryProtocol {
        SubjectRepository(
            persistenceManager: persistenceManager,
            api: api,
            isCurrentAccount: accountValidity()
        )
    }

    @MainActor
    private var reviewRepository: ReviewRepositoryProtocol {
        ReviewRepository(api: api)
    }

    @MainActor
    private var dashboardRepository: DashboardRepositoryProtocol {
        DashboardRepository(
            summaryRepository: summaryRepository,
            persistenceManager: persistenceManager
        )
    }

    @MainActor
    private var reviewSessionRepository: ReviewSessionRepositoryProtocol {
        ReviewSessionRepository(
            assignmentRepository: assignmentRepository,
            reviewRepository: reviewRepository,
            persistenceManager: persistenceManager,
            isCurrentAccount: accountValidity()
        )
    }

    @MainActor
    private var lessonSessionRepository: LessonSessionRepositoryProtocol {
        LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: api,
            preferencesManager: PreferencesManager(),
            assignmentStartCoordinator: lessonAssignmentStartCoordinator,
            assignmentStartAccountScope: subjectNavigationAccountScope() ?? "signed-out"
        )
    }

    @MainActor
    private var subjectDetailRepository: SubjectDetailRepositoryProtocol {
        SubjectDetailRepository(subjectRepository: subjectRepository)
    }

    @MainActor
    private var subjectRelationsRepository: SubjectRelationsRepositoryProtocol {
        SubjectRelationsRepository(subjectRepository: subjectRepository)
    }

    @MainActor
    private var subjectProgressRepository: SubjectProgressRepositoryProtocol {
        SubjectProgressRepository(persistenceManager: persistenceManager)
    }

    @MainActor
    private var subjectStatisticsRepository: SubjectStatisticsRepositoryProtocol {
        SubjectStatisticsRepository(api: api)
    }

    @MainActor
    private var subjectBrowserRepository: SubjectBrowserRepository {
        SubjectBrowserRepository(persistenceManager: persistenceManager, api: api, isCurrentAccount: accountValidity())
    }

    @MainActor
    private var studyMaterialRepository: StudyMaterialRepositoryProtocol {
        if let injectedStudyMaterialRepositoryFactory {
            return injectedStudyMaterialRepositoryFactory(
                makeAccountGenerationStudyMaterialPersistenceGuard()
            )
        }
        return makeAccountGenerationSafeStudyMaterialRepository(
            api: api,
            persistenceManager: persistenceManager
        )
    }

    @MainActor
    func makeAccountGenerationSafeStudyMaterialRepository(
        api: WaniKaniAPI,
        persistenceManager: PersistenceManager
    ) -> StudyMaterialRepository {
        return StudyMaterialRepository(
            api: api,
            persistenceManager: persistenceManager,
            shouldPersistMutationResult:
                makeAccountGenerationStudyMaterialPersistenceGuard()
        )
    }

    @MainActor
    private func makeAccountGenerationStudyMaterialPersistenceGuard()
        -> @MainActor @Sendable () -> Bool {
        let mutationGeneration = subjectStudyMaterialMutationStores.currentGeneration()
        return {
            (try? mutationGeneration.requireCurrent()) != nil
        }
    }

    @MainActor
    private var progressRepository: ProgressRepositoryProtocol {
        if let injectedProgressRepository {
            return injectedProgressRepository
        }
        return ProgressRepository(
            api: api,
            persistenceManager: persistenceManager,
            preferencesManager: PreferencesManager()
        )
    }

    @MainActor
    private var settingsRepository: SettingsRepositoryProtocol {
        SettingsRepository(preferencesManager: PreferencesManager())
    }

    @MainActor
    private var extraStudyRepository: ExtraStudyRepositoryProtocol {
        ExtraStudyRepository(persistenceManager: persistenceManager)
    }

    @MainActor
    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel {
        ProgressOverviewViewModel(
            repository: progressRepository,
            widgetConfigurationStore: makeAccountScopedProgressWidgetConfigurationStore()
                ?? InMemoryProgressWidgetConfigurationStore(),
            heatMapConfigurationStore: makeAccountScopedProgressHeatMapConfigurationStore()
                ?? InMemoryProgressHeatMapConfigurationStore(),
            itemListConfigurationStore: makeAccountScopedProgressItemListConfigurationStore()
                ?? InMemoryProgressItemListConfigurationStore()
        )
    }

    @MainActor
    func makeSettingsHubViewModel() -> SettingsHubViewModel {
        let preferences = PreferencesManager()
        let model = SettingsHubViewModel(
            persistence: PreferencesSettingsPersistence(),
            notificationManager: SystemNotificationPermissionManager(),
            entitlementSourceState: currentSettingsEntitlementSourceState(),
            syncFreshnessSourceState: SettingsSyncFreshnessAuthority.resolve(
                accountScope: subjectNavigationAccountScope(),
                cachedContinuationPolicy: makeCachedContinuationPolicy(),
                legacyLastSyncDate: preferences.lastSyncDate,
                lastAttempt: currentSettingsSyncAttempt()
            )
        )
        model.connectStudyReminders(studyReminders)
        return model
    }

    @MainActor
    func currentSettingsEntitlementSourceState()
        -> WaniKaniEntitlementSourceState? {
        SettingsEntitlementAuthority.resolve(
            hasActiveAccountScope: subjectNavigationAccountScope() != nil,
            subscription: persistenceManager.fetchUser()?.subscription,
            cachedContinuationPolicy: makeCachedContinuationPolicy()
        )
    }

    @MainActor
    func makeExtraStudyViewModel() -> ExtraStudyViewModel {
        ExtraStudyViewModel(
            repository: extraStudyRepository,
            settingsRepository: settingsRepository,
            sessionStore: makeAccountScopedExtraStudySessionStore(),
            maximumSubjectLevel: { [persistenceManager] in persistenceManager.maximumSubjectLevel }
        )
    }

    @MainActor
    func clearAccountScopedState() {
        invalidateAccountScopedWork()
        let defaults = accountDefaults
        revokeCommunityFeedRateLimitRecoveryScopes(defaults: defaults)
        for registryKey in [
            Self.extraStudySessionRegistryKey,
            Self.forecastConfigurationRegistryKey,
            Self.progressHeatMapConfigurationRegistryKey,
            Self.progressWidgetConfigurationRegistryKey,
            Self.progressItemListConfigurationRegistryKey,
            Self.communityReplyDraftRegistryKey,
            Self.communityPendingMutationRegistryKey,
            Self.communityAdvancedSearchRegistryKey,
            Self.subjectStudyMaterialMutationRegistryKey,
            Self.subjectNavigationRestorationRegistryKey,
            Self.subjectSearchRecoveryRegistryKey,
            Self.lessonContentReplayPositionRegistryKey,
            Self.settingsSyncAttemptRegistryKey
        ] {
            let keys = defaults.stringArray(forKey: registryKey) ?? []
            for key in keys {
                defaults.removeObject(forKey: key)
            }
            defaults.removeObject(forKey: registryKey)
        }
    }

    @MainActor
    func invalidateAccountScopedWork() {
        lessonAssignmentStartCoordinator.invalidateAllAccountScopes()
        subjectStudyMaterialMutationStores.invalidateAll()
    }

    @MainActor
    func clearCommunityNavigationBeforeAccountTransition() throws {
        try communityNavigationStorage.clear()
    }

    @MainActor
    func makeAccountScopedExtraStudySessionStore() -> UserDefaultsExtraStudySessionStore? {
        guard let token = apiTokenProvider(), !token.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let key = "WaniKani.Account.ExtraStudy.Session.v1.\(digest)"
        let defaults = accountDefaults
        var registeredKeys = Set(
            defaults.stringArray(forKey: Self.extraStudySessionRegistryKey) ?? []
        )
        registeredKeys.formUnion(UserDefaultsExtraStudySessionStore.accountScopedKeys(for: key))
        defaults.set(registeredKeys.sorted(), forKey: Self.extraStudySessionRegistryKey)
        return UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
    }

    @MainActor
    func makeAccountScopedForecastConfigurationStore()
        -> UserDefaultsDashboardForecastConfigurationStore? {
        guard let token = apiTokenProvider(), !token.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let key = "WaniKani.Account.Dashboard.ForecastConfiguration.v1.\(digest)"
        let defaults = accountDefaults
        var registeredKeys = Set(
            defaults.stringArray(forKey: Self.forecastConfigurationRegistryKey) ?? []
        )
        registeredKeys.insert(key)
        defaults.set(registeredKeys.sorted(), forKey: Self.forecastConfigurationRegistryKey)
        return UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
    }

    @MainActor
    func makeAccountScopedProgressHeatMapConfigurationStore()
        -> UserDefaultsProgressHeatMapConfigurationStore? {
        guard let token = apiTokenProvider(), !token.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let key = "WaniKani.Account.Progress.HeatMapConfiguration.v1.\(digest)"
        let defaults = accountDefaults
        var registeredKeys = Set(
            defaults.stringArray(forKey: Self.progressHeatMapConfigurationRegistryKey) ?? []
        )
        registeredKeys.insert(key)
        defaults.set(
            registeredKeys.sorted(),
            forKey: Self.progressHeatMapConfigurationRegistryKey
        )
        return UserDefaultsProgressHeatMapConfigurationStore(defaults: defaults, key: key)
    }

    @MainActor
    func makeAccountScopedProgressItemListConfigurationStore()
        -> UserDefaultsProgressItemListConfigurationStore? {
        guard let key = accountScopedKey(
            prefix: "WaniKani.Account.Progress.ItemListConfiguration.v1"
        ) else { return nil }
        registerAccountScopedKey(
            key,
            registryKey: Self.progressItemListConfigurationRegistryKey
        )
        return UserDefaultsProgressItemListConfigurationStore(
            defaults: accountDefaults,
            key: key
        )
    }

    @MainActor
    func makeAccountScopedProgressWidgetConfigurationStore()
        -> UserDefaultsProgressWidgetConfigurationStore? {
        guard let key = accountScopedKey(
            prefix: "WaniKani.Account.Progress.WidgetConfiguration.v2"
        ) else { return nil }
        registerAccountScopedKey(
            key,
            registryKey: Self.progressWidgetConfigurationRegistryKey
        )
        return UserDefaultsProgressWidgetConfigurationStore(
            defaults: accountDefaults,
            key: key
        )
    }

    @MainActor
    func makeAccountScopedCommunityReplyDraftStore() -> UserDefaultsCommunityReplyDraftStore? {
        guard let key = accountScopedKey(prefix: "WaniKani.Account.Community.ReplyDrafts.v1")
        else { return nil }
        registerAccountScopedKey(key, registryKey: Self.communityReplyDraftRegistryKey)
        return UserDefaultsCommunityReplyDraftStore(defaults: accountDefaults, key: key)
    }

    @MainActor
    func makeAccountScopedCommunityPendingMutationStore()
        -> UserDefaultsCommunityPendingMutationStore? {
        guard let key = accountScopedKey(prefix: "WaniKani.Account.Community.PendingMutations.v1")
        else { return nil }
        registerAccountScopedKey(key, registryKey: Self.communityPendingMutationRegistryKey)
        return UserDefaultsCommunityPendingMutationStore(defaults: accountDefaults, key: key)
    }

    @MainActor
    func makeAccountScopedCommunityAdvancedSearchStateStore()
        -> UserDefaultsCommunityAdvancedSearchStateStore? {
        guard let key = accountScopedKey(
            prefix: "WaniKani.Account.Community.AdvancedSearch.v1"
        ) else { return nil }
        registerAccountScopedKey(key, registryKey: Self.communityAdvancedSearchRegistryKey)
        return UserDefaultsCommunityAdvancedSearchStateStore(defaults: accountDefaults, key: key)
    }

    @MainActor
    func makeAccountScopedCommunityFeedRateLimitRecoveryStore()
        -> UserDefaultsCommunityFeedRateLimitRecoveryStore? {
        guard let accountScope = subjectNavigationAccountScope() else { return nil }
        return makeCommunityFeedRateLimitRecoveryComposition(account: accountScope)?.store
    }

    @MainActor
    private func makeCommunityFeedRateLimitRecoveryComposition(
        account: String
    ) -> (
        scope: CommunityPaginationRecoveryScope,
        store: UserDefaultsCommunityFeedRateLimitRecoveryStore
    )? {
        guard !account.isEmpty else { return nil }
        let key = "\(Self.communityFeedRateLimitRecoveryPrefix).\(account)"
        registerAccountScopedKey(
            key,
            registryKey: Self.communityFeedRateLimitRecoveryRegistryKey
        )
        let authority = CommunityFeedRateLimitRecoveryScopeAuthority(
            defaults: accountDefaults,
            key: Self.communityFeedRateLimitRecoveryAuthorityKey
        )
        guard let scope = authority.currentScope(account: account) else { return nil }
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: accountDefaults,
            key: key,
            scopeAuthority: authority
        )
        return (scope, store)
    }

    @MainActor
    func makeAccountScopedSubjectStudyMaterialMutationStore(subjectID: Int)
        -> UserDefaultsSubjectStudyMaterialMutationStore? {
        guard subjectID > 0,
              let accountKey = accountScopedKey(
                prefix: "WaniKani.Account.Subject.StudyMaterialMutation.v1"
              ) else {
            return nil
        }
        let key = "\(accountKey).subject.\(subjectID)"
        registerAccountScopedKey(
            key,
            registryKey: Self.subjectStudyMaterialMutationRegistryKey
        )
        return subjectStudyMaterialMutationStores.store(defaults: accountDefaults, key: key)
    }

    @MainActor
    func makeSubjectNavigationRestorationCoordinator()
        -> SubjectNavigationRestorationCoordinator {
        SubjectNavigationRestorationCoordinator(
            store: UserDefaultsSubjectNavigationRestorationStore(
                defaults: accountDefaults,
                keyPrefix: "WaniKani.Account.Subject.Navigation.v1",
                registryKey: Self.subjectNavigationRestorationRegistryKey
            )
        )
    }

    @MainActor
    private func makeAccountScopedSubjectSearchRecoveryStore()
        -> UserDefaultsSubjectSearchRecoveryStore? {
        guard let key = accountScopedKey(
            prefix: "WaniKani.Account.Subject.SearchRecovery.v1"
        ) else { return nil }
        registerAccountScopedKey(
            key,
            registryKey: Self.subjectSearchRecoveryRegistryKey
        )
        return UserDefaultsSubjectSearchRecoveryStore(
            defaults: accountDefaults,
            key: key
        )
    }

    @MainActor
    private func makeAccountScopedLessonContentReplayPositionStore()
        -> UserDefaultsLessonContentReplayPositionStore? {
        guard let key = accountScopedKey(
            prefix: "WaniKani.Account.Lessons.ContentReplayPosition.v1"
        ) else { return nil }
        registerAccountScopedKey(
            key,
            registryKey: Self.lessonContentReplayPositionRegistryKey
        )
        return UserDefaultsLessonContentReplayPositionStore(
            defaults: accountDefaults,
            key: key
        )
    }

    @MainActor
    func subjectNavigationAccountScope() -> String? {
        guard let token = apiTokenProvider(), !token.isEmpty else { return nil }
        return SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    @MainActor
    func makeCachedContinuationPolicy() -> CachedContinuationPolicy {
        let accountScope = subjectNavigationAccountScope()
        let authority = injectedOfflineReferenceAuthority ?? (try? OfflineReferenceStore.production())?.authority
        guard let accountScope, let authority else { return .accessUnverified }
        do {
            try authority.validateLegacyPreviewAdmission(credentialScope: accountScope, at: Date())
        } catch { return .verificationRequired(reason: OfflineReferenceBrowserFailure(error).message) }
        let manifestStore = PreferencesCachedAccountManifestStore(
            preferences: PreferencesManager()
        )
        let inspection: Result<CachedAccountInspection, CachedAccountInspectionFailure>
        do {
            inspection = .success(try cachedAccountInspection())
        } catch {
            inspection = .failure(.unreadable)
        }
        return CachedContinuationEvaluator().evaluate(
            currentAccountScope: accountScope,
            manifestData: manifestStore.data,
            inspection: inspection,
            referenceDate: Date()
        )
    }

    @MainActor
    func recordSuccessfulCacheManifest(accountScope: String) throws {
        let inspection = try cachedAccountInspection(includeDisplaySubjects: true)
        let preferences = PreferencesManager()
        guard !accountScope.isEmpty,
              !inspection.subjects.isEmpty,
              let successfulSyncAt = preferences.lastSyncDate else {
            throw CachedAccountInspectionFailure.unreadable
        }
        let manifest = CachedAccountManifest(
            accountScope: accountScope,
            userIdentityHash: inspection.userIdentityHash,
            successfulSyncAt: successfulSyncAt,
            displaySnapshot: CachedAccountManifestDisplaySnapshot(
                currentLevel: inspection.currentLevel,
                subjectCount: inspection.subjectCount,
                assignmentCount: inspection.assignmentCount,
                subjects: inspection.subjects
                    .sorted { $0.id < $1.id }
                    .prefix(20)
                    .map { CachedSubjectDisplay(subject: $0) }
            )
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        PreferencesCachedAccountManifestStore(preferences: preferences).data = try encoder.encode(
            manifest
        )
        makeSettingsSyncAttemptStore(accountScope: accountScope)?.clear()
    }

    @MainActor
    func recordFailedSyncAttempt(
        accountScope: String,
        failure: RootBootstrapFailure,
        attemptedAt: Date = Date()
    ) {
        guard let store = makeSettingsSyncAttemptStore(accountScope: accountScope) else { return }
        store.save(SettingsSyncAttemptRecord(
            accountScope: accountScope,
            failure: SettingsSyncAttemptRecord.Failure(failure),
            attemptedAt: attemptedAt
        ))
    }

    @MainActor
    func currentSettingsSyncAttempt() -> SettingsSyncAttemptRecord? {
        guard let accountScope = subjectNavigationAccountScope(),
              let store = makeSettingsSyncAttemptStore(accountScope: accountScope) else {
            return nil
        }
        return store.load(accountScope: accountScope)
    }

    @MainActor
    private func cachedAccountInspection(includeDisplaySubjects: Bool = false) throws -> CachedAccountInspection {
        let persisted = try persistenceManager.inspectCachedAccount(includeDisplaySubjects: includeDisplaySubjects)
        guard persisted.userIDs.count == 1,
              persisted.currentLevels.count == 1,
              let userID = persisted.userIDs.first,
              let currentLevel = persisted.currentLevels.first else {
            throw CachedAccountInspectionFailure.unreadable
        }
        return CachedAccountInspection(
            userIdentityHash: CachedAccountIdentityHasher.hash(userID),
            currentLevel: currentLevel,
            subjects: persisted.subjects,
            assignmentCount: persisted.assignmentCount,
            pendingMutationCount: persisted.pendingReviewCount
                + persisted.reviewMutationCount
                + accountScopedPendingMutationCount(),
            totalSubjectCount: persisted.subjectCount
        )
    }

    @MainActor
    private func accountScopedPendingMutationCount() -> Int {
        CachedAccountMutationInspection.pendingCount(in: accountDefaults)
    }

    @MainActor
    func makeSubjectNavigationCandidates() -> [SubjectNavigationCandidate] {
        persistenceManager.fetchSubjectIdentities().compactMap {
            SubjectNavigationCandidate(id: $0.id, object: $0.object, slug: $0.slug)
        }
    }

    @MainActor
    private func accountScopedKey(prefix: String) -> String? {
        guard let token = apiTokenProvider(), !token.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return "\(prefix).\(digest)"
    }

    @MainActor
    private func registerAccountScopedKey(_ key: String, registryKey: String) {
        let defaults = accountDefaults
        var registeredKeys = Set(defaults.stringArray(forKey: registryKey) ?? [])
        registeredKeys.insert(key)
        defaults.set(registeredKeys.sorted(), forKey: registryKey)
    }

    @MainActor
    private func revokeCommunityFeedRateLimitRecoveryScopes(defaults: UserDefaults) {
        let prefix = "\(Self.communityFeedRateLimitRecoveryPrefix)."
        let authority = CommunityFeedRateLimitRecoveryScopeAuthority(
            defaults: defaults,
            key: Self.communityFeedRateLimitRecoveryAuthorityKey
        )
        for archiveKey in defaults.stringArray(
            forKey: Self.communityFeedRateLimitRecoveryRegistryKey
        ) ?? [] {
            guard archiveKey.hasPrefix(prefix) else { continue }
            let account = String(archiveKey.dropFirst(prefix.count))
            guard account.count == 64,
                  account.unicodeScalars.allSatisfy({ scalar in
                    (48...57).contains(scalar.value) || (97...102).contains(scalar.value)
                  }) else { continue }
            authority.revokeCurrentScope(account: account) {
                defaults.removeObject(forKey: archiveKey)
            }
        }
        defaults.removeObject(forKey: Self.communityFeedRateLimitRecoveryRegistryKey)
    }

    @MainActor
    private func makeSettingsSyncAttemptStore(
        accountScope: String
    ) -> UserDefaultsSettingsSyncAttemptStore? {
        guard !accountScope.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(accountScope.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let key = "WaniKani.Account.Settings.SyncAttempt.v1.\(digest)"
        registerAccountScopedKey(key, registryKey: Self.settingsSyncAttemptRegistryKey)
        return UserDefaultsSettingsSyncAttemptStore(defaults: accountDefaults, key: key)
    }

    @MainActor
    private var accountDefaults: UserDefaults {
        guard let accountDefaultsSuiteName else { return .standard }
        guard let defaults = UserDefaults(suiteName: accountDefaultsSuiteName) else {
            preconditionFailure("Unable to create the account-scoped session store.")
        }
        return defaults
    }

    @MainActor
    func makeCommunityRepository() -> CommunityRepositoryProtocol {
        CommunityRepository(apiClient: injectedCommunityReadClient ?? DiscourseReadAPIClient())
    }

    @MainActor
    func makeCommunityViewModel() -> CommunityHubViewModel {
        let accountScope = subjectNavigationAccountScope()
        let feedRecovery = accountScope.flatMap {
            makeCommunityFeedRateLimitRecoveryComposition(account: $0)
        }
        return CommunityHubViewModel(
            repository: makeCommunityRepository(),
            loadsNativePreview: true,
            topicPaginationRecoveryScope: feedRecovery?.scope,
            feedRateLimitRecoveryStore: feedRecovery?.store,
            mutationAccess: .signedOut,
            replyDraftStore: makeAccountScopedCommunityReplyDraftStore(),
            pendingMutationStore: makeAccountScopedCommunityPendingMutationStore(),
            advancedSearchStateStore: makeAccountScopedCommunityAdvancedSearchStateStore(),
            topicCreationAccess: .signedOut,
            editingAccess: .signedOut,
            navigationStore: communityNavigationStorage.store(scope: accountScope),
            navigationScope: accountScope
        )
    }

    @MainActor
    func makeCommunitySessionViewModel() -> CommunitySessionViewModel {
        CommunitySessionViewModel(sessionStore: injectedCommunitySessionStore ?? DefaultCommunityAuthSessionStore())
    }

    @MainActor
    func handleCommunityAuthorizationBoundary(
        _: CommunityAuthorizationBoundaryIntent
    ) {
        // The native session UI stops at the reviewed authorization boundary until
        // a dedicated production coordinator can complete the official handoff.
    }

    @MainActor
    func handleCommunityRevocationBoundary(
        _: CommunityRevocationBoundaryIntent
    ) {
        // Full revocation remains a separately confirmed boundary. No request is
        // constructed or sent from the root container yet.
    }

    @MainActor
    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies {
        .production()
    }

    @MainActor
    func makeAudioPlaybackService() -> AudioPlaybackService {
        AudioPlaybackService(requestPolicy: .currentProcess)
    }

    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient {
        URLSessionNetworkClient()
    }
}

private final class SubjectStudyMaterialMutationStoreRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var stores: [String: UserDefaultsSubjectStudyMaterialMutationStore] = [:]
    private var generation = SubjectStudyMaterialMutationGeneration()

    func store(
        defaults: UserDefaults,
        key: String
    ) -> UserDefaultsSubjectStudyMaterialMutationStore {
        lock.lock()
        defer { lock.unlock() }
        if let store = stores[key] {
            return store
        }
        let store = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: key,
            generation: generation
        )
        stores[key] = store
        return store
    }

    func invalidateAll() {
        lock.lock()
        generation.invalidate()
        generation = SubjectStudyMaterialMutationGeneration()
        stores.removeAll()
        lock.unlock()
    }

    func currentGeneration() -> SubjectStudyMaterialMutationGeneration {
        lock.lock()
        defer { lock.unlock() }
        return generation
    }
}

#if DEBUG
struct UITestFixtureStudyProfile: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let accountKind: String
    let studyDate: Date
    let calendarIdentifier: String
    let timeZoneIdentifier: String

    init(accountKind: String, studyDate: Date) {
        schemaVersion = 1
        self.accountKind = accountKind
        self.studyDate = studyDate
        calendarIdentifier = "gregorian"
        timeZoneIdentifier = "UTC"
    }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
}

struct FixedDashboardClock: DashboardClock, SettingsSyncFreshnessClock {
    let date: Date

    func currentDate() -> Date {
        date
    }
}

struct UITestElapsedDashboardClock: DashboardClock {
    let anchor: Date
    private let wallTimeAnchor: Date

    init(anchor: Date, wallTimeAnchor: Date = Date()) {
        self.anchor = anchor
        self.wallTimeAnchor = wallTimeAnchor
    }

    func currentDate() -> Date {
        anchor.addingTimeInterval(max(0, Date().timeIntervalSince(wallTimeAnchor)))
    }
}

struct UITestDashboardRepository: DashboardRepositoryProtocol {
    let summary: Summary
    let assignments: [AssignmentSnapshot]
    let progress: DashboardProgressSnapshot
    let recoveryState: UITestDashboardRecoveryState?
    var lessonRepository: UITestLessonSessionRepository? = nil
    var reviewRepository: UITestReviewSessionRepository? = nil
    var accountProjection: UITestFixtureAccountProjectionStore? = nil
    var studyCalendar: Calendar = .current
    var assignmentSummaryStudyDate: Date? = nil

    func fetchDashboardSummary() async throws -> Summary {
        try await recoveryState?.beforeRequest()
        let account = try await accountProjection?.snapshot()
        var lessons = summary.data.lessons
        if let lessonRepository {
            let subjectIDs = await lessonRepository.availableLessonSubjectIDs()
            lessons = subjectIDs.isEmpty ? [] : [LessonSummary(
                availableAt: summary.dataUpdatedAt ?? .distantPast,
                subjectIDs: subjectIDs
            )]
        }
        if let account, let assignmentSummaryStudyDate {
            let eligible = account.assignments.filter {
                !$0.hidden && $0.startedAt != nil && $0.burnedAt == nil
                    && (1...8).contains($0.srsStage) && $0.availableAt != nil
            }
            let groups = eligible.reduce(into: [Date: [Int]]()) { groups, assignment in
                guard let date = assignment.availableAt else { return }
                groups[date, default: []].append(assignment.subjectID)
            }
                .sorted { $0.key < $1.key }
                .map { ReviewSummary(availableAt: $0.key, subjectIDs: $0.value) }
            return Summary(
                object: summary.object, url: summary.url, dataUpdatedAt: summary.dataUpdatedAt,
                data: SummaryData(
                    lessons: lessons, reviews: groups,
                    nextReviewsAt: eligible.compactMap(\.availableAt)
                        .filter { $0 > assignmentSummaryStudyDate }.min()
                )
            )
        }
        let acceptedIDs = await reviewRepository?.acceptedReviewAssignmentIDs() ?? []
        let acceptedSubjectIDs = Set(assignments.filter { acceptedIDs.contains($0.id) }
            .map(\.subjectID))
        let reviews = summary.data.reviews.compactMap { group -> ReviewSummary? in
            let subjectIDs = group.subjectIDs.filter { !acceptedSubjectIDs.contains($0) }
            return subjectIDs.isEmpty ? nil : ReviewSummary(
                availableAt: group.availableAt, subjectIDs: subjectIDs
            )
        }
        return Summary(
            object: summary.object,
            url: summary.url,
            dataUpdatedAt: summary.dataUpdatedAt,
            data: SummaryData(
                lessons: lessons,
                reviews: reviews,
                nextReviewsAt: summary.data.nextReviewsAt
            )
        )
    }

    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] {
        try await recoveryState?.beforeRequest()
        let acceptedIDs = await reviewRepository?.acceptedReviewAssignmentIDs() ?? []
        // Retain the assignment/history identity while removing accepted work
        // from current availability. Summary and Reviews use the same ledger.
        let projectedAssignments = try await accountProjection?.snapshot().assignments ?? assignments
        return projectedAssignments.map { assignment in
            guard acceptedIDs.contains(assignment.id) else { return assignment }
            return AssignmentSnapshot(
                id: assignment.id,
                subjectID: assignment.subjectID,
                subjectType: assignment.subjectType,
                srsStage: assignment.srsStage,
                availableAt: nil,
                unlockedAt: assignment.unlockedAt,
                startedAt: assignment.startedAt,
                passedAt: assignment.passedAt,
                burnedAt: assignment.burnedAt,
                hidden: assignment.hidden
            )
        }
    }

    func fetchDashboardProgress(now: Date) async throws -> DashboardProgressSnapshot {
        try await recoveryState?.beforeRequest()
        if let accountProjection {
            let account = try await accountProjection.snapshot()
            let calendar = studyCalendar
            let dailyCounts = Dictionary(grouping: account.reviews) {
                calendar.startOfDay(for: $0.createdAt)
            }.mapValues(\.count)
            return DashboardProgressSnapshot(
                currentLevel: account.currentLevel,
                currentLevelSubjects: account.subjects.filter { $0.level == account.currentLevel },
                assignments: account.assignments, dailyReviewCounts: dailyCounts,
                now: now, calendar: calendar
            )
        }
        return progress
    }
}

enum UITestDashboardFailureKind: String, Sendable {
    case offline
    case serverError
    case rateLimited

    func throwFailure() throws {
        switch self {
        case .offline:
            throw NetworkError.noConnection
        case .serverError:
            throw NetworkError.serverError(statusCode: 503)
        case .rateLimited:
            throw NetworkError.rateLimited(retryAfter: 3)
        }
    }
}

actor UITestDashboardRecoveryState {
    private let delayNanoseconds: UInt64
    private let failureKind: UITestDashboardFailureKind?
    private let failureRequestIndex: Int?
    private var requestCount = 0

    init(
        delayNanoseconds: UInt64,
        failureKind: UITestDashboardFailureKind?,
        failureRequestIndex: Int?
    ) {
        self.delayNanoseconds = delayNanoseconds
        self.failureKind = failureKind
        self.failureRequestIndex = failureRequestIndex
    }

    func beforeRequest() async throws {
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        requestCount += 1
        guard let failureRequestIndex,
              requestCount == failureRequestIndex,
              let failureKind else { return }
        try failureKind.throwFailure()
    }
}

private struct FixtureCommunitySearchSnapshotEnvelope: Codable {
    static let currentVersion = 1

    let version: Int
    let partition: String
    let source: Source
    let results: CommunitySearchResults
    let page: Int
    let hasMoreResults: Bool
    let fetchedAt: Date

    struct Source: Codable, Equatable {
        enum Kind: String, Codable {
            case simple
            case advanced
        }

        let kind: Kind
        let query: String?
        let scope: CommunitySearchScope?
        let advancedRequest: CommunityAdvancedSearchRequest?

        init?(_ source: CommunitySnapshotSource) {
            switch source {
            case .search(let query, let scope):
                guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                kind = .simple
                self.query = query
                self.scope = scope
                advancedRequest = nil
            case .advancedSearch(let request):
                guard !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                kind = .advanced
                query = nil
                scope = nil
                advancedRequest = request
            case .feed, .topic:
                return nil
            }
        }

        var snapshotSource: CommunitySnapshotSource? {
            switch kind {
            case .simple:
                guard let query, let scope, advancedRequest == nil,
                      !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return .search(query: query, scope: scope)
            case .advanced:
                guard query == nil, scope == nil, let advancedRequest,
                      !advancedRequest.query.trimmingCharacters(
                          in: .whitespacesAndNewlines
                      ).isEmpty else {
                    return nil
                }
                return .advancedSearch(advancedRequest)
            }
        }
    }

    init?(
        snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        partition: CommunitySnapshotPartition
    ) {
        guard let source = Source(snapshot.source),
              let decodedSource = source.snapshotSource,
              (1...10).contains(snapshot.value.page),
              Self.scope(for: decodedSource) == snapshot.value.results.scope,
              snapshot.fetchedAt.timeIntervalSinceReferenceDate.isFinite else {
            return nil
        }
        version = Self.currentVersion
        self.partition = partition.rawValue
        self.source = source
        results = snapshot.value.results
        page = snapshot.value.page
        hasMoreResults = snapshot.value.hasMoreResults && snapshot.value.page < 10
        fetchedAt = snapshot.fetchedAt
    }

    func snapshot(
        partition requestedPartition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunitySearchSnapshotValue>? {
        guard version == Self.currentVersion,
              partition == requestedPartition.rawValue,
              let decodedSource = source.snapshotSource,
              (1...10).contains(page),
              Self.scope(for: decodedSource) == results.scope,
              fetchedAt.timeIntervalSinceReferenceDate.isFinite else {
            return nil
        }
        return CommunitySnapshot(
            source: decodedSource,
            value: CommunitySearchSnapshotValue(
                results: results,
                page: page,
                hasMoreResults: hasMoreResults && page < 10
            ),
            fetchedAt: fetchedAt
        )
    }

    private static func scope(for source: CommunitySnapshotSource) -> CommunitySearchScope? {
        switch source {
        case .search(_, let scope): scope
        case .advancedSearch(let request): request.scope
        case .feed, .topic: nil
        }
    }
}

actor FixtureCommunitySnapshotStore: CommunitySnapshotStoreProtocol {
    private var feedSnapshots: [CommunitySnapshotPartition: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicPage>]]
    private var topicSnapshots: [CommunitySnapshotPartition: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicDetail>]] = [:]
    private let defaults: UserDefaults
    private let searchSnapshotKey: String
    private let accountPartition: CommunitySnapshotPartition

    init(
        scenario: FixtureAccountScenario,
        partition: CommunitySnapshotPartition,
        now: Date,
        defaults: UserDefaults,
        searchSnapshotKey: String
    ) {
        self.defaults = defaults
        self.searchSnapshotKey = searchSnapshotKey
        accountPartition = partition
        switch scenario {
        case .communityOffline, .communityServerError, .communityRateLimited,
             .communityMalformed:
            let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
            let topics = (1...10).map { index in
                CommunityTopic(
                    id: 80_000 + index,
                    title: "Saved fixture discussion \(index)",
                    postsCount: 12 - index
                )
            }
            let snapshot = CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: topics, continuation: nil),
                fetchedAt: now.addingTimeInterval(-3_600)
            )
            feedSnapshots = [partition: [source: snapshot]]
        default:
            feedSnapshots = [:]
        }
    }

    func feedSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunityTopicPage>? {
        feedSnapshots[partition]?[source]
    }

    func replaceFeedSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>,
        in partition: CommunitySnapshotPartition
    ) {
        feedSnapshots[partition, default: [:]][snapshot.source] = snapshot
    }

    func searchSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunitySearchSnapshotValue>? {
        guard partition == accountPartition else { return nil }
        guard let data = defaults.data(forKey: searchSnapshotKey) else { return nil }
        guard let envelope = try? JSONDecoder().decode(
                  FixtureCommunitySearchSnapshotEnvelope.self,
                  from: data
              ),
              let snapshot = envelope.snapshot(partition: partition) else {
            defaults.removeObject(forKey: searchSnapshotKey)
            return nil
        }
        return snapshot.source == source ? snapshot : nil
    }

    func replaceSearchSnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        in partition: CommunitySnapshotPartition
    ) {
        guard partition == accountPartition,
              let envelope = FixtureCommunitySearchSnapshotEnvelope(
                  snapshot: snapshot,
                  partition: partition
              ),
              let data = try? JSONEncoder().encode(envelope) else {
            defaults.removeObject(forKey: searchSnapshotKey)
            return
        }
        defaults.set(data, forKey: searchSnapshotKey)
    }

    func topicSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunityTopicDetail>? {
        topicSnapshots[partition]?[source]
    }

    func replaceTopicSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>,
        in partition: CommunitySnapshotPartition
    ) {
        topicSnapshots[partition, default: [:]][snapshot.source] = snapshot
    }

    func clear(partition: CommunitySnapshotPartition) {
        feedSnapshots[partition] = nil
        if partition == accountPartition {
            defaults.removeObject(forKey: searchSnapshotKey)
        }
        topicSnapshots[partition] = nil
    }
}

enum UITestLessonLowerContentVariant: String, Equatable, Sendable {
    case populatedLong
    case authoritativeEmpty

    static func resolve(arguments: [String]) -> Self? {
        let flag = "-FixtureLessonLowerContentVariant"
        guard let index = arguments.firstIndex(of: flag) else { return nil }
        guard arguments.indices.contains(index + 1),
              let variant = Self(rawValue: arguments[index + 1]) else {
            preconditionFailure(
                "Fixture Lesson lower-content variant must be populatedLong or authoritativeEmpty."
            )
        }
        return variant
    }
}

enum UITestLessonRelationshipState: String, Equatable, Sendable {
    case dense
    case loading
    case partial
    case serverError
    case authoritativeEmpty
}

struct UITestLessonRelationshipDirective: Equatable, Sendable {
    let family: LessonRelatedContentOwnerFamily
    let state: UITestLessonRelationshipState

    static func resolve(arguments: [String]) -> Self? {
        let familyFlag = "-FixtureLessonRelationshipFamily"
        let stateFlag = "-FixtureLessonRelationshipState"
        let familyIndex = arguments.firstIndex(of: familyFlag)
        let stateIndex = arguments.firstIndex(of: stateFlag)
        guard familyIndex != nil || stateIndex != nil else { return nil }
        guard let familyIndex,
              let stateIndex,
              arguments.indices.contains(familyIndex + 1),
              arguments.indices.contains(stateIndex + 1),
              let family = LessonRelatedContentOwnerFamily(
                rawValue: arguments[familyIndex + 1]
              ),
              let state = UITestLessonRelationshipState(
                rawValue: arguments[stateIndex + 1]
              ) else {
            preconditionFailure(
                "Fixture Lesson relationship family and state must be a valid paired directive."
            )
        }
        return Self(family: family, state: state)
    }

    var targetSubjectIDs: [Int] {
        switch family {
        case .radicalExamples:
            [201, 205, 206, 207]
        case .kanjiComponents:
            [202, 220, 221]
        case .kanjiExamples:
            [210, 102, 211, 212]
        case .vocabularyComponents:
            [204, 101]
        }
    }

    var delayIDs: Set<Int> {
        state == .loading ? Set(targetSubjectIDs) : []
    }

    var failureIDs: Set<Int> {
        state == .serverError ? Set(targetSubjectIDs) : []
    }

    var omitOnceIDs: Set<Int> {
        guard state == .partial, let omittedID = targetSubjectIDs.last else { return [] }
        return [omittedID]
    }
}

enum UITestLessonCompletionScript: String, Sendable {
    case responseLostAcceptedOnce
    case responseLostNotAcceptedOnce
    case responseLostUnknown

    static func resolve(arguments: [String]) -> Self? {
        let mappings: [(String, Self)] = [
            ("-FixtureLessonCompletionResponseLostAcceptedOnce", .responseLostAcceptedOnce),
            ("-FixtureLessonCompletionResponseLostNotAcceptedOnce", .responseLostNotAcceptedOnce),
            ("-FixtureLessonCompletionResponseLostUnknown", .responseLostUnknown)
        ]
        let matches = mappings.compactMap { arguments.contains($0.0) ? $0.1 : nil }
        precondition(
            matches.count <= 1,
            "Fixture Lesson completion accepts only one response-loss script."
        )
        precondition(
            matches.isEmpty
                || !arguments.contains("-UITestLessonCompletionFailureAssignmentID"),
            "Fixture Lesson completion accepts only one failure script."
        )
        return matches.first
    }
}

enum UITestLessonPersistenceState: String, Equatable, Sendable {
    case clean
    case writeFailsOnce
    case corrupted

    static func resolve(arguments: [String]) -> Self {
        let flag = "-FixtureLessonPersistenceState"
        let indices = arguments.indices.filter { arguments[$0] == flag }
        precondition(
            indices.count <= 1,
            "Fixture Lesson persistence accepts only one state selector."
        )
        guard let index = indices.first else { return .clean }
        guard arguments.indices.contains(index + 1),
              let state = Self(rawValue: arguments[index + 1]) else {
            preconditionFailure(
                "Fixture Lesson persistence state must be clean, writeFailsOnce, or corrupted."
            )
        }
        return state
    }
}

enum FixtureCommunityLinkPlanSelection {
    enum Error: Swift.Error, Equatable {
        case duplicateSelector
        case conflictingSelectors
    }

    static func resolve(arguments: [String]) throws -> CommunityLinkFixturePlan {
        let outcomes = "-FixtureCommunityLinkOutcomes"
        let failure = "-FixtureCommunityCopyFailure"
        let selectors = [outcomes, failure]
        guard selectors.allSatisfy({ selector in arguments.filter { $0 == selector }.count <= 1 }) else {
            throw Error.duplicateSelector
        }
        let selected = selectors.filter(arguments.contains)
        guard selected.count <= 1 else { throw Error.conflictingSelectors }
        switch selected.first {
        case outcomes: return .interactionOutcomes
        case failure: return .copyFailure
        default: return .blocked
        }
    }
}

struct UITestDashboardAppContainer:
    AppContainerProtocol,
    RootReviewFixtureLifecycleRuntimeProviding {
    let routeCatalog = AppRouteCatalog.all
    let summary: Summary
    let dashboardAssignments: [AssignmentSnapshot]
    let dashboardProgress: DashboardProgressSnapshot
    let reviewFixture: UITestReviewFixture?
    let lessonQueue: [LessonQueueItemSnapshot]
    let lessonRelatedSubjects: [SubjectSnapshot]
    let lessonContentNotices: [Int: String]
    let browserSubjects: [SubjectSnapshot]
    let subjectFixture: UITestSubjectFixture
    let progressScenario: UITestScenario
    let clock: FixedDashboardClock
    let dashboardRecoveryState: UITestDashboardRecoveryState?
    let lessonRecoveryState: UITestLessonRecoveryState?
    let lessonCompletionFailureAssignmentID: Int?
    let lessonCompletionScript: UITestLessonCompletionScript?
    let assignmentResurrectionScript: UITestAssignmentResurrectionScript?
    let lessonRelationshipDirective: UITestLessonRelationshipDirective?
    let fixtureScenario: FixtureAccountScenario
    let isolation: FixtureIsolationBoundary
    let communityMutationRecorder: CommunityFixtureMutationRecorder
    let communityTopicCreationRecorder: CommunityFixtureTopicCreationRecorder
    let communityEditingRecorder: CommunityFixtureEditingRecorder
    let communityAuthSessionRecorder: CommunityFixtureAuthSessionRecorder
    let communityAdvancedSearchRequestRecorder: CommunityFixtureAdvancedSearchRequestRecorder
    let subjectStudyMaterialMutationRuntime: UITestSubjectStudyMaterialMutationRuntime
    let fixtureRunID: String
    let fixtureArguments: [String]
    let audioVerificationSelection: FixtureAudioVerificationSelection
    let fixtureScriptSelection: FixtureScriptLaunchSelection?
    let fixtureScriptExecutor: HermeticFixtureScriptExecutor?
    let rootReviewFixtureLifecycleRuntime: RootReviewFixtureLifecycleRuntime?
    let settingsLoadGate: UITestFixtureLoadGate?
    let settingsSaveGate: UITestFixtureSettingsSaveGate?
    var studyReminders: AppStudyReminders?
    let notificationPermissionControl: FixtureNotificationPermissionControl?
    let extraStudyReadGate: UITestFixtureLoadGate?
    let communityNavigationStorage: CommunityNavigationStorageOwner
    let accountProjection: UITestFixtureAccountProjectionStore?
    var declaredAccountLevel: Int? = nil
    var studyProfile: UITestFixtureStudyProfile? = nil
    var usesCanonicalCommonNamedAccount = false
    var retainedActivityProbe: HermeticProgressRetainedActivityProbe? = nil

    // Retry deadlines use elapsed operational time, not the fixed study date.
    var reviewOperationalClock: @Sendable () -> Date = { Date() }

    var offlineStudyAvailability: OfflineStudyAvailability {
        fixtureArguments.contains("-FixtureOnlineOnly") ? .onlineOnly : .enabled
    }

    func reviewQueueAttemptCount() async -> Int {
        await reviewFixture?.startState.attemptCount ?? 0
    }

    private var fixtureStudyNow: (@Sendable () -> Date)? {
        guard let studyProfile else { return nil }
        return { studyProfile.studyDate }
    }

    private var usesCanonicalSubjectAdjacentAccount: Bool {
        guard fixtureScenario == .activeMidLevel,
              studyProfile?.accountKind == FixtureAccountScenario.activeMidLevel.rawValue,
              accountProjection != nil,
              case .read(surface: .subjectDetailAdjacent, _) = fixtureScriptSelection?.selector else {
            return false
        }
        return true
    }

    var runtimeDependencyMode: RuntimeDependencyMode {
        .fixture(runID: fixtureRunID)
    }

    private var fixtureDefaults: UserDefaults {
        guard let defaults = UserDefaults(
            suiteName: "WaniKani.Fixtures.Account.\(fixtureRunID)"
        ) else {
            preconditionFailure("Unable to create the isolated fixture account store.")
        }
        return defaults
    }

    @MainActor
    func makeSubjectNavigationRestorationCoordinator()
        -> SubjectNavigationRestorationCoordinator {
        SubjectNavigationRestorationCoordinator(
            store: UserDefaultsSubjectNavigationRestorationStore(
                defaults: fixtureDefaults,
                keyPrefix: AppContainer.fixtureSubjectNavigationRestorationKey
            )
        )
    }

    @MainActor
    func subjectNavigationAccountScope() -> String? {
        "fixture.\(fixtureRunID)"
    }

    @MainActor
    func makeCachedContinuationPolicy() -> CachedContinuationPolicy {
        let currentScope = subjectNavigationAccountScope()
        let state = FixtureCachedManifestState.resolve(arguments: fixtureArguments)
        let store = UserDefaultsCachedAccountManifestStore(defaults: fixtureDefaults)
        let fixtureUserHash = CachedAccountIdentityHasher.hash("fixture-user.\(fixtureRunID)")
        let referenceDate = Date()
        let syncDate = state == .stale
            ? referenceDate.addingTimeInterval(-2 * CachedContinuationEvaluator.staleInterval)
            : referenceDate.addingTimeInterval(-300)
        let cachedDisplaySubjects: [SubjectSnapshot] = if !browserSubjects.isEmpty {
            browserSubjects
        } else if let reviewSubject = reviewFixture?.subject {
            [reviewSubject]
        } else {
            lessonQueue.map(\.subject)
        }
        let manifest = CachedAccountManifest(
            accountScope: state == .wrongAccount ? "fixture.other-account" : currentScope ?? "",
            userIdentityHash: fixtureUserHash,
            successfulSyncAt: state == .missingTime ? nil : syncDate,
            displaySnapshot: state == .partial
                ? nil
                : CachedAccountManifestDisplaySnapshot(
                    currentLevel: declaredAccountLevel ?? cachedDisplaySubjects.map(\.level).max() ?? 1,
                    subjectCount: cachedDisplaySubjects.count,
                    assignmentCount: dashboardAssignments.count,
                    subjects: cachedDisplaySubjects.prefix(20).map {
                        CachedSubjectDisplay(subject: $0)
                    }
                )
        )
        switch state {
        case .missing:
            store.data = nil
        case .corrupt:
            store.data = Data("not-a-cache-manifest".utf8)
        default:
            store.data = try? JSONEncoder().encode(manifest)
        }

        let inspection: Result<CachedAccountInspection, CachedAccountInspectionFailure>
        if state == .unreadable {
            inspection = .failure(.unreadable)
        } else {
            inspection = .success(CachedAccountInspection(
                userIdentityHash: fixtureUserHash,
                currentLevel: declaredAccountLevel ?? browserSubjects.map(\.level).max() ?? 1,
                subjects: browserSubjects,
                assignmentCount: dashboardAssignments.count,
                pendingMutationCount: state == .pendingMutation ? 1 : 0
            ))
        }
        return CachedContinuationEvaluator().evaluate(
            currentAccountScope: currentScope,
            manifestData: store.data,
            inspection: inspection,
            referenceDate: referenceDate
        )
    }

    @MainActor
    func makeSubjectNavigationCandidates() -> [SubjectNavigationCandidate] {
        browserSubjects.compactMap {
            SubjectNavigationCandidate(id: $0.id, object: $0.object, slug: $0.slug)
        }
    }

    @MainActor
    func makeDashboardViewModel() -> DashboardHomeViewModel {
        let extraStudySessionStore = makeFixtureExtraStudySessionStore()
        let forecastStore = makeFixtureForecastStore()
        let model = DashboardHomeViewModel(
            repository: UITestDashboardRepository(
                summary: summary,
                assignments: dashboardAssignments,
                progress: dashboardProgress,
                recoveryState: dashboardRecoveryState,
                lessonRepository: makeFixtureLessonSessionRepository(),
                reviewRepository: makeFixtureReviewSessionRepository(),
                accountProjection: accountProjection,
                studyCalendar: studyProfile?.calendar ?? .current,
                assignmentSummaryStudyDate: accountProjection != nil
                    && (usesCanonicalSubjectAdjacentAccount || usesCanonicalCommonNamedAccount
                        || [FixtureAccountScenario.emptyQueues.rawValue,
                        FixtureAccountScenario.criticalItems.rawValue,
                        FixtureAccountScenario.reviewPreviewMixed.rawValue,
                        FixtureAccountScenario.newUserFirstLessons.rawValue].contains(studyProfile?.accountKind ?? ""))
                    ? clock.date : nil
            ),
            lessonRepository: makeFixtureLessonSessionRepository(),
            extraStudyRepository: makeFixtureExtraStudyRepository(),
            clock: clock,
            calendar: studyProfile?.calendar ?? .current,
            notificationScheduler: studyReminders?.makeScheduler(),
            forecastConfigurationStore: forecastStore,
            savedExtraStudySessionProvider: {
                extraStudySessionStore.loadSession()?.savedSessionProjection
            }
        )
        studyReminders?.registerDashboard(model)
        return model
    }

    @MainActor
    private func makeFixtureForecastStore() -> DashboardForecastConfigurationStoring {
        // Exercise real single-column orders without changing the fixture's saved layout.
        let includeMistakes = fixtureArguments.contains("-UITestTodayMistakesLast")
        if includeMistakes || fixtureArguments.contains("-UITestTodayForecastLast") {
            let tail: [DashboardWidgetFamily] = includeMistakes ? [.reviewForecast, .recentMistakes] : [.reviewForecast]
            let order = DashboardWidgetFamily.defaultOrder.filter { !tail.contains($0) } + tail
            return InMemoryDashboardForecastConfigurationStore(configuration: .defaults.replacing(widgetOrder: order))
        }
        let forecastStore = UserDefaultsDashboardForecastConfigurationStore(
            defaults: fixtureDefaults,
            key: AppContainer.fixtureForecastConfigurationKey
        )
        if fixtureArguments.contains("-FixtureTodayToolsCustomLayout"),
           fixtureDefaults.object(forKey: AppContainer.fixtureForecastConfigurationKey) == nil {
            let order: [DashboardWidgetFamily] = [.reviewForecast]
                + DashboardWidgetFamily.defaultOrder.filter { $0 != .reviewForecast }
            precondition(forecastStore.saveConfiguration(.defaults.replacing(
                widgetOrder: order,
                hiddenWidgetFamilies: [.extraStudy]
            )), "Unable to seed the custom Today layout fixture.")
        }
        return forecastStore
    }

    @MainActor
    func makeReviewsViewModel(
        effectLifecycle: ReviewSessionEffectLifecycle
    ) -> ReviewSessionViewModel {
        let now = reviewOperationalClock
        let repository = makeFixtureReviewSessionRepository(now: now)
        let detailRepository: any SubjectDetailRepositoryProtocol
        let relationsRepository: any SubjectRelationsRepositoryProtocol
        if usesBrowserReviewNavigation {
            let browser = UITestSubjectBrowserRepository(
                fixture: subjectFixture,
                resurrectionState: UITestAssignmentResurrectionStateStore(defaults: fixtureDefaults),
                accountProjection: accountProjection
            )
            detailRepository = browser
            relationsRepository = browser
        } else {
            detailRepository = repository
            relationsRepository = repository
        }
        let model = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: detailRepository,
            subjectRelationsRepository: relationsRepository,
            studyMaterialRepository: repository,
            settingsRepository: UITestSettingsRepository(
                now: clock.date,
                defaults: fixtureDefaults,
                isolation: isolation
            ),
            shufflesInitialQueue: false,
            effectLifecycle: effectLifecycle,
            offlineStudyAvailability: offlineStudyAvailability,
            studyNow: fixtureStudyNow,
            now: now
        )
        studyReminders?.observeConfirmedStudy(in: model)
        return model
    }

    @MainActor
    func makeLessonsViewModel() -> LessonSessionViewModel {
        let model = LessonSessionViewModel(
            repository: makeFixtureLessonSessionRepository(),
            studyMaterialRepository: UITestLessonStudyMaterialRepository(
                acceptedMaterialRepository: makeFixtureSubjectStudyMaterialRepository(),
                meaningSourceFixture: lessonMeaningSourceFixture
            ),
            usagePatternRepository: UITestUsagePatternRepository(),
            pronunciationSelectionSeed: 0,
            pronunciationAssetPolicy: .hermeticFixture,
            studyContentNotices: lessonContentNotices,
            studyNow: fixtureStudyNow
        )
        studyReminders?.observeConfirmedStudy(in: model)
        return model
    }

    @MainActor
    func makeLessonContentReplayViewModel(
        request: LessonContentReplayRequest
    ) -> LessonSessionViewModel {
        return LessonSessionViewModel(
            repository: makeFixtureLessonSessionRepository(
                replayRelatedSubjects: usesBrowserReviewNavigation ? subjectFixture.subjects : []
            ),
            studyMaterialRepository: UITestLessonStudyMaterialRepository(
                acceptedMaterialRepository: makeFixtureSubjectStudyMaterialRepository()
            ),
            usagePatternRepository: UITestUsagePatternRepository(),
            pronunciationSelectionSeed: 0,
            pronunciationAssetPolicy: .hermeticFixture,
            contentReplayRequest: request
        )
    }

    @MainActor
    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int? {
        fixtureLessonContentReplayPositionStore.load(orderedSubjectIDs: orderedSubjectIDs)
    }

    @MainActor
    func saveLessonContentReplayPosition(
        subjectID: Int?,
        orderedSubjectIDs: [Int]
    ) {
        fixtureLessonContentReplayPositionStore.save(
            subjectID: subjectID,
            orderedSubjectIDs: orderedSubjectIDs
        )
    }

    @MainActor
    private var fixtureLessonContentReplayPositionStore:
        UserDefaultsLessonContentReplayPositionStore {
        UserDefaultsLessonContentReplayPositionStore(
            defaults: fixtureDefaults,
            key: AppContainer.fixtureLessonContentReplayPositionKey
        )
    }

    @MainActor
    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel {
        let acceptsLongHistoryProfile = fixtureScenario != .newUser
            && fixtureScenario != .newUserFirstLessons
            && fixtureScenario != .emptyQueues
        let activityProfile = fixtureArguments.contains("-FixtureProgressLongHistory")
            && acceptsLongHistoryProfile
            ? FixtureProgressActivityProfile.longHistory
            : nil
        let progressClock = FixedDashboardClock(date: activityProfile?.referenceDate ?? clock.date)
        let studyStreakHistoryCoverage: ProgressStudyStreakHistoryCoverage
        if let activityProfile {
            studyStreakHistoryCoverage = .complete(startedAt: activityProfile.startDate)
        } else if fixtureScenario == .newUser {
            studyStreakHistoryCoverage = .complete(
                startedAt: clock.date.addingTimeInterval(-3_600)
            )
        } else if fixtureScenario == .newUserFirstLessons {
            studyStreakHistoryCoverage = .complete(startedAt: clock.date)
        } else {
            studyStreakHistoryCoverage = .productionUnavailable
        }
        let baseRepository = UITestProgressRepository(
                scenario: progressScenario,
                fixtureScenario: fixtureScenario,
                now: clock.date,
                subjects: browserSubjects,
                assignments: dashboardAssignments,
                activityProfile: activityProfile,
                omitsAccountStartedAt: fixtureArguments.contains(
                    "-FixtureProgressAccountOriginMissing"
                ),
                usesItemListOverflow: fixtureArguments.contains(
                    "-FixtureProgressItemListOverflow"
                ),
                usesMixedEmptyItemListProfile: fixtureArguments.contains(
                    "-FixtureProgressItemListsMixedEmpty"
                ),
                accountProjection: accountProjection,
                usesCanonicalSubjectAdjacentAccount: usesCanonicalSubjectAdjacentAccount,
                usesCanonicalCommonNamedAccount: usesCanonicalCommonNamedAccount,
                calendar: retainedActivityProbe?.calendar ?? studyProfile?.calendar ?? .current,
                retainedActivityProbe: retainedActivityProbe
            )
        let repository: any ProgressRepositoryProtocol
        if let fixtureScriptExecutor,
           case .read(surface: .progress, let script) = fixtureScriptSelection?.selector {
            repository = HermeticFixtureProgressRepositoryAdapter(
                base: baseRepository,
                executor: fixtureScriptExecutor,
                script: script
            )
        } else {
            repository = baseRepository
        }
        return ProgressOverviewViewModel(
            repository: repository,
            clock: progressClock,
            widgetConfigurationStore: makeFixtureProgressWidgetConfigurationStore(),
            heatMapConfigurationStore: UserDefaultsProgressHeatMapConfigurationStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureProgressHeatMapConfigurationKey
            ),
            itemListConfigurationStore: makeFixtureProgressItemListConfigurationStore(),
            calendar: retainedActivityProbe?.calendar ?? activityProfile?.calendar ?? studyProfile?.calendar ?? .current,
            studyStreakHistoryCoverage: studyStreakHistoryCoverage
        )
    }

    @MainActor
    private func makeFixtureProgressWidgetConfigurationStore()
        -> any ProgressWidgetConfigurationStoring {
        let defaults = fixtureDefaults
        let key = AppContainer.fixtureProgressWidgetConfigurationKey
        let store = UserDefaultsProgressWidgetConfigurationStore(
            defaults: defaults,
            key: key
        )

        if fixtureArguments.contains("-FixtureProgressCorrectPercentage") {
            let seededKey = "\(key).correctPercentage.seeded"
            if !defaults.bool(forKey: seededKey) {
                let themes = ProgressReviewComparisonTheme.allCases
                let comparisons = ProgressPeriod.allCases
                    .filter { $0 != .allTime }
                    .enumerated()
                    .map { index, period in
                        ProgressReviewComparison(
                            period: period,
                            theme: themes[index % themes.count]
                        )
                    }
                do {
                    try store.saveComparisons(comparisons)
                    defaults.set(true, forKey: seededKey)
                } catch {
                    preconditionFailure(
                        "Unable to seed the fixture Correct Percentage profile: \(error)"
                    )
                }
            }
        }

        guard fixtureArguments.contains("-FixtureProgressWidgetSaveFailureOnce") else {
            return store
        }
        return FixtureFailOnceProgressWidgetConfigurationStore(
            base: store,
            defaults: defaults,
            consumedKey: "\(key).saveFailureOnce.consumed"
        )
    }

    @MainActor
    private func makeFixtureProgressItemListConfigurationStore()
        -> any ProgressItemListConfigurationStore {
        let defaults = fixtureDefaults
        let key = AppContainer.fixtureProgressItemListConfigurationKey
        let seededKey = "\(key).seeded"
        let store = UserDefaultsProgressItemListConfigurationStore(
            defaults: defaults,
            key: key
        )
        guard !defaults.bool(forKey: seededKey) else {
            return wrapFixtureProgressItemListStoreIfNeeded(store)
        }

        let configurations: [ProgressItemListConfiguration]
        if fixtureArguments.contains("-FixtureProgressItemListsAllRemoved") {
            configurations = []
        } else if fixtureArguments.contains("-FixtureProgressItemListsDuplicate") {
            configurations = [
                ProgressItemListConfiguration(
                    id: "fixture-critical-primary",
                    category: .critical,
                    theme: .bloodAndMatcha
                ),
                ProgressItemListConfiguration(
                    id: "fixture-critical-secondary",
                    category: .critical,
                    theme: .pastelProphecy
                )
            ]
        } else if fixtureArguments.contains("-FixtureProgressItemListsMixedEmpty") {
            configurations = [
                ProgressItemListConfiguration(
                    id: "fixture-populated-critical",
                    category: .critical,
                    theme: .bloodAndMatcha
                ),
                ProgressItemListConfiguration(
                    id: "fixture-empty-burned",
                    category: .recentlyBurned,
                    theme: .crabCandy
                )
            ]
        } else {
            configurations = ProgressItemListConfiguration.defaultConfigurations
        }
        store.saveConfigurations(configurations)
        defaults.set(true, forKey: seededKey)
        return wrapFixtureProgressItemListStoreIfNeeded(store)
    }

    @MainActor
    private func wrapFixtureProgressItemListStoreIfNeeded(
        _ store: UserDefaultsProgressItemListConfigurationStore
    ) -> any ProgressItemListConfigurationStore {
        guard fixtureArguments.contains("-FixtureProgressItemListSaveFailureOnce") else {
            return store
        }
        return FixtureFailOnceProgressItemListConfigurationStore(
            base: store,
            defaults: fixtureDefaults,
            consumedKey: "\(AppContainer.fixtureProgressItemListConfigurationKey).saveFailureOnce.consumed"
        )
    }

    @MainActor
    func makeStudyReminders(account: @escaping () -> StudyReminderAccount?) -> AppStudyReminders {
        let permission = UITestNotificationPermissionManager(
            arguments: fixtureArguments, permissionControl: notificationPermissionControl)
        return AppStudyReminders(center: FixtureStudyReminderCenter(permission: permission), account: account,
            preferences: {
                let repository = UITestSettingsRepository(now: clock.date, defaults: fixtureDefaults,
                    isolation: isolation)
                let settings = try await repository.loadVerifiedStudySettings()
                return StudyReminderPreferences(enabled: settings.notificationsEnabled,
                    configuration: settings.studyReminderConfiguration)
            }, verify: { _ in }, now: { clock.date }, calendar: { studyProfile?.calendar ?? .current })
    }

    @MainActor
    func makeSettingsHubViewModel() -> SettingsHubViewModel {
        let model = SettingsHubViewModel(
            persistence: UITestSettingsPersistence(
                now: clock.date,
                defaults: fixtureDefaults,
                isolation: isolation,
                scenario: fixtureScenario,
                arguments: fixtureArguments,
                loadGate: settingsLoadGate,
                saveGate: settingsSaveGate,
                accountGeneration: subjectStudyMaterialMutationRuntime.currentGeneration()
            ),
            notificationManager: UITestNotificationPermissionManager(
                arguments: fixtureArguments,
                permissionControl: notificationPermissionControl
            ),
            entitlementSourceState: currentSettingsEntitlementSourceState(),
            syncFreshnessSourceState: fixtureSettingsSyncFreshnessSourceState(),
            syncFreshnessClock: clock
        )
        model.connectStudyReminders(studyReminders)
        return model
    }

    @MainActor
    private func fixtureSettingsSyncFreshnessSourceState() -> SettingsSyncFreshnessSourceState? {
        guard let accountScope = subjectNavigationAccountScope() else { return nil }
        let context = SettingsSyncAccountContext(
            namespace: accountScope,
            dataScope: .coreAccountData
        )
        let retainedData: SettingsSyncRetainedData = .usable(
            lastSuccessfulSyncAt: clock.date.addingTimeInterval(-300)
        )

        switch fixtureScenario {
        case .newUser, .newUserFirstLessons:
            return .neverSynced(context: context)
        case .offline:
            return .failedLastAttempt(
                context: context,
                failure: .offline,
                retainedData: retainedData
            )
        case .serverError:
            return .failedLastAttempt(
                context: context,
                failure: .server,
                retainedData: retainedData
            )
        case .rateLimited:
            return .failedLastAttempt(
                context: context,
                failure: .rateLimited,
                retainedData: retainedData
            )
        case .activeMidLevel, .reviewPreviewMixed, .highWorkload, .emptyQueues, .lessons, .reviews,
             .burnedSubjects, .criticalItems, .loading, .submissionFailsOnce,
             .submissionResponseLostOnce, .reviewPersistenceFailsOnce, .pendingMutation,
             .interruptedSession, .communitySignedOut, .communityPublicReadUnauthorized,
             .communityLoading,
             .communityLoaded, .communityTopicPaged, .communityEmpty, .communityOffline,
             .communityServerError, .communityRateLimited, .communityPermissionDenied,
             .communityMalformed:
            return .synchronized(
                context: context,
                successfulSyncAt: clock.date.addingTimeInterval(-300)
            )
        }
    }

    @MainActor
    func currentSettingsEntitlementSourceState() -> WaniKaniEntitlementSourceState? {
        do {
            return try FixtureSettingsEntitlementResolver.resolve(
                arguments: fixtureArguments,
                scenario: fixtureScenario
            )
        } catch {
            preconditionFailure("Invalid fixture Settings entitlement arguments: \(error)")
        }
    }

    @MainActor
    func makeExtraStudyViewModel() -> ExtraStudyViewModel {
        let advancingClock = AdvancingFixtureClock(baseDate: clock.date)
        return ExtraStudyViewModel(
            repository: makeFixtureExtraStudyRepository(),
            settingsRepository: UITestSettingsRepository(
                now: clock.date,
                defaults: fixtureDefaults,
                isolation: isolation
            ),
            sessionStore: makeFixtureExtraStudySessionStore(),
            clock: { advancingClock.now }
        )
    }

    @MainActor
    private func makeFixtureExtraStudyRepository() -> UITestExtraStudyRepository {
        let readAccount: (@Sendable (Date) async throws -> ExtraStudySnapshot)?
        if let accountProjection, let studyProfile {
            let studyDate = studyProfile.studyDate
            // Both Today and completed Extra Study replay the ordinary lesson
            // definitions. This explicit read fixture never authors review history
            // or starts the corresponding lesson assignments.
            let replaySubjects = fixtureArguments.contains(FixtureLessonRelatedReplay.argument)
                ? lessonQueue.map(\.subject) : nil
            readAccount = { callerNow in
                let snapshot = HermeticExtraStudyEligibility.snapshot(
                    account: try await accountProjection.snapshot(),
                    studyDate: studyDate,
                    callerNow: callerNow
                )
                guard let replaySubjects else { return snapshot }
                return ExtraStudySnapshot(
                    recentLessons: snapshot.recentLessons,
                    recentMistakes: replaySubjects,
                    burnedItems: snapshot.burnedItems,
                    recentMistakesValidUntil: snapshot.recentMistakesValidUntil
                )
            }
        } else {
            readAccount = nil
        }
        return UITestExtraStudyRepository(
            subjects: browserSubjects,
            scenario: fixtureScenario,
            usesMultiSubjectQueues: fixtureArguments.contains("-FixtureExtraStudyMultiSubject"),
            usesAnswerVariants: fixtureArguments.contains("-FixtureExtraStudyAnswerVariants"),
            arguments: fixtureArguments,
            readGate: extraStudyReadGate,
            readAccount: readAccount
        )
    }

    @MainActor
    func makeFixtureExtraStudySessionStore() -> UserDefaultsExtraStudySessionStore {
        let scenario = UITestExtraStudySessionPersistenceScenario.resolve(
            arguments: fixtureArguments
        )
        let key = AppContainer.fixtureExtraStudySessionKey
        if scenario == .corrupted {
            let seededKey = "\(key).fixtureCorruptionSeeded"
            if !fixtureDefaults.bool(forKey: seededKey) {
                fixtureDefaults.set(Data([0xFF, 0x00]), forKey: key)
                fixtureDefaults.set(true, forKey: seededKey)
            }
        }
        let store = UserDefaultsExtraStudySessionStore(
            defaults: fixtureDefaults,
            key: key,
            script: scenario == .writeFailsOnce ? .writeFailsOnce : nil
        )
        if scenario == .legacyUnresolved {
            let seededKey = "\(key).fixtureLegacySeeded"
            if !fixtureDefaults.bool(forKey: seededKey) {
                if store.loadSessionState() == .empty {
                    let snapshot = ExtraStudySessionSnapshot(
                        phase: .active,
                        modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                        queueSubjectIDs: [217],
                        currentIndex: 0,
                        questionType: .meaning,
                        feedback: .none,
                        userAnswer: "legacy draft",
                        completedQuestionCount: 0,
                        completedSubjectCount: 0
                    )
                    precondition(
                        store.saveSessionState(snapshot) == .saved,
                        "Unable to seed the isolated legacy Extra Study fixture."
                    )
                }
                // Also consume the selector when existing data prevented seeding.
                // Later explicit discard must not recreate an older session.
                fixtureDefaults.set(true, forKey: seededKey)
            }
        }
        return store
    }

    @MainActor
    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel {
        let baseRepository = UITestSubjectBrowserRepository(
            fixture: subjectFixture,
            resurrectionState: UITestAssignmentResurrectionStateStore(defaults: fixtureDefaults),
            accountProjection: accountProjection
        )
        let repository: any SubjectCatalogRepositoryProtocol
        if let fixtureScriptExecutor,
           case .read(surface: .subjectCatalog, let script) = fixtureScriptSelection?.selector {
            repository = HermeticFixtureSubjectCatalogRepositoryAdapter(
                base: baseRepository,
                executor: fixtureScriptExecutor,
                script: script
            )
        } else {
            repository = baseRepository
        }
        return SubjectCatalogViewModel(
            repository: repository,
            clock: clock
        )
    }

    @MainActor
    func makeSubjectSearchViewModel() -> SubjectSearchViewModel {
        let recoveryStore = UserDefaultsSubjectSearchRecoveryStore(
            defaults: fixtureDefaults,
            key: AppContainer.fixtureSubjectSearchRecoveryKey
        )
        let baseRepository = UITestSubjectBrowserRepository(
            fixture: subjectFixture,
            resurrectionState: UITestAssignmentResurrectionStateStore(
                defaults: fixtureDefaults
            ),
            accountProjection: accountProjection
        )
        let repository: any SearchRepositoryProtocol
        if let fixtureScriptExecutor,
           case .read(surface: .subjectSearch, let script) = fixtureScriptSelection?.selector {
            repository = HermeticFixtureSubjectSearchRepositoryAdapter(
                base: baseRepository,
                executor: fixtureScriptExecutor,
                script: script
            )
        } else {
            repository = baseRepository
        }
        return SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: recoveryStore.load(),
            recoveryDidChange: { snapshot in
                recoveryStore.save(snapshot)
            }
        )
    }

    @MainActor
    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel {
        let resurrectionState = UITestAssignmentResurrectionStateStore(defaults: fixtureDefaults)
        let detailFixture: UITestSubjectFixture
        if let reviewSubject = reviewFixture?.subject,
           reviewSubject.id == subjectID,
           !subjectFixture.subjects.contains(where: { $0.id == subjectID }) {
            detailFixture = UITestSubjectFixture(
                subjects: subjectFixture.subjects + [reviewSubject],
                catalogDelayNanoseconds: subjectFixture.catalogDelayNanoseconds,
                catalogFailuresBeforeSuccess: subjectFixture.catalogFailuresBeforeSuccess,
                returnsDetail: subjectFixture.returnsDetail,
                lastSyncDate: subjectFixture.lastSyncDate
            )
        } else {
            detailFixture = subjectFixture
        }
        let repository = UITestSubjectBrowserRepository(
            fixture: detailFixture,
            resurrectionState: resurrectionState,
            beggarRelationshipsScenario: subjectID == 308
                ? subjectBeggarRelationshipsScenario
                : nil,
            accountProjection: accountProjection
        )
        let catalogRepository: any SubjectCatalogRepositoryProtocol
        if let fixtureScriptExecutor,
           case .read(surface: .subjectDetailAdjacent, let script) = fixtureScriptSelection?.selector {
            catalogRepository = HermeticFixtureSubjectCatalogRepositoryAdapter(
                base: repository,
                executor: fixtureScriptExecutor,
                script: script,
                readSurface: .subjectDetailAdjacent
            )
        } else {
            catalogRepository = repository
        }
        let resurrectionRepository = fixtureScenario == .burnedSubjects
            ? UITestAssignmentResurrectionRepository(
                stateStore: resurrectionState,
                isolation: isolation,
                script: assignmentResurrectionScript,
                now: { Date() }
            )
            : nil
        let mutationDependencies = subjectStudyMaterialMutationRuntime.dependencies(
            subjectID: subjectID
        )
        return SubjectDetailViewModel(
            subjectID: subjectID,
            repository: repository,
            catalogRepository: catalogRepository,
            relationsRepository: repository,
            studyMaterialRepository: mutationDependencies.repository,
            usagePatternRepository: UITestUsagePatternRepository(),
            progressRepository: UITestSubjectProgressRepository(
                now: clock.date,
                resurrectionState: resurrectionState,
                accountProjection: accountProjection
            ),
            statisticsRepository: UITestSubjectStatisticsRepository(
                accountProjection: fixtureScenario == .criticalItems || usesCanonicalSubjectAdjacentAccount
                    || usesCanonicalCommonNamedAccount
                    ? accountProjection : nil
            ),
            resurrectionRepository: resurrectionRepository,
            clock: subjectStudyMaterialMutationRuntime.clock,
            studyMaterialMutationWriter: mutationDependencies.gateway,
            studyMaterialMutationStore: mutationDependencies.store,
            studyMaterialMutationReconciler: mutationDependencies.gateway,
            studyMaterialSaveCoordinator: mutationDependencies.saveCoordinator,
            studyMaterialMutationIDProvider: {
                subjectStudyMaterialMutationRuntime.nextOperationID(subjectID: subjectID)
            }
        )
    }

    private var subjectBeggarRelationshipsScenario: UITestSubjectBeggarRelationshipsScenario? {
        let flag = "-FixtureSubjectBeggarRelationships"
        guard let index = fixtureArguments.firstIndex(of: flag) else { return nil }
        guard fixtureArguments.indices.contains(index + 1),
              let scenario = UITestSubjectBeggarRelationshipsScenario(
                rawValue: fixtureArguments[index + 1]
              ) else {
            preconditionFailure(
                "Fixture Beggar relationships scenario must be loading or serverErrorOnce."
            )
        }
        return scenario
    }

    @MainActor
    func makeCommunityRepository() -> CommunityRepositoryProtocol {
        let editingReadbackAdmission = makeCommunityEditingReadbackAdmission()
        let target: FixtureCommunityReadTarget?
        let content: FixtureCommunityReadContent
        do {
            target = try FixtureCommunityReadTarget.resolve(arguments: fixtureArguments)
            content = try FixtureCommunityReadContent.resolve(arguments: fixtureArguments)
        } catch {
            preconditionFailure("Invalid fixture Community read selection: \(error)")
        }
        precondition(
            target != nil || !fixtureArguments.contains(FixtureCommunityReadContent.argument),
            "Fixture Community read content requires an exact Community read target."
        )
        let repositoryArguments = target?.requiresPagedSearchFixture == true
            ? fixtureArguments + ["-FixtureCommunitySearchPaged"]
            : fixtureArguments
        let base = FixtureCommunityRepository(
            scenario: fixtureScenario,
            isolation: isolation,
            arguments: repositoryArguments,
            relatedParticipantProfile: usesCanonicalCommonNamedAccount
                && fixtureScenario == .communityLoaded ? .synthetic : .baseline
        )

        guard let selection = fixtureScriptSelection else {
            precondition(
                target == nil,
                "Fixture Community read targets require a hermetic read script."
            )
            if editingReadbackAdmission != nil {
                return CommunityEditingFixtureReadbackRepository(
                    base: base,
                    readback: CommunityEditingFixtureReadback(
                        topicID: 1_003, postID: 1,
                        originalBody: "Deterministic fixture post.",
                        recorder: communityEditingRecorder
                    )
                )
            }
            return base
        }
        guard let selectedScript = selection.selector,
              case .read(let surface, let script) = selectedScript,
              FixtureCommunityReadTarget.communitySurfaces.contains(surface) else {
            precondition(
                target == nil,
                "Fixture Community read target does not match the selected script surface."
            )
            return base
        }
        guard let target else {
            preconditionFailure(
                "Hermetic Community read scripts require one exact Community read target."
            )
        }
        precondition(
            target.surface == surface,
            "Fixture Community read target does not match the selected script surface."
        )
        guard let fixtureScriptExecutor else {
            preconditionFailure("Hermetic Community read script executor is unavailable.")
        }
        let scriptedPayloadBase = FixtureCommunityRepository(
            scenario: .communityLoaded,
            isolation: isolation,
            arguments: repositoryArguments
        )
        return CommunityReadFixtureRepository(
            base: base,
            script: HermeticFixtureCommunityReadScriptAdapter(
                target: target,
                content: content,
                base: scriptedPayloadBase,
                executor: fixtureScriptExecutor,
                script: script,
                defaults: fixtureDefaults,
                accountID: fixtureScenario.rawValue,
                stateKey: selectedScript.stateKey.storageIdentifier
            )
        )
    }

    func makeFixtureCommunityMutationRepository() -> CommunityMutationRepositoryProtocol {
        FixtureCommunityRepository(
            scenario: fixtureScenario,
            isolation: isolation,
            arguments: fixtureArguments
        )
    }

    private func makeCommunityEditingReadbackAdmission() -> CommunityEditingReadbackAdmission? {
        do {
            return try CommunityEditingReadbackAdmission.resolve(
                arguments: fixtureArguments, scenarioRawValue: fixtureScenario.rawValue
            )
        } catch {
            preconditionFailure("Invalid fixture Community edit readback admission.")
        }
    }

    @MainActor
    func makeCommunityViewModel() -> CommunityHubViewModel {
        let partition = CommunitySnapshotPartition(rawValue: fixtureRunID)
        let linkPlan: CommunityLinkFixturePlan
        do {
            linkPlan = try FixtureCommunityLinkPlanSelection.resolve(arguments: fixtureArguments)
        } catch {
            preconditionFailure("Fixture Community link actions require one unambiguous local plan.")
        }
        let recoveryScope = CommunityPaginationRecoveryScope(
            account: subjectNavigationAccountScope() ?? "fixture.invalid",
            run: fixtureRunID
        )
        let mutationAccess: CommunityMutationAccess
        let topicCreationAccess: CommunityTopicCreationAccess
        let editingAccess: CommunityEditingAccess
        switch fixtureScenario {
        case .communitySignedOut:
            mutationAccess = .signedOut
            topicCreationAccess = .signedOut
            editingAccess = .signedOut
        case .communityPermissionDenied:
            mutationAccess = .fixture(communityMutationRecorder)
            topicCreationAccess = .permissionDenied
            editingAccess = .permissionDenied
        default:
            mutationAccess = .fixture(communityMutationRecorder)
            topicCreationAccess = .fixture(communityTopicCreationRecorder)
            editingAccess = .fixture(communityEditingRecorder)
        }
        return CommunityHubViewModel(
            repository: makeCommunityRepository(),
            loadsNativePreview: true,
            clock: AdvancingFixtureClock(baseDate: clock.date),
            snapshotStore: FixtureCommunitySnapshotStore(
                scenario: fixtureScenario,
                partition: partition,
                now: clock.date,
                defaults: fixtureDefaults,
                searchSnapshotKey: AppContainer.fixtureCommunitySearchSnapshotKey
            ),
            snapshotPartition: partition,
            topicPaginationRecoveryScope: recoveryScope,
            feedRateLimitRecoveryStore: UserDefaultsCommunityFeedRateLimitRecoveryStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityFeedRateLimitRecoveryKey
            ),
            mutationAccess: mutationAccess,
            replyDraftStore: UserDefaultsCommunityReplyDraftStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityReplyDraftKey
            ),
            pendingMutationStore: UserDefaultsCommunityPendingMutationStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityPendingMutationKey
            ),
            advancedSearchStateStore: UserDefaultsCommunityAdvancedSearchStateStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityAdvancedSearchStateKey
            ),
            advancedSearchRequestRecorder: communityAdvancedSearchRequestRecorder,
            topicCreationAccess: topicCreationAccess,
            topicDraftStore: UserDefaultsCommunityTopicDraftStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityTopicDraftKey
            ),
            topicCreationTransactionStore: UserDefaultsCommunityTopicCreationTransactionStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityTopicCreationTransactionKey
            ),
            topicCreationReconciler: topicCreationAccess.reconciler,
            editingAccess: editingAccess,
            editingDraftStore: UserDefaultsCommunityEditingDraftStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityEditingDraftKey
            ),
            editingTransactionStore: UserDefaultsCommunityEditingTransactionStore(
                defaults: fixtureDefaults,
                key: AppContainer.fixtureCommunityEditingTransactionKey
            ),
            editingReconciler: editingAccess.reconciler,
            editingReadbackAdmission: makeCommunityEditingReadbackAdmission(),
            linkActions: .isolatedFixture(plan: linkPlan),
            navigationStore: communityNavigationStorage.store(scope: subjectNavigationAccountScope()),
            navigationScope: subjectNavigationAccountScope()
        )
    }

    @MainActor
    func makeCommunitySessionViewModel() -> CommunitySessionViewModel {
        CommunitySessionViewModel(
            sessionStore: communityAuthSessionRecorder,
            boundaryAvailability: .fixtureReviewOnly
        )
    }

    @MainActor
    func handleCommunityAuthorizationBoundary(
        _ intent: CommunityAuthorizationBoundaryIntent
    ) {
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .communityAuthorizationBoundaryDenied,
            resource: "\(intent.officialHost):\(intent.requestedScopes.map(\.rawValue).joined(separator: ","))"
        ))
    }

    @MainActor
    func handleCommunityRevocationBoundary(
        _ intent: CommunityRevocationBoundaryIntent
    ) {
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .communityRevocationBoundaryDenied,
            resource: "\(intent.method) \(intent.officialHost)\(intent.endpointPath)"
        ))
    }

    @MainActor
    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies {
        ReviewPresentationDependencies(
            audioService: isolation.makeDeniedAudioService(),
            enrichmentProvider: FixtureLinguisticEnrichmentProvider(isolation: isolation)
        )
    }

    @MainActor
    func makeAudioPlaybackService() -> AudioPlaybackService {
        let failureOwner: AudioPlaybackOwner? =
            audioVerificationSelection == .extraStudyFailureOnce ? .extraStudy : nil
        return isolation.makeDeniedAudioService(
            failsFirstLocalPlaybackFor: failureOwner,
            // Hold this synthetic recovery player so manual Home/return checks
            // distinguish lifecycle stopping from a three-second natural end.
            naturalCompletionDelay: audioVerificationSelection == .extraStudyFailureOnce
                ? nil : .seconds(3)
        )
    }

    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient {
        isolation.externalNetworkClient
    }

    private var usesBrowserReviewNavigation: Bool {
        fixtureArguments.contains("-FixtureReviewSubjectNavigation")
            || fixtureArguments.contains(FixtureHistoryLessonReplay.argument)
    }

    func makeFixtureReviewSessionRepository(
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UITestReviewSessionRepository {
        UITestReviewSessionRepository(
            fixture: reviewFixture,
            navigationSubjects: usesBrowserReviewNavigation
                ? subjectFixture.subjects : [],
            navigationMaterials: usesBrowserReviewNavigation
                ? makeFixtureSubjectStudyMaterialRepository() : nil,
            defaults: fixtureDefaults,
            isolation: isolation,
            offlineReplayOwnerID: "fixture.\(fixtureRunID).\(fixtureScenario.rawValue)",
            offlineReplayEnabled: offlineStudyAvailability == .enabled && fixtureArguments.contains("-FixtureOfflineReview"),
            reviewRecoverySeed: reviewRecoverySeed,
            reviewLifecycleRuntime: rootReviewFixtureLifecycleRuntime,
            accountProjection: accountProjection,
            now: now
        )
    }

    private var reviewRecoverySeed: UITestReviewRecoverySeed? {
        guard let fixtureScriptExecutor,
              case .reviewRecovery(let script) = fixtureScriptSelection?.selector else {
            return nil
        }
        return UITestReviewRecoverySeed(
            script: script,
            executor: fixtureScriptExecutor
        )
    }

    func makeFixtureLessonSessionRepository(
        replayRelatedSubjects: [SubjectSnapshot] = [],
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UITestLessonSessionRepository {
        let relationshipFixture = lessonRelationshipRepositoryConfiguration
        let seedAnchor = studyProfile?.studyDate ?? fixtureLessonSeedAnchor
        let calendar = studyProfile?.calendar ?? .current
        let seededStartedAt = dashboardAssignments.compactMap { assignment -> Date? in
            // This seed has no historical starts. Restored confirmed starts are
            // already counted by its accepted-start ledger, not seeded history.
            guard studyProfile?.accountKind != FixtureAccountScenario.newUserFirstLessons.rawValue else {
                return nil
            }
            guard let startedAt = assignment.startedAt else { return nil }
            if studyProfile != nil { return startedAt }
            guard
                  let dayOffset = calendar.dateComponents(
                      [.day], from: calendar.startOfDay(for: clock.date),
                      to: calendar.startOfDay(for: startedAt)
                  ).day else { return nil }
            return calendar.date(byAdding: .day, value: dayOffset, to: seedAnchor)
        }
        let canonicalSeededStartsByAssignmentID: [Int: Date]?
        if studyProfile?.accountKind == FixtureAccountScenario.activeMidLevel.rawValue {
            canonicalSeededStartsByAssignmentID = Dictionary(uniqueKeysWithValues:
                dashboardAssignments.compactMap { assignment -> (Int, Date)? in
                    guard let startedAt = assignment.startedAt else { return nil }
                    return (assignment.id, startedAt)
                }
            )
        } else {
            canonicalSeededStartsByAssignmentID = nil
        }
        return UITestLessonSessionRepository(
            queue: lessonQueue,
            relatedSubjects: lessonRelatedSubjects + replayRelatedSubjects.filter { candidate in
                !lessonQueue.contains { $0.subject.id == candidate.id }
                    && !lessonRelatedSubjects.contains { $0.id == candidate.id }
            },
            recoveryState: lessonRecoveryState,
            queueReadFixture: lessonQueueReadFixture,
            queueReadOnlyForPicker: fixtureArguments.contains("-FixtureLessonPickerQueueOnly"),
            pickerReturnsEmpty: fixtureArguments.contains("-FixtureLessonPickerEmpty"),
            completionFailureAssignmentID: lessonCompletionFailureAssignmentID,
            completionScript: lessonCompletionScript,
            relatedSubjectsDelayIDs: relationshipFixture.delayIDs,
            relatedSubjectsDelayNanoseconds: relationshipFixture.delayNanoseconds,
            relatedSubjectsFailureIDs: relationshipFixture.failureIDs,
            relatedSubjectsOmitOnceIDs: relationshipFixture.omitOnceIDs,
            persistenceState: lessonPersistenceState,
            seededStartedAt: seededStartedAt,
            canonicalSeededStartsByAssignmentID: canonicalSeededStartsByAssignmentID,
            now: fixtureStudyNow ?? now,
            defaults: fixtureDefaults,
            isolation: isolation,
            accountProjection: accountProjection,
            studyCalendar: calendar
        )
    }

    private var lessonMeaningSourceFixture: UITestLessonMeaningSourceFixture? {
        guard let fixtureScriptExecutor,
              case .validation(.lessonMeaningSource, let script) = fixtureScriptSelection?.selector else {
            return nil
        }
        return UITestLessonMeaningSourceFixture(script: script, executor: fixtureScriptExecutor)
    }

    private var lessonQueueReadFixture: UITestLessonQueueReadFixture? {
        guard let fixtureScriptExecutor,
              case .lessonQueueRead(let script) = fixtureScriptSelection?.selector else {
            return nil
        }
        precondition(
            lessonRecoveryState == nil,
            "A typed Lesson queue script cannot be combined with legacy Lesson recovery."
        )
        return UITestLessonQueueReadFixture(
            script: script,
            executor: fixtureScriptExecutor
        )
    }

    // Keep Lesson timestamps on their existing real-time timeline. Translate only
    // the synthetic seed's relative days, retaining the anchor across relaunch.
    private var fixtureLessonSeedAnchor: Date {
        let key = "LessonSession.seedDayAnchor"
        if let stored = fixtureDefaults.object(forKey: key) as? Date {
            return stored
        }
        let anchor = Date()
        fixtureDefaults.set(anchor, forKey: key)
        return anchor
    }

    private var lessonPersistenceState: UITestLessonPersistenceState {
        UITestLessonPersistenceState.resolve(arguments: fixtureArguments)
    }

    private var lessonRelationshipRepositoryConfiguration: (
        delayIDs: Set<Int>,
        delayNanoseconds: UInt64,
        failureIDs: Set<Int>,
        omitOnceIDs: Set<Int>
    ) {
        if let lessonRelationshipDirective {
            return (
                delayIDs: lessonRelationshipDirective.delayIDs,
                delayNanoseconds: lessonRelationshipDirective.delayIDs.isEmpty
                    ? 0
                    : 8_000_000_000,
                failureIDs: lessonRelationshipDirective.failureIDs,
                omitOnceIDs: lessonRelationshipDirective.omitOnceIDs
            )
        }
        return (
            delayIDs: fixtureArguments.contains("-UITestLessonRelationshipLoading")
                ? [202, 203, 308]
                : [],
            delayNanoseconds: fixtureArguments.contains("-UITestLessonRelationshipLoading")
                ? 8_000_000_000
                : 0,
            failureIDs: fixtureArguments.contains("-UITestLessonRelationshipFailure")
                ? [202, 203, 308]
                : [],
            omitOnceIDs: fixtureArguments.contains("-UITestLessonRelationshipPartial")
                ? [203]
                : []
        )
    }

    func makeFixtureSubjectStudyMaterialRepository() -> UITestSubjectStudyMaterialRepository {
        subjectStudyMaterialMutationRuntime.dependencies(subjectID: 301).repository
    }

    func invalidateSubjectStudyMaterialAccountGeneration() {
        subjectStudyMaterialMutationRuntime.invalidateAccountGeneration()
    }

    func makeFixtureAssignmentResurrectionRepository(
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UITestAssignmentResurrectionRepository {
        UITestAssignmentResurrectionRepository(
            stateStore: UITestAssignmentResurrectionStateStore(defaults: fixtureDefaults),
            isolation: isolation,
            script: assignmentResurrectionScript,
            now: now
        )
    }
}

@MainActor
private struct AdvancingFixtureClock: CommunityClockProtocol {
    let baseDate: Date
    private let startedAt = Date()

    var now: Date {
        baseDate.addingTimeInterval(Date().timeIntervalSince(startedAt))
    }
}

struct UITestSubjectFixture: Sendable {
    let subjects: [SubjectSnapshot]
    let catalogDelayNanoseconds: UInt64
    let catalogFailuresBeforeSuccess: Int
    let returnsDetail: Bool
    let lastSyncDate: Date?
    let catalogState = UITestSubjectCatalogState()
}

actor UITestSubjectCatalogState {
    private var failureCount = 0

    func shouldFail(beforeSuccess failureLimit: Int) -> Bool {
        guard failureCount < failureLimit else { return false }
        failureCount += 1
        return true
    }
}

actor UITestFixtureLoadGate {
    private var isHeld = false
    private var isReleased = false

    func holdUntilReleased() async throws {
        isHeld = true
        while !isReleased {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    func waitUntilHeld() async {
        while !isHeld {
            await Task.yield()
        }
    }

    func release() {
        isReleased = true
    }
}

/// One old-root save can outlive cancellation and account replacement. The
/// runtime retains this handle; a replacement Settings model never owns it.
actor UITestFixtureSettingsSaveGate {
    enum Outcome: Equatable, Sendable {
        case success
        case storageFailure
    }

    private let configuredOutcome: Outcome
    private var didClaimSave = false
    private var releasedOutcome: Outcome?
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []
    private var saveWaiter: CheckedContinuation<Outcome, Never>?

    init(outcome: Outcome = .success) {
        configuredOutcome = outcome
    }

    func holdFirstSaveUntilReleased() async -> Outcome? {
        guard !didClaimSave else { return nil }
        didClaimSave = true
        for waiter in heldWaiters { waiter.resume() }
        heldWaiters.removeAll()
        if let releasedOutcome { return releasedOutcome }
        // Deliberately noncancelling: QA must release the actual old writer
        // after root disposal, rather than proving only cancellation behavior.
        return await withCheckedContinuation { saveWaiter = $0 }
    }

    func waitUntilHeld() async {
        guard !didClaimSave else { return }
        await withCheckedContinuation { heldWaiters.append($0) }
    }

    func release() {
        guard releasedOutcome == nil else { return }
        releasedOutcome = configuredOutcome
        saveWaiter?.resume(returning: configuredOutcome)
        saveWaiter = nil
    }
}

private actor UITestSettingsRepository: SettingsRepositoryProtocol {
    private var settings: StudySettingsSnapshot
    private let defaults: UserDefaults
    private let isolation: FixtureIsolationBoundary
    private let storagePrefix: String?

    init(
        now: Date,
        defaults: UserDefaults,
        isolation: FixtureIsolationBoundary,
        initialSettings: StudySettingsSnapshot? = nil
    ) {
        self.defaults = defaults
        self.isolation = isolation
        storagePrefix = "StudySettings"

        if let initialSettings {
            settings = initialSettings
        } else if let storagePrefix,
           defaults.bool(forKey: "\(storagePrefix).initialized") {
            let preference = defaults.string(forKey: "\(storagePrefix).voice")
                .flatMap(PronunciationVoicePreference.init(rawValue:)) ?? .preferMasculine
            settings = StudySettingsSnapshot(
                pronunciationVoicePreference: preference,
                lessonAudioAutoplay: defaults.bool(forKey: "\(storagePrefix).lessonAutoplay"),
                reviewAudioAutoplay: defaults.bool(forKey: "\(storagePrefix).reviewAutoplay"),
                extraStudyAudioAutoplay: defaults.bool(forKey: "\(storagePrefix).extraStudyAutoplay"),
                lessonBatchSize: defaults.integer(forKey: "\(storagePrefix).batchSize"),
                maximumDailyLessons: defaults.integer(forKey: "\(storagePrefix).maximumDailyLessons"),
                interleaveAdvancedLessons: defaults.bool(forKey: "\(storagePrefix).interleaveAdvancedLessons"),
                reviewSRSUpdateIndicator: defaults.bool(forKey: "\(storagePrefix).reviewSRSUpdateIndicator"),
                reviewPresentationOrder: defaults.string(forKey: "\(storagePrefix).reviewPresentationOrder")
                    .flatMap(ReviewPresentationOrder.init(rawValue:)) ?? .shuffled,
                studyReminderConfiguration: (try? Self.readReminderConfiguration(defaults: defaults)) ?? .defaults,
                notificationsEnabled: defaults.bool(forKey: "\(storagePrefix).notificationsEnabled"),
                undoButtonEnabled: defaults.bool(forKey: "\(storagePrefix).undoEnabled"),
                reviewCorrectAnswerVisible: defaults.object(forKey: "\(storagePrefix).reviewCorrectAnswerVisible") as? Bool ?? true,
                lastSyncDate: defaults.object(forKey: "\(storagePrefix).lastSync") as? Date
            )
        } else {
            settings = StudySettingsSnapshot(
                pronunciationVoicePreference: .preferMasculine,
                lessonAudioAutoplay: true,
                reviewAudioAutoplay: false,
                extraStudyAudioAutoplay: false,
                lessonBatchSize: 5,
                maximumDailyLessons: 15,
                interleaveAdvancedLessons: true,
                reviewSRSUpdateIndicator: true,
                reviewPresentationOrder: .shuffled,
                notificationsEnabled: false,
                undoButtonEnabled: true,
                lastSyncDate: now.addingTimeInterval(-300)
            )
        }
    }

    static func readReminderConfiguration(defaults: UserDefaults) throws -> StudyReminderConfiguration {
        guard let data = defaults.data(forKey: "StudySettings.reminderConfiguration.v2") else { return .defaults }
        let value = try JSONDecoder().decode(StudyReminderConfiguration.self, from: data)
        try value.validate()
        return value
    }

    func loadVerifiedStudySettings() async throws -> StudySettingsSnapshot {
        snapshot(configuration: try Self.readReminderConfiguration(defaults: defaults))
    }

    func loadStudySettings() async -> StudySettingsSnapshot {
        snapshot(configuration: (try? Self.readReminderConfiguration(defaults: defaults)) ?? .defaults)
    }

    private func snapshot(configuration: StudyReminderConfiguration) -> StudySettingsSnapshot {
        // Settings and retained Reviews own separate fixture repositories.
        // Refresh this preference from their shared storage after a toggle.
        let visible = storagePrefix.flatMap {
            defaults.object(forKey: "\($0).reviewCorrectAnswerVisible") as? Bool
        } ?? settings.reviewCorrectAnswerVisible
        return StudySettingsSnapshot(
            pronunciationVoicePreference: settings.pronunciationVoicePreference,
            lessonAudioAutoplay: settings.lessonAudioAutoplay,
            reviewAudioAutoplay: settings.reviewAudioAutoplay,
            extraStudyAudioAutoplay: settings.extraStudyAudioAutoplay,
            lessonBatchSize: settings.lessonBatchSize,
            maximumDailyLessons: settings.maximumDailyLessons,
            interleaveAdvancedLessons: settings.interleaveAdvancedLessons,
            reviewSRSUpdateIndicator: settings.reviewSRSUpdateIndicator,
            reviewPresentationOrder: settings.reviewPresentationOrder,
            studyReminderConfiguration: configuration,
            notificationsEnabled: settings.notificationsEnabled,
            undoButtonEnabled: settings.undoButtonEnabled,
            reviewCorrectAnswerVisible: visible,
            lastSyncDate: settings.lastSyncDate
        )
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async {
        commit(settings)
    }

    func saveStudySettingsIfCurrent(
        _ settings: StudySettingsSnapshot,
        generation: SubjectStudyMaterialMutationGeneration,
        gate: UITestFixtureSettingsSaveGate?
    ) async throws {
        try settings.studyReminderConfiguration.validate()
        let outcome = await gate?.holdFirstSaveUntilReleased()
        if outcome == .storageFailure {
            isolation.recordMutation(
                kind: .settingsSave,
                payload: ["lessonBatchSize": String(settings.lessonBatchSize)],
                result: .failed("fixture-storageUnavailable")
            )
            throw SettingsPersistenceFailure.storageUnavailable
        }
        // Hold the same generation lock through the entire synchronous commit.
        // Cleanup invalidates it before clearing defaults, so an old writer
        // cannot repopulate the cleared fixture account namespace.
        try generation.withCurrent { commit(settings) }
    }

    private func commit(_ settings: StudySettingsSnapshot) {
        self.settings = settings
        isolation.recordMutation(
            kind: .settingsSave,
            payload: ["lessonBatchSize": String(settings.lessonBatchSize)],
            result: .succeeded
        )
        guard let storagePrefix else { return }
        defaults.set(true, forKey: "\(storagePrefix).initialized")
        defaults.set(settings.pronunciationVoicePreference.rawValue, forKey: "\(storagePrefix).voice")
        defaults.set(settings.lessonAudioAutoplay, forKey: "\(storagePrefix).lessonAutoplay")
        defaults.set(settings.reviewAudioAutoplay, forKey: "\(storagePrefix).reviewAutoplay")
        defaults.set(settings.extraStudyAudioAutoplay, forKey: "\(storagePrefix).extraStudyAutoplay")
        defaults.set(settings.lessonBatchSize, forKey: "\(storagePrefix).batchSize")
        defaults.set(settings.maximumDailyLessons, forKey: "\(storagePrefix).maximumDailyLessons")
        defaults.set(settings.interleaveAdvancedLessons, forKey: "\(storagePrefix).interleaveAdvancedLessons")
        defaults.set(settings.reviewSRSUpdateIndicator, forKey: "\(storagePrefix).reviewSRSUpdateIndicator")
        defaults.set(settings.reviewPresentationOrder.rawValue, forKey: "\(storagePrefix).reviewPresentationOrder")
        defaults.set(try? JSONEncoder().encode(settings.studyReminderConfiguration),
            forKey: "StudySettings.reminderConfiguration.v2")
        defaults.set(settings.notificationsEnabled, forKey: "\(storagePrefix).notificationsEnabled")
        defaults.set(settings.undoButtonEnabled, forKey: "\(storagePrefix).undoEnabled")
        defaults.set(settings.reviewCorrectAnswerVisible, forKey: "\(storagePrefix).reviewCorrectAnswerVisible")
        defaults.set(settings.lastSyncDate, forKey: "\(storagePrefix).lastSync")
    }
}

private actor UITestSettingsPersistence: FixtureIsolatedSettingsPersistenceProtocol {
    private let repository: UITestSettingsRepository
    private let isolation: FixtureIsolationBoundary
    private var loadFailure: SettingsPersistenceFailure?
    private var saveFailure: SettingsPersistenceFailure?
    private let loadGate: UITestFixtureLoadGate?
    private let saveGate: UITestFixtureSettingsSaveGate?
    private let accountGeneration: SubjectStudyMaterialMutationGeneration
    private let retainedLoadScript: Bool
    private let unsupportedFormat: Bool
    private var retainedLoadAttempt = 0

    init(
        now: Date,
        defaults: UserDefaults,
        isolation: FixtureIsolationBoundary,
        scenario: FixtureAccountScenario,
        arguments: [String],
        loadGate: UITestFixtureLoadGate?,
        saveGate: UITestFixtureSettingsSaveGate?,
        accountGeneration: SubjectStudyMaterialMutationGeneration
    ) {
        let usesRetainedLoadScript = arguments.contains("-FixtureSettingsRetainedLoad")
        repository = UITestSettingsRepository(
            now: now,
            defaults: defaults,
            isolation: isolation,
            initialSettings: usesRetainedLoadScript
                ? Self.retainedLoadSettings(now: now)
                : nil
        )
        self.isolation = isolation
        self.loadGate = loadGate
        self.saveGate = saveGate
        self.accountGeneration = accountGeneration
        retainedLoadScript = usesRetainedLoadScript
        unsupportedFormat = arguments.contains("-FixtureSettingsUnsupportedFormat")
        loadFailure = Self.resolveLoadFailure(scenario: scenario, arguments: arguments)
        saveFailure = arguments.contains("-FixtureSettingsSaveStorageFailureOnce")
            ? .storageUnavailable
            : nil
    }

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        if unsupportedFormat { throw SettingsPersistenceFailure.unsupportedFormat }
        if retainedLoadScript {
            retainedLoadAttempt += 1
            switch retainedLoadAttempt {
            case 1:
                isolation.recordEvent(FixtureIsolationEvent(
                    kind: .settingsLoadAttempt,
                    resource: "1-success"
                ))
                return try await repository.loadVerifiedStudySettings()
            case 2:
                isolation.recordEvent(FixtureIsolationEvent(
                    kind: .settingsLoadAttempt,
                    resource: "2-offline"
                ))
                throw SettingsPersistenceFailure.offline
            case 3:
                do {
                    try await Task.sleep(nanoseconds: UInt64.max)
                    preconditionFailure("Retained Settings fixture retry must be cancelled")
                } catch is CancellationError {
                    isolation.recordEvent(FixtureIsolationEvent(
                        kind: .settingsLoadAttempt,
                        resource: "3-held-cancelled"
                    ))
                    throw CancellationError()
                }
            default:
                preconditionFailure("Unexpected retained Settings fixture load attempt")
            }
        }
        try await loadGate?.holdUntilReleased()
        if let failure = loadFailure {
            loadFailure = nil
            throw failure
        }
        return try await repository.loadVerifiedStudySettings()
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws {
        if let failure = saveFailure {
            saveFailure = nil
            isolation.recordMutation(
                kind: .settingsSave,
                payload: ["lessonBatchSize": String(settings.lessonBatchSize)],
                result: .failed("fixture-\(failure)")
            )
            throw failure
        }
        try await repository.saveStudySettingsIfCurrent(
            settings,
            generation: accountGeneration,
            gate: saveGate
        )
    }

    private static func resolveLoadFailure(
        scenario: FixtureAccountScenario,
        arguments: [String]
    ) -> SettingsPersistenceFailure? {
        if arguments.contains("-FixtureSettingsLoadOfflineOnce") { return .offline }
        if arguments.contains("-FixtureSettingsLoadServerErrorOnce") { return .server }
        if arguments.contains("-FixtureSettingsLoadRateLimitedOnce") { return .rateLimited }
        switch scenario {
        case .offline:
            return .offline
        case .serverError:
            return .server
        case .rateLimited:
            return .rateLimited
        default:
            return nil
        }
    }

    private static func retainedLoadSettings(now: Date) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 8,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: true,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            notificationsEnabled: false,
            undoButtonEnabled: true,
            lastSyncDate: now.addingTimeInterval(-300)
        )
    }
}

@MainActor
private final class UITestNotificationPermissionManager: NotificationPermissionManaging {
    private var state: NotificationPermissionState
    private let permissionControl: FixtureNotificationPermissionControl?

    init(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        permissionControl: FixtureNotificationPermissionControl? = nil
    ) {
        state = arguments.contains("-UITestingNotificationDenied") ? .denied : .authorized
        self.permissionControl = permissionControl
    }

    func currentState() async -> NotificationPermissionState {
        permissionControl?.currentState() ?? state
    }

    func requestAuthorization() async throws -> Bool {
        guard (permissionControl?.currentState() ?? state) != .denied else { return false }
        state = .authorized
        return true
    }

    func cancelAllNotifications() {}
}

struct FixtureExtraStudyReadFailureScript {
    enum Failure: Equatable {
        case noConnection
        case serverError(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case persistenceUnavailable

        var error: any Error {
            switch self {
            case .noConnection:
                NetworkError.noConnection
            case let .serverError(statusCode):
                NetworkError.serverError(statusCode: statusCode)
            case let .rateLimited(retryAfter):
                NetworkError.rateLimited(retryAfter: retryAfter)
            case .persistenceUnavailable:
                ExtraStudyReadError.persistenceUnavailable
            }
        }
    }

    private enum Budget {
        case none
        case finite(Int)
        case always

        mutating func consumeFailure() -> Bool {
            switch self {
            case .none:
                return false
            case .finite(let remaining) where remaining > 1:
                self = .finite(remaining - 1)
                return true
            case .finite:
                self = .none
                return true
            case .always:
                return true
            }
        }
    }

    private let failure: Failure?
    private var budget: Budget

    init(arguments: [String]) {
        let selector = "-FixtureExtraStudyReadFailure"
        let countSelector = "-FixtureExtraStudyReadFailureCount"
        let retryAfterSelector = "-FixtureExtraStudyReadRetryAfter"
        let selectorIndices = arguments.indices.filter { arguments[$0] == selector }
        let countIndices = arguments.indices.filter { arguments[$0] == countSelector }
        let retryAfterIndices = arguments.indices.filter {
            arguments[$0] == retryAfterSelector
        }
        precondition(selectorIndices.count <= 1, "\(selector) may only be supplied once.")
        precondition(countIndices.count <= 1, "\(countSelector) may only be supplied once.")
        precondition(
            retryAfterIndices.count <= 1,
            "\(retryAfterSelector) may only be supplied once."
        )

        let retryAfter: Int
        if let retryAfterIndex = retryAfterIndices.first {
            precondition(
                arguments.indices.contains(retryAfterIndex + 1),
                "\(retryAfterSelector) requires an integer."
            )
            guard let parsedRetryAfter = Int(arguments[retryAfterIndex + 1]) else {
                preconditionFailure("\(retryAfterSelector) requires an integer.")
            }
            retryAfter = parsedRetryAfter
        } else {
            retryAfter = 3
        }

        let legacyOffline = arguments.contains("-FixtureExtraStudyReadOfflineOnce")
        let legacyServer = arguments.contains("-FixtureExtraStudyReadServerErrorOnce")
        precondition(
            !(legacyOffline && legacyServer),
            "Only one legacy Extra Study read-failure flag may be supplied."
        )
        precondition(
            selectorIndices.isEmpty || (!legacyOffline && !legacyServer),
            "Canonical and legacy Extra Study read-failure flags cannot be combined."
        )

        if let index = selectorIndices.first {
            precondition(
                arguments.indices.contains(index + 1),
                "\(selector) requires offline, serverError, rateLimited, or persistenceUnavailable."
            )
            switch arguments[index + 1] {
            case "offline":
                failure = .noConnection
            case "serverError":
                failure = .serverError(statusCode: 503)
            case "rateLimited":
                failure = .rateLimited(retryAfter: retryAfter)
            case "persistenceUnavailable":
                failure = .persistenceUnavailable
            default:
                preconditionFailure(
                    "\(selector) requires offline, serverError, rateLimited, or persistenceUnavailable."
                )
            }
        } else if legacyOffline {
            failure = .noConnection
        } else if legacyServer {
            failure = .serverError(statusCode: 503)
        } else {
            failure = nil
        }

        switch failure {
        case .some(.rateLimited):
            break
        default:
            precondition(
                retryAfterIndices.isEmpty,
                "\(retryAfterSelector) requires \(selector) rateLimited."
            )
        }

        guard failure != nil else {
            precondition(countIndices.isEmpty, "\(countSelector) requires \(selector).")
            budget = .none
            return
        }
        guard let countIndex = countIndices.first else {
            budget = .finite(1)
            return
        }
        precondition(
            arguments.indices.contains(countIndex + 1),
            "\(countSelector) requires a positive integer or always."
        )
        let rawCount = arguments[countIndex + 1]
        if rawCount == "always" {
            budget = .always
            return
        }
        guard let count = Int(rawCount), count > 0 else {
            preconditionFailure("\(countSelector) requires a positive integer or always.")
        }
        budget = .finite(count)
    }

    mutating func nextFailure() -> Failure? {
        budget.consumeFailure() ? failure : nil
    }
}

enum UITestExtraStudySessionPersistenceScenario: Equatable, Sendable {
    case writeFailsOnce
    case corrupted
    case legacyUnresolved

    static func resolve(arguments: [String]) -> Self? {
        let mappings: [(String, Self)] = [
            ("-FixtureExtraStudySessionWriteFailsOnce", .writeFailsOnce),
            ("-FixtureExtraStudySessionCorrupt", .corrupted),
            ("-FixtureExtraStudySessionLegacyUnresolved", .legacyUnresolved)
        ]
        let matches = mappings.compactMap { arguments.contains($0.0) ? $0.1 : nil }
        precondition(
            matches.count <= 1,
            "Fixture Extra Study persistence accepts only one scenario."
        )
        return matches.first
    }
}

private enum FixtureHistoryLessonReplay {
    static let argument = "-FixtureHistoryLessonReplay"
    static let accountKind = "historyLessonReplay"
    static let seedRevision = 1

    static func validate(
        scenario: UITestScenario, fixtureScenario: FixtureAccountScenario,
        arguments: [String], hasScript: Bool
    ) throws {
        let allowed: Set<String> = [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario",
            "-FixtureResetPersistentState", argument
        ]
        let namedIndices = arguments.indices.filter { arguments[$0] == "-FixtureAccountScenario" }
        guard scenario == .activeMidLevel, fixtureScenario == .activeMidLevel, !hasScript,
              arguments.filter({ $0 == argument }).count == 1,
              arguments.filter({ $0 == "-FixtureAccount" }).count == 1,
              arguments.filter({ $0 == "-FixtureAccountAuthenticated" }).count == 1,
              namedIndices.count == 1, let index = namedIndices.first,
              arguments.indices.contains(index + 1), arguments[index + 1] == "activeMidLevel",
              arguments.filter({ $0.hasPrefix("-UITest") }).allSatisfy({ $0 == "-UITesting" }),
              arguments.filter({ $0.hasPrefix("-Fixture") }).allSatisfy({ allowed.contains($0) }) else {
            throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
        }
    }

    static func entries(
        browserSubjects: [SubjectSnapshot], speech: SubjectSnapshot?, studyDate: Date
    ) throws -> [UITestReviewEntry] {
        guard let speech, speech.id == 151, speech.object == "radical" else {
            throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
        }
        let catalog = browserSubjects + [speech]
        return try [301, 302, 303, 151].enumerated().map { offset, id in
            guard var subject = catalog.first(where: { $0.id == id }),
                  let type = SubjectType(rawValue: subject.object) else {
                throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
            }
            subject.catalogState = .inReviews
            return UITestReviewEntry(
                assignment: AssignmentSnapshot(
                    id: 6101 + offset, subjectID: id, subjectType: type, srsStage: 1,
                    availableAt: studyDate, unlockedAt: studyDate.addingTimeInterval(-86_400),
                    startedAt: studyDate.addingTimeInterval(-43_200),
                    passedAt: nil, burnedAt: nil, hidden: false
                ), subject: subject
            )
        }
    }

    static func assignments(
        entries: [UITestReviewEntry], lessons: [LessonQueueItemSnapshot], studyDate: Date
    ) throws -> [AssignmentSnapshot] {
        try entries.map(\.assignment) + lessons.map { item in
            guard let type = SubjectType(rawValue: item.subject.object) else {
                throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
            }
            return AssignmentSnapshot(
                id: item.assignmentID, subjectID: item.subject.id, subjectType: type, srsStage: 0,
                availableAt: nil, unlockedAt: studyDate, startedAt: nil,
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
    }

    static func catalog(
        browser: [SubjectSnapshot], reviews: [UITestReviewEntry],
        lessons: [LessonQueueItemSnapshot], related: [SubjectSnapshot]
    ) -> [SubjectSnapshot] {
        var seen: Set<Int> = []
        return (reviews.map(\.subject) + browser + lessons.map(\.subject) + related)
            .filter { seen.insert($0.id).inserted }
            .map { subject in
                var value = subject
                value.catalogState = .locked
                return value
            }
    }
}

private enum FixtureLessonRelatedReplay {
    static let argument = "-FixtureLessonRelatedReplay"
}

private enum FixtureRecentMistakesFreshness: String {
    case current
    case expired
    case refreshes

    static func resolve(arguments: [String]) -> Self {
        let selector = "-FixtureExtraStudyRecentMistakesFreshness"
        let indices = arguments.indices.filter { arguments[$0] == selector }
        guard let index = indices.first else { return .current }
        precondition(indices.count == 1, "\(selector) may be provided only once.")
        precondition(
            arguments.indices.contains(index + 1),
            "\(selector) requires current, expired, or refreshes."
        )
        guard let freshness = Self(rawValue: arguments[index + 1]) else {
            preconditionFailure("\(selector) requires current, expired, or refreshes.")
        }
        return freshness
    }

    func validUntil(now: Date, successfulReadCount: Int) -> Date {
        switch self {
        case .current:
            now.addingTimeInterval(3_600)
        case .expired:
            now.addingTimeInterval(-1)
        case .refreshes:
            successfulReadCount == 1
                ? now.addingTimeInterval(-1)
                : now.addingTimeInterval(3_600)
        }
    }
}

private actor UITestExtraStudyRepository: ExtraStudyRepositoryProtocol {
    private static let answerVariantVerbID = 32_001

    let subjects: [SubjectSnapshot]
    let scenario: FixtureAccountScenario
    let usesMultiSubjectQueues: Bool
    let usesAnswerVariants: Bool
    private var readFailureScript: FixtureExtraStudyReadFailureScript
    private let readGate: UITestFixtureLoadGate?
    private let recentMistakesFreshness: FixtureRecentMistakesFreshness
    private let readAccount: (@Sendable (Date) async throws -> ExtraStudySnapshot)?
    private var successfulReadCount = 0

    init(
        subjects: [SubjectSnapshot],
        scenario: FixtureAccountScenario,
        usesMultiSubjectQueues: Bool,
        usesAnswerVariants: Bool,
        arguments: [String] = [],
        readGate: UITestFixtureLoadGate? = nil,
        readAccount: (@Sendable (Date) async throws -> ExtraStudySnapshot)? = nil
    ) {
        self.subjects = subjects
        self.scenario = scenario
        self.usesMultiSubjectQueues = usesMultiSubjectQueues
        self.usesAnswerVariants = usesAnswerVariants
        self.readGate = readGate
        self.readAccount = readAccount
        readFailureScript = FixtureExtraStudyReadFailureScript(arguments: arguments)
        recentMistakesFreshness = FixtureRecentMistakesFreshness.resolve(arguments: arguments)
    }

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        try await readGate?.holdUntilReleased()
        if let failure = readFailureScript.nextFailure() {
            throw failure.error
        }
        if let readAccount {
            return try await readAccount(now)
        }
        successfulReadCount += 1
        let projectedSubjects = usesAnswerVariants ? subjectsWithAnswerVariants() : subjects
        guard let subject = projectedSubjects.first else { return .empty }
        var studySubjects = usesMultiSubjectQueues
            ? Array(projectedSubjects.prefix(3))
            : [subject]
        if usesAnswerVariants,
           let verb = projectedSubjects.first(where: { $0.id == Self.answerVariantVerbID }) {
            studySubjects.append(verb)
        }
        let burnedItems = scenario == .burnedSubjects
            ? projectedSubjects.filter { $0.catalogState == .burned }
            : []
        return ExtraStudySnapshot(
            recentLessons: studySubjects,
            recentMistakes: studySubjects,
            burnedItems: burnedItems,
            recentMistakesValidUntil: recentMistakesFreshness.validUntil(
                now: now,
                successfulReadCount: successfulReadCount
            )
        )
    }

    private func subjectsWithAnswerVariants() -> [SubjectSnapshot] {
        var projectedSubjects = subjects.map { subject in
            guard subject.id == 301 else { return subject }
            return SubjectSnapshot(
                id: subject.id,
                object: subject.object,
                characters: subject.characters,
                characterImages: subject.characterImages,
                slug: subject.slug,
                level: subject.level,
                lessonPosition: subject.lessonPosition,
                documentURL: subject.documentURL,
                meanings: subject.meanings + [MeaningSnapshot(
                    meaning: "Lodging",
                    primary: false,
                    acceptedAnswer: true
                )],
                readings: subject.readings,
                meaningMnemonic: subject.meaningMnemonic,
                meaningHint: subject.meaningHint,
                readingMnemonic: subject.readingMnemonic,
                readingHint: subject.readingHint,
                auxiliaryMeanings: subject.auxiliaryMeanings,
                contextSentences: subject.contextSentences,
                pronunciationAudios: subject.pronunciationAudios,
                componentSubjectIDs: subject.componentSubjectIDs,
                amalgamationSubjectIDs: subject.amalgamationSubjectIDs,
                visuallySimilarSubjectIDs: subject.visuallySimilarSubjectIDs,
                partsOfSpeech: subject.partsOfSpeech,
                catalogState: subject.catalogState
            )
        }
        projectedSubjects.append(SubjectSnapshot(
            id: Self.answerVariantVerbID,
            object: "vocabulary",
            characters: "入る",
            slug: "入る",
            level: 4,
            meanings: [MeaningSnapshot(
                meaning: "To Enter",
                primary: true,
                acceptedAnswer: true
            )],
            readings: [ReadingSnapshot(
                reading: "はいる",
                primary: true,
                acceptedAnswer: true
            )],
            partsOfSpeech: ["godan verb", "intransitive verb"],
            catalogState: .inReviews
        ))
        return projectedSubjects
    }
}

@MainActor
private final class FixtureFailOnceProgressWidgetConfigurationStore:
    ProgressWidgetConfigurationStoring {
    private enum Failure: LocalizedError {
        case scriptedWriteFailure

        var errorDescription: String? {
            "The fixture intentionally failed this Progress layout save."
        }
    }

    private let base: any ProgressWidgetConfigurationStoring
    private let defaults: UserDefaults
    private let consumedKey: String

    init(
        base: any ProgressWidgetConfigurationStoring,
        defaults: UserDefaults,
        consumedKey: String
    ) {
        self.base = base
        self.defaults = defaults
        self.consumedKey = consumedKey
    }

    func loadComparisons() -> [ProgressReviewComparison] {
        base.loadComparisons()
    }

    func saveComparisons(_ comparisons: [ProgressReviewComparison]) throws {
        try failFirstWrite()
        try base.saveComparisons(comparisons)
    }

    func loadDaysStudiedAppearance() -> ProgressDaysStudiedAppearance {
        base.loadDaysStudiedAppearance()
    }

    func saveDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) throws {
        try failFirstWrite()
        try base.saveDaysStudiedAppearance(appearance)
    }

    func loadShowsBestStudyStreak() -> Bool {
        base.loadShowsBestStudyStreak()
    }

    func saveShowsBestStudyStreak(_ isVisible: Bool) throws {
        try failFirstWrite()
        try base.saveShowsBestStudyStreak(isVisible)
    }

    func loadSelectedLevel() -> Int? {
        base.loadSelectedLevel()
    }

    func saveSelectedLevel(_ level: Int?) throws {
        try failFirstWrite()
        try base.saveSelectedLevel(level)
    }

    private func failFirstWrite() throws {
        guard !defaults.bool(forKey: consumedKey) else { return }
        defaults.set(true, forKey: consumedKey)
        throw Failure.scriptedWriteFailure
    }
}

private actor UITestProgressRepository: ProgressRepositoryProtocol {
    let scenario: UITestScenario
    let fixtureScenario: FixtureAccountScenario
    let now: Date
    let subjects: [SubjectSnapshot]
    let assignments: [AssignmentSnapshot]
    let activityProfile: FixtureProgressActivityProfile?
    let omitsAccountStartedAt: Bool
    let usesItemListOverflow: Bool
    let usesMixedEmptyItemListProfile: Bool
    let accountProjection: UITestFixtureAccountProjectionStore?
    let usesCanonicalSubjectAdjacentAccount: Bool
    let usesCanonicalCommonNamedAccount: Bool
    let calendar: Calendar
    let retainedActivityProbe: HermeticProgressRetainedActivityProbe?
    private var fetchCount = 0

    init(
        scenario: UITestScenario,
        fixtureScenario: FixtureAccountScenario,
        now: Date,
        subjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        activityProfile: FixtureProgressActivityProfile? = nil,
        omitsAccountStartedAt: Bool = false,
        usesItemListOverflow: Bool = false,
        usesMixedEmptyItemListProfile: Bool = false,
        accountProjection: UITestFixtureAccountProjectionStore? = nil,
        usesCanonicalSubjectAdjacentAccount: Bool = false,
        usesCanonicalCommonNamedAccount: Bool = false,
        calendar: Calendar = .current,
        retainedActivityProbe: HermeticProgressRetainedActivityProbe? = nil
    ) {
        self.scenario = scenario
        self.fixtureScenario = fixtureScenario
        self.now = now
        self.subjects = subjects
        self.assignments = assignments
        self.activityProfile = activityProfile
        self.omitsAccountStartedAt = omitsAccountStartedAt
        self.usesItemListOverflow = usesItemListOverflow
        self.usesMixedEmptyItemListProfile = usesMixedEmptyItemListProfile
        self.accountProjection = accountProjection
        self.usesCanonicalSubjectAdjacentAccount = usesCanonicalSubjectAdjacentAccount
        self.usesCanonicalCommonNamedAccount = usesCanonicalCommonNamedAccount
        self.calendar = calendar
        self.retainedActivityProbe = retainedActivityProbe
    }

    func fetchProgress(now _: Date) async throws -> ProgressSnapshot {
        fetchCount += 1
        if let retainedActivityProbe {
            return try retainedActivityProbe.snapshot(now: now, fetchCount: fetchCount)
        }
        if fixtureScenario == .criticalItems || usesCanonicalSubjectAdjacentAccount
            || usesCanonicalCommonNamedAccount,
           let accountProjection {
            let value = try await accountProjection.accountAndReviewStatistics()
            return ProgressSnapshot(
                currentLevel: value.account.currentLevel,
                accountStartedAt: nil,
                subjects: value.account.subjects, assignments: value.account.assignments,
                reviews: value.account.reviews, reviewStatistics: value.statistics ?? [],
                lastSyncDate: value.account.lastFullSyncDate, now: now, calendar: calendar
            )
        }
        if fixtureScenario == .newUser, let accountProjection {
            let account = try await accountProjection.snapshot()
            return ProgressSnapshot(
                currentLevel: account.currentLevel,
                accountStartedAt: now.addingTimeInterval(-3_600),
                subjects: account.subjects, assignments: account.assignments,
                reviews: account.reviews, reviewStatistics: [],
                lastSyncDate: account.lastFullSyncDate, now: now, calendar: calendar
            )
        }
        if fixtureScenario == .newUserFirstLessons || fixtureScenario == .reviewPreviewMixed,
           let accountProjection {
            let account = try await accountProjection.snapshot()
            return ProgressSnapshot(
                currentLevel: account.currentLevel,
                accountStartedAt: fixtureScenario == .reviewPreviewMixed
                    ? now.addingTimeInterval(-86_400) : now,
                subjects: account.subjects, assignments: account.assignments,
                reviews: account.reviews, reviewStatistics: [],
                lastSyncDate: account.lastFullSyncDate, now: now, calendar: calendar
            )
        }
        if let emptyProjection = emptyProjectionIfNeeded() { return emptyProjection }
        if scenario == .progressRecovery {
            try await Task.sleep(nanoseconds: 1_200_000_000)
            if fetchCount == 1 {
                throw NetworkError.noConnection
            }
        } else if scenario == .activeMidLevel, fetchCount > 1 {
            try await Task.sleep(nanoseconds: 600_000_000)
        }
        let effectiveNow = activityProfile?.referenceDate ?? now
        let lessonStartDates = activityProfile?.lessonStartDates(count: subjects.count) ?? []
        // The named workload account has explicit identities and stages. Keep
        // generated distribution/overflow seeds only for dedicated probes.
        let usesWorkloadAccount = fixtureScenario == .highWorkload
            && activityProfile == nil
            && !usesItemListOverflow && !usesMixedEmptyItemListProfile
        let generatedAssignments = subjects.enumerated().map { index, subject in
            let generatedStage = (index % 9) + 1
            let maximumGeneratedStage = usesMixedEmptyItemListProfile ? 8 : 9
            let stage = usesItemListOverflow
                ? 9
                : (subject.level == 1
                    ? max(5, min(generatedStage, maximumGeneratedStage))
                    : min(generatedStage, maximumGeneratedStage))
            return AssignmentSnapshot(
                id: 20_000 + index,
                subjectID: subject.id,
                subjectType: SubjectType(rawValue: subject.object) ?? .kanji,
                srsStage: stage,
                availableAt: effectiveNow.addingTimeInterval(TimeInterval(index) * 3_600),
                unlockedAt: effectiveNow.addingTimeInterval(TimeInterval(-(index + 1)) * 86_400),
                startedAt: lessonStartDates.indices.contains(index)
                    ? lessonStartDates[index]
                    : effectiveNow.addingTimeInterval(TimeInterval(-(index + 1)) * 86_400),
                passedAt: stage >= 5 ? effectiveNow.addingTimeInterval(-86_400) : nil,
                burnedAt: stage == 9
                    ? effectiveNow.addingTimeInterval(
                        usesItemListOverflow
                            ? TimeInterval(-(index + 1)) * 3_600
                            : -86_400
                    )
                    : nil,
                hidden: false
            )
        }
        let progressAssignments = usesWorkloadAccount ? assignments : generatedAssignments
        let reviewedSubjectIDs = usesWorkloadAccount
            ? assignments.filter { $0.startedAt != nil }.map(\.subjectID)
            : subjects.map(\.id)
        let reviewSubjectIDs = reviewedSubjectIDs.isEmpty ? [1] : reviewedSubjectIDs
        let reviews: [ReviewData]
        if let activityProfile {
            reviews = activityProfile.reviews(subjectIDs: reviewSubjectIDs)
        } else {
            var generatedReviews: [ReviewData] = []
            let reviewCount = !usesWorkloadAccount && scenario == .activeMidLevel
                && fetchCount > 1 ? 33 : 32
            for index in 0..<reviewCount {
                let offset: TimeInterval
                if index < 18 {
                    offset = TimeInterval(-index * 900)
                } else {
                    offset = TimeInterval(-86_400 - ((index - 18) * 900))
                }
                generatedReviews.append(ReviewData(
                    createdAt: effectiveNow.addingTimeInterval(offset),
                    assignmentID: usesWorkloadAccount
                        ? assignments[index % reviewSubjectIDs.count].id
                        : 10_000 + index,
                    subjectID: reviewSubjectIDs[index % reviewSubjectIDs.count],
                    spacedRepetitionSystemID: 1,
                    startingSRSStage: 1,
                    endingSRSStage: 2,
                    incorrectMeaningAnswers: index % 8 == 0 ? 1 : 0,
                    incorrectReadingAnswers: 0
                ))
            }
            reviews = generatedReviews
        }
        let statisticSubjects = usesWorkloadAccount
            ? subjects.filter { reviewedSubjectIDs.contains($0.id) }
            : subjects
        let statistics = statisticSubjects.enumerated().map { index, subject in
            ReviewStatisticData(
                createdAt: effectiveNow.addingTimeInterval(-30 * 86_400),
                subjectID: subject.id,
                subjectType: SubjectType(rawValue: subject.object) ?? .kanji,
                meaningCorrect: 65 + index,
                meaningIncorrect: 35 - min(index, 35),
                meaningMaxStreak: 5,
                meaningCurrentStreak: 3,
                readingCorrect: 0,
                readingIncorrect: 0,
                readingMaxStreak: 0,
                readingCurrentStreak: 0,
                percentageCorrect: usesItemListOverflow
                    ? 30 + index
                    : ((fixtureScenario == .criticalItems || usesMixedEmptyItemListProfile)
                        && index == 0
                        ? 42
                        : min(96, 80 + index)),
                hidden: false
            )
        }
        let account = try await accountProjection?.snapshot()
        return ProgressSnapshot(
            currentLevel: account?.currentLevel ?? subjects.map(\.level).max() ?? 1,
            accountStartedAt: omitsAccountStartedAt
                ? nil
                : activityProfile?.startDate
                    ?? effectiveNow.addingTimeInterval(-400 * 86_400),
            subjects: account?.subjects ?? subjects,
            assignments: account?.assignments ?? (progressAssignments.isEmpty ? assignments : progressAssignments),
            reviews: account?.reviews ?? reviews,
            reviewStatistics: statistics,
            lastSyncDate: account?.lastFullSyncDate ?? (!usesWorkloadAccount && fetchCount > 1
                ? effectiveNow : effectiveNow.addingTimeInterval(-300)),
            now: effectiveNow,
            calendar: activityProfile?.calendar ?? calendar
        )
    }

    private func emptyProjectionIfNeeded() -> ProgressSnapshot? {
        if fixtureScenario == .emptyQueues, accountProjection != nil { return nil }
        guard fixtureScenario == .newUser || fixtureScenario == .emptyQueues else {
            return nil
        }
        let isNewUser = fixtureScenario == .newUser
        return ProgressSnapshot(
            currentLevel: isNewUser ? 1 : subjects.map(\.level).max(),
            accountStartedAt: isNewUser ? now.addingTimeInterval(-3_600) : nil,
            subjects: [],
            assignments: [],
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: isNewUser ? nil : now.addingTimeInterval(-300),
            now: now,
            calendar: .current
        )
    }
}

enum FixtureCommunityReadSelectionError: Error, Equatable, Sendable {
    case duplicateTarget
    case missingTargetValue
    case unknownTarget
    case duplicateContent
    case missingContentValue
    case unknownContent
}

enum FixtureCommunityReadContent: String, Equatable, Sendable {
    case loaded
    case empty

    static let argument = "-FixtureCommunityReadContent"

    static func resolve(arguments: [String]) throws -> Self {
        let indices = arguments.indices.filter { arguments[$0] == argument }
        guard indices.count <= 1 else {
            throw FixtureCommunityReadSelectionError.duplicateContent
        }
        guard let index = indices.first else { return .loaded }
        let valueIndex = arguments.index(after: index)
        guard arguments.indices.contains(valueIndex),
              !arguments[valueIndex].hasPrefix("-") else {
            throw FixtureCommunityReadSelectionError.missingContentValue
        }
        guard let content = Self(rawValue: arguments[valueIndex]) else {
            throw FixtureCommunityReadSelectionError.unknownContent
        }
        return content
    }
}

enum FixtureCommunityReadTarget: String, CaseIterable, Equatable, Sendable {
    case latestPage1 = "latest.root.page1"
    case latestPage2 = "latest.root.page2"
    case topDailyPage1 = "top.daily.page1"
    case topDailyPage2 = "top.daily.page2"
    case topWeeklyPage1 = "top.weekly.page1"
    case topWeeklyPage2 = "top.weekly.page2"
    case topMonthlyPage1 = "top.monthly.page1"
    case topMonthlyPage2 = "top.monthly.page2"
    case topQuarterlyPage1 = "top.quarterly.page1"
    case topQuarterlyPage2 = "top.quarterly.page2"
    case topYearlyPage1 = "top.yearly.page1"
    case topYearlyPage2 = "top.yearly.page2"
    case topAllPage1 = "top.all.page1"
    case topAllPage2 = "top.all.page2"
    case searchPostsDashboardPage1 = "search.posts.dashboard.page1"
    case searchPostsDashboardPage2 = "search.posts.dashboard.page2"
    case searchCategoriesWaniKaniPage1 = "search.categories.wanikani.page1"
    case searchUsersKoichiPage1 = "search.users.koichi.page1"

    static let argument = "-FixtureCommunityReadTarget"
    static let communitySurfaces: Set<HermeticFixtureReadSurface> = [
        .communityFeedRefresh,
        .communityTopicPagination,
        .communitySearch
    ]

    static func resolve(arguments: [String]) throws -> Self? {
        let indices = arguments.indices.filter { arguments[$0] == argument }
        guard indices.count <= 1 else {
            throw FixtureCommunityReadSelectionError.duplicateTarget
        }
        guard let index = indices.first else { return nil }
        let valueIndex = arguments.index(after: index)
        guard arguments.indices.contains(valueIndex),
              !arguments[valueIndex].hasPrefix("-") else {
            throw FixtureCommunityReadSelectionError.missingTargetValue
        }
        guard let target = Self(rawValue: arguments[valueIndex]) else {
            throw FixtureCommunityReadSelectionError.unknownTarget
        }
        return target
    }

    var surface: HermeticFixtureReadSurface {
        switch self {
        case .latestPage1, .topDailyPage1, .topWeeklyPage1, .topMonthlyPage1,
             .topQuarterlyPage1, .topYearlyPage1, .topAllPage1:
            .communityFeedRefresh
        case .latestPage2, .topDailyPage2, .topWeeklyPage2, .topMonthlyPage2,
             .topQuarterlyPage2, .topYearlyPage2, .topAllPage2:
            .communityTopicPagination
        case .searchPostsDashboardPage1, .searchPostsDashboardPage2,
             .searchCategoriesWaniKaniPage1, .searchUsersKoichiPage1:
            .communitySearch
        }
    }

    var request: CommunityReadFixtureRequest {
        switch self {
        case .latestPage1:
            .latest(categoryID: nil, continuation: nil)
        case .latestPage2:
            .latest(
                categoryID: nil,
                continuation: CommunityPageContinuation(
                    value: "/fixture/community/latest/all?page=2"
                )
            )
        case .topDailyPage1:
            topRequest(period: .daily, page: 1)
        case .topDailyPage2:
            topRequest(period: .daily, page: 2)
        case .topWeeklyPage1:
            topRequest(period: .weekly, page: 1)
        case .topWeeklyPage2:
            topRequest(period: .weekly, page: 2)
        case .topMonthlyPage1:
            topRequest(period: .monthly, page: 1)
        case .topMonthlyPage2:
            topRequest(period: .monthly, page: 2)
        case .topQuarterlyPage1:
            topRequest(period: .quarterly, page: 1)
        case .topQuarterlyPage2:
            topRequest(period: .quarterly, page: 2)
        case .topYearlyPage1:
            topRequest(period: .yearly, page: 1)
        case .topYearlyPage2:
            topRequest(period: .yearly, page: 2)
        case .topAllPage1:
            topRequest(period: .all, page: 1)
        case .topAllPage2:
            topRequest(period: .all, page: 2)
        case .searchPostsDashboardPage1:
            .search(
                request: CommunityAdvancedSearchRequest(
                    query: "dashboard",
                    scope: .topicsAndPosts
                ),
                page: 1
            )
        case .searchPostsDashboardPage2:
            .search(
                request: CommunityAdvancedSearchRequest(
                    query: "dashboard",
                    scope: .topicsAndPosts
                ),
                page: 2
            )
        case .searchCategoriesWaniKaniPage1:
            .search(
                request: CommunityAdvancedSearchRequest(
                    query: "wanikani",
                    scope: .categories
                ),
                page: 1
            )
        case .searchUsersKoichiPage1:
            .search(
                request: CommunityAdvancedSearchRequest(
                    query: "koichi",
                    scope: .users
                ),
                page: 1
            )
        }
    }

    var requiresPagedSearchFixture: Bool {
        self == .searchPostsDashboardPage2
    }

    private func topRequest(
        period: CommunityTopPeriod,
        page: Int
    ) -> CommunityReadFixtureRequest {
        let continuation = page == 1
            ? nil
            : CommunityPageContinuation(
                value: "/fixture/community/top-\(period.rawValue)/all?page=2"
            )
        return .top(period: period, categoryID: nil, continuation: continuation)
    }
}

private actor HermeticFixtureCommunityReadScriptAdapter:
    CommunityReadFixtureScriptProtocol {
    private let target: FixtureCommunityReadTarget
    private let content: FixtureCommunityReadContent
    private let base: FixtureCommunityRepository
    private let executor: HermeticFixtureScriptExecutor
    private let script: HermeticFixtureReadScript
    private let defaults: UserDefaults
    private let baselineKey: String
    private let completedKey: String
    private var isExecuting = false

    init(
        target: FixtureCommunityReadTarget,
        content: FixtureCommunityReadContent,
        base: FixtureCommunityRepository,
        executor: HermeticFixtureScriptExecutor,
        script: HermeticFixtureReadScript,
        defaults: UserDefaults,
        accountID: String,
        stateKey: String
    ) {
        self.target = target
        self.content = content
        self.base = base
        self.executor = executor
        self.script = script
        self.defaults = defaults
        let prefix = [
            "WaniKani.Fixture.Community.Read",
            accountID,
            target.rawValue,
            stateKey
        ].joined(separator: ".")
        baselineKey = "\(prefix).baselineComplete"
        completedKey = "\(prefix).scriptComplete"
    }

    func handles(_ request: CommunityReadFixtureRequest) -> Bool {
        request == target.request
    }

    func execute(
        _ request: CommunityReadFixtureRequest
    ) async throws -> CommunityReadFixtureResponse {
        guard request == target.request else {
            throw CommunityReadFixtureScriptError.unexpectedRequest(request)
        }
        try Task.checkCancellation()
        if defaults.bool(forKey: completedKey) {
            return try await response()
        }
        if script.phase == .refresh, !defaults.bool(forKey: baselineKey) {
            let baseline = try await response()
            try Task.checkCancellation()
            defaults.set(true, forKey: baselineKey)
            return baseline
        }
        guard !isExecuting else { throw DiscourseError.invalidResponse }

        isExecuting = true
        defer { isExecuting = false }
        let execution = try await executor.executeRead(surface: target.surface, script: script)
        switch execution.terminal {
        case .succeeded:
            try Task.checkCancellation()
            let result = try await response()
            try Task.checkCancellation()
            defaults.set(true, forKey: completedKey)
            return result
        case .failed(.offline):
            throw DiscourseError.transport
        case .failed(.serverUnavailable(let statusCode)):
            throw DiscourseError.server(statusCode: statusCode)
        case .failed(.rateLimited(let retryAfterSeconds)):
            throw DiscourseError.rateLimited(retryAfter: retryAfterSeconds)
        }
    }

    private func response() async throws -> CommunityReadFixtureResponse {
        switch (content, target.request) {
        case (.empty, .latest), (.empty, .top):
            return .topicPage(CommunityTopicPage(topics: [], continuation: nil))
        case (.empty, .search(let request, let page)):
            return .searchPage(CommunitySearchPage(
                results: .empty(for: request.scope),
                page: page,
                hasMoreResults: false
            ))
        case (.loaded, .latest(let categoryID, let continuation)):
            return .topicPage(try await base.fetchTopicPage(
                feed: .latest,
                categoryId: categoryID,
                continuation: continuation
            ))
        case (.loaded, .top(let period, let categoryID, let continuation)):
            return .topicPage(try await base.fetchTopicPage(
                feed: .top(period),
                categoryId: categoryID,
                continuation: continuation
            ))
        case (.loaded, .search(let request, let page)):
            return .searchPage(try await base.searchCommunityPage(
                request: request,
                page: page
            ))
        }
    }
}

private actor HermeticFixtureProgressRepositoryAdapter: ProgressRepositoryProtocol {
    let base: UITestProgressRepository
    let executor: HermeticFixtureScriptExecutor
    let script: HermeticFixtureReadScript
    private var didCompleteInitialLoad = false

    init(
        base: UITestProgressRepository,
        executor: HermeticFixtureScriptExecutor,
        script: HermeticFixtureReadScript
    ) {
        self.base = base
        self.executor = executor
        self.script = script
    }

    func fetchProgress(now: Date) async throws -> ProgressSnapshot {
        if script.phase == .refresh, !didCompleteInitialLoad {
            let snapshot = try await base.fetchProgress(now: now)
            didCompleteInitialLoad = true
            return snapshot
        }
        if script.phase == .initial, didCompleteInitialLoad {
            return try await base.fetchProgress(now: now)
        }

        let execution = try await executor.executeRead(surface: .progress, script: script)
        switch execution.terminal {
        case .succeeded:
            let snapshot = try await base.fetchProgress(now: now)
            didCompleteInitialLoad = true
            return snapshot
        case .failed(.offline):
            throw NetworkError.noConnection
        case .failed(.serverUnavailable(let statusCode)):
            throw NetworkError.serverError(statusCode: statusCode)
        case .failed(.rateLimited(let retryAfterSeconds)):
            throw NetworkError.rateLimited(retryAfter: retryAfterSeconds)
        }
    }
}

private func executeHermeticFixtureRead(
    surface: HermeticFixtureReadSurface,
    executor: HermeticFixtureScriptExecutor,
    script: HermeticFixtureReadScript
) async throws {
    let execution = try await executor.executeRead(surface: surface, script: script)
    switch execution.terminal {
    case .succeeded:
        return
    case .failed(.offline):
        throw NetworkError.noConnection
    case .failed(.serverUnavailable(let statusCode)):
        throw NetworkError.serverError(statusCode: statusCode)
    case .failed(.rateLimited(let retryAfterSeconds)):
        throw NetworkError.rateLimited(retryAfter: retryAfterSeconds)
    }
}

private actor HermeticFixtureSubjectCatalogRepositoryAdapter:
    SubjectCatalogRepositoryProtocol {
    let base: UITestSubjectBrowserRepository
    let executor: HermeticFixtureScriptExecutor
    let script: HermeticFixtureReadScript
    let readSurface: HermeticFixtureReadSurface
    private var didCompleteInitialLoad = false
    private var isScriptAttemptInFlight = false
    private var didCompleteScriptLifecycle = false

    init(
        base: UITestSubjectBrowserRepository,
        executor: HermeticFixtureScriptExecutor,
        script: HermeticFixtureReadScript,
        readSurface: HermeticFixtureReadSurface = .subjectCatalog
    ) {
        self.base = base
        self.executor = executor
        self.script = script
        self.readSurface = readSurface
    }

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        if script.phase == .refresh, !didCompleteInitialLoad {
            let subjects = try await base.fetchSubjects(level: level)
            didCompleteInitialLoad = true
            return subjects
        }
        guard !didCompleteScriptLifecycle, !isScriptAttemptInFlight else {
            let subjects = try await base.fetchSubjects(level: level)
            didCompleteInitialLoad = true
            return subjects
        }

        isScriptAttemptInFlight = true
        do {
            try await executeHermeticFixtureRead(
                surface: readSurface,
                executor: executor,
                script: script
            )
            let subjects = try await base.fetchSubjects(level: level)
            isScriptAttemptInFlight = false
            didCompleteScriptLifecycle = true
            didCompleteInitialLoad = true
            return subjects
        } catch {
            isScriptAttemptInFlight = false
            throw error
        }
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        await base.fetchLastSuccessfulSyncDate()
    }
}

private actor HermeticFixtureSubjectSearchRepositoryAdapter: SearchRepositoryProtocol {
    let base: UITestSubjectBrowserRepository
    let executor: HermeticFixtureScriptExecutor
    let script: HermeticFixtureReadScript
    private var didCompleteInitialLoad = false
    private var isScriptAttemptInFlight = false
    private var didCompleteScriptLifecycle = false

    init(
        base: UITestSubjectBrowserRepository,
        executor: HermeticFixtureScriptExecutor,
        script: HermeticFixtureReadScript
    ) {
        self.base = base
        self.executor = executor
        self.script = script
    }

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        let results = try await executeSelectedSearch(query: query)
        return results.subjects
    }

    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        try await executeSelectedSearch(query: query)
    }

    func searchSubjectPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                           after cursor: SubjectSearchCursor?) async throws -> SubjectSearchResults {
        try await executeSelectedSearch(query: query, filter: filter, locale: locale, cursor: cursor, paged: true)
    }

    private func executeSelectedSearch(
        query: String, filter: SubjectSearchFilter = .all, locale: Locale = .current,
        cursor: SubjectSearchCursor? = nil, paged: Bool = false
    ) async throws -> SubjectSearchResults {
        let read = {
            if paged {
                return try await self.base.searchSubjectPage(
                    query: query, filter: filter, locale: locale, after: cursor)
            }
            return try await self.base.searchSubjectResults(query: query)
        }
        if script.phase == .refresh, !didCompleteInitialLoad {
            let results = try await read()
            didCompleteInitialLoad = true
            return results
        }
        guard !didCompleteScriptLifecycle, !isScriptAttemptInFlight else {
            let results = try await read()
            didCompleteInitialLoad = true
            return results
        }

        isScriptAttemptInFlight = true
        do {
            try await executeHermeticFixtureRead(
                surface: .subjectSearch,
                executor: executor,
                script: script
            )
            let results = try await read()
            isScriptAttemptInFlight = false
            didCompleteScriptLifecycle = true
            didCompleteInitialLoad = true
            return results
        } catch {
            isScriptAttemptInFlight = false
            throw error
        }
    }
}

private enum UITestSubjectBeggarRelationshipsScenario: String, Sendable {
    case loading
    case serverErrorOnce
}

private actor UITestSubjectBrowserRepository: SubjectCatalogRepositoryProtocol,
    SearchRepositoryProtocol,
    SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol {
    let fixture: UITestSubjectFixture
    private let resurrectionState: UITestAssignmentResurrectionStateStore
    private let beggarRelationshipsScenario: UITestSubjectBeggarRelationshipsScenario?
    private let accountProjection: UITestFixtureAccountProjectionStore?
    private let paginator = SubjectSearchPaginator()
    private var didFailOfflineSearch = false
    private var didFailBeggarRelationships = false

    init(
        fixture: UITestSubjectFixture,
        resurrectionState: UITestAssignmentResurrectionStateStore,
        beggarRelationshipsScenario: UITestSubjectBeggarRelationshipsScenario? = nil,
        accountProjection: UITestFixtureAccountProjectionStore? = nil
    ) {
        self.fixture = fixture
        self.resurrectionState = resurrectionState
        self.beggarRelationshipsScenario = beggarRelationshipsScenario
        self.accountProjection = accountProjection
    }

    private func projectedSubjects() async throws -> [SubjectSnapshot] {
        let subjects = try await accountProjection?.snapshot().subjects ?? fixture.subjects
        return resurrectedSubjects(subjects)
    }

    private func resurrectedSubjects(_ subjects: [SubjectSnapshot]) -> [SubjectSnapshot] {
        subjects.map { subject in
            guard subject.id == 308,
                  resurrectionState.contains(
                    UITestAssignmentResurrectionState.acceptedAssignmentID
                  ) else {
                return subject
            }
            var resurrectedSubject = subject
            resurrectedSubject.catalogState = .inReviews
            return resurrectedSubject
        }
    }

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        if fixture.catalogDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: fixture.catalogDelayNanoseconds)
        }
        if await fixture.catalogState.shouldFail(
            beforeSuccess: fixture.catalogFailuresBeforeSuccess
        ) {
            throw NetworkError.noConnection
        }
        return try await projectedSubjects().filter { level == nil || $0.level == level }
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        fixture.lastSyncDate
    }

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        let normalized = query.lowercased()
        if normalized == "offline-fixture", !didFailOfflineSearch {
            didFailOfflineSearch = true
            throw NetworkError.noConnection
        }
        return try await projectedSubjects().filter { subject in
            let searchableValues = [subject.characters, subject.slug]
                .compactMap { $0?.lowercased() }
                + subject.meanings.map { $0.meaning.lowercased() }
                + subject.auxiliaryMeanings.map { $0.meaning.lowercased() }
                + subject.readings.map { $0.reading.lowercased() }
                + subject.partsOfSpeech.map { $0.lowercased() }
            return searchableValues.contains { $0.contains(normalized) }
        }
    }

    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        let matchingSubjects = try await searchSubjects(query: query)
        return SubjectSearchResults(
            subjects: Array(matchingSubjects.prefix(500)),
            totalCount: matchingSubjects.count
        )
    }

    func searchSubjectResults(query: String, filter: SubjectSearchFilter) async throws -> SubjectSearchResults {
        guard filter != .all else { return try await searchSubjectResults(query: query) }
        return try SubjectSearchMatcher.results(in: await searchSubjects(query: query), query: query, filter: filter)
    }

    func searchSubjectPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                           after cursor: SubjectSearchCursor?) async throws -> SubjectSearchResults {
        if query.lowercased() == "offline-fixture", !didFailOfflineSearch {
            didFailOfflineSearch = true
            throw NetworkError.noConnection
        }
        let account = try await accountProjection?.snapshot()
        let subjects = resurrectedSubjects(account?.subjects ?? fixture.subjects)
        let projection = try SubjectSearchProjection(subjects: subjects, assignments: account?.assignments ?? [])
        return try await paginator.page(in: projection, query: query, filter: filter, locale: locale, after: cursor)
    }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        guard fixture.returnsDetail else { return nil }
        return try await projectedSubjects().first { $0.id == id }
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        let isBeggarRelationshipRequest = !Set(ids).isDisjoint(with: [316, 317, 318, 319])
        if isBeggarRelationshipRequest {
            switch beggarRelationshipsScenario {
            case .loading:
                try await Task.sleep(nanoseconds: 8_000_000_000)
            case .serverErrorOnce where !didFailBeggarRelationships:
                didFailBeggarRelationships = true
                throw NetworkError.serverError(statusCode: 503)
            case .serverErrorOnce, nil:
                break
            }
        }
        let requestedIDs = Set(ids)
        return try await projectedSubjects().filter { requestedIDs.contains($0.id) }
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        let requestedIDs = Set(ids)
        return try await projectedSubjects().filter { requestedIDs.contains($0.id) }
    }
}

private enum UITestInitialLessonStudyMaterials {
    static func snapshot(subjectID: Int) -> StudyMaterialSnapshot? {
        switch subjectID {
        case 100:
            StudyMaterialSnapshot(
                subjectID: subjectID,
                meaningNote: "Picture the ground beneath the line.",
                readingNote: nil,
                meaningSynonyms: ["Floor"],
                updatedAt: UITestDashboardFixture.now
            )
        case 101:
            StudyMaterialSnapshot(
                subjectID: subjectID,
                meaningNote: "Think of the school gate.",
                readingNote: "Recall the school bell saying こう.",
                meaningSynonyms: ["Academy"],
                updatedAt: UITestDashboardFixture.now
            )
        case 102:
            StudyMaterialSnapshot(
                subjectID: subjectID,
                meaningNote: "Connect the two school kanji.",
                readingNote: "Listen for the small っ in がっこう.",
                meaningSynonyms: ["Educational Institution"],
                updatedAt: UITestDashboardFixture.now
            )
        default:
            nil
        }
    }
}

actor UITestSubjectStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    private let isolation: FixtureIsolationBoundary
    private let defaults: UserDefaults
    private let storagePrefix: String
    private let generation: SubjectStudyMaterialMutationGeneration

    init(
        isolation: FixtureIsolationBoundary,
        defaults: UserDefaults,
        storagePrefix: String,
        generation: SubjectStudyMaterialMutationGeneration
    ) {
        self.isolation = isolation
        self.defaults = defaults
        self.storagePrefix = storagePrefix
        self.generation = generation
    }

    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {}

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        let accepted: SubjectStudyMaterialMutationResult? = try generation.withCurrent {
            guard let data = defaults.data(forKey: storageKey(subjectID: subjectID)) else {
                return nil
            }
            return try? JSONDecoder().decode(
                SubjectStudyMaterialMutationResult.self,
                from: data
            )
        }
        if let accepted { return accepted.snapshot }
        // Both readers use the same initial lesson material, but an accepted
        // empty edit above must never fall back to these defaults.
        if let initial = UITestInitialLessonStudyMaterials.snapshot(subjectID: subjectID) {
            return initial
        }
        guard subjectID == 301 else { return nil }
        return StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: "Picture a familiar room.",
            readingNote: "Say へや aloud.",
            meaningSynonyms: ["Chamber"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        try generation.withCurrent {
            isolation.recordMutation(
                kind: .studyMaterialUpdate,
                targetID: String(subjectID),
                payload: [
                    "meaningNote": meaningNote ?? "",
                    "readingNote": readingNote ?? "",
                    "meaningSynonyms": meaningSynonyms.joined(separator: "|")
                ],
                result: .succeeded
            )
        }
        let result = SubjectStudyMaterialMutationResult(
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: subjectID,
                meaningNote: meaningNote,
                readingNote: readingNote,
                meaningSynonyms: meaningSynonyms
            ),
            updatedAt: Date(timeIntervalSince1970: 2)
        )
        try persistAccepted(result)
        return result.snapshot
    }

    func persistAccepted(_ result: SubjectStudyMaterialMutationResult) throws {
        guard let data = try? JSONEncoder().encode(result) else {
            preconditionFailure("Fixture Study Material result must be encodable.")
        }
        try generation.withCurrent {
            defaults.set(data, forKey: storageKey(subjectID: result.payload.subjectID))
        }
    }

    func acceptedResult(
        subjectID: Int
    ) throws -> SubjectStudyMaterialMutationResult? {
        try generation.withCurrent {
            guard let data = defaults.data(forKey: storageKey(subjectID: subjectID)) else {
                return nil
            }
            return try JSONDecoder().decode(SubjectStudyMaterialMutationResult.self, from: data)
        }
    }

    private func storageKey(subjectID: Int) -> String {
        "\(storagePrefix).subject.\(subjectID)"
    }
}

private enum UITestSubjectStudyMaterialMutationScenario: Equatable, Sendable {
    case success
    case requestNotSentOnce
    case rateLimitedOnce
    case serverErrorOnce
    case responseLostAccepted
    case responseLostNotAccepted
    case responseLostUnknown
    case holdFirstRequest
    case acceptedCleanupFailsOnce
    case corruptLedger
}

private actor UITestSubjectStudyMaterialMutationStore:
    SubjectStudyMaterialMutationStoreProtocol
{
    private let defaults: UserDefaults
    private let key: String
    private let isCorrupt: Bool
    private let failsAcceptedCleanupOnce: Bool
    private let generation: SubjectStudyMaterialMutationGeneration

    init(
        defaults: UserDefaults,
        key: String,
        isCorrupt: Bool,
        failsAcceptedCleanupOnce: Bool,
        generation: SubjectStudyMaterialMutationGeneration
    ) {
        self.defaults = defaults
        self.key = key
        self.isCorrupt = isCorrupt
        self.failsAcceptedCleanupOnce = failsAcceptedCleanupOnce
        self.generation = generation
    }

    func loadTransaction() throws -> SubjectStudyMaterialMutationTransaction? {
        try generation.withCurrent {
            try loadTransactionWhileCurrent()
        }
    }

    func saveTransaction(_ transaction: SubjectStudyMaterialMutationTransaction) throws {
        try generation.withCurrent {
            if let existing = try loadTransactionWhileCurrent(),
               existing.attempt != transaction.attempt {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            defaults.set(try JSONEncoder().encode(transaction), forKey: key)
        }
    }

    func clearTransaction(id: String) throws {
        try generation.withCurrent {
            guard let transaction = try loadTransactionWhileCurrent() else { return }
            guard transaction.attempt.id == id else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            let cleanupFailureKey = "\(key).acceptedCleanupDidFail"
            if failsAcceptedCleanupOnce,
               case .accepted = transaction.phase,
               !defaults.bool(forKey: cleanupFailureKey) {
                defaults.set(true, forKey: cleanupFailureKey)
                throw SubjectStudyMaterialMutationLocalError.corruptLedger
            }
            defaults.removeObject(forKey: key)
        }
    }

    private func loadTransactionWhileCurrent() throws -> SubjectStudyMaterialMutationTransaction? {
        guard !isCorrupt else { throw SubjectStudyMaterialMutationLocalError.corruptLedger }
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(
                SubjectStudyMaterialMutationTransaction.self,
                from: data
            )
        } catch {
            throw SubjectStudyMaterialMutationLocalError.corruptLedger
        }
    }
}

private actor UITestSubjectStudyMaterialMutationGateway:
    SubjectStudyMaterialMutationWriterProtocol,
    SubjectStudyMaterialMutationReconcilerProtocol
{
    private let scenario: UITestSubjectStudyMaterialMutationScenario
    private let isolation: FixtureIsolationBoundary
    private let defaults: UserDefaults
    private let stateKey: String
    private let clock: UITestElapsedDashboardClock
    private let materialRepository: UITestSubjectStudyMaterialRepository
    private let generation: SubjectStudyMaterialMutationGeneration

    init(
        scenario: UITestSubjectStudyMaterialMutationScenario,
        isolation: FixtureIsolationBoundary,
        defaults: UserDefaults,
        stateKey: String,
        clock: UITestElapsedDashboardClock,
        materialRepository: UITestSubjectStudyMaterialRepository,
        generation: SubjectStudyMaterialMutationGeneration
    ) {
        self.scenario = scenario
        self.isolation = isolation
        self.defaults = defaults
        self.stateKey = stateKey
        self.clock = clock
        self.materialRepository = materialRepository
        self.generation = generation
    }

    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult {
        let submitCountKey = "\(stateKey).submitCount"
        let submitCount = try generation.withCurrent {
            let submitCount = defaults.integer(forKey: submitCountKey) + 1
            defaults.set(submitCount, forKey: submitCountKey)
            return submitCount
        }
        let payload = recorderPayload(for: attempt)

        switch scenario {
        case .requestNotSentOnce where submitCount == 1:
            try recordMutation(attempt: attempt, payload: payload, result: .failed("request-not-sent"))
            throw SubjectStudyMaterialMutationError.requestNotSent
        case .rateLimitedOnce where submitCount == 1:
            try recordMutation(attempt: attempt, payload: payload, result: .failed("rate-limited"))
            throw SubjectStudyMaterialMutationError.rateLimited(retryAfter: 3)
        case .serverErrorOnce where submitCount == 1:
            try recordMutation(
                attempt: attempt,
                payload: payload,
                result: .failed("server-503-response-unknown")
            )
            throw SubjectStudyMaterialMutationError.server(statusCode: 503)
        case .responseLostAccepted where submitCount == 1:
            try await materialRepository.persistAccepted(result(for: attempt))
            try recordMutation(
                attempt: attempt,
                payload: payload,
                result: .acceptedResponseLost(attempt.id)
            )
            throw SubjectStudyMaterialMutationError.responseLost
        case .responseLostNotAccepted where submitCount == 1,
             .responseLostUnknown where submitCount == 1:
            try recordMutation(attempt: attempt, payload: payload, result: .failed("response-lost"))
            throw SubjectStudyMaterialMutationError.responseLost
        case .holdFirstRequest where submitCount == 1:
            try recordMutation(
                attempt: attempt,
                payload: payload,
                result: .failed("held-for-interruption")
            )
            try await Task.sleep(nanoseconds: 60_000_000_000)
            try generation.requireCurrent()
            throw SubjectStudyMaterialMutationError.responseLost
        case .success, .acceptedCleanupFailsOnce, .corruptLedger,
             .requestNotSentOnce, .rateLimitedOnce, .serverErrorOnce,
             .responseLostAccepted, .responseLostNotAccepted,
            .responseLostUnknown, .holdFirstRequest:
            let acceptedResult = result(for: attempt)
            try await materialRepository.persistAccepted(acceptedResult)
            try recordMutation(attempt: attempt, payload: payload, result: .succeeded)
            return acceptedResult
        }
    }

    func reconcileStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationReconciliation {
        try generation.withCurrent {
            isolation.recordEvent(FixtureIsolationEvent(
                kind: .studyMaterialReconciliation,
                subjectID: attempt.payload.subjectID,
                resource: attempt.id
            ))
        }
        switch scenario {
        case .responseLostAccepted:
            guard let persisted = try await materialRepository.acceptedResult(
                subjectID: attempt.payload.subjectID
            ), persisted.payload == attempt.payload else {
                return .unknown
            }
            return .accepted(persisted)
        case .responseLostNotAccepted:
            return .notAccepted
        case .responseLostUnknown, .serverErrorOnce, .holdFirstRequest:
            return .unknown
        case .success, .requestNotSentOnce, .rateLimitedOnce,
             .acceptedCleanupFailsOnce, .corruptLedger:
            return .unknown
        }
    }

    private func result(
        for attempt: SubjectStudyMaterialMutationAttempt
    ) -> SubjectStudyMaterialMutationResult {
        SubjectStudyMaterialMutationResult(
            payload: attempt.payload,
            updatedAt: clock.currentDate()
        )
    }

    private func recordMutation(
        attempt: SubjectStudyMaterialMutationAttempt,
        payload: [String: String],
        result: FixtureMutationResult
    ) throws {
        try generation.withCurrent {
            isolation.recordMutation(
                kind: .studyMaterialUpdate,
                targetID: String(attempt.payload.subjectID),
                payload: payload,
                result: result
            )
        }
    }

    private func recorderPayload(
        for attempt: SubjectStudyMaterialMutationAttempt
    ) -> [String: String] {
        [
            "operationID": attempt.id,
            "createdAt": String(attempt.createdAt.timeIntervalSince1970),
            "meaningNote": attempt.payload.meaningNote ?? "",
            "readingNote": attempt.payload.readingNote ?? "",
            "meaningSynonyms": attempt.payload.meaningSynonyms.joined(separator: "|")
        ]
    }
}

final class UITestSubjectStudyMaterialMutationRuntime: @unchecked Sendable {
    struct Dependencies: Sendable {
        let repository: UITestSubjectStudyMaterialRepository
        let store: any SubjectStudyMaterialMutationStoreProtocol
        let saveCoordinator: SubjectStudyMaterialSaveCoordinator
        let gateway: any SubjectStudyMaterialMutationWriterProtocol &
            SubjectStudyMaterialMutationReconcilerProtocol
    }

    let clock: UITestElapsedDashboardClock

    private let lock = NSLock()
    private let runID: String
    private let sessionEpoch = UUID().uuidString
    private let defaults: UserDefaults
    private let scenario: UITestSubjectStudyMaterialMutationScenario
    private let isolation: FixtureIsolationBoundary
    private var generation = SubjectStudyMaterialMutationGeneration()
    private var dependenciesBySubjectID: [Int: Dependencies] = [:]
    private var operationCounters: [Int: Int] = [:]

    fileprivate init(
        runID: String,
        defaults: UserDefaults,
        scenario: UITestSubjectStudyMaterialMutationScenario,
        isolation: FixtureIsolationBoundary,
        clock: UITestElapsedDashboardClock
    ) {
        self.runID = runID
        self.defaults = defaults
        self.scenario = scenario
        self.isolation = isolation
        self.clock = clock
    }

    func dependencies(subjectID: Int) -> Dependencies {
        lock.lock()
        defer { lock.unlock() }
        if let dependencies = dependenciesBySubjectID[subjectID] {
            return dependencies
        }
        let key = "\(AppContainer.fixtureSubjectStudyMaterialMutationKey).subject.\(subjectID)"
        let repository = UITestSubjectStudyMaterialRepository(
            isolation: isolation,
            defaults: defaults,
            storagePrefix: "\(AppContainer.fixtureSubjectStudyMaterialMutationKey).acceptedMaterial",
            generation: generation
        )
        let store = UITestSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: key,
            isCorrupt: scenario == .corruptLedger,
            failsAcceptedCleanupOnce: scenario == .acceptedCleanupFailsOnce,
            generation: generation
        )
        let gateway = UITestSubjectStudyMaterialMutationGateway(
            scenario: scenario,
            isolation: isolation,
            defaults: defaults,
            stateKey:
                "\(AppContainer.fixtureSubjectStudyMaterialMutationKey).gateway.subject.\(subjectID)",
            clock: clock,
            materialRepository: repository,
            generation: generation
        )
        let dependencies = Dependencies(
            repository: repository,
            store: store,
            saveCoordinator: generation.saveCoordinator(subjectID: subjectID),
            gateway: gateway
        )
        dependenciesBySubjectID[subjectID] = dependencies
        return dependencies
    }

    func nextOperationID(subjectID: Int) -> String {
        lock.lock()
        defer { lock.unlock() }
        let next = operationCounters[subjectID, default: 0] + 1
        operationCounters[subjectID] = next
        return "fixture-\(runID)-session-\(sessionEpoch)-subject-\(subjectID)-mutation-\(next)"
    }

    func invalidateAccountGeneration() {
        lock.lock()
        generation.invalidate()
        generation = SubjectStudyMaterialMutationGeneration()
        dependenciesBySubjectID.removeAll()
        lock.unlock()
    }

    func currentGeneration() -> SubjectStudyMaterialMutationGeneration {
        lock.lock()
        defer { lock.unlock() }
        return generation
    }
}

private func resolveSubjectStudyMaterialMutationScenario(
    arguments: [String]
) -> UITestSubjectStudyMaterialMutationScenario {
    let candidates: [UITestSubjectStudyMaterialMutationScenario?] = [
        arguments.contains("-FixtureSubjectStudyMaterialOfflineOnce")
            ? .requestNotSentOnce : nil,
        arguments.contains("-FixtureSubjectStudyMaterialRateLimitedOnce")
            ? .rateLimitedOnce : nil,
        arguments.contains("-FixtureSubjectStudyMaterialServerErrorOnce")
            ? .serverErrorOnce : nil,
        arguments.contains("-FixtureSubjectStudyMaterialResponseLostAcceptedOnce")
            ? .responseLostAccepted : nil,
        arguments.contains("-FixtureSubjectStudyMaterialResponseLostNotAcceptedOnce")
            ? .responseLostNotAccepted : nil,
        arguments.contains("-FixtureSubjectStudyMaterialResponseLostUnknown")
            ? .responseLostUnknown : nil,
        arguments.contains("-FixtureSubjectStudyMaterialHoldFirstRequest")
            ? .holdFirstRequest : nil,
        arguments.contains("-FixtureSubjectStudyMaterialAcceptedCleanupFailsOnce")
            ? .acceptedCleanupFailsOnce : nil,
        arguments.contains("-FixtureSubjectStudyMaterialCorruptLedger")
            ? .corruptLedger : nil
    ]
    let matches = candidates.compactMap { $0 }
    precondition(
        matches.count <= 1,
        "Choose at most one Subject Study Material mutation fixture scenario."
    )
    return matches.first ?? .success
}

enum UITestAssignmentResurrectionScript: Equatable, Sendable {
    case offlineOnce
    case rateLimitedOnce

    static func resolve(arguments: [String]) -> Self? {
        let mappings: [(String, Self)] = [
            ("-FixtureAssignmentResurrectionOfflineOnce", .offlineOnce),
            ("-FixtureAssignmentResurrectionRateLimitedOnce", .rateLimitedOnce)
        ]
        let matches = mappings.compactMap { arguments.contains($0.0) ? $0.1 : nil }
        precondition(
            matches.count <= 1,
            "Fixture Assignment resurrection accepts only one failure script."
        )
        return matches.first
    }
}

private enum UITestAssignmentResurrectionState {
    static let storageKey = "SubjectResurrection.resurrectedAssignmentIDs"
    static let acceptedAssignmentID = 2_308
    static let scriptConsumedKey = "SubjectResurrection.scriptConsumed"
    static let pendingAssignmentIDKey = "SubjectResurrection.pendingAssignmentID"
    static let retryDeadlineKey = "SubjectResurrection.retryDeadline"
}

fileprivate final class UITestAssignmentResurrectionStateStore: @unchecked Sendable {
    private static let lock = NSLock()
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func contains(_ assignmentID: Int) -> Bool {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return assignmentIDs().contains(assignmentID)
    }

    func insert(_ assignmentID: Int) throws -> Bool {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        var assignmentIDs = assignmentIDs()
        let insertion = assignmentIDs.insert(assignmentID)
        if insertion.inserted {
            defaults.set(
                try JSONEncoder().encode(assignmentIDs),
                forKey: UITestAssignmentResurrectionState.storageKey
            )
        }
        return insertion.inserted
    }

    func consumeScriptIfNeeded(
        pendingAssignmentID: Int,
        retryDeadline: Date?
    ) -> Bool {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard !defaults.bool(forKey: UITestAssignmentResurrectionState.scriptConsumedKey) else {
            return false
        }
        defaults.set(true, forKey: UITestAssignmentResurrectionState.scriptConsumedKey)
        defaults.set(
            pendingAssignmentID,
            forKey: UITestAssignmentResurrectionState.pendingAssignmentIDKey
        )
        if let retryDeadline {
            defaults.set(retryDeadline, forKey: UITestAssignmentResurrectionState.retryDeadlineKey)
        }
        return true
    }

    func pendingAssignmentID() -> Int? {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard let number = defaults.object(
            forKey: UITestAssignmentResurrectionState.pendingAssignmentIDKey
        ) as? NSNumber else {
            return nil
        }
        return number.intValue
    }

    func retryDeadline() -> Date? {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return defaults.object(
            forKey: UITestAssignmentResurrectionState.retryDeadlineKey
        ) as? Date
    }

    func clearPendingMutation() {
        Self.lock.lock()
        defaults.removeObject(forKey: UITestAssignmentResurrectionState.pendingAssignmentIDKey)
        defaults.removeObject(forKey: UITestAssignmentResurrectionState.retryDeadlineKey)
        Self.lock.unlock()
    }

    private func assignmentIDs() -> Set<Int> {
        guard let data = defaults.data(forKey: UITestAssignmentResurrectionState.storageKey),
              let assignmentIDs = try? JSONDecoder().decode(Set<Int>.self, from: data) else {
            return []
        }
        return assignmentIDs
    }
}

enum FixtureMutationContractError: Error, Equatable, LocalizedError {
    case unsupportedAssignment(Int)
    case conflictingIdempotencyPayload
    case corruptIdempotencyEnvelope

    var errorDescription: String? {
        switch self {
        case .unsupportedAssignment:
            return "This assignment is not available in the deterministic fixture."
        case .conflictingIdempotencyPayload:
            return "The retry payload conflicts with the already accepted fixture mutation."
        case .corruptIdempotencyEnvelope:
            return "The saved fixture mutation envelope is damaged and must be reset explicitly."
        }
    }
}

actor UITestAssignmentResurrectionRepository: SubjectResurrectionRepositoryProtocol {
    private let stateStore: UITestAssignmentResurrectionStateStore
    private let isolation: FixtureIsolationBoundary
    private let script: UITestAssignmentResurrectionScript?
    private let now: @Sendable () -> Date

    fileprivate init(
        stateStore: UITestAssignmentResurrectionStateStore,
        isolation: FixtureIsolationBoundary,
        script: UITestAssignmentResurrectionScript?,
        now: @escaping @Sendable () -> Date
    ) {
        self.stateStore = stateStore
        self.isolation = isolation
        self.script = script
        self.now = now
    }

    func resurrect(assignmentID: Int) async throws -> AssignmentSnapshot {
        try enforcePendingMutation(assignmentID: assignmentID)

        guard assignmentID == UITestAssignmentResurrectionState.acceptedAssignmentID else {
            isolation.recordMutation(
                kind: .assignmentResurrection,
                targetID: String(assignmentID),
                payload: ["contractVersion": "1"],
                result: .failed("unsupportedAssignment")
            )
            throw FixtureMutationContractError.unsupportedAssignment(assignmentID)
        }

        let scriptedRetryDeadline = script == .rateLimitedOnce
            ? now().addingTimeInterval(3)
            : nil
        if let script,
           stateStore.consumeScriptIfNeeded(
               pendingAssignmentID: assignmentID,
               retryDeadline: scriptedRetryDeadline
           ) {
            switch script {
            case .offlineOnce:
                isolation.recordMutation(
                    kind: .assignmentResurrection,
                    targetID: String(assignmentID),
                    payload: ["contractVersion": "1"],
                    result: .failed("noConnection")
                )
                throw NetworkError.noConnection
            case .rateLimitedOnce:
                isolation.recordMutation(
                    kind: .assignmentResurrection,
                    targetID: String(assignmentID),
                    payload: ["contractVersion": "1"],
                    result: .failed("rateLimited")
                )
                throw NetworkError.rateLimited(retryAfter: 3)
            }
        }

        // Another reconstructed repository may have consumed the one-shot script
        // after the first check but before this actor reached the atomic store.
        try enforcePendingMutation(assignmentID: assignmentID)

        let result: FixtureMutationResult = try stateStore.insert(assignmentID)
            ? .succeeded
            : .deduplicated
        stateStore.clearPendingMutation()
        isolation.recordMutation(
            kind: .assignmentResurrection,
            targetID: String(assignmentID),
            payload: ["contractVersion": "1"],
            result: result
        )
        return Self.resurrectedAssignment()
    }

    private func enforcePendingMutation(assignmentID: Int) throws {
        if let pendingAssignmentID = stateStore.pendingAssignmentID() {
            guard pendingAssignmentID == assignmentID else {
                isolation.recordMutation(
                    kind: .assignmentResurrection,
                    targetID: String(assignmentID),
                    payload: ["contractVersion": "1"],
                    result: .failed("conflictingIdempotencyPayload")
                )
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
            if let retryDeadline = stateStore.retryDeadline(),
               retryDeadline > now() {
                isolation.recordMutation(
                    kind: .assignmentResurrection,
                    targetID: String(assignmentID),
                    payload: ["contractVersion": "1"],
                    result: .failed("rateLimited")
                )
                throw NetworkError.rateLimited(
                    retryAfter: max(1, Int(ceil(retryDeadline.timeIntervalSince(now()))))
                )
            }
        }
    }

    private static func resurrectedAssignment() -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: UITestAssignmentResurrectionState.acceptedAssignmentID,
            subjectID: 308,
            subjectType: .radical,
            srsStage: 1,
            availableAt: UITestDashboardFixture.now.addingTimeInterval(4 * 60 * 60),
            unlockedAt: UITestDashboardFixture.now.addingTimeInterval(-14 * 86_400),
            startedAt: UITestDashboardFixture.now.addingTimeInterval(-12 * 86_400),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
    }
}

private struct UITestSubjectProgressRepository: SubjectProgressRepositoryProtocol {
    let now: Date
    let resurrectionState: UITestAssignmentResurrectionStateStore
    var accountProjection: UITestFixtureAccountProjectionStore? = nil

    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        if let accountProjection {
            return try await accountProjection.snapshot().assignments.first {
                $0.subjectID == subjectID
            }
        }
        let isBurnedRadical = subjectID == 308
        if isBurnedRadical,
           resurrectionState.contains(UITestAssignmentResurrectionState.acceptedAssignmentID) {
            return AssignmentSnapshot(
                id: UITestAssignmentResurrectionState.acceptedAssignmentID,
                subjectID: subjectID,
                subjectType: .radical,
                srsStage: 1,
                availableAt: now.addingTimeInterval(4 * 60 * 60),
                unlockedAt: now.addingTimeInterval(-14 * 86_400),
                startedAt: now.addingTimeInterval(-12 * 86_400),
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
        return AssignmentSnapshot(
            id: 2_000 + subjectID,
            subjectID: subjectID,
            subjectType: isBurnedRadical ? .radical : .vocabulary,
            srsStage: isBurnedRadical ? 9 : 5,
            availableAt: isBurnedRadical ? nil : now.addingTimeInterval(4 * 60 * 60),
            unlockedAt: now.addingTimeInterval(-14 * 86_400),
            startedAt: now.addingTimeInterval(-12 * 86_400),
            passedAt: now.addingTimeInterval(-10 * 86_400),
            burnedAt: isBurnedRadical ? now.addingTimeInterval(-2 * 86_400) : nil,
            hidden: false
        )
    }
}

private struct UITestSubjectStatisticsRepository: SubjectStatisticsRepositoryProtocol {
    var accountProjection: UITestFixtureAccountProjectionStore? = nil

    func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData? {
        if let accountProjection {
            return try await accountProjection.accountAndReviewStatistics().statistics?.first {
                $0.subjectID == subjectID
            }
        }
        guard subjectID == 302 else { return nil }
        return ReviewStatisticData(
            createdAt: Date(timeIntervalSince1970: 1),
            subjectID: subjectID,
            subjectType: .kanji,
            meaningCorrect: 12,
            meaningIncorrect: 2,
            meaningMaxStreak: 5,
            meaningCurrentStreak: 5,
            readingCorrect: 6,
            readingIncorrect: 0,
            readingMaxStreak: 6,
            readingCurrentStreak: 6,
            percentageCorrect: 90,
            hidden: false
        )
    }
}

struct UITestReviewEntry: Sendable {
    let assignment: AssignmentSnapshot
    let subject: SubjectSnapshot
    var meaningSynonyms: [String] = []
    var staleMeaningSynonyms: [String] = []
}

struct UITestReviewFixture: Sendable {
    var assignment: AssignmentSnapshot
    var subject: SubjectSnapshot
    var entries: [UITestReviewEntry]? = nil
    var meaningSynonyms: [String] = []
    var staleMeaningSynonyms: [String] = []
    var studyMaterialSyncFailuresBeforeSuccess: Int = 0
    var queueCount: Int = 1
    var startFailuresBeforeSuccess: Int = 0
    var startFailure: NetworkError = .noConnection
    var startDelayNanoseconds: UInt64 = 0
    var submissionFailuresBeforeSuccess: Int = 0
    var submissionResponseLossesAfterAcceptance: Int = 0
    var submissionFailure: NetworkError = .noConnection
    var answerPersistenceFailuresBeforeSuccess: Int = 0
    var reconciliationOutcome: UITestReviewReconciliationOutcome = .unknown
    var returnsIncoherentAcceptedResult = false
    var terminateAfterAcceptedFinalization = false
    let startState = UITestReviewStartState()

    var queueEntries: [UITestReviewEntry] {
        if let entries { return entries }
        return (0..<queueCount).map { offset in
            UITestReviewEntry(
                assignment: AssignmentSnapshot(
                    id: assignment.id + offset,
                    subjectID: assignment.subjectID,
                    subjectType: assignment.subjectType,
                    srsStage: assignment.srsStage,
                    availableAt: assignment.availableAt,
                    unlockedAt: assignment.unlockedAt,
                    startedAt: assignment.startedAt,
                    passedAt: assignment.passedAt,
                    burnedAt: assignment.burnedAt,
                    hidden: assignment.hidden
                ),
                subject: subject,
                meaningSynonyms: meaningSynonyms,
                staleMeaningSynonyms: staleMeaningSynonyms
            )
        }
    }

    // Missing identities in historical one-item probe rows are unambiguous.
    // Never reinterpret them as the first entry of a multi-subject account.
    var legacyIdentityEntry: UITestReviewEntry? {
        guard entries == nil, queueCount == 1 else { return nil }
        return queueEntries.first
    }
}

enum UITestReviewReconciliationOutcome: Sendable {
    case notAccepted
    case unknown
}

actor UITestReviewStartState {
    private var failureCount = 0
    private(set) var attemptCount = 0

    func shouldFail(
        beforeSuccess failureLimit: Int,
        accountProjection: UITestFixtureAccountProjectionStore? = nil
    ) async throws -> Bool {
        attemptCount += 1
        if let persistedDecision = try await accountProjection?.consumeQueueStartRateLimit() {
            return persistedDecision
        }
        guard failureCount < failureLimit else { return false }
        failureCount += 1
        return true
    }
}

private struct UITestPendingReviewState: Codable, Sendable {
    let assignmentID: Int?
    let subjectID: Int?
    let subjectType: String?
    let hasReadings: Bool?
    let meaningCompleted: Bool
    let readingCompleted: Bool
    let incorrectMeaningAnswers: Int
    let incorrectReadingAnswers: Int
    let updatedAt: Date
    let originalAvailableAt: Date?
    let originalSRSStage: Int?

    init(
        assignmentID: Int? = nil,
        subjectID: Int? = nil,
        subjectType: String? = nil,
        hasReadings: Bool? = nil,
        meaningCompleted: Bool,
        readingCompleted: Bool,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        updatedAt: Date,
        originalAvailableAt: Date? = nil,
        originalSRSStage: Int? = nil
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.hasReadings = hasReadings
        self.meaningCompleted = meaningCompleted
        self.readingCompleted = readingCompleted
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
        self.updatedAt = updatedAt
        self.originalAvailableAt = originalAvailableAt
        self.originalSRSStage = originalSRSStage
    }

    init(_ snapshot: PendingReviewSnapshot) {
        self.init(
            assignmentID: snapshot.assignmentID,
            subjectID: snapshot.subjectID,
            subjectType: snapshot.subjectType,
            hasReadings: snapshot.hasReadings,
            meaningCompleted: snapshot.meaningCompleted,
            readingCompleted: snapshot.readingCompleted,
            incorrectMeaningAnswers: snapshot.incorrectMeaningAnswers,
            incorrectReadingAnswers: snapshot.incorrectReadingAnswers,
            updatedAt: snapshot.updatedAt,
            originalAvailableAt: snapshot.originalAvailableAt,
            originalSRSStage: snapshot.originalSRSStage
        )
    }

    func snapshot(fixture: UITestReviewFixture?) -> PendingReviewSnapshot? {
        let legacy = fixture?.legacyIdentityEntry
        guard let assignmentID = assignmentID ?? legacy?.assignment.id,
              let subjectID = subjectID ?? legacy?.subject.id,
              let subjectType = subjectType ?? legacy?.assignment.subjectType.rawValue,
              let hasReadings = hasReadings ?? legacy?.subject.hasReadings else {
            return nil
        }
        return PendingReviewSnapshot(
            assignmentID: assignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            hasReadings: hasReadings,
            meaningCompleted: meaningCompleted,
            readingCompleted: readingCompleted,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            updatedAt: updatedAt,
            originalAvailableAt: originalAvailableAt,
            originalSRSStage: originalSRSStage
        )
    }

    func resolvedAssignmentID(fixture: UITestReviewFixture?) -> Int? {
        assignmentID ?? fixture?.legacyIdentityEntry?.assignment.id
    }
}

private struct UITestActiveQueueState: Codable, Sendable {
    let assignmentID: Int
    let subjectID: Int
    let subjectType: String
    let questionType: String

    init(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        questionType: String
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.questionType = questionType
    }

    init(_ snapshot: ActiveQueueItemSnapshot) {
        self.init(
            assignmentID: snapshot.assignmentID,
            subjectID: snapshot.subjectID,
            subjectType: snapshot.subjectType,
            questionType: snapshot.questionType
        )
    }

    var snapshot: ActiveQueueItemSnapshot {
        ActiveQueueItemSnapshot(
            assignmentID: assignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            questionType: questionType
        )
    }
}

private struct UITestReviewPersistenceState: Codable, Sendable {
    var pendingReviews: [UITestPendingReviewState]
    var activeQueue: [UITestActiveQueueState]
    var reviewMutations: [ReviewMutationSnapshot]
    var reviewSession: ReviewSessionSnapshot?
    var reviewQuarantines: [ReviewRecoveryQuarantine]
    var offlineReviewCompletions: [OfflineReviewCompletion]?

    var hasUnfinishedWork: Bool {
        reviewSession != nil || !pendingReviews.isEmpty || !reviewMutations.isEmpty || !activeQueue.isEmpty
            || !reviewQuarantines.isEmpty || (offlineReviewCompletions ?? []).contains { $0.syncStatus != .synced }
    }

    init(
        pendingReviews: [UITestPendingReviewState],
        activeQueue: [UITestActiveQueueState],
        reviewMutations: [ReviewMutationSnapshot] = [],
        reviewSession: ReviewSessionSnapshot? = nil,
        reviewQuarantines: [ReviewRecoveryQuarantine] = []
    ) {
        self.reviewQuarantines = reviewQuarantines
        offlineReviewCompletions = nil
        self.pendingReviews = pendingReviews
        self.activeQueue = activeQueue
        self.reviewMutations = reviewMutations
        self.reviewSession = reviewSession
    }

    private enum CodingKeys: String, CodingKey {
        case pendingReviews
        case activeQueue
        case reviewMutations
        case reviewSession
        case reviewQuarantines
        case offlineReviewCompletions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pendingReviews = try container.decodeIfPresent(
            [UITestPendingReviewState].self,
            forKey: .pendingReviews
        ) ?? []
        activeQueue = try container.decodeIfPresent(
            [UITestActiveQueueState].self,
            forKey: .activeQueue
        ) ?? []
        reviewMutations = try container.decodeIfPresent(
            [ReviewMutationSnapshot].self,
            forKey: .reviewMutations
        ) ?? []
        reviewSession = try container.decodeIfPresent(
            ReviewSessionSnapshot.self,
            forKey: .reviewSession
        )
        reviewQuarantines = try container.decodeIfPresent(
            [ReviewRecoveryQuarantine].self, forKey: .reviewQuarantines
        ) ?? []
        offlineReviewCompletions = try container.decodeIfPresent(
            [OfflineReviewCompletion].self, forKey: .offlineReviewCompletions
        )
    }

    mutating func transitionOfflineReview(
        _ expected: OfflineReviewCompletion, to status: OfflineReviewSyncStatus, fixture: UITestReviewFixture?
    ) throws -> Bool {
        guard let index = offlineReviewCompletions?.firstIndex(of: expected) else {
            throw ReviewMutationError.journalMismatch
        }
        if status == .unconfirmed {
            let id = expected.interval.assignmentID
            guard !pendingReviews.contains(where: { $0.resolvedAssignmentID(fixture: fixture) == id }),
                  !reviewMutations.contains(where: { $0.payload.assignmentID == id }),
                  offlineReviewCompletions?.contains(where: {
                      $0.interval == expected.interval && $0.id != expected.id
                  }) == false else { return false }
        }
        offlineReviewCompletions?[index] = expected.transitioning(to: status)
        return true
    }

    func quarantining(
        _ request: ReviewRecoveryQuarantineRequest, fixture: UITestReviewFixture?
    ) throws -> Self {
        let pending = pendingReviews.compactMap { $0.snapshot(fixture: fixture) }
        guard pending.count == pendingReviews.count else {
            throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
        }
        try request.validateDurableEvidence(
            session: reviewSession, pendingReviews: pending, mutations: reviewMutations,
            activeQueue: activeQueue.map(\.snapshot)
        )
        let encoder = JSONEncoder()
        let original = try reviewSession.map {
            ReviewRecoverySessionEvidence(
                version: $0.version, snapshotData: try encoder.encode($0), updatedAt: $0.savedAt
            )
        }
        let archive = try ReviewRecoveryQuarantine(
            request: request, originalSession: original,
            pendingReviews: pending.map(ReviewRecoveryPendingEvidence.init),
            mutations: reviewMutations.map {
                ReviewRecoveryMutationEvidence(
                    assignmentID: $0.payload.assignmentID, version: $0.version,
                    payloadData: try encoder.encode($0.payload), phase: $0.phase.rawValue,
                    acceptedResultData: try $0.acceptedResult.map { try encoder.encode($0) },
                    statusMessage: $0.statusMessage, retryAvailableAt: $0.retryAvailableAt, updatedAt: $0.updatedAt
                )
            },
            companionQueue: activeQueue.map {
                ReviewRecoveryCompanionEvidence(
                    id: "\($0.assignmentID)-\($0.questionType)", assignmentID: $0.assignmentID,
                    subjectID: $0.subjectID, subjectType: $0.subjectType, questionType: $0.questionType,
                    addedAt: .distantPast
                )
            }
        )
        var result = self
        let selected = request.selectedAssignmentIDs
        result.pendingReviews = pending.filter { !selected.contains($0.assignmentID) }
            .map(UITestPendingReviewState.init)
        result.activeQueue.removeAll { selected.contains($0.assignmentID) }
        result.reviewMutations.removeAll { selected.contains($0.payload.assignmentID) }
        if let retained = request.retainedPretransportMutation { result.reviewMutations.append(retained) }
        result.reviewSession = request.successorSession
        result.reviewQuarantines.append(archive)
        return result
    }
}

/// Explicit fixture lifetime statistics, independent of retained review events.
struct UITestFixtureReviewStatistics: Codable {
    let formatVersion: Int
    let records: [ReviewStatisticData]
}

/// One serialized, namespace-isolated fixture cache. Review finalization writes
/// assignment/history and the cleaned recovery journal in the same envelope.
/// The legacy server-acceptance ledgers are deliberately not read as client confirmation.
actor UITestFixtureAccountProjectionStore {
    enum StoreError: StudySessionUnavailableError {
        case legacyConfirmationUnavailable
        case studyProfileMismatch
        case accountAdmissionUnavailable
        case statisticsUnavailable
        case criticalStudyUnavailable

        var unavailableReason: String? {
            if case .criticalStudyUnavailable = self { return errorDescription }
            return nil
        }

        var errorDescription: String? {
            switch self {
            case .legacyConfirmationUnavailable:
                "This preserved fixture account predates confirmed cache publication. Its receipts cannot safely reconstruct the cache; use a new fixture namespace and retain this account for inspection."
            case .studyProfileMismatch:
                "This preserved fixture account uses a different study clock or predates its profile. Its dates cannot be reinterpreted; use a new fixture namespace and retain this account for inspection."
            case .accountAdmissionUnavailable:
                "This fixture account has missing or incompatible admitted state. Preserve its namespace; it cannot safely be reseeded."
            case .statisticsUnavailable:
                "This fixture account has missing or incompatible review statistics. Preserve its namespace; its lifetime history cannot safely be recreated."
            case .criticalStudyUnavailable:
                "This critical-items fixture supports initial statistics and read-only inspection only. Lessons and Reviews are unavailable until their confirmed statistics results are defined."
            }
        }
    }
    private struct Envelope: Codable {
        var account: HermeticFixtureAccountProjection
        var reviewStateData: Data?
        var studyProfile: UITestFixtureStudyProfile?
        var seedRevision: Int?
        var reviewStatistics: UITestFixtureReviewStatistics? = nil
    }

    private struct QueueStartRateLimitState: Codable {
        let formatVersion: Int
        let studyProfile: UITestFixtureStudyProfile
        let seedRevision: Int
        var consumed: Bool
    }

    private static let storageKey = "FixtureAccount.confirmedProjection.v1"
    private static let queueStartRateLimitKey = "FixtureAccount.reviewQueueStart429.v1"

    // Admission must not call load(), which can create an envelope for a fresh account.
    fileprivate static func storedReviewState(in defaults: UserDefaults) throws -> UITestReviewPersistenceState? {
        guard let value = defaults.object(forKey: storageKey) else { return nil }
        guard let data = value as? Data else { throw StoreError.accountAdmissionUnavailable }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard let review = envelope.reviewStateData else { return nil }
        return try JSONDecoder().decode(UITestReviewPersistenceState.self, from: review)
    }

    // Admission is synchronous and precedes all constructor metadata writers.
    // Serialize the domain check/write even if two callers request the same root.
    private static let initialAdmissionLock = NSLock()

    private let defaults: UserDefaults
    private let seed: HermeticFixtureAccountProjection
    private let studyProfile: UITestFixtureStudyProfile?
    private let requiredSeedRevision: Int?
    private let requiresQueueStartRateLimitState: Bool

    init(
        runID: String, seed: HermeticFixtureAccountProjection,
        studyProfile: UITestFixtureStudyProfile? = nil,
        requiredSeedRevision: Int? = nil,
        requiresQueueStartRateLimitState: Bool = false
    ) {
        guard let defaults = UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)") else {
            preconditionFailure("Unable to open the isolated fixture projection store.")
        }
        self.defaults = defaults
        self.seed = seed
        self.studyProfile = studyProfile
        self.requiredSeedRevision = requiredSeedRevision
        self.requiresQueueStartRateLimitState = requiresQueueStartRateLimitState
    }

    static func admitInitialAccount(
        runID: String,
        seed: HermeticFixtureAccountProjection,
        studyProfile: UITestFixtureStudyProfile,
        seedRevision: Int,
        reviewStatistics: UITestFixtureReviewStatistics? = nil,
        requiresQueueStartRateLimitState: Bool = false
    ) throws -> (store: UITestFixtureAccountProjectionStore, account: HermeticFixtureAccountProjection) {
        try initialAdmissionLock.withLock {
            let suite = "WaniKani.Fixtures.Account.\(runID)"
            guard let defaults = UserDefaults(suiteName: suite) else {
                throw StoreError.accountAdmissionUnavailable
            }
            let domain = defaults.persistentDomain(forName: suite) ?? [:]
            guard !requiresQueueStartRateLimitState || studyProfile.accountKind == "rateLimited" else {
                throw StoreError.accountAdmissionUnavailable
            }
            let envelope: Envelope
            if domain.isEmpty {
                envelope = Envelope(
                    account: seed, reviewStateData: nil, studyProfile: studyProfile,
                    seedRevision: seedRevision, reviewStatistics: reviewStatistics
                )
                try validateReviewStatistics(envelope)
                // Encode before the first persistent write. No selected-key heuristic
                // or transformation of decoded state can establish fresh admission.
                let data = try JSONEncoder().encode(envelope)
                if requiresQueueStartRateLimitState {
                    let marker = QueueStartRateLimitState(
                        formatVersion: 1, studyProfile: studyProfile,
                        seedRevision: seedRevision, consumed: false
                    )
                    let markerData = try JSONEncoder().encode(marker)
                    // The domain was checked empty under the admission lock.
                    // Never replace a preserved domain or replenish a lost marker.
                    defaults.setPersistentDomain([
                        storageKey: data, queueStartRateLimitKey: markerData
                    ], forName: suite)
                } else {
                    defaults.set(data, forKey: storageKey)
                }
            } else {
                guard let data = domain[storageKey] as? Data else {
                    throw StoreError.accountAdmissionUnavailable
                }
                envelope = try JSONDecoder().decode(Envelope.self, from: data)
                guard envelope.seedRevision == seedRevision else {
                    throw StoreError.accountAdmissionUnavailable
                }
                guard envelope.studyProfile == studyProfile else {
                    throw StoreError.studyProfileMismatch
                }
                try validateReviewStatistics(envelope)
                if requiresQueueStartRateLimitState {
                    _ = try validatedQueueStartRateLimitState(
                        data: domain[queueStartRateLimitKey] as? Data,
                        studyProfile: studyProfile, seedRevision: seedRevision
                    )
                }
            }
            return (
                UITestFixtureAccountProjectionStore(
                    runID: runID, seed: seed, studyProfile: studyProfile,
                    requiredSeedRevision: seedRevision,
                    requiresQueueStartRateLimitState: requiresQueueStartRateLimitState
                ), envelope.account
            )
        }
    }

    private static func validatedQueueStartRateLimitState(
        data: Data?, studyProfile: UITestFixtureStudyProfile, seedRevision: Int
    ) throws -> QueueStartRateLimitState {
        guard let data,
              let state = try? JSONDecoder().decode(QueueStartRateLimitState.self, from: data),
              state.formatVersion == 1,
              state.studyProfile == studyProfile,
              state.studyProfile.accountKind == "rateLimited",
              state.seedRevision == seedRevision else {
            throw StoreError.accountAdmissionUnavailable
        }
        return state
    }

    /// Only the admitted ordinary queue-fault account opts in. The marker is
    /// separate from recovery/session state and from later account-envelope saves.
    func consumeQueueStartRateLimit() throws -> Bool? {
        guard requiresQueueStartRateLimitState else { return nil }
        return try Self.initialAdmissionLock.withLock {
            guard let studyProfile, let requiredSeedRevision else {
                throw StoreError.accountAdmissionUnavailable
            }
            _ = try load()
            var state = try Self.validatedQueueStartRateLimitState(
                data: defaults.object(forKey: Self.queueStartRateLimitKey) as? Data,
                studyProfile: studyProfile, seedRevision: requiredSeedRevision
            )
            guard !state.consumed else { return false }
            state.consumed = true
            let data = try JSONEncoder().encode(state)
            defaults.set(data, forKey: Self.queueStartRateLimitKey)
            return true
        }
    }

    private func load() throws -> Envelope {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            guard requiredSeedRevision == nil else {
                throw StoreError.accountAdmissionUnavailable
            }
            // Old ID/server ledgers cannot distinguish a delivered receipt from
            // accepted-response-loss. Preserve them; do not invent confirmation.
            for key in ["LessonSession.completedAssignments", "ReviewSession.submittedAssignmentIDs"] {
                if let ledger = defaults.data(forKey: key),
                   !(try JSONDecoder().decode(Set<Int>.self, from: ledger)).isEmpty {
                    throw StoreError.legacyConfirmationUnavailable
                }
            }
            if studyProfile != nil {
                let legacyKeys = [
                    "LessonSession.snapshot", "LessonSession.seedDayAnchor",
                    "ReviewSession.answerState", "ReviewSession.pending", "ReviewSession.activeQueue"
                ]
                guard legacyKeys.allSatisfy({ defaults.object(forKey: $0) == nil }) else {
                    throw StoreError.studyProfileMismatch
                }
            }
            let envelope = Envelope(
                account: seed, reviewStateData: nil, studyProfile: studyProfile, seedRevision: nil
            )
            try save(envelope)
            return envelope
        }
        // A corrupt cache is an error, never permission to replenish a queue.
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.studyProfile == studyProfile else { throw StoreError.studyProfileMismatch }
        guard envelope.seedRevision == requiredSeedRevision else {
            throw StoreError.accountAdmissionUnavailable
        }
        try Self.validateReviewStatistics(envelope)
        return envelope
    }

    func replaceReviewStateData(_ data: Data, expected: Data?) throws {
        var envelope = try load()
        guard envelope.reviewStateData == expected else { throw ReviewRecoveryQuarantineError.evidenceChanged }
        envelope.reviewStateData = data
        try save(envelope)
    }

    private func save(_ envelope: Envelope) throws {
        try Self.validateReviewStatistics(envelope)
        let data = try JSONEncoder().encode(envelope)
        defaults.set(data, forKey: Self.storageKey)
    }

    private static func validateReviewStatistics(_ envelope: Envelope) throws {
        let requiresCriticalStatistics = envelope.studyProfile?.accountKind
            == FixtureAccountScenario.criticalItems.rawValue
        guard let payload = envelope.reviewStatistics else {
            guard !requiresCriticalStatistics else { throw StoreError.statisticsUnavailable }
            return // Legacy absence is unspecified, never permission to backfill.
        }
        guard payload.formatVersion == 1 else { throw StoreError.statisticsUnavailable }
        var identities: Set<Int> = []
        for statistic in payload.records {
            guard identities.insert(statistic.subjectID).inserted,
                  statistic.createdAt.timeIntervalSinceReferenceDate.isFinite,
                  let subject = envelope.account.subjects.first(where: { $0.id == statistic.subjectID }),
                  subject.object == statistic.subjectType.rawValue,
                  let assignment = envelope.account.assignments.first(where: { $0.subjectID == statistic.subjectID }),
                  assignment.subjectType == statistic.subjectType else {
                throw StoreError.statisticsUnavailable
            }
            let counters = [statistic.meaningCorrect, statistic.meaningIncorrect,
                            statistic.readingCorrect, statistic.readingIncorrect]
            guard counters.allSatisfy({ $0 >= 0 }),
                  statistic.meaningCurrentStreak >= 0, statistic.readingCurrentStreak >= 0,
                  statistic.meaningCurrentStreak <= statistic.meaningMaxStreak,
                  statistic.readingCurrentStreak <= statistic.readingMaxStreak,
                  statistic.meaningMaxStreak <= statistic.meaningCorrect,
                  statistic.readingMaxStreak <= statistic.readingCorrect else {
                throw StoreError.statisticsUnavailable
            }
            var total = 0
            for counter in counters {
                let result = total.addingReportingOverflow(counter)
                guard !result.overflow else { throw StoreError.statisticsUnavailable }
                total = result.partialValue
            }
            let correct = statistic.meaningCorrect + statistic.readingCorrect
            let percentage = total == 0 ? 0 : Int((Double(correct) / Double(total) * 100).rounded())
            guard statistic.percentageCorrect == percentage else { throw StoreError.statisticsUnavailable }
        }
        if requiresCriticalStatistics {
            guard let room = payload.records.first(where: { $0.subjectID == 301 }),
                  room.subjectType == .vocabulary, !room.hidden,
                  envelope.account.assignments.contains(where: { $0.subjectID == 301 && $0.id == 2301 }) else {
                throw StoreError.statisticsUnavailable
            }
        }
    }

    func snapshot() throws -> HermeticFixtureAccountProjection { try load().account }

    func accountAndReviewStatistics() throws
        -> (account: HermeticFixtureAccountProjection, statistics: [ReviewStatisticData]?) {
        let envelope = try load()
        return (envelope.account, envelope.reviewStatistics?.records)
    }

    func requireStudyMutationSupport() throws {
        let envelope = try load()
        if envelope.studyProfile?.accountKind == FixtureAccountScenario.criticalItems.rawValue {
            throw StoreError.criticalStudyUnavailable
        }
    }

    func reviewStateData() throws -> Data? { try load().reviewStateData }

    func saveReviewStateData(_ data: Data) throws {
        var envelope = try load()
        envelope.reviewStateData = data
        try save(envelope)
    }

    func publishConfirmedLesson(assignmentID: Int, startedAt: Date) throws {
        try requireStudyMutationSupport()
        var envelope = try load()
        guard let original = seed.assignments.first(where: { $0.id == assignmentID }),
              original.srsStage == 0, original.startedAt == nil else {
            throw HermeticFixtureAccountProjectionError.unknownAssignment(assignmentID)
        }
        if let current = envelope.account.assignments.first(where: { $0.id == assignmentID }),
           current.startedAt != nil {
            guard current.startedAt == startedAt else {
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
            // A replay cannot roll an item back after a later accepted Review.
            return
        }
        let confirmed = AssignmentSnapshot(
            id: original.id, subjectID: original.subjectID, subjectType: original.subjectType,
            srsStage: 1, availableAt: nil, unlockedAt: original.unlockedAt,
            startedAt: startedAt, passedAt: original.passedAt,
            burnedAt: original.burnedAt, hidden: original.hidden
        )
        try envelope.account.publishConfirmedAssignment(confirmed)
        try save(envelope)
    }

    func finalizeConfirmedReview(
        assignment: AssignmentSnapshot, review: ReviewData, reviewStateData: Data
    ) throws {
        try requireStudyMutationSupport()
        var envelope = try load()
        try envelope.account.publishConfirmedAssignment(assignment, acceptedReview: review)
        envelope.reviewStateData = reviewStateData
        try save(envelope)
    }
}

private struct UITestAcceptedReviewSubmission: Codable, Equatable, Sendable {
    let assignmentID: Int
    let incorrectMeaningAnswers: Int
    let incorrectReadingAnswers: Int
    let createdAt: Date?
}

private enum UITestReviewPersistenceStoreError: LocalizedError {
    case injectedWriteFailure
    case reviewRecoverySeedMismatch

    var errorDescription: String? {
        switch self {
        case .injectedWriteFailure:
            return "Local storage was temporarily unavailable."
        case .reviewRecoverySeedMismatch:
            return "The fixture Review recovery journal did not match its durable seed."
        }
    }
}

private final class UITestReviewPersistenceStore {
    private static let reviewRecoverySeedLock = NSLock()
    private let defaults: UserDefaults
    private let answerStateStorageKey: String
    private let legacyPendingStorageKey: String
    private let legacyActiveQueueStorageKey: String
    private var shouldFailNextWrite = false
    private var writeAttemptCount = 0
    private var successfulWriteCount = 0

    init(defaults: UserDefaults, storagePrefix: String) {
        self.defaults = defaults
        answerStateStorageKey = "\(storagePrefix).answerState"
        legacyPendingStorageKey = "\(storagePrefix).pending"
        legacyActiveQueueStorageKey = "\(storagePrefix).activeQueue"
    }

    func load() throws -> UITestReviewPersistenceState {
        return try Self.reviewRecoverySeedLock.withLock {
            try loadUnlocked()
        }
    }

    private func loadUnlocked() throws -> UITestReviewPersistenceState {
        if let data = defaults.data(forKey: answerStateStorageKey) {
            return try JSONDecoder().decode(UITestReviewPersistenceState.self, from: data)
        }
        let pendingReviews: [UITestPendingReviewState]
        if let data = defaults.data(forKey: legacyPendingStorageKey) {
            pendingReviews = [try JSONDecoder().decode(UITestPendingReviewState.self, from: data)]
        } else {
            pendingReviews = []
        }
        let activeQueue: [UITestActiveQueueState]
        if let data = defaults.data(forKey: legacyActiveQueueStorageKey) {
            activeQueue = try JSONDecoder().decode([UITestActiveQueueState].self, from: data)
        } else {
            activeQueue = []
        }
        return UITestReviewPersistenceState(
            pendingReviews: pendingReviews,
            activeQueue: activeQueue
        )
    }

    func save(_ state: UITestReviewPersistenceState) throws {
        try Self.reviewRecoverySeedLock.withLock {
            let data = try prepareWrite(state)
            defaults.set(data, forKey: answerStateStorageKey)
            recordSuccessfulWrite()
        }
    }

    func transitionOfflineReview(
        _ expected: OfflineReviewCompletion, to status: OfflineReviewSyncStatus, fixture: UITestReviewFixture?
    ) throws -> Bool {
        try Self.reviewRecoverySeedLock.withLock {
            var state = try loadUnlocked()
            guard try state.transitionOfflineReview(expected, to: status, fixture: fixture) else { return false }
            let data = try prepareWrite(state)
            try Task.checkCancellation()
            defaults.set(data, forKey: answerStateStorageKey)
            recordSuccessfulWrite()
            return true
        }
    }

    func quarantineStaleWork(_ request: ReviewRecoveryQuarantineRequest, fixture: UITestReviewFixture?) throws {
        try Self.reviewRecoverySeedLock.withLock {
            let next = try loadUnlocked().quarantining(request, fixture: fixture)
            let data = try prepareWrite(next)
            try Task.checkCancellation()
            defaults.set(data, forKey: answerStateStorageKey)
            recordSuccessfulWrite()
        }
    }

    func prepareWrite(_ state: UITestReviewPersistenceState) throws -> Data {
        writeAttemptCount += 1
        if shouldFailNextWrite {
            shouldFailNextWrite = false
            throw UITestReviewPersistenceStoreError.injectedWriteFailure
        }
        return try JSONEncoder().encode(state)
    }

    func recordSuccessfulWrite() { successfulWriteCount += 1 }

    func failNextWrite() {
        shouldFailNextWrite = true
    }

    func writeCounts() -> (attempts: Int, successes: Int) {
        (writeAttemptCount, successfulWriteCount)
    }

    func encodedState() -> Data? {
        Self.reviewRecoverySeedLock.withLock {
            defaults.data(forKey: answerStateStorageKey)
        }
    }

    func installReviewRecoverySeedIfNeeded(
        _ state: UITestReviewPersistenceState,
        permitsEvolvedExistingState: Bool = false
    ) throws -> UITestReviewPersistenceState {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let expectedData = try encoder.encode(state)

        return try Self.reviewRecoverySeedLock.withLock {
            if let existingData = defaults.data(forKey: answerStateStorageKey) {
                if permitsEvolvedExistingState {
                    return try JSONDecoder().decode(
                        UITestReviewPersistenceState.self,
                        from: existingData
                    )
                }
                guard existingData == expectedData else {
                    throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
                }
                return state
            }

            let existingState = try loadUnlocked()
            guard existingState.pendingReviews.isEmpty,
                  existingState.activeQueue.isEmpty,
                  existingState.reviewMutations.isEmpty,
                  existingState.reviewSession == nil else {
                throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
            }

            defaults.set(expectedData, forKey: answerStateStorageKey)
            guard defaults.data(forKey: answerStateStorageKey) == expectedData else {
                throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
            }
            return state
        }
    }
}

struct UITestReviewRecoverySeed: Sendable {
    let script: HermeticFixtureReviewRecoveryScript
    let executor: HermeticFixtureScriptExecutor
}

actor UITestReviewSessionRepository: ReviewSessionRepositoryProtocol,
    SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol,
    StudyMaterialRepositoryProtocol {
    let fixture: UITestReviewFixture?
    private let navigationSubjects: [SubjectSnapshot]
    private let navigationMaterials: (any StudyMaterialRepositoryProtocol)?
    let defaults: UserDefaults
    let isolation: FixtureIsolationBoundary
    private let persistenceStore: UITestReviewPersistenceStore
    private let offlineReplayOwnerID: String
    private let offlineReplayEnabled: Bool
    private var isSyncingOfflineBacklog = false
    private let reviewRecoverySeed: UITestReviewRecoverySeed?
    private let reviewLifecycleRuntime: RootReviewFixtureLifecycleRuntime?
    private let accountProjection: UITestFixtureAccountProjectionStore?
    private let now: @Sendable () -> Date
    private var didInstallReviewRecoverySeed = false

    init(
        fixture: UITestReviewFixture?,
        navigationSubjects: [SubjectSnapshot] = [],
        navigationMaterials: (any StudyMaterialRepositoryProtocol)? = nil,
        defaults: UserDefaults,
        isolation: FixtureIsolationBoundary,
        offlineReplayOwnerID: String,
        offlineReplayEnabled: Bool,
        reviewRecoverySeed: UITestReviewRecoverySeed? = nil,
        reviewLifecycleRuntime: RootReviewFixtureLifecycleRuntime? = nil,
        accountProjection: UITestFixtureAccountProjectionStore? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fixture = fixture
        self.navigationSubjects = navigationSubjects
        self.navigationMaterials = navigationMaterials
        self.defaults = defaults
        self.isolation = isolation
        self.offlineReplayOwnerID = offlineReplayOwnerID
        self.offlineReplayEnabled = offlineReplayEnabled
        self.reviewRecoverySeed = reviewRecoverySeed
        self.reviewLifecycleRuntime = reviewLifecycleRuntime
        self.accountProjection = accountProjection
        self.now = now
        persistenceStore = UITestReviewPersistenceStore(
            defaults: defaults,
            storagePrefix: "ReviewSession"
        )
    }

    private var storagePrefix: String? { "ReviewSession" }

    private var failureCountStorageKey: String? { storagePrefix.map { "\($0).submissionFailureCount" } }
    private var persistenceFailureCountStorageKey: String? {
        storagePrefix.map { "\($0).persistenceFailureCount" }
    }
    private var submittedStorageKey: String? { storagePrefix.map { "\($0).submittedAssignmentIDs" } }
    private var acceptedSubmissionsStorageKey: String? {
        storagePrefix.map { "\($0).acceptedSubmissions.v1" }
    }
    private var responseLossCountStorageKey: String? {
        storagePrefix.map { "\($0).submissionResponseLossCount" }
    }
    private var studyMaterialSyncFailureCountStorageKey: String? {
        storagePrefix.map { "\($0).studyMaterialSyncFailureCount" }
    }
    private var synchronizedStudyMaterialSubjectIDsStorageKey: String? {
        storagePrefix.map { "\($0).synchronizedStudyMaterialSubjectIDs" }
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        try await accountProjection?.requireStudyMutationSupport()
        if let reviewLifecycleRuntime,
           reviewLifecycleRuntime.script == .acceptedFinalizationWriteFailsOnce {
            let state = try await loadPersistenceState()
            if state.reviewSession == nil {
                let consumption = try await reviewLifecycleRuntime.executor
                    .reviewLifecycleConsumptionState(for: reviewLifecycleRuntime.script)
                guard consumption.attemptCount == 2,
                      state.pendingReviews.isEmpty,
                      state.activeQueue.isEmpty,
                      state.reviewMutations.isEmpty else {
                    throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
                }
                // A cleared lifecycle has no new work. Do not recreate the
                // ordinary account fixture queue when its recovery is finished.
                return []
            }
        }
        if let fixture {
            if fixture.startDelayNanoseconds > 0 {
                try await Task.sleep(nanoseconds: fixture.startDelayNanoseconds)
            }
            if try await fixture.startState.shouldFail(
                beforeSuccess: fixture.startFailuresBeforeSuccess,
                accountProjection: accountProjection
            ) {
                throw fixture.startFailure
            }
        }
        guard let fixture else { return [] }
        let submittedAssignmentIDs = fetchSubmittedAssignmentIDs()
        return fixture.queueEntries.map(\.assignment)
            .filter { !submittedAssignmentIDs.contains($0.id) }
    }

    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) async throws -> Review {
        try await submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: nil
        )
    }

    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> Review {
        try await submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: Optional(createdAt)
        )
    }

    private func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date?
    ) async throws -> Review {
        try await accountProjection?.requireStudyMutationSupport()
        guard let fixture else { throw CancellationError() }
        guard fixture.queueEntries.contains(where: { $0.assignment.id == assignmentId }) else {
            throw FixtureMutationContractError.unsupportedAssignment(assignmentId)
        }
        // Direct public submission must admit the same cache before recording
        // server acceptance, even when no ViewModel/journal has loaded it yet.
        _ = try await accountProjection?.snapshot()
        var payload = [
            "incorrectMeaningAnswers": String(incorrectMeaningAnswers),
            "incorrectReadingAnswers": String(incorrectReadingAnswers)
        ]
        if let createdAt {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            payload["review.created_at"] = formatter.string(from: createdAt)
        }
        let submission = UITestAcceptedReviewSubmission(
            assignmentID: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        )
        var submittedAssignmentIDs = fetchSubmittedAssignmentIDs()
        if submittedAssignmentIDs.contains(assignmentId) {
            if let acceptedSubmission = fetchAcceptedSubmissions()[assignmentId],
               acceptedSubmission != submission {
                isolation.recordMutation(
                    kind: .reviewSubmission,
                    targetID: String(assignmentId),
                    payload: payload,
                    result: .failed("idempotencyConflict")
                )
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
            isolation.recordMutation(
                kind: .reviewSubmission,
                targetID: String(assignmentId),
                payload: payload,
                result: .deduplicated
            )
            return try reviewResponse(
                fixture: fixture,
                assignmentID: assignmentId,
                incorrectMeaningAnswers: submission.incorrectMeaningAnswers,
                incorrectReadingAnswers: submission.incorrectReadingAnswers,
                createdAt: submission.createdAt
            )
        }
        if fixture.submissionFailuresBeforeSuccess > 0,
           let failureCountStorageKey {
            let failureCount = defaults.integer(forKey: failureCountStorageKey)
            if failureCount < fixture.submissionFailuresBeforeSuccess {
                defaults.set(failureCount + 1, forKey: failureCountStorageKey)
                isolation.recordMutation(
                    kind: .reviewSubmission,
                    targetID: String(assignmentId),
                    payload: payload,
                    result: .failed(Self.failureCode(fixture.submissionFailure))
                )
                throw fixture.submissionFailure
            }
        }
        try persistAcceptedSubmission(submission)
        if let submittedStorageKey {
            submittedAssignmentIDs.insert(assignmentId)
            defaults.set(try JSONEncoder().encode(submittedAssignmentIDs), forKey: submittedStorageKey)
        }
        if fixture.submissionResponseLossesAfterAcceptance > 0,
           let responseLossCountStorageKey {
            let responseLossCount = defaults.integer(forKey: responseLossCountStorageKey)
            if responseLossCount < fixture.submissionResponseLossesAfterAcceptance {
                defaults.set(responseLossCount + 1, forKey: responseLossCountStorageKey)
                isolation.recordMutation(
                    kind: .reviewSubmission,
                    targetID: String(assignmentId),
                    payload: payload,
                    result: .acceptedResponseLost(Self.failureCode(.noConnection))
                )
                throw NetworkError.noConnection
            }
        }
        isolation.recordMutation(
            kind: .reviewSubmission,
            targetID: String(assignmentId),
            payload: payload,
            result: .succeeded
        )
        return try reviewResponse(
            fixture: fixture,
            assignmentID: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        )
    }

    private func reviewResponse(
        fixture: UITestReviewFixture,
        assignmentID: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date?
    ) throws -> Review {
        guard let entry = fixture.queueEntries.first(where: {
            $0.assignment.id == assignmentID
        }) else {
            throw FixtureMutationContractError.unsupportedAssignment(assignmentID)
        }
        return Review(
            id: fixture.entries == nil ? 501 : 500 + assignmentID,
            object: "review",
            url: "",
            dataUpdatedAt: UITestDashboardFixture.now,
            data: ReviewData(
                createdAt: createdAt ?? UITestDashboardFixture.now,
                assignmentID: assignmentID,
                subjectID: entry.subject.id + (fixture.returnsIncoherentAcceptedResult ? 1 : 0),
                spacedRepetitionSystemID: 1,
                startingSRSStage: entry.assignment.srsStage,
                endingSRSStage: min(9, entry.assignment.srsStage + 1),
                incorrectMeaningAnswers: incorrectMeaningAnswers,
                incorrectReadingAnswers: incorrectReadingAnswers
            )
        )
    }

    private static func failureCode(_ error: NetworkError) -> String {
        switch error {
        case .noConnection:
            return "noConnection"
        case .unauthorized:
            return "unauthorized"
        case .rateLimited(let retryAfter):
            return "rateLimited:\(retryAfter)"
        case .serverError(let statusCode):
            return "server:\(statusCode)"
        case .decodingFailed:
            return "decodingFailed"
        case .invalidURL:
            return "invalidURL"
        case .requestBlockedByPolicy:
            return "requestBlockedByPolicy"
        case .unknown:
            return "unknown"
        }
    }

    private func fetchSubmittedAssignmentIDs() -> Set<Int> {
        guard let submittedStorageKey,
              let data = defaults.data(forKey: submittedStorageKey),
              let assignmentIDs = try? JSONDecoder().decode(Set<Int>.self, from: data) else {
            return []
        }
        return assignmentIDs
    }

    func acceptedReviewAssignmentIDs() -> Set<Int> {
        fetchSubmittedAssignmentIDs()
    }

    private func fetchAcceptedSubmissions() -> [Int: UITestAcceptedReviewSubmission] {
        guard let acceptedSubmissionsStorageKey,
              let data = defaults.data(forKey: acceptedSubmissionsStorageKey),
              let submissions = try? JSONDecoder().decode(
                [Int: UITestAcceptedReviewSubmission].self,
                from: data
              ) else {
            return [:]
        }
        return submissions
    }

    private func persistAcceptedSubmission(_ submission: UITestAcceptedReviewSubmission) throws {
        guard let acceptedSubmissionsStorageKey else { return }
        var submissions = fetchAcceptedSubmissions()
        submissions[submission.assignmentID] = submission
        defaults.set(try JSONEncoder().encode(submissions), forKey: acceptedSubmissionsStorageKey)
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] {
        return try await loadPersistenceState().pendingReviews.compactMap {
            $0.snapshot(fixture: fixture)
        }
    }

    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        var state = try await loadPersistenceState()
        state.pendingReviews.removeAll {
            $0.resolvedAssignmentID(fixture: fixture) == pending.assignmentID
        }
        state.pendingReviews.append(UITestPendingReviewState(pending))
        try await savePersistenceState(state)
        isolation.recordMutation(
            kind: .pendingReviewSave,
            targetID: String(pending.assignmentID),
            payload: [
                "meaningCompleted": String(pending.meaningCompleted),
                "readingCompleted": String(pending.readingCompleted)
            ],
            result: .succeeded
        )
    }

    func deletePendingReview(assignmentId: Int) async throws {
        var state = try await loadPersistenceState()
        let originalCount = state.pendingReviews.count
        state.pendingReviews.removeAll {
            $0.resolvedAssignmentID(fixture: fixture) == assignmentId
        }
        if state.pendingReviews.count != originalCount {
            try await savePersistenceState(state)
        }
        isolation.recordMutation(
            kind: .pendingReviewDelete,
            targetID: String(assignmentId),
            result: .succeeded
        )
    }

    func countHalfCompletions() async throws -> Int {
        let pending = try await fetchPendingReviews()
        return pending.filter(\.isHalfComplete).count
    }
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        var state = try await loadPersistenceState()
        let stored = state.pendingReviews.compactMap { $0.snapshot(fixture: fixture) }
        let removed = stored.filter { !validAssignmentIDs.contains($0.assignmentID) }
        if !removed.isEmpty {
            state.pendingReviews.removeAll {
                guard let assignmentID = $0.resolvedAssignmentID(fixture: fixture) else { return true }
                return !validAssignmentIDs.contains(assignmentID)
            }
            try await savePersistenceState(state)
        }
        isolation.recordMutation(
            kind: .pendingReviewPrune,
            targetID: removed.first.map { String($0.assignmentID) },
            payload: [
                "removed": String(!removed.isEmpty),
                "removedAssignmentIDs": removed.map(\.assignmentID).sorted().map(String.init).joined(separator: ","),
                "validAssignmentIDs": validAssignmentIDs.sorted().map(String.init).joined(separator: ",")
            ],
            result: .succeeded
        )
    }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] {
        try await loadPersistenceState().activeQueue.map(\.snapshot)
    }

    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        var state = try await loadPersistenceState()
        state.activeQueue.removeAll {
            $0.assignmentID == item.assignmentID && $0.questionType == item.questionType
        }
        state.activeQueue.append(UITestActiveQueueState(item))
        try await savePersistenceState(state)
        isolation.recordMutation(
            kind: .activeReviewQueueUpsert,
            targetID: "\(item.assignmentID):\(item.questionType)",
            payload: ["subjectID": String(item.subjectID), "subjectType": item.subjectType],
            result: .succeeded
        )
    }

    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        var state = try await loadPersistenceState()
        state.activeQueue.removeAll {
            $0.assignmentID == assignmentID && $0.questionType == questionType
        }
        try await savePersistenceState(state)
        isolation.recordMutation(
            kind: .activeReviewQueueDelete,
            targetID: "\(assignmentID):\(questionType)",
            result: .succeeded
        )
    }

    func clearActiveQueue() async throws {
        var state = try await loadPersistenceState()
        state.activeQueue = []
        try await savePersistenceState(state)
        isolation.recordMutation(kind: .activeReviewQueueClear, result: .succeeded)
    }

    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        var state = try await loadPersistenceState()
        let storedItems = state.activeQueue.map(\.snapshot)
        let items = storedItems.filter {
            validAssignmentIDs.contains($0.assignmentID)
        }
        let removed = storedItems.filter { !validAssignmentIDs.contains($0.assignmentID) }
        if !removed.isEmpty {
            state.activeQueue = items.map(UITestActiveQueueState.init)
            try await savePersistenceState(state)
        }
        isolation.recordMutation(
            kind: .activeReviewQueuePrune,
            payload: [
                "removed": String(!removed.isEmpty),
                "removedAssignmentIDs": removed.map(\.assignmentID).sorted().map(String.init).joined(separator: ","),
                "validAssignmentIDs": validAssignmentIDs.sorted().map(String.init).joined(separator: ",")
            ],
            result: .succeeded
        )
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws {
        try await persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            sessionSnapshot: nil
        )
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        var state = try await loadPersistenceState()
        state.pendingReviews.removeAll {
            $0.resolvedAssignmentID(fixture: fixture) == pendingReview.assignmentID
        }
        state.pendingReviews.append(UITestPendingReviewState(pendingReview))
        for item in activeQueueUpserts {
            state.activeQueue.removeAll {
                $0.assignmentID == item.assignmentID && $0.questionType == item.questionType
            }
            state.activeQueue.append(UITestActiveQueueState(item))
        }
        for item in activeQueueDeletes {
            state.activeQueue.removeAll {
                $0.assignmentID == item.assignmentID && $0.questionType == item.questionType
            }
        }
        if var sessionSnapshot {
            if offlineReplayEnabled, pendingReview.isComplete {
                sessionSnapshot = try sessionSnapshot.recordingOfflineEvidence(
                    for: pendingReview, ownerID: offlineReplayOwnerID, revision: nil
                )
            }
            state.reviewSession = sessionSnapshot
        }
        if let fixture,
           fixture.answerPersistenceFailuresBeforeSuccess > 0,
           let persistenceFailureCountStorageKey {
            let failureCount = defaults.integer(forKey: persistenceFailureCountStorageKey)
            if failureCount < fixture.answerPersistenceFailuresBeforeSuccess {
                defaults.set(failureCount + 1, forKey: persistenceFailureCountStorageKey)
                persistenceStore.failNextWrite()
            }
        }
        try await savePersistenceState(state)

        isolation.recordMutation(
            kind: .pendingReviewSave,
            targetID: String(pendingReview.assignmentID),
            payload: [
                "meaningCompleted": String(pendingReview.meaningCompleted),
                "readingCompleted": String(pendingReview.readingCompleted)
            ],
            result: .succeeded
        )
        for item in activeQueueUpserts {
            isolation.recordMutation(
                kind: .activeReviewQueueUpsert,
                targetID: "\(item.assignmentID):\(item.questionType)",
                payload: ["subjectID": String(item.subjectID), "subjectType": item.subjectType],
                result: .succeeded
            )
        }
        for item in activeQueueDeletes {
            isolation.recordMutation(
                kind: .activeReviewQueueDelete,
                targetID: "\(item.assignmentID):\(item.questionType)",
                result: .succeeded
            )
        }
    }

    func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        var state = try await loadPersistenceState()

        switch pendingProgress {
        case .upsert(let pendingReview):
            state.pendingReviews.removeAll {
                $0.resolvedAssignmentID(fixture: fixture) == pendingReview.assignmentID
            }
            state.pendingReviews.append(UITestPendingReviewState(pendingReview))
        case .delete(let assignmentID):
            state.pendingReviews.removeAll {
                $0.resolvedAssignmentID(fixture: fixture) == assignmentID
            }
        }
        for item in activeQueueUpserts {
            state.activeQueue.removeAll {
                $0.assignmentID == item.assignmentID && $0.questionType == item.questionType
            }
            state.activeQueue.append(UITestActiveQueueState(item))
        }
        for item in activeQueueDeletes {
            state.activeQueue.removeAll {
                $0.assignmentID == item.assignmentID && $0.questionType == item.questionType
            }
        }
        if let preparedMutationToDelete {
            guard preparedMutationToDelete.version == ReviewMutationSnapshot.currentVersion else {
                throw ReviewMutationError.unsupportedVersion(preparedMutationToDelete.version)
            }
            guard preparedMutationToDelete.phase == .prepared else {
                throw ReviewMutationError.postForbidden(preparedMutationToDelete.phase)
            }
            guard let durableIndex = state.reviewMutations.firstIndex(where: {
                $0.payload.assignmentID == preparedMutationToDelete.payload.assignmentID
            }) else {
                throw ReviewMutationError.journalMissing(
                    preparedMutationToDelete.payload.assignmentID
                )
            }
            guard state.reviewMutations[durableIndex] == preparedMutationToDelete else {
                throw ReviewMutationError.journalMismatch
            }
            state.reviewMutations.remove(at: durableIndex)
        }
        state.reviewSession = sessionSnapshot

        // The encoded envelope is the fixture transaction boundary. Recorder
        // events are published only after this one save succeeds.
        try await savePersistenceState(state)

        switch pendingProgress {
        case .upsert(let pendingReview):
            isolation.recordMutation(
                kind: .pendingReviewSave,
                targetID: String(pendingReview.assignmentID),
                payload: [
                    "meaningCompleted": String(pendingReview.meaningCompleted),
                    "readingCompleted": String(pendingReview.readingCompleted)
                ],
                result: .succeeded
            )
        case .delete(let assignmentID):
            isolation.recordMutation(
                kind: .pendingReviewDelete,
                targetID: String(assignmentID),
                result: .succeeded
            )
        }
        for item in activeQueueUpserts {
            isolation.recordMutation(
                kind: .activeReviewQueueUpsert,
                targetID: "\(item.assignmentID):\(item.questionType)",
                payload: ["subjectID": String(item.subjectID), "subjectType": item.subjectType],
                result: .succeeded
            )
        }
        for item in activeQueueDeletes {
            isolation.recordMutation(
                kind: .activeReviewQueueDelete,
                targetID: "\(item.assignmentID):\(item.questionType)",
                result: .succeeded
            )
        }
    }

    func prepareReviewMutation(
        _ payload: ReviewMutationPayload
    ) async throws -> ReviewMutationSnapshot {
        try await accountProjection?.requireStudyMutationSupport()
        var state = try await loadPersistenceState()
        if let existing = state.reviewMutations.first(where: {
            $0.payload.assignmentID == payload.assignmentID
        }) {
            guard existing.payload == payload else {
                throw ReviewMutationError.journalMismatch
            }
            return existing
        }
        let prepared = ReviewMutationSnapshot.prepared(
            payload,
            updatedAt: now()
        )
        state.reviewMutations.append(prepared)
        try await savePersistenceState(state)
        return prepared
    }

    func submitReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationSubmissionResult {
        try await accountProjection?.requireStudyMutationSupport()
        guard mutation.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(mutation.version)
        }
        var state = try await loadPersistenceState()
        guard let durableIndex = state.reviewMutations.firstIndex(where: {
            $0.payload.assignmentID == mutation.payload.assignmentID
        }) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        let durable = state.reviewMutations[durableIndex]
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .prepared || durable.phase == .retryable else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }
        let currentDate = now()
        if let retryAvailableAt = durable.retryAvailableAt,
           retryAvailableAt > currentDate {
            throw NetworkError.rateLimited(
                retryAfter: max(
                    1,
                    Int(ceil(retryAvailableAt.timeIntervalSince(currentDate)))
                )
            )
        }

        var outbound = durable.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Waiting to confirm the local fixture submission.",
            updatedAt: now()
        )
        state.reviewMutations[durableIndex] = outbound
        try await savePersistenceState(state)

        do {
            let review = try await submitReview(
                assignmentId: durable.payload.assignmentID,
                incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                createdAt: durable.payload.createdAt
            )
            let acceptedResult = ReviewMutationAcceptedResult(
                review: review,
                updatedAssignment: nil
            )
            guard acceptedResult.isCoherent(with: durable.payload) else {
                let uncertain = outbound.transitioning(
                    to: .reconciliationRequired,
                    statusMessage: "The local fixture returned Review resources that did not match the frozen request. The review will not be sent again.",
                    updatedAt: now()
                )
                state = try await loadPersistenceState()
                try replaceReviewMutation(uncertain, in: &state)
                try await savePersistenceState(state)
                return .reconciliationRequired(uncertain)
            }
            let accepted = outbound.transitioning(
                to: .accepted,
                acceptedResult: acceptedResult,
                updatedAt: now()
            )
            state = try await loadPersistenceState()
            try replaceReviewMutation(accepted, in: &state)
            try await savePersistenceState(state)
            return .accepted(accepted)
        } catch {
            let storedAcceptedSubmission = fetchAcceptedSubmissions()[durable.payload.assignmentID]
            if storedAcceptedSubmission == acceptedSubmission(for: durable.payload) {
                outbound = outbound.transitioning(
                    to: .reconciliationRequired,
                    statusMessage: "The local fixture accepted the review but intentionally lost its response.",
                    updatedAt: now()
                )
                state = try await loadPersistenceState()
                try replaceReviewMutation(outbound, in: &state)
                try await savePersistenceState(state)
                return .reconciliationRequired(outbound)
            }
            if storedAcceptedSubmission != nil {
                outbound = outbound.transitioning(
                    to: .reconciliationRequired,
                    statusMessage: "The local accepted record does not match the frozen payload. Use the scripted status check; no retry is permitted.",
                    updatedAt: now()
                )
                state = try await loadPersistenceState()
                try replaceReviewMutation(outbound, in: &state)
                try await savePersistenceState(state)
                return .reconciliationRequired(outbound)
            }

            if case let NetworkError.rateLimited(seconds) = error {
                let retryable = outbound.transitioning(
                    to: .retryable,
                    statusMessage: error.localizedDescription,
                    retryAvailableAt: now().addingTimeInterval(
                        TimeInterval(max(1, seconds))
                    ),
                    updatedAt: now()
                )
                state = try await loadPersistenceState()
                try replaceReviewMutation(retryable, in: &state)
                try await savePersistenceState(state)
                return .retryable(retryable)
            }

            // A timeout, offline failure, or 5xx may occur after the server
            // accepted the POST. Keep the frozen payload non-POSTable until an
            // explicit local fixture status contract proves non-acceptance.
            let ambiguous = outbound.transitioning(
                to: .reconciliationRequired,
                statusMessage: "The local fixture could not prove whether WaniKani accepted this review.",
                retryAvailableAt: nil,
                updatedAt: now()
            )
            state = try await loadPersistenceState()
            try replaceReviewMutation(ambiguous, in: &state)
            try await savePersistenceState(state)
            return .reconciliationRequired(ambiguous)
        }
    }

    func reconcileReviewMutation(
        _ mutation: ReviewMutationSnapshot
    ) async throws -> ReviewMutationReconciliationResult {
        try await accountProjection?.requireStudyMutationSupport()
        var state = try await loadPersistenceState()
        guard let durable = state.reviewMutations.first(where: {
            $0.payload.assignmentID == mutation.payload.assignmentID
        }) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        guard durable.phase == .reconciliationRequired else {
            throw ReviewMutationError.postForbidden(durable.phase)
        }

        if fetchAcceptedSubmissions()[durable.payload.assignmentID] == acceptedSubmission(
            for: durable.payload
        ), let fixture {
            let acceptedResult = ReviewMutationAcceptedResult(
                review: try reviewResponse(
                    fixture: fixture,
                    assignmentID: durable.payload.assignmentID,
                    incorrectMeaningAnswers: durable.payload.incorrectMeaningAnswers,
                    incorrectReadingAnswers: durable.payload.incorrectReadingAnswers,
                    createdAt: durable.payload.createdAt
                ),
                updatedAssignment: nil
            )
            guard acceptedResult.isCoherent(with: durable.payload) else {
                return .unknown(durable)
            }
            let accepted = durable.transitioning(
                to: .accepted,
                acceptedResult: acceptedResult,
                statusMessage: nil,
                updatedAt: now()
            )
            try replaceReviewMutation(accepted, in: &state)
            try await savePersistenceState(state)
            return .accepted(accepted)
        }

        switch fixture?.reconciliationOutcome ?? .unknown {
        case .notAccepted:
            let retryable = durable.transitioning(
                to: .retryable,
                statusMessage: "The local fixture confirmed that the review was not accepted.",
                updatedAt: now()
            )
            try replaceReviewMutation(retryable, in: &state)
            try await savePersistenceState(state)
            return .notAccepted(retryable)
        case .unknown:
            let unknown = durable.transitioning(
                to: .reconciliationRequired,
                statusMessage: "The local fixture intentionally leaves the review status unknown.",
                updatedAt: now()
            )
            try replaceReviewMutation(unknown, in: &state)
            try await savePersistenceState(state)
            return .unknown(unknown)
        }
    }

    func finalizeAcceptedReviewMutation(_ mutation: ReviewMutationSnapshot) async throws {
        try await finalizeAcceptedReviewMutation(mutation, sessionSnapshot: nil)
    }

    func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        try await finalizeAcceptedReviewMutation(
            mutation,
            sessionSnapshot: Optional(sessionSnapshot)
        )
    }

    private func finalizeAcceptedReviewMutation(
        _ mutation: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        try await accountProjection?.requireStudyMutationSupport()
        guard mutation.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(mutation.version)
        }
        guard mutation.phase == .accepted else {
            throw ReviewMutationError.postForbidden(mutation.phase)
        }
        guard let acceptedResult = mutation.acceptedResult else {
            throw ReviewMutationError.missingAcceptedResult
        }
        guard acceptedResult.isCoherent(with: mutation.payload) else {
            throw ReviewMutationError.journalMismatch
        }
        var state = try await loadPersistenceState()
        guard let durable = state.reviewMutations.first(where: {
            $0.payload.assignmentID == mutation.payload.assignmentID
        }) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        guard durable == mutation else {
            throw ReviewMutationError.journalMismatch
        }
        if let reviewLifecycleRuntime,
           reviewLifecycleRuntime.script == .acceptedFinalizationWriteFailsOnce,
           let sessionSnapshot {
            let journal = try makeAcceptedFinalizationJournal(from: state)
            let result = try await reviewLifecycleRuntime.executor
                .executeReviewAcceptedFinalization(
                    .acceptedFinalizationWriteFailsOnce,
                    request: HermeticFixtureReviewAcceptedFinalizationRequest(
                        journal: journal,
                        finalSession: sessionSnapshot
                    )
                )
            if result.terminal == .writeFailedLocally {
                throw UITestReviewPersistenceStoreError.injectedWriteFailure
            }
        }
        state.pendingReviews.removeAll {
            $0.resolvedAssignmentID(fixture: fixture) == mutation.payload.assignmentID
        }
        state.reviewMutations.removeAll {
            $0.payload.assignmentID == mutation.payload.assignmentID
        }
        if let sessionSnapshot {
            state.reviewSession = sessionSnapshot
        }
        if let accountProjection {
            guard let entry = fixture?.queueEntries.first(where: {
                $0.assignment.id == mutation.payload.assignmentID
            }) else { throw ReviewMutationError.journalMismatch }
            let original = entry.assignment
            let review = acceptedResult.review.data
            // This is a declared synthetic response. Unknown availability stays
            // nil; stage arithmetic is not evidence of official SRS scheduling.
            let confirmed = AssignmentSnapshot(
                id: original.id, subjectID: original.subjectID, subjectType: original.subjectType,
                srsStage: review.endingSRSStage, availableAt: nil,
                unlockedAt: original.unlockedAt, startedAt: original.startedAt,
                passedAt: original.passedAt, burnedAt: original.burnedAt, hidden: original.hidden
            )
            let data = try persistenceStore.prepareWrite(state)
            try await accountProjection.finalizeConfirmedReview(
                assignment: confirmed, review: review, reviewStateData: data
            )
            persistenceStore.recordSuccessfulWrite()
        } else {
            try await savePersistenceState(state)
        }
        if fixture?.terminateAfterAcceptedFinalization == true {
            throw CancellationError()
        }
    }

    private func makeAcceptedFinalizationJournal(
        from state: UITestReviewPersistenceState
    ) throws -> HermeticFixtureReviewRecoveryState {
        guard let session = state.reviewSession else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        }
        var pendingByAssignment: [Int: PendingReviewSnapshot] = [:]
        for stored in state.pendingReviews {
            guard let pending = stored.snapshot(fixture: fixture),
                  pendingByAssignment.updateValue(
                      pending,
                      forKey: pending.assignmentID
                  ) == nil else {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationJournalMismatch
            }
        }
        var mutationByAssignment: [Int: ReviewMutationSnapshot] = [:]
        for mutation in state.reviewMutations {
            guard mutationByAssignment.updateValue(
                mutation,
                forKey: mutation.payload.assignmentID
            ) == nil else {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationJournalMismatch
            }
        }
        return HermeticFixtureReviewRecoveryState(
            referenceDate: now(),
            pendingReviews: pendingByAssignment,
            mutations: mutationByAssignment,
            session: session
        )
    }

    func fetchReviewMutation(assignmentID: Int) async throws -> ReviewMutationSnapshot? {
        return try await loadPersistenceState().reviewMutations.first {
            $0.payload.assignmentID == assignmentID
        }
    }

    func fetchReviewMutations() async throws -> [ReviewMutationSnapshot] {
        return try await loadPersistenceState().reviewMutations.sorted {
            $0.updatedAt < $1.updatedAt
        }
    }

    func saveReviewMutation(_ snapshot: ReviewMutationSnapshot) async throws {
        guard snapshot.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(snapshot.version)
        }
        if snapshot.phase == .accepted,
           snapshot.acceptedResult?.isCoherent(with: snapshot.payload) != true {
            throw ReviewMutationError.journalMismatch
        }
        var state = try await loadPersistenceState()
        if state.reviewMutations.contains(where: {
            $0.payload.assignmentID == snapshot.payload.assignmentID
        }) {
            try replaceReviewMutation(snapshot, in: &state)
        } else {
            state.reviewMutations.append(snapshot)
        }
        try await savePersistenceState(state)
    }

    func fetchReviewSession() async throws -> ReviewSessionSnapshot? {
        try await loadPersistenceState().reviewSession
    }

    private func ensureReviewRecoverySeedInstalled() async throws {
        guard !didInstallReviewRecoverySeed else { return }
        let recoveryState: HermeticFixtureReviewRecoveryState
        if let reviewRecoverySeed {
            let result = try await reviewRecoverySeed.executor.executeReviewRecovery(
                reviewRecoverySeed.script
            )
            guard case .failClosed(.invalidJournal) = result.actionGate else {
                throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
            }
            recoveryState = result.state
        } else if let reviewLifecycleRuntime,
                  reviewLifecycleRuntime.script == .acceptedFinalizationWriteFailsOnce {
            recoveryState = try reviewLifecycleRuntime.script
                .makeAcceptedFinalizationRecoveryJournal()
        } else {
            didInstallReviewRecoverySeed = true
            return
        }
        let state = UITestReviewPersistenceState(
            pendingReviews: recoveryState.pendingReviews.values
                .sorted { $0.assignmentID < $1.assignmentID }
                .map(UITestPendingReviewState.init),
            activeQueue: [],
            reviewMutations: recoveryState.mutations.values.sorted {
                $0.payload.assignmentID < $1.payload.assignmentID
            },
            reviewSession: recoveryState.session
        )
        let permitsEvolution = reviewLifecycleRuntime?.script
            == .acceptedFinalizationWriteFailsOnce
        let installedState = try persistenceStore.installReviewRecoverySeedIfNeeded(
            state,
            permitsEvolvedExistingState: permitsEvolution
        )
        if permitsEvolution {
            guard let reviewLifecycleRuntime else {
                throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
            }
            let consumption = try await reviewLifecycleRuntime.executor
                .reviewLifecycleConsumptionState(
                    for: .acceptedFinalizationWriteFailsOnce
                )
            switch consumption.attemptCount {
            case 0, 1:
                let current = try makeAcceptedFinalizationJournal(from: installedState)
                try HermeticFixtureReviewLifecycleRequestValidator
                    .validateAcceptedRecoveryEvolution(
                        seed: recoveryState,
                        current: current
                    )
            case 2 where installedState.reviewSession == nil:
                guard installedState.pendingReviews.isEmpty,
                      installedState.activeQueue.isEmpty,
                      installedState.reviewMutations.isEmpty else {
                    throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
                }
            case 2:
                let current = try makeAcceptedFinalizationJournal(from: installedState)
                try HermeticFixtureReviewLifecycleRequestValidator
                    .validateAcceptedFinalizationCompletion(
                        seed: recoveryState,
                        current: current
                    )
            default:
                throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
            }
        }
        didInstallReviewRecoverySeed = true
    }

    private func loadPersistenceState() async throws -> UITestReviewPersistenceState {
        try await ensureReviewRecoverySeedInstalled()
        let state: UITestReviewPersistenceState
        if let data = try await accountProjection?.reviewStateData() {
            state = try JSONDecoder().decode(UITestReviewPersistenceState.self, from: data)
        } else {
            state = try persistenceStore.load()
        }
        guard state.pendingReviews.allSatisfy({ $0.snapshot(fixture: fixture) != nil }) else {
            throw UITestReviewPersistenceStoreError.reviewRecoverySeedMismatch
        }
        return state
    }

    private func savePersistenceState(
        _ state: UITestReviewPersistenceState
    ) async throws {
        try await ensureReviewRecoverySeedInstalled()
        if let accountProjection {
            let data = try persistenceStore.prepareWrite(state)
            try await accountProjection.saveReviewStateData(data)
            persistenceStore.recordSuccessfulWrite()
        } else {
            try persistenceStore.save(state)
        }
    }

    func quarantineStaleReviewWork(_ request: ReviewRecoveryQuarantineRequest) async throws {
        try await ensureReviewRecoverySeedInstalled()
        try Task.checkCancellation()
        if let accountProjection {
            let originalData = try await accountProjection.reviewStateData()
            let state = try originalData.map {
                try JSONDecoder().decode(UITestReviewPersistenceState.self, from: $0)
            } ?? persistenceStore.load()
            let next = try state.quarantining(request, fixture: fixture)
            let data = try persistenceStore.prepareWrite(next)
            try Task.checkCancellation()
            try await accountProjection.replaceReviewStateData(data, expected: originalData)
            persistenceStore.recordSuccessfulWrite()
        } else {
            try persistenceStore.quarantineStaleWork(request, fixture: fixture)
        }
    }

    func fetchReviewQuarantines() async throws -> [ReviewRecoveryQuarantine] {
        try await loadPersistenceState().reviewQuarantines
    }

    func fetchDeferredReviewCutoffs() async throws -> [Int: Date] {
        try await ReviewRecoveryQuarantine.deferredCutoffs(in: fetchReviewQuarantines())
    }

    func fetchOfflineReviewSynonyms() async throws -> [Int: [String]] {
        (fixture?.queueEntries ?? []).reduce(into: [:]) { values, entry in
            values[entry.subject.id] = entry.meaningSynonyms
        }
    }

    func fetchOfflineReviewCompletions() async throws -> [OfflineReviewCompletion] {
        let records = try await loadPersistenceState().offlineReviewCompletions ?? []
        return OfflineReviewCompletion.savedWork(records, ownerID: offlineReplayOwnerID, syncEnabled: offlineReplayEnabled)
    }

    func syncOfflineReviewBacklog(while canSend: @escaping @MainActor @Sendable () -> Bool) async throws -> Date? {
        guard offlineReplayEnabled, !isSyncingOfflineBacklog else { return nil }
        isSyncingOfflineBacklog = true
        defer { isSyncingOfflineBacklog = false }
        for completion in try await fetchOfflineReviewCompletions() where completion.syncStatus == .waiting {
            guard await canSend() else { break }
            let payload = completion.payload
            guard fixture?.queueEntries.contains(where: { completion.matches($0.assignment) }) == true,
                  !fetchSubmittedAssignmentIDs().contains(payload.assignmentID) else {
                try await setOfflineReviewSyncStatus(.scheduleChanged, for: completion)
                continue
            }
            guard try await setOfflineReviewSyncStatus(.unconfirmed, for: completion) else { continue }
            let review = try await submitReview(
                assignmentId: payload.assignmentID, incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: payload.incorrectReadingAnswers, createdAt: payload.createdAt
            )
            let receipt = ReviewMutationAcceptedResult(review: review, updatedAssignment: nil)
            guard receipt.isCoherent(with: payload),
                  review.data.startingSRSStage == completion.interval.srsStage else { continue }
            try await setOfflineReviewSyncStatus(.synced, for: completion.transitioning(to: .unconfirmed))
        }
        return nil
    }

    nonisolated func canCheckSavedReview(_ record: OfflineReviewCompletion) -> Bool {
        // The isolated fixture has assignment snapshots without server revisions.
        offlineReplayEnabled && record.belongsTo(offlineReplayOwnerID) &&
            record.canCheckUnconfirmedReview(requiresAssignmentRevision: false)
    }

    func allowFreshReview(afterUnconfirmedOfflineReview id: UUID) async throws -> Bool {
        guard !isSyncingOfflineBacklog, offlineReplayEnabled,
              let completion = try await fetchOfflineReviewCompletions().first(where: { $0.id == id }),
              canCheckSavedReview(completion),
              try await startReviewSession().contains(where: { completion.matches($0) }) else { return false }
        try await setOfflineReviewSyncStatus(.unconfirmedReviewAvailable, for: completion)
        return true
    }

    @discardableResult
    private func setOfflineReviewSyncStatus(
        _ status: OfflineReviewSyncStatus, for expected: OfflineReviewCompletion
    ) async throws -> Bool {
        guard let accountProjection else {
            return try persistenceStore.transitionOfflineReview(expected, to: status, fixture: fixture)
        }
        let original = try await accountProjection.reviewStateData()
        var state = try original.map {
            try JSONDecoder().decode(UITestReviewPersistenceState.self, from: $0)
        } ?? persistenceStore.load()
        guard try state.transitionOfflineReview(expected, to: status, fixture: fixture) else { return false }
        let data = try persistenceStore.prepareWrite(state)
        try Task.checkCancellation()
        try await accountProjection.replaceReviewStateData(data, expected: original)
        persistenceStore.recordSuccessfulWrite()
        return true
    }

    func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) async throws -> OfflineReviewCompletion {
        var state = try await loadPersistenceState()
        guard state.reviewSession == expected,
              state.pendingReviews.compactMap({ $0.snapshot(fixture: fixture) }).contains(pending),
              !state.reviewMutations.contains(where: { $0.payload.assignmentID == pending.assignmentID }) else {
            throw ReviewMutationError.journalMismatch
        }
        try expected.validateLocalFeedbackRecovery(pending: pending, mutations: [])
        guard offlineReplayEnabled else { throw OfflineReferenceError.unavailable }
        let completion = try expected.offlineCompletion(for: pending, ownerID: offlineReplayOwnerID)
        guard state.offlineReviewCompletions?.contains(where: { $0.id == completion.id }) != true else {
            throw ReviewMutationError.journalMismatch
        }
        state.pendingReviews.removeAll { $0.assignmentID == pending.assignmentID }
        state.reviewSession = successor
        state.offlineReviewCompletions = (state.offlineReviewCompletions ?? []) + [completion]
        try Task.checkCancellation()
        try await savePersistenceState(state)
        return completion
    }

    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        var state = try await loadPersistenceState()
        state.reviewSession = snapshot.retainingOfflineEvidence(from: state.reviewSession)
        try await savePersistenceState(state)
    }

    func clearReviewSession() async throws {
        var state = try await loadPersistenceState()
        // Opening an empty queue must not create a journal in an unchanged
        // account. A real saved session still uses the durable clear below.
        guard state.reviewSession != nil else { return }
        state.reviewSession = nil
        try await savePersistenceState(state)
    }

    private func replaceReviewMutation(
        _ snapshot: ReviewMutationSnapshot,
        in state: inout UITestReviewPersistenceState
    ) throws {
        guard let index = state.reviewMutations.firstIndex(where: {
            $0.payload.assignmentID == snapshot.payload.assignmentID
        }) else {
            throw ReviewMutationError.journalMissing(snapshot.payload.assignmentID)
        }
        state.reviewMutations[index] = snapshot
    }

    private func acceptedSubmission(
        for payload: ReviewMutationPayload
    ) -> UITestAcceptedReviewSubmission {
        UITestAcceptedReviewSubmission(
            assignmentID: payload.assignmentID,
            incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
            incorrectReadingAnswers: payload.incorrectReadingAnswers,
            createdAt: payload.createdAt
        )
    }

    func failNextPersistenceWriteForTesting() async {
        persistenceStore.failNextWrite()
    }

    func persistenceWriteCountsForTesting() async -> (attempts: Int, successes: Int) {
        persistenceStore.writeCounts()
    }

    func persistenceEnvelopeDataForTesting() async -> Data? {
        persistenceStore.encodedState()
    }

    func persistedReviewSessionForTesting() async throws -> ReviewSessionSnapshot? {
        try persistenceStore.load().reviewSession
    }
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        if let navigationMaterials {
            return try await navigationMaterials.fetchStudyMaterial(subjectID: subjectID)
        }
        guard let fixture,
              let entry = fixture.queueEntries.first(where: { $0.subject.id == subjectID }),
              !entry.meaningSynonyms.isEmpty || !entry.staleMeaningSynonyms.isEmpty else {
            return nil
        }
        let meaningSynonyms: [String]
        if fixture.studyMaterialSyncFailuresBeforeSuccess > 0,
           !synchronizedStudyMaterialSubjectIDs().contains(subjectID) {
            meaningSynonyms = entry.staleMeaningSynonyms
        } else {
            meaningSynonyms = entry.meaningSynonyms
        }
        return StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: meaningSynonyms,
            updatedAt: UITestDashboardFixture.now
        )
    }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        if let subject = fixture?.queueEntries.first(where: { $0.subject.id == id })?.subject {
            return subject
        }
        if let subject = navigationSubjects.first(where: { $0.id == id }) { return subject }
        return try acceptedFinalizationRecoverySubjects()[id]
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        let requestedIDs = Set(ids)
        var subjectsByID = try acceptedFinalizationRecoverySubjects()
        for subject in navigationSubjects where requestedIDs.contains(subject.id) {
            subjectsByID[subject.id] = subject
        }
        for entry in fixture?.queueEntries ?? [] where requestedIDs.contains(entry.subject.id) {
            subjectsByID[entry.subject.id] = entry.subject
        }
        return subjectsByID.values
            .filter { requestedIDs.contains($0.id) }
            .sorted { $0.id < $1.id }
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await fetchSubjectDetails(ids: ids)
    }

    private func acceptedFinalizationRecoverySubjects() throws -> [Int: SubjectSnapshot] {
        guard let reviewLifecycleRuntime,
              reviewLifecycleRuntime.script == .acceptedFinalizationWriteFailsOnce else {
            return [:]
        }
        let recovery = try reviewLifecycleRuntime.script
            .makeAcceptedFinalizationRecoveryJournal()
        return try recovery.session.validatedLocalSubjects()
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        if let navigationMaterials {
            try await navigationMaterials.syncStudyMaterials(subjectIDs: subjectIDs)
            return
        }
        guard let fixture,
              fixture.studyMaterialSyncFailuresBeforeSuccess > 0 else {
            return
        }
        let requestedIDs = Set(subjectIDs ?? fixture.queueEntries.map { $0.subject.id })
        let matchingIDs = Set(fixture.queueEntries.map { $0.subject.id }).intersection(requestedIDs)
        guard !matchingIDs.isEmpty else { return }

        if let key = studyMaterialSyncFailureCountStorageKey {
            let failureCount = defaults.integer(forKey: key)
            if failureCount < fixture.studyMaterialSyncFailuresBeforeSuccess {
                defaults.set(failureCount + 1, forKey: key)
                throw NetworkError.noConnection
            }
        }

        guard let key = synchronizedStudyMaterialSubjectIDsStorageKey else { return }
        var synchronizedSubjectIDs = synchronizedStudyMaterialSubjectIDs()
        synchronizedSubjectIDs.formUnion(matchingIDs)
        defaults.set(Array(synchronizedSubjectIDs).sorted(), forKey: key)
    }

    private func synchronizedStudyMaterialSubjectIDs() -> Set<Int> {
        guard let key = synchronizedStudyMaterialSubjectIDsStorageKey else { return [] }
        return Set(defaults.array(forKey: key)?.compactMap { $0 as? Int } ?? [])
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        isolation.recordMutation(
            kind: .studyMaterialUpdate,
            targetID: String(subjectID),
            payload: [
                "meaningNote": meaningNote ?? "",
                "readingNote": readingNote ?? "",
                "meaningSynonyms": meaningSynonyms.joined(separator: "|")
            ],
            result: .succeeded
        )
        return StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: UITestDashboardFixture.now
        )
    }
}

struct UITestLessonQueueReadFixture: Sendable {
    let script: HermeticFixtureLessonQueueReadScript
    let executor: HermeticFixtureScriptExecutor

    func beforeRequest() async throws {
        let result = try await executor.executeLessonQueueRead(script)
        switch result.terminal {
        case .succeeded:
            return
        case .offline:
            throw NetworkError.noConnection
        case .serverUnavailable(let statusCode):
            throw NetworkError.serverError(statusCode: statusCode)
        case .rateLimited(let retryAfterSeconds):
            throw NetworkError.rateLimited(retryAfter: retryAfterSeconds)
        }
    }
}

actor UITestLessonSessionRepository: LessonSessionRepositoryProtocol {
    static let completionEnvelopeStorageKey = "LessonSession.completionEnvelope.v1"

    private struct CompletionEnvelope: Codable, Equatable {
        let assignmentID: Int
        let startedAt: Date
    }

    private enum CompletionEnvelopeState {
        case empty
        case value(CompletionEnvelope)
        case corrupt
    }

    let queue: [LessonQueueItemSnapshot]
    let relatedSubjects: [SubjectSnapshot]
    let recoveryState: UITestLessonRecoveryState?
    private let queueReadFixture: UITestLessonQueueReadFixture?
    private let queueReadOnlyForPicker: Bool
    private let pickerReturnsEmpty: Bool
    let completionFailureAssignmentID: Int?
    let completionScript: UITestLessonCompletionScript?
    let relatedSubjectsDelayIDs: Set<Int>
    let relatedSubjectsDelayNanoseconds: UInt64
    let relatedSubjectsFailureIDs: Set<Int>
    let relatedSubjectsOmitOnceIDs: Set<Int>
    let persistenceState: UITestLessonPersistenceState
    let seededStartedAt: [Date]
    private let canonicalSeededStartsByAssignmentID: [Int: Date]?
    let now: @Sendable () -> Date
    let defaults: UserDefaults
    let isolation: FixtureIsolationBoundary
    private var didInjectRelatedSubjectsFailure = false
    private let accountProjection: UITestFixtureAccountProjectionStore?
    private var didInjectRelatedSubjectsOmission = false
    private let studyCalendar: Calendar

    init(
        queue: [LessonQueueItemSnapshot],
        relatedSubjects: [SubjectSnapshot],
        recoveryState: UITestLessonRecoveryState?,
        queueReadFixture: UITestLessonQueueReadFixture? = nil,
        queueReadOnlyForPicker: Bool = false,
        pickerReturnsEmpty: Bool = false,
        completionFailureAssignmentID: Int?,
        completionScript: UITestLessonCompletionScript?,
        relatedSubjectsDelayIDs: Set<Int> = [],
        relatedSubjectsDelayNanoseconds: UInt64 = 0,
        relatedSubjectsFailureIDs: Set<Int> = [],
        relatedSubjectsOmitOnceIDs: Set<Int> = [],
        persistenceState: UITestLessonPersistenceState = .clean,
        seededStartedAt: [Date] = [],
        canonicalSeededStartsByAssignmentID: [Int: Date]? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        defaults: UserDefaults,
        isolation: FixtureIsolationBoundary,
        accountProjection: UITestFixtureAccountProjectionStore? = nil,
        studyCalendar: Calendar = .current
    ) {
        self.queue = queue
        self.relatedSubjects = relatedSubjects
        self.recoveryState = recoveryState
        self.queueReadFixture = queueReadFixture
        self.queueReadOnlyForPicker = queueReadOnlyForPicker
        self.pickerReturnsEmpty = pickerReturnsEmpty
        precondition(
            !queueReadOnlyForPicker || queueReadFixture != nil,
            "Picker-only queue reads require an explicit typed fixture script."
        )
        precondition(
            recoveryState == nil || queueReadFixture == nil,
            "Legacy and typed Lesson queue recovery cannot both own one repository."
        )
        self.completionFailureAssignmentID = completionFailureAssignmentID
        self.completionScript = completionScript
        self.relatedSubjectsDelayIDs = relatedSubjectsDelayIDs
        self.relatedSubjectsDelayNanoseconds = relatedSubjectsDelayNanoseconds
        self.relatedSubjectsFailureIDs = relatedSubjectsFailureIDs
        self.relatedSubjectsOmitOnceIDs = relatedSubjectsOmitOnceIDs
        self.persistenceState = persistenceState
        self.seededStartedAt = seededStartedAt
        self.canonicalSeededStartsByAssignmentID = canonicalSeededStartsByAssignmentID
        self.now = now
        self.defaults = defaults
        self.isolation = isolation
        self.accountProjection = accountProjection
        self.studyCalendar = studyCalendar
        if persistenceState == .corrupted,
           !defaults.bool(forKey: "LessonSession.persistence.corruptionSeeded") {
            let corruptData = Data("fixture-corrupt-lesson-session".utf8)
            defaults.set(corruptData, forKey: "LessonSession.snapshot")
            defaults.set(corruptData, forKey: "LessonSession.persistence.quarantine.v1")
            defaults.set(true, forKey: "LessonSession.persistence.corrupt")
            defaults.set(true, forKey: "LessonSession.persistence.corruptionSeeded")
        }
    }

    private var storagePrefix: String? { "LessonSession" }

    private var sessionStorageKey: String? {
        storagePrefix.map { "\($0).snapshot" }
    }

    private var completedAssignmentsStorageKey: String? {
        storagePrefix.map { "\($0).completedAssignments" }
    }

    private var completionFailureStorageKey: String? {
        storagePrefix.map { "\($0).injectedCompletionFailure" }
    }

    private var completionResponseLossStorageKey: String? {
        storagePrefix.map { "\($0).completionResponseLossAssignmentID" }
    }

    private var completionRetryAuthorizationStorageKey: String? {
        storagePrefix.map { "\($0).completionRetryAuthorizationAssignmentID" }
    }

    private var completionResponseLossConsumedStorageKey: String? {
        storagePrefix.map { "\($0).completionResponseLossConsumed" }
    }

    private var sessionQuarantineStorageKey: String {
        "LessonSession.persistence.quarantine.v1"
    }

    private var sessionCorruptionMarkerStorageKey: String {
        "LessonSession.persistence.corrupt"
    }

    private var sessionWriteFailureConsumedStorageKey: String {
        "LessonSession.persistence.writeFailureConsumed"
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        try await accountProjection?.requireStudyMutationSupport()
        _ = try await accountProjection?.snapshot()
        if !queueReadOnlyForPicker {
            try await queueReadFixture?.beforeRequest()
        }
        try await recoveryState?.beforeRequest()

        let availableQueue = availableLessonQueue()
        if let session = try await loadPersistedLessonSession() {
            let queueByID = Dictionary(
                uniqueKeysWithValues: availableQueue.map { ($0.assignmentID, $0) }
            )
            let restoredQueue = session.remainingAssignmentIDs.compactMap { queueByID[$0] }
            if !restoredQueue.isEmpty {
                return restoredQueue
            }
            if session.pendingCompletionAssignmentID == nil {
                try await discardPersistedLessonSession()
            }
        }

        let settings = await fetchStudySettings()
        let batchSize = min(max(settings.lessonBatchSize, 3), 10)
        let dailyRemaining = try await fetchDailyLessonAllowance()
        return Array(availableQueue.prefix(min(batchSize, dailyRemaining)))
    }

    func fetchDailyLessonAllowance() async throws -> Int {
        _ = try await accountProjection?.snapshot()
        let settings = await fetchStudySettings()
        let calendar = studyCalendar
        let today = now()
        let acceptedStarts = loadAcceptedLessonStarts()
        let startedDates: [Date]
        if var startsByAssignmentID = canonicalSeededStartsByAssignmentID {
            // A restored confirmed assignment and its receipt are one start.
            // Different assignments with equal dates remain distinct lessons.
            startsByAssignmentID.merge(acceptedStarts) { _, accepted in accepted }
            startedDates = Array(startsByAssignmentID.values)
        } else {
            startedDates = seededStartedAt + Array(acceptedStarts.values)
        }
        let startedToday = startedDates.count {
            calendar.isDate($0, inSameDayAs: today)
        }
        return max(0, settings.maximumDailyLessons - startedToday)
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        try await accountProjection?.requireStudyMutationSupport()
        _ = try await accountProjection?.snapshot()
        try await queueReadFixture?.beforeRequest()
        try await recoveryState?.beforeRequest()
        // Model a fresh availability read becoming empty after a study snapshot
        // was loaded. The ordinary queue and its saved session stay untouched.
        // This read also serves the zero-cap probe; scoped picker scenarios use
        // a positive daily maximum so opening study does not consume the script.
        return pickerReturnsEmpty ? [] : availableLessonQueue()
    }

    private func availableLessonQueue() -> [LessonQueueItemSnapshot] {
        guard let completedAssignmentsStorageKey,
              let data = defaults.data(forKey: completedAssignmentsStorageKey),
              let completedAssignmentIDs = try? JSONDecoder().decode(Set<Int>.self, from: data) else {
            return queue
        }
        return queue.filter { !completedAssignmentIDs.contains($0.assignmentID) }
    }

    // Availability follows accepted server-side fixture state, not answers or
    // pending attempts. Reading Today must not consume Lesson failure scripts.
    func availableLessonSubjectIDs() -> [Int] {
        availableLessonQueue().map { $0.subject.id }
    }

    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        if !didInjectRelatedSubjectsFailure,
           !relatedSubjectsFailureIDs.isDisjoint(with: ids) {
            didInjectRelatedSubjectsFailure = true
            throw NetworkError.serverError(statusCode: 503)
        }
        if relatedSubjectsDelayNanoseconds > 0,
           !relatedSubjectsDelayIDs.isDisjoint(with: ids) {
            try await Task.sleep(nanoseconds: relatedSubjectsDelayNanoseconds)
        }
        let allSubjects = queue.map(\.subject) + relatedSubjects
        var result = allSubjects.filter { ids.contains($0.id) }
        if !didInjectRelatedSubjectsOmission,
           !relatedSubjectsOmitOnceIDs.isDisjoint(with: ids) {
            didInjectRelatedSubjectsOmission = true
            result.removeAll { relatedSubjectsOmitOnceIDs.contains($0.id) }
        }
        return result
    }

    func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        try await accountProjection?.requireStudyMutationSupport()
        // Admit or quarantine an older namespace before any new fixture receipt.
        _ = try await accountProjection?.snapshot()
        guard let completedAssignmentsStorageKey else { return }
        var completedAssignmentIDs = loadCompletedAssignmentIDs(
            storageKey: completedAssignmentsStorageKey
        )
        if completedAssignmentIDs.contains(assignmentID) {
            // A server receipt from a lost response is not client confirmation.
            guard accountProjection == nil
                || storedAssignmentID(forKey: completionResponseLossStorageKey) != assignmentID else {
                throw LessonCompletionReconciliationError.unavailable
            }
            if let acceptedStart = loadAcceptedLessonStarts()[assignmentID] {
                try await accountProjection?.publishConfirmedLesson(
                    assignmentID: assignmentID, startedAt: acceptedStart
                )
            }
            if case .empty = completionEnvelopeState() {
                // A clean completed Assignment is already idempotent and must not
                // create a new mutation envelope.
            } else {
                try validateOrRecordCompletionEnvelope(
                    assignmentID: assignmentID,
                    startedAt: startedAt
                )
                clearCompletionEnvelope()
                clearCompletionRecoveryMarkers(assignmentID: assignmentID)
            }
            isolation.recordMutation(
                kind: .lessonCompletion,
                targetID: String(assignmentID),
                result: .deduplicated
            )
            return
        }
        try validateOrRecordCompletionEnvelope(
            assignmentID: assignmentID,
            startedAt: startedAt
        )
        if let completionScript,
           let responseLossAssignmentID = storedAssignmentID(
               forKey: completionResponseLossStorageKey
           ) {
            guard responseLossAssignmentID == assignmentID else {
                isolation.recordMutation(
                    kind: .lessonCompletion,
                    targetID: String(assignmentID),
                    result: .failed("conflictingIdempotencyPayload")
                )
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
            switch completionScript {
            case .responseLostAcceptedOnce:
                isolation.recordMutation(
                    kind: .lessonCompletion,
                    targetID: String(assignmentID),
                    result: .deduplicated
                )
                return
            case .responseLostNotAcceptedOnce:
                guard storedAssignmentID(
                    forKey: completionRetryAuthorizationStorageKey
                ) == assignmentID else {
                    throw LessonCompletionReconciliationError.unavailable
                }
            case .responseLostUnknown:
                throw LessonCompletionReconciliationError.unavailable
            }
        }
        if assignmentID == completionFailureAssignmentID,
           let completionFailureStorageKey,
           !defaults.bool(forKey: completionFailureStorageKey) {
            defaults.set(true, forKey: completionFailureStorageKey)
            isolation.recordMutation(
                kind: .lessonCompletion,
                targetID: String(assignmentID),
                result: .failed("noConnection")
            )
            throw NetworkError.noConnection
        }

        if let completionScript,
           let completionResponseLossStorageKey,
           let completionResponseLossConsumedStorageKey,
           !defaults.bool(forKey: completionResponseLossConsumedStorageKey) {
            defaults.set(true, forKey: completionResponseLossConsumedStorageKey)
            defaults.set(assignmentID, forKey: completionResponseLossStorageKey)
            switch completionScript {
            case .responseLostAcceptedOnce:
                completedAssignmentIDs.insert(assignmentID)
                recordAcceptedLessonStart(assignmentID: assignmentID, startedAt: startedAt)
                saveCompletedAssignmentIDs(
                    completedAssignmentIDs,
                    storageKey: completedAssignmentsStorageKey
                )
                isolation.recordMutation(
                    kind: .lessonCompletion,
                    targetID: String(assignmentID),
                    result: .acceptedResponseLost("noConnection")
                )
            case .responseLostNotAcceptedOnce:
                isolation.recordMutation(
                    kind: .lessonCompletion,
                    targetID: String(assignmentID),
                    result: .failed("responseLostNotAccepted")
                )
            case .responseLostUnknown:
                isolation.recordMutation(
                    kind: .lessonCompletion,
                    targetID: String(assignmentID),
                    result: .failed("responseLostUnknown")
                )
            }
            throw NetworkError.noConnection
        }

        completedAssignmentIDs.insert(assignmentID)
        recordAcceptedLessonStart(assignmentID: assignmentID, startedAt: startedAt)
        saveCompletedAssignmentIDs(
            completedAssignmentIDs,
            storageKey: completedAssignmentsStorageKey
        )
        try await accountProjection?.publishConfirmedLesson(
            assignmentID: assignmentID, startedAt: startedAt
        )
        clearCompletionEnvelope()
        clearCompletionRecoveryMarkers(assignmentID: assignmentID)
        isolation.recordMutation(
            kind: .lessonCompletion,
            targetID: String(assignmentID),
            result: .succeeded
        )
    }

    func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation {
        try await accountProjection?.requireStudyMutationSupport()
        guard let completionScript,
              let responseLossAssignmentID = storedAssignmentID(
                  forKey: completionResponseLossStorageKey
              ) else {
            if let completedAssignmentsStorageKey,
               loadCompletedAssignmentIDs(storageKey: completedAssignmentsStorageKey)
                .contains(assignmentID) {
                if let acceptedStart = loadAcceptedLessonStarts()[assignmentID] {
                    try await accountProjection?.publishConfirmedLesson(
                        assignmentID: assignmentID, startedAt: acceptedStart
                    )
                }
                clearCompletionEnvelope()
                return .confirmedStarted
            }
            return .confirmedNotStarted
        }
        guard responseLossAssignmentID == assignmentID else {
            throw LessonCompletionReconciliationError.unavailable
        }
        switch completionScript {
        case .responseLostAcceptedOnce:
            guard let acceptedStart = loadAcceptedLessonStarts()[assignmentID] else {
                throw LessonCompletionReconciliationError.unavailable
            }
            try await accountProjection?.publishConfirmedLesson(
                assignmentID: assignmentID, startedAt: acceptedStart
            )
            clearCompletionRecoveryMarkers(assignmentID: assignmentID)
            clearCompletionEnvelope()
            return .confirmedStarted
        case .responseLostNotAcceptedOnce:
            if let completionRetryAuthorizationStorageKey {
                defaults.set(assignmentID, forKey: completionRetryAuthorizationStorageKey)
            }
            return .confirmedNotStarted
        case .responseLostUnknown:
            throw LessonCompletionReconciliationError.unavailable
        }
    }

    private func loadCompletedAssignmentIDs(storageKey: String) -> Set<Int> {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode(Set<Int>.self, from: data)) ?? []
    }

    private func loadAcceptedLessonStarts() -> [Int: Date] {
        var starts: [Int: Date] = [:]
        if let data = defaults.data(forKey: "LessonSession.acceptedStarts.v1") {
            // Fixture corruption must not silently replenish an allowance.
            guard let decoded = try? JSONDecoder().decode([Int: Date].self, from: data) else {
                preconditionFailure("Fixture accepted Lesson timestamps are corrupt.")
            }
            starts = decoded
        }
        if let completedAssignmentsStorageKey {
            let missingDates = loadCompletedAssignmentIDs(storageKey: completedAssignmentsStorageKey)
                .subtracting(starts.keys)
            if !missingDates.isEmpty {
                // Legacy fixture receipts contain IDs only. Preserve them and
                // conservatively count them on their first migration day; never
                // rewrite a pending submission's idempotency timestamp.
                let migrationDate = now()
                for id in missingDates { starts[id] = migrationDate }
                saveAcceptedLessonStarts(starts)
            }
        }
        return starts
    }

    private func recordAcceptedLessonStart(assignmentID: Int, startedAt: Date) {
        var starts = loadAcceptedLessonStarts()
        guard starts[assignmentID] == nil else { return }
        starts[assignmentID] = startedAt
        saveAcceptedLessonStarts(starts)
    }

    private func saveAcceptedLessonStarts(_ starts: [Int: Date]) {
        guard let data = try? JSONEncoder().encode(starts) else {
            preconditionFailure("Fixture accepted Lesson timestamps cannot be encoded.")
        }
        defaults.set(data, forKey: "LessonSession.acceptedStarts.v1")
    }

    private func saveCompletedAssignmentIDs(_ assignmentIDs: Set<Int>, storageKey: String) {
        guard let data = try? JSONEncoder().encode(assignmentIDs) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func storedAssignmentID(forKey key: String?) -> Int? {
        guard let key, let number = defaults.object(forKey: key) as? NSNumber else {
            return nil
        }
        return number.intValue
    }

    private func validateOrRecordCompletionEnvelope(
        assignmentID: Int,
        startedAt: Date
    ) throws {
        let requested = CompletionEnvelope(assignmentID: assignmentID, startedAt: startedAt)
        switch completionEnvelopeState() {
        case .empty:
            guard let data = try? JSONEncoder().encode(requested) else {
                recordCompletionEnvelopeConflict(assignmentID: assignmentID)
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
            defaults.set(data, forKey: Self.completionEnvelopeStorageKey)
            guard case .value(let stored) = completionEnvelopeState(),
                  stored == requested else {
                recordCorruptCompletionEnvelope(assignmentID: assignmentID)
                throw FixtureMutationContractError.corruptIdempotencyEnvelope
            }
        case .value(let stored):
            guard stored == requested else {
                recordCompletionEnvelopeConflict(assignmentID: assignmentID)
                throw FixtureMutationContractError.conflictingIdempotencyPayload
            }
        case .corrupt:
            recordCorruptCompletionEnvelope(assignmentID: assignmentID)
            throw FixtureMutationContractError.corruptIdempotencyEnvelope
        }
    }

    private func completionEnvelopeState() -> CompletionEnvelopeState {
        guard let object = defaults.object(forKey: Self.completionEnvelopeStorageKey) else {
            return .empty
        }
        guard let data = object as? Data,
              let envelope = try? JSONDecoder().decode(CompletionEnvelope.self, from: data),
              envelope.assignmentID > 0,
              envelope.startedAt.timeIntervalSinceReferenceDate.isFinite else {
            return .corrupt
        }
        return .value(envelope)
    }

    private func clearCompletionEnvelope() {
        defaults.removeObject(forKey: Self.completionEnvelopeStorageKey)
    }

    private func clearCompletionRecoveryMarkers(assignmentID: Int) {
        guard storedAssignmentID(forKey: completionResponseLossStorageKey) == assignmentID else {
            return
        }
        if let completionResponseLossStorageKey {
            defaults.removeObject(forKey: completionResponseLossStorageKey)
        }
        if let completionRetryAuthorizationStorageKey {
            defaults.removeObject(forKey: completionRetryAuthorizationStorageKey)
        }
    }

    private func recordCompletionEnvelopeConflict(assignmentID: Int) {
        isolation.recordMutation(
            kind: .lessonCompletion,
            targetID: String(assignmentID),
            result: .failed("conflictingIdempotencyPayload")
        )
    }

    private func recordCorruptCompletionEnvelope(assignmentID: Int) {
        isolation.recordMutation(
            kind: .lessonCompletion,
            targetID: String(assignmentID),
            result: .failed("corruptIdempotencyEnvelope")
        )
    }

    func resetCorruptedCompletionEnvelope() -> Bool {
        guard case .corrupt = completionEnvelopeState() else { return false }
        clearCompletionEnvelope()
        if case .empty = completionEnvelopeState() { return true }
        return false
    }

    func fetchLessonSession() async -> LessonSessionSnapshot? {
        try? await loadPersistedLessonSession()
    }

    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        try? await persistLessonSession(session)
    }

    func clearLessonSession() async {
        try? await discardPersistedLessonSession()
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        _ = try await accountProjection?.snapshot()
        try enforceReadableLessonSessionPersistence()
        guard let sessionStorageKey,
              let data = defaults.data(forKey: sessionStorageKey) else {
            return nil
        }
        do {
            return try JSONDecoder().decode(LessonSessionSnapshot.self, from: data)
        } catch {
            defaults.set(data, forKey: sessionQuarantineStorageKey)
            defaults.set(true, forKey: sessionCorruptionMarkerStorageKey)
            defaults.removeObject(forKey: sessionStorageKey)
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        _ = try await accountProjection?.snapshot()
        try enforceReadableLessonSessionPersistence()
        let targetID = session.currentStudyAssignmentID
            ?? session.pendingCompletionAssignmentID
            ?? session.remainingAssignmentIDs.first
        let payload = [
            "phase": session.phase.rawValue,
            "remainingAssignmentIDs": session.remainingAssignmentIDs.map(String.init)
                .joined(separator: ","),
            "draftAnswer": session.draftAnswer ?? ""
        ]
        if persistenceState == .writeFailsOnce,
           !defaults.bool(forKey: sessionWriteFailureConsumedStorageKey) {
            defaults.set(true, forKey: sessionWriteFailureConsumedStorageKey)
            isolation.recordMutation(
                kind: .lessonSessionSave,
                targetID: targetID.map(String.init),
                payload: payload,
                result: .failed("replacementFailed")
            )
            throw LessonSessionPersistenceError.replacementFailed
        }
        guard let sessionStorageKey,
              let data = try? JSONEncoder().encode(session) else {
            throw LessonSessionPersistenceError.replacementFailed
        }
        defaults.set(data, forKey: sessionStorageKey)
        guard defaults.data(forKey: sessionStorageKey) == data else {
            throw LessonSessionPersistenceError.replacementFailed
        }
        isolation.recordMutation(
            kind: .lessonSessionSave,
            targetID: targetID.map(String.init),
            payload: payload,
            result: .succeeded
        )
    }

    func discardPersistedLessonSession() async throws {
        _ = try await accountProjection?.snapshot()
        try enforceReadableLessonSessionPersistence()
        guard let sessionStorageKey else { return }
        defaults.removeObject(forKey: sessionStorageKey)
        guard defaults.data(forKey: sessionStorageKey) == nil else {
            throw LessonSessionPersistenceError.replacementFailed
        }
        isolation.recordMutation(kind: .lessonSessionClear, result: .succeeded)
    }

    func resetLessonSessionPersistence() async throws {
        guard let sessionStorageKey else {
            throw LessonSessionPersistenceError.resetFailed
        }
        defaults.removeObject(forKey: sessionStorageKey)
        defaults.removeObject(forKey: sessionQuarantineStorageKey)
        defaults.removeObject(forKey: sessionCorruptionMarkerStorageKey)
        defaults.removeObject(forKey: sessionWriteFailureConsumedStorageKey)
        guard defaults.data(forKey: sessionStorageKey) == nil,
              defaults.data(forKey: sessionQuarantineStorageKey) == nil,
              defaults.object(forKey: sessionCorruptionMarkerStorageKey) == nil else {
            throw LessonSessionPersistenceError.resetFailed
        }
        isolation.recordMutation(
            kind: .lessonSessionClear,
            payload: ["recovery": "resetCorruptProgress"],
            result: .succeeded
        )
    }

    private func enforceReadableLessonSessionPersistence() throws {
        guard !defaults.bool(forKey: sessionCorruptionMarkerStorageKey),
              defaults.data(forKey: sessionQuarantineStorageKey) == nil else {
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
    }

    func fetchStudySettings() async -> StudySettingsSnapshot {
        await UITestSettingsRepository(
            now: UITestDashboardFixture.now,
            defaults: defaults,
            isolation: isolation
        ).loadStudySettings()
    }
}

actor UITestLessonRecoveryState {
    private let delayNanoseconds: UInt64
    private var failuresRemaining: Int

    init(delayNanoseconds: UInt64, failuresRemaining: Int) {
        self.delayNanoseconds = delayNanoseconds
        self.failuresRemaining = failuresRemaining
    }

    func beforeRequest() async throws {
        try await Task.sleep(nanoseconds: delayNanoseconds)
        guard failuresRemaining > 0 else { return }
        failuresRemaining -= 1
        throw NetworkError.noConnection
    }
}

private struct UITestLessonMeaningSourceFixture: Sendable {
    let script: HermeticFixtureValidationScript
    let executor: HermeticFixtureScriptExecutor

    private struct UnavailableSource: LocalizedError {
        var errorDescription: String? { "The fixture meaning answer source is unavailable." }
    }

    func beforeRequest() async throws {
        try Task.checkCancellation()
        let result = try await executor.executeValidation(surface: .lessonMeaningSource, script: script)
        try Task.checkCancellation()
        switch result.terminal {
        case .resolved(.accepted):
            return
        case .resolved(.rejected), .resolved(.unknown):
            // An unavailable lookup is not an empty synonym set or an answer grade.
            throw UnavailableSource()
        case .failed(.offline):
            throw NetworkError.noConnection
        case .failed(.serverUnavailable(let statusCode)):
            throw NetworkError.serverError(statusCode: statusCode)
        case .failed(.rateLimited(let retryAfterSeconds)):
            throw NetworkError.rateLimited(retryAfter: retryAfterSeconds)
        }
    }
}

private struct UITestLessonStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    let acceptedMaterialRepository: UITestSubjectStudyMaterialRepository
    let meaningSourceFixture: UITestLessonMeaningSourceFixture?

    init(
        acceptedMaterialRepository: UITestSubjectStudyMaterialRepository,
        meaningSourceFixture: UITestLessonMeaningSourceFixture? = nil
    ) {
        self.acceptedMaterialRepository = acceptedMaterialRepository
        self.meaningSourceFixture = meaningSourceFixture
    }

    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {}

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try await meaningSourceFixture?.beforeRequest()
        // Explicit empty edits override seeds. The captured repository also keeps
        // this factory bound to its original account generation after sign-out.
        if let accepted = try await acceptedMaterialRepository.acceptedResult(subjectID: subjectID) {
            return accepted.snapshot
        }
        return UITestInitialLessonStudyMaterials.snapshot(subjectID: subjectID)
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        try await acceptedMaterialRepository.upsertStudyMaterial(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms
        )
    }
}

private struct UITestUsagePatternRepository: UsagePatternRepositoryProtocol {
    func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] {
        if subject.id == 301 {
            return [
                UsagePattern(
                    name: "〜の部屋",
                    combinations: [
                        UsageCombination(japanese: "私の部屋", meaning: "my room"),
                        UsageCombination(japanese: "子供の部屋", meaning: "children’s room")
                    ]
                ),
                UsagePattern(
                    name: "部屋で〜",
                    combinations: [
                        UsageCombination(japanese: "部屋で勉強する", meaning: "to study in a room")
                    ]
                )
            ]
        }
        guard subject.id == 102 else { return [] }
        return [
            UsagePattern(
                name: "学校で〜",
                combinations: [
                    UsageCombination(japanese: "学校で学ぶ", meaning: "to learn at school"),
                    UsageCombination(japanese: "学校でする", meaning: "to do at school")
                ]
            ),
            UsagePattern(
                name: "学校の〜",
                combinations: [
                    UsageCombination(japanese: "学校の先生", meaning: "schoolteacher")
                ]
            ),
            UsagePattern(
                name: "学校に〜",
                combinations: [
                    UsageCombination(japanese: "学校に行く", meaning: "to go to school")
                ]
            )
        ]
    }
}

private struct UITestEmptyTabRepository: ReviewSessionRepositoryProtocol,
    LessonSessionRepositoryProtocol,
    SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol,
    StudyMaterialRepositoryProtocol,
    ReviewHistoryRepositoryProtocol {

    func startReviewSession() async throws -> [AssignmentSnapshot] { [] }

    func submitReview(
        assignmentId _: Int,
        incorrectMeaningAnswers _: Int,
        incorrectReadingAnswers _: Int
    ) async throws -> Review {
        throw CancellationError()
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { [] }
    func upsertPendingReview(_: PendingReviewSnapshot) async throws {}
    func deletePendingReview(assignmentId _: Int) async throws {}
    func countHalfCompletions() async throws -> Int { 0 }
    func prunePendingReviews(validAssignmentIDs _: Set<Int>) async throws {}
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { [] }
    func upsertActiveQueueItem(_: ActiveQueueItemSnapshot) async throws {}
    func deleteActiveQueueItem(assignmentID _: Int, questionType _: String) async throws {}
    func clearActiveQueue() async throws {}
    func pruneActiveQueue(validAssignmentIDs _: Set<Int>) async throws {}
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { [] }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { [] }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { nil }
    func saveLessonSession(_: LessonSessionSnapshot) async {}
    func clearLessonSession() async {}
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }
    func fetchSubjectDetail(id _: Int) async throws -> SubjectSnapshot? { nil }
    func fetchSubjectDetails(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func fetchCachedSubjectDetails(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {}
    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? { nil }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: UITestDashboardFixture.now
        )
    }

    func fetchDailyReviewCounts(from _: Date, to _: Date) async throws -> [Date: Int] { [:] }
    func fetchSRSStageCounts() async throws -> SRSStageCounts { .empty }
}

enum FixtureDashboardReviewComparisonSelectionError: Error, Equatable, Sendable {
    case duplicateSelector
    case missingValue
    case unknownValue
}

enum FixtureDashboardReviewComparison: String, CaseIterable, Sendable {
    case equal
    case more
    case fewer

    static let argument = "-FixtureDashboardReviewComparison"

    static func resolve(arguments: [String]) throws -> Self? {
        let indices = arguments.indices.filter { arguments[$0] == argument }
        guard indices.count <= 1 else {
            throw FixtureDashboardReviewComparisonSelectionError.duplicateSelector
        }
        guard let index = indices.first else { return nil }
        let valueIndex = arguments.index(after: index)
        guard arguments.indices.contains(valueIndex),
              !arguments[valueIndex].hasPrefix("-") else {
            throw FixtureDashboardReviewComparisonSelectionError.missingValue
        }
        guard let selection = Self(rawValue: arguments[valueIndex]) else {
            throw FixtureDashboardReviewComparisonSelectionError.unknownValue
        }
        return selection
    }

    var completedCounts: (today: Int, previousDay: Int) {
        switch self {
        case .equal:
            (14, 14)
        case .more:
            (18, 14)
        case .fewer:
            (9, 14)
        }
    }
}

enum UITestDashboardFixture {
    // Inspect the same run-scoped journals as the study repositories. Loading a
    // lesson through its repository can quarantine data during this read-only check.
    static func hasUnfinishedStudy(in defaults: UserDefaults) -> Bool {
        if defaults.object(forKey: "LessonSession.snapshot") != nil
            || defaults.object(forKey: "LessonSession.persistence.quarantine.v1") != nil
            || defaults.bool(forKey: "LessonSession.persistence.corrupt") { return true }

        do {
            if try UITestFixtureAccountProjectionStore.storedReviewState(in: defaults)?.hasUnfinishedWork == true {
                return true
            }
            let store = UITestReviewPersistenceStore(defaults: defaults, storagePrefix: "ReviewSession")
            return try store.load().hasUnfinishedWork
        } catch {
            return true
        }
    }

    static func validateHistoryLessonReplaySelection(
        for scenario: UITestScenario, fixtureScenario: FixtureAccountScenario,
        arguments: [String], hasScript: Bool = false
    ) throws {
        guard arguments.contains(FixtureHistoryLessonReplay.argument) else { return }
        try FixtureHistoryLessonReplay.validate(
            scenario: scenario, fixtureScenario: fixtureScenario,
            arguments: arguments, hasScript: hasScript
        )
    }
    static let now = Date(timeIntervalSince1970: 1_736_956_800)
    // First versioned ordinary active seed. Legacy nil-revision accounts are
    // preserved and refused, never assigned new passed dates on restoration.
    private static let activeAccountSeedRevision = 1
    // Ordinary named roots declare unavailable lifetime history and reference
    // ownership separately from legacy/script policies. Never migrate old domains.
    private static let commonActiveAccountSeedRevision = 3
    private static let commonEmptyAccountSeedRevision = 3
    private static let commonHighWorkloadAccountSeedRevision = 2
    // A selected adjacent read gains its own checked account, never a migration
    // of ordinary revision-1 or historical diagnostic namespaces.
    private static let subjectAdjacentActiveAccountSeedRevision = 2
    private static let reviewQueueRateLimitAccountSeedRevision = 1
    // The declared no-work persona is not a newly registered user's first-Lesson
    // queue. Its first shared schema refuses legacy namespaces before any write.
    private static let noWorkNewUserSeedRevision = 1
    private static let criticalAccountSeedRevision = 1
    private static let reviewPreviewMixedSeedRevision = 1

    static func makeContainer(
        for scenario: UITestScenario,
        fixtureScenario: FixtureAccountScenario = .activeMidLevel,
        isolation: FixtureIsolationBoundary = FixtureIsolationBoundary(),
        fixtureRunID: String? = nil,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        fixtureScriptSelection: FixtureScriptLaunchSelection? = nil,
        fixtureScriptExecutor: HermeticFixtureScriptExecutor? = nil
    ) -> UITestDashboardAppContainer {
        do {
            return try makeValidatedContainer(
                for: scenario,
                fixtureScenario: fixtureScenario,
                isolation: isolation,
                fixtureRunID: fixtureRunID,
                arguments: arguments,
                fixtureScriptSelection: fixtureScriptSelection,
                fixtureScriptExecutor: fixtureScriptExecutor,
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
        } catch {
            preconditionFailure("Unable to compose hermetic fixture assets: \(error)")
        }
    }

    static func makeValidatedContainer(
        for scenario: UITestScenario,
        fixtureScenario: FixtureAccountScenario = .activeMidLevel,
        isolation: FixtureIsolationBoundary = FixtureIsolationBoundary(),
        fixtureRunID: String? = nil,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        fixtureScriptSelection: FixtureScriptLaunchSelection? = nil,
        fixtureScriptExecutor: HermeticFixtureScriptExecutor? = nil,
        audioAssetProvider: any FixtureSilentAudioAssetProviding
    ) throws -> UITestDashboardAppContainer {
        let usesHistoryLessonReplay = arguments.contains(FixtureHistoryLessonReplay.argument)
        try validateHistoryLessonReplaySelection(
            for: scenario, fixtureScenario: fixtureScenario, arguments: arguments,
            hasScript: fixtureScriptSelection != nil || fixtureScriptExecutor != nil
        )
        let retainedActivityProbe = try HermeticProgressRetainedActivityProbe.resolve(
            arguments: arguments, fixtureScenario: fixtureScenario,
            hasScript: fixtureScriptSelection != nil
        )
        let resolvedAudioVerificationSelection = try FixtureAudioVerificationSelection.resolve(
            arguments: arguments
        )
        let dashboardReviewComparison = try FixtureDashboardReviewComparison.resolve(
            arguments: arguments
        )
        precondition(
            (fixtureScriptSelection == nil) == (fixtureScriptExecutor == nil),
            "Fixture script selection and executor must enter the container together."
        )
        let rootReviewFixtureLifecycleRuntime: RootReviewFixtureLifecycleRuntime?
        if let script = fixtureScriptSelection?.reviewLifecycleScript,
           let fixtureScriptExecutor {
            rootReviewFixtureLifecycleRuntime = RootReviewFixtureLifecycleRuntime(
                script: script,
                executor: fixtureScriptExecutor
            )
        } else {
            rootReviewFixtureLifecycleRuntime = nil
        }
        let resolvedRunID = fixtureRunID ?? "ephemeral-\(UUID().uuidString)"
        let dashboardRecoveryState = dashboardRecoveryState(arguments: arguments)
        let lessonRecoveryState = arguments.contains("-UITestLessonRecovery")
            ? UITestLessonRecoveryState(delayNanoseconds: 8_000_000_000, failuresRemaining: 1)
            : nil
        let lessonLowerContentVariant = UITestLessonLowerContentVariant.resolve(
            arguments: arguments
        )
        let lessonRelationshipDirective = UITestLessonRelationshipDirective.resolve(
            arguments: arguments
        )
        let ordinaryAccountFlags: Set<String> = [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario",
            // RootAppRuntime disposes only the selected fixture namespace before composition.
            "-FixtureResetPersistentState",
            // Presentation-only probe; preserve the canonical named account seed.
            "-FixtureTodayToolsCustomLayout"
        ]
        let usesLessonRelatedReplay = arguments.contains(FixtureLessonRelatedReplay.argument)
        let replayAccountFlags = ordinaryAccountFlags.union([FixtureLessonRelatedReplay.argument])
        if usesLessonRelatedReplay {
            // Admit only this named, authenticated active-account read fixture.
            // Mixed legacy/fault/script selectors must not gain canonical admission.
            guard scenario == .activeMidLevel, fixtureScenario == .activeMidLevel,
                  arguments.contains("-FixtureAccount"),
                  arguments.contains("-FixtureAccountAuthenticated"),
                  arguments.contains("-FixtureAccountScenario"),
                  arguments.filter({ $0 == FixtureLessonRelatedReplay.argument }).count == 1,
                  fixtureScriptSelection == nil,
                  arguments.filter({ $0.hasPrefix("-UITest") }).allSatisfy({ $0 == "-UITesting" }),
                  arguments.filter({ $0.hasPrefix("-Fixture") }).allSatisfy({ replayAccountFlags.contains($0) }) else {
                throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
            }
        }
        let admittedAccountFlags = usesLessonRelatedReplay ? replayAccountFlags : ordinaryAccountFlags
        let subjectAdjacentAccountFlags = ordinaryAccountFlags.union([
            FixtureScriptLaunchSelection.argument, "-FixtureManualLoadingControl", "-FixtureSettingsLoadHold"
        ])
        let usesCanonicalSubjectAdjacentAccount: Bool = {
            guard scenario == .activeMidLevel, fixtureScenario == .activeMidLevel,
                  arguments.contains("-FixtureAccountScenario"),
                  rootReviewFixtureLifecycleRuntime == nil,
                  case .read(surface: .subjectDetailAdjacent, _) = fixtureScriptSelection?.selector else {
                return false
            }
            return arguments.filter { $0.hasPrefix("-UITest") }.allSatisfy { $0 == "-UITesting" }
                && arguments.filter { $0.hasPrefix("-Fixture") }.allSatisfy {
                    subjectAdjacentAccountFlags.contains($0)
                }
        }()
        let permitsSharedAccountQueue = (fixtureScriptSelection == nil || usesCanonicalSubjectAdjacentAccount)
            && !arguments.contains("-FixtureReviewSingleRadical")
        let usesSharedFaultAccount = permitsSharedAccountQueue
            && !arguments.contains("-UITestScenario")
            && (fixtureScenario == .offline || fixtureScenario == .submissionFailsOnce)
        // Ordinary accounts adopt one declared seed. Dedicated probes retain
        // their own identities until explicitly admitted by a compatibility check.
        let usesOrdinaryAccountSelectors = fixtureScriptSelection == nil
            && rootReviewFixtureLifecycleRuntime == nil
            && arguments.filter { $0.hasPrefix("-UITest") }.allSatisfy {
                $0 == "-UITesting"
            }
            && arguments.filter { $0.hasPrefix("-Fixture") }.allSatisfy {
                admittedAccountFlags.contains($0)
            }
        let usesCanonicalActiveAccount = scenario == .activeMidLevel
            && fixtureScenario == .activeMidLevel && usesOrdinaryAccountSelectors
        // Community sign-in controls Community authority, not the underlying
        // WaniKani persona. Admit only these two explicit ordinary fixture modes.
        let usesCanonicalOrdinaryCommunityBase = scenario == .activeMidLevel
            && [.communityLoaded, .communitySignedOut].contains(fixtureScenario)
            && usesOrdinaryAccountSelectors
            && arguments.contains("-FixtureAccount")
            && arguments.contains("-FixtureAccountScenario")
            && arguments.contains("-FixtureAccountAuthenticated")
        let usesCanonicalCommonNamedAccount = usesCanonicalOrdinaryCommunityBase
            || (scenario == .activeMidLevel
                && [.activeMidLevel, .emptyQueues, .highWorkload].contains(fixtureScenario)
                && usesOrdinaryAccountSelectors
                && arguments.contains("-FixtureAccount")
                && arguments.contains("-FixtureAccountScenario"))
        // Only this named profile may use the small mixed queue. Allow the existing
        // submission-rate-limit probe, but never reinterpret legacy/script seeds.
        let previewAccountFlags = ordinaryAccountFlags.union(["-FixtureReviewSubmissionRateLimitedOnce"])
        let usesCanonicalReviewPreview = scenario == .activeMidLevel
            && fixtureScenario == .reviewPreviewMixed
            && fixtureScriptSelection == nil
            && arguments.filter { $0.hasPrefix("-UITest") }.allSatisfy { $0 == "-UITesting" }
            && arguments.filter { $0.hasPrefix("-Fixture") }.allSatisfy {
                previewAccountFlags.contains($0)
            }
        if fixtureScenario == .reviewPreviewMixed, !usesCanonicalReviewPreview {
            throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
        }
        let usesCanonicalReviewQueueRateLimitAccount = scenario == .reviewRateLimited
            && fixtureScenario == .rateLimited && usesOrdinaryAccountSelectors
        let usesCanonicalActiveSeedAccount = usesCanonicalActiveAccount
            || usesCanonicalReviewQueueRateLimitAccount || usesCanonicalSubjectAdjacentAccount
            || usesCanonicalOrdinaryCommunityBase
        // Account-level faults alter operations, not the underlying persona.
        // Explicit legacy probes/scripts retain their original isolated seeds.
        let accountContentScenario: UITestScenario =
            (usesSharedFaultAccount || usesCanonicalReviewQueueRateLimitAccount) ? .activeMidLevel : scenario
        let usesCanonicalEmptyAccount = scenario == .activeMidLevel
            && fixtureScenario == .emptyQueues && usesOrdinaryAccountSelectors
        let usesCanonicalNewUserAccount = scenario == .newFreeUser
            && fixtureScenario == .newUser && usesOrdinaryAccountSelectors
        let usesCanonicalFirstLessonsAccount = scenario == .newFreeUser
            && fixtureScenario == .newUserFirstLessons && usesOrdinaryAccountSelectors
        let usesCanonicalCriticalAccount = scenario == .activeMidLevel
            && fixtureScenario == .criticalItems && usesOrdinaryAccountSelectors
        // A named initial-only account cannot silently fall back to diagnostic seeds.
        // Reject before constructor metadata writers or local fixture receipts.
        if fixtureScenario == .newUserFirstLessons, !usesCanonicalFirstLessonsAccount {
            throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
        }
        var resolvedReviewFixture = try reviewFixture(
            for: scenario,
            arguments: arguments,
            audioAssetProvider: audioAssetProvider
        )
        var resolvedLessonQueue = try lessonQueue(
            for: accountContentScenario,
            arguments: arguments,
            lowerContentVariant: lessonLowerContentVariant,
            relationshipDirective: lessonRelationshipDirective,
            audioAssetProvider: audioAssetProvider
        )
        var resolvedDashboardAssignments = dashboardAssignments(for: accountContentScenario)
        var resolvedLessonRelatedSubjects = lessonRelatedSubjects(
            for: accountContentScenario,
            arguments: arguments,
            relationshipDirective: lessonRelationshipDirective
        )
        var resolvedLessonContentNotices: [Int: String] = [:]
        // The review-navigation probe needs the complete local definitions,
        // while its queue and account remain the selected review fixture.
        let browserContentScenario: UITestScenario = scenario == .reviewVocabulary
            && arguments.contains("-FixtureReviewSubjectNavigation") ? .activeMidLevel : accountContentScenario
        var resolvedBrowserSubjects = try browserSubjects(
            for: browserContentScenario,
            arguments: arguments,
            audioAssetProvider: audioAssetProvider
        )
        if arguments.contains("-FixtureReviewImageRadical"), let subject = resolvedReviewFixture?.subject {
            resolvedBrowserSubjects.removeAll { $0.id == subject.id }
            resolvedBrowserSubjects.append(subject)
        }
        if arguments.contains("-FixtureArtworkCatalog") {
            for (index, artwork) in radicalArtworkFixtures.enumerated() {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("artwork-\(artwork.slug).svg")
                try Data(artwork.svg.utf8).write(to: url, options: .atomic)
                resolvedBrowserSubjects.append(SubjectSnapshot(
                    id: 990_000 + index, object: "radical", characters: nil,
                    characterImages: [CharacterImage(url: url.absoluteString, contentType: "image/svg+xml")],
                    slug: artwork.slug, level: 1,
                    meanings: [MeaningSnapshot(meaning: artwork.name, primary: true, acceptedAnswer: true)],
                    readings: []))
            }
        }
        var resolvedSummary = summary(for: accountContentScenario)
        let initialLessonQueue = resolvedLessonQueue

        switch fixtureScenario {
        case .reviewPreviewMixed:
            let entries = try mixedReviewPreviewEntries(
                browserSubjects: resolvedBrowserSubjects,
                speech: resolvedReviewFixture?.subject
            )
            guard let first = entries.first else {
                throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
            }
            resolvedReviewFixture = UITestReviewFixture(
                assignment: first.assignment, subject: first.subject, entries: entries
            )
            resolvedDashboardAssignments = entries.map(\.assignment)
            resolvedBrowserSubjects = entries.map(\.subject)
            resolvedLessonQueue = []
            resolvedLessonRelatedSubjects = []
            resolvedSummary = Summary(
                object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
                data: SummaryData(lessons: [], reviews: [ReviewSummary(
                    availableAt: now, subjectIDs: entries.map(\.subject.id)
                )], nextReviewsAt: nil)
            )
        case .criticalItems where usesCanonicalCriticalAccount:
            // This initial-statistics persona has no declared study-result contract.
            // Keep relationships inspectable without inventing any other account work.
            resolvedSummary = emptySummary()
            resolvedReviewFixture = nil
            resolvedLessonQueue = []
            resolvedBrowserSubjects = resolvedBrowserSubjects.map { subject in
                var value = subject
                value.catalogState = subject.id == 301 ? .inReviews : .locked
                return value
            }
            resolvedDashboardAssignments = [AssignmentSnapshot(
                id: 2301, subjectID: 301, subjectType: .vocabulary, srsStage: 2,
                availableAt: nil, unlockedAt: now.addingTimeInterval(-14 * 86_400),
                startedAt: now.addingTimeInterval(-12 * 86_400),
                passedAt: nil, burnedAt: nil, hidden: false
            )]
        case .emptyQueues:
            resolvedSummary = emptySummary()
            resolvedReviewFixture = nil
            resolvedLessonQueue = []
        case .highWorkload:
            resolvedSummary = highWorkloadSummary()
            resolvedReviewFixture?.queueCount = 200
            resolvedLessonQueue = highWorkloadLessonQueue()
            resolvedDashboardAssignments = highWorkloadDashboardAssignments()
                + highWorkloadLessonAssignments()
            resolvedBrowserSubjects = HermeticHighWorkloadSubjectCatalog.subjects
                + HermeticHighWorkloadSubjectCatalog.lessonSubjects
                + HermeticHighWorkloadSubjectCatalog.referenceSubjects
        case .loading:
            resolvedReviewFixture?.startFailuresBeforeSuccess = 0
            resolvedReviewFixture?.startDelayNanoseconds = 8_000_000_000
        case .offline:
            resolvedReviewFixture?.startFailuresBeforeSuccess = arguments.contains("-FixtureOfflineReview") ? 0 : 1
            resolvedReviewFixture?.startFailure = .noConnection
            resolvedReviewFixture?.startDelayNanoseconds = 0
        case .serverError:
            resolvedReviewFixture?.startFailuresBeforeSuccess = 1
            resolvedReviewFixture?.startFailure = .serverError(statusCode: 503)
            resolvedReviewFixture?.startDelayNanoseconds = 0
        case .rateLimited:
            resolvedReviewFixture?.startFailuresBeforeSuccess = 1
            resolvedReviewFixture?.startFailure = .rateLimited(retryAfter: 3)
            resolvedReviewFixture?.startDelayNanoseconds = 0
        case .submissionFailsOnce:
            resolvedReviewFixture?.submissionFailuresBeforeSuccess = 1
            resolvedReviewFixture?.submissionFailure = .noConnection
        case .submissionResponseLostOnce:
            resolvedReviewFixture?.submissionFailuresBeforeSuccess = 0
            resolvedReviewFixture?.submissionResponseLossesAfterAcceptance = 1
        case .reviewPersistenceFailsOnce:
            resolvedReviewFixture?.answerPersistenceFailuresBeforeSuccess = 1
        default:
            break
        }

        if usesCanonicalActiveSeedAccount || usesCanonicalEmptyAccount {
            let canonicalLessonQueue = usesCanonicalEmptyAccount
                ? initialLessonQueue : resolvedLessonQueue
            let dueSubjects = try activeAccountReviewEntries(
                assignments: resolvedDashboardAssignments,
                browserSubjects: resolvedBrowserSubjects
            ).map(\.subject)
            resolvedDashboardAssignments = resolvedDashboardAssignments.map { assignment in
                // Only these freshly declared canonical values gain synthetic
                // passed credit. Diagnostics and restored accounts never enter
                // this initial construction step.
                let passedAt = assignment.passedAt ?? (assignment.srsStage >= 5
                    ? now.addingTimeInterval(-3_600) : nil)
                return AssignmentSnapshot(
                    id: assignment.id, subjectID: assignment.subjectID,
                    subjectType: (22...35).contains(assignment.id) ? .radical : assignment.subjectType,
                    srsStage: assignment.srsStage, availableAt: assignment.availableAt,
                    unlockedAt: assignment.unlockedAt, startedAt: assignment.startedAt,
                    passedAt: passedAt, burnedAt: assignment.burnedAt,
                    hidden: assignment.hidden
                )
            } + (try canonicalLessonQueue.map { item in
                guard let type = SubjectType(rawValue: item.subject.object) else {
                    throw FixtureMutationContractError.corruptIdempotencyEnvelope
                }
                return AssignmentSnapshot(
                    id: item.assignmentID, subjectID: item.subject.id,
                    subjectType: type, srsStage: 0, availableAt: nil,
                    unlockedAt: now, startedAt: nil, passedAt: nil, burnedAt: nil, hidden: false
                )
            })
            resolvedBrowserSubjects += dueSubjects
                + HermeticActiveAccountFutureSubjectCatalog.subjects
                + canonicalLessonQueue.map(\.subject) + resolvedLessonRelatedSubjects
        }

        if arguments.contains("-FixtureDashboardPriorityReviewsZero") {
            resolvedDashboardAssignments = dashboardPriorityReviewsZeroAssignments(
                resolvedDashboardAssignments
            )
        }

        if permitsSharedAccountQueue, !usesHistoryLessonReplay,
           usesSharedFaultAccount || fixtureScenario == .highWorkload
            || usesCanonicalReviewQueueRateLimitAccount
            || usesCanonicalOrdinaryCommunityBase
            || (scenario == .activeMidLevel && fixtureScenario == .activeMidLevel) {
            let entries = try fixtureScenario == .highWorkload
                ? highWorkloadReviewEntries(assignments: resolvedDashboardAssignments)
                : activeAccountReviewEntries(
                    assignments: resolvedDashboardAssignments,
                    browserSubjects: resolvedBrowserSubjects
                )
            guard let first = entries.first, var retainedFixture = resolvedReviewFixture else {
                throw FixtureMutationContractError.corruptIdempotencyEnvelope
            }
            // Replace identities without resetting read/submission failure
            // counters, delays, recovery configuration or the start-state actor.
            retainedFixture.assignment = first.assignment
            retainedFixture.subject = first.subject
            retainedFixture.entries = entries
            resolvedReviewFixture = retainedFixture
        }

        if arguments.contains("-FixtureReviewReconciliationNotAccepted") {
            resolvedReviewFixture?.reconciliationOutcome = .notAccepted
        }
        if arguments.contains("-FixtureOfflineReview") {
            resolvedReviewFixture?.submissionFailuresBeforeSuccess = 0
        }
        if arguments.contains("-FixtureOfflineReviewRecovery") {
            resolvedReviewFixture?.queueCount = 3
        }
        if arguments.contains("-FixtureOfflineReviewUnconfirmedUpload") {
            resolvedReviewFixture?.submissionFailuresBeforeSuccess = 1
            resolvedReviewFixture?.submissionFailure = .noConnection
        }
        if arguments.contains("-FixtureReviewSubmissionRateLimitedOnce") {
            resolvedReviewFixture?.submissionFailuresBeforeSuccess = 1
            resolvedReviewFixture?.submissionFailure = .rateLimited(retryAfter: 3)
        }
        if arguments.contains("-FixtureReviewAcceptedResultMismatch") {
            resolvedReviewFixture?.returnsIncoherentAcceptedResult = true
        }
        if arguments.contains("-FixtureReviewTerminateAfterAcceptedFinalization") {
            resolvedReviewFixture?.terminateAfterAcceptedFinalization = true
        }

        if arguments.contains("-FixtureLessonQueueDrift") {
            resolvedLessonQueue = lessonQueueAfterSeedingDrift(
                runID: resolvedRunID,
                lessonQueue: resolvedLessonQueue
            )
        }

        if usesHistoryLessonReplay {
            let entries = try FixtureHistoryLessonReplay.entries(
                browserSubjects: resolvedBrowserSubjects, speech: resolvedReviewFixture?.subject,
                studyDate: now
            )
            resolvedReviewFixture = UITestReviewFixture(
                assignment: entries[0].assignment, subject: entries[0].subject, entries: entries
            )
            resolvedDashboardAssignments = try FixtureHistoryLessonReplay.assignments(
                entries: entries, lessons: resolvedLessonQueue, studyDate: now
            )
            resolvedBrowserSubjects = FixtureHistoryLessonReplay.catalog(
                browser: resolvedBrowserSubjects, reviews: entries,
                lessons: resolvedLessonQueue, related: resolvedLessonRelatedSubjects
            )
            resolvedSummary = Summary(
                object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
                data: SummaryData(
                    lessons: [LessonSummary(availableAt: now, subjectIDs: resolvedLessonQueue.map(\.subject.id))],
                    reviews: [ReviewSummary(availableAt: now, subjectIDs: entries.map(\.subject.id))],
                    nextReviewsAt: now
                )
            )
        }

        let usesConfirmedWorkloadCache = fixtureScenario == .highWorkload
            && fixtureScriptSelection == nil && rootReviewFixtureLifecycleRuntime == nil
            && !arguments.contains("-FixtureReviewSingleRadical")
            && dashboardReviewComparison == nil
            && !arguments.contains("-FixtureProgressLongHistory")
            && !arguments.contains("-FixtureProgressItemListOverflow")
            && !arguments.contains("-FixtureProgressItemListsMixedEmpty")
        let accountProjection: UITestFixtureAccountProjectionStore?
        let studyProfile: UITestFixtureStudyProfile? = usesHistoryLessonReplay
            ? UITestFixtureStudyProfile(accountKind: FixtureHistoryLessonReplay.accountKind, studyDate: now)
            : (usesCanonicalActiveSeedAccount || usesCanonicalEmptyAccount
                || usesCanonicalNewUserAccount || usesCanonicalCriticalAccount
                || usesCanonicalReviewPreview
                || usesCanonicalFirstLessonsAccount
                || (usesConfirmedWorkloadCache && usesOrdinaryAccountSelectors))
            ? UITestFixtureStudyProfile(accountKind: fixtureScenario.rawValue, studyDate: now)
            : nil
        if usesHistoryLessonReplay, let studyProfile {
            let seed = try HermeticFixtureAccountProjection(
                currentLevel: 4, subjects: resolvedBrowserSubjects,
                assignments: resolvedDashboardAssignments, reviews: [],
                lastFullSyncDate: now.addingTimeInterval(-300)
            )
            let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                seedRevision: FixtureHistoryLessonReplay.seedRevision,
                reviewStatistics: UITestFixtureReviewStatistics(formatVersion: 1, records: [])
            )
            accountProjection = admitted.store
            resolvedDashboardAssignments = admitted.account.assignments
            resolvedBrowserSubjects = admitted.account.subjects
        } else if usesCanonicalReviewPreview, let studyProfile {
            let seed = try HermeticFixtureAccountProjection(
                currentLevel: 1, subjects: resolvedBrowserSubjects,
                assignments: resolvedDashboardAssignments, reviews: [],
                lastFullSyncDate: now.addingTimeInterval(-300)
            )
            let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                seedRevision: reviewPreviewMixedSeedRevision
            )
            accountProjection = admitted.store
            resolvedDashboardAssignments = admitted.account.assignments
            resolvedBrowserSubjects = admitted.account.subjects
        } else if usesCanonicalCriticalAccount, let studyProfile {
            let seed = try HermeticFixtureAccountProjection(
                currentLevel: 4, subjects: resolvedBrowserSubjects,
                assignments: resolvedDashboardAssignments, reviews: [],
                lastFullSyncDate: now.addingTimeInterval(-300)
            )
            let statistics = UITestFixtureReviewStatistics(formatVersion: 1, records: [
                ReviewStatisticData(
                    createdAt: now.addingTimeInterval(-30 * 86_400),
                    subjectID: 301, subjectType: .vocabulary,
                    meaningCorrect: 21, meaningIncorrect: 29,
                    meaningMaxStreak: 5, meaningCurrentStreak: 3,
                    readingCorrect: 21, readingIncorrect: 29,
                    readingMaxStreak: 4, readingCurrentStreak: 2,
                    percentageCorrect: 42, hidden: false
                )
            ])
            let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                seedRevision: criticalAccountSeedRevision, reviewStatistics: statistics
            )
            accountProjection = admitted.store
            resolvedDashboardAssignments = admitted.account.assignments
            resolvedBrowserSubjects = admitted.account.subjects
        } else if usesCanonicalFirstLessonsAccount, let studyProfile {
            let seed = try HermeticFirstLessonsInitialAccountSeed.make(studyDate: studyProfile.studyDate)
            let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                seedRevision: HermeticFirstLessonsInitialAccountSeed.revision
            )
            accountProjection = admitted.store
            resolvedDashboardAssignments = admitted.account.assignments
            resolvedBrowserSubjects = admitted.account.subjects
            // Read restored values without applying the fresh seed transformation again.
            resolvedLessonQueue = try admitted.account.assignments
                .filter(\.isAvailableForLesson)
                .sorted { $0.id < $1.id }
                .map { assignment in
                    guard let subject = admitted.account.subjects.first(where: {
                        $0.id == assignment.subjectID
                    }) else {
                        throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
                    }
                    // Keep observed display content separate from the admitted account.
                    // Unknown material is refused rather than overwritten or persisted.
                    if subject.id == 930008 {
                        let display = try HermeticFirstLessonsGroundContentSupplement.make(for: subject)
                        resolvedLessonRelatedSubjects.append(contentsOf: display.relatedSubjects)
                        resolvedLessonContentNotices[subject.id] = display.syntheticMetadataNotice
                        return LessonQueueItemSnapshot(assignmentID: assignment.id, subject: display.subject)
                    }
                    return LessonQueueItemSnapshot(assignmentID: assignment.id, subject: subject)
                }
            resolvedReviewFixture = nil
            resolvedSummary = Summary(
                object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
                data: SummaryData(
                    lessons: resolvedLessonQueue.isEmpty ? [] : [LessonSummary(
                        availableAt: studyProfile.studyDate,
                        subjectIDs: resolvedLessonQueue.map(\.subject.id)
                    )],
                    reviews: [], nextReviewsAt: nil
                )
            )
        } else if usesCanonicalNewUserAccount, let studyProfile {
            let seed = try HermeticFixtureAccountProjection(
                currentLevel: 1, subjects: [], assignments: [], reviews: [],
                lastFullSyncDate: nil
            )
            let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                seedRevision: noWorkNewUserSeedRevision
            )
            accountProjection = admitted.store
            resolvedDashboardAssignments = admitted.account.assignments
            resolvedBrowserSubjects = admitted.account.subjects
        } else if usesConfirmedWorkloadCache || usesCanonicalActiveSeedAccount || usesCanonicalEmptyAccount {
            let reviewedAssignments = resolvedDashboardAssignments.filter { $0.startedAt != nil }
            let historicalReviews = (0..<32).map { index in
                let assignment = reviewedAssignments[index % reviewedAssignments.count]
                let offset = index < 18
                    ? TimeInterval(-1 - index * 900)
                    : TimeInterval(-86_401 - ((index - 18) * 900))
                return ReviewData(
                    createdAt: now.addingTimeInterval(offset),
                    assignmentID: assignment.id, subjectID: assignment.subjectID,
                    spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                    incorrectMeaningAnswers: index % 8 == 0 ? 1 : 0,
                    incorrectReadingAnswers: 0
                )
            }
            if usesCanonicalCommonNamedAccount {
                // Normalize only freshly declared input. Assignment-backed badges
                // are derived by the projection; unassigned references stay Locked.
                resolvedBrowserSubjects = resolvedBrowserSubjects.map { subject in
                    var value = subject
                    value.catalogState = .locked
                    return value
                }
            }
            if usesCanonicalEmptyAccount, let studyProfile {
                let initial = try HermeticEmptyQueueAccountSeed.InitialActiveSeed(
                    declaredInitialCurrentLevel: 4,
                    subjects: resolvedBrowserSubjects, assignments: resolvedDashboardAssignments,
                    reviews: historicalReviews, lastFullSyncDate: now.addingTimeInterval(-300)
                )
                let seed = try HermeticEmptyQueueAccountSeed.make(fromInitial: initial, studyDate: now)
                // Fail closed before scenario, Community or material metadata writes.
                // Restored values never enter the initial-only transform above.
                let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                    runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                    seedRevision: usesCanonicalCommonNamedAccount
                        ? commonEmptyAccountSeedRevision : HermeticEmptyQueueAccountSeed.revision,
                    reviewStatistics: usesCanonicalCommonNamedAccount
                        ? UITestFixtureReviewStatistics(formatVersion: 1, records: []) : nil
                )
                accountProjection = admitted.store
                resolvedDashboardAssignments = admitted.account.assignments
                resolvedBrowserSubjects = admitted.account.subjects
            } else if usesCanonicalActiveSeedAccount, let studyProfile {
                var initialAssignments = resolvedDashboardAssignments
                var initialSubjects = resolvedBrowserSubjects
                if usesCanonicalSubjectAdjacentAccount {
                    // Author explicit assignment data after constructing the historical
                    // cohort. A Burned badge cannot generate a stage, date or history.
                    initialAssignments += [
                        AssignmentSnapshot(
                            id: 2301, subjectID: 301, subjectType: .vocabulary, srsStage: 5,
                            availableAt: now.addingTimeInterval(4 * 3_600),
                            unlockedAt: now.addingTimeInterval(-14 * 86_400),
                            startedAt: now.addingTimeInterval(-12 * 86_400),
                            passedAt: now.addingTimeInterval(-10 * 86_400),
                            burnedAt: nil, hidden: false
                        ),
                        AssignmentSnapshot(
                            id: 2307, subjectID: 307, subjectType: .vocabulary, srsStage: 5,
                            availableAt: now.addingTimeInterval(8 * 3_600),
                            unlockedAt: now.addingTimeInterval(-14 * 86_400),
                            startedAt: now.addingTimeInterval(-12 * 86_400),
                            passedAt: now.addingTimeInterval(-10 * 86_400),
                            burnedAt: nil, hidden: false
                        ),
                        AssignmentSnapshot(
                            id: 2302, subjectID: 302, subjectType: .kanji, srsStage: 9,
                            availableAt: nil,
                            unlockedAt: now.addingTimeInterval(-14 * 86_400),
                            startedAt: now.addingTimeInterval(-12 * 86_400),
                            passedAt: now.addingTimeInterval(-10 * 86_400),
                            burnedAt: now.addingTimeInterval(-2 * 86_400), hidden: false
                        )
                    ]
                    // Only fresh input is normalized. The checked projection validates
                    // identity/type coverage and derives every assigned catalog badge.
                    initialSubjects = initialSubjects.map { subject in
                        var value = subject
                        value.catalogState = .locked
                        return value
                    }
                }
                let seed = try HermeticFixtureAccountProjection(
                    currentLevel: 4, subjects: initialSubjects,
                    assignments: initialAssignments, reviews: historicalReviews,
                    lastFullSyncDate: now.addingTimeInterval(-300)
                )
                let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                    runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                    seedRevision: usesCanonicalSubjectAdjacentAccount
                        ? subjectAdjacentActiveAccountSeedRevision
                        : (usesCanonicalReviewQueueRateLimitAccount
                            ? reviewQueueRateLimitAccountSeedRevision
                            : (usesCanonicalCommonNamedAccount
                                ? commonActiveAccountSeedRevision : activeAccountSeedRevision)),
                    reviewStatistics: usesCanonicalSubjectAdjacentAccount || usesCanonicalCommonNamedAccount
                        ? UITestFixtureReviewStatistics(formatVersion: 1, records: []) : nil,
                    requiresQueueStartRateLimitState: usesCanonicalReviewQueueRateLimitAccount
                )
                accountProjection = admitted.store
                resolvedDashboardAssignments = admitted.account.assignments
                resolvedBrowserSubjects = admitted.account.subjects
            } else if usesCanonicalCommonNamedAccount, let studyProfile {
                // High workload previously seeded lazily with no revision. Checked
                // admission now precedes every constructor metadata writer.
                let seed = try HermeticFixtureAccountProjection(
                    currentLevel: resolvedBrowserSubjects.map(\.level).max() ?? 1,
                    subjects: resolvedBrowserSubjects, assignments: resolvedDashboardAssignments,
                    reviews: historicalReviews, lastFullSyncDate: now.addingTimeInterval(-300)
                )
                let admitted = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                    runID: resolvedRunID, seed: seed, studyProfile: studyProfile,
                    seedRevision: commonHighWorkloadAccountSeedRevision,
                    reviewStatistics: UITestFixtureReviewStatistics(formatVersion: 1, records: [])
                )
                accountProjection = admitted.store
                resolvedDashboardAssignments = admitted.account.assignments
                resolvedBrowserSubjects = admitted.account.subjects
            } else {
                accountProjection = UITestFixtureAccountProjectionStore(
                    runID: resolvedRunID,
                    seed: try HermeticFixtureAccountProjection(
                        currentLevel: usesCanonicalActiveAccount
                            ? 4 : resolvedBrowserSubjects.map(\.level).max() ?? 1,
                        subjects: resolvedBrowserSubjects, assignments: resolvedDashboardAssignments,
                        reviews: historicalReviews, lastFullSyncDate: now.addingTimeInterval(-300)
                    ),
                    studyProfile: studyProfile
                )
            }
        } else {
            accountProjection = nil
        }

        seedPersistentScenario(
            fixtureScenario,
            runID: resolvedRunID,
            reviewFixture: resolvedReviewFixture,
            lessonQueue: resolvedLessonQueue
        )
        validateLocalArtwork(
            subjects: resolvedBrowserSubjects +
                resolvedLessonQueue.map(\.subject) +
                resolvedLessonRelatedSubjects +
                [resolvedReviewFixture?.subject].compactMap { $0 },
            isolation: isolation
        )
        let communityMutationRecorder: CommunityFixtureMutationRecorder
        guard let communityFixtureDefaults = UserDefaults(
            suiteName: "WaniKani.Fixtures.Account.\(resolvedRunID)"
        ) else {
            preconditionFailure("Unable to create fixture Community mutation store.")
        }
        let seedsCorruptReplyDraft = arguments.contains(
            "-FixtureCommunityReplyDraftCorrupt"
        )
        let seedsCorruptPendingMutation = arguments.contains(
            "-FixtureCommunityPendingMutationCorrupt"
        )
        precondition(
            !(seedsCorruptReplyDraft && seedsCorruptPendingMutation),
            "Community corruption selectors must exercise one recovery boundary at a time."
        )
        if seedsCorruptReplyDraft,
           communityFixtureDefaults.object(
               forKey: AppContainer.fixtureCommunityReplyDraftKey
           ) == nil {
            communityFixtureDefaults.set(
                Data([0xFF, 0x00]),
                forKey: AppContainer.fixtureCommunityReplyDraftKey
            )
        }
        if seedsCorruptPendingMutation,
           communityFixtureDefaults.object(
               forKey: AppContainer.fixtureCommunityPendingMutationKey
           ) == nil {
            communityFixtureDefaults.set(
                Data([0xFF, 0x00]),
                forKey: AppContainer.fixtureCommunityPendingMutationKey
            )
        }
        if arguments.contains("-FixtureCommunityResponseLostAcceptedOnce") {
            communityMutationRecorder = CommunityFixtureMutationRecorder(
                scriptedOutcomes: [.failed(.responseLost, acceptedDespiteFailure: true)],
                persistenceDefaults: communityFixtureDefaults,
                persistenceKey: AppContainer.fixtureCommunityMutationRecorderStateKey
            )
        } else if arguments.contains("-FixtureCommunityMutationOfflineOnce") {
            communityMutationRecorder = CommunityFixtureMutationRecorder(
                scriptedOutcomes: [.failed(.requestNotSent)],
                persistenceDefaults: communityFixtureDefaults,
                persistenceKey: AppContainer.fixtureCommunityMutationRecorderStateKey
            )
        } else if arguments.contains("-FixtureCommunityMutationRateLimitedOnce") {
            communityMutationRecorder = CommunityFixtureMutationRecorder(
                scriptedOutcomes: [.failed(.rateLimited(retryAfter: 3))],
                persistenceDefaults: communityFixtureDefaults,
                persistenceKey: AppContainer.fixtureCommunityMutationRecorderStateKey
            )
        } else if arguments.contains("-FixtureCommunityMutationPermissionDeniedOnce") {
            communityMutationRecorder = CommunityFixtureMutationRecorder(
                scriptedOutcomes: [.failed(.permissionDenied)],
                persistenceDefaults: communityFixtureDefaults,
                persistenceKey: AppContainer.fixtureCommunityMutationRecorderStateKey
            )
        } else {
            communityMutationRecorder = CommunityFixtureMutationRecorder(
                persistenceDefaults: communityFixtureDefaults,
                persistenceKey: AppContainer.fixtureCommunityMutationRecorderStateKey
            )
        }
        if arguments.contains("-FixtureCommunityTopicCreateCorruptLedger") {
            communityFixtureDefaults.set(
                Data([0xFF, 0x00]),
                forKey: AppContainer.fixtureCommunityTopicCreationRecorderStateKey
            )
        }
        let topicCreationOutcomes: [CommunityTopicCreationFixtureOutcome]
        if arguments.contains("-FixtureCommunityTopicCreateResponseLostAcceptedOnce") {
            topicCreationOutcomes = [
                .failed(.responseLost, acceptedDespiteFailure: true, topicID: 201)
            ]
        } else if arguments.contains("-FixtureCommunityTopicCreateResponseLostNotAcceptedOnce") {
            topicCreationOutcomes = [.failed(.responseLost)]
        } else if arguments.contains("-FixtureCommunityTopicCreateOfflineOnce") {
            topicCreationOutcomes = [.failed(.requestNotSent)]
        } else if arguments.contains("-FixtureCommunityTopicCreateRateLimitedOnce") {
            topicCreationOutcomes = [.failed(.rateLimited(retryAfter: 3))]
        } else if arguments.contains("-FixtureCommunityTopicCreatePermissionDeniedOnce") {
            topicCreationOutcomes = [.failed(.permissionDenied)]
        } else if arguments.contains("-FixtureCommunityTopicCreateServerErrorOnce") {
            topicCreationOutcomes = [.failed(.server(statusCode: 503))]
        } else {
            topicCreationOutcomes = []
        }
        let communityTopicCreationRecorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: topicCreationOutcomes,
            holdsFirstRequest: arguments.contains("-FixtureCommunityTopicCreateHoldFirstRequest"),
            persistenceDefaults: communityFixtureDefaults,
            persistenceKey: AppContainer.fixtureCommunityTopicCreationRecorderStateKey
        )
        if arguments.contains("-FixtureCommunityEditCorruptLedger") {
            communityFixtureDefaults.set(
                Data([0xFF, 0x00]),
                forKey: AppContainer.fixtureCommunityEditingRecorderStateKey
            )
        }
        let editingOutcomes: [CommunityEditingFixtureOutcome]
        if arguments.contains("-FixtureCommunityEditResponseLostAcceptedOnce") {
            editingOutcomes = [.failed(.responseLost, acceptedDespiteFailure: true)]
        } else if arguments.contains("-FixtureCommunityEditResponseLostNotAcceptedOnce") {
            editingOutcomes = [.failed(.responseLost)]
        } else if arguments.contains("-FixtureCommunityEditOfflineOnce") {
            editingOutcomes = [.failed(.requestNotSent)]
        } else if arguments.contains("-FixtureCommunityEditRateLimitedOnce") {
            editingOutcomes = [.failed(.rateLimited(retryAfter: 3))]
        } else if arguments.contains("-FixtureCommunityEditPermissionDeniedOnce") {
            editingOutcomes = [.failed(.permissionDenied)]
        } else if arguments.contains("-FixtureCommunityEditServerErrorOnce") {
            editingOutcomes = [.failed(.server(statusCode: 503))]
        } else {
            editingOutcomes = []
        }
        let communityEditingRecorder = CommunityFixtureEditingRecorder(
            scriptedOutcomes: editingOutcomes,
            holdsFirstRequest: arguments.contains("-FixtureCommunityEditHoldFirstRequest"),
            persistenceDefaults: communityFixtureDefaults,
            persistenceKey: AppContainer.fixtureCommunityEditingRecorderStateKey
        )
        let communityAuthSessionRecorder = CommunityFixtureAuthSessionRecorder(
            token: fixtureScenario == .communitySignedOut ? nil : "fixture-community-session"
        )
        let communityAdvancedSearchRequestRecorder =
            CommunityFixtureAdvancedSearchRequestRecorder()
        let subjectMutationClockStartKey =
            "\(AppContainer.fixtureSubjectStudyMaterialMutationKey).clockWallTimeAnchor"
        let subjectMutationClockWallTimeAnchor: Date
        if let storedAnchor = communityFixtureDefaults.object(
            forKey: subjectMutationClockStartKey
        ) as? Date {
            subjectMutationClockWallTimeAnchor = storedAnchor
        } else {
            let currentWallTime = Date()
            communityFixtureDefaults.set(currentWallTime, forKey: subjectMutationClockStartKey)
            subjectMutationClockWallTimeAnchor = currentWallTime
        }
        let subjectStudyMaterialMutationRuntime = UITestSubjectStudyMaterialMutationRuntime(
            runID: resolvedRunID,
            defaults: communityFixtureDefaults,
            scenario: resolveSubjectStudyMaterialMutationScenario(arguments: arguments),
            isolation: isolation,
            clock: UITestElapsedDashboardClock(
                anchor: now,
                wallTimeAnchor: subjectMutationClockWallTimeAnchor
            )
        )
        let settingsLoadGate = arguments.contains("-FixtureSettingsLoadHold")
            ? UITestFixtureLoadGate()
            : nil
        let settingsSaveGate = arguments.contains("-FixtureSettingsSaveHold")
            || arguments.contains("-FixtureSettingsSaveFailureAfterHold")
            ? UITestFixtureSettingsSaveGate(
                outcome: arguments.contains("-FixtureSettingsSaveFailureAfterHold")
                    ? .storageFailure : .success
            )
            : nil
        let usesNotificationPermissionControl = arguments.contains("-FixtureNotificationPermissionControl")
        precondition(
            !usesNotificationPermissionControl || arguments.contains("-FixtureManualLoadingControl"),
            "Fixture notification permission control requires manual QA controls."
        )
        let notificationPermissionControl = usesNotificationPermissionControl
            ? FixtureNotificationPermissionControl(arguments: arguments, isolation: isolation)
            : nil
        let extraStudyReadGate = arguments.contains("-FixtureExtraStudyReadHold")
            ? UITestFixtureLoadGate()
            : nil
        return UITestDashboardAppContainer(
            summary: resolvedSummary,
            dashboardAssignments: resolvedDashboardAssignments,
            dashboardProgress: fixtureScenario == .highWorkload
                ? highWorkloadDashboardProgress(
                    subjects: resolvedBrowserSubjects,
                    assignments: resolvedDashboardAssignments,
                    reviewComparison: dashboardReviewComparison
                )
                : dashboardProgress(
                    for: accountContentScenario,
                    reviewComparison: dashboardReviewComparison
                ),
            reviewFixture: resolvedReviewFixture,
            lessonQueue: resolvedLessonQueue,
            lessonRelatedSubjects: resolvedLessonRelatedSubjects,
            lessonContentNotices: resolvedLessonContentNotices,
            browserSubjects: resolvedBrowserSubjects,
            subjectFixture: subjectFixture(for: accountContentScenario, subjects: resolvedBrowserSubjects),
            progressScenario: accountContentScenario,
            clock: FixedDashboardClock(date: now),
            dashboardRecoveryState: dashboardRecoveryState,
            lessonRecoveryState: lessonRecoveryState,
            lessonCompletionFailureAssignmentID: lessonCompletionFailureAssignmentID(
                arguments: arguments
            ),
            lessonCompletionScript: UITestLessonCompletionScript.resolve(
                arguments: arguments
            ),
            assignmentResurrectionScript: UITestAssignmentResurrectionScript.resolve(
                arguments: arguments
            ),
            lessonRelationshipDirective: lessonRelationshipDirective,
            fixtureScenario: fixtureScenario,
            isolation: isolation,
            communityMutationRecorder: communityMutationRecorder,
            communityTopicCreationRecorder: communityTopicCreationRecorder,
            communityEditingRecorder: communityEditingRecorder,
            communityAuthSessionRecorder: communityAuthSessionRecorder,
            communityAdvancedSearchRequestRecorder: communityAdvancedSearchRequestRecorder,
            subjectStudyMaterialMutationRuntime: subjectStudyMaterialMutationRuntime,
            fixtureRunID: resolvedRunID,
            fixtureArguments: arguments,
            audioVerificationSelection: resolvedAudioVerificationSelection,
            fixtureScriptSelection: fixtureScriptSelection,
            fixtureScriptExecutor: fixtureScriptExecutor,
            rootReviewFixtureLifecycleRuntime: rootReviewFixtureLifecycleRuntime,
            settingsLoadGate: settingsLoadGate,
            settingsSaveGate: settingsSaveGate,
            notificationPermissionControl: notificationPermissionControl,
            extraStudyReadGate: extraStudyReadGate,
            communityNavigationStorage: CommunityNavigationStorageOwner(
                directoryURL: CommunityNavigationStorageOwner.directory(fixtureRunID: resolvedRunID),
                failFirstSave: arguments.contains("-FixtureCommunityNavigationSaveFailureOnce")
            ),
            accountProjection: accountProjection,
            declaredAccountLevel: (usesCanonicalActiveSeedAccount || usesCanonicalEmptyAccount
                || usesCanonicalCriticalAccount || usesHistoryLessonReplay)
                ? 4 : (usesCanonicalReviewPreview ? 1 : nil),
            studyProfile: studyProfile,
            usesCanonicalCommonNamedAccount: usesCanonicalCommonNamedAccount,
            retainedActivityProbe: retainedActivityProbe
        )
    }

    private static func dashboardRecoveryState(
        arguments: [String]
    ) -> UITestDashboardRecoveryState? {
        if arguments.contains("-UITestDashboardRecovery") {
            return UITestDashboardRecoveryState(
                delayNanoseconds: 8_000_000_000,
                failureKind: .offline,
                failureRequestIndex: 1
            )
        }

        let failureFlag = "-FixtureDashboardFailure"
        let phaseFlag = "-FixtureDashboardFailurePhase"
        let hasFailure = arguments.contains(failureFlag)
        let hasLoadingDelay = arguments.contains("-FixtureDashboardLoading")
        guard hasFailure || hasLoadingDelay else { return nil }

        let failureKind: UITestDashboardFailureKind?
        if hasFailure {
            guard let value = fixtureArgumentValue(after: failureFlag, in: arguments),
                  let parsed = UITestDashboardFailureKind(rawValue: value) else {
                preconditionFailure(
                    "Fixture Dashboard failure must be offline, serverError, or rateLimited."
                )
            }
            failureKind = parsed
        } else {
            failureKind = nil
        }

        let failureRequestIndex: Int?
        if failureKind == nil {
            failureRequestIndex = nil
        } else {
            let phase = fixtureArgumentValue(after: phaseFlag, in: arguments) ?? "initial"
            switch phase {
            case "initial":
                failureRequestIndex = 1
            case "refresh":
                // DashboardHomeViewModel fetches Summary, Assignments, and
                // Progress once per load. Request four is the first refresh.
                failureRequestIndex = 4
            default:
                preconditionFailure(
                    "Fixture Dashboard failure phase must be initial or refresh."
                )
            }
        }

        return UITestDashboardRecoveryState(
            delayNanoseconds: hasLoadingDelay ? 8_000_000_000 : 0,
            failureKind: failureKind,
            failureRequestIndex: failureRequestIndex
        )
    }

    private static func fixtureArgumentValue(
        after flag: String,
        in arguments: [String]
    ) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    private static func lessonCompletionFailureAssignmentID(arguments: [String]) -> Int? {
        guard let flagIndex = arguments.firstIndex(
            of: "-UITestLessonCompletionFailureAssignmentID"
        ), arguments.indices.contains(flagIndex + 1) else {
            return nil
        }
        return Int(arguments[flagIndex + 1])
    }

    private static func emptySummary() -> Summary {
        Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
    }

    private static func highWorkloadSummary() -> Summary {
        Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: SummaryData(
                lessons: [LessonSummary(
                    availableAt: now,
                    subjectIDs: Array(HermeticHighWorkloadSubjectCatalog.lessonSubjectIDs)
                )],
                reviews: [
                    ReviewSummary(availableAt: now, subjectIDs: Array(1_000...1_199)),
                    ReviewSummary(
                        availableAt: now.addingTimeInterval(3_600),
                        subjectIDs: Array(1_200...1_239)
                    )
                ],
                nextReviewsAt: now.addingTimeInterval(3_600)
            )
        )
    }

    private static func highWorkloadLessonQueue() -> [LessonQueueItemSnapshot] {
        HermeticHighWorkloadSubjectCatalog.lessonSubjects.enumerated().map { index, subject in
            return LessonQueueItemSnapshot(
                assignmentID: 10_000 + index,
                subject: subject
            )
        }
    }

    private static func highWorkloadLessonAssignments() -> [AssignmentSnapshot] {
        highWorkloadLessonQueue().map { lesson in
            AssignmentSnapshot(
                id: lesson.assignmentID,
                subjectID: lesson.subject.id,
                subjectType: .radical,
                srsStage: 0,
                availableAt: nil,
                unlockedAt: now,
                startedAt: nil,
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
    }

    private static func highWorkloadDashboardProgress(
        subjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        reviewComparison: FixtureDashboardReviewComparison?
    ) -> DashboardProgressSnapshot {
        let snapshot = ProgressSnapshot(
            currentLevel: subjects.map(\.level).max() ?? 1,
            accountStartedAt: nil,
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: now.addingTimeInterval(-300),
            now: now
        )
        let level = snapshot.currentLevelProgress
        let reviewCounts = reviewComparison?.completedCounts ?? (today: 18, previousDay: 14)
        return DashboardProgressSnapshot(
            currentLevel: snapshot.currentLevel ?? 1,
            radicalProgress: DashboardItemProgress(passed: level.radicals.completed, total: level.radicals.total),
            kanjiProgress: DashboardItemProgress(passed: level.kanji.completed, total: level.kanji.total),
            vocabularyProgress: DashboardItemProgress(passed: level.vocabulary.completed, total: level.vocabulary.total),
            srsStageCounts: SRSStageCounts(
                apprentice: snapshot.srsCategories[.apprentice]?.total ?? 0,
                guru: snapshot.srsCategories[.guru]?.total ?? 0,
                master: snapshot.srsCategories[.master]?.total ?? 0,
                enlightened: snapshot.srsCategories[.enlightened]?.total ?? 0,
                burned: snapshot.srsCategories[.burned]?.total ?? 0
            ),
            reviewsCompletedToday: reviewCounts.today,
            reviewsCompletedPreviousDay: reviewCounts.previousDay
        )
    }

    private static func highWorkloadDashboardAssignments() -> [AssignmentSnapshot] {
        (1_000...1_239).map { subjectID in
            AssignmentSnapshot(
                id: subjectID,
                subjectID: subjectID,
                subjectType: .radical,
                srsStage: 2,
                availableAt: subjectID <= 1_199 ? now : now.addingTimeInterval(3_600),
                unlockedAt: now.addingTimeInterval(-172_800),
                startedAt: now.addingTimeInterval(-86_400),
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
    }

    private static func dashboardPriorityReviewsZeroAssignments(
        _ assignments: [AssignmentSnapshot]
    ) -> [AssignmentSnapshot] {
        assignments.map { assignment in
            guard (10...21).contains(assignment.subjectID) else { return assignment }
            return AssignmentSnapshot(
                id: assignment.id,
                subjectID: assignment.subjectID,
                subjectType: assignment.subjectType,
                srsStage: 5,
                availableAt: assignment.availableAt,
                unlockedAt: assignment.unlockedAt,
                startedAt: assignment.startedAt,
                passedAt: assignment.passedAt,
                burnedAt: assignment.burnedAt,
                hidden: assignment.hidden
            )
        }
    }

    private static func seedPersistentScenario(
        _ scenario: FixtureAccountScenario,
        runID: String,
        reviewFixture: UITestReviewFixture?,
        lessonQueue: [LessonQueueItemSnapshot]
    ) {
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Unable to create fixture account suite \(suiteName).")
        }

        let pendingSeedMarker = "FixtureSeed.pendingMutation.v1"
        if scenario == .pendingMutation, !defaults.bool(forKey: pendingSeedMarker) {
            if defaults.data(forKey: "ReviewSession.pending") == nil,
               reviewFixture != nil,
               let data = try? JSONEncoder().encode(UITestPendingReviewState(
                   meaningCompleted: true,
                   readingCompleted: false,
                   incorrectMeaningAnswers: 1,
                   incorrectReadingAnswers: 0,
                   updatedAt: now
               )) {
                defaults.set(data, forKey: "ReviewSession.pending")
            }
            if defaults.data(forKey: "ReviewSession.pending") != nil {
                defaults.set(true, forKey: pendingSeedMarker)
            }
        }

        let interruptedSeedMarker = "FixtureSeed.interruptedSession.v1"
        if scenario == .interruptedSession, !defaults.bool(forKey: interruptedSeedMarker) {
            if defaults.data(forKey: "LessonSession.snapshot") == nil,
               let assignmentID = lessonQueue.first?.assignmentID,
               let data = try? JSONEncoder().encode(LessonSessionSnapshot(
                   remainingAssignmentIDs: lessonQueue.map(\.assignmentID),
                   phase: .quizzing,
                   questionType: .meaning,
                   currentStudyAssignmentID: assignmentID,
                   draftAnswer: "gro"
               )) {
                defaults.set(data, forKey: "LessonSession.snapshot")
            }
            if defaults.data(forKey: "ReviewSession.activeQueue") == nil,
               let reviewFixture,
               let data = try? JSONEncoder().encode([
                   UITestActiveQueueState(
                       assignmentID: reviewFixture.assignment.id,
                       subjectID: reviewFixture.subject.id,
                       subjectType: reviewFixture.assignment.subjectType.rawValue,
                       questionType: "Meaning"
                   )
               ]) {
                defaults.set(data, forKey: "ReviewSession.activeQueue")
            }
            if defaults.data(forKey: "LessonSession.snapshot") != nil,
               defaults.data(forKey: "ReviewSession.activeQueue") != nil {
                defaults.set(true, forKey: interruptedSeedMarker)
            }
        }
    }

    private static func lessonQueueAfterSeedingDrift(
        runID: String,
        lessonQueue: [LessonQueueItemSnapshot]
    ) -> [LessonQueueItemSnapshot] {
        let savedQueue = Array(lessonQueue.prefix(2))
        guard savedQueue.count == 2 else {
            preconditionFailure("Lesson queue drift fixture requires at least two lessons.")
        }

        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Unable to create fixture account suite \(suiteName).")
        }

        let seedMarker = "FixtureSeed.lessonQueueDrift.v1"
        if !defaults.bool(forKey: seedMarker) {
            let prompts = savedQueue.flatMap { item in
                var itemPrompts = [
                    LessonQuizPromptSnapshot(
                        assignmentID: item.assignmentID,
                        questionType: .meaning
                    )
                ]
                if item.subject.hasReadings {
                    itemPrompts.append(
                        LessonQuizPromptSnapshot(
                            assignmentID: item.assignmentID,
                            questionType: .reading
                        )
                    )
                }
                return itemPrompts
            }
            let snapshot = LessonSessionSnapshot(
                remainingAssignmentIDs: savedQueue.map(\.assignmentID),
                phase: .quizzing,
                questionType: .meaning,
                quizPrompts: prompts,
                draftAnswer: "stale answer"
            )
            if let data = try? JSONEncoder().encode(snapshot) {
                defaults.set(data, forKey: "LessonSession.snapshot")
                defaults.set(true, forKey: seedMarker)
            }
        }

        let removedAssignmentID = savedQueue[0].assignmentID
        return lessonQueue.filter { $0.assignmentID != removedAssignmentID }
    }

    private static func validateLocalArtwork(
        subjects: [SubjectSnapshot],
        isolation: FixtureIsolationBoundary
    ) {
        for subject in subjects {
            for artwork in subject.characterImages {
                guard let url = URL(string: artwork.url), url.isFileURL else {
                    isolation.recordEvent(FixtureIsolationEvent(
                        kind: .remoteArtworkDenied,
                        subjectID: subject.id,
                        resource: artwork.url
                    ))
                    preconditionFailure(
                        "Fixture subject \(subject.id) contains non-local artwork: \(artwork.url)"
                    )
                }
            }
        }
    }

    private static func subjectFixture(
        for scenario: UITestScenario,
        subjects: [SubjectSnapshot]
    ) -> UITestSubjectFixture {
        switch scenario {
        case .subjectRecovery:
            return UITestSubjectFixture(
                subjects: subjects,
                catalogDelayNanoseconds: 1_500_000_000,
                catalogFailuresBeforeSuccess: 1,
                returnsDetail: true,
                lastSyncDate: now.addingTimeInterval(-172_800)
            )
        case .subjectUnavailable:
            return UITestSubjectFixture(
                subjects: subjects,
                catalogDelayNanoseconds: 0,
                catalogFailuresBeforeSuccess: 0,
                returnsDetail: false,
                lastSyncDate: now.addingTimeInterval(-300)
            )
        case .activeMidLevel, .progressRecovery:
            return UITestSubjectFixture(
                subjects: subjects,
                catalogDelayNanoseconds: 0,
                catalogFailuresBeforeSuccess: 0,
                returnsDetail: true,
                lastSyncDate: now.addingTimeInterval(-300)
            )
        case .newFreeUser, .lessonReadingHierarchy, .reviewVocabulary, .reviewSmallKana, .reviewVerb,
             .reviewSubmissionRetry, .reviewRateLimited, .reviewQueueRetry,
             .reviewKanjiAlternatives:
            return UITestSubjectFixture(
                subjects: subjects,
                catalogDelayNanoseconds: 0,
                catalogFailuresBeforeSuccess: 0,
                returnsDetail: true,
                lastSyncDate: nil
            )
        }
    }

    private static func dashboardAssignments(for scenario: UITestScenario) -> [AssignmentSnapshot] {
        guard scenario == .activeMidLevel || scenario == .subjectRecovery
                || scenario == .subjectUnavailable || scenario == .progressRecovery else {
            return []
        }

        let currentAssignments = Array(10...21).map { subjectID in
            AssignmentSnapshot(
                id: subjectID,
                subjectID: subjectID,
                subjectType: .kanji,
                srsStage: subjectID <= 13 ? 2 : 5,
                availableAt: now,
                unlockedAt: now.addingTimeInterval(-172_800),
                startedAt: now.addingTimeInterval(-86_400),
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
        let futureSchedule: [(subjectID: Int, stage: Int, offset: TimeInterval)] = [
            (22, 3, 3_600), (23, 4, 3_600), (24, 6, 3_600),
            (25, 5, 3 * 3_600), (26, 6, 3 * 3_600),
            (27, 2, 6 * 3_600), (28, 7, 6 * 3_600), (29, 8, 6 * 3_600),
            (30, 1, 2 * 86_400), (31, 4, 2 * 86_400), (32, 6, 2 * 86_400),
            (33, 7, 2 * 86_400), (34, 3, 4 * 86_400), (35, 7, 4 * 86_400)
        ]
        let futureAssignments = futureSchedule.map { entry in
            AssignmentSnapshot(
                id: entry.subjectID,
                subjectID: entry.subjectID,
                subjectType: .kanji,
                srsStage: entry.stage,
                availableAt: now.addingTimeInterval(entry.offset),
                unlockedAt: now.addingTimeInterval(-172_800),
                startedAt: now.addingTimeInterval(-86_400),
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
        return currentAssignments + futureAssignments
    }

    private static func browserSubjects(
        for scenario: UITestScenario,
        arguments: [String],
        audioAssetProvider: any FixtureSilentAudioAssetProviding
    ) throws -> [SubjectSnapshot] {
        guard scenario == .activeMidLevel || scenario == .subjectRecovery
                || scenario == .subjectUnavailable || scenario == .progressRecovery else {
            return []
        }

        let baseSubjects = [
            SubjectSnapshot(
                id: 301,
                object: "vocabulary",
                characters: "部屋",
                slug: "部屋",
                level: 1,
                lessonPosition: 1,
                documentURL: "https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B",
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
                meaningMnemonic: "A room has distinct parts and a roof.",
                meaningHint: "Picture the parts that make a room.",
                readingMnemonic: "Remember the reading へや.",
                readingHint: "Say へや aloud.",
                auxiliaryMeanings: [
                    AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                    AuxiliaryMeaning(meaning: "House", type: "blacklist")
                ],
                contextSentences: [ContextSentence(en: "This is my room.", ja: "これは私の部屋です。")],
                pronunciationAudios: [
                    PronunciationAudio(
                        url: try silentReviewAudioFixtureURL(using: audioAssetProvider),
                        contentType: "audio/wav"
                    )
                ],
                componentSubjectIDs: [302, 303],
                partsOfSpeech: ["noun"],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 302,
                object: "kanji",
                characters: "部",
                slug: "part",
                level: 1,
                lessonPosition: 1,
                documentURL: "https://www.wanikani.com/kanji/%E9%83%A8",
                meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                readings: [
                    ReadingSnapshot(reading: "ぶ", primary: true, acceptedAnswer: true, type: "onyomi"),
                    ReadingSnapshot(reading: "へ", primary: false, acceptedAnswer: true, type: "kunyomi"),
                    ReadingSnapshot(reading: "None", primary: false, acceptedAnswer: false, type: "nanori")
                ],
                meaningMnemonic: "The clown building is in that part of town.",
                readingMnemonic: "A boo comes from this part.",
                auxiliaryMeanings: [
                    AuxiliaryMeaning(meaning: "Department", type: "whitelist"),
                    AuxiliaryMeaning(meaning: "Club", type: "whitelist")
                ],
                componentSubjectIDs: [311, 312],
                amalgamationSubjectIDs: [301, 314],
                visuallySimilarSubjectIDs: [313, 304],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 303,
                object: "kanji",
                characters: "屋",
                slug: "roof",
                level: 1,
                lessonPosition: 2,
                documentURL: "https://www.wanikani.com/kanji/%E5%B1%8B",
                meanings: [MeaningSnapshot(meaning: "Roof", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "おく", primary: true, acceptedAnswer: true, type: "onyomi")],
                catalogState: .inLessons
            ),
            SubjectSnapshot(
                id: 304,
                object: "kanji",
                characters: "陪",
                slug: "accompany",
                level: 1,
                lessonPosition: 3,
                documentURL: "https://www.wanikani.com/kanji/%E9%99%AA",
                meanings: [MeaningSnapshot(meaning: "Accompany", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "ばい", primary: true, acceptedAnswer: true, type: "onyomi")],
                catalogState: .locked
            ),
            SubjectSnapshot(
                id: 306,
                object: "radical",
                characters: "咅",
                slug: "part-radical",
                level: 1,
                lessonPosition: 1,
                documentURL: "https://www.wanikani.com/radicals/part-radical",
                meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                readings: [],
                amalgamationSubjectIDs: [302],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 311,
                object: "radical",
                characters: "音",
                slug: "clown",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Clown", primary: true, acceptedAnswer: true)],
                readings: [],
                amalgamationSubjectIDs: [302],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 312,
                object: "radical",
                characters: "阝",
                slug: "building",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Building", primary: true, acceptedAnswer: true)],
                readings: [],
                amalgamationSubjectIDs: [302],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 313,
                object: "kanji",
                characters: "都",
                slug: "metropolis",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Metropolis", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "と", primary: true, acceptedAnswer: true, type: "onyomi")],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 314,
                object: "vocabulary",
                characters: "部首",
                slug: "部首",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Radical", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "ぶしゅ", primary: true, acceptedAnswer: true)],
                componentSubjectIDs: [302],
                partsOfSpeech: ["noun"],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 307,
                object: "vocabulary",
                characters: "台所",
                slug: "台所",
                level: 1,
                lessonPosition: 2,
                documentURL: "https://www.wanikani.com/vocabulary/%E5%8F%B0%E6%89%80",
                meanings: [MeaningSnapshot(meaning: "Kitchen", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "だいどころ", primary: true, acceptedAnswer: true)],
                partsOfSpeech: ["noun"],
                catalogState: .inReviews
            ),
            SubjectSnapshot(
                id: 309,
                object: "radical",
                characters: "冖",
                slug: "bed",
                level: 4,
                lessonPosition: 3,
                documentURL: "https://www.wanikani.com/radicals/bed",
                meanings: [MeaningSnapshot(meaning: "Bed", primary: true, acceptedAnswer: true)],
                readings: [],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 308,
                object: "radical",
                characters: nil,
                characterImages: [
                    CharacterImage(
                        url: imageRadicalFixtureURL(),
                        contentType: "image/png",
                        metadata: ImageMetadata(inlineStyles: false)
                    )
                ],
                slug: "beggar",
                level: 4,
                lessonPosition: 4,
                documentURL: "https://www.wanikani.com/radicals/beggar",
                meanings: [MeaningSnapshot(meaning: "Beggar", primary: true, acceptedAnswer: true)],
                readings: [],
                meaningMnemonic: "Picture a beggar asking for help.",
                amalgamationSubjectIDs: [316, 317, 318, 319],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 316,
                object: "kanji",
                characters: "写",
                slug: "copy",
                level: 4,
                lessonPosition: 1,
                documentURL: "https://www.wanikani.com/kanji/%E5%86%99",
                meanings: [MeaningSnapshot(
                    meaning: "Copy",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "しゃ",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 317,
                object: "kanji",
                characters: "考",
                slug: "think",
                level: 4,
                lessonPosition: 2,
                documentURL: "https://www.wanikani.com/kanji/%E8%80%83",
                meanings: [MeaningSnapshot(
                    meaning: "Think",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "こう",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 318,
                object: "kanji",
                characters: "与",
                slug: "give",
                level: 4,
                lessonPosition: 3,
                documentURL: "https://www.wanikani.com/kanji/%E4%B8%8E",
                meanings: [MeaningSnapshot(
                    meaning: "Give",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "よ",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 319,
                object: "kanji",
                characters: "拷",
                slug: "torture",
                level: 4,
                lessonPosition: 4,
                documentURL: "https://www.wanikani.com/kanji/%E6%8B%B7",
                meanings: [MeaningSnapshot(
                    meaning: "Torture",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "ごう",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 310,
                object: "radical",
                characters: "支",
                slug: "branch",
                level: 4,
                lessonPosition: 5,
                documentURL: "https://www.wanikani.com/radicals/branch",
                meanings: [MeaningSnapshot(meaning: "Branch", primary: true, acceptedAnswer: true)],
                readings: [],
                catalogState: .burned
            ),
            SubjectSnapshot(
                id: 315,
                object: "kana_vocabulary",
                characters: "おはよう",
                slug: "おはよう",
                level: 2,
                lessonPosition: 3,
                documentURL: "https://www.wanikani.com/vocabulary/%E3%81%8A%E3%81%AF%E3%82%88%E3%81%86",
                meanings: [MeaningSnapshot(meaning: "Good Morning", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "おはよう", primary: true, acceptedAnswer: true)],
                partsOfSpeech: ["expression"],
                catalogState: .inReviews
            )
        ]
        let relationshipSubjects = arguments.contains("-FixtureSubjectRelationshipUnavailable")
            ? baseSubjects.filter { $0.id != 304 }
            : baseSubjects
        let searchableSubjects = arguments.contains(
            "-FixtureSubjectSearchOfficialAlternateReading"
        )
            ? [officialAlternateReadingSubject()] + relationshipSubjects
            : relationshipSubjects
        guard arguments.contains("-FixtureSubjectSearchHighVolume") else {
            return searchableSubjects
        }
        return searchableSubjects + highVolumeSearchSubjects()
    }

    /// Synthetic assignment/subject IDs are local preview identities, not API IDs.
    /// Content comes from existing fixtures; omit relationships to absent subjects.
    private static func mixedReviewPreviewEntries(
        browserSubjects: [SubjectSnapshot], speech: SubjectSnapshot?
    ) throws -> [UITestReviewEntry] {
        guard let speech, speech.object == "radical",
              let part = browserSubjects.first(where: { $0.id == 302 && $0.object == "kanji" }),
              let room = browserSubjects.first(where: { $0.id == 301 && $0.object == "vocabulary" }) else {
            throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
        }
        return try [speech, part, room].enumerated().map { index, template in
            let syntheticID = 950001 + index
            guard let type = SubjectType(rawValue: template.object) else {
                throw UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable
            }
            let subject = SubjectSnapshot(
                id: syntheticID, object: template.object, characters: template.characters,
                slug: template.slug, level: 1, lessonPosition: index,
                documentURL: template.documentURL,
                meanings: template.meanings, readings: template.readings,
                meaningMnemonic: template.meaningMnemonic, meaningHint: template.meaningHint,
                readingMnemonic: template.readingMnemonic, readingHint: template.readingHint,
                auxiliaryMeanings: template.auxiliaryMeanings,
                contextSentences: template.contextSentences,
                pronunciationAudios: template.pronunciationAudios,
                partsOfSpeech: template.partsOfSpeech, catalogState: .inReviews
            )
            return UITestReviewEntry(
                assignment: AssignmentSnapshot(
                    id: syntheticID, subjectID: syntheticID, subjectType: type, srsStage: 1,
                    availableAt: now, unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200), passedAt: nil, burnedAt: nil,
                    hidden: false
                ), subject: subject
            )
        }
    }

    private static func highWorkloadReviewEntries(
        assignments: [AssignmentSnapshot]
    ) throws -> [UITestReviewEntry] {
        try assignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= now } == true
        }.sorted { $0.id < $1.id }.map { assignment in
            guard assignment.subjectType == .radical,
                  let subject = HermeticHighWorkloadSubjectCatalog.subject(forID: assignment.subjectID) else {
                throw FixtureMutationContractError.unsupportedAssignment(assignment.id)
            }
            return UITestReviewEntry(assignment: assignment, subject: subject)
        }
    }

    private static func activeAccountReviewEntries(
        assignments: [AssignmentSnapshot],
        browserSubjects: [SubjectSnapshot]
    ) throws -> [UITestReviewEntry] {
        // Reuse distinct synthetic kanji content under the account's existing
        // due identities. Relationships belong to the original browser catalog
        // and are omitted rather than copied with dangling IDs.
        let templateIDs = [302, 303, 313, 316, 317, 318, 319, 205, 206, 207, 215, 216]
        let templates = Dictionary(
            (browserSubjects + denseLessonRelatedSubjects()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let due = assignments.filter {
            !$0.hidden && $0.availableAt.map { $0 <= now } == true
        }.sorted { $0.id < $1.id }
        guard due.count == templateIDs.count else {
            throw FixtureMutationContractError.corruptIdempotencyEnvelope
        }
        return try zip(due, templateIDs).map { assignment, templateID in
            guard let template = templates[templateID], template.object == "kanji",
                  !template.acceptedMeanings.isEmpty, !template.acceptedReadings.isEmpty,
                  assignment.subjectType == .kanji else {
                throw FixtureMutationContractError.unsupportedAssignment(assignment.id)
            }
            return UITestReviewEntry(
                assignment: assignment,
                subject: SubjectSnapshot(
                    id: assignment.subjectID,
                    object: template.object,
                    characters: template.characters,
                    slug: template.slug,
                    level: template.level,
                    documentURL: template.documentURL,
                    meanings: template.meanings,
                    readings: template.readings,
                    meaningMnemonic: template.meaningMnemonic,
                    meaningHint: template.meaningHint,
                    readingMnemonic: template.readingMnemonic,
                    readingHint: template.readingHint,
                    auxiliaryMeanings: template.auxiliaryMeanings,
                    catalogState: .inReviews
                )
            )
        }
    }

    private static func officialAlternateReadingSubject() -> SubjectSnapshot {
        SubjectSnapshot(
            id: 320,
            object: "kanji",
            characters: "曹",
            slug: "official",
            level: 35,
            lessonPosition: 1,
            documentURL: "https://www.wanikani.com/kanji/%E6%9B%B9",
            meanings: [
                MeaningSnapshot(meaning: "Official", primary: true, acceptedAnswer: true)
            ],
            readings: [
                ReadingSnapshot(
                    reading: "そう",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                ),
                ReadingSnapshot(
                    reading: "へや",
                    primary: false,
                    acceptedAnswer: false,
                    type: "kunyomi"
                )
            ],
            catalogState: .locked
        )
    }

    private static func highVolumeSearchSubjects() -> [SubjectSnapshot] {
        (0...500).map { index in
            SubjectSnapshot(
                id: 20_000 + index,
                object: "vocabulary",
                characters: "量\(index)",
                slug: "volume-\(index)",
                level: (index % 60) + 1,
                lessonPosition: index + 10,
                meanings: [
                    MeaningSnapshot(
                        meaning: "Volume item \(index)",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                readings: [
                    ReadingSnapshot(
                        reading: "りょう\(index)",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                partsOfSpeech: ["fixture"],
                catalogState: .locked
            )
        }
    }

    private static func imageRadicalFixtureURL() -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wanikani-beggar-radical.png", isDirectory: false)
        if !FileManager.default.fileExists(atPath: url.path) {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96))
            let image = renderer.image { context in
                UIColor.black.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 36, y: 8, width: 24, height: 24))
                UIBezierPath(
                    roundedRect: CGRect(x: 25, y: 36, width: 46, height: 48),
                    cornerRadius: 18
                ).fill()
            }
            try? image.pngData()?.write(to: url, options: .atomic)
        }
        return url.absoluteString
    }

    // Public WaniKani artwork, retained verbatim for offline visual regression coverage.
    static let radicalArtworkFixtures: [(slug: String, name: String, svg: String)] = [
        ("pope", "Pope", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><defs><clipPath id="a"><path d="M179.5 340.5h640v560h-640z" class="a"/></clipPath><clipPath id="b"><path d="M179.5-215.5h640v556h-640z" class="a"/></clipPath><style>.a,.b{fill:none}.b{stroke:var(--color-text, #000);stroke-linecap:square;stroke-miterlimit:2;stroke-width:68px}</style></defs><path d="M180 340h640v560H180zM60 180h880" class="b"/><g style="clip-path:url(#a)"><path d="M820 527H180M820 713H180" class="b"/></g><path d="M500 60v280" class="b" style="clip-path:url(#b)"/></svg>"#),
        ("beggar", "Beggar", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><defs><clipPath id="a"><path d="M1286.01-6.82 902.14 1340.24 49.66 1078.31 433.53-268.75 1286.01-6.82z" style="fill:none"/></clipPath><style>.b{fill:none;stroke:var(--color-text, #000);stroke-linecap:square;stroke-miterlimit:2;stroke-width:68px}</style></defs><path d="M341 60 220 480" class="b"/><g style="clip-path:url(#a)"><path d="M241 420h519c-40 480-79 520-220 520-40 0-160-10-160-10M820 200H302" class="b"/></g></svg>"#),
        ("kick", "Kick", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><defs><clipPath id="a"><path d="M-70 160h582v508H-70z" class="a"/></clipPath><clipPath id="b"><path d="M1000 660V140H500v293.82L759.53 660H1000z" class="a"/></clipPath><style>.a,.b{fill:none}.b{stroke:var(--color-text, #000);stroke-linecap:square;stroke-miterlimit:2;stroke-width:68px}</style></defs><path d="M940 700c-200-60-360-158-480-340M60 700c160-27 280-60 400-100" class="b"/><path d="M220 360v308.25" class="b" style="clip-path:url(#a)"/><path d="M820 360c-69 75-171 156.86-200 178.43" class="b" style="clip-path:url(#b)"/></svg>"#),
        ("rib-cage", "Rib Cage", #"<?xml version="1.0" encoding="UTF-8"?><svg id="a" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><defs><style>.b{fill:none;stroke:var(--color-text, #000);stroke-linecap:square;stroke-miterlimit:2;stroke-width:68px;}</style></defs><line class="b" x1="35" y1="482.15" x2="966" y2="482.15"/><line class="b" x1="496.28" y1="36" x2="496.28" y2="479.15"/><line class="b" x1="77.96" y1="149" x2="921.96" y2="149"/><line class="b" x1="140.89" y1="299.96" x2="857.78" y2="299.96"/></svg>"#),
        ("yurt", "Yurt", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><defs><clipPath id="a"><path d="M140-149h800v309H140z" class="a"/></clipPath><clipPath id="b"><path d="M140 160h1072v362H140z" class="a"/></clipPath><style>.a,.b{fill:none}.b{stroke:var(--color-text, #000);stroke-linecap:square;stroke-miterlimit:2;stroke-width:68px}</style></defs><path d="M60 940c80-240 80-440 80-600V160l800-1" class="b"/><path d="M380 240v240h360V240" class="b"/><path d="M540 60v99" class="b" style="clip-path:url(#a)"/><path d="M140 340h800" class="b" style="clip-path:url(#b)"/></svg>"#),
    ]

    private static func imageRadicalSVGFixtureURL(arguments: [String]) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wanikani-radical-svg-fixture")
        let svg = radicalArtworkFixtures.first { $0.slug == "pope" }!.svg
        let contents = arguments.contains("-FixtureReviewImageRadicalCorrupt") ? "invalid artwork" : svg
        try Data(contents.utf8).write(to: url, options: .atomic)
        return url.absoluteString
    }

    private static func reviewFixture(
        for scenario: UITestScenario,
        arguments: [String],
        audioAssetProvider: any FixtureSilentAudioAssetProviding
    ) throws -> UITestReviewFixture? {
        switch scenario {
        case .activeMidLevel:
            let usesImageRadical = arguments.contains("-FixtureReviewImageRadical")
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 51,
                    subjectID: 151,
                    subjectType: .radical,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 151,
                    object: "radical",
                    characters: usesImageRadical ? nil : "言",
                    characterImages: usesImageRadical ? [CharacterImage(
                        url: try imageRadicalSVGFixtureURL(arguments: arguments), contentType: "image/svg+xml"
                    )] : [],
                    slug: usesImageRadical ? "pope" : "speech",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: usesImageRadical ? "Pope" : "Speech", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: usesImageRadical
                        ? "This radical looks like a pope hat with a cross on top."
                        : "Words leave your mouth when you make a speech."
                )
            )
        case .reviewVocabulary:
            // Opt-in synthetic input probe for REVIEW-046; production composition
            // never enters this factory. Keep Room-specific modifiers separate.
            let usesTerminalN = arguments.contains("-FixtureReviewTerminalN")
            let includesAuxiliaryMeanings = !usesTerminalN && arguments.contains("-FixtureReviewAuxiliaryMeanings")
            let staleSynonymsFailTwice = !usesTerminalN && arguments.contains(
                "-FixtureReviewStaleSynonymsFailsTwice"
            )
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 52,
                    subjectID: 301,
                    subjectType: .vocabulary,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 301,
                    object: "vocabulary",
                    characters: usesTerminalN ? "本" : "部屋",
                    slug: usesTerminalN ? "本" : "部屋",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: usesTerminalN ? "Book" : "Room", primary: true, acceptedAnswer: true)
                    ],
                    readings: [
                        ReadingSnapshot(reading: usesTerminalN ? "ほん" : "へや", primary: true, acceptedAnswer: true)
                    ],
                    meaningMnemonic: usesTerminalN ? "Open a book to read." : "A room has distinct parts and a roof.",
                    readingMnemonic: usesTerminalN ? "Remember the reading ほん." : "Remember the reading へや.",
                    auxiliaryMeanings: includesAuxiliaryMeanings
                        ? [
                            AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                            AuxiliaryMeaning(meaning: "Space", type: "blacklist")
                        ]
                        : [],
                    contextSentences: [
                        ContextSentence(
                            en: usesTerminalN ? "This is my book." : "This is my room.",
                            ja: usesTerminalN ? "これは私の本です。" : "これは私の部屋です。"
                        )
                    ],
                    pronunciationAudios: [
                        PronunciationAudio(
                            url: try silentReviewAudioFixtureURL(using: audioAssetProvider),
                            contentType: "audio/wav"
                        )
                    ],
                    componentSubjectIDs: arguments.contains("-FixtureReviewSubjectNavigation") ? [302, 303] : [],
                    partsOfSpeech: ["noun"]
                ),
                meaningSynonyms: includesAuxiliaryMeanings ? ["Den"] : [],
                staleMeaningSynonyms: staleSynonymsFailTwice ? ["Nook"] : [],
                studyMaterialSyncFailuresBeforeSuccess: staleSynonymsFailTwice ? 2 : 0
            )
        case .reviewSmallKana:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 53,
                    subjectID: 302,
                    subjectType: .vocabulary,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 302,
                    object: "vocabulary",
                    characters: "自由",
                    slug: "freedom",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Freedom", primary: true, acceptedAnswer: true)
                    ],
                    readings: [
                        ReadingSnapshot(reading: "じゅう", primary: true, acceptedAnswer: true, type: "kunyomi")
                    ],
                    readingMnemonic: "Use the small ゅ in じゅう.",
                    partsOfSpeech: ["noun"]
                )
            )
        case .reviewVerb:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 54,
                    subjectID: 303,
                    subjectType: .vocabulary,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 303,
                    object: "vocabulary",
                    characters: "入る",
                    slug: "to-enter",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "To Enter", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: "Enter through the doorway.",
                    partsOfSpeech: ["godan verb", "intransitive verb"]
                )
            )
        case .reviewSubmissionRetry:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 55,
                    subjectID: 304,
                    subjectType: .radical,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 304,
                    object: "radical",
                    characters: "言",
                    slug: "speech",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: "Words leave your mouth when you make a speech."
                ),
                submissionFailuresBeforeSuccess: 2
            )
        case .reviewRateLimited:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 56,
                    subjectID: 305,
                    subjectType: .radical,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 305,
                    object: "radical",
                    characters: "言",
                    slug: "speech",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: "Words leave your mouth when you make a speech."
                ),
                submissionFailuresBeforeSuccess: 1,
                submissionFailure: .rateLimited(retryAfter: 3)
            )
        case .reviewQueueRetry:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 57,
                    subjectID: 306,
                    subjectType: .radical,
                    srsStage: 1,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 306,
                    object: "radical",
                    characters: "言",
                    slug: "speech",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: "Words leave your mouth when you make a speech."
                ),
                startFailuresBeforeSuccess: 1,
                startDelayNanoseconds: 1_500_000_000
            )
        case .reviewKanjiAlternatives:
            return UITestReviewFixture(
                assignment: AssignmentSnapshot(
                    id: 58,
                    subjectID: 307,
                    subjectType: .kanji,
                    srsStage: 2,
                    availableAt: now,
                    unlockedAt: now.addingTimeInterval(-86_400),
                    startedAt: now.addingTimeInterval(-43_200),
                    passedAt: nil,
                    burnedAt: nil,
                    hidden: false
                ),
                subject: SubjectSnapshot(
                    id: 307,
                    object: "kanji",
                    characters: "学",
                    slug: "study",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true),
                        MeaningSnapshot(
                            meaning: "Educational Institution",
                            primary: false,
                            acceptedAnswer: true
                        )
                    ],
                    readings: [
                        ReadingSnapshot(
                            reading: "こう",
                            primary: true,
                            acceptedAnswer: true,
                            type: "onyomi"
                        ),
                        ReadingSnapshot(
                            reading: "がく",
                            primary: false,
                            acceptedAnswer: true,
                            type: "onyomi"
                        )
                    ],
                    meaningMnemonic: "A child studies beneath a roof.",
                    readingMnemonic: "Think of がく as the sound of study."
                )
            )
        case .newFreeUser, .lessonReadingHierarchy,
             .subjectRecovery, .subjectUnavailable, .progressRecovery:
            return nil
        }
    }

    private static func silentReviewAudioFixtureURL(
        filename: String = "wanikani-review-silence-3s.wav",
        using provider: any FixtureSilentAudioAssetProviding
    ) throws -> String {
        try provider.url(filename: filename).absoluteString
    }

    private static func lessonQueue(
        for scenario: UITestScenario,
        arguments: [String],
        lowerContentVariant: UITestLessonLowerContentVariant?,
        relationshipDirective: UITestLessonRelationshipDirective?,
        audioAssetProvider: any FixtureSilentAudioAssetProviding
    ) throws -> [LessonQueueItemSnapshot] {
        if scenario == .lessonReadingHierarchy {
            return [
                LessonQueueItemSnapshot(
                    assignmentID: 45,
                    subject: SubjectSnapshot(
                        id: 302,
                        object: "kanji",
                        characters: "部",
                        slug: "part",
                        level: 3,
                        meanings: [
                            MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true),
                            MeaningSnapshot(
                                meaning: "Department",
                                primary: false,
                                acceptedAnswer: true
                            )
                        ],
                        readings: [
                            ReadingSnapshot(
                                reading: "ぶ",
                                primary: true,
                                acceptedAnswer: true,
                                type: "onyomi"
                            ),
                            ReadingSnapshot(
                                reading: "へ",
                                primary: false,
                                acceptedAnswer: true,
                                type: "kunyomi"
                            ),
                            ReadingSnapshot(
                                reading: "None",
                                primary: false,
                                acceptedAnswer: false,
                                type: "nanori"
                            )
                        ],
                        meaningMnemonic: "The clown building is in that part of town.",
                        readingMnemonic: "A boo comes from this part."
                    )
                )
            ]
        }

        guard scenario == .activeMidLevel else { return [] }
        let usesDenseRelationships = arguments.contains(
            "-FixtureLessonRelationshipsDenseAllFamilies"
        ) || relationshipDirective != nil
        func relationshipIDs(
            for family: LessonRelatedContentOwnerFamily,
            baseline: [Int],
            dense: [Int]
        ) -> [Int] {
            if relationshipDirective?.family == family,
               relationshipDirective?.state == .authoritativeEmpty {
                return []
            }
            return usesDenseRelationships ? dense : baseline
        }

        let schoolReadingMnemonic: String?
        let schoolReadingHint: String?
        let schoolContextSentences: [ContextSentence]
        let schoolPartsOfSpeech: [String]
        switch lowerContentVariant {
        case .populatedLong:
            schoolReadingMnemonic = "At <kanji>school</kanji>, the long hallway echoes with <reading>こう</reading> while every classroom repeats the reading."
            schoolReadingHint = "Connect the school bell’s long echo to <reading>こう</reading>."
            schoolContextSentences = [
                ContextSentence(en: "School starts early.", ja: "学校は早く始まります。"),
                ContextSentence(
                    en: "After the long train ride, my younger sister studies at the school beside the library.",
                    ja: "長い電車の旅の後、妹は図書館の隣の学校で勉強します。"
                ),
                ContextSentence(
                    en: "The school festival is today,\nso everyone arrived before sunrise.",
                    ja: "今日は学校祭なので、\nみんな日の出前に来ました。"
                )
            ]
            schoolPartsOfSpeech = [
                "godan_verb",
                "intransitive_verb",
                "transitive_verb"
            ]
        case .authoritativeEmpty:
            schoolReadingMnemonic = nil
            schoolReadingHint = nil
            schoolContextSentences = []
            schoolPartsOfSpeech = []
        case nil:
            schoolReadingMnemonic = "At <kanji>school</kanji>, the hall echoes with <reading>こう</reading>."
            schoolReadingHint = nil
            schoolContextSentences = [
                ContextSentence(en: "I go to school every day.", ja: "毎日学校へ行きます。")
            ]
            schoolPartsOfSpeech = ["noun"]
        }

        var queue = [
            LessonQueueItemSnapshot(
                assignmentID: 42,
                subject: SubjectSnapshot(
                    id: 100,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)
                    ],
                    readings: [],
                    meaningMnemonic: "Picture a line resting on the <meaning>ground</meaning>.",
                    amalgamationSubjectIDs: relationshipIDs(
                        for: .radicalExamples,
                        baseline: [201],
                        dense: [201, 205, 206, 207]
                    )
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 43,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)
                    ],
                    readings: [
                        ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true, type: "onyomi")
                    ],
                    meaningMnemonic: usesDenseRelationships
                        ? "The tree, lid, and father components point you toward a <meaning>school</meaning>."
                        : "The tree and interaction components point you toward a <meaning>school</meaning>.",
                    readingMnemonic: schoolReadingMnemonic,
                    readingHint: schoolReadingHint,
                    componentSubjectIDs: arguments.contains("-UITestLessonRelationshipsEmpty")
                        ? []
                        : relationshipIDs(
                            for: .kanjiComponents,
                            baseline: usesLessonRelationshipFixture(arguments)
                                ? [202, 308, 203]
                                : [202, 203],
                            dense: [202, 220, 221]
                        ),
                    amalgamationSubjectIDs: arguments.contains("-UITestLessonRelationshipsEmpty")
                        ? []
                        : relationshipIDs(
                            for: .kanjiExamples,
                            baseline: [102],
                            dense: [210, 102, 211, 212]
                        )
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true),
                        MeaningSnapshot(meaning: "Educational Institution", primary: false, acceptedAnswer: true)
                    ],
                    readings: [
                        ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)
                    ],
                    meaningMnemonic: "The school kanji combine to mean <meaning>school</meaning>.",
                    readingMnemonic: "Read the combined vocabulary as <reading>がっこう</reading>.",
                    auxiliaryMeanings: [
                        AuxiliaryMeaning(meaning: "Academy", type: "whitelist"),
                        AuxiliaryMeaning(meaning: "Learning", type: "blacklist")
                    ],
                    contextSentences: schoolContextSentences,
                    pronunciationAudios: [
                        PronunciationAudio(
                            url: try silentReviewAudioFixtureURL(
                                filename: "wanikani-lesson-kyoko-silence-3s.wav",
                                using: audioAssetProvider
                            ),
                            contentType: "audio/wav",
                            metadata: AudioMetadata(
                                gender: "female",
                                sourceID: 2,
                                pronunciation: "がっこう",
                                voiceActorID: 2,
                                voiceActorName: "Kyoko",
                                voiceDescription: "Deterministic silent fixture"
                            )
                        ),
                        PronunciationAudio(
                            url: try silentReviewAudioFixtureURL(using: audioAssetProvider),
                            contentType: "audio/wav",
                            metadata: AudioMetadata(
                                gender: "male",
                                sourceID: 1,
                                pronunciation: "がっこう",
                                voiceActorID: 1,
                                voiceActorName: "Kenichi",
                                voiceDescription: "Deterministic silent fixture"
                            )
                        )
                    ],
                    componentSubjectIDs: relationshipIDs(
                        for: .vocabularyComponents,
                        baseline: [204, 101],
                        dense: [204, 101]
                    ),
                    partsOfSpeech: schoolPartsOfSpeech
                )
            )
        ]
        if usesDenseRelationships {
            queue.append(LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 319,
                    object: "kanji",
                    characters: "拷",
                    slug: "torture",
                    level: 4,
                    meanings: [MeaningSnapshot(
                        meaning: "Torture",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    readings: [ReadingSnapshot(
                        reading: "ごう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )],
                    meaningMnemonic: "Fingers and a beggar combine into the idea of torture.",
                    readingMnemonic: "The on’yomi reading for this kanji is ごう.",
                    componentSubjectIDs: [219, 308]
                )
            ))
            queue.append(LessonQueueItemSnapshot(
                assignmentID: 46,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "vocabulary",
                    characters: "義務教育",
                    slug: "compulsory-education",
                    level: 15,
                    meanings: [MeaningSnapshot(
                        meaning: "Compulsory Education",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    readings: [ReadingSnapshot(
                        reading: "ぎむきょういく",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    meaningMnemonic: "This phrase combines the ideas of duty and education.",
                    readingMnemonic: "Read the four kanji in their compound on’yomi readings.",
                    componentSubjectIDs: [215, 216, 217, 218],
                    partsOfSpeech: ["noun"]
                )
            ))
        }
        return queue
    }

    private static func lessonRelatedSubjects(
        for scenario: UITestScenario,
        arguments: [String],
        relationshipDirective: UITestLessonRelationshipDirective?
    ) -> [SubjectSnapshot] {
        guard scenario == .activeMidLevel else { return [] }

        var subjects = [
            SubjectSnapshot(
                id: 201,
                object: "kanji",
                characters: "一",
                slug: "one",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "One", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 202,
                object: "radical",
                characters: "木",
                slug: "tree",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 203,
                object: "radical",
                characters: "交",
                slug: "interaction",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Interaction", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 204,
                object: "kanji",
                characters: "学",
                slug: "study",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]
        if usesLessonRelationshipFixture(arguments) {
            subjects.append(SubjectSnapshot(
                id: 308,
                object: "radical",
                characters: nil,
                characterImages: [
                    CharacterImage(
                        url: imageRadicalFixtureURL(),
                        contentType: "image/png",
                        metadata: ImageMetadata(inlineStyles: false)
                    )
                ],
                slug: "beggar",
                level: 4,
                meanings: [MeaningSnapshot(
                    meaning: "Beggar",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: []
            ))
        }
        if arguments.contains("-FixtureLessonRelationshipsDenseAllFamilies")
            || relationshipDirective != nil {
            subjects.append(contentsOf: denseLessonRelatedSubjects())
        }
        return subjects
    }

    private static func denseLessonRelatedSubjects() -> [SubjectSnapshot] {
        [
            SubjectSnapshot(
                id: 205,
                object: "kanji",
                characters: "二",
                slug: "two",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "に",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 206,
                object: "kanji",
                characters: "上",
                slug: "above",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Above", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "じょう",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 207,
                object: "kanji",
                characters: "下",
                slug: "below",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Below", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "か",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 210,
                object: "vocabulary",
                characters: "高校",
                slug: "high-school",
                level: 1,
                meanings: [MeaningSnapshot(
                    meaning: "High School",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "こうこう",
                    primary: true,
                    acceptedAnswer: true
                )]
            ),
            SubjectSnapshot(
                id: 211,
                object: "vocabulary",
                characters: "小学校",
                slug: "elementary-school",
                level: 1,
                meanings: [MeaningSnapshot(
                    meaning: "Elementary School",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "しょうがっこう",
                    primary: true,
                    acceptedAnswer: true
                )]
            ),
            SubjectSnapshot(
                id: 212,
                object: "vocabulary",
                characters: "高校生",
                slug: "high-school-student",
                level: 1,
                meanings: [MeaningSnapshot(
                    meaning: "High School Student",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "こうこうせい",
                    primary: true,
                    acceptedAnswer: true
                )]
            ),
            SubjectSnapshot(
                id: 220,
                object: "radical",
                characters: "亠",
                slug: "lid",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Lid", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 221,
                object: "radical",
                characters: "父",
                slug: "father",
                level: 1,
                meanings: [MeaningSnapshot(
                    meaning: "Father",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: []
            ),
            SubjectSnapshot(
                id: 219,
                object: "radical",
                characters: "扌",
                slug: "fingers",
                level: 2,
                meanings: [MeaningSnapshot(
                    meaning: "Fingers",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: []
            ),
            SubjectSnapshot(
                id: 215,
                object: "kanji",
                characters: "義",
                slug: "righteousness",
                level: 15,
                meanings: [MeaningSnapshot(
                    meaning: "Righteousness",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: [ReadingSnapshot(
                    reading: "ぎ",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 216,
                object: "kanji",
                characters: "務",
                slug: "task",
                level: 15,
                meanings: [MeaningSnapshot(meaning: "Task", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "む",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 217,
                object: "kanji",
                characters: "教",
                slug: "teach",
                level: 15,
                meanings: [MeaningSnapshot(meaning: "Teach", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "きょう",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            ),
            SubjectSnapshot(
                id: 218,
                object: "kanji",
                characters: "育",
                slug: "nurture",
                level: 15,
                meanings: [MeaningSnapshot(meaning: "Nurture", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(
                    reading: "いく",
                    primary: true,
                    acceptedAnswer: true,
                    type: "onyomi"
                )]
            )
        ]
    }

    private static func usesLessonRelationshipFixture(_ arguments: [String]) -> Bool {
        [
            "-UITestLessonRelationshipParity",
            "-UITestLessonRelationshipPartial",
            "-UITestLessonRelationshipFailure",
            "-UITestLessonRelationshipLoading",
            "-FixtureLessonRelationshipsDenseAllFamilies"
        ].contains { arguments.contains($0) }
    }

    private static func summary(for scenario: UITestScenario) -> Summary {
        let data: SummaryData
        switch scenario {
        case .activeMidLevel, .progressRecovery:
            data = SummaryData(
                lessons: [
                    LessonSummary(availableAt: now, subjectIDs: Array(1...6))
                ],
                reviews: [
                    ReviewSummary(availableAt: now, subjectIDs: Array(10...21)),
                    ReviewSummary(availableAt: now.addingTimeInterval(3_600), subjectIDs: Array(22...24)),
                    ReviewSummary(availableAt: now.addingTimeInterval(3 * 3_600), subjectIDs: Array(25...26)),
                    ReviewSummary(availableAt: now.addingTimeInterval(6 * 3_600), subjectIDs: Array(27...29))
                ],
                nextReviewsAt: now.addingTimeInterval(3_600)
            )
        case .newFreeUser, .lessonReadingHierarchy, .reviewVocabulary, .reviewSmallKana, .reviewVerb,
             .reviewSubmissionRetry, .reviewRateLimited, .reviewQueueRetry,
             .reviewKanjiAlternatives, .subjectRecovery, .subjectUnavailable:
            data = SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        }

        return Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: data
        )
    }

    static func dashboardProgress(
        for scenario: UITestScenario,
        reviewComparison: FixtureDashboardReviewComparison? = nil
    ) -> DashboardProgressSnapshot {
        let reviewCounts = reviewComparison?.completedCounts ?? (today: 18, previousDay: 14)
        return switch scenario {
        case .activeMidLevel, .progressRecovery:
            DashboardProgressSnapshot(
                currentLevel: 4,
                radicalProgress: DashboardItemProgress(passed: 1, total: 3),
                kanjiProgress: DashboardItemProgress(passed: 3, total: 4),
                vocabularyProgress: .empty,
                srsStageCounts: SRSStageCounts(
                    apprentice: 3,
                    guru: 9,
                    master: 2,
                    enlightened: 2,
                    burned: 1
                ),
                reviewsCompletedToday: reviewCounts.today,
                reviewsCompletedPreviousDay: reviewCounts.previousDay
            )
        case .newFreeUser, .lessonReadingHierarchy, .reviewVocabulary, .reviewSmallKana, .reviewVerb,
             .reviewSubmissionRetry, .reviewRateLimited, .reviewQueueRetry,
             .reviewKanjiAlternatives, .subjectRecovery, .subjectUnavailable:
            DashboardProgressSnapshot(
                currentLevel: 1,
                radicalProgress: DashboardItemProgress(passed: 0, total: 18),
                kanjiProgress: DashboardItemProgress(passed: 0, total: 18),
                vocabularyProgress: .empty,
                srsStageCounts: .empty,
                reviewsCompletedToday: 0,
                reviewsCompletedPreviousDay: 0
            )
        }
    }
}

actor UITestReviewHistoryRepository: ProgressRepositoryProtocol {
    func fetchProgress(now _: Date) async throws -> ProgressSnapshot { .empty }

    func fetchDailyReviewCounts(from _: Date, to _: Date) async throws -> [Date: Int] {
        [:]
    }

    func fetchSRSStageCounts() async throws -> SRSStageCounts { .empty }
}
#endif
