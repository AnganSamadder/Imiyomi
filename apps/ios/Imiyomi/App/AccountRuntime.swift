import Combine
import Foundation
import CoreFoundation
import CryptoKit
import WaniKaniCore

/// Owns the actual account work currently present: pending token verification, Today reads, submitted subject searches and Lesson sessions.
@MainActor
final class AccountSessionState: SessionClearing {
    private(set) var revision = 0
    weak var coordinator: AuthenticationSignInCoordinator?
    weak var today: TodayCountsModel?
    weak var search: SubjectSearchModel?
    weak var lessonOwner: AccountRuntime?
    private let persistentCleanup: (any SessionClearing)?
    private let offlineReferenceAuthority: OfflineReferenceAuthority?
    private(set) var cleanupIncomplete = false
    weak var studyReminders: AppStudyReminders?
    var additionalCleanup: (@MainActor () throws -> Void)?

    func requireCompletedCleanup() throws {
        guard !cleanupIncomplete else { throw AccountRuntime.OwnershipError.cleanupIncomplete }
    }

    init(
        persistentCleanup: (any SessionClearing)? = nil,
        offlineReferenceAuthority: OfflineReferenceAuthority? = nil
    ) {
        self.persistentCleanup = persistentCleanup
        self.offlineReferenceAuthority = offlineReferenceAuthority
    }

    func blocksLogin(replacingCredential: Bool) throws -> Bool {
        if try persistentCleanup?.blocksLogin(replacingCredential: replacingCredential) == true { return true }
        return lessonOwner?.blocksAccountConnection(replacingCredential: replacingCredential) == true
    }

    func clearSession() throws {
        revision += 1
        cleanupIncomplete = true
        studyReminders?.invalidateAccount()
        today?.clearAccountState()
        search?.clearAccountState()
        coordinator?.accountDidChange()
        lessonOwner?.invalidateLessonAccount()
        try offlineReferenceAuthority?.revoke()
        try additionalCleanup?()
        try persistentCleanup?.clearSession()
        lessonOwner?.removeRegisteredAccountState()
        cleanupIncomplete = false
    }
}

/// Retained by the app across Account navigation, including the server retry gate.
@MainActor
final class AccountRuntime: ObservableObject {
    let authentication: AuthenticationManager
    let coordinator: AuthenticationSignInCoordinator
    let session: AccountSessionState
    let isFixture: Bool
    let today: TodayCountsModel
    let search: SubjectSearchModel
    private let searchRepository: (@MainActor (String) -> any SearchRepositoryProtocol)?
    private var searchRevision: Int?
    private let summaryRepository: @MainActor (String) -> any SummaryRepositoryProtocol
    private var todayRevision: Int?
    private let persistenceManager: PersistenceManager?
    private let preferencesManager: PreferencesManager?
    private let productionDefaults: UserDefaults?
    private let offlineReferenceStore: OfflineReferenceStore?
    var offlineReferenceAuthority: OfflineReferenceAuthority? { offlineReferenceStore?.authority }
    lazy var studyReminders = AppStudyReminders(
        center: SystemStudyReminderCenter(),
        account: { [weak self] in self?.currentReminderAccount() },
        preferences: { [weak self] in
            guard let preferences = self?.preferencesManager else { throw OwnershipError.unidentifiedStorage }
            let settings = try preferences.loadStudySettingsSnapshot()
            return StudyReminderPreferences(enabled: settings.notificationsEnabled,
                configuration: settings.studyReminderConfiguration)
        },
        verify: { [weak self] owner in
            guard let self, let token = self.authentication.apiToken,
                  self.currentReminderAccount() == owner else { throw OwnershipError.retired }
            let user = try await self.verifyReminderUser(token: token)
            guard self.currentReminderAccount(user: user) == owner else { throw OwnershipError.retired }
        }
    )

    private func currentReminderAccount(user observedUser: User? = nil) -> StudyReminderAccount? {
        guard !session.cleanupIncomplete, authentication.isAuthenticated,
              let token = authentication.apiToken, !token.isEmpty,
              let user = observedUser ?? persistenceManager?.fetchUser(),
              let access = try? OfflineReferenceAccess(user: user, observedAt: Date()),
              let encoded = try? Self.encodeReminderAccess(access) else { return nil }
        let identity = OfflineReferenceIdentity.digest(encoded.base64EncodedString()
            + "|\(user.startedAt.timeIntervalSince1970)|\(user.isOnVacation)")
        return StudyReminderAccount(scope: CachedAccountIdentityHasher.hash(token), revision: session.revision,
            accessIdentity: identity, expiresAt: access.expiresAt,
            canSchedule: !user.isOnVacation && user.level <= access.maximumLevel)
    }

    private static func encodeReminderAccess(_ access: OfflineReferenceAccess) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(access)
    }

    #if DEBUG
    var todayFixture: TodayFixtureController?
    var searchFixture: SearchFixtureController?
    #endif

    init(authentication: AuthenticationManager, validator: any APITokenValidating,
         session: AccountSessionState, clock: any TodayCountsClock,
         summaryRepository: @escaping @MainActor (String) -> any SummaryRepositoryProtocol,
         searchRepository: (@MainActor (String) -> any SearchRepositoryProtocol)? = nil,
         isFixture: Bool = false,
         persistenceManager: PersistenceManager? = nil,
         preferencesManager: PreferencesManager? = nil,
         accountDefaults: UserDefaults? = nil,
         offlineReferenceStore: OfflineReferenceStore? = nil) {
        self.authentication = authentication
        self.persistenceManager = persistenceManager
        self.preferencesManager = preferencesManager
        self.productionDefaults = accountDefaults
        self.offlineReferenceStore = offlineReferenceStore
        self.session = session
        self.isFixture = isFixture
        self.summaryRepository = summaryRepository
        self.searchRepository = searchRepository
        search = SubjectSearchModel(clock: clock)
        session.search = search
        today = TodayCountsModel(clock: clock)
        session.today = today
        coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: authentication,
            accountRevision: { session.revision }
        )
        session.coordinator = coordinator
        session.lessonOwner = self
    }

    /// Called only when entering Today. A failed transaction may retain a token,
    /// but its cleared revision must create a new repository and fresh scope.
    func prepareToday() -> Bool {
        guard authentication.isAuthenticated, let token = authentication.apiToken,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            today.clearAccountState()
            todayRevision = nil
            return false
        }
        if todayRevision != session.revision {
            today.bind(scopeID: UUID(), repository: summaryRepository(token))
            todayRevision = session.revision
        }
        return true
    }

    // Reappearance binds an account scope only; it never submits a query.
    func prepareSearch() -> Bool {
        guard authentication.isAuthenticated, let token = authentication.apiToken,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let searchRepository else {
            search.clearAccountState()
            searchRevision = nil
            return false
        }
        if searchRevision != session.revision {
            search.bind(scope: UUID(), repository: searchRepository(token))
            searchRevision = session.revision
        }
        return true
    }

    enum BootstrapState: Equatable {
        case idle
        case syncing(String)
        case ready
        case cached(CachedReadOnlyAccountSnapshot, CachedContinuationRootPresentation)
        case failed(RootBootstrapFailure, CachedContinuationRootPresentation?)
    }

    enum OwnershipError: Error, Equatable {
        case unreadableMetadata, unidentifiedStorage, wrongAccount, retired, cleanupIncomplete
    }

    @Published private(set) var bootstrapState: BootstrapState = .idle
    @Published private(set) var lessonViewModel: LessonSessionViewModel?
    let lessonAudio = AudioPlaybackService(requestPolicy: .currentProcess)
    private let bootstrapStatus = RootBootstrapStatus()
    private let assignmentStartCoordinator = LessonAssignmentStartCoordinator()
    private var bootstrapTask: Task<Void, Never>?
    private var bootstrapAttempt: UUID?
    private var lessonRouteID: UUID?
    private var retainedAccountVerified = false
    private var rootBootstrapAttempt: UUID?
    private var rootRetainedAccountVerified = false
    #if DEBUG
    var lessonFixture: LessonFixtureController?
    #endif

    /// The route identity also revokes repository work when the user leaves Lessons
    /// without changing accounts. It is not a second account generation.
    func openLessons(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if let bootstrapTask { await bootstrapTask.value; return }
        if !force, case .ready = bootstrapState, lessonViewModel != nil { return }
        if !force, case .cached = bootstrapState { return }
        retireLessonRoute()
        let routeID = UUID()
        let attempt = UUID()
        let revision = session.revision
        lessonRouteID = routeID
        bootstrapAttempt = attempt
        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            await self.bootstrapLessons(revision: revision, routeID: routeID, attempt: attempt)
        }
        bootstrapTask = task
        await task.value
        if bootstrapAttempt == attempt { bootstrapTask = nil }
    }

    /// Captures retry authority in the button's synchronous actor turn. A queued
    /// retry cannot acquire a new route or account after the original one retires.
    @discardableResult
    func retryLessons() -> Task<Void, Never>? {
        guard let routeID = lessonRouteID, let attempt = bootstrapAttempt else { return nil }
        switch bootstrapState {
        case .failed, .cached: break
        default: return nil
        }
        let revision = session.revision
        return Task { @MainActor [weak self] in
            guard let self else { return }
            if let preceding = self.bootstrapTask { await preceding.value }
            guard !Task.isCancelled, self.lessonRouteID == routeID,
                  self.bootstrapAttempt == attempt, self.session.revision == revision else { return }
            self.bootstrapTask = nil
            await self.openLessons(force: true)
        }
    }

    func closeLessons() {
        retireLessonRoute()
        bootstrapState = .idle
    }

    private func retireLessonRoute() {
        bootstrapAttempt = nil
        lessonRouteID = nil
        retainedAccountVerified = false
        bootstrapTask?.cancel()
        bootstrapTask = nil
        assignmentStartCoordinator.invalidateAllAccountScopes()
        lessonViewModel?.retire()
        lessonViewModel = nil
        lessonAudio.stop(owner: .lessons)
    }

    func invalidateLessonAccount() {
        rootBootstrapAttempt = nil
        rootRetainedAccountVerified = false
        closeLessons()
        bootstrapStatus.clear()
        if let defaults = lessonDefaults { revokeCommunityFeedRateLimitRecoveryScopes(defaults: defaults) }
    }

    fileprivate func blocksAccountConnection(replacingCredential: Bool) -> Bool {
        guard let defaults = lessonDefaults else { return false }
        if !replacingCredential {
            // Match verifyRetainedAccount before storing a new credential.
            for key in Self.accountRegistryKeys + [Self.communityFeedRateLimitRecoveryRegistryKey] {
                guard let raw = defaults.object(forKey: key) else { continue }
                guard let keys = raw as? [String], keys.isEmpty else { return true }
            }
        }
        return CachedAccountMutationInspection.pendingCount(in: defaults) > 0
            || CachedAccountMutationInspection.hasReplyDraft(in: defaults)
    }

    func removeRegisteredAccountState() {
        guard let defaults = lessonDefaults else { return }
        for registry in Self.accountRegistryKeys {
            for key in defaults.stringArray(forKey: registry) ?? [] { defaults.removeObject(forKey: key) }
            defaults.removeObject(forKey: registry)
        }
        #if DEBUG
        lessonFixture?.clearAccountData()
        #endif
    }

    private var lessonDefaults: UserDefaults? {
        #if DEBUG
        if let lessonFixture { return lessonFixture.defaults }
        #endif
        return productionDefaults
    }

    private func accountReadback() throws -> AccountPersistenceModelReadback {
        #if DEBUG
        if let lessonFixture { return lessonFixture.readback }
        #endif
        guard let persistenceManager else { throw OwnershipError.unidentifiedStorage }
        return try persistenceManager.accountModelReadback()
    }

    private func persistedInspection(includeDisplaySubjects: Bool = true) throws -> CachedAccountPersistenceInspection {
        #if DEBUG
        if let lessonFixture { return lessonFixture.inspection }
        #endif
        guard let persistenceManager else { throw OwnershipError.unidentifiedStorage }
        return try persistenceManager.inspectCachedAccount(includeDisplaySubjects: includeDisplaySubjects)
    }

    private func verifyUserID(token: String) async throws -> String {
        #if DEBUG
        if let lessonFixture { return try await lessonFixture.verifyUserID() }
        #endif
        return try await verifyReminderUser(token: token).id
    }

    private func verifyReminderUser(token: String) async throws -> User {
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token)
        guard let offlineReferenceStore else { throw OfflineReferenceError.unavailable }
        let authority = offlineReferenceStore.authority
        let attempt = try authority.begin(credentialScope: CachedAccountIdentityHasher.hash(token))
        let current = captureAccountValidity()
        do {
            let user = try await api.getUser()
            try Task.checkCancellation()
            guard current(), authentication.apiToken == token else { throw OwnershipError.retired }
            try authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: Date()), attempt: attempt)
            try authority.finishFailure(attempt, allowPrevious: true, at: Date())
            return user
        } catch {
            try? authority.finishFailure(attempt,
                allowPrevious: current() && !Task.isCancelled
                    && OfflineReferenceFailurePolicy.isOrdinaryNetworkFailure(error),
                at: Date())
            throw error
        }
    }

    /// Checks the real retained metadata before any sync or recorder side effect.
    /// Existing values and explicit reads also make the same decision testable in
    /// the strict fixture host without constructing production storage.
    static func verifyRetainedAccount(
        token: String, defaults: UserDefaults,
        readback: AccountPersistenceModelReadback,
        inspection: CachedAccountPersistenceInspection,
        isCurrent: @MainActor () -> Bool,
        fetchUserID: @MainActor () async throws -> String
    ) async throws {
        func check() throws {
            try Task.checkCancellation()
            guard isCurrent() else { throw OwnershipError.retired }
        }
        try check()
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              readback.userCount == inspection.userIDs.count,
              inspection.userIDs.count == inspection.currentLevels.count,
              AccountPersistenceSchemaFamily.allCases.allSatisfy({ readback[$0] >= 0 }) else {
            throw OwnershipError.unidentifiedStorage
        }
        let rawManifest = defaults.object(forKey: "cachedAccountManifest.v1")
        let rawWatermark = defaults.object(forKey: "lastSyncDate")
        guard rawManifest == nil || rawManifest is Data,
              rawWatermark == nil || rawWatermark is Date else { throw OwnershipError.unreadableMetadata }
        var hasResidualDefaults = rawManifest != nil || rawWatermark != nil
        for key in ["lessonSession", "lessonSession.quarantine.v1", "lessonSession.corrupted.v1"] {
            guard let value = defaults.object(forKey: key) else { continue }
            hasResidualDefaults = true
            if key == "lessonSession.corrupted.v1" {
                guard let number = value as? NSNumber,
                      CFGetTypeID(number) == CFBooleanGetTypeID() else { throw OwnershipError.unreadableMetadata }
            } else if !(value is Data) { throw OwnershipError.unreadableMetadata }
        }
        for registry in accountRegistryKeys + [communityFeedRateLimitRecoveryRegistryKey] {
            guard let raw = defaults.object(forKey: registry) else { continue }
            guard let keys = raw as? [String], keys.allSatisfy({ !$0.isEmpty }) else {
                throw OwnershipError.unreadableMetadata
            }
            hasResidualDefaults = hasResidualDefaults || !keys.isEmpty
            if registry == communityPendingMutationRegistryKey {
                for key in keys {
                    // The store is registered before its first mutation, so an
                    // absent payload is a valid empty journal. Existing values
                    // still require the expected persisted representation.
                    if let value = defaults.object(forKey: key), !(value is Data) {
                        throw OwnershipError.unreadableMetadata
                    }
                }
            }
        }
        if inspection.userIDs.isEmpty {
            guard readback.isEmpty, !hasResidualDefaults else { throw OwnershipError.unidentifiedStorage }
            return
        }
        guard inspection.userIDs.count == 1, let userID = inspection.userIDs.first, !userID.isEmpty else {
            throw OwnershipError.unidentifiedStorage
        }
        let userHash = CachedAccountIdentityHasher.hash(userID)
        if let data = rawManifest as? Data,
           let manifest = try? JSONDecoder().decode(CachedAccountManifest.self, from: data) {
            // A decoded older manifest is still evidence about retained ownership.
            guard manifest.userIdentityHash.isEmpty || manifest.userIdentityHash == userHash else {
                throw OwnershipError.wrongAccount
            }
            if manifest.version == CachedAccountManifest.currentVersion,
               manifest.userIdentityHash == userHash,
               manifest.accountScope == CachedAccountIdentityHasher.hash(token) { return }
        }
        let verifiedID = try await fetchUserID()
        try check()
        guard verifiedID == userID else { throw OwnershipError.wrongAccount }
    }

    private func bootstrapLessons(revision: Int, routeID: UUID, attempt: UUID) async {
        let isCurrent: @MainActor @Sendable () -> Bool = { [weak self] in
            guard let self else { return false }
            return self.session.revision == revision && self.lessonRouteID == routeID
                && self.bootstrapAttempt == attempt && !self.session.cleanupIncomplete
        }
        do {
            guard !session.cleanupIncomplete else { throw OwnershipError.cleanupIncomplete }
            guard authentication.isAuthenticated, let token = authentication.apiToken,
                  !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let defaults = lessonDefaults else { throw OwnershipError.unidentifiedStorage }
            bootstrapState = .syncing("Starting sync...")
            bootstrapStatus.clear()
            try await Self.verifyRetainedAccount(
                token: token, defaults: defaults, readback: accountReadback(), inspection: persistedInspection(),
                isCurrent: isCurrent, fetchUserID: { [weak self] in
                    guard let self else { throw OwnershipError.retired }
                    return try await self.verifyUserID(token: token)
                }
            )
            try Task.checkCancellation()
            guard isCurrent() else { throw OwnershipError.retired }
            retainedAccountVerified = true
            let report: @MainActor (String) -> Void = { [weak self] message in
                guard isCurrent(), let self, case .syncing = self.bootstrapState else { return }
                self.bootstrapState = .syncing(message)
            }
            #if DEBUG
            if let lessonFixture {
                do {
                    try await lessonFixture.bootstrapper.bootstrap(apiToken: token, progress: report)
                    try Task.checkCancellation()
                    guard isCurrent() else { throw OwnershipError.retired }
                    lessonFixture.finishSync()
                    try recordSuccessfulCacheManifest(accountScope: CachedAccountIdentityHasher.hash(token))
                } catch {
                    if isCurrent(), !Task.isCancelled {
                        recordFailedSyncAttempt(accountScope: CachedAccountIdentityHasher.hash(token),
                                              failure: Self.safeBootstrapFailure(error))
                    }
                    throw error
                }
            } else {
                try await runProductionBootstrap(token: token, isCurrent: isCurrent, progress: report)
            }
            #else
            try await runProductionBootstrap(token: token, isCurrent: isCurrent, progress: report)
            #endif
            try Task.checkCancellation()
            guard isCurrent() else { throw OwnershipError.retired }
            lessonViewModel = try makeLessonsViewModel(token: token, revision: revision, routeID: routeID)
            bootstrapState = .ready
        } catch {
            // Incomplete cleanup remains recoverable even though it denies isCurrent.
            guard session.revision == revision, lessonRouteID == routeID,
                  bootstrapAttempt == attempt, !Task.isCancelled else { return }
            let failure = Self.safeBootstrapFailure(error)
            _ = bootstrapStatus.recordFailure(error)
            bootstrapState = .failed(failure, nil)
        }
    }

    /// Uses the same retained-account and generation checks as Lessons before
    /// opening the full native root. No feature factory is needed to synchronize.
    func synchronizeRootAccount(
        apiToken token: String,
        progress: @escaping @MainActor (String) -> Void
    ) async throws {
        try Task.checkCancellation()
        let revision = session.revision
        let attempt = UUID()
        rootBootstrapAttempt = attempt
        rootRetainedAccountVerified = false
        defer {
            if rootBootstrapAttempt == attempt { rootBootstrapAttempt = nil }
        }
        let isCurrent: @MainActor @Sendable () -> Bool = { [weak self] in
            guard let self else { return false }
            return self.session.revision == revision && !self.session.cleanupIncomplete
                && self.rootBootstrapAttempt == attempt
        }
        try session.requireCompletedCleanup()
        guard !isFixture,
              authentication.isAuthenticated, authentication.apiToken == token,
              let defaults = productionDefaults else { throw OwnershipError.retired }
        try await Self.verifyRetainedAccount(
            token: token, defaults: defaults, readback: accountReadback(), inspection: persistedInspection(),
            isCurrent: isCurrent, fetchUserID: { [weak self] in
                guard let self else { throw OwnershipError.retired }
                return try await self.verifyUserID(token: token)
            }
        )
        try Task.checkCancellation()
        guard isCurrent() else { throw OwnershipError.retired }
        rootRetainedAccountVerified = true
        try await runProductionBootstrap(token: token, isCurrent: isCurrent) { message in
            guard isCurrent(), !Task.isCancelled else { return }
            progress(message)
        }
        try Task.checkCancellation()
        guard isCurrent() else { throw OwnershipError.retired }
    }

    func rootCachedContinuationPolicy() -> CachedContinuationPolicy {
        evaluateCachedContinuationPolicy(ownershipVerified: rootRetainedAccountVerified, requireDefinitions: true)
    }

    func makeOfflineReviewAuthorization() throws -> OfflineReviewAuthorization {
        guard rootRetainedAccountVerified, let scope = subjectNavigationAccountScope(),
              let authority = offlineReferenceAuthority else { throw OwnershipError.retired }
        let userHash = try cachedAccountInspection().userIdentityHash
        let isCurrent = captureAccountValidity()
        let validate: OfflineReviewAuthorization = { [weak self] in
            guard isCurrent(), self?.subjectNavigationAccountScope() == scope else { throw OwnershipError.retired }
            return try authority.publishedMaximumLevel(credentialScope: scope, userIdentityHash: userHash, at: Date())
        }
        _ = try validate()
        return validate
    }

    /// Admits only the published local generation, with checked mutation gates
    /// and ownership rechecked after background file decoding has completed.
    func openOfflineReference() async throws -> OfflineReferenceReader {
        guard rootRetainedAccountVerified || retainedAccountVerified,
              !session.cleanupIncomplete, authentication.isAuthenticated,
              let scope = subjectNavigationAccountScope(), let offlineReferenceStore else {
            throw OwnershipError.retired
        }
        let revision = session.revision
        let inspection = try cachedAccountInspection()
        guard inspection.pendingMutationCount == 0 else { throw OfflineReferenceError.pendingMutations }
        let reader: OfflineReferenceReader
        do {
            reader = try await offlineReferenceStore.open(
                credentialScope: scope, userIdentityHash: inspection.userIdentityHash, at: Date()
            )
        } catch {
            try Task.checkCancellation()
            guard session.revision == revision, !session.cleanupIncomplete, authentication.isAuthenticated,
                  subjectNavigationAccountScope() == scope else { throw OwnershipError.retired }
            throw error
        }
        try Task.checkCancellation()
        guard session.revision == revision, !session.cleanupIncomplete, authentication.isAuthenticated,
              subjectNavigationAccountScope() == scope else { throw OwnershipError.retired }
        let current = try cachedAccountInspection()
        guard current.userIdentityHash == inspection.userIdentityHash else { throw OwnershipError.wrongAccount }
        guard current.pendingMutationCount == 0 else { throw OfflineReferenceError.pendingMutations }
        return reader
    }

    func makeOfflineReferenceBrowserAccess() -> OfflineReferenceBrowserAccess {
        OfflineReferenceBrowserAccess(
            open: { [self] in try await openOfflineReference() },
            validate: { [self] receipt in
                guard rootRetainedAccountVerified || retainedAccountVerified,
                      !session.cleanupIncomplete, authentication.isAuthenticated,
                      let scope = subjectNavigationAccountScope() else { throw OwnershipError.retired }
                let inspection = try cachedAccountInspection()
                guard inspection.pendingMutationCount == 0 else { throw OfflineReferenceError.pendingMutations }
                guard let offlineReferenceAuthority else { throw OfflineReferenceError.unavailable }
                try offlineReferenceAuthority.requireDefinitions(
                    scope: scope, user: persistenceManager?.fetchUser(), matching: receipt
                )
                if let receipt {
                    guard receipt.credentialScope == scope,
                          receipt.evidence.access.userIdentityHash == inspection.userIdentityHash else {
                        throw OwnershipError.wrongAccount
                    }
                }
            },
            loadRecovery: { [self] query in offlineReferenceRecoveryStore()?.load(preferredSubmittedQuery: query) },
            saveRecovery: { [self] value in _ = offlineReferenceRecoveryStore()?.save(value) }
        )
    }

    private func offlineReferenceRecoveryStore() -> OfflineReferenceRecoveryStore? {
        guard !session.cleanupIncomplete, authentication.isAuthenticated,
              let scope = subjectNavigationAccountScope() else { return nil }
        return OfflineReferenceRecoveryStore(
            defaults: accountDefaults, key: "WaniKani.Account.OfflineReference.SearchRecovery.v1.\(scope)",
            registry: Self.subjectSearchRecoveryRegistryKey,
            priorQueryKey: "WaniKani.Account.Subject.SearchRecovery.v1.\(scope)"
        )
    }

    func captureAccountValidity() -> @MainActor @Sendable () -> Bool {
        let revision = session.revision
        return { [weak self] in
            guard let self else { return false }
            return self.session.revision == revision && !self.session.cleanupIncomplete
                && self.authentication.isAuthenticated
        }
    }

    private func runProductionBootstrap(
        token: String, isCurrent: @escaping @MainActor @Sendable () -> Bool,
        progress: @escaping @MainActor (String) -> Void
    ) async throws {
        guard let persistenceManager, let preferencesManager, let offlineReferenceStore else {
            throw OwnershipError.unidentifiedStorage
        }
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token)
        let sync = SyncManager(api: api, persistence: persistenceManager, preferences: preferencesManager,
                               offlineReference: OfflineReferenceSyncContext(store: offlineReferenceStore,
                                   credentialScope: CachedAccountIdentityHasher.hash(token)),
                               isCurrentAccount: isCurrent)
        let bootstrapper = ProductionRootAppBootstrapper(
            performSync: { report in try await sync.syncEverything(progress: report) },
            recordSuccessfulSync: { [weak self] scope in
                try Task.checkCancellation()
                guard isCurrent(), let self else { throw OwnershipError.retired }
                try self.recordSuccessfulCacheManifest(accountScope: scope)
            },
            recordFailedSync: { [weak self] scope, failure in
                guard isCurrent(), !Task.isCancelled else { return }
                self?.recordFailedSyncAttempt(accountScope: scope, failure: failure)
            }
        )
        try await bootstrapper.bootstrap(apiToken: token, progress: progress)
    }

    private func makeLessonsViewModel(token: String, revision: Int, routeID: UUID) throws -> LessonSessionViewModel {
        #if DEBUG
        if let lessonFixture {
            return LessonSessionViewModel(repository: lessonFixture.repository,
                studyMaterialRepository: lessonFixture.material, usagePatternRepository: lessonFixture.usage)
        }
        #endif
        guard let persistenceManager, let preferencesManager else { throw OwnershipError.unidentifiedStorage }
        let current: @MainActor @Sendable () -> Bool = { [weak self] in
            guard let self else { return false }
            return self.session.revision == revision && self.lessonRouteID == routeID && !self.session.cleanupIncomplete
        }
        let api = WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token)
        let subjects = SubjectRepository(persistenceManager: persistenceManager, api: api, isCurrentAccount: current)
        let lessons = LessonSessionRepository(persistenceManager: persistenceManager, subjectRepository: subjects,
            api: api, preferencesManager: preferencesManager, assignmentStartCoordinator: assignmentStartCoordinator,
            assignmentStartAccountScope: CachedAccountIdentityHasher.hash(token))
        let material = StudyMaterialRepository(api: api, persistenceManager: persistenceManager,
            shouldPersistMutationResult: current)
        let model = LessonSessionViewModel(repository: lessons, studyMaterialRepository: material)
        studyReminders.observeConfirmedStudy(in: model)
        return model
    }

    func continueWithCachedLessons() {
        guard retainedAccountVerified, !session.cleanupIncomplete, authentication.isAuthenticated,
              lessonRouteID != nil, case .failed(let failure, _) = bootstrapState else { return }
        switch CachedContinuationTransitionResolver.reevaluate(
            syncFailure: failure, referenceDate: Date(), policyProvider: makeCachedContinuationPolicy,
            authorize: bootstrapStatus.recordCachedContinuation
        ) {
        case .unavailable(let presentation): bootstrapState = .failed(failure, presentation)
        case .available(let snapshot, let presentation): bootstrapState = .cached(snapshot, presentation)
        }
    }

    func cachedRecoveryPresentation(failure: RootBootstrapFailure) -> CachedContinuationRootPresentation {
        CachedContinuationRootPresentation(syncFailure: failure, policy: makeCachedContinuationPolicy(), referenceDate: Date())
    }

    static func safeBootstrapFailure(_ error: Error) -> RootBootstrapFailure {
        let failure = RootBootstrapFailure(error: error)
        let message: String
        switch failure.kind {
        case .offline: message = "The account could not connect. Reconnect and retry syncing."
        case .server: message = "Sync is unavailable. Try again in a moment."
        case .rateLimited: message = "Too many requests. Try syncing again shortly."
        case .other:
            if error as? OwnershipError == .cleanupIncomplete {
                message = "Account cleanup did not finish. Retry sign out or account replacement before opening Lessons."
            } else {
                message = "The account data could not be prepared safely. Retry syncing or sign out to clear this account."
            }
        }
        return RootBootstrapFailure(kind: failure.kind, message: message)
    }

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


    private var accountDefaults: UserDefaults {
        guard let defaults = lessonDefaults else {
            preconditionFailure("Account storage must be bound before cache inspection.")
        }
        return defaults
    }

    private var cachedManifestData: Data? {
        get {
            if let preferencesManager { return preferencesManager.cachedAccountManifestData }
            return lessonDefaults?.data(forKey: "cachedAccountManifest.v1")
        }
        set {
            if let preferencesManager { preferencesManager.cachedAccountManifestData = newValue }
            else { lessonDefaults?.set(newValue, forKey: "cachedAccountManifest.v1") }
        }
    }

    static var accountRegistryKeys: [String] {
        [extraStudySessionRegistryKey, forecastConfigurationRegistryKey,
         progressHeatMapConfigurationRegistryKey, progressWidgetConfigurationRegistryKey,
         progressItemListConfigurationRegistryKey, communityReplyDraftRegistryKey,
         communityPendingMutationRegistryKey, communityAdvancedSearchRegistryKey,
         subjectStudyMaterialMutationRegistryKey, subjectNavigationRestorationRegistryKey,
         subjectSearchRecoveryRegistryKey, lessonContentReplayPositionRegistryKey,
         settingsSyncAttemptRegistryKey]
    }

    @MainActor
    func subjectNavigationAccountScope() -> String? {
        guard let token = authentication.apiToken, !token.isEmpty else { return nil }
        return SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    @MainActor
    func makeCachedContinuationPolicy() -> CachedContinuationPolicy {
        evaluateCachedContinuationPolicy(ownershipVerified: retainedAccountVerified)
    }

    private func evaluateCachedContinuationPolicy(
        ownershipVerified: Bool, requireDefinitions: Bool = false
    ) -> CachedContinuationPolicy {
        guard ownershipVerified, !session.cleanupIncomplete,
              authentication.isAuthenticated else { return .unavailable }
        let accountScope = subjectNavigationAccountScope()
        if !isFixture || offlineReferenceAuthority != nil {
            guard let accountScope, let offlineReferenceAuthority else { return .accessUnverified }
            do {
                if requireDefinitions {
                    try offlineReferenceAuthority.requireDefinitions(
                        scope: accountScope, user: persistenceManager?.fetchUser()
                    )
                } else {
                    try offlineReferenceAuthority.validateLegacyPreviewAdmission(credentialScope: accountScope, at: Date())
                }
            } catch {
                return .verificationRequired(reason: OfflineReferenceBrowserFailure(error).message)
            }
        }
        let inspection: Result<CachedAccountInspection, CachedAccountInspectionFailure>
        do {
            inspection = .success(try cachedAccountInspection())
        } catch {
            inspection = .failure(.unreadable)
        }
        return CachedContinuationEvaluator().evaluate(
            currentAccountScope: accountScope,
            manifestData: cachedManifestData,
            inspection: inspection,
            referenceDate: Date()
        )
    }

    @MainActor
    func recordSuccessfulCacheManifest(accountScope: String) throws {
        let inspection = try cachedAccountInspection(includeDisplaySubjects: true)
        guard !accountScope.isEmpty,
              !inspection.subjects.isEmpty,
              let successfulSyncAt = accountDefaults.object(forKey: "lastSyncDate") as? Date else {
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
        cachedManifestData = try encoder.encode(manifest)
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
        let persisted = try persistedInspection(includeDisplaySubjects: includeDisplaySubjects)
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

    static func make() -> AccountRuntime {
        let process = ProcessInfo.processInfo
        let fixtureRequested = HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: process.arguments, environment: process.environment
        )
        if fixtureRequested {
            #if DEBUG
            ProductionDependencyConstructionAudit.activateFixtureBoundaryIfNeeded(
                arguments: process.arguments, environment: process.environment
            )
            HermeticFixtureProcessBoundary.installRawTransportTrapIfNeeded(
                arguments: process.arguments, environment: process.environment
            )
            return fixture(arguments: process.arguments, environment: process.environment)
            #else
            fatalError("Hermetic fixture execution is unavailable in a Release build.")
            #endif
        }
        ProductionDependencyConstructionAudit.preconditionProductionMode(.rootRuntime)
        let persistence = PersistenceManager.shared
        let preferences = PreferencesManager()
        let reference = try? OfflineReferenceStore.production()
        let session = AccountSessionState(persistentCleanup: SessionManager(
            persistenceManager: persistence, preferencesManager: preferences,
            offlineReferenceAuthority: reference?.authority
        ), offlineReferenceAuthority: reference?.authority)
        return AccountRuntime(
            authentication: AuthenticationManager(keychain: KeychainWrapper(), sessionManager: session),
            validator: WaniKaniAPITokenValidator(), session: session,
            clock: SystemTodayCountsClock(),
            summaryRepository: { token in
                SummaryRepository(api: WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token))
            },
            searchRepository: { token in
                SubjectSearchRepository(api: WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token))
            }, persistenceManager: persistence, preferencesManager: preferences, accountDefaults: .standard,
            offlineReferenceStore: reference
        )
    }
}
